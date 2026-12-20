class_name ZombieAI
extends RefCounted
## Pure-logic Zombie AI, Noise, LOS, Zone-Graph Pathfinding & Combat Damage Rules (Step 3).
## Zero Node dependency. Uses custom BFS/Dijkstra on MovementGraph (NOT Godot NavigationServer2D,
## because Zombicide uses discrete zone topology with asymmetric rules like Ledge/Bank,
## closed doors, barbed-wire pile-up, and Abomination destruction).

const IMPLEMENTED_TYPES := {
	"walker": {"actions": 1, "damage": 1, "minDamage": 1, "xp": 1, "role": "STANDARD"},
	"runner": {"actions": 2, "damage": 1, "minDamage": 1, "xp": 1, "role": "FAST_2_ACTIONS"},
	"fatty": {"actions": 1, "damage": 1, "minDamage": 2, "xp": 1, "role": "ARMORED_TOUGHNESS_2"},
	"abomination": {"actions": 1, "damage": 1, "minDamage": 3, "xp": 5, "role": "BOSS_IGNORE_ARMOR_DESTROY_WIRE", "ignoreArmor": true},
	"necromancer": {"actions": 1, "damage": 1, "minDamage": 1, "xp": 1, "role": "NECROMANCER_FLEE_SPAWN"},
}

const UNIMPLEMENTED_SPECIAL_TYPES := [
	"spectral", "wolfz", "ratz", "crowz", "skinner", "toxic", "berserker", "seeker"
]


static func get_behavior_profile(zombie_type: String) -> Dictionary:
	var key := zombie_type.to_lower().strip_edges()
	if IMPLEMENTED_TYPES.has(key):
		var prof: Dictionary = IMPLEMENTED_TYPES[key].duplicate(true)
		prof["implemented"] = true
		prof["type"] = key
		return prof
	for sp in UNIMPLEMENTED_SPECIAL_TYPES:
		if key.contains(sp):
			return {
				"implemented": false,
				"type": key,
				"status": "UNIMPLEMENTED_ZOMBIE_BEHAVIOR:" + sp.to_upper(),
				"note": "Explicitly marked unimplemented; NEVER silently treated as Walker."
			}
	return {
		"implemented": false,
		"type": key,
		"status": "UNIMPLEMENTED_ZOMBIE_BEHAVIOR:UNKNOWN_" + key.to_upper(),
		"note": "Unknown zombie type; NEVER silently treated as Walker."
	}


## Computes total noise per zone:
##   1 base noise per living survivor + temporary noise tokens (cleared at end of round).
static func compute_zone_noise(survivors: Array, noise_tokens: Dictionary) -> Dictionary:
	var noise := {}
	for s in survivors:
		if bool(s.get("eliminated", false)):
			continue
		var zid := str(s.get("zoneId", ""))
		if zid.is_empty():
			continue
		noise[zid] = int(noise.get(zid, 0)) + 1
	for zid in noise_tokens:
		var extra := int(noise_tokens[zid])
		if extra > 0:
			noise[str(zid)] = int(noise.get(str(zid), 0)) + extra
	return noise


## Clears temporary noise tokens at end of round (survivor base noise persists automatically).
static func clear_round_noise_tokens(state: Dictionary) -> void:
	state["noiseTokens"] = {}


static func add_noise_token(state: Dictionary, zone_id: String, amount: int = 1) -> void:
	if not state.has("noiseTokens") or typeof(state["noiseTokens"]) != TYPE_DICTIONARY:
		state["noiseTokens"] = {}
	state["noiseTokens"][zone_id] = int(state["noiseTokens"].get(zone_id, 0)) + amount


