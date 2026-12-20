class_name MatchEngine
extends RefCounted
## Pure-logic Full Match State Machine (Step 7 — Single Source of Truth, zero Node dependency).
## Owns ALL survivor positions/AP/slots/HP/XP, zombies, door states, noise, finite decks,
## rulebook starting equipment, full Player -> Zombie -> Spawn -> Next Round loop,
## Undo Ring (max 10 snapshots including doorStates), and Victory/Defeat evaluation.

const MAX_UNDO_STEPS := 10
const ORANGE_SKILLS := ["+1 Free Move Action", "+1 Free Combat Action", "+1 Die: Combat"]
const RED_SKILLS := ["+1 Free Search Action", "Tough", "Slippery"]
const IMPLEMENTED_SKILLS := ["+1 Action"]


static func create_new_match(
	pack_id: String,
	selected_packs: Array,
	mission: Dictionary,
	graph: MovementGraph,
	survivors_data: Array,
	equipment_deck: Array,
	spawn_cards: Array,
	rng_seed: int,
	survivor_count: int = 0
) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed

	var is_classic: bool = pack_id.begins_with("cls_")
	var max_hp: int = 2 if is_classic else 3
	var bag_size: int = 3 if is_classic else 5

	# Determine mission survivor count (default 6 if available, or 4 for Tutorial/smaller rosters — never hardcoded max 4!)
	var target_count: int = survivor_count
	if target_count <= 0:
		var mid := str(mission.get("id", ""))
		if mid == "cls_s1_m00":
			target_count = mini(4, survivors_data.size())
		else:
			target_count = mini(6, survivors_data.size())
	if target_count <= 0:
		target_count = mini(4, survivors_data.size())

	# Build mutable finite equipment deck copy (not yet shuffled so starting cards can be cleanly extracted first)
	var eq_deck: Array = equipment_deck.duplicate()

	# Find starting zone, objectives, spawn zones, exits, initial zombies
	var start_zone := ""
	var obj_zones: Array[String] = []
	var spawn_zones: Array[String] = []
	var exit_zones: Array[String] = []
	var initial_zombies: Array[Dictionary] = []
	var z_counter: int = 0
	for tok in mission.get("setupTokens", []):
		var ttype := str(tok.get("type", "")).to_lower()
		var tnote := str(tok.get("note", "")).to_lower()
		var zid = tok.get("zoneId", null)
		if zid == null:
			continue
		var zstr := str(zid)
		if not graph.zones.has(zstr):
			continue
		if (ttype == "start" or "start" in tnote) and start_zone.is_empty():
			start_zone = zstr
		elif ttype == "objective":
			obj_zones.append(zstr)
		elif ttype == "spawn":
			if not spawn_zones.has(zstr):
				spawn_zones.append(zstr)
		elif ttype == "exit":
			if not exit_zones.has(zstr):
				exit_zones.append(zstr)
		elif ttype == "zombie" or ("walker" in tnote) or ("fatty" in tnote) or ("runner" in tnote):
			z_counter += 1
			var zt := "walker"
			if "fatty" in tnote:
				zt = "fatty"
			elif "runner" in tnote:
				zt = "runner"
			elif "abomination" in tnote:
				zt = "abomination"
			initial_zombies.append({
				"id": "z_init_%d" % z_counter,
				"type": zt,
				"zoneId": zstr,
				"dead": false,
			})

	if start_zone.is_empty():
		for zid in graph.zones:
			if graph.zones[zid]["type"] == "STREET":
				start_zone = str(zid)
				break
	if spawn_zones.is_empty():
		for zid in graph.zones:
			if str(zid) != start_zone and graph.zones[zid]["type"] == "STREET":
				spawn_zones.append(str(zid))
				break

	# Build survivors list (per-survivor independent zoneId, ap, actedDone, hp, xp, slots, skills)
	var survs: Array[Dictionary] = []
	for i in range(mini(target_count, survivors_data.size())):
		var c: Dictionary = survivors_data[i]
		var bag_arr: Array = []
		for _b in range(bag_size):
			bag_arr.append(null)
		survs.append({
			"id": str(c.get("id", "surv_%d" % i)),
			"name": str(c.get("name", "Survivor %d" % (i + 1))),
			"idCard": c.get("idCard", null),
			"standee": c.get("standee", null),
			"ownerPlayerId": "p1",
			"zoneId": start_zone,
			"ap": 3,
			"maxAp": 3,
			"actedDone": false,
			"hp": max_hp,
			"maxHp": max_hp,
			"wounds": 0,
			"armor": null,
			"xp": 0,
			"dangerLevel": "BLUE",
			"searchedThisTurn": false,
			"eliminated": false,
			"skills": [
				{"name": "+1 Action", "level": "YELLOW", "unlocked": false, "implemented": true},
			],
			"pendingSkillChoice": null,
			"pendingSkillChoices": [],
			"slots": {
				"hand1": null,
				"hand2": null,
				"body": null,
				"bag": bag_arr,
			},
		})

	# Deal official rulebook starting equipment (removes physical cards from eq_deck; NEVER deals Bag of Rice / Apples!)
	var start_log: Array[Dictionary] = _deal_starting_equipment(pack_id, mission, survs, eq_deck, rng)

	# Shuffle remaining finite equipment deck deterministically
	for i in range(eq_deck.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = eq_deck[i]
		eq_deck[i] = eq_deck[j]
		eq_deck[j] = tmp

	# Classic S1 Tutorial (cls_s1_m00) rulebook: Pistol placed on top of deck for first search!
	if str(mission.get("id", "")) == "cls_s1_m00":
		var pidx := eq_deck.find("pistol")
		if pidx != -1:
			eq_deck.remove_at(pidx)
			eq_deck.push_front("pistol")

	var parsed_win := MissionLoader.parse_victory_conditions(mission)
	var sp_state := SpawnManager.create_deck_state(spawn_cards, rng_seed + 1)

	return {
		"packId": pack_id,
		"selectedPacks": selected_packs.duplicate(),
		"missionId": str(mission.get("id", "")),
		"missionName": str(mission.get("name", "")),
		"ruleset": "CLASSIC_S1" if is_classic else "BLACK_PLAGUE",
		"mode": "SOLO",
		"activePlayerId": "p1",
		"firstPlayerIndex": 0,
		"handoffGateOpen": false,
		"handoffPrompt": "",
		"sharedDecisionOwner": "p1",
		"handsPublic": true,
		"kidModeEnabled": false,
		"crossHandoffUndoSupported": false,
		"turn": 1,
		"phase": "PLAYER",
		"status": "ACTIVE",
		"defeatOnAnyDeath": false,
		"activeSurvivorIndex": 0,
		"survivors": survs,
		"zombies": initial_zombies,
		"zombieNextId": z_counter + 1,
		"noiseTokens": {},
		"doorStates": graph.serialize_door_states(),
		"openedBuildings": {},
		"equipmentDeck": eq_deck,
		"equipmentDiscard": [],
		"startingEquipmentLog": start_log,
		"spawnState": sp_state,
		"lastDrawnSpawnCard": null, # NEVER pre-populated at match start!
		"objectiveZones": obj_zones,
		"objectivesCollected": 0,
		"spawnZones": spawn_zones,
		"exitZones": exit_zones,
		"targetKilled": false,
		"necromancersEscaped": 0,
		"victoryDef": parsed_win,
		"victorySpec": parsed_win,
		"rngSeed": rng_seed,
		"rngState": str(rng.state),
		"stepLog": ["T1 START: %s (%d survivors at %s)" % [str(mission.get("name", "")), survs.size(), start_zone]],
	}


static func _deal_starting_equipment(
	pack_id: String,
	mission: Dictionary,
	survs: Array[Dictionary],
	eq_deck: Array,
	rng: RandomNumberGenerator
) -> Array[Dictionary]:
	var log: Array[Dictionary] = []
	var mid := str(mission.get("id", ""))
	if pack_id.begins_with("cls_"):
		# Classic S1 Rulebook:
		# - M00 Tutorial: Pistol/Fire Axe/Crowbar NOT dealt at start -> everyone starts with Pan.
		# - Standard S1 Missions: 1 Pistol + remaining Pan (Fire Axe & Crowbar missing from 62-card S1 manifest -> noted transparently).
		for i in range(survs.size()):
			var item_id := "pan"
			var source := "Rulebook Starting Gear (S1 Tutorial)" if mid == "cls_s1_m00" else "Rulebook Starting Gear (S1)"
			if mid != "cls_s1_m00" and i == 0 and eq_deck.has("pistol"):
				item_id = "pistol"
			var idx := eq_deck.find(item_id)
			if idx != -1:
				eq_deck.remove_at(idx)
			survs[i]["slots"]["hand1"] = item_id
			log.append({
				"survivorId": survs[i]["id"],
				"survivorName": survs[i]["name"],
				"itemId": item_id,
				"source": source,
			})
	else:
		# Black Plague Rulebook Starting Equipment pool (finite physical cards removed from deck; NEVER Apples or Aaahh!!)
		var bp_pool: Array[String] = ["hammer", "axe", "short_sword", "short_sword", "short_bow", "mana_blast", "sword", "dagger"]
		var available: Array[String] = []
		for cand in bp_pool:
			var idx := eq_deck.find(cand)
			if idx != -1:
				available.append(cand)
				eq_deck.remove_at(idx)
			if available.size() >= survs.size():
				break
		# Shuffle starting weapons deterministically among survivors
		for i in range(available.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp: String = available[i]
			available[i] = available[j]
			available[j] = tmp
		for i in range(survs.size()):
			var item_id: String = available[i] if i < available.size() else "hammer"
			survs[i]["slots"]["hand1"] = item_id
			log.append({
				"survivorId": survs[i]["id"],
				"survivorName": survs[i]["name"],
				"itemId": item_id,
				"source": "Rulebook Starting Gear (BP Finite Deck)",
			})
	return log


static func push_undo(undo_ring: Array, state: Dictionary) -> void:
	undo_ring.append(state.duplicate(true))
	while undo_ring.size() > MAX_UNDO_STEPS:
		undo_ring.pop_front()


static func pop_undo(undo_ring: Array, graph: MovementGraph = null) -> Dictionary:
	if undo_ring.is_empty():
		return {"ok": false, "reason": "UNDO_EMPTY"}
	var prev: Dictionary = undo_ring.pop_back()
	if graph != null and prev.has("doorStates"):
		graph.restore_door_states(prev["doorStates"])
	return {"ok": true, "state": prev}


static func get_active_survivor(state: Dictionary) -> Dictionary:
	var idx := int(state.get("activeSurvivorIndex", 0))
	var survs: Array = state.get("survivors", [])
	if idx < 0 or idx >= survs.size():
		return {}
	return survs[idx]


static func get_zombie_counts_by_zone(state: Dictionary) -> Dictionary:
	var counts: Dictionary = {}
	for z in state.get("zombies", []):
		if not bool(z.get("dead", false)):
			var zid := str(z.get("zoneId", ""))
			counts[zid] = int(counts.get(zid, 0)) + 1
	return counts


static func get_team_danger_level(state: Dictionary) -> String:
	var max_xp := 0
	for s in state.get("survivors", []):
		max_xp = maxi(max_xp, int(s.get("xp", 0)))
	return CombatResolver.get_danger_level(max_xp)


## Player chooses which survivor to activate next (not hardcoded list order!).
static func select_active_survivor(state: Dictionary, surv_idx: int) -> Dictionary:
	if str(state.get("phase", "PLAYER")) != "PLAYER":
		return {"ok": false, "reason": "NOT_PLAYER_PHASE", "message": "Cannot switch survivor outside Player Phase."}
	if bool(state.get("handoffGateOpen", false)):
		return {"ok": false, "reason": "HANDOFF_GATE_LOCKED", "message": "Controls locked during handoff."}
	var survs: Array = state.get("survivors", [])
	if surv_idx < 0 or surv_idx >= survs.size():
		return {"ok": false, "reason": "INVALID_SURVIVOR", "message": "Invalid survivor index."}
	var target: Dictionary = survs[surv_idx]
	if bool(target.get("eliminated", false)):
		return {"ok": false, "reason": "SURVIVOR_ELIMINATED", "message": "%s is eliminated." % str(target["name"])}
	if bool(target.get("actedDone", false)):
		return {"ok": false, "reason": "SURVIVOR_ALREADY_DONE", "message": "%s has already finished their turn this round." % str(target["name"])}
	var chk := PassAndPlay.can_control_survivor(state, str(target["id"]))
	if not chk["ok"]:
		return chk
	state["activeSurvivorIndex"] = surv_idx
	return {"ok": true, "activeSurvivorIndex": surv_idx, "survivorName": str(target["name"])}


## Moves ONLY the single active survivor (NEVER moves teammates in the same zone!).
## Respects +1 AP per zombie leaving cost & stop-on-entering zombie zone.
static func action_move(
	state: Dictionary,
	graph: MovementGraph,
	dest_zone_id: String,
	undo_ring: Array
) -> Dictionary:
	if str(state.get("phase", "PLAYER")) != "PLAYER":
		return {"ok": false, "reason": "NOT_PLAYER_PHASE", "message": "Move only allowed in Player Phase."}
	var surv := get_active_survivor(state)
	if surv.is_empty() or bool(surv.get("eliminated", false)):
		return {"ok": false, "reason": "NO_ACTIVE_SURVIVOR", "message": "No active survivor."}
	if bool(surv.get("actedDone", false)):
		return {"ok": false, "reason": "SURVIVOR_ALREADY_DONE", "message": "%s already finished their turn." % str(surv["name"])}
	var own := PassAndPlay.can_control_survivor(state, str(surv["id"]))
	if not own["ok"]:
		return own
	var ap: int = int(surv.get("ap", 0))
	if ap <= 0:
		return {"ok": false, "reason": "INSUFFICIENT_AP", "message": "%s has 0 AP left. Tap End to finish turn." % str(surv["name"])}

	var z_counts := get_zombie_counts_by_zone(state)
	var from_z := str(surv["zoneId"])
	var reach := graph.compute_reachable(from_z, ap, "SURVIVOR", z_counts)
	if not reach.has(dest_zone_id):
		return {"ok": false, "reason": "ZONE_NOT_REACHABLE", "message": "Zone %s is not reachable with %d AP." % [dest_zone_id, ap]}

	var cost: int = int(reach[dest_zone_id]["apCost"])
	push_undo(undo_ring, state)
	surv["zoneId"] = dest_zone_id
	surv["ap"] = maxi(0, ap - cost)
	state["stepLog"].append("MOVE: %s %s -> %s (-%d AP, left=%d)" % [str(surv["name"]), from_z, dest_zone_id, cost, int(surv["ap"])])
	return {"ok": true, "from": from_z, "to": dest_zone_id, "apCost": cost, "apLeft": int(surv["ap"])}


## Make Noise action: 1 AP, adds 1 noise token in active survivor's zone.
static func action_make_noise(state: Dictionary, undo_ring: Array) -> Dictionary:
	if str(state.get("phase", "PLAYER")) != "PLAYER":
		return {"ok": false, "reason": "NOT_PLAYER_PHASE", "message": "Make Noise only allowed in Player Phase."}
	var surv := get_active_survivor(state)
	if surv.is_empty() or bool(surv.get("eliminated", false)):
		return {"ok": false, "reason": "NO_ACTIVE_SURVIVOR", "message": "No active survivor."}
	var own := PassAndPlay.can_control_survivor(state, str(surv["id"]))
	if not own["ok"]:
		return own
	var ap: int = int(surv.get("ap", 0))
	if ap < 1:
		return {"ok": false, "reason": "INSUFFICIENT_AP", "message": "Need 1 AP to Make Noise (0 AP left)."}

	push_undo(undo_ring, state)
	surv["ap"] = ap - 1
	var zid := str(surv["zoneId"])
	ZombieAI.add_noise_token(state, zid, 1)
	var total_n: int = int(ZombieAI.compute_zone_noise(state["survivors"], state["noiseTokens"]).get(zid, 0))
	state["stepLog"].append("NOISE: %s made noise at %s (total=%d, -1 AP)" % [str(surv["name"]), zid, total_n])
	return {"ok": true, "zoneId": zid, "totalNoise": total_n, "apLeft": int(surv["ap"])}


## Open Door action (Step 7 I1):
## - Checks adjacent DOOR_CLOSED edge, 1 AP, and weapon door_open rule per series/JSON.
## - Rolls weapon dice if door_open.requires_roll == true.
## - Places noise token if door_open.noisy == true.
## - Opens door in graph + state["doorStates"], spawns per-room ONLY on first open of building,
##   and records freshly drawn spawn card(s) in state["lastDrawnSpawnCard"].
static func action_open_door(
	state: Dictionary,
	graph: MovementGraph,
	edge_idx: int,
	cards_by_id: Dictionary,
	equip_by_id: Dictionary,
	undo_ring: Array
) -> Dictionary:
	if str(state.get("phase", "PLAYER")) != "PLAYER":
		return {"ok": false, "reason": "NOT_PLAYER_PHASE", "message": "Open Door only allowed in Player Phase."}
	var surv := get_active_survivor(state)
	if surv.is_empty() or bool(surv.get("eliminated", false)):
		return {"ok": false, "reason": "NO_ACTIVE_SURVIVOR", "message": "No active survivor."}
	var own := PassAndPlay.can_control_survivor(state, str(surv["id"]))
	if not own["ok"]:
		return own
	var ap: int = int(surv.get("ap", 0))
	if ap < 1:
		return {"ok": false, "reason": "INSUFFICIENT_AP", "message": "Need 1 AP to Open Door (0 AP left)."}

	var zid := str(surv["zoneId"])
	var adj_doors := graph.get_adjacent_closed_doors(zid)
	var target_door: Dictionary = {}
	for d in adj_doors:
		if int(d["edgeIdx"]) == edge_idx:
			target_door = d
			break
	if target_door.is_empty():
		return {"ok": false, "reason": "NO_ADJACENT_CLOSED_DOOR", "message": "No closed door adjacent to %s." % zid}

	# Check locked/colored special doors (only neutral/blue/green standard doors open directly; purple/keyed marked unsupported if mission requires key)
	var dcol := str(target_door.get("doorColor", "neutral")).to_lower()
	if dcol == "purple":
		return {"ok": false, "reason": "LOCKED_DOOR_UNSUPPORTED", "message": "Locked purple door requires mission key (not yet automated)."}

	# Check weapon door_open rule from equipped hand1/hand2
	var ruleset := str(state.get("ruleset", "BLACK_PLAGUE"))
	var door_weapon: Dictionary = {}
	var door_cfg: Dictionary = {}
	for slot_k in ["hand1", "hand2"]:
		var iid = surv["slots"].get(slot_k, null)
		if iid == null:
			continue
		var item: Dictionary = equip_by_id.get(str(iid), {})
		var do_info = item.get("door_open", null)
		if do_info is Dictionary and bool(do_info.get("can_open", false)):
			door_weapon = item
			door_cfg = do_info
			break
		# Classic S1 fallback for crowbar/axe/chainsaw if present in manifest without door_open dict
		if ruleset == "CLASSIC_S1":
			var low_id := str(iid).to_lower()
			if ("crowbar" in low_id) or ("axe" in low_id) or ("chainsaw" in low_id) or ("pan" in low_id):
				# Note: Pan CANNOT open doors in S1; only Crowbar/Axe/Chainsaw can!
				if not ("pan" in low_id):
					door_weapon = item
					door_cfg = {"can_open": true, "noisy": not ("crowbar" in low_id), "requires_roll": false}
					break

	if door_weapon.is_empty():
		return {
			"ok": false,
			"reason": "MISSING_DOOR_OPEN_WEAPON",
			"message": "Need a door-opening weapon in Hand (e.g. Axe/Hammer/Sword/Dagger in BP, Crowbar/Fire Axe in S1).",
		}

	push_undo(undo_ring, state)
	surv["ap"] = ap - 1

	var rng := RandomNumberGenerator.new()
	rng.seed = int(state.get("rngSeed", 1))
	var rng_s := str(state.get("rngState", ""))
	if not rng_s.is_empty():
		rng.state = int(rng_s)

	var noisy := bool(door_cfg.get("noisy", true))
	if noisy:
		ZombieAI.add_noise_token(state, zid, 1)

	# Some BP weapons (Hammer/Sword/Dagger) require rolling weapon dice >= accuracy to break door
	var roll_needed := bool(door_cfg.get("requires_roll", false))
	var door_rolls: Array[int] = []
	if roll_needed:
		var d_cnt := maxi(1, int(door_weapon.get("dice", 1)))
		var acc := int(door_weapon.get("accuracy", 4))
		var opened := false
		for _ri in range(d_cnt):
			var r := rng.randi_range(1, 6)
			door_rolls.append(r)
			if r >= acc:
				opened = true
		state["rngState"] = str(rng.state)
		if not opened:
			state["stepLog"].append("OPEN DOOR FAILED: %s rolled %s (need %d+, noisy=%s, -1 AP)" % [
				str(surv["name"]), str(door_rolls), acc, str(noisy)
			])
			return {
				"ok": true,
				"opened": false,
				"rolls": door_rolls,
				"noisy": noisy,
				"spawnEvents": [],
				"message": "Door held! Rolled %s (need %d+). Noise added." % [str(door_rolls), acc],
			}

	var opened_b: Dictionary = state.get("openedBuildings", {})
	var open_res := graph.open_door(edge_idx, opened_b, zid)
	state["openedBuildings"] = opened_b
	state["doorStates"] = graph.serialize_door_states()
	state["rngState"] = str(rng.state)

	# Spawn per-room for newly opened building (NEVER re-spawns on 2nd door!)
	var spawn_rooms: Array = open_res.get("spawnRooms", [])
	var danger := get_team_danger_level(state).to_lower()
	var spawn_events: Array[Dictionary] = []
	if not spawn_rooms.is_empty():
		var saved_idx: int = int(state["spawnState"].get("activeSpawnIndex", 0))
		state["spawnState"]["activeSpawnIndex"] = 0
		for _r_i in range(spawn_rooms.size()):
			var step_ev := SpawnManager.step_next_spawn_zone(state["spawnState"], spawn_rooms, danger, cards_by_id)
			for ev in step_ev.get("events", []):
				spawn_events.append(ev)
				_place_spawned_zombies(state, ev)
		state["spawnState"]["activeSpawnIndex"] = saved_idx

	state["stepLog"].append("OPEN DOOR: %s opened edge %d -> rooms spawned: %d (%d events)" % [
		str(surv["name"]), edge_idx, spawn_rooms.size(), spawn_events.size()
	])
	return {
		"ok": true,
		"opened": true,
		"rolls": door_rolls,
		"noisy": noisy,
		"spawnRooms": spawn_rooms,
		"spawnEvents": spawn_events,
		"message": "Door opened! %d room(s) spawned." % spawn_rooms.size(),
	}


static func _place_spawned_zombies(state: Dictionary, ev: Dictionary) -> void:
	var card_id := str(ev.get("cardId", ""))
	if not card_id.is_empty():
		state["lastDrawnSpawnCard"] = ev.duplicate(true)
	var etype := str(ev.get("type", ""))
	if etype == "SPAWN" or etype == "NECROMANCER_SPAWN":
		var z_zone := str(ev.get("zoneId", ""))
		var z_type := str(ev.get("zombieType", "walker")).to_lower()
		var cnt := int(ev.get("count", 0))
		for _i in range(cnt):
			var nid := int(state.get("zombieNextId", 1))
			state["zombieNextId"] = nid + 1
			state["zombies"].append({
				"id": "z_%d" % nid,
				"type": z_type,
				"zoneId": z_zone,
				"dead": false,
			})
		if etype == "NECROMANCER_SPAWN":
			# Rulebook: Necromancer adds a new spawn zone at its entry point!
			if not z_zone.is_empty() and not state["spawnZones"].has(z_zone):
				state["spawnZones"].append(z_zone)


## Attack action: 1 AP, validates weapon, checks range/LOS, resolves dice, adds noise if noisy, awards XP.
static func action_attack(
	state: Dictionary,
	graph: MovementGraph,
	slot_name: String,
	target_zone_id: String,
	equip_by_id: Dictionary,
	undo_ring: Array,
	target_options: Dictionary = {}
) -> Dictionary:
	if str(state.get("phase", "PLAYER")) != "PLAYER":
		return {"ok": false, "reason": "NOT_PLAYER_PHASE", "message": "Attack only allowed in Player Phase."}
	var surv := get_active_survivor(state)
	if surv.is_empty() or bool(surv.get("eliminated", false)):
		return {"ok": false, "reason": "NO_ACTIVE_SURVIVOR", "message": "No active survivor."}
	var own := PassAndPlay.can_control_survivor(state, str(surv["id"]))
	if not own["ok"]:
		return own
	var ap: int = int(surv.get("ap", 0))
	if ap < 1:
		return {"ok": false, "reason": "INSUFFICIENT_AP", "message": "Need 1 AP to Attack (0 AP left)."}

	var wid = surv["slots"].get(slot_name, null)
	if wid == null:
		return {"ok": false, "reason": "NO_WEAPON_IN_SLOT", "message": "No weapon equipped in %s." % slot_name}
	var weapon: Dictionary = equip_by_id.get(str(wid), {}).duplicate(true)
	var other_slot := "hand2" if slot_name == "hand1" else "hand1"
	var owid = surv["slots"].get(other_slot, null)
	var offhand: Dictionary = equip_by_id.get(str(owid), {}).duplicate(true) if owid != null else {}

	var from_z := str(surv["zoneId"])
	var has_los := ZombieAI.has_los(graph, from_z, target_zone_id)
	var sp := ZombieAI.shortest_paths_from(graph, from_z, "SURVIVOR")
	var dist := 0 if from_z == target_zone_id else int(sp["dist"].get(target_zone_id, 99))

	var z_in_target: Array = []
	for z in state.get("zombies", []):
		if not bool(z.get("dead", false)) and str(z.get("zoneId", "")) == target_zone_id:
			z_in_target.append(z)
	if z_in_target.is_empty():
		return {"ok": false, "reason": "NO_TARGETS_IN_ZONE", "message": "No zombies in target zone %s." % target_zone_id}

	var s_in_target: Array = []
	for s in state.get("survivors", []):
		if not bool(s.get("eliminated", false)) and str(s.get("zoneId", "")) == target_zone_id:
			s_in_target.append(s)

	var ruleset := str(state.get("ruleset", "BLACK_PLAGUE"))
	# Validate first before pushing undo
	var pre_val := CombatResolver.validate_weapon(weapon)
	if not pre_val["ok"]:
		return {"ok": false, "reason": pre_val["reason"], "message": "Weapon unavailable: %s" % str(pre_val["reason"])}

	push_undo(undo_ring, state)
	var res := CombatResolver.resolve_attack(
		surv, weapon, offhand, target_zone_id, dist, has_los,
		z_in_target, s_in_target, ruleset,
		int(state.get("rngSeed", 1)), str(state.get("rngState", "")),
		target_options
	)
	if not res["ok"]:
		pop_undo(undo_ring, graph)
		return {"ok": false, "reason": res["reason"], "message": "Attack failed: %s" % str(res["reason"])}

	surv["ap"] = ap - 1
	state["rngState"] = str(res["rngState"])
	if bool(res.get("noisy", false)):
		ZombieAI.add_noise_token(state, from_z, 1)

	var xp_gained := int(res.get("xpGained", 0))
	if xp_gained > 0:
		award_xp_and_check_level(state, surv, xp_gained)

	for k in res.get("killed", []):
		if str(k.get("type", "")) == "abomination":
			state["targetKilled"] = true

	state["stepLog"].append("ATTACK: %s (%s) rolls=%s killed=%d (+%d XP)" % [
		str(surv["name"]), str(weapon.get("name", wid)), str(res["diceRolls"]), res["killed"].size(), xp_gained
	])
	check_match_end(state)
	return res


## Awards XP, recalculates Danger Level, applies Yellow +1 Action, and queues Orange/Red skill choices (FIFO — never overwrites!).
static func award_xp_and_check_level(state: Dictionary, survivor: Dictionary, xp_delta: int) -> Dictionary:
	var old_xp := int(survivor.get("xp", 0))
	var old_lvl := CombatResolver.get_danger_level(old_xp)
	var new_xp := old_xp + xp_delta
	survivor["xp"] = new_xp
	var new_lvl := CombatResolver.get_danger_level(new_xp)
	survivor["dangerLevel"] = new_lvl

	var unlocked_events: Array[String] = []
	var order := ["BLUE", "YELLOW", "ORANGE", "RED"]
	var old_i := order.find(old_lvl)
	var new_i := order.find(new_lvl)
	if not survivor.has("pendingSkillChoices"):
		survivor["pendingSkillChoices"] = []

	for lvl_i in range(old_i + 1, new_i + 1):
		var lvl: String = order[lvl_i]
		if lvl == "YELLOW":
			survivor["maxAp"] = int(survivor.get("maxAp", 3)) + 1
			survivor["ap"] = int(survivor.get("ap", 0)) + 1
			for sk in survivor.get("skills", []):
				if str(sk.get("level", "")) == "YELLOW":
					sk["unlocked"] = true
			unlocked_events.append("YELLOW_UNLOCKED:+1_ACTION")
		elif lvl == "ORANGE":
			var raw_o: Array = survivor.get("skillIds", {}).get("orange", [])
			var src_o: Array = raw_o if not raw_o.is_empty() else ORANGE_SKILLS
			var opts: Array[Dictionary] = []
			for sk in src_o:
				opts.append({"name": str(sk), "implemented": IMPLEMENTED_SKILLS.has(str(sk))})
			var entry := {"level": "ORANGE", "options": opts}
			survivor["pendingSkillChoices"].append(entry)
			unlocked_events.append("ORANGE_SKILL_CHOICE_PENDING")
		elif lvl == "RED":
			var raw_r: Array = survivor.get("skillIds", {}).get("red", [])
			var src_r: Array = raw_r if not raw_r.is_empty() else RED_SKILLS
			var opts: Array[Dictionary] = []
			for sk in src_r:
				opts.append({"name": str(sk), "implemented": IMPLEMENTED_SKILLS.has(str(sk))})
			var entry := {"level": "RED", "options": opts}
			survivor["pendingSkillChoices"].append(entry)
			unlocked_events.append("RED_SKILL_CHOICE_PENDING")

	# Maintain backward-compatible singular pointer & legacy pendingLevelChoice list
	survivor["pendingSkillChoice"] = survivor["pendingSkillChoices"][0] if not survivor["pendingSkillChoices"].is_empty() else null
	if not survivor["pendingSkillChoices"].is_empty():
		var head_opts: Array = []
		for o in survivor["pendingSkillChoices"][0].get("options", []):
			head_opts.append(str(o.get("name", "")))
		survivor["pendingLevelChoice"] = head_opts
	else:
		survivor["pendingLevelChoice"] = []
	if not survivor.has("unlockedSkills"):
		survivor["unlockedSkills"] = []
	if new_lvl != "BLUE" and not survivor["unlockedSkills"].has("plus_1_action"):
		survivor["unlockedSkills"].append("plus_1_action")

	state["stepLog"].append("%s +%d XP -> %d (%s)" % [str(survivor.get("name", "")), xp_delta, new_xp, new_lvl])
	return {"oldLevel": old_lvl, "newLevel": new_lvl, "leveledUp": (new_i > old_i), "events": unlocked_events}


static func choose_level_skill(state: Dictionary, survivor: Dictionary, skill_id: String) -> Dictionary:
	var q: Array = survivor.get("pendingSkillChoices", [])
	var pending = q[0] if not q.is_empty() else survivor.get("pendingSkillChoice", null)
	if pending == null:
		return {"ok": false, "reason": "NO_PENDING_SKILL_CHOICE"}
	var is_impl := IMPLEMENTED_SKILLS.has(skill_id)
	var skill_entry := {
		"name": skill_id,
		"level": str(pending["level"]),
		"unlocked": true,
		"implemented": is_impl,
		"note": "IMPLEMENTED" if is_impl else "UNIMPLEMENTED_SKILL_TAGGED",
	}
	if not survivor.has("skills"):
		survivor["skills"] = []
	survivor["skills"].append(skill_entry)
	if not survivor.has("unlockedSkills"):
		survivor["unlockedSkills"] = []
	survivor["unlockedSkills"].append(skill_id)
	if not q.is_empty():
		q.pop_front()
	survivor["pendingSkillChoice"] = q[0] if not q.is_empty() else null
	survivor["pendingLevelChoice"] = []
	state["stepLog"].append("%s chose %s skill '%s' (implemented=%s)" % [
		str(survivor["name"]), str(pending["level"]), skill_id, str(is_impl)
	])
	return {"ok": true, "skill": skill_entry, "implemented": is_impl}


## Search Action (1 AP):
## - Requires BUILDING zone with canSpawn/searchable == true, ZERO zombies in zone, 1/turn per survivor.
## - Reshuffles equipmentDiscard when equipmentDeck is empty!
## - Returns overflowChoiceRequired: true when slots are full (no silent discard!).
## - If Aaahh!! ambush card drawn -> immediately spawns 1 Walker in survivor's zone!
static func action_search(
	state: Dictionary,
	graph: MovementGraph,
	_equip_by_id: Dictionary = {},
	undo_ring: Array = []
) -> Dictionary:
	var surv := get_active_survivor(state)
	if surv.is_empty() or bool(surv.get("eliminated", false)):
		return {"ok": false, "reason": "NO_ACTIVE_SURVIVOR", "message": "No active survivor."}
	var zone_id := str(surv.get("zoneId", ""))
	var own := PassAndPlay.can_control_survivor(state, str(surv["id"]))
	if not own["ok"]:
		return own
	if int(surv.get("ap", 0)) < 1:
		return {"ok": false, "reason": "INSUFFICIENT_AP", "message": "Need 1 AP to Search (0 AP left)."}
	if bool(surv.get("searchedThisTurn", false)):
		return {"ok": false, "reason": "ALREADY_SEARCHED_THIS_TURN", "message": "%s already searched this turn." % str(surv["name"])}
	if not graph.zones.has(zone_id):
		return {"ok": false, "reason": "INVALID_ZONE", "message": "Invalid zone."}
	var z: Dictionary = graph.zones[zone_id]
	if z["type"] != "BUILDING" or not bool(z.get("searchable", true)):
		return {"ok": false, "reason": "ZONE_NOT_SEARCHABLE", "message": "Cannot search here (must be inside a searchable building room)."}
	for zb in state.get("zombies", []):
		if not bool(zb.get("dead", false)) and str(zb.get("zoneId", "")) == zone_id:
			return {"ok": false, "reason": "ZOMBIES_IN_ZONE_BLOCKS_SEARCH", "message": "Cannot search while zombies are in this zone!"}

	var deck: Array = state.get("equipmentDeck", [])
	var discard: Array = state.get("equipmentDiscard", [])
	if deck.is_empty():
		if discard.is_empty():
			return {"ok": false, "reason": "EQUIPMENT_DECK_EMPTY", "message": "Equipment deck and discard are both empty."}
		# Reshuffle discard into deck deterministically
		var rng := RandomNumberGenerator.new()
		rng.seed = int(state.get("rngSeed", 1))
		var rng_s := str(state.get("rngState", ""))
		if not rng_s.is_empty():
			rng.state = int(rng_s)
		deck.append_array(discard)
		discard.clear()
		for i in range(deck.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp = deck[i]
			deck[i] = deck[j]
			deck[j] = tmp
		state["rngState"] = str(rng.state)
		state["stepLog"].append("EQUIPMENT DECK RESHUFFLED (%d cards)" % deck.size())

	if undo_ring != null:
		push_undo(undo_ring, state)
	surv["ap"] = int(surv["ap"]) - 1
	surv["searchedThisTurn"] = true
	var card_id := str(deck.pop_front())

	if card_id.to_lower().begins_with("aaahh"):
		var nid := int(state.get("zombieNextId", state["zombies"].size() + 1))
		state["zombieNextId"] = nid + 1
		var new_z := {
			"id": "z_aaahh_%d" % nid,
			"type": "walker",
			"zoneId": zone_id,
			"dead": false,
		}
		state["zombies"].append(new_z)
		state["equipmentDiscard"].append(card_id)
		state["lastDrawnSpawnCard"] = {"type": "AAAHH_AMBUSH", "cardId": card_id, "zoneId": zone_id, "zombieType": "walker", "count": 1}
		state["stepLog"].append("SEARCH AMBUSH: %s drew %s -> 1 Walker spawned in %s!" % [str(surv["name"]), card_id, zone_id])
		return {"ok": true, "ambush": true, "cardId": card_id, "spawnedZombie": new_z, "message": "Aaahh!! 1 Walker spawned in %s!" % zone_id}

	var placed_slot := _put_item_in_first_free_slot(surv, card_id)
	if placed_slot == "OVERFLOW_PENDING":
		state["stepLog"].append("SEARCH: %s found %s (inventory full — choose card to discard)" % [str(surv["name"]), card_id])
		return {
			"ok": true,
			"ambush": false,
			"cardId": card_id,
			"placedSlot": placed_slot,
			"overflowChoiceRequired": true,
			"message": "Found %s! Inventory full — choose a card to discard." % card_id,
		}
	state["stepLog"].append("SEARCH: %s found %s -> %s" % [str(surv["name"]), card_id, placed_slot])
	return {"ok": true, "ambush": false, "cardId": card_id, "placedSlot": placed_slot, "message": "Found %s (-> %s)" % [card_id, placed_slot]}


static func _put_item_in_first_free_slot(surv: Dictionary, item_id: String) -> String:
	var slots: Dictionary = surv["slots"]
	if slots["hand1"] == null:
		slots["hand1"] = item_id
		return "hand1"
	if slots["hand2"] == null:
		slots["hand2"] = item_id
		return "hand2"
	var bag: Array = slots["bag"]
	for i in range(bag.size()):
		if bag[i] == null:
			bag[i] = item_id
			return "bag[%d]" % i
	return "OVERFLOW_PENDING"


## Swaps two inventory slots (1 AP when commit_cost == true; validates BODY slot for armor!).
static func action_swap_slots(
	surv: Dictionary,
	slot_a: String,
	slot_b: String,
	equip_by_id: Dictionary = {},
	deduct_ap: bool = true
) -> Dictionary:
	if deduct_ap and int(surv.get("ap", 0)) < 1:
		return {"ok": false, "reason": "INSUFFICIENT_AP", "message": "Need 1 AP to Organize (0 AP left)."}
	var slots: Dictionary = surv["slots"]
	var val_a = _get_slot(slots, slot_a)
	var val_b = _get_slot(slots, slot_b)

	# Validate BODY slot only accepts armor items (when equip_by_id provided)
	if slot_a == "body" and val_b != null and not equip_by_id.is_empty():
		var item_b: Dictionary = equip_by_id.get(str(val_b), {})
		if str(item_b.get("type", "")).to_lower() != "armor":
			return {"ok": false, "reason": "INVALID_BODY_SLOT_ITEM", "message": "Only Armor can be equipped in BODY slot."}
	if slot_b == "body" and val_a != null and not equip_by_id.is_empty():
		var item_a: Dictionary = equip_by_id.get(str(val_a), {})
		if str(item_a.get("type", "")).to_lower() != "armor":
			return {"ok": false, "reason": "INVALID_BODY_SLOT_ITEM", "message": "Only Armor can be equipped in BODY slot."}

	_set_slot(slots, slot_a, val_b)
	_set_slot(slots, slot_b, val_a)
	if deduct_ap:
		surv["ap"] = int(surv["ap"]) - 1
	return {"ok": true, "slotA": slot_a, "slotB": slot_b, "apLeft": int(surv.get("ap", 0))}


## Same-zone Trade / Exchange (1 AP; supports one-way give OR two-way swap!).
static func action_trade(
	state: Dictionary,
	giver_idx: int,
	receiver_idx: int,
	giver_slot: String,
	receiver_slot: String = "",
	undo_ring: Array = []
) -> Dictionary:
	var survs: Array = state.get("survivors", [])
	if giver_idx < 0 or giver_idx >= survs.size() or receiver_idx < 0 or receiver_idx >= survs.size():
		return {"ok": false, "reason": "INVALID_SURVIVOR", "message": "Invalid survivor."}
	var g: Dictionary = survs[giver_idx]
	var r: Dictionary = survs[receiver_idx]
	if str(g["zoneId"]) != str(r["zoneId"]):
		return {"ok": false, "reason": "NOT_IN_SAME_ZONE", "message": "Trade requires both survivors in the same zone."}
	if int(g.get("ap", 0)) < 1:
		return {"ok": false, "reason": "INSUFFICIENT_AP", "message": "Need 1 AP to Trade."}
	var item_g = _get_slot(g["slots"], giver_slot)
	if item_g == null and receiver_slot.is_empty():
		return {"ok": false, "reason": "SOURCE_SLOT_EMPTY", "message": "Selected slot is empty."}

	if undo_ring != null:
		push_undo(undo_ring, state)

	if not receiver_slot.is_empty():
		# Two-way exchange between giver_slot and receiver_slot!
		var item_r = _get_slot(r["slots"], receiver_slot)
		_set_slot(g["slots"], giver_slot, item_r)
		_set_slot(r["slots"], receiver_slot, item_g)
		g["ap"] = int(g["ap"]) - 1
		state["stepLog"].append("TRADE: %s (%s) <-> %s (%s) (-1 AP)" % [str(g["name"]), str(item_g), str(r["name"]), str(item_r)])
		return {"ok": true, "given": item_g, "received": item_r, "apLeft": int(g["ap"])}

	var dst := _put_item_in_first_free_slot(r, str(item_g))
	if dst == "OVERFLOW_PENDING":
		return {"ok": false, "reason": "RECEIVER_INVENTORY_FULL", "message": "%s inventory is full." % str(r["name"])}
	_set_slot(g["slots"], giver_slot, null)
	g["ap"] = int(g["ap"]) - 1
	state["stepLog"].append("TRADE: %s -> %s (%s -> %s, -1 AP)" % [str(g["name"]), str(r["name"]), str(item_g), dst])
	return {"ok": true, "itemId": str(item_g), "receiverSlot": dst, "apLeft": int(g["ap"])}


## Ends the active survivor's turn (works in BOTH 1P Solo and 2P Pass-and-Play!).
## Selects next un-activated survivor; transitions to ZOMBIE_PHASE when all alive survivors finished.
static func action_end_survivor_turn(state: Dictionary, undo_ring: Array) -> Dictionary:
	if str(state.get("phase", "PLAYER")) != "PLAYER":
		return {"ok": false, "reason": "NOT_PLAYER_PHASE", "message": "Not in Player Phase."}
	var surv := get_active_survivor(state)
	if surv.is_empty():
		return {"ok": false, "reason": "NO_ACTIVE_SURVIVOR", "message": "No active survivor."}

	push_undo(undo_ring, state)
	surv["actedDone"] = true
	surv["ap"] = 0
	state["stepLog"].append("END SURVIVOR: %s finished turn" % str(surv["name"]))

	var survs: Array = state.get("survivors", [])
	var is_2p := (str(state.get("mode", "SOLO")) == "PASS_AND_PLAY")
	var cur_pid := str(state.get("activePlayerId", "p1"))

	# Look for another un-activated alive survivor belonging to current player (or any survivor in 1P)
	for i in range(survs.size()):
		var s: Dictionary = survs[i]
		if bool(s.get("eliminated", false)) or bool(s.get("actedDone", false)):
			continue
		if (not is_2p) or str(s.get("ownerPlayerId", "p1")) == cur_pid:
			state["activeSurvivorIndex"] = i
			return {"ok": true, "nextPhase": "PLAYER", "activeSurvivorIndex": i, "nextSurvivorName": str(s["name"])}

	# All survivors for current player are done!
	if is_2p:
		var res := PassAndPlay.end_player_turn(state, undo_ring)
		if str(state.get("phase", "")) == "PLAYER":
			# Pick first alive survivor of P2
			var new_pid := str(state.get("activePlayerId", "p2"))
			for i in range(survs.size()):
				if not bool(survs[i].get("eliminated", false)) and str(survs[i].get("ownerPlayerId", "")) == new_pid:
					state["activeSurvivorIndex"] = i
					break
		else:
			state["phase"] = "ZOMBIE_PHASE"
		return res
	else:
		undo_ring.clear()
		state["phase"] = "ZOMBIE_PHASE"
		state["stepLog"].append("ALL SURVIVORS DONE -> ZOMBIE_PHASE")
		return {"ok": true, "nextPhase": "ZOMBIE_PHASE"}


## Executes real Zombie Phase (every alive zombie moves/attacks, Runners get 2 actions) -> transitions to SPAWN_PHASE.
static func execute_zombie_phase(state: Dictionary, graph: MovementGraph, wound_target_order: Array = []) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(state.get("rngSeed", 1))
	var rng_s := str(state.get("rngState", ""))
	if not rng_s.is_empty():
		rng.state = int(rng_s)

	var res := ZombieAI.run_zombie_phase(graph, state, rng, "", wound_target_order)
	state["rngState"] = str(rng.state)
	state["phase"] = "SPAWN_PHASE"
	state["stepLog"].append("ZOMBIE PHASE: %d actions executed -> SPAWN_PHASE" % int(res["count"]))
	check_match_end(state)
	return res


## Executes real Spawn Phase across all spawnZones -> places real zombies on board -> updates lastDrawnSpawnCard.
## Handles Double Spawn (including wrap-around to spawn zone 0 if triggered on last zone), Extra Activation, and Necromancer!
static func execute_spawn_phase(state: Dictionary, graph: MovementGraph, cards_by_id: Dictionary) -> Dictionary:
	var spawn_zones: Array = state.get("spawnZones", [])
	var danger := get_team_danger_level(state).to_lower()
	var sp_state: Dictionary = state["spawnState"]
	SpawnManager.reset_phase_counters(sp_state)

	var rng := RandomNumberGenerator.new()
	rng.seed = int(state.get("rngSeed", 1))
	var rng_s := str(state.get("rngState", ""))
	if not rng_s.is_empty():
		rng.state = int(rng_s)

	var all_events: Array[Dictionary] = []
	for _i in range(spawn_zones.size()):
		var step_res := SpawnManager.step_next_spawn_zone(sp_state, spawn_zones, danger, cards_by_id)
		for ev in step_res.get("events", []):
			all_events.append(ev)
			_place_spawned_zombies(state, ev)
			if str(ev.get("type", "")) == "EXTRA_ACTIVATION":
				ZombieAI.run_zombie_phase(graph, state, rng, str(ev.get("zombieType", "walker")))

	# Rulebook: if Double Spawn was drawn on the LAST spawn zone, resolve 2 cards on the FIRST spawn zone!
	if bool(sp_state.get("pendingDoubleNext", false)) and not spawn_zones.is_empty():
		sp_state["activeSpawnIndex"] = 0
		var wrap_res := SpawnManager.step_next_spawn_zone(sp_state, [spawn_zones[0]], danger, cards_by_id)
		for ev in wrap_res.get("events", []):
			ev["wrappedToFirstSpawn"] = true
			all_events.append(ev)
			_place_spawned_zombies(state, ev)

	state["rngState"] = str(rng.state)
	state["stepLog"].append("SPAWN PHASE: %d events across %d spawn zone(s)" % [all_events.size(), spawn_zones.size()])
	check_match_end(state)
	return {"ok": true, "events": all_events}


## Advances to next round: resets AP, actedDone, searchedThisTurn, clears round noise, rotates first player, increments turn.
static func advance_next_round(state: Dictionary, undo_ring: Array) -> Dictionary:
	undo_ring.clear()
	state["turn"] = int(state.get("turn", 1)) + 1
	state["phase"] = "PLAYER"
	var survs: Array = state.get("survivors", [])
	for s in survs:
		if not bool(s.get("eliminated", false)):
			s["ap"] = int(s.get("maxAp", 3))
			s["actedDone"] = false
			s["searchedThisTurn"] = false
	ZombieAI.clear_round_noise_tokens(state)

	# Rotate first player clockwise among alive survivors
	if not survs.is_empty():
		var next_fp := (int(state.get("firstPlayerIndex", 0)) + 1) % survs.size()
		for _try in range(survs.size()):
			if not bool(survs[next_fp].get("eliminated", false)):
				break
			next_fp = (next_fp + 1) % survs.size()
		state["firstPlayerIndex"] = next_fp
		state["activeSurvivorIndex"] = next_fp

	if str(state.get("mode", "SOLO")) == "PASS_AND_PLAY":
		var p1 := PassAndPlay.get_player_info(state, "p1")
		state["activePlayerId"] = "p1"
		state["handoffGateOpen"] = true
		state["handoffPrompt"] = "ROUND %d — PASS DEVICE TO [%s] %s" % [int(state["turn"]), p1["badge"], p1["name"]]
		for i in range(survs.size()):
			if not bool(survs[i].get("eliminated", false)) and str(survs[i].get("ownerPlayerId", "")) == "p1":
				state["activeSurvivorIndex"] = i
				break

	state["stepLog"].append("ROUND %d START: AP reset, noise cleared" % int(state["turn"]))
	return {"ok": true, "turn": int(state["turn"]), "handoffGateOpen": bool(state.get("handoffGateOpen", false))}


static func _get_slot(slots: Dictionary, name: String):
	if name.begins_with("bag["):
		var idx := int(name.substr(4, name.length() - 5))
		return slots["bag"][idx]
	if name.begins_with("bag_"):
		var idx := int(name.substr(4))
		return slots["bag"][idx]
	return slots.get(name, null)


static func _set_slot(slots: Dictionary, name: String, val) -> void:
	if name.begins_with("bag["):
		var idx := int(name.substr(4, name.length() - 5))
		slots["bag"][idx] = val
	elif name.begins_with("bag_"):
		var idx := int(name.substr(4))
		slots["bag"][idx] = val
	else:
		slots[name] = val


static func action_take_objective(state: Dictionary) -> Dictionary:
	var surv := get_active_survivor(state)
	if surv.is_empty() or int(surv.get("ap", 0)) < 1:
		return {"ok": false, "reason": "INSUFFICIENT_AP"}
	var zid := str(surv["zoneId"])
	var objs: Array = state.get("objectiveZones", [])
	var idx := objs.find(zid)
	if idx == -1:
		return {"ok": false, "reason": "NO_OBJECTIVE_IN_ZONE"}
	objs.remove_at(idx)
	surv["ap"] = int(surv["ap"]) - 1
	state["objectivesCollected"] = int(state.get("objectivesCollected", 0)) + 1
	award_xp_and_check_level(state, surv, 5)
	state["stepLog"].append("OBJECTIVE: %s collected objective at %s (%d total)" % [str(surv["name"]), zid, int(state["objectivesCollected"])])
	return {"ok": true, "objectivesCollected": int(state["objectivesCollected"])}


## Rulebook Defeat & Victory check:
## - Default defeat: ALL survivors eliminated (NOT 1 dead = instant defeat! Individual missions can set defeatOnAnyDeath=true).
static func check_match_end(state: Dictionary) -> String:
	var survs: Array = state.get("survivors", [])
	var alive_count: int = 0
	var any_dead: bool = false
	for s in survs:
		if bool(s.get("eliminated", false)):
			any_dead = true
		else:
			alive_count += 1

	if (bool(state.get("defeatOnAnyDeath", false)) and any_dead) or (not survs.is_empty() and alive_count == 0):
		state["status"] = "DEFEAT"
		return "DEFEAT"

	var exit_zones: Array = state.get("exitZones", [])
	var at_exit := 0
	var max_xp := 0
	for s in survs:
		if not bool(s.get("eliminated", false)):
			if exit_zones.has(str(s.get("zoneId", ""))):
				at_exit += 1
			max_xp = maxi(max_xp, int(s.get("xp", 0)))

	var vdef: Dictionary = state.get("victoryDef", state.get("victorySpec", {}))
	if not vdef.is_empty():
		var obj_cnt := maxi(int(state.get("objectivesCollected", 0)), int(state.get("objectivesTaken", 0)))
		var ev := MissionLoader.evaluate_victory(vdef, {
			"objectivesCollected": obj_cnt,
			"survivorsAtExit": (alive_count > 0 and at_exit >= alive_count),
			"targetKilled": bool(state.get("targetKilled", false)),
			"surviveOrLevelMet": (CombatResolver.get_danger_level(max_xp) == "RED"),
		})
		if bool(ev.get("won", false)):
			state["status"] = "VICTORY"
			return "VICTORY"

	state["status"] = "ACTIVE"
	return "ACTIVE"
