extends SceneTree
## Step 7 Comprehensive Automated Test Suite (Core Rulebook Fixes + Full Turn 1 -> Turn 2 Integration).
## Run: godot --headless --path /home/antigravity/zombicide-godot --script res://tests/run_step7_tests.gd

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []


func _init() -> void:
	print("=== ZOMBICIDE GODOT STEP 7 COMPREHENSIVE TEST SUITE ===")
	_test_s7_1_independent_survivor_move_and_activation()
	_test_s7_2_leaving_zombie_ap_cost_and_stop_on_entry()
	_test_s7_3_rulebook_starting_equipment_and_6_survivors()
	_test_s7_4_no_predrawn_spawn_card_at_start()
	_test_s7_5_open_door_spawn_no_duplicate_and_undo()
	_test_s7_6_combat_ff_damage_s1_priority_bp_tie_melee()
	_test_s7_7_los_rectilinear_and_visible_priority()
	_test_s7_8_search_reshuffle_overflow_organize_twoway_trade()
	_test_s7_9_all_dead_defeat_and_skill_queue_no_overwrite()
	_test_s7_10_full_turn1_to_turn2_integration_and_reload()

	print("\n=== STEP 7 SUMMARY: %d PASSED / %d FAILED ===" % [_passed, _failed])
	for f in _failures:
		print("  FAIL: " + f)
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] " + label)
	else:
		_failed += 1
		_failures.append(label)
		print("[FAIL] " + label)


func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	return d


func _build_pack_context(pack_id: String, mission_idx: int) -> Dictionary:
	var m_doc := _load_json("res://data/packs/%s/missions.json" % pack_id)
	var m: Dictionary = m_doc["missions"][mission_idx]
	var tile_zones: Dictionary = {}
	for entry in m["tileLayout"]:
		var tc := str(entry["tile"])
		tile_zones[tc] = _load_json("res://data/packs/%s/tiles/%s.json" % [pack_id, tc])
	var graph := MovementGraph.build_from_mission(m, tile_zones)
	var tm := _load_json("res://data/manifests/tiles_manifest.json")
	var cm := _load_json("res://data/manifests/characters_manifest.json")
	var em := _load_json("res://data/manifests/equipment_manifest.json")
	var sm := _load_json("res://data/manifests/spawn_manifest.json")
	var comp := PackComposer.compose_packs([pack_id], tm, cm, em, sm)
	var sp_by_id: Dictionary = {}
	for sc in comp["spawnCards"]:
		sp_by_id[str(sc["id"])] = sc
	var eq_by_id: Dictionary = {}
	for k in em.get("items", {}):
		eq_by_id[str(k)] = em["items"][k]
	var st := MatchEngine.create_new_match(pack_id, [pack_id], m, graph, comp["characters"], comp["equipmentDeck"], comp["spawnCards"], 70707)
	return {"state": st, "graph": graph, "mission": m, "spById": sp_by_id, "eqById": eq_by_id}


func _test_s7_1_independent_survivor_move_and_activation() -> void:
	var ctx := _build_pack_context("cls_s1", 0) # S1 Tutorial
	var st: Dictionary = ctx["state"]
	var g: MovementGraph = ctx["graph"]
	var undo_ring: Array = []

	var s0_start := str(st["survivors"][0]["zoneId"])
	var s1_start := str(st["survivors"][1]["zoneId"])
	var reach := g.compute_reachable(s0_start, 3, "SURVIVOR", {})
	var dest := str(reach.keys()[0])
	var mv := MatchEngine.action_move(st, g, dest, undo_ring)

	var moved_only_s0: bool = (
		mv["ok"]
		and str(st["survivors"][0]["zoneId"]) == dest
		and int(st["survivors"][0]["ap"]) < 3
		and str(st["survivors"][1]["zoneId"]) == s1_start
		and int(st["survivors"][1]["ap"]) == 3
		and str(st["survivors"][2]["zoneId"]) == s1_start
		and str(st["survivors"][3]["zoneId"]) == s1_start
	)
	# Player chooses survivor #2 next, then finishes #2 -> cannot re-activate #2
	var sel2 := MatchEngine.select_active_survivor(st, 2)
	var end2 := MatchEngine.action_end_survivor_turn(st, undo_ring)
	var resel2 := MatchEngine.select_active_survivor(st, 2)
	_check(
		moved_only_s0 and sel2["ok"] and end2["ok"] and (not resel2["ok"]) and str(resel2["reason"]) == "SURVIVOR_ALREADY_DONE",
		"S7-1: P0 fix — moving Amy leaves B/C/D zone & AP untouched; player-chosen activation order & no double-activation"
	)


