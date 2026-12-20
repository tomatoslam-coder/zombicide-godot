class_name MovementGraph
extends RefCounted
## Pure-logic Movement & LOS Graph (Step 2 — zero Node dependency).
## Every zone-to-zone edge is evaluated in TWO layers:
##   Layer 1: connection (OPEN | PASSAGE | DOOR_OPEN | DOOR_CLOSED | WALL | THICK_WALL)
##   Layer 2: border     (NONE | BANK | LEDGE | HEDGE | BARRIER | BARBED_WIRE | RAMPART)
## Supports: cross-tile rotation & edge stitching, polygon holes, sealed buildings,
## per_room door spawn, THICK_WALL, BARBED_WIRE, SECURITY pass-through, HEDGE vs BARRIER,
## WATERHOLE Bank/Ledge asymmetric survivor/zombie costs, and Wulfsburg Tower/Rampart LOS.

var zones: Dictionary = {}        # zone_id -> Dictionary (metadata, rotated polygon, holes, tags)
var edges: Array[Dictionary] = [] # list of bidirectional edge dicts
var adj: Dictionary = {}          # zone_id -> Array[int] (indices into edges)
var tile_instances: Array[Dictionary] = []


static func build_from_mission(
	mission: Dictionary,
	tile_docs_by_code: Dictionary
) -> MovementGraph:
	var g := MovementGraph.new()
	var layout: Array = mission.get("tileLayout", [])
	var grid_map: Dictionary = {} # "col,row" -> tile_instance

	# 1. Load each tile instance, rotate polygons/holes/centroids/passages
	for entry in layout:
		var tcode := str(entry.get("tile", ""))
		var raw_col = entry.get("col", 0)
		var raw_row = entry.get("row", 0)
		var raw_rot = entry.get("rotationDeg", 0)
		var col := int(raw_col) if raw_col != null else 0
		var row := int(raw_row) if raw_row != null else 0
		var rot := int(raw_rot) if raw_rot != null else 0
		if not tile_docs_by_code.has(tcode):
			continue
		var doc: Dictionary = tile_docs_by_code[tcode]
		var tile_obj: Dictionary = doc.get("tile", doc)
		var inst := {
			"tileCode": tcode,
			"col": col,
			"row": row,
			"rotationDeg": rot,
			"tileObj": tile_obj,
			"zoneIds": [],
			"rampartEdges": _rotate_cardinal_list(tile_obj.get("rampartEdges", []), rot),
			"isTowerTile": bool(tile_obj.get("tower", false)),
		}
		g.tile_instances.append(inst)
		grid_map["%d,%d" % [col, row]] = inst

		for z in tile_obj.get("zones", []):
			var zid := str(z.get("id", ""))
			if zid.is_empty():
				continue
			var poly_rot := PolygonMath.rotate_norm_ring(z.get("polygonNorm", []), rot)
			var holes_rot: Array = []
			for h in z.get("holes", []):
				holes_rot.append(PolygonMath.rotate_norm_ring(h, rot))
			var c_arr: Array = z.get("centroidNorm", [0.5, 0.5])
			var c_rot := PolygonMath.rotate_norm_point(Vector2(float(c_arr[0]), float(c_arr[1])), rot)
			var tags: Array = z.get("tags", [])
			var ztype := str(z.get("type", "STREET")).to_upper()
			var is_thick_wall := (ztype == "WALL") or tags.has("THICK_WALL") or tags.has("NOT_ENTERABLE")
			var is_security := (ztype == "SECURITY") or tags.has("SECURITY") or tags.has("MOVE_THROUGH_ONLY")
			var is_water := (ztype == "WATERHOLE") or tags.has("WATERHOLE") or tags.has("WATER")
			var is_tower := bool(z.get("tower", inst["isTowerTile"])) or tags.has("TOWER")
			var searchable := false
			if z.has("searchable"):
				searchable = bool(z.get("searchable"))
			else:
				searchable = (ztype == "BUILDING") and (not tags.has("NOT_SEARCHABLE")) and (not tags.has("NO_SEARCH")) and (not is_security)

			g.zones[zid] = {
				"id": zid,
				"tileCode": tcode,
				"col": col,
				"row": row,
				"rotationDeg": rot,
				"code": str(z.get("code", "")),
				"type": ztype,
				"label": str(z.get("label", zid)),
				"tags": tags,
				"polygonRot": poly_rot,
				"holesRot": holes_rot,
				"centroidRot": c_rot,
				"worldCentroid": Vector2(float(col) + c_rot.x, float(row) + c_rot.y),
				"isThickWall": is_thick_wall,
				"isSecurity": is_security,
				"canStop": not is_security and not is_thick_wall,
				"canSpawn": (not is_security) and (not is_thick_wall) and (not tags.has("NO_SPAWN")),
				"searchable": searchable,
				"isWater": is_water,
				"isTower": is_tower,
				"enclosedByRampart": bool(z.get("enclosedByRampart", false)),
			}
			g.adj[zid] = []
			inst["zoneIds"].append(zid)

		# 2. Add intra-tile links (translating canonical link schema -> 2-layer connection + border)
		for link in tile_obj.get("links", []):
			var a := str(link.get("from", ""))
			var b := str(link.get("to", ""))
			# Skip feature endpoints (e.g. rotating security gate token spot is NOT a zone)
			if not g.zones.has(a) or not g.zones.has(b):
				continue
			var parsed := _parse_canonical_link(link, g.zones[a], g.zones[b])
			g.add_edge(a, b, parsed["connection"], parsed["border"], parsed["extra"])

	# 3. Cross-tile boundary stitching (E<->W and S<->N)
	for inst in g.tile_instances:
		var col: int = inst["col"]
		var row: int = inst["row"]
		var east_key := "%d,%d" % [col + 1, row]
		if grid_map.has(east_key):
			g._stitch_adjacent_tiles(inst, grid_map[east_key], "EAST")
		var south_key := "%d,%d" % [col, row + 1]
		if grid_map.has(south_key):
			g._stitch_adjacent_tiles(inst, grid_map[south_key], "SOUTH")

	# 4. Apply mission door tokens onto nearest openable WALL edges
	for tok in mission.get("setupTokens", []):
		if str(tok.get("type", "")).to_lower() != "door":
			continue
		var tcode := str(tok.get("tile", ""))
		var xy: Array = tok.get("approxTileXY", [0.5, 0.5])
		var tok_inst = null
		for inst in g.tile_instances:
			if inst["tileCode"] == tcode:
				tok_inst = inst
				break
		if tok_inst == null:
			continue
		var rot_pt := PolygonMath.rotate_norm_point(Vector2(float(xy[0]), float(xy[1])), int(tok_inst["rotationDeg"]))
		var world_pt := Vector2(float(tok_inst["col"]) + rot_pt.x, float(tok_inst["row"]) + rot_pt.y)
		g.place_door_token_near(world_pt, str(tok.get("color", "neutral")))

	return g


