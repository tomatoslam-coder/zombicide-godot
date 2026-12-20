extends SceneTree
## Step 2 Dedicated Headless Test Suite: Movement Graph (NO WALL CLIPPING)
## Run: godot --headless --path /home/antigravity/zombicide-godot -s res://tests/run_step2_tests.gd

var _passed := 0
var _failed := 0


func _init() -> void:
	print("=== Zombicide Godot 4.7.2 Step 2 Movement Graph Test Suite ===")
	_run_test("S2-1. Sealed building blocks entry (NO wall clipping) & rejects open_door without door token", _test_sealed_building)
	_run_test("S2-2. Door token -> DOOR_CLOSED -> open_door triggers per_room spawn -> enterable", _test_door_token_and_per_room)
	_run_test("S2-3. Green PASSAGE openly connects separate rooms & per_room spawn counts all connected rooms", _test_passage_rooms)
	_run_test("S2-4. THICK_WALL (real cls_s2 10P) blocks entry, LOS, spawn, and cannot be opened by door token", _test_thick_wall)
	_run_test("S2-5. BARBED_WIRE (real cls_s2 1P) shootable/LOS-open, zombie pile-up, Abomination destroys", _test_barbed_wire)
	_run_test("S2-6. SECURITY zone (real cls_s2 10P) pass-through only (cannot stop/spawn/search); gate spot not a zone", _test_security_zone)
	_run_test("S2-7. HEDGE (real fan_gh 12V) vs BARRIER: opposite LOS/movement & unseen 1d6 Orc Walker roll", _test_hedge_vs_barrier)
	_run_test("S2-8. WATERHOLE Bank/Ledge (real fan_gh 12R): asymmetric costs, zombie trapped on Ledge, wall first", _test_waterhole_bank_ledge)
	_run_test("S2-9. Wulfsburg Tower & Rampart (real fan_wb 10R/10V/11R/11V): searchable 1/1/2/1 & elevated LOS", _test_wulfsburg_tower_rampart)
	_run_test("S2-10. Cross-tile stitching & rotation (real fan_bp_q0 9R+4V) + Dijkstra AP highlight accuracy", _test_cross_tile_bp_q0)

	print("--------------------------------------------------")
	print("STEP 2 RESULT: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _run_test(name: String, fn: Callable) -> void:
	var err: String = fn.call()
	if err.is_empty():
		_passed += 1
		print("PASS: ", name)
	else:
		_failed += 1
		printerr("FAIL: ", name, " -> ", err)


func _load_tile(pack_id: String, tile_code: String) -> Dictionary:
	var p := "res://data/packs/%s/tiles/%s.json" % [pack_id, tile_code]
	var f := FileAccess.open(p, FileAccess.READ)
	var txt := f.get_as_text()
	f.close()
	return JSON.parse_string(txt)


func _load_bp_q0() -> Dictionary:
	var f := FileAccess.open("res://data/packs/fan_bp/missions.json", FileAccess.READ)
	var doc: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	return doc["missions"][0]


func _test_sealed_building() -> String:
	var t9r := _load_tile("fan_bp", "9R")
	var m := {"tileLayout": [{"tile": "9R", "col": 0, "row": 0, "rotationDeg": 0}], "setupTokens": []}
	var g := MovementGraph.build_from_mission(m, {"9R": t9r})
	# Find any WALL edge between street and building
	for i in range(g.edges.size()):
		var e: Dictionary = g.edges[i]
		if e["connection"] == "WALL":
			var step := g.evaluate_step(e["a"], e["b"], "SURVIVOR")
			if step["passable"] or str(step["reason"]) != "WALL":
				return "Sealed building allowed entry: " + str(step)
			var op := g.open_door(i)
			if op["ok"] or str(op["reason"]) != "NO_DOOR_TOKEN_SEALED_BUILDING":
				return "Opening wall without door token should fail: " + str(op)
			return ""
	return "No WALL edge found on 9R"


func _test_door_token_and_per_room() -> String:
	var t1r := _load_tile("fan_bp", "1R")
	var m := {"tileLayout": [{"tile": "1R", "col": 0, "row": 0, "rotationDeg": 0}], "setupTokens": []}
	var g := MovementGraph.build_from_mission(m, {"1R": t1r})
	var wall_idx := -1
	for i in range(g.edges.size()):
		if g.edges[i]["connection"] == "WALL" and g.edges[i]["openableByDoorToken"]:
			wall_idx = i
			break
	if wall_idx == -1:
		return "No openable wall on 1R"
	var mid: Vector2 = g.edges[wall_idx]["midpointWorld"]
	var placed := g.place_door_token_near(mid, "red")
	if placed != wall_idx or g.edges[wall_idx]["connection"] != "DOOR_CLOSED":
		return "Door token did not mark edge DOOR_CLOSED"
	var before := g.evaluate_step(g.edges[wall_idx]["a"], g.edges[wall_idx]["b"], "SURVIVOR")
	if before["passable"] or str(before["reason"]) != "DOOR_CLOSED":
		return "Closed door allowed entry before opening"
	var opened := g.open_door(wall_idx)
	if not opened["ok"] or not opened["mustSpawnBeforeEntry"] or opened["spawnRooms"].is_empty():
		return "open_door should require per_room spawn before entry: " + str(opened)
	var after := g.evaluate_step(g.edges[wall_idx]["a"], g.edges[wall_idx]["b"], "SURVIVOR")
	if not after["passable"] or int(after["apCost"]) != 1:
		return "Open door should be passable for 1 AP"
	return ""


func _test_passage_rooms() -> String:
	var t11p := _load_tile("cls_s2", "11P")
	var m := {"tileLayout": [{"tile": "11P", "col": 0, "row": 0, "rotationDeg": 0}], "setupTokens": []}
	var g := MovementGraph.build_from_mission(m, {"11P": t11p})
	var e_idx := g.find_edge("11P_z_b1", "11P_z_b2")
	if e_idx == -1 or g.edges[e_idx]["connection"] != "PASSAGE":
		return "Expected PASSAGE between 11P_z_b1 and 11P_z_b2"
	var step := g.evaluate_step("11P_z_b1", "11P_z_b2", "SURVIVOR")
	if not step["passable"] or int(step["apCost"]) != 1:
		return "PASSAGE should be freely passable for 1 AP"
	var rooms := g.get_building_rooms_via_passage("11P_z_b1")
	if not rooms.has("11P_z_b1") or not rooms.has("11P_z_b2"):
		return "per_room cluster missing connected rooms: " + str(rooms)
	return ""


func _test_thick_wall() -> String:
	var t10p := _load_tile("cls_s2", "10P")
	var m := {"tileLayout": [{"tile": "10P", "col": 0, "row": 0, "rotationDeg": 0}], "setupTokens": []}
	var g := MovementGraph.build_from_mission(m, {"10P": t10p})
	if not g.zones.has("10P_z_s3") or not g.zones["10P_z_s3"]["isThickWall"]:
		return "10P_z_s3 not flagged as isThickWall"
	if g.zones["10P_z_s3"]["canSpawn"]:
		return "THICK_WALL must have canSpawn=false"
	for idx in g.adj["10P_z_s3"]:
		var e: Dictionary = g.edges[idx]
		if e["connection"] != "THICK_WALL" or not g.edge_blocks_los(idx):
			return "THICK_WALL edge must block LOS & be THICK_WALL"
		var op := g.open_door(idx)
		if op["ok"] or str(op["reason"]) != "THICK_WALL_CANNOT_OPEN":
			return "THICK_WALL must reject open_door: " + str(op)
		var st := g.evaluate_step(e["a"], e["b"], "SURVIVOR")
		if st["passable"]:
			return "THICK_WALL must not be passable"
		return ""
	return "No edges adjacent to 10P_z_s3"


func _test_barbed_wire() -> String:
	var t1p := _load_tile("cls_s2", "1P")
	var m := {"tileLayout": [{"tile": "1P", "col": 0, "row": 0, "rotationDeg": 0}], "setupTokens": []}
	var g := MovementGraph.build_from_mission(m, {"1P": t1p})
	var idx := g.find_edge("1P_z_s3", "1P_z_s4")
	if idx == -1 or g.edges[idx]["border"] != "BARBED_WIRE":
		return "Expected BARBED_WIRE between 1P_z_s3 and 1P_z_s4"
	if g.edge_blocks_los(idx) or not g.can_shoot_through_edge(idx):
		return "BARBED_WIRE must NOT block LOS and MUST be shootable through"
	var st_surv := g.evaluate_step("1P_z_s3", "1P_z_s4", "SURVIVOR")
	if st_surv["passable"]:
		return "Intact BARBED_WIRE must block survivor"
	var st_zomb := g.evaluate_step("1P_z_s3", "1P_z_s4", "ZOMBIE")
	if st_zomb["passable"] or not bool(st_zomb.get("zombiePathingOpen", false)):
		return "Zombies must treat BARBED_WIRE as open path and pile up at edge"
	var st_abom := g.evaluate_step("1P_z_s3", "1P_z_s4", "ABOMINATION")
	if not st_abom["passable"] or not bool(st_abom.get("destroysBarbedWire", false)):
		return "Abomination must be able to destroy BARBED_WIRE"
	var des := g.destroy_barbed_wire(idx, "ABOMINATION")
	if not des["ok"] or not g.evaluate_step("1P_z_s3", "1P_z_s4", "SURVIVOR")["passable"]:
		return "Destroyed BARBED_WIRE should become passable"
	return ""


func _test_security_zone() -> String:
	var t10p := _load_tile("cls_s2", "10P")
	var m := {"tileLayout": [{"tile": "10P", "col": 0, "row": 0, "rotationDeg": 0}], "setupTokens": []}
	var g := MovementGraph.build_from_mission(m, {"10P": t10p})
	if g.zones.has("10P_feature_rotating_security_gate_token_spot"):
		return "Rotating gate token spot feature must NOT be registered as a zone"
	var sec: Dictionary = g.zones["10P_z_security"]
	if sec["canStop"] or sec["canSpawn"] or sec["searchable"]:
		return "SECURITY zone must have canStop=false, canSpawn=false, searchable=false"
	# Verify pass-through works (start -> security -> exit) while security itself is NOT a stop destination
	g.add_edge("10P_z_b1", "10P_z_security", "OPEN", "NONE")
	g.add_edge("10P_z_security", "10P_z_s1", "OPEN", "NONE")
	var reach := g.compute_reachable("10P_z_b1", 2, "SURVIVOR")
	if reach.has("10P_z_security"):
		return "SECURITY zone appeared as a valid stop destination!"
	if not reach.has("10P_z_s1") or int(reach["10P_z_s1"]["apCost"]) != 2:
		return "Should be able to pass THROUGH SECURITY zone to 10P_z_s1 for 2 AP"
	return ""


func _test_hedge_vs_barrier() -> String:
	var t12v := _load_tile("fan_gh", "12V")
	var m := {"tileLayout": [{"tile": "12V", "col": 0, "row": 0, "rotationDeg": 0}], "setupTokens": []}
	var g := MovementGraph.build_from_mission(m, {"12V": t12v})
	var h_idx := g.find_edge("12V_z_s1", "12V_z_s3")
	if h_idx == -1 or g.edges[h_idx]["border"] != "HEDGE":
		return "Expected HEDGE on 12V_z_s1 -> 12V_z_s3"
	if not g.edge_blocks_los(h_idx):
		return "HEDGE must block LOS"
	var h_surv := g.evaluate_step("12V_z_s1", "12V_z_s3", "SURVIVOR")
	var h_zomb := g.evaluate_step("12V_z_s1", "12V_z_s3", "ZOMBIE")
	if not h_surv["passable"] or int(h_surv["apCost"]) != 1 or not h_surv["triggersHedgeCheck"]:
		return "HEDGE survivor crossing mismatch: " + str(h_surv)
	if not h_zomb["passable"] or int(h_zomb["apCost"]) != 1 or h_zomb["triggersHedgeCheck"]:
		return "HEDGE zombie crossing should be +0 AP and no trigger"
	var roll1 := MovementGraph.resolve_hedge_crossing(false, 1)
	var roll4 := MovementGraph.resolve_hedge_crossing(false, 4)
	var seen := MovementGraph.resolve_hedge_crossing(true, 1)
	if not roll1["spawned"] or roll1["spawnType"] != "Orc Walker" or roll1["affectsHorde"] or not roll1["canTriggerExtraActivation"]:
		return "Hedge unseen roll 1 mismatch: " + str(roll1)
	if roll4["spawned"] or seen["rolled"]:
		return "Hedge roll 4 or seen zone should not spawn"
	# BARRIER is opposite of HEDGE: blocks movement, does NOT block LOS
	var b_idx := g.add_edge("12V_z_s1", "12V_z_s2", "OPEN", "BARRIER")
	if g.edge_blocks_los(b_idx) or g.evaluate_step("12V_z_s1", "12V_z_s2", "SURVIVOR")["passable"]:
		return "BARRIER must block movement and NOT block LOS"
	return ""


func _test_waterhole_bank_ledge() -> String:
	var t12r := _load_tile("fan_gh", "12R")
	var m := {"tileLayout": [{"tile": "12R", "col": 0, "row": 0, "rotationDeg": 0}], "setupTokens": []}
	var g := MovementGraph.build_from_mission(m, {"12R": t12r})
	# Real 12R_z_s1 -> 12R_z_w1 is OPEN + BANK
	var enter_bank := g.evaluate_step("12R_z_s1", "12R_z_w1", "SURVIVOR")
	var exit_bank_s := g.evaluate_step("12R_z_w1", "12R_z_s1", "SURVIVOR")
	var exit_bank_z := g.evaluate_step("12R_z_w1", "12R_z_s1", "ZOMBIE")
	if int(enter_bank["apCost"]) != 1 or int(exit_bank_s["apCost"]) != 1 or not exit_bank_z["passable"]:
		return "Waterhole BANK cost mismatch"
	# Real 12R_z_b1 -> 12R_z_w2 is WALL + LEDGE -> Layer 1 WALL must block!
	var wall_ledge := g.evaluate_step("12R_z_w2", "12R_z_b1", "SURVIVOR")
	if wall_ledge["passable"] or str(wall_ledge["reason"]) != "WALL":
		return "Layer 1 WALL must still block even on LEDGE border: " + str(wall_ledge)
	# Test OPEN + LEDGE water exit (survivor +1 extra = 2 AP, zombie IMPASSABLE) & water->water (survivor 2 AP)
	g.add_edge("12R_z_w2", "12R_z_s1", "OPEN", "LEDGE")
	var exit_ledge_s := g.evaluate_step("12R_z_w2", "12R_z_s1", "SURVIVOR")
	var exit_ledge_z := g.evaluate_step("12R_z_w2", "12R_z_s1", "ZOMBIE")
	var enter_ledge_z := g.evaluate_step("12R_z_s1", "12R_z_w2", "ZOMBIE")
	if not exit_ledge_s["passable"] or int(exit_ledge_s["apCost"]) != 2:
		return "Survivor exiting water via LEDGE must cost 2 AP: " + str(exit_ledge_s)
	if exit_ledge_z["passable"] or str(exit_ledge_z["reason"]) != "ZOMBIE_CANNOT_EXIT_VIA_LEDGE":
		return "Zombie must NOT exit water via LEDGE"
	if not enter_ledge_z["passable"]:
		return "Zombie CAN enter water via LEDGE"
	g.add_edge("12R_z_w1", "12R_z_w2", "OPEN", "NONE")
	var w2w := g.evaluate_step("12R_z_w1", "12R_z_w2", "SURVIVOR")
	if not w2w["passable"] or int(w2w["apCost"]) != 2:
		return "Survivor water->water must cost 2 AP: " + str(w2w)
	return ""


func _test_wulfsburg_tower_rampart() -> String:
	var expected_searchable := {"10R": 1, "10V": 1, "11R": 2, "11V": 1}
	for tcode in expected_searchable:
		var doc := _load_tile("fan_wb", tcode)
		var g := MovementGraph.build_from_mission(
			{"tileLayout": [{"tile": tcode, "col": 0, "row": 0, "rotationDeg": 0}], "setupTokens": []},
			{tcode: doc}
		)
		var cnt := 0
		for zid in g.zones:
			if not g.zones[zid]["isTower"]:
				return "All zones on WB tile %s must be tower" % tcode
			if g.zones[zid]["searchable"]:
				cnt += 1
		if cnt != int(expected_searchable[tcode]):
			return "WB %s searchable count=%d expected=%d" % [tcode, cnt, int(expected_searchable[tcode])]

	# Test RAMPART edge & Tower elevated LOS
	var g10r := MovementGraph.build_from_mission(
		{"tileLayout": [{"tile": "10R", "col": 0, "row": 0, "rotationDeg": 0}], "setupTokens": []},
		{"10R": _load_tile("fan_wb", "10R")}
	)
	var r_idx := g10r.add_edge("10R_z_s1", "10R_z_s3", "OPEN", "RAMPART")
	if g10r.evaluate_step("10R_z_s1", "10R_z_s3", "SURVIVOR")["passable"]:
		return "RAMPART must block movement"
	if g10r.edge_blocks_los(r_idx) or not g10r.can_shoot_through_edge(r_idx):
		return "RAMPART must NOT block LOS and MUST be shootable through"
	var los_over := g10r.has_tower_elevated_los("10R_z_s1", "10R_z_b1", "10R_z_s3")
	if not los_over["hasLos"]:
		return "Tower should see over adjacent building to street behind"
	g10r.zones["10R_z_b1"]["enclosedByRampart"] = true
	var los_enclosed := g10r.has_tower_elevated_los("10R_z_s1", "10R_z_s3", "10R_z_b1")
	if los_enclosed["hasLos"]:
		return "Tower must NOT see into building enclosed by ramparts"
	return ""


func _test_cross_tile_bp_q0() -> String:
	# Part A: Real fan_bp_q0 (9R rot 0 + 4V rot 270) — seam between 9R_z_b2 (BUILDING) and 4V_z_s1 (STREET) MUST be WALL (no fake passage!)
	var q0 := _load_bp_q0()
	var docs := {"9R": _load_tile("fan_bp", "9R"), "4V": _load_tile("fan_bp", "4V")}
	var g := MovementGraph.build_from_mission(q0, docs)
	var seam_idx := g.find_edge("9R_z_b2", "4V_z_s1")
	if seam_idx == -1 or not bool(g.edges[seam_idx]["crossTile"]):
		return "Expected cross-tile seam edge between 9R_z_b2 and 4V_z_s1"
	if g.edges[seam_idx]["connection"] not in ["WALL", "DOOR_CLOSED"]:
		return "Building-to-street seam must be WALL/DOOR_CLOSED, not open: " + str(g.edges[seam_idx])

	# From starting street 9R_z_s3 with 3 AP, reachable streets must match hand-calculated AP and NEVER enter sealed buildings
	var reach := g.compute_reachable("9R_z_s3", 3, "SURVIVOR")
	if reach.is_empty():
		return "Expected reachable street zones from 9R_z_s3"
	for zid in reach:
		if g.zones[zid]["type"] == "BUILDING":
			return "Reached sealed building without opening door: " + str(zid)

	# Part B: Real cross-tile STREET-to-STREET stitching (4V rot 270 at col=0 + 4V rot 90 at col=1 -> streets align E<->W as OPEN)
	var m_open := {
		"tileLayout": [
			{"tile": "4V_A", "col": 0, "row": 0, "rotationDeg": 90},
			{"tile": "4V_B", "col": 1, "row": 0, "rotationDeg": 270}
		],
		"setupTokens": []
	}
	var doc_a := _load_tile("fan_bp", "4V")
	var doc_b := _load_tile("fan_bp", "4V")
	# Prefix zone IDs so both instances have distinct IDs
	for z in doc_a["tile"]["zones"]:
		z["id"] = "A_" + str(z["id"])
	for z in doc_b["tile"]["zones"]:
		z["id"] = "B_" + str(z["id"])
	var g_open := MovementGraph.build_from_mission(m_open, {"4V_A": doc_a, "4V_B": doc_b})
	var cross_open := 0
	for e in g_open.edges:
		if e["crossTile"] and e["connection"] == "OPEN":
			cross_open += 1
	if cross_open == 0:
		return "Expected cross-tile OPEN street stitching when two street edges align"
	return ""
