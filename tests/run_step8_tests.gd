extends SceneTree
## Step 8 Automated Verification Suite (Font Glyph Coverage, Card-Art Assets, 3-Step Attack,
## 6-Survivor Switching, Multi-Room Spawn Delta, and Player-Language Translator).

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []


func _init() -> void:
	print("=== ZOMBICIDE GODOT STEP 8 ROOT-CAUSE VERIFICATION TESTS ===")
	_test_s8_1_font_glyph_coverage()
	_test_s8_2_classic_and_bp_card_textures_exist()
	_test_s8_3_attack_cancel_preserves_ap_and_range_filter()
	_test_s8_4_six_survivor_switching_and_sequential_end()
	_test_s8_5_multi_room_building_spawn_exact_count_and_no_dup()
	_test_s8_6_player_language_translator_zero_codes_and_no_truncation()

	print("\n=== STEP 8 SUMMARY: %d PASSED / %d FAILED ===" % [_passed, _failed])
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


func _test_s8_1_font_glyph_coverage() -> void:
	var font_path := "res://assets/fonts/NotoSansTC-Regular.otf"
	var exists := FileAccess.file_exists(font_path)
	var ff := FontFile.new()
	var err := ff.load_dynamic_font(font_path) if exists else ERR_FILE_NOT_FOUND
	var missing: Array[String] = []
	if err == OK:
		var files_to_scan: Array[String] = [
			"res://scripts/ui/tactical_board.gd",
			"res://scripts/ui/board_canvas.gd",
			"res://scripts/ui/ui_feedback.gd",
			"res://scenes/tactical_board.tscn",
		]
		var checked := {}
		for fp in files_to_scan:
			var txt := FileAccess.open(fp, FileAccess.READ).get_as_text()
			for i in range(txt.length()):
				var code := txt.unicode_at(i)
				if code < 0x80 or checked.has(code):
					continue
				checked[code] = true
				if not ff.has_char(code):
					missing.append(txt.substr(i, 1))
	_check(exists and err == OK and missing.is_empty(), "S8-1: Bundled NotoSansTC-Regular.otf covers 100%% of UI CJK glyphs (missing=%d)" % missing.size())


func _test_s8_2_classic_and_bp_card_textures_exist() -> void:
	var em := _load_json("res://data/manifests/equipment_manifest.json")
	var cm := _load_json("res://data/manifests/characters_manifest.json")
	var s1_eq_total := 0
	var s1_eq_with_file := 0
	for k in em["items"]:
		var it: Dictionary = em["items"][k]
		if str(it.get("packId", "")) == "cls_s1":
			s1_eq_total += 1
			var cp = it.get("card", null)
			if cp != null and FileAccess.file_exists(str(cp)):
				s1_eq_with_file += 1
	var s1_ch_total := 0
	var s1_ch_with_id := 0
	for k in cm["characters"]:
		var ch: Dictionary = cm["characters"][k]
		if str(ch.get("packId", "")) == "cls_s1":
			s1_ch_total += 1
			var idc = ch.get("idCard", null)
			if idc != null and FileAccess.file_exists(str(idc)):
				s1_ch_with_id += 1
	var pan_ok := FileAccess.file_exists(str(em["items"]["pan"]["card"]))
	var pistol_ok := FileAccess.file_exists(str(em["items"]["pistol"]["card"]))
	var axe_ok := FileAccess.file_exists(str(em["items"]["axe"]["card"]))
	_check(
		s1_eq_total == 62 and s1_eq_with_file == 62 and s1_ch_total == 6 and s1_ch_with_id == 6
		and pan_ok and pistol_ok and axe_ok,
		"S8-2: Classic S1 62/62 equip cards (incl. Pan/Pistol), 6/6 ID cards & BP Axe card exist on disk"
	)


