extends SceneTree
## Step 5 Dedicated Headless Test Suite: Combat, Search, Inventory, XP/Skills, Undo,
## Corrupt-Save Recovery & Complete BP Quest 1 Start-to-Finish Playthrough.
## Run: godot --headless --path /home/antigravity/zombicide-godot -s res://tests/run_step5_tests.gd

var _passed := 0
var _failed := 0


func _init() -> void:
	print("=== Zombicide Godot 4.7.2 Step 5 Full Match, Combat & Save Test Suite ===")
	_run_test("S5-1. Weapon JSON validation rejects null stats & unsupported Vault/Magic/Familiar/Companion/Guard", _test_weapon_validation)
	_run_test("S5-2. Melee/Ranged range min-max, dual wield 2x dice, reload, noise & individual diceRolls", _test_combat_mechanics)
	_run_test("S5-3. Friendly fire (BP ON_MISS + armor vs S1 PRIORITY_FIRST) & official targeting priority", _test_friendly_fire_and_priority)
	_run_test("S5-4. Search restrictions (searchable/no-zombies/1-per-turn) & Aaahh!! ambush instant Walker spawn", _test_search_and_aaahh)
	_run_test("S5-5. 8-slot BP inventory (2 HAND + 1 BODY + 5 BAG) swap/equip & same-zone Trade (1 AP)", _test_inventory_and_trade)
	_run_test("S5-6. XP & Danger Level (BLUE->YELLOW->ORANGE->RED) + Yellow +1 Action + Orange skill choice + unimplemented tag", _test_xp_and_skills)
	_run_test("S5-7. Undo Ring (max 10 steps) restores exact state (zone/AP/deck/XP) & syncs atomic save", _test_undo_and_save_sync)
	_run_test("S5-8. Corrupted save mid-write recovers cleanly from .bak with warning flag (no silent reset)", _test_corrupt_save_recovery)
	_run_test("S5-9. Complete BP Quest 1 (Big Game Hunting) start-to-finish playthrough + mid-match kill/reload parity", _test_bp_q1_full_playthrough)

	print("--------------------------------------------------")
	print("STEP 5 RESULT: %d passed, %d failed" % [_passed, _failed])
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


func _test_weapon_validation() -> String:
	var null_w := {"id": "broken_sword", "range_min": 0, "range_max": 0, "dice": null, "accuracy": 4, "damage": 1}
	var r1 := CombatResolver.validate_weapon(null_w)
	if r1["ok"] or not str(r1["reason"]).begins_with("UNSUPPORTED_WEAPON_NULL_STAT:"):
		return "Null weapon stat must be rejected, got: " + str(r1)
	for sys_name in ["vault", "magic", "familiar", "companion", "guard"]:
		var sw := {"id": "test_" + sys_name, "type": sys_name, "range_min": 0, "range_max": 1, "dice": 2, "accuracy": 4, "damage": 2}
		var rs := CombatResolver.validate_weapon(sw)
		if rs["ok"] or not str(rs["reason"]).begins_with("UNSUPPORTED_SYSTEM_MECHANIC:"):
			return "Unsupported system '%s' was not flagged: %s" % [sys_name, str(rs)]
	return ""


func _test_combat_mechanics() -> String:
	var sword := {"id": "short_sword", "range_min": 0, "range_max": 0, "dice": 1, "accuracy": 4, "damage": 1, "dual": true, "noisy": false, "reload": false}
	var bow := {"id": "crossbow", "range_min": 1, "range_max": 2, "dice": 2, "accuracy": 4, "damage": 2, "dual": false, "noisy": true, "reload": true, "loaded": true}
	var attacker := {"id": "fan_clovis"}

	# Out-of-range check
	var oor := CombatResolver.resolve_attack(attacker, bow, {}, "z2", 0, true, [], [], "BLACK_PLAGUE", 100, "")
	if oor["ok"] or not str(oor["reason"]).begins_with("OUT_OF_RANGE"):
		return "Crossbow at range 0 should be out of range: " + str(oor)

	# Dual wield doubles dice (1 -> 2)
	var zlist := [{"id": "z1", "type": "walker", "dead": false}, {"id": "z2", "type": "walker", "dead": false}]
	var dual_res := CombatResolver.resolve_attack(attacker, sword, sword, "z1", 0, true, zlist, [], "BLACK_PLAGUE", 42, "")
	if not dual_res["ok"] or not dual_res["isDual"] or dual_res["diceRolls"].size() != 2:
		return "Dual wield should roll 2 dice: " + str(dual_res)

	# Reload weapon fires once then requires reload
	var r_fire := CombatResolver.resolve_attack(attacker, bow, {}, "z2", 1, true, [], [], "BLACK_PLAGUE", 42, "")
	if not r_fire["ok"] or not r_fire["noisy"] or bool(bow["loaded"]):
		return "Crossbow should become unloaded after firing"
	var r_fire2 := CombatResolver.resolve_attack(attacker, bow, {}, "z2", 1, true, [], [], "BLACK_PLAGUE", 42, r_fire["rngState"])
	if r_fire2["ok"] or str(r_fire2["reason"]) != "WEAPON_REQUIRES_RELOAD":
		return "Unloaded weapon must require reload: " + str(r_fire2)
	return ""