## Multi-zone Line of Sight on MovementGraph:
## - Same zone: always visible.
## Rulebook Rectilinear Line of Sight (Classic S1 / Black Plague):
## - Same zone or direct non-LOS-blocking edge -> true.
## - Multi-zone LOS MUST travel in a straight orthogonal line (pure X or pure Y axis; NO diagonal or L-turn corner LOS).
## - Stops immediately at WALL, THICK_WALL, DOOR_CLOSED, or HEDGE.
## - Building interior rule: cannot see through a BUILDING zone into another zone behind it (max 1 zone into/out of a building).
static func has_los(graph: MovementGraph, from_id: String, to_id: String) -> bool:
	if from_id == to_id:
		return true
	if not graph.zones.has(from_id) or not graph.zones.has(to_id):
		return false

	# Direct edge check first (covers adjacent street<->building through open door, street<->street, room<->room via passage)
	var direct_idx := graph.find_edge(from_id, to_id)
	if direct_idx != -1:
		return not graph.edge_blocks_los(direct_idx)

	# Multi-zone LOS: rulebook requires straight rectilinear axis (horizontal OR vertical — NO diagonals!)
	var p_start: Vector2 = graph.zones[from_id]["worldCentroid"]
	var p_end: Vector2 = graph.zones[to_id]["worldCentroid"]
	var delta := p_end - p_start
	var dist_total := delta.length()
	if dist_total < 0.001:
		return true

	# Reject diagonal lines: either |dx| <= 0.25 (vertical corridor) or |dy| <= 0.25 (horizontal corridor)
	var is_horiz: bool = absf(delta.y) <= 0.25 and absf(delta.x) > 0.25
	var is_vert: bool = absf(delta.x) <= 0.25 and absf(delta.y) > 0.25
	if not is_horiz and not is_vert:
		return false

	# Building interior rule: two building zones that are NOT directly adjacent cannot see each other
	if graph.zones[from_id]["type"] == "BUILDING" and graph.zones[to_id]["type"] == "BUILDING":
		return false

	var dir := Vector2(signf(delta.x), 0.0) if is_horiz else Vector2(0.0, signf(delta.y))

	var visited := {from_id: true}
	var queue: Array[String] = [from_id]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		var p_cur: Vector2 = graph.zones[cur]["worldCentroid"]
		for idx in graph.adj.get(cur, []):
			if graph.edge_blocks_los(idx):
				continue
			var e: Dictionary = graph.edges[idx]
			var nxt: String = e["b"] if e["a"] == cur else e["a"]
			if visited.has(nxt):
				continue
			var p_nxt: Vector2 = graph.zones[nxt]["worldCentroid"]
			var v := p_nxt - p_start
			var proj := v.dot(dir)
			var perp := absf(v.y) if is_horiz else absf(v.x)
			if proj <= (p_cur - p_start).dot(dir) + 0.05:
				continue
			if perp > 0.25:
				continue
			if nxt == to_id:
				return true
			# Cannot look THROUGH a building zone to another zone behind it
			if graph.zones[nxt]["type"] == "BUILDING":
				continue
			visited[nxt] = true
			queue.append(nxt)
	return false


## Custom Zone-Graph BFS shortest path respecting zombie-specific rules:
## - Never clips through WALL / THICK_WALL / DOOR_CLOSED / BARRIER / RAMPART.
## - Respects Waterhole Ledge (zombie CAN enter via Ledge, CANNOT exit via Ledge -> detours to Bank).
## - Treats BARBED_WIRE as open for targeting (piles up at edge unless ABOMINATION).
static func shortest_paths_from(graph: MovementGraph, start_id: String, actor_type: String = "ZOMBIE") -> Dictionary:
	var dist := {start_id: 0}
	var first_steps := {} # target_zone -> Array[String] of tied optimal first-step zone IDs
	var queue: Array[String] = [start_id]

	while not queue.is_empty():
		var cur: String = queue.pop_front()
		var cur_d: int = dist[cur]
		for idx in graph.adj.get(cur, []):
			var e: Dictionary = graph.edges[idx]
			var nxt: String = e["b"] if e["a"] == cur else e["a"]
			var step := graph.evaluate_step(cur, nxt, actor_type)
			var can_traverse := bool(step["passable"]) or bool(step.get("zombiePathingOpen", false))
			if not can_traverse:
				continue
			var nd := cur_d + 1
			if not dist.has(nxt):
				dist[nxt] = nd
				if cur == start_id:
					first_steps[nxt] = [nxt]
				else:
					first_steps[nxt] = first_steps[cur].duplicate()
				queue.append(nxt)
			elif nd == int(dist[nxt]):
				# Record tied shortest-path first steps for even splitting!
				var cand_steps: Array = [nxt] if cur == start_id else first_steps[cur]
				for s in cand_steps:
					if not first_steps[nxt].has(s):
						first_steps[nxt].append(s)

	return {"dist": dist, "firstSteps": first_steps}