static func _parse_canonical_link(link: Dictionary, za: Dictionary, zb: Dictionary) -> Dictionary:
	var ltype := str(link.get("type", "")).to_upper()
	var conn_raw := str(link.get("connection", "")).to_upper()
	var border_raw := str(link.get("border", "")).to_upper()

	var connection := "OPEN"
	var border := "NONE"

	if za["isThickWall"] or zb["isThickWall"] or ltype == "THICK_WALL" or conn_raw == "THICK_WALL":
		connection = "THICK_WALL"
	elif ltype == "WALL" or conn_raw == "WALL":
		connection = "WALL"
	elif ltype == "PASSAGE" or conn_raw == "PASSAGE":
		connection = "PASSAGE"
	elif ltype == "DOOR" or conn_raw == "DOOR":
		connection = "DOOR_OPEN" if bool(link.get("isOpen", false)) else "DOOR_CLOSED"
	elif ltype == "OPEN" or conn_raw == "OPEN" or ltype == "PLANK":
		connection = "OPEN"

	# Border layer
	if border_raw in ["BANK", "LEDGE", "HEDGE", "BARRIER", "BARBED_WIRE", "RAMPART"]:
		border = border_raw
	elif ltype == "HEDGE" or link.has("hedge"):
		border = "HEDGE"
		if conn_raw.is_empty():
			connection = "OPEN"
	elif ltype == "BARRIER":
		border = "BARRIER"
		if conn_raw.is_empty():
			connection = "OPEN"
	elif ltype == "BARBED_WIRE":
		border = "BARBED_WIRE"
		if conn_raw.is_empty():
			connection = "OPEN"
	elif ltype == "RAMPART":
		border = "RAMPART"
		if conn_raw.is_empty():
			connection = "OPEN"

	var openable := bool(link.get("openableByDoorToken", connection == "WALL"))
	if connection == "THICK_WALL":
		openable = false

	return {
		"connection": connection,
		"border": border,
		"extra": {
			"openableByDoorToken": openable,
			"atNorm": link.get("atNorm", null),
			"viaGreenMark": bool(link.get("viaGreenMark", false)),
			"barbedWireDestroyed": false,
		}
	}


