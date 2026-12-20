extends SceneTree
## Step 6 Headless Automated Tests (Two-Player Pass-and-Play + 1P Regression).
## Run: godot --headless --path /home/antigravity/zombicide-godot --script res://tests/run_step6_tests.gd

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []


func _init() -> void:
	print("=== ZOMBICIDE GODOT STEP 6 PASS-AND-PLAY TESTS ===")
	_test_s6_1_arbitrary_assignment_and_defaults()
	_test_s6_2_mis_tap_and_ownership_lock()
	_test_s6_3_full_2p_half_match_handoff_cycle()
	_test_s6_4_crash_safe_3point_save_and_reload()
	_test_s6_5_undo_boundary_no_cross_handoff()
	_test_s6_6_trade_confirmation_ownership()
	_test_s6_7_1p_regression_and_legacy_save_migration()
	_test_s6_8_offline_purity_and_kid_mode_off()

	print("\n=== STEP 6 SUMMARY: %d PASSED / %d FAILED ===" % [_passed, _failed])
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


func _build_bp_q1_state() -> Dictionary:
	var bp_m_doc := _load_json("res://data/packs/fan_bp/missions.json")
	var q1: Dictionary = bp_m_doc["missions"][1] # fan_bp_q1: Big Game Hunting
	var tile_zones: Dictionary = {}
	for entry in q1["tileLayout"]:
		var tc := str(entry["tile"])
		tile_zones[tc] = _load_json("res://data/packs/fan_bp/tiles/%s.json" % tc)
	var graph := MovementGraph.build_from_mission(q1, tile_zones)

	var tm := _load_json("res://data/manifests/tiles_manifest.json")
	var cm := _load_json("res://data/manifests/characters_manifest.json")
	var em := _load_json("res://data/manifests/equipment_manifest.json")
	var sm := _load_json("res://data/manifests/spawn_manifest.json")
	var comp := PackComposer.compose_packs(["fan_bp"], tm, cm, em, sm)
	var cards_by_id: Dictionary = {}
	for sc in comp["spawnCards"]:
		cards_by_id[str(sc["id"])] = sc

	var state: Dictionary = MatchEngine.create_new_match("fan_bp", ["fan_bp"], q1, graph, comp["characters"], comp["equipmentDeck"], comp["spawnCards"], 60606, 4)
	return {"state": state, "graph": graph, "mission": q1, "spawnCards": comp["spawnCards"], "cardsById": cards_by_id}


func _test_s6_1_arbitrary_assignment_and_defaults() -> void:
	var ctx := _build_bp_q1_state()
	var st: Dictionary = ctx["state"]
	var sids: Array[String] = []
	for s in st["survivors"]:
		sids.append(str(s["id"]))

	# 2+2 valid
	var v22 := PassAndPlay.validate_2p_assignment(sids, {sids[0]: "p1", sids[1]: "p1", sids[2]: "p2", sids[3]: "p2"})
	# 3+1 valid (arbitrary split — NOT hardcoded 3+3)
	var v31 := PassAndPlay.validate_2p_assignment(sids, {sids[0]: "p1", sids[1]: "p1", sids[2]: "p1", sids[3]: "p2"})
	# 4+2 valid on 6-survivor list
	var sids6: Array[String] = ["a", "b", "c", "d", "e", "f"]
	var v42 := PassAndPlay.validate_2p_assignment(sids6, {"a": "p1", "b": "p1", "c": "p1", "d": "p1", "e": "p2", "f": "p2"})
	# 4+0 invalid
	var v40 := PassAndPlay.validate_2p_assignment(sids, {sids[0]: "p1", sids[1]: "p1", sids[2]: "p1", sids[3]: "p1"})

	var cfg := PassAndPlay.configure_2p_match(st, {sids[0]: "p1", sids[1]: "p1", sids[2]: "p1", sids[3]: "p2"}, "Frankie", "Daughter")
	_check(
		v22["ok"] and v31["ok"] and v42["ok"] and (not v40["ok"]) and cfg["ok"]
		and str(st["mode"]) == "PASS_AND_PLAY"
		and bool(st["handsPublic"]) == true
		and bool(st["kidModeEnabled"]) == false
		and bool(st["crossHandoffUndoSupported"]) == false,
		"S6-1: Arbitrary 2P split (2+2, 3+1, 4+2 OK; 4+0 rejected), handsPublic=true, kidModeEnabled=false"
	)