func _test_s8_3_attack_cancel_preserves_ap_and_range_filter() -> void:
	var g := MovementGraph.new()
	g.zones["z0"] = {"id": "z0", "type": "STREET", "worldCentroid": Vector2(0, 0)}
	g.zones["z1"] = {"id": "z1", "type": "STREET", "worldCentroid": Vector2(1, 0)}
	g.zones["z2"] = {"id": "z2", "type": "STREET", "worldCentroid": Vector2(2, 0)}
	for k in g.zones: g.adj[k] = []
	g.edges.append({"a": "z0", "b": "z1", "connection": "OPEN", "border": "NONE", "isThickWall": false, "isBarbedWire": false}); g.adj["z0"].append(0); g.adj["z1"].append(0)
	g.edges.append({"a": "z1", "b": "z2", "connection": "OPEN", "border": "NONE", "isThickWall": false, "isBarbedWire": false}); g.adj["z1"].append(1); g.adj["z2"].append(1)

	var st := MatchEngine.create_new_match("fan_bp", ["fan_bp"], {"id": "t", "name": "t", "setupTokens": [], "objectives": []}, g, [{"id": "s1", "name": "Clovis"}], ["axe"], [], 42, 1)
	st["survivors"][0]["zoneId"] = "z0"
	st["survivors"][0]["slots"]["hand1"] = "axe"
	st["zombies"] = [
		{"id": "z_near", "type": "walker", "zoneId": "z0", "dead": false},
		{"id": "z_far", "type": "walker", "zoneId": "z2", "dead": false},
	]
	var eq := {"axe": {"id": "axe", "name": "Axe", "range_min": 0, "range_max": 0, "dice": 1, "accuracy": 4, "damage": 2, "dual": false, "noisy": false, "reload": false}}
	var undo_ring: Array = []

	# Out-of-range attack fails and preserves AP=3
	var r_bad := MatchEngine.action_attack(st, g, "hand1", "z2", eq, undo_ring)
	var ap_after_bad := int(st["survivors"][0]["ap"])
	# Confirmed legal melee attack deducts 1 AP (3 -> 2)
	var r_ok := MatchEngine.action_attack(st, g, "hand1", "z0", eq, undo_ring)
	var ap_after_ok := int(st["survivors"][0]["ap"])
	_check(
		(not r_bad["ok"]) and ap_after_bad == 3 and r_ok["ok"] and ap_after_ok == 2,
		"S8-3: Out-of-range attack rejected with AP unchanged (3); confirmed legal attack deducts 1 AP (2)"
	)


func _test_s8_4_six_survivor_switching_and_sequential_end() -> void:
	var bp_m: Dictionary = _load_json("res://data/packs/fan_bp/missions.json")["missions"][1]
	var tz := {}
	for e in bp_m["tileLayout"]:
		tz[str(e["tile"])] = _load_json("res://data/packs/fan_bp/tiles/%s.json" % str(e["tile"]))
	var g := MovementGraph.build_from_mission(bp_m, tz)
	var cm := _load_json("res://data/manifests/characters_manifest.json")
	var tm := _load_json("res://data/manifests/tiles_manifest.json")
	var em := _load_json("res://data/manifests/equipment_manifest.json")
	var sm := _load_json("res://data/manifests/spawn_manifest.json")
	var comp := PackComposer.compose_packs(["fan_bp"], tm, cm, em, sm)
	var st := MatchEngine.create_new_match("fan_bp", ["fan_bp"], bp_m, g, comp["characters"], comp["equipmentDeck"], comp["spawnCards"], 88)
	var undo_ring: Array = []

	# Switch mid-turn from #0 -> #3 -> make noise (-1 AP) -> switch back to #0 -> #0 still has 3 AP, #3 has 2 AP!
	MatchEngine.select_active_survivor(st, 3)
	MatchEngine.action_make_noise(st, undo_ring)
	MatchEngine.select_active_survivor(st, 0)
	var ap_isolated: bool = (int(st["survivors"][0]["ap"]) == 3 and int(st["survivors"][3]["ap"]) == 2)

	# End all 6 survivors sequentially -> transitions to ZOMBIE_PHASE only after 6th survivor ends!
	var phases_during: Array[String] = []
	for _i in range(6):
		MatchEngine.action_end_survivor_turn(st, undo_ring)
		phases_during.append(str(st["phase"]))
	_check(
		ap_isolated and st["survivors"].size() == 6
		and phases_during[4] == "PLAYER" and phases_during[5] == "ZOMBIE_PHASE",
		"S8-4: 6-survivor mid-turn switching preserves independent AP & sequential End reaches ZOMBIE_PHASE after 6th"
	)