func add_edge(a: String, b: String, connection: String, border: String = "NONE", extra: Dictionary = {}) -> int:
	# Deduplicate undirected edge
	for idx in adj.get(a, []):
		var e: Dictionary = edges[idx]
		if (e["a"] == a and e["b"] == b) or (e["a"] == b and e["b"] == a):
			if border.to_upper() != "NONE":
				e["border"] = border.to_upper()
			return idx
	var edge_dict := {
		"a": a,
		"b": b,
		"connection": connection.to_upper(),
		"border": border.to_upper(),
		"openableByDoorToken": bool(extra.get("openableByDoorToken", connection.to_upper() == "WALL")),
		"doorColor": str(extra.get("doorColor", "")),
		"barbedWireDestroyed": bool(extra.get("barbedWireDestroyed", false)),
		"crossTile": bool(extra.get("crossTile", false)),
		"midpointWorld": (zones[a]["worldCentroid"] + zones[b]["worldCentroid"]) * 0.5,
	}
	if edge_dict["connection"] == "THICK_WALL":
		edge_dict["openableByDoorToken"] = false
	var idx := edges.size()
	edges.append(edge_dict)
	adj[a].append(idx)
	adj[b].append(idx)
	return idx


func _stitch_adjacent_tiles(inst_a: Dictionary, inst_b: Dictionary, dir: String) -> void:
	# dir == "EAST": inst_a right edge (x ~= 1.0) meets inst_b left edge (x ~= 0.0)
	# dir == "SOUTH": inst_a bottom edge (y ~= 1.0) meets inst_b top edge (y ~= 0.0)
	var eps := 0.06
	var rampart_a: bool = (dir == "EAST" and inst_a["rampartEdges"].has("EAST")) or (dir == "SOUTH" and inst_a["rampartEdges"].has("SOUTH"))
	var rampart_b: bool = (dir == "EAST" and inst_b["rampartEdges"].has("WEST")) or (dir == "SOUTH" and inst_b["rampartEdges"].has("NORTH"))
	var has_rampart: bool = rampart_a or rampart_b

	var pass_a := _collect_edge_passages(inst_a, "EAST" if dir == "EAST" else "SOUTH")
	var pass_b := _collect_edge_passages(inst_b, "WEST" if dir == "EAST" else "NORTH")

	for zid_a in inst_a["zoneIds"]:
		var za: Dictionary = zones[zid_a]
		var span_a := _zone_edge_span(za["polygonRot"], "EAST" if dir == "EAST" else "SOUTH", eps)
		if span_a.is_empty():
			continue
		for zid_b in inst_b["zoneIds"]:
			var zb: Dictionary = zones[zid_b]
			var span_b := _zone_edge_span(zb["polygonRot"], "WEST" if dir == "EAST" else "NORTH", eps)
			if span_b.is_empty():
				continue
			var overlap := minf(span_a[1], span_b[1]) - maxf(span_a[0], span_b[0])
			if overlap < 0.08:
				continue

			var conn := "WALL"
			var border := "RAMPART" if has_rampart else "NONE"
			if za["isThickWall"] or zb["isThickWall"]:
				conn = "THICK_WALL"
			elif za["type"] == "STREET" and zb["type"] == "STREET":
				conn = "OPEN"
			elif za["type"] == "BUILDING" and zb["type"] == "BUILDING":
				if pass_a.has(zid_a) or pass_b.has(zid_b):
					conn = "PASSAGE"
				else:
					conn = "WALL"
			elif (za["type"] == "WATERHOLE" and zb["type"] == "STREET") or (za["type"] == "STREET" and zb["type"] == "WATERHOLE"):
				conn = "OPEN"
			else:
				conn = "WALL"

			add_edge(zid_a, zid_b, conn, border, {"crossTile": true, "openableByDoorToken": conn == "WALL"})