func _test_s7_2_leaving_zombie_ap_cost_and_stop_on_entry() -> void:
	var g := MovementGraph.new()
	for zid in ["z0", "z1", "z2"]:
		g.zones[zid] = {"id": zid, "type": "STREET", "canStop": true, "canSpawn": true, "worldCentroid": Vector2(0, 0)}
		g.adj[zid] = []
	g.edges.append({"a": "z0", "b": "z1", "connection": "OPEN", "border": "NONE", "isThickWall": false, "isBarbedWire": false, "openableByDoorToken": false, "midpointWorld": Vector2(0.5, 0)})
	g.adj["z0"].append(0); g.adj["z1"].append(0)
	g.edges.append({"a": "z1", "b": "z2", "connection": "OPEN", "border": "NONE", "isThickWall": false, "isBarbedWire": false, "openableByDoorToken": false, "midpointWorld": Vector2(1.5, 0)})
	g.adj["z1"].append(1); g.adj["z2"].append(1)

	# 1 zombie in z0 -> leaving z0 costs 1 + 1 = 2 AP
	var r_leave := g.compute_reachable("z0", 3, "SURVIVOR", {"z0": 1})
	# 1 zombie in z1 -> entering z1 costs 1 AP, CANNOT continue to z2 in same move!
	var r_stop := g.compute_reachable("z0", 3, "SURVIVOR", {"z1": 1})
	_check(
		r_leave.has("z1") and int(r_leave["z1"]["apCost"]) == 2
		and r_stop.has("z1") and int(r_stop["z1"]["apCost"]) == 1 and (not r_stop.has("z2")),
		"S7-2: Leaving zombie zone costs +1 AP/zombie (2 AP); entering zombie zone terminates movement"
	)


func _test_s7_3_rulebook_starting_equipment_and_6_survivors() -> void:
	var s1_tut := _build_pack_context("cls_s1", 0)
	var st_s1: Dictionary = s1_tut["state"]
	var all_pan := true
	var no_rice := true
	for s in st_s1["survivors"]:
		if str(s["slots"]["hand1"]) != "pan":
			all_pan = false
		if str(s["slots"]["hand1"]) == "bag_of_rice":
			no_rice = false

	var bp_q1 := _build_pack_context("fan_bp", 1)
	var st_bp: Dictionary = bp_q1["state"]
	var no_apples := true
	for s in st_bp["survivors"]:
		var h1 := str(s["slots"]["hand1"])
		if h1 == "apples" or h1.begins_with("aaahh") or h1.is_empty():
			no_apples = false

	_check(
		all_pan and no_rice and no_apples
		and st_bp["survivors"].size() == 6
		and not st_s1["startingEquipmentLog"].is_empty()
		and not st_bp["startingEquipmentLog"].is_empty(),
		"S7-3: Rulebook starting gear (S1 Tut=Pan, 0 Bag of Rice; BP=finite weapons, 0 Apples; BP Q1=6 survivors)"
	)


func _test_s7_4_no_predrawn_spawn_card_at_start() -> void:
	var bp_q1 := _build_pack_context("fan_bp", 1)
	var st: Dictionary = bp_q1["state"]
	_check(
		st["lastDrawnSpawnCard"] == null
		and st["spawnState"]["deck"].size() == 54
		and st["spawnState"]["discard"].is_empty(),
		"S7-4: Fresh match has ZERO pre-drawn spawn card (lastDrawnSpawnCard=null, drawPile=54, discard=0)"
	)


