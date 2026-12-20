class_name MatchEngine
extends RefCounted
## Pure-logic Complete Match Engine (Step 5 — zero Node dependency).
## Orchestrates full playable match loop: Survivor actions (Move, Open Door, Search + Aaahh!!,
## Equip/Unequip/Trade, Attack, Take Objective, End Turn), XP/Level-Up/Skills,
## Zombie Phase, Spawn Phase, Undo Ring (max 10 steps), and Immediate Atomic Save after EVERY step.

const MAX_UNDO_STEPS := 10
const IMPLEMENTED_SKILLS := [
	"plus_1_action",
	"plus_1_die_melee",
	"plus_1_die_combat",
	"plus_1_free_move_action",
	"plus_1_free_melee_action",
	"plus_1_free_combat_action",
	"plus_1_to_dice_roll_combat",
]


static func create_new_match(
	pack_id: String,
	selected_packs: Array,
	mission: Dictionary,
	graph: MovementGraph,
	survivors_data: Array,
	equipment_deck: Array,
	spawn_cards: Array,
	rng_seed: int
) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed

	# Shuffle finite equipment deck deterministically
	var eq_deck := equipment_deck.duplicate()
	for i in range(eq_deck.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = eq_deck[i]
		eq_deck[i] = eq_deck[j]
		eq_deck[j] = tmp

	# Find starting zone
	var start_zone := ""
	var obj_zones: Array[String] = []
	var spawn_zones: Array[String] = []
	var exit_zones: Array[String] = []
	for tok in mission.get("setupTokens", []):
		var ttype := str(tok.get("type", "")).to_lower()
		var tnote := str(tok.get("note", "")).to_lower()
		var zid = tok.get("zoneId", null)
		if zid == null or not graph.zones.has(str(zid)):
			continue
		var zstr := str(zid)
		if (ttype == "start" or "start" in tnote) and start_zone.is_empty():
			start_zone = zstr
		elif ttype == "objective":
			if not obj_zones.has(zstr):
				obj_zones.append(zstr)
		elif ttype == "spawn":
			if not spawn_zones.has(zstr):
				spawn_zones.append(zstr)
		elif ttype == "exit" or "exit" in tnote:
			if not exit_zones.has(zstr):
				exit_zones.append(zstr)
	if start_zone.is_empty():
		for zid in graph.zones:
			if graph.zones[zid]["type"] == "STREET":
				start_zone = zid
				break

	var is_bp := pack_id.begins_with("fan_")
	var survivors: Array[Dictionary] = []
	for i in range(mini(4, survivors_data.size())):
		var cd: Dictionary = survivors_data[i]
		survivors.append({
			"id": str(cd.get("id", "surv_%d" % i)),
			"name": str(cd.get("name", "Survivor %d" % i)),
			"ownerPlayerId": "p1", # Reserved for Step 6 2P pass-and-play
			"zoneId": start_zone,
			"ap": 3,
			"maxAp": 3,
			"wounds": 0,
			"maxHp": 3 if is_bp else 2,
			"eliminated": false,
			"xp": 0,
			"level": "BLUE",
			"searchedThisTurn": false,
			"skillIds": cd.get("skillIds", {}),
			"unlockedSkills": [],
			"pendingLevelChoice": [],
			"slots": {
				"hand1": null,
				"hand2": null,
				"body": null if is_bp else "DISABLED",
				"bag": [null, null, null, null, null] if is_bp else [null, null, null],
			},
			"armor": null,
		})

	var sp_state := SpawnManager.create_deck_state(spawn_cards, rng_seed + 1)
	var victory_spec := MissionLoader.parse_victory_conditions(mission)

	return {
		"mode": "SOLO",
		"activePlayerId": "p1",
		"players": [{"id": "p1", "name": "Player 1", "survivorIds": survivors.map(func(s): return s["id"])}],
		"ruleset": "BLACK_PLAGUE" if is_bp else "CLASSIC_S1",
		"packId": pack_id,
		"selectedPacks": selected_packs.duplicate(),
		"missionId": str(mission.get("id", "")),
		"missionName": str(mission.get("name", "")),
		"turn": 1,
		"phase": "PLAYER",
		"activeSurvivorIndex": 0,
		"rngSeed": rng_seed,
		"rngState": str(rng.state),
		"survivors": survivors,
		"zombies": [],
		"noiseTokens": {},
		"equipmentDeck": eq_deck,
		"equipmentDiscard": [],
		"spawnState": sp_state,
		"objectiveZones": obj_zones,
		"objectivesCollected": 0,
		"spawnZones": spawn_zones,
		"exitZones": exit_zones,
		"targetKilled": false,
		"victorySpec": victory_spec,
		"status": "ACTIVE", # ACTIVE | VICTORY | DEFEAT
		"stepLog": ["T1 START: %s (%d survivors at %s)" % [str(mission.get("name", "")), survivors.size(), start_zone]],
	}


static func push_undo(undo_ring: Array, state: Dictionary) -> void:
	undo_ring.append(state.duplicate(true))
	while undo_ring.size() > MAX_UNDO_STEPS:
		undo_ring.pop_front()


static func pop_undo(undo_ring: Array) -> Dictionary:
	if undo_ring.is_empty():
		return {"ok": false, "reason": "UNDO_STACK_EMPTY"}
	var prev: Dictionary = undo_ring.pop_back()
	return {"ok": true, "state": prev}


static func get_active_survivor(state: Dictionary) -> Dictionary:
	var idx := int(state.get("activeSurvivorIndex", 0))
	var survs: Array = state.get("survivors", [])
	if idx < 0 or idx >= survs.size():
		return {}
	return survs[idx]


static func get_team_danger_level(state: Dictionary) -> String:
	var max_xp := 0
	for s in state.get("survivors", []):
		max_xp = maxi(max_xp, int(s.get("xp", 0)))
	return CombatResolver.get_danger_level(max_xp)


static func award_xp_and_check_level(state: Dictionary, survivor: Dictionary, xp_delta: int) -> Dictionary:
	if xp_delta <= 0:
		return {"leveledUp": false}
	var old_lvl := str(survivor.get("level", "BLUE"))
	var new_xp := int(survivor.get("xp", 0)) + xp_delta
	survivor["xp"] = new_xp
	var new_lvl := CombatResolver.get_danger_level(new_xp)
	survivor["level"] = new_lvl
	var sk: Dictionary = survivor.get("skillIds", {})
	var unlocked: Array = survivor.get("unlockedSkills", [])
	var newly_unlocked: Array[String] = []
	var unimplemented: Array[String] = []

	if old_lvl == "BLUE" and new_lvl in ["YELLOW", "ORANGE", "RED"]:
		for sid in sk.get("yellow", []):
			var s_str := str(sid)
			if not unlocked.has(s_str):
				unlocked.append(s_str)
				newly_unlocked.append(s_str)
				if s_str == "plus_1_action":
					survivor["maxAp"] = int(survivor.get("maxAp", 3)) + 1
					survivor["ap"] = int(survivor.get("ap", 3)) + 1
				elif not IMPLEMENTED_SKILLS.has(s_str):
					unimplemented.append("UNIMPLEMENTED_SKILL:" + s_str)
	if new_lvl in ["ORANGE", "RED"] and old_lvl in ["BLUE", "YELLOW"]:
		var choices: Array = sk.get("orange", [])
		if not choices.is_empty():
			survivor["pendingLevelChoice"] = choices.duplicate()
	if new_lvl == "RED" and old_lvl != "RED":
		var choices_r: Array = sk.get("red", [])
		if not choices_r.is_empty():
			survivor["pendingLevelChoice"] = choices_r.duplicate()

	survivor["unlockedSkills"] = unlocked
	state["stepLog"].append("%s +%d XP -> %d (%s)" % [str(survivor["name"]), xp_delta, new_xp, new_lvl])
	return {
		"leveledUp": new_lvl != old_lvl,
		"oldLevel": old_lvl,
		"newLevel": new_lvl,
		"newlyUnlocked": newly_unlocked,
		"unimplementedSkills": unimplemented,
		"pendingChoice": survivor.get("pendingLevelChoice", []),
	}


static func choose_level_skill(state: Dictionary, survivor: Dictionary, skill_id: String) -> Dictionary:
	var choices: Array = survivor.get("pendingLevelChoice", [])
	if not choices.has(skill_id):
		return {"ok": false, "reason": "SKILL_NOT_IN_PENDING_CHOICE"}
	var unlocked: Array = survivor.get("unlockedSkills", [])
	if not unlocked.has(skill_id):
		unlocked.append(skill_id)
	survivor["unlockedSkills"] = unlocked
	survivor["pendingLevelChoice"] = []
	var impl := IMPLEMENTED_SKILLS.has(skill_id)
	state["stepLog"].append("%s chose skill: %s%s" % [str(survivor["name"]), skill_id, "" if impl else " [UNIMPLEMENTED]"])
	return {"ok": true, "skillId": skill_id, "implemented": impl}


## Search action: only in searchable zone with 0 zombies, once per turn.
## If Aaahh!! ambush card drawn -> immediately spawns 1 Walker in survivor's zone!
static func action_search(
	state: Dictionary,
	graph: MovementGraph,
	equipment_by_id: Dictionary
) -> Dictionary:
	var surv := get_active_survivor(state)
	if surv.is_empty() or int(surv["ap"]) < 1:
		return {"ok": false, "reason": "NO_AP"}
	if bool(surv.get("searchedThisTurn", false)):
		return {"ok": false, "reason": "ALREADY_SEARCHED_THIS_TURN"}
	var zid := str(surv["zoneId"])
	if not graph.zones.has(zid) or not bool(graph.zones[zid].get("searchable", false)):
		return {"ok": false, "reason": "ZONE_NOT_SEARCHABLE"}
	for z in state["zombies"]:
		if not bool(z.get("dead", false)) and str(z["zoneId"]) == zid:
			return {"ok": false, "reason": "ZOMBIES_IN_ZONE_BLOCKS_SEARCH"}

	var deck: Array = state["equipmentDeck"]
	if deck.is_empty():
		return {"ok": false, "reason": "EQUIPMENT_DECK_EMPTY"}

	surv["ap"] = int(surv["ap"]) - 1
	surv["searchedThisTurn"] = true
	var card_id := str(deck.pop_front())
	var item: Dictionary = equipment_by_id.get(card_id, {"id": card_id, "name": card_id})
	var is_aaahh := card_id.to_lower().contains("aaahh") or str(item.get("name", "")).to_lower().contains("aaahh")

	if is_aaahh:
		state["equipmentDiscard"].append(card_id)
		var new_z := {"id": "z_aaahh_%d" % state["zombies"].size(), "type": "walker", "zoneId": zid, "dead": false}
		state["zombies"].append(new_z)
		state["stepLog"].append("%s searched %s -> AAAHH!! Ambush: +1 Walker" % [surv["name"], zid])
		return {"ok": true, "ambush": true, "cardId": card_id, "spawnedZombie": new_z}

	# Place into first free bag or hand slot
	var placed_slot := _put_item_in_first_free_slot(surv, card_id)
	state["stepLog"].append("%s searched %s -> drew %s (%s)" % [surv["name"], zid, str(item.get("name", card_id)), placed_slot])
	return {"ok": true, "ambush": false, "cardId": card_id, "slot": placed_slot}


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
			return "bag_%d" % i
	return "OVERFLOW_DISCARD"


## Equip / unequip / swap between hand1, hand2, body, bag_0..bag_4
static func action_swap_slots(surv: Dictionary, slot_a: String, slot_b: String) -> Dictionary:
	var slots: Dictionary = surv["slots"]
	var va = _get_slot(slots, slot_a)
	var vb = _get_slot(slots, slot_b)
	if str(va) == "DISABLED" or str(vb) == "DISABLED":
		return {"ok": false, "reason": "SLOT_DISABLED_IN_RULESET"}
	_set_slot(slots, slot_a, vb)
	_set_slot(slots, slot_b, va)
	return {"ok": true}


static func action_trade(state: Dictionary, giver_idx: int, receiver_idx: int, giver_slot: String) -> Dictionary:
	var survs: Array = state["survivors"]
	if giver_idx < 0 or giver_idx >= survs.size() or receiver_idx < 0 or receiver_idx >= survs.size():
		return {"ok": false, "reason": "INVALID_SURVIVOR_INDEX"}
	var g: Dictionary = survs[giver_idx]
	var r: Dictionary = survs[receiver_idx]
	if str(g["zoneId"]) != str(r["zoneId"]):
		return {"ok": false, "reason": "MUST_BE_IN_SAME_ZONE_TO_TRADE"}
	if int(g["ap"]) < 1:
		return {"ok": false, "reason": "NO_AP"}
	var item = _get_slot(g["slots"], giver_slot)
	if item == null or str(item) == "DISABLED":
		return {"ok": false, "reason": "EMPTY_SOURCE_SLOT"}
	var dst := _put_item_in_first_free_slot(r, str(item))
	if dst == "OVERFLOW_DISCARD":
		return {"ok": false, "reason": "RECEIVER_INVENTORY_FULL"}
	_set_slot(g["slots"], giver_slot, null)
	g["ap"] = int(g["ap"]) - 1
	state["stepLog"].append("%s traded %s to %s (%s)" % [g["name"], str(item), r["name"], dst])
	return {"ok": true, "item": item, "destSlot": dst}


static func _get_slot(slots: Dictionary, name: String):
	if name.begins_with("bag_"):
		var idx := int(name.substr(4))
		return slots["bag"][idx] if idx >= 0 and idx < slots["bag"].size() else "DISABLED"
	return slots.get(name, "DISABLED")


static func _set_slot(slots: Dictionary, name: String, val) -> void:
	if name.begins_with("bag_"):
		var idx := int(name.substr(4))
		if idx >= 0 and idx < slots["bag"].size():
			slots["bag"][idx] = val
	elif slots.has(name):
		slots[name] = val


static func action_take_objective(state: Dictionary) -> Dictionary:
	var surv := get_active_survivor(state)
	if surv.is_empty() or int(surv["ap"]) < 1:
		return {"ok": false, "reason": "NO_AP"}
	var zid := str(surv["zoneId"])
	var objs: Array = state["objectiveZones"]
	if not objs.has(zid):
		return {"ok": false, "reason": "NO_OBJECTIVE_IN_ZONE"}
	objs.erase(zid)
	surv["ap"] = int(surv["ap"]) - 1
	state["objectivesCollected"] = int(state["objectivesCollected"]) + 1
	award_xp_and_check_level(state, surv, 5)
	state["stepLog"].append("%s collected Objective at %s (+5 XP)" % [surv["name"], zid])
	check_match_end(state)
	return {"ok": true, "objectivesCollected": state["objectivesCollected"]}


static func check_match_end(state: Dictionary) -> String:
	for s in state["survivors"]:
		if bool(s.get("eliminated", false)):
			state["status"] = "DEFEAT"
			return "DEFEAT"
	var all_at_exit: bool = not state["exitZones"].is_empty()
	if all_at_exit:
		for s in state["survivors"]:
			if not state["exitZones"].has(str(s["zoneId"])):
				all_at_exit = false
				break
	var v := MissionLoader.evaluate_victory(state["victorySpec"], {
		"objectivesCollected": int(state.get("objectivesCollected", 0)),
		"survivorsAtExit": all_at_exit,
		"targetKilled": bool(state.get("targetKilled", false)),
		"surviveOrLevelMet": get_team_danger_level(state) == "RED",
	})
	if v["won"]:
		state["status"] = "VICTORY"
		state["stepLog"].append("MISSION VICTORY: %s" % str(state["missionName"]))
		return "VICTORY"
	return "ACTIVE"