## Selects target zone(s) for a zombie group in `from_zone`:
## 1) Any living survivor in LOS -> chase visible survivor(s) (closest first; noise is ONLY used when NO survivor is in LOS!).
## 2) Else -> pick zone(s) with highest total noise on board (tie -> closest).
## Returns tied optimal first-step zone IDs so caller can split evenly & prompt player on remainder.
static func choose_target_steps(
	graph: MovementGraph,
	from_zone: String,
	survivors: Array,
	noise_tokens: Dictionary,
	actor_type: String = "ZOMBIE"
) -> Dictionary:
	var noise_map := compute_zone_noise(survivors, noise_tokens)
	var sp := shortest_paths_from(graph, from_zone, actor_type)
	var dist: Dictionary = sp["dist"]
	var first_steps: Dictionary = sp["firstSteps"]

	# 1. Check visible survivors
	var visible_zones: Array[String] = []
	for s in survivors:
		if bool(s.get("eliminated", false)):
			continue
		var sz := str(s.get("zoneId", ""))
		if sz == from_zone:
			return {"action": "ATTACK", "targetZone": from_zone, "reason": "SURVIVOR_IN_SAME_ZONE"}
		if not visible_zones.has(sz) and has_los(graph, from_zone, sz):
			visible_zones.append(sz)

	var candidate_zones: Array[String] = []
	var reason := ""
	if not visible_zones.is_empty():
		# Visible survivors take strict priority over noise anywhere on board; pick closest visible survivor(s)
		candidate_zones = visible_zones
		reason = "LOS_SURVIVOR"
	else:
		# No survivor in LOS -> highest noise zone(s) anywhere on board
		var best_n := 0
		for zid in noise_map:
			var n := int(noise_map[zid])
			if n > best_n:
				best_n = n
				candidate_zones = [str(zid)]
			elif n == best_n and n > 0:
				candidate_zones.append(str(zid))
		reason = "HIGHEST_NOISE"

	# Filter to reachable candidates and find minimum path distance
	var best_d := 999999
	var tied_targets: Array[String] = []
	for cz in candidate_zones:
		if not dist.has(cz):
			continue
		var d := int(dist[cz])
		if d < best_d:
			best_d = d
			tied_targets = [cz]
		elif d == best_d:
			tied_targets.append(cz)

	if tied_targets.is_empty():
		return {"action": "TRAPPED", "firstSteps": [], "reason": "NO_OPEN_PATH_OR_TRAPPED"}

	var step_options: Array[String] = []
	for tz in tied_targets:
		for fs in first_steps.get(tz, []):
			if not step_options.has(fs):
				step_options.append(fs)
	step_options.sort()

	return {
		"action": "MOVE",
		"reason": reason,
		"tiedTargets": tied_targets,
		"distance": best_d,
		"firstSteps": step_options,
	}


## Evenly splits `zombie_count` across `step_options`.
## If `zombie_count % k != 0`, returns `needsPlayerChoice: true` with `remainder` — NEVER guesses!
static func compute_tie_split(zombie_count: int, step_options: Array) -> Dictionary:
	var k := step_options.size()
	if k <= 0 or zombie_count <= 0:
		return {"allocations": {}, "remainder": 0, "needsPlayerChoice": false}
	var base := int(zombie_count / k)
	var rem := int(zombie_count % k)
	var alloc := {}
	for opt in step_options:
		alloc[str(opt)] = base
	return {
		"allocations": alloc,
		"remainder": rem,
		"options": step_options.duplicate(),
		"needsPlayerChoice": rem > 0,
	}


## Necromancer AI: flees toward nearest OTHER spawn zone (different from entrySpawnZone).
static func choose_necromancer_step(
	graph: MovementGraph,
	from_zone: String,
	entry_spawn_zone: String,
	active_spawn_zones: Array
) -> Dictionary:
	var sp := shortest_paths_from(graph, from_zone, "ZOMBIE")
	var dist: Dictionary = sp["dist"]
	var first_steps: Dictionary = sp["firstSteps"]
	var best_d := 999999
	var targets: Array[String] = []
	for sz in active_spawn_zones:
		var s_str := str(sz)
		if s_str == entry_spawn_zone:
			continue
		if s_str == from_zone:
			return {"action": "ESCAPE", "escapeZone": s_str}
		if dist.has(s_str):
			var d := int(dist[s_str])
			if d < best_d:
				best_d = d
				targets = [s_str]
			elif d == best_d:
				targets.append(s_str)
	if targets.is_empty():
		return {"action": "TRAPPED", "firstSteps": []}
	var opts: Array[String] = []
	for t in targets:
		for fs in first_steps.get(t, []):
			if not opts.has(fs):
				opts.append(fs)
	opts.sort()
	return {"action": "FLEE", "targets": targets, "distance": best_d, "firstSteps": opts}


