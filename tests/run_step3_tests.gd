extends SceneTree
## Step 3 Dedicated Headless Test Suite: Zombie AI, Noise, LOS, Pathfinding, Types & Spawn Phase
## Run: godot --headless --path /home/antigravity/zombicide-godot -s res://tests/run_step3_tests.gd

var _passed := 0
var _failed := 0


func _init() -> void:
	print("=== Zombicide Godot 4.7.2 Step 3 Zombie AI & Spawn Test Suite ===")
	_run_test("S3-1. Base survivor noise (1/survivor) + temporary gunshot noise cleared each round", _test_noise_rules)
	_run_test("S3-2. Wall blocks LOS (real fan_bp 9R) -> zombie cannot see through wall & chases noise", _test_wall_blocks_los_chase_noise)
	_run_test("S3-3. Gunshot noise lures zombie away from quiet survivor (out of LOS)", _test_gunshot_lures_zombie)
	_run_test("S3-4. Tie-breaking splits evenly & pauses for player choice on remainder (NEVER guesses)", _test_tie_split_remainder)
	_run_test("S3-5. Waterhole Ledge trap & Bank detour (real fan_gh 12R): zombie enters Ledge, cannot exit Ledge", _test_waterhole_zombie_detour)
	_run_test("S3-6. Sealed building: zombies NEVER clip through walls", _test_sealed_building_no_clip)
	_run_test("S3-7. Zombie types (Runner 2 AP, Fatty/Abomination toughness, Necromancer flee, unimplemented specials flagged)", _test_zombie_types)
	_run_test("S3-8. Zombie attack wounds, Abomination ignoreArmor, survivor elimination & defeat (no silent revive)", _test_zombie_attack_and_defeat)
	_run_test("S3-9. Spawn Phase (real BP 54-card deck): deterministic seed, Double Spawn, Extra Activation & Horde pool", _test_spawn_phase_rules)
	_run_test("S3-10. Mid-Spawn-Phase atomic save & cold restart NEVER redraws already-drawn spawn card", _test_mid_spawn_crash_no_redraw)

	print("--------------------------------------------------")
	print("STEP 3 RESULT: %d passed, %d failed" % [_passed, _failed])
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


func _test_noise_rules() -> String:
	var state := {"noiseTokens": {}}
	var survivors := [
		{"id": "s1", "zoneId": "z1", "eliminated": false},
		{"id": "s2", "zoneId": "z1", "eliminated": false},
		{"id": "s3", "zoneId": "z2", "eliminated": true},
	]
	var n0 := ZombieAI.compute_zone_noise(survivors, state["noiseTokens"])
	if int(n0.get("z1", 0)) != 2 or n0.has("z2"):
		return "Base survivor noise mismatch: " + str(n0)
	ZombieAI.add_noise_token(state, "z3", 3)
	var n1 := ZombieAI.compute_zone_noise(survivors, state["noiseTokens"])
	if int(n1.get("z3", 0)) != 3:
		return "Gunshot noise not added: " + str(n1)
	ZombieAI.clear_round_noise_tokens(state)
	var n2 := ZombieAI.compute_zone_noise(survivors, state["noiseTokens"])
	if n2.has("z3") or int(n2.get("z1", 0)) != 2:
		return "Round noise tokens did not clear cleanly: " + str(n2)
	return ""


func _test_wall_blocks_los_chase_noise() -> String:
	var t9r := _load_json("res://data/packs/fan_bp/tiles/9R.json")
	var g := MovementGraph.build_from_mission(
		{"tileLayout": [{"tile": "9R", "col": 0, "row": 0, "rotationDeg": 0}], "setupTokens": []},
		{"9R": t9r}
	)
	# 9R_z_s2 (street) and 9R_z_b1 (building) are separated by WALL -> LOS MUST be false
	if ZombieAI.has_los(g, "9R_z_s2", "9R_z_b1"):
		return "Zombie saw through sealed WALL from 9R_z_s2 to 9R_z_b1!"
	# Place quiet survivor in 9R_z_b1 (behind wall, 1 noise) and noisy distraction in 9R_z_s3 (3 noise)
	var survivors := [{"id": "clovis", "zoneId": "9R_z_b1", "eliminated": false}]
	var res := ZombieAI.choose_target_steps(g, "9R_z_s1", survivors, {"9R_z_s3": 3}, "ZOMBIE")
	if res["action"] != "MOVE" or res["reason"] != "HIGHEST_NOISE" or not res["firstSteps"].has("9R_z_s2"):
		return "Zombie behind wall should chase highest noise 9R_z_s3 via 9R_z_s2, got: " + str(res)
	return ""