func _test_s7_5_open_door_spawn_no_duplicate_and_undo() -> void:
	var ctx := _build_pack_context("fan_bp", 1)
	var st: Dictionary = ctx["state"]
	var g: MovementGraph = ctx["graph"]
	var undo_ring: Array = []

	# Find a closed door edge between street and building
	var door_edge := -1
	var street_z := ""
	var bldg_z := ""
	for i in range(g.edges.size()):
		var e: Dictionary = g.edges[i]
		if e["connection"] == "DOOR_CLOSED":
			if g.zones[e["a"]]["type"] == "STREET" and g.zones[e["b"]]["type"] == "BUILDING":
				door_edge = i; street_z = e["a"]; bldg_z = e["b"]; break
			elif g.zones[e["b"]]["type"] == "STREET" and g.zones[e["a"]]["type"] == "BUILDING":
				door_edge = i; street_z = e["b"]; bldg_z = e["a"]; break

	st["survivors"][0]["zoneId"] = street_z
	# Without door-opening weapon -> rejected with MISSING_DOOR_OPEN_WEAPON
	st["survivors"][0]["slots"]["hand1"] = "apples"
	var r_nowep := MatchEngine.action_open_door(st, g, door_edge, ctx["spById"], ctx["eqById"], undo_ring)

	# Equip Axe (door_open.can_open=true, requires_roll=false, noisy=true) -> opens & spawns rooms!
	st["survivors"][0]["slots"]["hand1"] = "axe"
	var r_open := MatchEngine.action_open_door(st, g, door_edge, ctx["spById"], ctx["eqById"], undo_ring)
	var edge_opened: bool = (g.edges[door_edge]["connection"] == "DOOR_OPEN")
	var spawned_once: bool = r_open["ok"] and bool(r_open["opened"]) and r_open["spawnRooms"].size() >= 1 and st["lastDrawnSpawnCard"] != null

	# Check anti-duplicate spawn on 2nd door into same building cluster
	var b_cluster := g.get_building_rooms_via_passage(bldg_z)
	var bkey := "|".join(b_cluster)
	var already_marked: bool = st["openedBuildings"].has(bkey)

	# Undo restores door back to DOOR_CLOSED!
	var undone := MatchEngine.pop_undo(undo_ring, g)
	var door_reclosed: bool = undone["ok"] and g.edges[door_edge]["connection"] == "DOOR_CLOSED"

	_check(
		(not r_nowep["ok"]) and str(r_nowep["reason"]) == "MISSING_DOOR_OPEN_WEAPON"
		and edge_opened and spawned_once and already_marked and door_reclosed,
		"S7-5: Open Door checks weapon, opens door, spawns per-room once (anti-duplicate flag), and Undo re-closes door"
	)


func _test_s7_6_combat_ff_damage_s1_priority_bp_tie_melee() -> void:
	var att := {"id": "a1"}
	# 1) Friendly fire deals FULL weapon damage=2 on single missed die (BP)
	var w2 := {"id": "crossbow", "range_min": 1, "range_max": 2, "dice": 1, "accuracy": 6, "damage": 2, "dual": false, "noisy": false, "reload": false}
	var ally := {"id": "s2", "wounds": 0, "maxHp": 3, "armor": null, "eliminated": false}
	var r_ff := CombatResolver.resolve_attack(att, w2, {}, "z1", 1, true, [], [ally], "BLACK_PLAGUE", 99, "")
	# Keep rolling seed if lucky 6
	if int(r_ff["misses"]) == 0:
		ally["wounds"] = 0
		r_ff = CombatResolver.resolve_attack(att, w2, {}, "z1", 1, true, [], [ally], "BLACK_PLAGUE", 100, "")
	var ok_ff: bool = (int(ally["wounds"]) == 2)

	# 2) Classic S1: Survivors hit FIRST and multiple hits stack on same survivor (not capped at 1!)
	var w_s1 := {"id": "pistol", "range_min": 0, "range_max": 1, "dice": 3, "accuracy": 1, "damage": 1, "dual": false, "noisy": true, "reload": false}
	var ally_s1 := {"id": "s_ally", "wounds": 0, "maxHp": 2, "eliminated": false}
	var z_s1 := {"id": "z_w", "type": "walker", "dead": false}
	var r_s1 := CombatResolver.resolve_attack(att, w_s1, {}, "z1", 1, true, [z_s1], [ally_s1], "CLASSIC_S1", 12, "")
	var ok_s1: bool = (int(ally_s1["wounds"]) == 2 and bool(ally_s1["eliminated"]) and bool(z_s1["dead"]))

	# 3) BP tied Fatty/Abomination priority obeys shooter choice ("abomination" first!)
	var w_dmg3 := {"id": "df", "range_min": 1, "range_max": 1, "dice": 1, "accuracy": 1, "damage": 3, "dual": false, "noisy": false, "reload": false}
	var z_fat := {"id": "zf", "type": "fatty", "dead": false}
	var z_ab := {"id": "za", "type": "abomination", "dead": false}
	CombatResolver.resolve_attack(att, w_dmg3, {}, "z1", 1, true, [z_fat, z_ab], [], "BLACK_PLAGUE", 12, "", {"tiedPriorityOrder": ["abomination", "fatty"]})
	var ok_tie: bool = (bool(z_ab["dead"]) and not bool(z_fat["dead"]))

	# 4) Melee free allocation picks Runner over Walker when chosen by attacker
	var w_melee := {"id": "sword", "range_min": 0, "range_max": 0, "dice": 1, "accuracy": 1, "damage": 1, "dual": false, "noisy": false, "reload": false}
	var zm_w := {"id": "zmw", "type": "walker", "dead": false}
	var zm_r := {"id": "zmr", "type": "runner", "dead": false}
	CombatResolver.resolve_attack(att, w_melee, {}, "z0", 0, true, [zm_w, zm_r], [], "BLACK_PLAGUE", 12, "", {"meleeTargetIds": ["zmr", "zmw"]})
	var ok_melee: bool = (bool(zm_r["dead"]) and not bool(zm_w["dead"]))

	_check(ok_ff and ok_s1 and ok_tie and ok_melee, "S7-6: Combat fixes (FF full damage=2, S1 survivors-first stacking, BP tied Fatty/Abom choice, Melee free alloc)")


