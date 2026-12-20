class_name SpawnManager
extends RefCounted
## Pure-logic Spawn Phase Engine (Step 3 — zero Node dependency).
## - Finite deck built strictly from canonical spawn manifest (NO infinite cloning).
## - Deterministic RNG (seed + state saved after every single draw).
## - Crash-safe step-by-step execution: mid-phase restart NEVER redraws already-drawn spawn cards!
## - Supports: 4 danger levels (blue/yellow/orange/red), Double Spawn, Extra Activation,
##   Manhole/Sewer, Necromancer (+extra spawn point & immediate draw), and Green Horde pool.


static func create_deck_state(cards: Array, rng_seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var deck_ids: Array[String] = []
	for c in cards:
		deck_ids.append(str(c.get("id", "")))
	# Fisher-Yates deterministic shuffle
	for i in range(deck_ids.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := deck_ids[i]
		deck_ids[i] = deck_ids[j]
		deck_ids[j] = tmp
	return {
		"deck": deck_ids,
		"discard": [],
		"rngSeed": rng_seed,
		"rngState": str(rng.state),
		"activeSpawnIndex": 0,
		"pendingDoubleNext": false,
		"drawnThisPhase": [],
		"hordePool": {}, # zombie_type -> accumulated count (Green Horde)
		"stepLog": [],
	}


static func draw_next_card(spawn_state: Dictionary, cards_by_id: Dictionary) -> Dictionary:
	var deck: Array = spawn_state["deck"]
	var discard: Array = spawn_state["discard"]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(spawn_state["rngSeed"])
	rng.state = int(str(spawn_state["rngState"]))

	if deck.is_empty():
		if discard.is_empty():
			return {"ok": false, "reason": "SPAWN_DECK_AND_DISCARD_EMPTY"}
		# Rulebook: reshuffle discard into deck when exhausted (never clone cards)
		deck = discard.duplicate()
		discard.clear()
		for i in range(deck.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp = deck[i]
			deck[i] = deck[j]
			deck[j] = tmp
		spawn_state["deck"] = deck
		spawn_state["discard"] = discard

	var card_id := str(deck.pop_front())
	discard.append(card_id)
	spawn_state["rngState"] = str(rng.state)
	var card: Dictionary = cards_by_id.get(card_id, {"id": card_id})
	return {"ok": true, "cardId": card_id, "card": card}


## Resolves ONE spawn zone step (so caller can immediately atomic-save after EVERY draw!).
## danger_level: "blue" | "yellow" | "orange" | "red"
static func step_next_spawn_zone(
	spawn_state: Dictionary,
	spawn_zones: Array,
	danger_level: String,
	cards_by_id: Dictionary,
	manhole_zones: Array = []
) -> Dictionary:
	var idx := int(spawn_state.get("activeSpawnIndex", 0))
	if idx >= spawn_zones.size():
		return {"done": true, "events": []}

	var zone_id := str(spawn_zones[idx])
	var draws_for_zone := 2 if bool(spawn_state.get("pendingDoubleNext", false)) else 1
	spawn_state["pendingDoubleNext"] = false

	var events: Array[Dictionary] = []
	var d_i := 0
	while d_i < draws_for_zone:
		d_i += 1
		var drawn := draw_next_card(spawn_state, cards_by_id)
		if not drawn["ok"]:
			events.append({"type": "DECK_EMPTY", "zoneId": zone_id})
			break
		var card: Dictionary = drawn["card"]
		var cat := str(card.get("category", "standard_invasion")).to_lower()
		var raw_rows = card.get("rows", null)
		var rows: Dictionary = raw_rows if typeof(raw_rows) == TYPE_DICTIONARY else {}
		var raw_lvl = rows.get(danger_level.to_lower(), null)
		var lvl_row: Dictionary = raw_lvl if typeof(raw_lvl) == TYPE_DICTIONARY else {}
		var z_type := str(lvl_row.get("zombie_type", card.get("title", "Nothing in sight!")))
		var z_count := int(lvl_row.get("count", 0)) if lvl_row.get("count", null) != null else 0

		var ev := {
			"zoneId": zone_id,
			"cardId": drawn["cardId"],
			"title": str(card.get("title", drawn["cardId"])),
			"category": cat,
			"dangerLevel": danger_level,
			"zombieType": z_type,
			"count": z_count,
			"extraActivation": false,
			"doubleSpawnTriggered": false,
			"manholeSpawn": false,
			"hordeAction": "",
		}

		if cat.contains("double_spawn") or str(card.get("title", "")).to_lower().contains("double spawn"):
			ev["doubleSpawnTriggered"] = true
			spawn_state["pendingDoubleNext"] = true
		elif cat.contains("extra_activation") or z_type.to_lower().contains("extra activation"):
			ev["extraActivation"] = true
		elif cat.contains("manhole") or cat.contains("sewer"):
			ev["manholeSpawn"] = true
			ev["targetZones"] = manhole_zones.duplicate()
		elif cat == "add_to_horde":
			ev["hordeAction"] = "ADD_TO_HORDE"
			var pool: Dictionary = spawn_state["hordePool"]
			pool[z_type] = int(pool.get(z_type, 0)) + z_count
		elif cat == "enter_the_horde":
			ev["hordeAction"] = "ENTER_THE_HORDE"
			ev["hordeReleased"] = spawn_state["hordePool"].duplicate(true)
			spawn_state["hordePool"] = {}
		elif cat in ["assemble_the_horde", "taint_the_horde"]:
			ev["hordeAction"] = cat.to_upper()
		elif cat.contains("necromancer") or z_type.to_lower().contains("necromancer"):
			ev["necromancerSpawned"] = true
			# Rulebook: Necromancer adds a new spawn point & immediately draws 1 extra spawn card
			draws_for_zone += 1

		events.append(ev)
		spawn_state["drawnThisPhase"].append(ev)
		spawn_state["stepLog"].append("Spawn[%s] #%s (%s): %s x%d" % [
			zone_id, ev["cardId"], danger_level, z_type, z_count
		])

	spawn_state["activeSpawnIndex"] = idx + 1
	return {
		"done": int(spawn_state["activeSpawnIndex"]) >= spawn_zones.size(),
		"zoneId": zone_id,
		"events": events,
	}


static func reset_phase_counters(spawn_state: Dictionary) -> void:
	spawn_state["activeSpawnIndex"] = 0
	spawn_state["drawnThisPhase"] = []