func _collect_edge_passages(inst: Dictionary, target_edge: String) -> Dictionary:
	var out := {}
	var rot := int(inst["rotationDeg"])
	for p in inst["tileObj"].get("passages", []):
		var e_raw := str(p.get("edge", "")).replace("_EDGE", "").to_upper()
		if _rotate_cardinal(e_raw, rot) == target_edge:
			for cid in p.get("connects", []):
				out[str(cid)] = true
	return out


func _zone_edge_span(poly: PackedVector2Array, edge_name: String, eps: float) -> Array:
	var coords: Array[float] = []
	for p in poly:
		match edge_name:
			"EAST":
				if p.x >= 1.0 - eps:
					coords.append(p.y)
			"WEST":
				if p.x <= eps:
					coords.append(p.y)
			"SOUTH":
				if p.y >= 1.0 - eps:
					coords.append(p.x)
			"NORTH":
				if p.y <= eps:
					coords.append(p.x)
	if coords.size() < 2:
		return []
	coords.sort()
	return [coords[0], coords[coords.size() - 1]]


static func _rotate_cardinal(dir: String, rot_deg: int) -> String:
	var order := ["NORTH", "EAST", "SOUTH", "WEST"]
	var idx := order.find(dir.to_upper())
	if idx == -1:
		return dir.to_upper()
	var steps := (((rot_deg % 360) + 360) % 360) / 90
	return order[(idx + steps) % 4]


static func _rotate_cardinal_list(arr: Array, rot_deg: int) -> Array[String]:
	var out: Array[String] = []
	for item in arr:
		out.append(_rotate_cardinal(str(item), rot_deg))
	return out


func place_door_token_near(world_pt: Vector2, color: String = "neutral") -> int:
	var best_idx := -1
	var best_d := 0.65
	for i in range(edges.size()):
		var e: Dictionary = edges[i]
		if e["connection"] != "WALL" or not bool(e["openableByDoorToken"]):
			continue
		var d: float = e["midpointWorld"].distance_to(world_pt)
		if d < best_d:
			best_d = d
			best_idx = i
	if best_idx != -1:
		edges[best_idx]["connection"] = "DOOR_CLOSED"
		edges[best_idx]["doorColor"] = color
	return best_idx


## Opens a DOOR_CLOSED edge. Rejects WALL (no door token) and THICK_WALL.
## Returns rooms to spawn (per_room rule: all building zones connected via PASSAGE) before entry!
## Tracks opened_buildings so opening a 2nd door into an already-opened building NEVER re-spawns.
func open_door(edge_idx: int, opened_buildings: Dictionary = {}, from_zone_id: String = "") -> Dictionary:
	if edge_idx < 0 or edge_idx >= edges.size():
		return {"ok": false, "reason": "INVALID_EDGE"}
	var e: Dictionary = edges[edge_idx]
	if e["connection"] == "THICK_WALL":
		return {"ok": false, "reason": "THICK_WALL_CANNOT_OPEN"}
	if e["connection"] == "WALL":
		return {"ok": false, "reason": "NO_DOOR_TOKEN_SEALED_BUILDING"}
	if e["connection"] == "DOOR_OPEN":
		return {"ok": true, "alreadyOpen": true, "spawnRooms": [], "mustSpawnBeforeEntry": false}
	if e["connection"] != "DOOR_CLOSED":
		return {"ok": false, "reason": "NOT_A_DOOR"}

	e["connection"] = "DOOR_OPEN"
	var spawn_rooms: Array[String] = []
	var newly_opened_keys: Array[String] = []
	var seen := {}
	for endpoint in [e["a"], e["b"]]:
		# If survivor is opening a door from inside an already-occupied building, do not re-spawn their own side
		if not from_zone_id.is_empty() and str(endpoint) == from_zone_id:
			continue
		if zones[endpoint]["type"] == "BUILDING":
			var cluster := get_building_rooms_via_passage(endpoint)
			var bkey: String = "|".join(cluster)
			if opened_buildings.has(bkey):
				continue
			opened_buildings[bkey] = true
			newly_opened_keys.append(bkey)
			for r in cluster:
				if not seen.has(r) and zones[r]["canSpawn"]:
					seen[r] = true
					spawn_rooms.append(r)
	spawn_rooms.sort()
	return {
		"ok": true,
		"alreadyOpen": false,
		"spawnRooms": spawn_rooms,
		"newlyOpenedBuildings": newly_opened_keys,
		"mustSpawnBeforeEntry": not spawn_rooms.is_empty(),
	}