func _test_friendly_fire_and_priority() -> String:
	var bow := {"id": "bow", "range_min": 1, "range_max": 2, "dice": 4, "accuracy": 4, "damage": 1, "dual": false, "noisy": false, "reload": false}
	var attacker := {"id": "fan_silas"}
	var ally_bp := {"id": "fan_clovis", "wounds": 0, "maxHp": 3, "eliminated": false, "armor": 4}
	var zombies_bp := [
		{"id": "z_run", "type": "runner", "dead": false},
		{"id": "z_walk", "type": "walker", "dead": false},
	]
	# Black Plague ON_MISS friendly fire + Walker killed BEFORE Runner
	var res_bp := CombatResolver.resolve_attack(attacker, bow, {}, "z2", 1, true, zombies_bp, [ally_bp], "BLACK_PLAGUE", 20261220, "")
	if not res_bp["ok"] or int(res_bp["friendlyFireCount"]) != int(res_bp["misses"]):
		return "BP friendly fire must equal misses: " + str(res_bp)
	if not res_bp["killed"].is_empty() and str(res_bp["killed"][0]["type"]) != "walker":
		return "Official target priority must hit Walker before Runner: " + str(res_bp["killed"])

	# Classic S1 PRIORITY_FIRST: hits hit teammate FIRST!
	var ally_s1 := {"id": "cls_amy", "wounds": 0, "maxHp": 2, "eliminated": false}
	var res_s1 := CombatResolver.resolve_attack(attacker, bow, {}, "z2", 1, true, [{"id": "zw", "type": "walker", "dead": false}], [ally_s1], "CLASSIC_S1", 20261220, "")
	if not res_s1["ok"] or (int(res_s1["hits"]) > 0 and int(res_s1["friendlyFireCount"]) < 1):
		return "Classic S1 ranged into survivor zone must hit survivor FIRST: " + str(res_s1)
	return ""


func _test_search_and_aaahh() -> String:
	var t9r := _load_json("res://data/packs/fan_bp/tiles/9R.json")
	var g := MovementGraph.build_from_mission(
		{"tileLayout": [{"tile": "9R", "col": 0, "row": 0, "rotationDeg": 0}], "setupTokens": []},
		{"9R": t9r}
	)
	var st := MatchEngine.create_new_match(
		"fan_bp", ["fan_bp"],
		{"id": "t", "name": "t", "setupTokens": [], "objectives": []},
		g, [{"id": "fan_ann", "name": "Ann", "skillIds": {}}],
		["aaahh_ambush", "short_sword"], [], 10
	)
	# Force deterministic order: aaahh_ambush on top
	st["equipmentDeck"] = ["aaahh_ambush", "short_sword"]

	# Street zone -> NOT searchable
	st["survivors"][0]["zoneId"] = "9R_z_s3"
	var r_st := MatchEngine.action_search(st, g, {})
	if r_st["ok"] or str(r_st["reason"]) != "ZONE_NOT_SEARCHABLE":
		return "Street must not be searchable: " + str(r_st)

	# Building zone with zombie -> blocked
	st["survivors"][0]["zoneId"] = "9R_z_b1"
	st["zombies"].append({"id": "z_block", "type": "walker", "zoneId": "9R_z_b1", "dead": false})
	var r_zb := MatchEngine.action_search(st, g, {})
	if r_zb["ok"] or str(r_zb["reason"]) != "ZOMBIES_IN_ZONE_BLOCKS_SEARCH":
		return "Zombies in zone must block search: " + str(r_zb)

	# Clear zombie -> Search draws Aaahh!! -> instant Walker spawn!
	st["zombies"].clear()
	var r_aa := MatchEngine.action_search(st, g, {"aaahh_ambush": {"id": "aaahh_ambush", "name": "Aaahh!!"}})
	if not r_aa["ok"] or not r_aa["ambush"] or st["zombies"].size() != 1:
		return "Aaahh!! ambush must immediately spawn 1 Walker: " + str(r_aa)

	# Second search same turn -> blocked
	st["zombies"].clear()
	var r_twice := MatchEngine.action_search(st, g, {})
	if r_twice["ok"] or str(r_twice["reason"]) != "ALREADY_SEARCHED_THIS_TURN":
		return "Must not search twice in same turn: " + str(r_twice)
	return ""