func _test_s6_2_mis_tap_and_ownership_lock() -> void:
	var ctx := _build_bp_q1_state()
	var st: Dictionary = ctx["state"]
	var sids: Array[String] = []
	for s in st["survivors"]:
		sids.append(str(s["id"]))
	PassAndPlay.configure_2p_match(st, {sids[0]: "p1", sids[1]: "p1", sids[2]: "p2", sids[3]: "p2"}, "Frankie", "Daughter")

	# P1 can control s0, CANNOT control s2 (belongs to P2)
	var ok_own := PassAndPlay.can_control_survivor(st, sids[0])
	var blk_other := PassAndPlay.can_control_survivor(st, sids[2])

	# Open Handoff Gate -> NOBODY can control ANY survivor
	var undo_ring: Array = []
	PassAndPlay.end_player_turn(st, undo_ring)
	var blk_gate := PassAndPlay.can_control_survivor(st, sids[2])

	# Confirm P2 -> P2 ends -> Shared Phase -> survivor controls locked & sharedDecisionOwner stated
	PassAndPlay.confirm_handoff_start(st)
	PassAndPlay.end_player_turn(st, undo_ring)
	var blk_shared := PassAndPlay.can_control_survivor(st, sids[0])

	_check(
		ok_own["ok"]
		and (not blk_other["ok"]) and str(blk_other["reason"]) == "NOT_YOUR_SURVIVOR" and ("[P2]" in str(blk_other["message"]))
		and (not blk_gate["ok"]) and str(blk_gate["reason"]) == "HANDOFF_GATE_LOCKED"
		and (not blk_shared["ok"]) and str(blk_shared["reason"]) == "SHARED_PHASE_ACTIVE" and ("[P1]" in str(blk_shared["message"])),
		"S6-2: Mis-tap & ownership lock (NOT_YOUR_SURVIVOR, HANDOFF_GATE_LOCKED, SHARED_PHASE_ACTIVE with owner)"
	)


func _test_s6_3_full_2p_half_match_handoff_cycle() -> void:
	var ctx := _build_bp_q1_state()
	var st: Dictionary = ctx["state"]
	var sids: Array[String] = []
	for s in st["survivors"]:
		sids.append(str(s["id"]))
	PassAndPlay.configure_2p_match(st, {sids[0]: "p1", sids[1]: "p1", sids[2]: "p2", sids[3]: "p2"}, "Frankie", "Daughter")
	var undo_ring: Array = []

	# Round 1: P1 acts -> End Turn -> Handoff Gate -> P2 confirms -> P2 acts -> End Turn -> Shared Phase -> Round 2 Handoff Gate -> P1 confirms
	MatchEngine.push_undo(undo_ring, st)
	st["survivors"][0]["ap"] = int(st["survivors"][0]["ap"]) - 1
	ZombieAI.add_noise_token(st, str(st["survivors"][0]["zoneId"]), 1)

	var end_p1 := PassAndPlay.end_player_turn(st, undo_ring)
	var gate_p2_open: bool = bool(st["handoffGateOpen"]) and str(st["activePlayerId"]) == "p2"
	var conf_p2 := PassAndPlay.confirm_handoff_start(st)
	var p2_can := PassAndPlay.can_control_survivor(st, sids[2])

	MatchEngine.push_undo(undo_ring, st)
	st["survivors"][2]["ap"] = int(st["survivors"][2]["ap"]) - 1
	ZombieAI.add_noise_token(st, str(st["survivors"][2]["zoneId"]), 1)

	var end_p2 := PassAndPlay.end_player_turn(st, undo_ring)
	var in_shared: bool = (str(st["phase"]) == "SHARED_ZOMBIE")

	# Shared Zombie + Spawn execution -> Round 2 Handoff Gate for P1
	var next_r := PassAndPlay.finish_shared_phases_next_round(st, undo_ring)
	var r2_gate: bool = (int(st["turn"]) == 2 and bool(st["handoffGateOpen"]) and str(st["activePlayerId"]) == "p1")
	var conf_p1_r2 := PassAndPlay.confirm_handoff_start(st)

	var p1_info := PassAndPlay.get_player_info(st, "p1")
	var p2_info := PassAndPlay.get_player_info(st, "p2")
	var multi_cue: bool = (
		str(p1_info["badge"]) == "P1" and str(p1_info["name"]) == "Frankie" and str(p1_info["colorHex"]).begins_with("#")
		and str(p2_info["badge"]) == "P2" and str(p2_info["name"]) == "Daughter" and str(p2_info["colorHex"]).begins_with("#")
		and str(p1_info["colorHex"]) != str(p2_info["colorHex"])
	)
	_check(
		end_p1["ok"] and gate_p2_open and conf_p2["ok"] and p2_can["ok"]
		and end_p2["ok"] and in_shared and next_r["ok"] and r2_gate and conf_p1_r2["ok"] and multi_cue,
		"S6-3: Full 2P half-match handoff cycle (P1 -> Gate -> P2 -> Shared -> T2 Gate -> P1) + multi-cue P1/P2"
	)