func get_adjacent_closed_doors(zone_id: String) -> Array[Dictionary]:
	var res: Array[Dictionary] = []
	for idx in adj.get(zone_id, []):
		var e: Dictionary = edges[idx]
		if e["connection"] == "DOOR_CLOSED":
			var other: String = e["b"] if e["a"] == zone_id else e["a"]
			res.append({
				"edgeIdx": int(idx),
				"otherZoneId": other,
				"doorColor": str(e.get("doorColor", "neutral")),
				"midpointWorld": e["midpointWorld"],
			})
	return res


func serialize_door_states() -> Dictionary:
	var out: Dictionary = {}
	for i in range(edges.size()):
		var conn: String = str(edges[i]["connection"])
		if conn == "DOOR_CLOSED" or conn == "DOOR_OPEN":
			out[str(i)] = conn
	return out


func restore_door_states(door_states: Dictionary) -> void:
	for k in door_states:
		var idx: int = int(k)
		if idx >= 0 and idx < edges.size():
			edges[idx]["connection"] = str(door_states[k])


func get_building_rooms_via_passage(start_zone_id: String) -> Array[String]:
	var visited := {start_zone_id: true}
	var queue: Array[String] = [start_zone_id]
	var rooms: Array[String] = []
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		if zones[cur]["type"] == "BUILDING":
			rooms.append(cur)
		for idx in adj.get(cur, []):
			var e: Dictionary = edges[idx]
			if e["connection"] != "PASSAGE":
				continue
			var nxt: String = e["b"] if e["a"] == cur else e["a"]
			if not visited.has(nxt) and zones[nxt]["type"] == "BUILDING":
				visited[nxt] = true
				queue.append(nxt)
	rooms.sort()
	return rooms


func destroy_barbed_wire(edge_idx: int, actor_type: String) -> Dictionary:
	if edge_idx < 0 or edge_idx >= edges.size():
		return {"ok": false, "reason": "INVALID_EDGE"}
	var e: Dictionary = edges[edge_idx]
	if e["border"] != "BARBED_WIRE":
		return {"ok": false, "reason": "NOT_BARBED_WIRE"}
	if actor_type != "ABOMINATION":
		return {"ok": false, "reason": "ONLY_ABOMINATION_CAN_DESTROY"}
	e["barbedWireDestroyed"] = true
	return {"ok": true}