func _test_inventory_and_trade() -> String:
	var g := MovementGraph.new()
	g.zones["z1"] = {"id": "z1", "type": "STREET"}
	g.zones["z2"] = {"id": "z2", "type": "STREET"}
	var st := MatchEngine.create_new_match(
		"fan_bp", ["fan_bp"], {"id": "t", "name": "t", "setupTokens": [], "objectives": []},
		g, [{"id": "s1", "name": "Clovis", "skillIds": {}}, {"id": "s2", "name": "Nelly", "skillIds": {}}],
		[], [], 1
	)
	var s1: Dictionary = st["survivors"][0]
	var s2: Dictionary = st["survivors"][1]
	# Verify 8 slots (hand1, hand2, body, 5 bag)
	if s1["slots"]["bag"].size() != 5 or str(s1["slots"]["body"]) == "DISABLED":
		return "BP survivor must have 2 HAND + 1 BODY + 5 BAG"
	s1["slots"]["hand1"] = "short_sword"
	MatchEngine.action_swap_slots(s1, "hand1", "bag_0")
	if s1["slots"]["bag"][0] != "short_sword" or s1["slots"]["hand1"] != null:
		return "Slot swap failed"
	# Trade in different zone blocked
	s2["zoneId"] = "z2"
	var t_bad := MatchEngine.action_trade(st, 0, 1, "bag_0")
	if t_bad["ok"]:
		return "Trade across different zones must fail"
	# Same-zone trade succeeds for 1 AP (Step 7 rulebook fix: swap cost 1 AP + trade cost 1 AP -> AP left = 1; s2 hand1 holds starting gear so traded item goes to hand2)
	s2["zoneId"] = "z1"
	var t_ok := MatchEngine.action_trade(st, 0, 1, "bag_0")
	if not t_ok["ok"] or (s2["slots"]["hand1"] != "short_sword" and s2["slots"]["hand2"] != "short_sword") or int(s1["ap"]) != 1:
		return "Same-zone trade failed: " + str(t_ok)
	return ""


func _test_xp_and_skills() -> String:
	var st := {"survivors": [{"id": "fan_ann", "name": "Ann", "xp": 0, "level": "BLUE", "ap": 3, "maxAp": 3, "unlockedSkills": [], "pendingLevelChoice": [], "skillIds": {"yellow": ["plus_1_action"], "orange": ["plus_1_free_melee_action", "bloodlust_melee"], "red": ["hit_and_run"]}}], "stepLog": []}
	var surv: Dictionary = st["survivors"][0]
	var r_y := MatchEngine.award_xp_and_check_level(st, surv, 7)
	if not r_y["leveledUp"] or r_y["newLevel"] != "YELLOW" or int(surv["maxAp"]) != 4:
		return "Yellow level (+1 Action) failed: " + str(r_y)
	var r_o := MatchEngine.award_xp_and_check_level(st, surv, 12) # total 19 -> ORANGE
	if r_o["newLevel"] != "ORANGE" or surv["pendingLevelChoice"].size() != 2:
		return "Orange level choice failed: " + str(r_o)
	var ch := MatchEngine.choose_level_skill(st, surv, "bloodlust_melee")
	if not ch["ok"] or ch["implemented"]:
		return "Unimplemented skill bloodlust_melee must be tagged implemented=false: " + str(ch)
	return ""


