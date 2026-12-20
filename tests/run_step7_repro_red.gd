extends SceneTree
## Step 7 Red-First Reproduction Suite (captures pre-fix failures before Step 7 fixes).

func _init() -> void:
	print("=== STEP 7 RED-FIRST REPRODUCTION (BEFORE FIX) ===")
	var fails := 0
	var passes := 0

	# 1. Check board_canvas.gd: _show_zones default (bug: true instead of false)
	var bc_txt := FileAccess.open("res://scripts/ui/board_canvas.gd", FileAccess.READ).get_as_text()
	if "var _show_zones: bool = false" in bc_txt:
		passes += 1; print("[PASS] R1: _show_zones defaults to false")
	else:
		fails += 1; print("[FAIL-RED] R1: board_canvas.gd defaults _show_zones = true (draws cyan/orange boxes over clean map)")

	# 2. Check tactical_board.gd: calls MatchEngine.create_new_match (bug: UI never calls it!)
	var tb_txt := FileAccess.open("res://scripts/ui/tactical_board.gd", FileAccess.READ).get_as_text()
	if "MatchEngine.create_new_match" in tb_txt:
		passes += 1; print("[PASS] R2: tactical_board.gd wired to MatchEngine.create_new_match")
	else:
		fails += 1; print("[FAIL-RED] R2: tactical_board.gd NEVER calls MatchEngine.create_new_match (fake UI state -> 4 survivors move together)")

	# 3. Check tactical_board.gd: _populate_real_cards pre-displaying Bag of Rice / Spawn card #01
	if "_populate_real_cards" in tb_txt and "tex_spawn_card.texture = t" in tb_txt:
		fails += 1; print("[FAIL-RED] R3: tactical_board.gd pre-loads first equipment (Bag of Rice/Apples) & Spawn Card #01 on mission open")
	else:
		passes += 1; print("[PASS] R3: No pre-loaded Bag of Rice / undrawn Spawn Card")

	# 4. Check MovementGraph.compute_reachable leaving zombie zone +1 AP cost
	var mg_txt := FileAccess.open("res://scripts/core/movement_graph.gd", FileAccess.READ).get_as_text()
	if "zombie_counts" in mg_txt:
		passes += 1; print("[PASS] R4: MovementGraph.compute_reachable accounts for zombie leaving cost (+1 AP/zombie)")
	else:
		fails += 1; print("[FAIL-RED] R4: MovementGraph.compute_reachable ignores zombies (missing +1 AP/zombie leaving cost & stop-on-entry)")

	# 5. Check CombatResolver friendly fire damage == weapon damage (bug: hardcoded +1 wound)
	var att := {"id": "s1", "name": "Amy"}
	var w_dmg2 := {"id": "axe", "range_min": 1, "range_max": 1, "dice": 2, "accuracy": 6, "damage": 2, "dual": false, "noisy": false, "reload": false}
	var ally := {"id": "s2", "name": "Doug", "wounds": 0, "maxHp": 3, "armor": 7, "eliminated": false}
	var atk := CombatResolver.resolve_attack(att, w_dmg2, {}, "z1", 1, true, [], [ally], "BLACK_PLAGUE", 101, "")
	if int(ally["wounds"]) >= 2 or (atk.get("friendlyFireHits", []).size() > 0 and int(atk["friendlyFireHits"][0].get("damage", 1)) == 2):
		passes += 1; print("[PASS] R5: Friendly fire deals full weapon damage (2)")
	else:
		fails += 1; print("[FAIL-RED] R5: Friendly fire deals hardcoded 1 wound instead of weapon damage=2 (wounds=%d)" % int(ally["wounds"]))

	# 6. Check MatchEngine defeat rule: 1 survivor dead != instant defeat when others alive
	var st_defeat := {"status": "ACTIVE", "survivors": [{"id": "s1", "eliminated": true}, {"id": "s2", "eliminated": false}]}
	var res_def := MatchEngine.check_match_end(st_defeat)
	if res_def == "ACTIVE":
		passes += 1; print("[PASS] R6: Default defeat requires ALL survivors eliminated")
	else:
		fails += 1; print("[FAIL-RED] R6: MatchEngine.check_match_end triggers DEFEAT on 1 dead survivor (got=%s)" % res_def)

	# 7. Check MatchEngine starting equipment & Open Door action exist
	var me_txt := FileAccess.open("res://scripts/core/match_engine.gd", FileAccess.READ).get_as_text()
	if "action_open_door" in me_txt and "startingEquipmentLog" in me_txt:
		passes += 1; print("[PASS] R7: MatchEngine has action_open_door + rulebook starting equipment")
	else:
		fails += 1; print("[FAIL-RED] R7: MatchEngine missing action_open_door & rulebook starting equipment dealing")

	print("=== REPRO SUMMARY: %d PASS / %d FAIL-RED ===" % [passes, fails])
	quit(0)