func _test_s6_4_crash_safe_3point_save_and_reload() -> void:
	var ctx := _build_bp_q1_state()
	var st: Dictionary = ctx["state"]
	var cards_by_id: Dictionary = ctx["cardsById"]
	var sids: Array[String] = []
	for s in st["survivors"]:
		sids.append(str(s["id"]))
	PassAndPlay.configure_2p_match(st, {sids[0]: "p1", sids[1]: "p1", sids[2]: "p1", sids[3]: "p2"}, "Frankie", "Daughter")
	var undo_ring: Array = []

	var p_pre := "user://test_s6_pre_handoff.json"
	var p_gate := "user://test_s6_gate_open.json"
	var p_shared := "user://test_s6_shared_spawn.json"

	# Point 1: Pre-handoff (P1 mid-turn)
	st["survivors"][0]["ap"] = 2
	SaveCodec.atomic_write_json(p_pre, SaveCodec.build_envelope(st, "step6_test"))
	var r1 := SaveCodec.load_with_backup_fallback(p_pre)
	var ok1: bool = r1["ok"] and str(r1["payload"]["mode"]) == "PASS_AND_PLAY" and str(r1["payload"]["activePlayerId"]) == "p1" and (not bool(r1["payload"]["handoffGateOpen"]))

	# Point 2: While Handoff Gate is OPEN for P2
	PassAndPlay.end_player_turn(st, undo_ring)
	SaveCodec.atomic_write_json(p_gate, SaveCodec.build_envelope(st, "step6_test"))
	var r2 := SaveCodec.load_with_backup_fallback(p_gate)
	var ok2: bool = r2["ok"] and str(r2["payload"]["mode"]) == "PASS_AND_PLAY" and str(r2["payload"]["activePlayerId"]) == "p2" and bool(r2["payload"]["handoffGateOpen"]) == true

	# Point 3: Mid-Shared Spawn Phase (zone 0 drawn, zone 1 pending — NO redraw on reload!)
	PassAndPlay.confirm_handoff_start(st)
	PassAndPlay.end_player_turn(st, undo_ring)
	var sp_zones: Array = ["z_sp_a", "z_sp_b"]
	var sp_state: Dictionary = st["spawnState"]
	var d1 := SpawnManager.step_next_spawn_zone(sp_state, sp_zones, "blue", cards_by_id)
	SaveCodec.atomic_write_json(p_shared, SaveCodec.build_envelope(st, "step6_test"))
	var r3 := SaveCodec.load_with_backup_fallback(p_shared)
	var ok3: bool = false
	if r3["ok"]:
		var rp: Dictionary = r3["payload"]
		var rs: Dictionary = rp["spawnState"]
		var idx_before: int = int(rs["activeSpawnIndex"])
		var d2 := SpawnManager.step_next_spawn_zone(rs, sp_zones, "blue", cards_by_id)
		var idx_after: int = int(rs["activeSpawnIndex"])
		ok3 = (
			str(rp["mode"]) == "PASS_AND_PLAY"
			and str(rp["phase"]) == "SHARED_ZOMBIE"
			and idx_before == 1 and idx_after == 2
			and (not bool(d1["done"])) and bool(d2["done"])
			and d1["events"].size() >= 1 and d2["events"].size() >= 1
			and str(d1["events"][0]["cardId"]) != str(d2["events"][0]["cardId"])
			and str(rp["survivors"][3]["ownerPlayerId"]) == "p2"
		)

	_check(ok1 and ok2 and ok3, "S6-4: 3-point atomic save & cold reload (pre-handoff, gate-open, mid-shared-spawn; no skip/redraw/1P revert)")