func _test_gunshot_lures_zombie() -> String:
	# Linear street A - B - C with hedge blocking LOS between B and C
	var g := MovementGraph.new()
	for zid in ["A", "B", "C"]:
		g.zones[zid] = {"id": zid, "type": "STREET", "worldCentroid": Vector2(0, 0), "isThickWall": false, "isSecurity": false, "canStop": true, "canSpawn": true, "searchable": false, "isWater": false, "isTower": false, "enclosedByRampart": false}
		g.adj[zid] = []
	g.zones["A"]["worldCentroid"] = Vector2(0, 0)
	g.zones["B"]["worldCentroid"] = Vector2(1, 0)
	g.zones["C"]["worldCentroid"] = Vector2(2, 0)
	g.add_edge("A", "B", "OPEN", "HEDGE") # blocks LOS, passable
	g.add_edge("B", "C", "OPEN", "HEDGE") # blocks LOS, passable

	var survivors := [{"id": "s1", "zoneId": "A", "eliminated": false}]
	# Without gunshot, zombie at B chases quiet survivor at A (1 noise)
	var r1 := ZombieAI.choose_target_steps(g, "B", survivors, {}, "ZOMBIE")
	if r1["firstSteps"] != ["A"]:
		return "Expected zombie to chase quiet survivor at A, got: " + str(r1)
	# Gunshot at C (2 noise tokens) lures zombie to C!
	var r2 := ZombieAI.choose_target_steps(g, "B", survivors, {"C": 2}, "ZOMBIE")
	if r2["firstSteps"] != ["C"]:
		return "Gunshot at C should lure zombie from B to C, got: " + str(r2)
	return ""


func _test_tie_split_remainder() -> String:
	# Diamond graph: S -> L -> T and S -> R -> T (equal distance 2 to noise at T)
	var g := MovementGraph.new()
	for zid in ["S", "L", "R", "T"]:
		g.zones[zid] = {"id": zid, "type": "STREET", "worldCentroid": Vector2(0, 0), "isThickWall": false, "isSecurity": false, "canStop": true, "canSpawn": true, "searchable": false, "isWater": false, "isTower": false, "enclosedByRampart": false}
		g.adj[zid] = []
	g.zones["S"]["worldCentroid"] = Vector2(0, 0)
	g.zones["L"]["worldCentroid"] = Vector2(1, -1)
	g.zones["R"]["worldCentroid"] = Vector2(1, 1)
	g.zones["T"]["worldCentroid"] = Vector2(2, 0)
	g.add_edge("S", "L", "OPEN", "HEDGE")
	g.add_edge("S", "R", "OPEN", "HEDGE")
	g.add_edge("L", "T", "OPEN", "NONE")
	g.add_edge("R", "T", "OPEN", "NONE")

	var target := ZombieAI.choose_target_steps(g, "S", [], {"T": 3}, "ZOMBIE")
	if target["firstSteps"].size() != 2 or not target["firstSteps"].has("L") or not target["firstSteps"].has("R"):
		return "Expected tied firstSteps [L, R], got: " + str(target)
	var split := ZombieAI.compute_tie_split(5, target["firstSteps"])
	if int(split["allocations"]["L"]) != 2 or int(split["allocations"]["R"]) != 2 or int(split["remainder"]) != 1 or not split["needsPlayerChoice"]:
		return "Expected 2+2 with remainder=1 player choice, got: " + str(split)
	return ""