## Two-layer edge step evaluation:
##   1) Layer 1: connection (WALL / THICK_WALL / DOOR_CLOSED block unconditionally)
##   2) Layer 2: border (BARRIER / RAMPART / BARBED_WIRE / BANK / LEDGE / HEDGE)
## actor_type: "SURVIVOR" | "ZOMBIE" | "ABOMINATION"
func evaluate_step(from_id: String, to_id: String, actor_type: String = "SURVIVOR") -> Dictionary:
	var edge_idx := find_edge(from_id, to_id)
	if edge_idx == -1:
		return {"passable": false, "apCost": -1, "reason": "NOT_ADJACENT"}
	var e: Dictionary = edges[edge_idx]
	var z_from: Dictionary = zones[from_id]
	var z_to: Dictionary = zones[to_id]

	# Layer 1: connection
	var conn: String = e["connection"]
	if conn == "THICK_WALL" or bool(z_to.get("isThickWall", false)):
		return {"passable": false, "apCost": -1, "reason": "THICK_WALL"}
	if conn == "WALL":
		return {"passable": false, "apCost": -1, "reason": "WALL"}
	if conn == "DOOR_CLOSED":
		return {"passable": false, "apCost": -1, "reason": "DOOR_CLOSED"}

	# Layer 2: border
	var border: String = e["border"]
	if border == "BARRIER":
		return {"passable": false, "apCost": -1, "reason": "BARRIER_BLOCKS_MOVEMENT"}
	if border == "RAMPART":
		return {"passable": false, "apCost": -1, "reason": "RAMPART_BLOCKS_MOVEMENT"}
	if border == "BARBED_WIRE" and not bool(e["barbedWireDestroyed"]):
		if actor_type == "SURVIVOR":
			return {"passable": false, "apCost": -1, "reason": "BARBED_WIRE_BLOCKS_SURVIVOR"}
		elif actor_type == "ZOMBIE":
			# Zombies treat barbed wire as open path for targeting & pile up at edge
			return {"passable": false, "apCost": 1, "reason": "BARBED_WIRE_ZOMBIE_PILE_UP", "zombiePathingOpen": true}
		elif actor_type == "ABOMINATION":
			return {"passable": true, "apCost": 1, "destroysBarbedWire": true, "edgeIdx": edge_idx}

	var ap_cost := 1
	var triggers_hedge_check := false

	# Waterhole Bank / Ledge rules (per segment)
	var from_water := bool(z_from.get("isWater", false))
	var to_water := bool(z_to.get("isWater", false))
	if from_water and to_water:
		# Water -> Water: survivor +1 extra AP (total 2)
		if actor_type == "SURVIVOR":
			ap_cost += 1
	elif (not from_water) and to_water:
		# Entering water: Bank or Ledge both +0 extra AP
		pass
	elif from_water and (not to_water):
		# Exiting water: Bank +0; Ledge +1 for survivor, IMPASSABLE for zombies
		if border == "LEDGE":
			if actor_type != "SURVIVOR":
				return {"passable": false, "apCost": -1, "reason": "ZOMBIE_CANNOT_EXIT_VIA_LEDGE"}
			ap_cost += 1
	else:
		# Non-water Ledge to street: survivor +1, zombie impassable
		if border == "LEDGE":
			if actor_type != "SURVIVOR":
				return {"passable": false, "apCost": -1, "reason": "ZOMBIE_CANNOT_CLIMB_LEDGE"}
			ap_cost += 1

	# Hedge: passable (+0 extra AP); survivor crossing into unseen zone rolls 1d6 (1 -> Orc Walker)
	if border == "HEDGE" and actor_type == "SURVIVOR":
		triggers_hedge_check = true

	return {
		"passable": true,
		"apCost": ap_cost,
		"canStopAtDest": bool(z_to.get("canStop", true)),
		"triggersHedgeCheck": triggers_hedge_check,
		"edgeIdx": edge_idx,
		"connection": conn,
		"border": border,
	}


## Evaluates Hedge crossing roll for a survivor moving into an unseen zone.
## If any survivor already has LOS to dest, no roll needed.
## On roll == 1: spawns 1 Orc Walker (does NOT affect Horde, CAN trigger Extra Activation).
static func resolve_hedge_crossing(dest_in_survivor_los: bool, die_roll: int) -> Dictionary:
	if dest_in_survivor_los:
		return {"rolled": false, "spawned": false}
	if die_roll == 1:
		return {
			"rolled": true,
			"dieRoll": die_roll,
			"spawned": true,
			"spawnType": "Orc Walker",
			"spawnCount": 1,
			"affectsHorde": false,
			"canTriggerExtraActivation": true,
		}
	return {"rolled": true, "dieRoll": die_roll, "spawned": false}


## Evaluates Line of Sight across a single edge (between adjacent zones) or Tower elevation.
func edge_blocks_los(edge_idx: int) -> bool:
	var e: Dictionary = edges[edge_idx]
	var conn: String = e["connection"]
	var border: String = e["border"]
	if conn in ["WALL", "THICK_WALL", "DOOR_CLOSED"]:
		return true
	if border == "HEDGE":
		return true
	# BARRIER, BARBED_WIRE, RAMPART do NOT block LOS and can be shot through!
	return false


func can_shoot_through_edge(edge_idx: int) -> bool:
	return not edge_blocks_los(edge_idx)