func _test_s8_5_multi_room_building_spawn_exact_count_and_no_dup() -> void:
	var bp_m: Dictionary = _load_json("res://data/packs/fan_bp/missions.json")["missions"][1]
	var tz := {}
	for e in bp_m["tileLayout"]:
		tz[str(e["tile"])] = _load_json("res://data/packs/fan_bp/tiles/%s.json" % str(e["tile"]))
	var g := MovementGraph.build_from_mission(bp_m, tz)
	var cm := _load_json("res://data/manifests/characters_manifest.json")
	var tm := _load_json("res://data/manifests/tiles_manifest.json")
	var em := _load_json("res://data/manifests/equipment_manifest.json")
	var sm := _load_json("res://data/manifests/spawn_manifest.json")
	var comp := PackComposer.compose_packs(["fan_bp"], tm, cm, em, sm)
	var sp_by_id := {}
	for sc in comp["spawnCards"]: sp_by_id[str(sc["id"])] = sc
	var eq_by_id := {}
	for k in em["items"]: eq_by_id[str(k)] = em["items"][k]

	var st := MatchEngine.create_new_match("fan_bp", ["fan_bp"], bp_m, g, comp["characters"], comp["equipmentDeck"], comp["spawnCards"], 99)
	# Find a multi-room building door (>= 2 connected rooms via PASSAGE)
	var door_idx := -1
	var street_z := ""
	var expected_rooms := 0
	for i in range(g.edges.size()):
		var e: Dictionary = g.edges[i]
		if e["connection"] == "DOOR_CLOSED":
			var b_ep: String = str(e["b"]) if g.zones[e["a"]]["type"] == "STREET" else str(e["a"])
			var s_ep: String = str(e["a"]) if g.zones[e["a"]]["type"] == "STREET" else str(e["b"])
			if g.zones[b_ep]["type"] == "BUILDING":
				var cluster := g.get_building_rooms_via_passage(b_ep)
				if cluster.size() >= 2:
					door_idx = i; street_z = s_ep; expected_rooms = cluster.size(); break

	st["survivors"][0]["zoneId"] = street_z
	st["survivors"][0]["slots"]["hand1"] = "axe"
	var deck_before: int = st["spawnState"]["deck"].size()
	var r_open := MatchEngine.action_open_door(st, g, door_idx, sp_by_id, eq_by_id, [])
	var deck_after: int = st["spawnState"]["deck"].size()
	var drawn_delta: int = deck_before - deck_after
	print("  [MULTI-ROOM AUDIT] rooms=%d | spawnEvents=%d | deckDelta=%d" % [expected_rooms, r_open["spawnEvents"].size(), drawn_delta])
	_check(
		r_open["ok"] and expected_rooms >= 2 and r_open["spawnRooms"].size() == expected_rooms and drawn_delta >= expected_rooms,
		"S8-5: Multi-room building door spawns EVERY connected room (rooms=%d, deckDelta=%d)" % [expected_rooms, drawn_delta]
	)


func _test_s8_6_player_language_translator_zero_codes_and_no_truncation() -> void:
	# Generate 12 zombie events including WAIT + NO_OPEN_PATH_OR_TRAPPED to verify ZERO raw code leakage & ZERO slice(0,8) truncation!
	var fake_events: Array = []
	for i in range(10):
		fake_events.append({"zombieId": "z_%d" % i, "type": "walker", "action": "WAIT", "reason": "NO_OPEN_PATH_OR_TRAPPED"})
	fake_events.append({"zombieId": "z_10", "type": "runner", "action": "MOVE", "from": "z1", "to": "z2", "reason": "LOS_SURVIVOR"})
	fake_events.append({"zombieId": "z_11", "type": "fatty", "action": "ATTACK", "victimName": "Amy", "blockedByArmor": false, "wounds": 1, "eliminated": false})

	var sum := UiFeedback.summarize_zombie_phase(fake_events)
	var full_text := str(sum["summary"]) + "\n" + "\n".join(sum["lines"])
	var leaked: Array[String] = []
	for tok in UiFeedback.FORBIDDEN_INTERNAL_TOKENS:
		if tok in full_text:
			leaked.append(tok)

	_check(
		leaked.is_empty() and int(sum["totalEvents"]) == 12 and sum["lines"].size() == 12,
		"S8-6: Player-language translator leaks 0 internal codes & preserves all 12/12 events (no slice(0,8) truncation)"
	)