## Evaluates weapon damage vs zombie toughness (e.g., Fatty minDamage=2, Abomination minDamage=3).
## Clearly reports WHY an attack failed to kill!
static func evaluate_damage_against_zombie(zombie_type: String, weapon_damage: int) -> Dictionary:
	var prof := get_behavior_profile(zombie_type)
	if not prof["implemented"]:
		return {"killed": false, "reason": prof["status"]}
	var req := int(prof["minDamage"])
	if weapon_damage < req:
		var msg := "WEAPON_DAMAGE_%d_TOO_LOW_REQUIRES_%d" % [weapon_damage, req]
		if prof["type"] == "abomination":
			msg = "ABOMINATION_IMMUNE_REQUIRES_DAMAGE_3_OR_DRAGON_FIRE"
		elif prof["type"] == "fatty":
			msg = "FATTY_IMMUNE_REQUIRES_DAMAGE_2"
		return {"killed": false, "requiredDamage": req, "reason": msg}
	var out := {"killed": true, "xp": int(prof["xp"]), "reason": "KILLED"}
	if prof["type"] == "necromancer":
		out["triggersRemoveSpawnChoice"] = true
	return out


## Applies zombie attack wounds to a survivor (eliminated when wounds >= maxHp; NEVER silently revives).
static func apply_zombie_attack(survivor: Dictionary, zombie_type: String, armor_save_rolled: bool = false) -> Dictionary:
	if bool(survivor.get("eliminated", false)):
		return {"applied": false, "reason": "ALREADY_ELIMINATED"}
	var prof := get_behavior_profile(zombie_type)
	if not prof["implemented"]:
		return {"applied": false, "reason": prof["status"]}
	var ignores_armor := bool(prof.get("ignoreArmor", false))
	if armor_save_rolled and not ignores_armor:
		return {"applied": true, "blockedByArmor": true, "wounds": int(survivor.get("wounds", 0)), "eliminated": false}
	var dmg := int(prof["damage"])
	var max_hp := int(survivor.get("maxHp", 3))
	var new_wounds := int(survivor.get("wounds", 0)) + dmg
	survivor["wounds"] = new_wounds
	var elim := new_wounds >= max_hp
	survivor["eliminated"] = elim
	return {
		"applied": true,
		"blockedByArmor": false,
		"ignoredArmor": ignores_armor,
		"wounds": new_wounds,
		"maxHp": max_hp,
		"eliminated": elim,
		"triggersMissionDefeat": elim,
	}


## Rolls actual d6 armor save using deterministic RNG (no bool shortcut!) and applies wounds.
static func roll_armor_save_and_apply(survivor: Dictionary, zombie_type: String, rng: RandomNumberGenerator, ruleset: String = "BLACK_PLAGUE") -> Dictionary:
	var prof := get_behavior_profile(zombie_type)
	if not prof["implemented"]:
		return {"applied": false, "reason": prof["status"]}
	var ignores_armor := bool(prof.get("ignoreArmor", false))
	var armor_val = survivor.get("armor", null)
	var armor_roll := 0
	var saved := false
	if ruleset != "CLASSIC_S1" and (not ignores_armor) and armor_val != null and int(armor_val) > 0:
		armor_roll = rng.randi_range(1, 6)
		saved = armor_roll >= int(armor_val)
	var res := apply_zombie_attack(survivor, zombie_type, saved)
	res["armorRoll"] = armor_roll
	res["armorTarget"] = int(armor_val) if armor_val != null else 0
	return res