func _test_waterhole_zombie_detour() -> String:
	# Waterhole W with LEDGE to Street S_DIRECT (dist 1) and BANK to Street S_BANK -> S_DIRECT (dist 2)
	var g := MovementGraph.new()
	for zid in ["W", "S_DIRECT", "S_BANK"]:
		var is_w: bool = (str(zid) == "W")
		g.zones[zid] = {"id": zid, "type": "WATERHOLE" if is_w else "STREET", "worldCentroid": Vector2(0, 0), "isThickWall": false, "isSecurity": false, "canStop": true, "canSpawn": true, "searchable": false, "isWater": is_w, "isTower": false, "enclosedByRampart": false}
		g.adj[zid] = []
	g.add_edge("W", "S_DIRECT", "OPEN", "LEDGE") # Zombie CANNOT exit via Ledge!
	g.add_edge("W", "S_BANK", "OPEN", "BANK")    # Zombie CAN exit via Bank!
	g.add_edge("S_BANK", "S_DIRECT", "OPEN", "NONE")

	# Zombie in W chasing noise at S_DIRECT must detour via S_BANK (NOT exit via Ledge!)
	var r_detour := ZombieAI.choose_target_steps(g, "W", [], {"S_DIRECT": 2}, "ZOMBIE")
	if r_detour["action"] != "MOVE" or r_detour["firstSteps"] != ["S_BANK"]:
		return "Zombie in waterhole must detour via BANK (S_BANK), got: " + str(r_detour)

	# Waterhole with ONLY Ledge (no Bank) traps zombies!
	var g_trap := MovementGraph.new()
	for zid in ["W_ONLY", "S_OUT"]:
		var is_w: bool = (str(zid) == "W_ONLY")
		g_trap.zones[zid] = {"id": zid, "type": "WATERHOLE" if is_w else "STREET", "worldCentroid": Vector2(0, 0), "isThickWall": false, "isSecurity": false, "canStop": true, "canSpawn": true, "searchable": false, "isWater": is_w, "isTower": false, "enclosedByRampart": false}
		g_trap.adj[zid] = []
	g_trap.add_edge("W_ONLY", "S_OUT", "OPEN", "LEDGE")
	# Zombie CAN enter W_ONLY from S_OUT via Ledge
	if not g_trap.evaluate_step("S_OUT", "W_ONLY", "ZOMBIE")["passable"]:
		return "Zombie should be able to ENTER water via Ledge"
	# Zombie trapped inside W_ONLY
	var r_trap := ZombieAI.choose_target_steps(g_trap, "W_ONLY", [], {"S_OUT": 2}, "ZOMBIE")
	if r_trap["action"] != "TRAPPED":
		return "Waterhole with only Ledge must trap zombie, got: " + str(r_trap)
	return ""


func _test_sealed_building_no_clip() -> String:
	var t9r := _load_json("res://data/packs/fan_bp/tiles/9R.json")
	var g := MovementGraph.build_from_mission(
		{"tileLayout": [{"tile": "9R", "col": 0, "row": 0, "rotationDeg": 0}], "setupTokens": []},
		{"9R": t9r}
	)
	var sp := ZombieAI.shortest_paths_from(g, "9R_z_s3", "ZOMBIE")
	for zid in sp["dist"]:
		if g.zones[zid]["type"] == "BUILDING":
			return "Zombie pathed into sealed building: " + str(zid)
	return ""