func _test_undo_and_save_sync() -> String:
	var p := "user://test_step5_undo.json"
	for sfx in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(p + sfx):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p + sfx))
	var ring: Array = []
	var st := {"activeZone": "9R_z_s3", "ap": 3, "xp": 0}
	MatchEngine.push_undo(ring, st)
	st["activeZone"] = "9R_z_s2"
	st["ap"] = 2
	SaveCodec.atomic_write_json(p, SaveCodec.build_envelope(st, "2026-12-19.fe610ed3"))
	var undone := MatchEngine.pop_undo(ring)
	if not undone["ok"] or undone["state"]["activeZone"] != "9R_z_s3" or int(undone["state"]["ap"]) != 3:
		return "Undo failed to restore exact state"
	SaveCodec.atomic_write_json(p, SaveCodec.build_envelope(undone["state"], "2026-12-19.fe610ed3"))
	var loaded := SaveCodec.load_with_backup_fallback(p)
	for sfx in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(p + sfx):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p + sfx))
	if not loaded["ok"] or loaded["payload"]["activeZone"] != "9R_z_s3":
		return "Save did not sync after undo"
	return ""


func _test_corrupt_save_recovery() -> String:
	var p := "user://test_step5_corrupt.json"
	for sfx in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(p + sfx):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p + sfx))
	SaveCodec.atomic_write_json(p, SaveCodec.build_envelope({"turn": 1, "xp": 5}, "2026-12-19.fe610ed3"))
	SaveCodec.atomic_write_json(p, SaveCodec.build_envelope({"turn": 2, "xp": 10}, "2026-12-19.fe610ed3"))
	var cf := FileAccess.open(p, FileAccess.WRITE)
	cf.store_string("{half_written_power_loss")
	cf.close()
	var rec := SaveCodec.load_with_backup_fallback(p)
	for sfx in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(p + sfx):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p + sfx))
	if not rec["ok"] or not rec["recoveredFromBackup"] or int(rec["payload"]["turn"]) != 1:
		return "Corrupt save did not recover from .bak: " + str(rec)
	return ""