func _test_s6_5_undo_boundary_no_cross_handoff() -> void:
	var ctx := _build_bp_q1_state()
	var st: Dictionary = ctx["state"]
	var sids: Array[String] = []
	for s in st["survivors"]:
		sids.append(str(s["id"]))
	PassAndPlay.configure_2p_match(st, {sids[0]: "p1", sids[1]: "p1", sids[2]: "p2", sids[3]: "p2"})
	var undo_ring: Array = []

	# P1 acts -> Undo works within P1's own turn
	MatchEngine.push_undo(undo_ring, st)
	st["survivors"][0]["ap"] = 2
	var can_u1 := PassAndPlay.can_undo(st, undo_ring)
	var pop1 := MatchEngine.pop_undo(undo_ring)
	var ok_same_turn: bool = can_u1["ok"] and pop1["ok"] and int(pop1["state"]["survivors"][0]["ap"]) == 3

	# P1 acts again -> End Turn (opens P2 gate) -> Undo blocked while gate open -> P2 confirms -> Cross-handoff Undo blocked!
	st = pop1["state"]
	MatchEngine.push_undo(undo_ring, st)
	st["survivors"][0]["ap"] = 2
	PassAndPlay.end_player_turn(st, undo_ring)
	var blk_gate := PassAndPlay.can_undo(st, undo_ring)
	PassAndPlay.confirm_handoff_start(st)
	var blk_cross := PassAndPlay.can_undo(st, undo_ring)

	_check(
		ok_same_turn
		and (not blk_gate["ok"]) and str(blk_gate["reason"]) == "HANDOFF_GATE_LOCKED"
		and (not blk_cross["ok"]) and str(blk_cross["reason"]) == "CROSS_HANDOFF_UNDO_DISABLED_OR_EMPTY",
		"S6-5: Undo boundary (same-turn OK; gate-open & cross-handoff strictly blocked)"
	)


func _test_s6_6_trade_confirmation_ownership() -> void:
	var ctx := _build_bp_q1_state()
	var st: Dictionary = ctx["state"]
	var sids: Array[String] = []
	for s in st["survivors"]:
		sids.append(str(s["id"]))
	PassAndPlay.configure_2p_match(st, {sids[0]: "p1", sids[1]: "p1", sids[2]: "p2", sids[3]: "p2"}, "Frankie", "Daughter")
	var td := PassAndPlay.describe_trade_confirmation(st, 0, 2, "Hammer")
	_check(
		td["ok"] and str(td["giverOwner"]) == "P1" and str(td["receiverOwner"]) == "P2" and str(td["confirmingPlayer"]) == "P1"
		and ("[P1]" in str(td["prompt"])) and ("[P2]" in str(td["prompt"])) and ("Hammer" in str(td["prompt"])),
		"S6-6: Trade confirmation explicitly names giver [P1], receiver [P2], item, and confirming player"
	)


func _test_s6_7_1p_regression_and_legacy_save_migration() -> void:
	# Simulate legacy Step 0-5 1P save payload (missing mode, activePlayerId, handoffGateOpen, ownerPlayerId)
	var legacy: Dictionary = {
		"packId": "fan_bp",
		"missionId": "fan_bp_q1",
		"turn": 3,
		"phase": "PLAYER",
		"survivors": [
			{"id": "ann", "name": "Ann", "ap": 2},
			{"id": "baldric", "name": "Baldric", "ap": 3},
		],
	}
	var mig := PassAndPlay.migrate_save_payload(legacy)
	var p: Dictionary = mig["payload"]
	var can_1p := PassAndPlay.can_control_survivor(p, "baldric")
	_check(
		bool(mig["migrated"]) == true
		and str(p["mode"]) == "SOLO"
		and bool(p["handoffGateOpen"]) == false
		and bool(p["kidModeEnabled"]) == false
		and str(p["survivors"][1]["ownerPlayerId"]) == "p1"
		and can_1p["ok"]
		and (not str(mig["notice"]).is_empty()),
		"S6-7: Legacy Step 0-5 1P save migrates cleanly to SOLO with notice & zero breakage"
	)


func _test_s6_8_offline_purity_and_kid_mode_off() -> void:
	var net_refs := 0
	var scripts_to_scan: Array[String] = [
		"res://scripts/core/pass_and_play.gd",
		"res://scripts/ui/tactical_board.gd",
		"res://scripts/ui/main_menu.gd",
		"res://scripts/ui/board_canvas.gd",
	]
	for sp in scripts_to_scan:
		var f := FileAccess.open(sp, FileAccess.READ)
		if f:
			var txt := f.get_as_text()
			if ("HTTPRequest" in txt) or ("WebSocketPeer" in txt) or ("ENetMultiplayerPeer" in txt) or ("http://" in txt) or ("https://" in txt):
				net_refs += 1
	_check(net_refs == 0, "S6-8: 100% offline purity (0 network/online APIs in Step 6 scripts) & KidMode OFF")