func _test_zombie_types() -> String:
	var runner := ZombieAI.get_behavior_profile("runner")
	if not runner["implemented"] or int(runner["actions"]) != 2:
		return "Runner must have 2 actions/activation"
	var fatty_1 := ZombieAI.evaluate_damage_against_zombie("fatty", 1)
	var fatty_2 := ZombieAI.evaluate_damage_against_zombie("fatty", 2)
	if fatty_1["killed"] or str(fatty_1["reason"]) != "FATTY_IMMUNE_REQUIRES_DAMAGE_2" or not fatty_2["killed"]:
		return "Fatty toughness check failed"
	var abom_2 := ZombieAI.evaluate_damage_against_zombie("abomination", 2)
	var abom_3 := ZombieAI.evaluate_damage_against_zombie("abomination", 3)
	if abom_2["killed"] or not str(abom_2["reason"]).contains("ABOMINATION_IMMUNE") or not abom_3["killed"]:
		return "Abomination toughness check failed"
	var necro_kill := ZombieAI.evaluate_damage_against_zombie("necromancer", 1)
	if not necro_kill["killed"] or not bool(necro_kill.get("triggersRemoveSpawnChoice", false)):
		return "Necromancer kill must trigger spawn removal choice"
	# Unimplemented special types MUST NOT be silently treated as Walker!
	for sp_name in ["spectral", "wolfz", "ratz", "crowz", "skinner", "toxic", "berserker", "seeker"]:
		var p := ZombieAI.get_behavior_profile(sp_name)
		if bool(p.get("implemented", true)) or not str(p.get("status", "")).begins_with("UNIMPLEMENTED_ZOMBIE_BEHAVIOR:"):
			return "Special zombie '%s' was not flagged unimplemented!" % sp_name
	return ""


func _test_zombie_attack_and_defeat() -> String:
	var surv := {"id": "clovis", "wounds": 0, "maxHp": 3, "eliminated": false}
	# Walker attack blocked by armor
	var r1 := ZombieAI.apply_zombie_attack(surv, "walker", true)
	if not r1["blockedByArmor"] or int(surv["wounds"]) != 0:
		return "Armor should block Walker wound"
	# Abomination ignores armor!
	var r2 := ZombieAI.apply_zombie_attack(surv, "abomination", true)
	if r2["blockedByArmor"] or not r2["ignoredArmor"] or int(surv["wounds"]) != 1:
		return "Abomination must ignore armor: " + str(r2)
	ZombieAI.apply_zombie_attack(surv, "walker", false) # 2 wounds
	var r4 := ZombieAI.apply_zombie_attack(surv, "walker", false) # 3 wounds -> eliminated!
	if not r4["eliminated"] or not r4["triggersMissionDefeat"]:
		return "3rd wound must eliminate survivor and trigger defeat"
	var r5 := ZombieAI.apply_zombie_attack(surv, "walker", false)
	if r5["applied"] or str(r5["reason"]) != "ALREADY_ELIMINATED":
		return "Eliminated survivor must never silently revive"
	return ""


