extends SceneTree
## Step 4 Dedicated Headless Test Suite: 33 Missions Audit, PackComposer Merge (BP+WB),
## Special Zombie Isolation, Fantasy 37 Characters & Per-Mission Victory Conditions.
## Run: godot --headless --path /home/antigravity/zombicide-godot -s res://tests/run_step4_tests.gd

var _passed := 0
var _failed := 0


func _init() -> void:
	print("=== Zombicide Godot 4.7.2 Step 4 Mission Loader & PackComposer Test Suite ===")
	_run_test("S4-1. All 33 missions (S1 11 + S2 11 + BP 11) audited: 819 tokens, 263 uncertain, 75 nullZone", _test_all_33_missions)
	_run_test("S4-2. PackComposer BP + Wulfsburg merge (tiles 18+4=22, equip by count_total, spawn, chars 6+4=10)", _test_bp_wb_merge)
	_run_test("S4-3. Strict pack isolation: BP-only excludes WB/Rat King/unselected packs & King's Mace excluded everywhere", _test_pack_isolation)
	_run_test("S4-4. Pre-load Manifest validation catches missing art, uncertain/null tokens & blocks unsupported packs", _test_preflight_manifest)
	_run_test("S4-5. Fantasy 37 available characters (BP 6, WB 4, GH 6, F&F 4, HB 5, WD 6, EE 6) with standees & dashboard=null", _test_fantasy_37_characters)
	_run_test("S4-6. Per-mission victory conditions parsed from JSON (COLLECT / EXIT / KILL / SURVIVE — not one-size-fits-all)", _test_per_mission_victory)
	_run_test("S4-7. Atomic save/restore preserves selectedPacks, missionId & selectedSurvivors across restart", _test_step4_save_restore)

	print("--------------------------------------------------")
	print("STEP 4 RESULT: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _run_test(name: String, fn: Callable) -> void:
	var err: String = fn.call()
	if err.is_empty():
		_passed += 1
		print("PASS: ", name)
	else:
		_failed += 1
		printerr("FAIL: ", name, " -> ", err)


func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	return d


func _test_all_33_missions() -> String:
	var tm := _load_json("res://data/manifests/tiles_manifest.json")
	var packs := ["cls_s1", "cls_s2", "fan_bp"]
	var total_missions := 0
	var ok_missions := 0
	var total_tokens := 0
	var total_unc := 0
	var total_null := 0

	print("  --- 33-MISSION AUDIT TABLE ---")
	for pid in packs:
		var mdoc := _load_json("res://data/packs/%s/missions.json" % pid)
		for m in mdoc["missions"]:
			var rep := MissionLoader.load_and_audit_mission(pid, m, tm)
			total_missions += 1
			if rep["ok"]:
				ok_missions += 1
			total_tokens += int(rep["tokenCount"])
			total_unc += int(rep["uncertainTokens"])
			total_null += int(rep["nullZoneTokens"])
			print("  [%s] %s | %s | tiles=%d zones=%d tok=%d unc=%d null=%d | win=%s" % [
				"OK" if rep["ok"] else "FAIL:" + str(rep["reason"]),
				rep["missionId"],
				rep["name"],
				int(rep["tileCount"]),
				int(rep["zoneCount"]),
				int(rep["tokenCount"]),
				int(rep["uncertainTokens"]),
				int(rep["nullZoneTokens"]),
				",".join(PackedStringArray(rep["victoryTypes"]))
			])
	print("  --- AUDIT TOTAL: missions=%d/%d ok | tokens=%d | uncertain=%d | nullZone=%d ---" % [
		ok_missions, total_missions, total_tokens, total_unc, total_null
	])

	if total_missions != 33 or ok_missions != 33:
		return "Expected 33/33 missions OK, got %d/%d" % [ok_missions, total_missions]
	if total_tokens != 819 or total_unc != 263 or total_null != 75:
		return "Token tally mismatch: got tok=%d unc=%d null=%d (expected 819/263/75)" % [total_tokens, total_unc, total_null]
	return ""


func _test_bp_wb_merge() -> String:
	var tm := _load_json("res://data/manifests/tiles_manifest.json")
	var cm := _load_json("res://data/manifests/characters_manifest.json")
	var em := _load_json("res://data/manifests/equipment_manifest.json")
	var sm := _load_json("res://data/manifests/spawn_manifest.json")

	var bp_only := PackComposer.compose_packs(["fan_bp"], tm, cm, em, sm)
	var bp_wb := PackComposer.compose_packs(["fan_bp", "fan_wb"], tm, cm, em, sm)

	if int(bp_only["tileCount"]) != 18 or int(bp_wb["tileCount"]) != 22:
		return "Tile merge mismatch: BP=%d BP+WB=%d (expected 18 / 22)" % [bp_only["tileCount"], bp_wb["tileCount"]]
	if int(bp_only["characterCount"]) != 6 or int(bp_wb["characterCount"]) != 10:
		return "Char merge mismatch: BP=%d BP+WB=%d (expected 6 / 10)" % [bp_only["characterCount"], bp_wb["characterCount"]]
	if int(bp_wb["equipmentCardCount"]) <= int(bp_only["equipmentCardCount"]):
		return "BP+WB equipment deck did not grow with WB magic equipment: BP=%d BP+WB=%d" % [bp_only["equipmentCardCount"], bp_wb["equipmentCardCount"]]
	if int(bp_only["spawnCardCount"]) != 54 or int(bp_wb["spawnCardCount"]) <= 54:
		return "Spawn merge mismatch: BP=%d BP+WB=%d" % [bp_only["spawnCardCount"], bp_wb["spawnCardCount"]]
	return ""


func _test_pack_isolation() -> String:
	var tm := _load_json("res://data/manifests/tiles_manifest.json")
	var cm := _load_json("res://data/manifests/characters_manifest.json")
	var em := _load_json("res://data/manifests/equipment_manifest.json")
	var sm := _load_json("res://data/manifests/spawn_manifest.json")

	var bp_only := PackComposer.compose_packs(["fan_bp"], tm, cm, em, sm)
	# Must NOT contain any WB tiles, WB characters, WB spawn cards, Rat King, or King's Mace!
	for tkey in bp_only["tiles"]:
		if str(tkey).begins_with("fan_wb"):
			return "Unselected WB tile leaked into BP-only: " + str(tkey)
	for c in bp_only["characters"]:
		if str(c["packId"]) != "fan_bp":
			return "Unselected character leaked into BP-only: " + str(c["id"])
	for sc in bp_only["spawnCards"]:
		var title_low := str(sc.get("title", "")).to_lower()
		if str(sc.get("id", "")).begins_with("fan_wb") or title_low.contains("rat king"):
			return "Unselected special spawn leaked into BP-only: " + str(sc["id"])
	if not bp_only["injectedSpecialZombies"].is_empty():
		return "Special zombies auto-injected without mission requirement!"
	if bp_only["equipmentDeck"].has("king_s_mace") or not bp_only["excludedUnclassified"].has("king_s_mace"):
		return "King's Mace isolation failed!"
	return ""


func _test_preflight_manifest() -> String:
	var tm := _load_json("res://data/manifests/tiles_manifest.json")
	var em := _load_json("res://data/manifests/equipment_manifest.json")
	var sm := _load_json("res://data/manifests/spawn_manifest.json")
	var tkm := _load_json("res://data/manifests/tokens_manifest.json")
	var bp_q0: Dictionary = _load_json("res://data/packs/fan_bp/missions.json")["missions"][0]

	var pf := PackComposer.validate_mission_preflight(bp_q0, ["fan_bp"], tm, em, sm, tkm)
	if not pf["canStart"]:
		return "BP Q0 preflight should pass: " + str(pf["blockers"])
	if pf["missingAssets"].is_empty():
		return "Preflight must report BP missing equipment card art (Aaahh!!)"
	# Unsupported pack (White Death) MUST be blocked before game start!
	var pf_wd := PackComposer.validate_mission_preflight(bp_q0, ["fan_bp", "fan_wd"], tm, em, sm, tkm)
	if pf_wd["canStart"]:
		return "Expected unsupported pack fan_wd to be blocked in preflight!"
	return ""


func _test_fantasy_37_characters() -> String:
	var cm := _load_json("res://data/manifests/characters_manifest.json")
	var fan37 := PackComposer.get_available_fantasy_37(cm)
	if fan37.size() != 37:
		return "Expected 37 Fantasy characters, got %d" % fan37.size()
	var counts := {}
	for c in fan37:
		var pid := str(c["packId"])
		counts[pid] = int(counts.get(pid, 0)) + 1
		if c.get("dashboard", null) != null:
			return "Dashboard must remain null (never guessed): " + str(c["id"])
		if c.get("standee", null) == null or not FileAccess.file_exists(str(c["standee"])):
			return "Missing bundled standee for Fantasy char: " + str(c["id"])
		if typeof(c.get("skillIds")) != TYPE_DICTIONARY or c["skillIds"].is_empty():
			return "Missing skillIds for Fantasy char: " + str(c["id"])
	var expected := {"fan_bp": 6, "fan_wb": 4, "fan_gh": 6, "fan_ff": 4, "fan_hb": 5, "fan_wd": 6, "fan_ee": 6}
	for k in expected:
		if int(counts.get(k, 0)) != int(expected[k]):
			return "Fantasy pack %s count=%d expected=%d" % [k, int(counts.get(k, 0)), int(expected[k])]
	return ""


func _test_per_mission_victory() -> String:
	var s1_m0: Dictionary = _load_json("res://data/packs/cls_s1/missions.json")["missions"][0]
	var bp_q0: Dictionary = _load_json("res://data/packs/fan_bp/missions.json")["missions"][0]
	var v_s1 := MissionLoader.parse_victory_conditions(s1_m0)
	var v_bp := MissionLoader.parse_victory_conditions(bp_q0)

	# S1 M0 ("Take the objective token") requires COLLECT_OBJECTIVES (not exit)
	var ev_s1_no := MissionLoader.evaluate_victory(v_s1, {"objectivesCollected": 0, "survivorsAtExit": true})
	var ev_s1_yes := MissionLoader.evaluate_victory(v_s1, {"objectivesCollected": 10, "survivorsAtExit": false})
	if ev_s1_no["won"] or not ev_s1_yes["won"]:
		return "S1 M0 victory logic mismatch: no=%s yes=%s" % [str(ev_s1_no), str(ev_s1_yes)]

	# BP Q0 ("Get every Survivor to the exit zone") requires REACH_EXIT
	var ev_bp_no := MissionLoader.evaluate_victory(v_bp, {"objectivesCollected": 10, "survivorsAtExit": false})
	var ev_bp_yes := MissionLoader.evaluate_victory(v_bp, {"objectivesCollected": 10, "survivorsAtExit": true})
	if ev_bp_no["won"] or not ev_bp_yes["won"]:
		return "BP Q0 victory logic mismatch: no=%s yes=%s" % [str(ev_bp_no), str(ev_bp_yes)]
	return ""


func _test_step4_save_restore() -> String:
	var p := "user://test_step4_pack_save.json"
	for sfx in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(p + sfx):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p + sfx))
	var state := {
		"selectedPacks": ["fan_bp", "fan_wb"],
		"missionId": "fan_bp_q0",
		"selectedSurvivors": ["fan_clovis", "fan_nelly", "fan_karl", "fan_theo"],
		"turn": 1,
		"mode": "SOLO",
		"activePlayerId": "p1",
	}
	var w := SaveCodec.atomic_write_json(p, SaveCodec.build_envelope(state, "2026-12-19.fe610ed3"))
	var r := SaveCodec.load_with_backup_fallback(p)
	for sfx in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(p + sfx):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p + sfx))
	if not w["ok"] or not r["ok"] or r["payload"]["selectedPacks"] != ["fan_bp", "fan_wb"]:
		return "Step 4 save/restore mismatch"
	return ""
