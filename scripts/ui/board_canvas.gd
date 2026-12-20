extends Control
## Tactical Board Renderer (Step 2: Real stitched map tiles, canonical polygon zones + holes,
## MovementGraph reachable zone highlights with AP cost badges, touch-safe path preview,
## real repaired tokens with uncertain/null markers, and real standees).

signal zone_tapped(zone_id: String)

const TILE_PX := 360.0

var pack_id: String = "fan_bp"
var mission: Dictionary = {}
var graph: MovementGraph = null
var active_survivor_zone: String = ""
var reachable_zones: Dictionary = {} # zone_id -> {"apCost": int, "path": Array[String]}
var pending_dest_zone: String = ""
var is_2p_mode: bool = false
var active_player_id: String = "p1"
var active_survivor_index: int = 0
var survivor_owners: Array[String] = ["p1", "p1", "p2", "p2"]

var _tile_textures: Dictionary = {}
var _tile_zones: Dictionary = {}
var _token_textures: Dictionary = {}
var _survivor_textures: Array[Dictionary] = []
var _zombie_textures: Array[Dictionary] = []
var _board_cols: int = 1
var _board_rows: int = 1
var _show_zones: bool = true

var _pan_offset: Vector2 = Vector2.ZERO
var _zoom: float = 1.0
var _dragging: bool = false
var _press_pos: Vector2 = Vector2.ZERO


func load_mission(p_pack_id: String, p_mission: Dictionary) -> void:
	pack_id = p_pack_id
	mission = p_mission
	_tile_textures.clear()
	_tile_zones.clear()
	_token_textures.clear()
	_survivor_textures.clear()
	_zombie_textures.clear()
	reachable_zones.clear()
	pending_dest_zone = ""
	_pan_offset = Vector2.ZERO
	_zoom = 1.0

	var tiles_m: Dictionary = DataRegistry.get_manifest("tiles").get("tiles", {})
	var max_col := 0
	var max_row := 0
	for entry in mission.get("tileLayout", []):
		var tcode := str(entry.get("tile", ""))
		var key := "%s_%s" % [pack_id, tcode]
		max_col = maxi(max_col, int(entry.get("col", 0)))
		max_row = maxi(max_row, int(entry.get("row", 0)))
		if tiles_m.has(key):
			var tex := DataRegistry.load_texture_by_res_path(tiles_m[key].get("image"))
			if tex:
				_tile_textures[tcode] = tex
		_tile_zones[tcode] = DataRegistry.get_tile_zone_data(pack_id, tcode)

	_board_cols = max_col + 1
	_board_rows = max_row + 1

	# Build canonical MovementGraph (two-layer connection + border, cross-tile stitched, door tokens applied)
	graph = MovementGraph.build_from_mission(mission, _tile_zones)

	# Determine initial starting zone from mission setupTokens
	active_survivor_zone = ""
	for tok in mission.get("setupTokens", []):
		var ttype := str(tok.get("type", "")).to_lower()
		var tnote := str(tok.get("note", "")).to_lower()
		if (ttype == "start" or "start" in tnote) and tok.get("zoneId", null) != null:
			var zid := str(tok.get("zoneId"))
			if graph.zones.has(zid):
				active_survivor_zone = zid
				break
	if active_survivor_zone.is_empty():
		for zid in graph.zones:
			if graph.zones[zid]["type"] == "STREET":
				active_survivor_zone = zid
				break

	var pack_tokens := DataRegistry.get_pack_tokens(pack_id)
	for tid in pack_tokens:
		var tinfo: Dictionary = pack_tokens[tid]
		var tex := DataRegistry.load_texture_by_res_path(tinfo.get("image"))
		if tex:
			_token_textures[tid] = {"tex": tex, "meta": tinfo}

	for c in DataRegistry.get_pack_characters(pack_id):
		var tex := DataRegistry.load_texture_by_res_path(c.get("standee"))
		if tex and _survivor_textures.size() < 4:
			_survivor_textures.append({"id": c.get("id"), "name": c.get("name"), "tex": tex})

	for z in DataRegistry.get_pack_zombies(pack_id):
		var tex := DataRegistry.load_texture_by_res_path(z.get("standee"))
		if tex:
			_zombie_textures.append({"id": z.get("id"), "name": z.get("name"), "category": z.get("category"), "tex": tex})

	queue_redraw()