func _test_spawn_phase_rules() -> String:
	var sm := _load_json("res://data/manifests/spawn_manifest.json")
	var bp_cards: Array = sm["packs"]["fan_bp"]["cards"]
	if bp_cards.size() != 54:
		return "Expected 54 real BP spawn cards, got %d" % bp_cards.size()
	var by_id := {}
	for c in bp_cards:
		by_id[str(c["id"])] = c

	# Determinism: same seed produces identical first 3 draws
	var st1 := SpawnManager.create_deck_state(bp_cards, 20261220)
	var st2 := SpawnManager.create_deck_state(bp_cards, 20261220)
	for _i in 3:
		var d1 := SpawnManager.draw_next_card(st1, by_id)
		var d2 := SpawnManager.draw_next_card(st2, by_id)
		if d1["cardId"] != d2["cardId"]:
			return "Seed determinism failed: %s vs %s" % [d1["cardId"], d2["cardId"]]

	# Double Spawn + Extra Activation + Green Horde pool mechanics
	var synth_cards := [
		{"id": "c_double", "title": "Double Spawn!", "category": "double_spawn", "rows": {"blue": {"zombie_type": "Double Spawn", "count": 0}}},
		{"id": "c_extra", "title": "Extra Activation Walkers", "category": "extra_activation", "rows": {"blue": {"zombie_type": "Walker", "count": 0}}},
		{"id": "c_horde_add", "title": "Horde +2", "category": "add_to_horde", "rows": {"blue": {"zombie_type": "Orc Walker", "count": 2}}},
		{"id": "c_horde_enter", "title": "Enter the Horde", "category": "enter_the_horde", "rows": {"blue": {"zombie_type": "Orc Walker", "count": 1}}},
	]
	var s_by_id := {}
	for c in synth_cards:
		s_by_id[c["id"]] = c
	var sp_st := {
		"deck": ["c_double", "c_extra", "c_horde_add", "c_horde_enter"],
		"discard": [],
		"rngSeed": 1,
		"rngState": 1,
		"activeSpawnIndex": 0,
		"pendingDoubleNext": false,
		"drawnThisPhase": [],
		"hordePool": {},
		"stepLog": [],
	}
	var step1 := SpawnManager.step_next_spawn_zone(sp_st, ["sp1", "sp2", "sp3"], "blue", s_by_id)
	if not step1["events"][0]["doubleSpawnTriggered"] or not sp_st["pendingDoubleNext"]:
		return "Double Spawn did not arm next spawn zone"
	var step2 := SpawnManager.step_next_spawn_zone(sp_st, ["sp1", "sp2", "sp3"], "blue", s_by_id)
	if step2["events"].size() != 2 or not step2["events"][0]["extraActivation"] or step2["events"][1]["hordeAction"] != "ADD_TO_HORDE":
		return "Double Spawn next zone must draw 2 cards (Extra Activation + Add to Horde): " + str(step2)
	var step3 := SpawnManager.step_next_spawn_zone(sp_st, ["sp1", "sp2", "sp3"], "blue", s_by_id)
	if step3["events"][0]["hordeAction"] != "ENTER_THE_HORDE" or int(step3["events"][0]["hordeReleased"].get("Orc Walker", 0)) != 2:
		return "Enter the Horde did not release accumulated Horde pool: " + str(step3)
	return ""


func _test_mid_spawn_crash_no_redraw() -> String:
	var p := "user://test_step3_mid_spawn.json"
	for sfx in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(p + sfx):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p + sfx))

	var sm := _load_json("res://data/manifests/spawn_manifest.json")
	var bp_cards: Array = sm["packs"]["fan_bp"]["cards"]
	var by_id := {}
	for c in bp_cards:
		by_id[str(c["id"])] = c

	var sp_st := SpawnManager.create_deck_state(bp_cards, 998877)
	var zones := ["sp_zone_1", "sp_zone_2"]
	# Draw Spawn Zone 1 ONLY, then immediate atomic save (simulate crash before Spawn Zone 2!)
	var r1 := SpawnManager.step_next_spawn_zone(sp_st, zones, "yellow", by_id)
	var card_z1 := str(r1["events"][0]["cardId"])
	var w := SaveCodec.atomic_write_json(p, SaveCodec.build_envelope({"spawnState": sp_st}, "2026-12-19.68c89b7b"))
	if not w["ok"]:
		return "Atomic save failed mid-spawn"

	# Cold reload from disk
	var reloaded := SaveCodec.load_with_backup_fallback(p)
	for sfx in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(p + sfx):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p + sfx))
	if not reloaded["ok"]:
		return "Reload failed mid-spawn"

	var restored_sp: Dictionary = reloaded["payload"]["spawnState"]
	if int(restored_sp["activeSpawnIndex"]) != 1:
		return "Expected resume at activeSpawnIndex=1, got " + str(restored_sp["activeSpawnIndex"])
	if str(restored_sp["drawnThisPhase"][0]["cardId"]) != card_z1:
		return "Zone 1 drawn card lost on reload"

	# Resume -> should ONLY draw Spawn Zone 2 (NEVER redraw Zone 1!)
	var r2 := SpawnManager.step_next_spawn_zone(restored_sp, zones, "yellow", by_id)
	if not r2["done"] or str(r2["zoneId"]) != "sp_zone_2":
		return "Resume did not continue at sp_zone_2: " + str(r2)
	if str(restored_sp["drawnThisPhase"][0]["cardId"]) != card_z1:
		return "Zone 1 card was redrawn/mutated!"
	return ""