## Wulfsburg Tower LOS helper:
## From a tower zone, can see over an adjacent building to a zone behind it,
## UNLESS the target zone is a building enclosed by ramparts.
func has_tower_elevated_los(from_id: String, over_building_id: String, target_id: String) -> Dictionary:
	if not zones.has(from_id) or not zones.has(over_building_id) or not zones.has(target_id):
		return {"hasLos": false, "reason": "INVALID_ZONE"}
	var z_from: Dictionary = zones[from_id]
	var z_mid: Dictionary = zones[over_building_id]
	var z_dst: Dictionary = zones[target_id]
	if not z_from["isTower"]:
		return {"hasLos": false, "reason": "NOT_ON_TOWER"}
	if z_dst["type"] == "BUILDING" and z_dst["enclosedByRampart"]:
		return {"hasLos": false, "reason": "TARGET_BUILDING_ENCLOSED_BY_RAMPART"}
	if z_mid["type"] != "BUILDING":
		return {"hasLos": true, "rangeZones": 2}
	return {"hasLos": true, "overBuilding": true, "rangeZones": 2}


## Dijkstra reachable zones with exact AP cost & shortest path.
## Respects SECURITY zone (can pass through, CANNOT stop!).
## Official S1/BP Rulebook:
## - Leaving a zone with Z zombies costs +Z extra AP (1 + Z per step).
## - Entering a zone containing >= 1 zombie terminates movement (cannot continue through it).
func compute_reachable(
	start_id: String,
	ap_budget: int,
	actor_type: String = "SURVIVOR",
	zombie_counts: Dictionary = {}
) -> Dictionary:
	if not zones.has(start_id):
		return {}
	var dist := {start_id: 0}
	var prev := {}
	var queue: Array[String] = [start_id]

	while not queue.is_empty():
		# Pop smallest cost node
		var best_i := 0
		for i in range(1, queue.size()):
			if int(dist[queue[i]]) < int(dist[queue[best_i]]):
				best_i = i
		var cur: String = queue[best_i]
		queue.remove_at(best_i)
		var cur_cost: int = dist[cur]

		# Rulebook: entering a zone with zombies ends movement (unless cur == start_id)
		if actor_type == "SURVIVOR" and cur != start_id and int(zombie_counts.get(cur, 0)) > 0:
			continue

		var leave_extra: int = int(zombie_counts.get(cur, 0)) if actor_type == "SURVIVOR" else 0

		for idx in adj.get(cur, []):
			var e: Dictionary = edges[idx]
			var nxt: String = e["b"] if e["a"] == cur else e["a"]
			var step := evaluate_step(cur, nxt, actor_type)
			if not step["passable"]:
				continue
			var ncost := cur_cost + int(step["apCost"]) + leave_extra
			if ncost > ap_budget:
				continue
			if (not dist.has(nxt)) or ncost < int(dist[nxt]):
				dist[nxt] = ncost
				prev[nxt] = cur
				queue.append(nxt)

	var result := {}
	for zid in dist:
		if zid == start_id:
			continue
		if not bool(zones[zid]["canStop"]):
			continue # SECURITY zone: pass-through only, never a valid stop destination
		var path: Array[String] = []
		var p := str(zid)
		while p != start_id and prev.has(p):
			path.push_front(p)
			p = str(prev[p])
		path.push_front(start_id)
		result[zid] = {
			"apCost": int(dist[zid]),
			"path": path,
			"stopsOnZombie": int(zombie_counts.get(zid, 0)) > 0,
		}
	return result


func find_edge(a: String, b: String) -> int:
	for idx in adj.get(a, []):
		var e: Dictionary = edges[idx]
		if (e["a"] == a and e["b"] == b) or (e["a"] == b and e["b"] == a):
			return idx
	return -1


## Hit-test a tile-local normalized point against all zones on a tile, respecting polygon holes!
func find_zone_at_norm_point(tile_code: String, norm_pt: Vector2) -> String:
	for zid in zones:
		var z: Dictionary = zones[zid]
		if z["tileCode"] != tile_code:
			continue
		if PolygonMath.point_in_polygon_with_holes(norm_pt, z["polygonRot"], z["holesRot"]):
			return zid
	return ""