func set_movement_preview(p_reachable: Dictionary, p_pending_dest: String = "") -> void:
	reachable_zones = p_reachable
	pending_dest_zone = p_pending_dest
	queue_redraw()


func set_2p_ownership(p_is_2p: bool, p_active_pid: String, p_owners: Array[String], p_active_idx: int = 0) -> void:
	is_2p_mode = p_is_2p
	active_player_id = p_active_pid
	survivor_owners = p_owners.duplicate()
	active_survivor_index = p_active_idx
	queue_redraw()


func get_loaded_survivors() -> Array[Dictionary]:
	return _survivor_textures


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag:
		_pan_offset += event.relative
		queue_redraw()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_dragging = true
				_press_pos = event.position
			else:
				_dragging = false
				if event.position.distance_to(_press_pos) < 12.0:
					_handle_tap(event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom = clampf(_zoom * 1.1, 0.5, 2.2)
			queue_redraw()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom = clampf(_zoom / 1.1, 0.5, 2.2)
			queue_redraw()
	elif event is InputEventMouseMotion and _dragging:
		_pan_offset += event.relative
		queue_redraw()


func _handle_tap(screen_pos: Vector2) -> void:
	if graph == null:
		return
	var tf := _compute_board_transform()
	var sc: float = tf["scale"]
	var orig: Vector2 = tf["origin"]
	var world_norm := (screen_pos - orig) / (TILE_PX * sc)
	var col := int(floor(world_norm.x))
	var row := int(floor(world_norm.y))
	var local_pt := Vector2(world_norm.x - float(col), world_norm.y - float(row))
	for inst in graph.tile_instances:
		if int(inst["col"]) == col and int(inst["row"]) == row:
			var hit_zone := graph.find_zone_at_norm_point(str(inst["tileCode"]), local_pt)
			if not hit_zone.is_empty():
				zone_tapped.emit(hit_zone)
				return


func _compute_board_transform() -> Dictionary:
	var board_w := float(_board_cols) * TILE_PX
	var board_h := float(_board_rows) * TILE_PX
	var avail := size
	if board_w <= 0.0 or board_h <= 0.0 or avail.x <= 0.0 or avail.y <= 0.0:
		return {"scale": 1.0, "origin": Vector2.ZERO}
	var fit_scale := minf((avail.x - 16.0) / board_w, (avail.y - 16.0) / board_h) * _zoom
	var origin := (avail - Vector2(board_w, board_h) * fit_scale) * 0.5 + _pan_offset
	return {"scale": fit_scale, "origin": origin}


func _world_to_screen(world_norm: Vector2, tf: Dictionary) -> Vector2:
	return tf["origin"] + world_norm * TILE_PX * float(tf["scale"])


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.10, 1.0))
	if mission.is_empty() or graph == null:
		return

	var tf := _compute_board_transform()
	var sc: float = tf["scale"]
	var orig: Vector2 = tf["origin"]
	var tile_map_layout: Dictionary = {}

	# 1. Draw real map tiles
	for entry in mission.get("tileLayout", []):
		var tcode := str(entry.get("tile", ""))
		var col := int(entry.get("col", 0))
		var row := int(entry.get("row", 0))
		var rot_deg := int(entry.get("rotationDeg", 0))
		tile_map_layout[tcode] = entry

		var tile_top_left := orig + Vector2(float(col) * TILE_PX, float(row) * TILE_PX) * sc
		var tile_draw_size := Vector2(TILE_PX * sc, TILE_PX * sc)
		var tile_center := tile_top_left + tile_draw_size * 0.5

		if _tile_textures.has(tcode):
			draw_set_transform(tile_center, deg_to_rad(float(rot_deg)), Vector2.ONE)
			draw_texture_rect(_tile_textures[tcode], Rect2(-tile_draw_size * 0.5, tile_draw_size), false)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_rect(Rect2(tile_top_left, tile_draw_size), Color(0.28, 0.10, 0.14, 1.0), true)
			draw_string(ThemeDB.fallback_font, tile_top_left + Vector2(12, 28), "MISSING TILE: " + tcode, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.85, 0.4))

		draw_rect(Rect2(tile_top_left, tile_draw_size), Color(0.85, 0.9, 1.0, 0.3), false, 1.5)

	# 2. Draw canonical zone polygons + reachable movement highlights + AP cost badges
	for zid in graph.zones:
		var z: Dictionary = graph.zones[zid]
		var poly_rot: PackedVector2Array = z["polygonRot"]
		if poly_rot.size() < 3:
			continue
		var tile_tl := orig + Vector2(float(z["col"]) * TILE_PX, float(z["row"]) * TILE_PX) * sc
		var tile_sz := Vector2(TILE_PX * sc, TILE_PX * sc)
		var screen_pts := PackedVector2Array()
		for p in poly_rot:
			screen_pts.append(tile_tl + p * tile_sz)

		# Highlight reachable zones (green tint) and pending destination (bright amber-green)
		if reachable_zones.has(zid):
			var is_pending: bool = (str(zid) == pending_dest_zone)
			var fill_col := Color(0.20, 0.88, 0.45, 0.38) if is_pending else Color(0.18, 0.78, 0.55, 0.24)
			var border_col := Color(0.98, 0.92, 0.25, 0.95) if is_pending else Color(0.25, 0.95, 0.60, 0.9)
			draw_colored_polygon(screen_pts, fill_col)
			var closed := screen_pts.duplicate()
			closed.append(screen_pts[0])
			draw_polyline(closed, border_col, 2.5 if is_pending else 2.0, true)
		elif _show_zones:
			var closed := screen_pts.duplicate()
			closed.append(screen_pts[0])
			var col_line := Color(0.25, 0.85, 1.0, 0.42) if z["type"] == "STREET" else Color(1.0, 0.62, 0.25, 0.42)
			draw_polyline(closed, col_line, 1.2, true)

		# Draw polygon holes explicitly (cutouts never filled)
		for hole in z["holesRot"]:
			if hole.size() >= 3:
				var hpts := PackedVector2Array()
				for hp in hole:
					hpts.append(tile_tl + hp * tile_sz)
				hpts.append(hpts[0])
				draw_polyline(hpts, Color(1.0, 0.25, 0.65, 0.85), 1.8, true)

	# 3. Draw selected movement path preview line
	if not pending_dest_zone.is_empty() and reachable_zones.has(pending_dest_zone):
		var path_ids: Array = reachable_zones[pending_dest_zone]["path"]
		if path_ids.size() >= 2:
			var path_pts := PackedVector2Array()
			for pid in path_ids:
				if graph.zones.has(pid):
					path_pts.append(_world_to_screen(graph.zones[pid]["worldCentroid"], tf))
			draw_polyline(path_pts, Color(1.0, 0.92, 0.22, 0.95), 4.0, true)
			for pt in path_pts:
				draw_circle(pt, 5.5, Color(1.0, 0.92, 0.22, 1.0))

	# 4. Draw AP cost badges on all reachable zones
	for zid in reachable_zones:
		var z: Dictionary = graph.zones[zid]
		var c_screen := _world_to_screen(z["worldCentroid"], tf)
		var ap_cost: int = reachable_zones[zid]["apCost"]
		var badge_rect := Rect2(c_screen - Vector2(22, 11), Vector2(44, 22))
		var bg := Color(0.95, 0.78, 0.15, 0.95) if zid == pending_dest_zone else Color(0.08, 0.45, 0.28, 0.92)
		var fg := Color(0.05, 0.07, 0.10, 1.0) if zid == pending_dest_zone else Color(0.95, 1.0, 0.95, 1.0)
		draw_rect(badge_rect, bg, true)
		draw_rect(badge_rect, Color(1, 1, 1, 0.75), false, 1.2)
		draw_string(ThemeDB.fallback_font, c_screen + Vector2(-14, 5), "%d AP" % ap_cost, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, fg)

	# 5. Draw real repaired setup tokens (with clear uncertain / null badges)
	var zombie_anchor_positions: Array[Vector2] = []
	for tok in mission.get("setupTokens", []):
		var tcode := str(tok.get("tile", ""))
		if not tile_map_layout.has(tcode):
			continue
		var entry: Dictionary = tile_map_layout[tcode]
		var col := int(entry.get("col", 0))
		var row := int(entry.get("row", 0))
		var rot_deg := int(entry.get("rotationDeg", 0))
		var xy: Array = tok.get("approxTileXY", [0.5, 0.5])
		var norm_pt := PolygonMath.rotate_norm_point(Vector2(float(xy[0]), float(xy[1])), rot_deg)
		var world_pt := orig + (Vector2(float(col), float(row)) + norm_pt) * TILE_PX * sc

		var tok_type := str(tok.get("type", "other")).to_lower()
		var tok_color := str(tok.get("color", "")).to_lower()
		var tok_note := str(tok.get("note", "")).to_lower()
		if tok_type == "spawn" or "fatty" in tok_note or "walker" in tok_note:
			zombie_anchor_positions.append(world_pt)

		var tex := _resolve_token_texture(tok_type, tok_color)
		var icon_sz := clampf(28.0 * sc, 18.0, 38.0)
		var rect := Rect2(world_pt - Vector2(icon_sz, icon_sz) * 0.5, Vector2(icon_sz, icon_sz))
		if tex != null:
			draw_texture_rect(tex, rect, false)
		else:
			draw_rect(rect, Color(0.85, 0.35, 0.2, 0.9), true)
			draw_rect(rect, Color.WHITE, false, 1.2)
			draw_string(ThemeDB.fallback_font, world_pt + Vector2(-8, 4), tok_type.left(3).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)

		var is_uncertain := bool(tok.get("uncertain", false))
		var is_null_zone: bool = tok.get("zoneId", null) == null
		if is_uncertain or is_null_zone:
			var badge_col := Color(1.0, 0.78, 0.15, 0.95) if not is_null_zone else Color(1.0, 0.35, 0.35, 0.95)
			draw_arc(world_pt, icon_sz * 0.62, 0.0, TAU, 18, badge_col, 2.0, true)
			draw_string(ThemeDB.fallback_font, world_pt + Vector2(icon_sz * 0.32, -icon_sz * 0.32), "NULL" if is_null_zone else "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, badge_col)

	# 6. Draw real survivor standees in non-overlapping 2x2 grid + clear ACTIVE halo & P1/P2 multi-cue badges
	var standee_h := clampf(50.0 * sc, 34.0, 64.0)
	var start_pos := _world_to_screen(graph.zones[active_survivor_zone]["worldCentroid"], tf) if graph.zones.has(active_survivor_zone) else orig + Vector2(TILE_PX * 0.5, TILE_PX * 0.5) * sc
	var grid_offsets: Array[Vector2] = [
		Vector2(-standee_h * 0.52, -standee_h * 0.24),
		Vector2(standee_h * 0.52, -standee_h * 0.24),
		Vector2(-standee_h * 0.52, standee_h * 0.40),
		Vector2(standee_h * 0.52, standee_h * 0.40),
	]
	for i in range(_survivor_textures.size()):
		var tex: Texture2D = _survivor_textures[i]["tex"]
		var aspect := float(tex.get_width()) / maxf(1.0, float(tex.get_height()))
		var sz := Vector2(standee_h * aspect, standee_h)
		var pos: Vector2 = start_pos + grid_offsets[i % grid_offsets.size()]
		var is_active: bool = (i == active_survivor_index) if is_2p_mode else (i == 0)

		if is_2p_mode:
			var owner_id: String = survivor_owners[i] if i < survivor_owners.size() else "p1"
			var owner_col: Color = Color(0.22, 0.74, 0.97, 1.0) if owner_id == "p1" else Color(0.96, 0.45, 0.71, 1.0)
			var badge_txt: String = "P1" if owner_id == "p1" else "P2"
			var is_mine: bool = (owner_id == active_player_id)
			var tint: Color = Color(1.0, 1.0, 1.0, 1.0) if is_mine else Color(0.75, 0.78, 0.85, 0.72)

			# Owner ring (color cue) + active gold halo
			if is_active:
				draw_circle(pos + Vector2(0, 2), standee_h * 0.42, Color(0.98, 0.84, 0.20, 0.34))
				draw_arc(pos + Vector2(0, 2), standee_h * 0.42, 0.0, TAU, 24, Color(1.0, 0.88, 0.25, 0.98), 2.8, true)
			draw_arc(pos + Vector2(0, 2), standee_h * 0.35, 0.0, TAU, 24, owner_col, 2.2, true)
			draw_texture_rect(tex, Rect2(pos - Vector2(sz.x * 0.5, sz.y * 0.78), sz), false, tint)

			# Explicit P1/P2 text badge (plus ACT on active standee — NEVER color-only!)
			var lbl: String = (badge_txt + " ACT") if is_active else badge_txt
			var bw: float = 48.0 if is_active else 26.0
			var tag_rect := Rect2(pos + Vector2(-bw * 0.5, 6), Vector2(bw, 15))
			draw_rect(tag_rect, owner_col, true)
			draw_rect(tag_rect, Color(1.0, 0.92, 0.35, 1.0) if is_active else Color(0.05, 0.07, 0.10, 0.9), false, 1.4)
			draw_string(ThemeDB.fallback_font, tag_rect.position + Vector2(4, 12), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.04, 0.06, 0.09, 1.0))
		else:
			# 1P Solo mode: exact Step 5 rendering preserved
			if is_active:
				draw_circle(pos + Vector2(0, 2), standee_h * 0.38, Color(0.98, 0.84, 0.20, 0.32))
				draw_arc(pos + Vector2(0, 2), standee_h * 0.38, 0.0, TAU, 24, Color(1.0, 0.88, 0.25, 0.98), 2.5, true)
			draw_texture_rect(tex, Rect2(pos - Vector2(sz.x * 0.5, sz.y * 0.78), sz), false)
			if is_active:
				var tag_rect := Rect2(pos + Vector2(-18, 6), Vector2(36, 14))
				draw_rect(tag_rect, Color(0.98, 0.84, 0.20, 0.95), true)
				draw_string(ThemeDB.fallback_font, pos + Vector2(-14, 17), "ACT", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.05, 0.07, 0.1, 1))

	if _survivor_textures.size() > 1:
		var cnt_rect := Rect2(start_pos + Vector2(standee_h * 0.62, -standee_h * 0.65), Vector2(30, 16))
		draw_rect(cnt_rect, Color(0.10, 0.22, 0.38, 0.92), true)
		draw_rect(cnt_rect, Color(0.65, 0.85, 1.0, 0.85), false, 1.0)
		draw_string(ThemeDB.fallback_font, cnt_rect.position + Vector2(5, 12), "x%d" % _survivor_textures.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 1))

	# 7. Draw real zombie standees
	for j in range(mini(_zombie_textures.size(), zombie_anchor_positions.size())):
		var tex: Texture2D = _zombie_textures[j]["tex"]
		var aspect := float(tex.get_width()) / maxf(1.0, float(tex.get_height()))
		var z_h := standee_h * 0.88
		var sz := Vector2(z_h * aspect, z_h)
		var pos := zombie_anchor_positions[j] + Vector2(14.0, 6.0)
		draw_texture_rect(tex, Rect2(pos - Vector2(sz.x * 0.5, sz.y * 0.85), sz), false)


func _resolve_token_texture(tok_type: String, tok_color: String) -> Texture2D:
	for tid in _token_textures:
		var entry: Dictionary = _token_textures[tid]
		var meta: Dictionary = entry["meta"]
		var cat := str(meta.get("category", "")).to_lower()
		var nm := str(meta.get("name", "")).to_lower()
		if tok_type == "door" and cat == "door":
			if tok_color.is_empty() or tok_color in nm:
				return entry["tex"]
		elif tok_type == "spawn" and (cat == "spawn" or "spawn" in nm):
			if tok_color.is_empty() or tok_color in nm:
				return entry["tex"]
		elif tok_type == "objective" and (cat == "objective" or "objective" in nm or "obj" in nm):
			if tok_color.is_empty() or tok_color in nm:
				return entry["tex"]
		elif tok_type == "exit" and ("exit" in nm or cat == "exit"):
			return entry["tex"]
		elif tok_type == "vault" and ("vault" in nm or cat == "vault"):
			return entry["tex"]
	for tid in _token_textures:
		var entry: Dictionary = _token_textures[tid]
		if str(entry["meta"].get("category", "")).to_lower() == tok_type:
			return entry["tex"]
	return null