func _test_s7_7_los_rectilinear_and_visible_priority() -> void:
	var g := MovementGraph.new()
	# L-shaped 3 street zones: (0,0) -> (1,0) -> (1,1) (diagonal from (0,0) to (1,1) MUST be FALSE!)
	g.zones["a"] = {"id": "a", "type": "STREET", "worldCentroid": Vector2(0.0, 0.0)}
	g.zones["b"] = {"id": "b", "type": "STREET", "worldCentroid": Vector2(1.0, 0.0)}
	g.zones["c"] = {"id": "c", "type": "STREET", "worldCentroid": Vector2(1.0, 1.0)}
	g.zones["d"] = {"id": "d", "type": "STREET", "worldCentroid": Vector2(2.0, 0.0)}
	for k in g.zones: g.adj[k] = []
	g.edges.append({"a": "a", "b": "b", "connection": "OPEN", "border": "NONE", "isThickWall": false, "isBarbedWire": false}); g.adj["a"].append(0); g.adj["b"].append(0)
	g.edges.append({"a": "b", "b": "c", "connection": "OPEN", "border": "NONE", "isThickWall": false, "isBarbedWire": false}); g.adj["b"].append(1); g.adj["c"].append(1)
	g.edges.append({"a": "b", "b": "d", "connection": "OPEN", "border": "NONE", "isThickWall": false, "isBarbedWire": false}); g.adj["b"].append(2); g.adj["d"].append(2)

	var straight_ok := ZombieAI.has_los(g, "a", "d")
	var diag_blocked := not ZombieAI.has_los(g, "a", "c")

	# Zombie in "a" sees quiet survivor in "d" (dist 2, noise 1) while louder noise (5) is around corner in "c" (out of LOS)
	var survs := [{"id": "s1", "zoneId": "d", "eliminated": false}]
	var ch := ZombieAI.choose_target_steps(g, "a", survs, {"c": 5})
	_check(
		straight_ok and diag_blocked and str(ch["reason"]) == "LOS_SURVIVOR" and ch["tiedTargets"].has("d"),
		"S7-7: Rectilinear LOS (straight=true, diagonal/corner=false) & visible survivor beats out-of-LOS noise"
	)


func _test_s7_8_search_reshuffle_overflow_organize_twoway_trade() -> void:
	var g := MovementGraph.new()
	g.zones["r1"] = {"id": "r1", "type": "BUILDING", "searchable": true, "canSpawn": true}
	var st := MatchEngine.create_new_match(
		"fan_bp", ["fan_bp"], {"id": "t", "name": "t", "setupTokens": [], "objectives": []},
		g, [{"id": "s1", "name": "Ann"}, {"id": "s2", "name": "Clovis"}], [], [], 1, 2
	)
	st["survivors"][0]["zoneId"] = "r1"
	st["survivors"][1]["zoneId"] = "r1"
	st["equipmentDeck"] = []
	st["equipmentDiscard"] = ["dagger"]
	var r_shuf := MatchEngine.action_search(st, g, {}, [])
	var ok_shuf: bool = r_shuf["ok"] and str(r_shuf["cardId"]) == "dagger"

	# Non-armor in BODY slot rejected
	var eq_map := {"hammer": {"id": "hammer", "type": "weapon"}}
	var r_body := MatchEngine.action_swap_slots(st["survivors"][0], "hand1", "body", eq_map, true)
	var ok_body: bool = (not r_body["ok"]) and str(r_body["reason"]) == "INVALID_BODY_SLOT_ITEM"

	# Two-way trade swap between s0.hand1 and s1.hand1
	st["survivors"][0]["slots"]["hand1"] = "hammer"
	st["survivors"][1]["slots"]["hand1"] = "axe"
	var r_tr := MatchEngine.action_trade(st, 0, 1, "hand1", "hand1", [])
	var ok_twoway: bool = r_tr["ok"] and st["survivors"][0]["slots"]["hand1"] == "axe" and st["survivors"][1]["slots"]["hand1"] == "hammer"

	_check(ok_shuf and ok_body and ok_twoway, "S7-8: Search reshuffles empty deck, BODY rejects non-armor, two-way Trade swaps items")


