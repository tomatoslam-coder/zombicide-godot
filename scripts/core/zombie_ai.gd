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
## - Adjacent/corridor zones: ray along open/non-LOS-blocking edges whose centroids stay collinear
##   (tolerance 0.25 tile units perpendicular), stopping immediately at WALL, THICK_WALL,
##   DOOR_CLOSED, or HEDGE.
static func has_los(graph: MovementGraph, from_id: String, to_id: String) -> bool:
	if from_id == to_id:
		return true
	if not graph.zones.has(from_id) or not graph.zones.has(to_id):
		return false

	# Direct edge check first
	var direct_idx := graph.find_edge(from_id, to_id)
	if direct_idx != -1:
		return not graph.edge_blocks_los(direct_idx)

	# Straight-line multi-zone BFS along non-LOS-blocking edges (orthogonal corridor)
	var p_start: Vector2 = graph.zones[from_id]["worldCentroid"]
	var p_end: Vector2 = graph.zones[to_id]["worldCentroid"]
	var delta := p_end - p_start
	var dist_total := delta.length()
	if dist_total < 0.001:
		return true
	var dir := delta / dist_total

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
			# Must advance toward target and stay within orthogonal corridor strip
			var v := p_nxt - p_start
			var proj := v.dot(dir)
			var perp := absf(v.cross(dir))
			if proj <= (p_cur - p_start).dot(dir) + 0.05:
				continue
			if perp > 0.35:
				continue
			if nxt == to_id:
				return true
			# Buildings limit indoor LOS to 1 zone (cannot see through multiple indoor rooms unless street)
			if graph.zones[nxt]["type"] == "BUILDING" and graph.zones[from_id]["type"] == "BUILDING":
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
## 1) Any living survivor in LOS -> pick visible survivor zone(s) with highest noise (tie -> closest).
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
		# Highest noise among visible survivor zones
		var best_n := -1
		for vz in visible_zones:
			var n := int(noise_map.get(vz, 0))
			if n > best_n:
				best_n = n
				candidate_zones = [vz]
			elif n == best_n:
				candidate_zones.append(vz)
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