## Full Zombie Phase activation loop (Step 7):
## Activates every alive zombie (Runner gets 2 actions, others 1, Necromancer flees to nearest spawn zone).
## Attacks survivors in same zone (player-selected wound target or first alive in zone; real armor roll),
## or moves 1 step toward closest visible survivor / highest noise zone.
static func run_zombie_phase(
	graph: MovementGraph,
	state: Dictionary,
	rng: RandomNumberGenerator,
	filter_type: String = "",
	wound_target_order: Array = []
) -> Dictionary:
	var events: Array[Dictionary] = []
	var survivors: Array = state.get("survivors", [])
	var noise_tokens: Dictionary = state.get("noiseTokens", {})
	var spawn_zones: Array = state.get("spawnZones", [])
	var ruleset: String = "CLASSIC_S1" if str(state.get("packId", "")).begins_with("cls_") else "BLACK_PLAGUE"
	var zombies: Array = state.get("zombies", [])

	for z in zombies:
		if bool(z.get("dead", false)):
			continue
		var ztype := str(z.get("type", "walker")).to_lower()
		if not filter_type.is_empty() and ztype != filter_type.to_lower():
			continue
		var prof := get_behavior_profile(ztype)
		if not prof["implemented"]:
			events.append({"zombieId": str(z.get("id", "")), "type": ztype, "action": "SKIPPED", "reason": prof["status"]})
			continue

		var actions: int = int(prof.get("actions", 1))
		for act_i in range(actions):
			if bool(z.get("dead", false)):
				break
			var z_zone: String = str(z.get("zoneId", ""))

			# Necromancer flees toward nearest spawn zone (excluding its spawn origin if possible)
			if ztype == "necromancer":
				var flee := choose_necromancer_step(graph, z_zone, str(z.get("originSpawnZone", "")), spawn_zones)
				if str(flee.get("action", "")) == "ESCAPE":
					z["dead"] = true
					z["escaped"] = true
					state["necromancersEscaped"] = int(state.get("necromancersEscaped", 0)) + 1
					events.append({"zombieId": str(z.get("id", "")), "type": ztype, "action": "ESCAPED", "from": z_zone})
					break
				elif str(flee.get("action", "")) == "MOVE" and not flee.get("firstSteps", []).is_empty():
					var dst: String = str(flee["firstSteps"][0])
					z["zoneId"] = dst
					events.append({"zombieId": str(z.get("id", "")), "type": ztype, "action": "FLEE_MOVE", "from": z_zone, "to": dst})
					continue

			# Check if any alive survivor is in the same zone -> ATTACK!
			var local_survs: Array = []
			for s in survivors:
				if not bool(s.get("eliminated", false)) and str(s.get("zoneId", "")) == z_zone:
					local_survs.append(s)
			if not local_survs.is_empty():
				if not wound_target_order.is_empty():
					local_survs.sort_custom(func(a, b):
						var ia := wound_target_order.find(str(a.get("id", "")))
						var ib := wound_target_order.find(str(b.get("id", "")))
						if ia == -1: ia = 999
						if ib == -1: ib = 999
						return ia < ib
					)
				var victim: Dictionary = local_survs[0]
				var atk := roll_armor_save_and_apply(victim, ztype, rng, ruleset)
				events.append({
					"zombieId": str(z.get("id", "")),
					"type": ztype,
					"action": "ATTACK",
					"zone": z_zone,
					"victimId": str(victim.get("id", "")),
					"victimName": str(victim.get("name", "")),
					"armorRoll": int(atk.get("armorRoll", 0)),
					"blockedByArmor": bool(atk.get("blockedByArmor", false)),
					"wounds": int(atk.get("wounds", 0)),
					"eliminated": bool(atk.get("eliminated", false)),
				})
				continue

			# Otherwise MOVE 1 step toward visible survivor / loudest noise zone
			var actor_kind: String = "ABOMINATION" if ztype == "abomination" else "ZOMBIE"
			var choice := choose_target_steps(graph, z_zone, survivors, noise_tokens, actor_kind)
			if str(choice.get("action", "")) == "MOVE" and not choice.get("firstSteps", []).is_empty():
				var step_dst: String = str(choice["firstSteps"][0])
				z["zoneId"] = step_dst
				events.append({
					"zombieId": str(z.get("id", "")),
					"type": ztype,
					"action": "MOVE",
					"from": z_zone,
					"to": step_dst,
					"reason": str(choice.get("reason", "")),
				})
			else:
				events.append({
					"zombieId": str(z.get("id", "")),
					"type": ztype,
					"action": "WAIT",
					"zone": z_zone,
					"reason": str(choice.get("reason", "NO_PATH")),
				})

	return {"ok": true, "events": events, "count": events.size()}