func _test_s7_9_all_dead_defeat_and_skill_queue_no_overwrite() -> void:
	var st := {
		"status": "ACTIVE",
		"survivors": [
			{"id": "s1", "name": "Ann", "xp": 0, "ap": 3, "maxAp": 3, "eliminated": true, "skills": [], "pendingSkillChoices": []},
			{"id": "s2", "name": "Clovis", "xp": 0, "ap": 3, "maxAp": 3, "eliminated": false, "skills": [], "pendingSkillChoices": []},
		],
		"stepLog": [],
	}
	var mid_status := MatchEngine.check_match_end(st)
	st["survivors"][1]["eliminated"] = true
	var all_dead_status := MatchEngine.check_match_end(st)

	# Jump BLUE (0 XP) directly to RED (45 XP) -> MUST queue BOTH ORANGE and RED without overwriting Orange!
	var s_lvl: Dictionary = st["survivors"][1]
	s_lvl["eliminated"] = false
	MatchEngine.award_xp_and_check_level(st, s_lvl, 45)
	var q: Array = s_lvl["pendingSkillChoices"]
	_check(
		mid_status == "ACTIVE" and all_dead_status == "DEFEAT"
		and q.size() == 2 and str(q[0]["level"]) == "ORANGE" and str(q[1]["level"]) == "RED",
		"S7-9: Default defeat requires ALL survivors dead; Blue->Red jump queues BOTH Orange & Red skills without overwrite"
	)


func _test_s7_10_full_turn1_to_turn2_integration_and_reload() -> void:
	var ctx := _build_pack_context("fan_bp", 1) # BP Quest 1 (Big Game Hunting)
	var st: Dictionary = ctx["state"]
	var g: MovementGraph = ctx["graph"]
	var undo_ring: Array = []

	# 1) Turn 1: Move Survivor 0 -> Make Noise -> End all 6 survivors -> Zombie Phase -> Spawn Phase -> Turn 2!
	var s0_z := str(st["survivors"][0]["zoneId"])
	var reach := g.compute_reachable(s0_z, 3, "SURVIVOR", {})
	var dst := str(reach.keys()[0])
	var mv := MatchEngine.action_move(st, g, dst, undo_ring)
	var ns := MatchEngine.action_make_noise(st, undo_ring)

	for _si in range(st["survivors"].size()):
		MatchEngine.action_end_survivor_turn(st, undo_ring)
	var entered_zombie: bool = (str(st["phase"]) == "ZOMBIE_PHASE")

	var zres := MatchEngine.execute_zombie_phase(st, g)
	var entered_spawn: bool = (str(st["phase"]) == "SPAWN_PHASE")

	var sp_before: int = st["spawnState"]["deck"].size()
	var sres := MatchEngine.execute_spawn_phase(st, g, ctx["spById"])
	var sp_after: int = st["spawnState"]["deck"].size()
	var spawned_on_board: bool = (sp_after < sp_before) and (st["lastDrawnSpawnCard"] != null)

	var t2 := MatchEngine.advance_next_round(st, undo_ring)
	var p := "user://test_step7_integration.json"
	SaveCodec.atomic_write_json(p, SaveCodec.build_envelope(st, "step7_test"))
	var rel := SaveCodec.load_with_backup_fallback(p)

	_check(
		mv["ok"] and ns["ok"] and entered_zombie and zres["ok"] and entered_spawn and sres["ok"]
		and spawned_on_board and t2["ok"] and int(st["turn"]) == 2
		and int(st["survivors"][0]["ap"]) == 3 and st["noiseTokens"].is_empty()
		and rel["ok"] and int(rel["payload"]["turn"]) == 2,
		"S7-10: Full Turn 1 -> Turn 2 integration (Move, Noise, End all, Zombie Phase, Spawn Phase, Reset, Atomic Save reload)"
	)