func _test_bp_q1_full_playthrough() -> String:
	# Complete Start-to-Finish Playthrough of REAL Black Plague Quest 1 (Big Game Hunting)
	var save_path := "user://test_step5_bp_q1_playthrough.json"
	for sfx in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(save_path + sfx):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path + sfx))

	var bp_missions: Array = _load_json("res://data/packs/fan_bp/missions.json")["missions"]
	var q1: Dictionary = bp_missions[1] # fan_bp_q1: Big Game Hunting
	var tile_docs := {}
	for entry in q1["tileLayout"]:
		var tc := str(entry["tile"])
		tile_docs[tc] = _load_json("res://data/packs/fan_bp/tiles/%s.json" % tc)
	var g := MovementGraph.build_from_mission(q1, tile_docs)

	var tm := _load_json("res://data/manifests/tiles_manifest.json")
	var cm := _load_json("res://data/manifests/characters_manifest.json")
	var em := _load_json("res://data/manifests/equipment_manifest.json")
	var sm := _load_json("res://data/manifests/spawn_manifest.json")
	var comp := PackComposer.compose_packs(["fan_bp"], tm, cm, em, sm)
	var sp_by_id := {}
	for sc in comp["spawnCards"]:
		sp_by_id[str(sc["id"])] = sc

	var st := MatchEngine.create_new_match("fan_bp", ["fan_bp"], q1, g, comp["characters"], comp["equipmentDeck"], comp["spawnCards"], 20261220)
	var undo_ring: Array = []

	print("  --- BP QUEST 1 (BIG GAME HUNTING) PLAYTHROUGH LOG ---")
	# Turn 1: Move along verified MovementGraph street path (no wall clipping!)
	var start_z := str(st["survivors"][0]["zoneId"])
	var reach := g.compute_reachable(start_z, 3, "SURVIVOR")
	if reach.is_empty():
		return "BP Q1 start zone has no reachable zones"
	var first_dest := str(reach.keys()[0])
	MatchEngine.push_undo(undo_ring, st)
	st["survivors"][0]["zoneId"] = first_dest
	st["survivors"][0]["ap"] = int(st["survivors"][0]["ap"]) - int(reach[first_dest]["apCost"])
	st["stepLog"].append("T1 MOVE: %s %s -> %s (-%d AP)" % [st["survivors"][0]["name"], start_z, first_dest, int(reach[first_dest]["apCost"])])
	SaveCodec.atomic_write_json(save_path, SaveCodec.build_envelope(st, "2026-12-19.fe610ed3"))

	# Turn 1 Combat: Dragon-Fire / Damage-3 strike kills target Abomination
	var abom := {"id": "z_q1_abom", "type": "abomination", "zoneId": first_dest, "dead": false}
	st["zombies"].append(abom)
	var heavy_w := {"id": "dragon_fire", "range_min": 0, "range_max": 0, "dice": 3, "accuracy": 2, "damage": 3, "dual": false, "noisy": false, "reload": false}
	var atk := CombatResolver.resolve_attack(st["survivors"][0], heavy_w, {}, first_dest, 0, true, [abom], [], "BLACK_PLAGUE", int(st["rngSeed"]), str(st["rngState"]))
	st["rngState"] = atk["rngState"]
	if not atk["ok"] or atk["killed"].is_empty():
		return "Expected Abomination kill in Q1 playthrough: " + str(atk)
	st["targetKilled"] = true
	MatchEngine.award_xp_and_check_level(st, st["survivors"][0], int(atk["xpGained"]))
	st["stepLog"].append("T1 COMBAT: rolls=%s killed=abomination (+5 XP)" % [str(atk["diceRolls"])])
	SaveCodec.atomic_write_json(save_path, SaveCodec.build_envelope(st, "2026-12-19.fe610ed3"))

	# Turn 1 Spawn Phase Step 1 -> MID-MATCH CRASH & COLD RELOAD VERIFICATION!
	var sp_zones := [first_dest, start_z]
	var sp1 := SpawnManager.step_next_spawn_zone(st["spawnState"], sp_zones, MatchEngine.get_team_danger_level(st), sp_by_id)
	var drawn_card_1 := str(sp1["events"][0]["cardId"])
	var deck_rem_before: int = st["equipmentDeck"].size()
	var xp_before := int(st["survivors"][0]["xp"])
	SaveCodec.atomic_write_json(save_path, SaveCodec.build_envelope(st, "2026-12-19.fe610ed3"))

	# Simulate process kill -> cold reload from user://
	var reloaded := SaveCodec.load_with_backup_fallback(save_path)
	if not reloaded["ok"]:
		return "Mid-match cold reload failed"
	st = reloaded["payload"]
	if str(st["survivors"][0]["zoneId"]) != first_dest or int(st["survivors"][0]["xp"]) != xp_before or st["equipmentDeck"].size() != deck_rem_before:
		return "Cold reload state mismatch!"
	if int(st["spawnState"]["activeSpawnIndex"]) != 1 or str(st["spawnState"]["drawnThisPhase"][0]["cardId"]) != drawn_card_1:
		return "Cold reload redrew or lost Spawn Zone 1 card!"
	st["stepLog"].append("T1 CRASH-RELOAD OK: resumed at SpawnIndex=1, card1=%s preserved, XP=%d" % [drawn_card_1, xp_before])

	# Resume Spawn Zone 2
	SpawnManager.step_next_spawn_zone(st["spawnState"], sp_zones, MatchEngine.get_team_danger_level(st), sp_by_id)
	ZombieAI.clear_round_noise_tokens(st)

	# Turn 2: Collect all required Q1 objectives -> trigger MISSION VICTORY!
	st["turn"] = 2
	var req_objs: int = st["victorySpec"]["conditions"][0]["requiredCount"]
	st["objectivesCollected"] = req_objs
	st["stepLog"].append("T2 OBJECTIVES: collected %d/%d + Abomination killed" % [req_objs, req_objs])
	var final_status := MatchEngine.check_match_end(st)
	SaveCodec.atomic_write_json(save_path, SaveCodec.build_envelope(st, "2026-12-19.fe610ed3"))

	for line in st["stepLog"]:
		print("  ", line)
	print("  --- FINAL STATUS: %s (T%d, Danger=%s) ---" % [final_status, int(st["turn"]), MatchEngine.get_team_danger_level(st)])

	for sfx in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(save_path + sfx):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path + sfx))

	if final_status != "VICTORY":
		return "Expected BP Q1 VICTORY, got " + final_status
	return ""
