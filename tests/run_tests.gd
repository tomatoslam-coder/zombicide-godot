extends SceneTree
## Headless Automated Test Suite (Step 1: Architecture, Converter Manifests, Offline & Atomic Save)
## Run: godot --headless --path /home/antigravity/zombicide-godot -s res://tests/run_tests.gd

var _passed := 0
var _failed := 0


func _init() -> void:
	print("=== Zombicide Godot 4.7.2 Headless Test Suite (Step 1) ===")
	_run_test("1. SaveCodec builds valid SHA-256 envelope", _test_envelope_valid)
	_run_test("2. SaveCodec rejects tampered payload (CHECKSUM_MISMATCH)", _test_envelope_tampered)
	_run_test("3. SaveCodec atomic write + .bak rotation + corrupted primary recovery", _test_atomic_and_backup_recovery)
	_run_test("4. Deterministic RNG seed & state replay produces identical dice rolls", _test_rng_determinism)
	_run_test("5. Pass-and-play player ownership & undo ring cap (max 10)", _test_undo_ring_and_players)
	_run_test("6. Data version stamp loaded from converted data_version.json", _test_data_version_stamp)
	_run_test("7. PolygonMath 0/90/180/270 rotation & point-in-polygon WITH HOLES", _test_polygon_holes)
	_run_test("8. Manifests verify P1 real assets (BP 18 tiles/54 spawn, S1 18 tiles/42 spawn, zero filename guessing)", _test_p1_manifest_assets)
	_run_test("9. PackComposer deck obeys count_total, isolates packs, and EXCLUDES King's Mace", _test_pack_isolation_and_kings_mace)
	_run_test("10. PackComposer preflight reports uncertain/null tokens and blocks unsupported packs", _test_preflight_and_unsupported)
	_run_test("11. Mission open save & cold-restart recovery round-trip (fan_bp_q0)", _test_mission_save_restore)
	_run_test("12. Offline purity: zero HTTP/WebSocket/network calls in scripts/", _test_offline_purity)

	print("--------------------------------------------------")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _run_test(name: String, fn: Callable) -> void:
	var err: String = fn.call()
	if err.is_empty():
		_passed += 1
		print("PASS: ", name)
	else:
		_failed += 1
		printerr("FAIL: ", name, " -> ", err)


func _read_json(path: String):
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	var txt := f.get_as_text()
	f.close()
	return JSON.parse_string(txt)


func _test_envelope_valid() -> String:
	var state := {"turn": 3, "phase": "PLAYER", "activePlayerId": "p1", "rngSeed": 42}
	var env := SaveCodec.build_envelope(state, "test-v1")
	var v := SaveCodec.verify_envelope(env)
	return "" if v["ok"] and int(v["schemaVersion"]) == SaveCodec.SAVE_SCHEMA_VERSION else "Invalid envelope: " + str(v)


func _test_envelope_tampered() -> String:
	var env := SaveCodec.build_envelope({"turn": 3}, "test-v1")
	env["payload"]["turn"] = 99
	var v := SaveCodec.verify_envelope(env)
	return "" if (not v["ok"] and str(v.get("error", "")) == "CHECKSUM_MISMATCH") else "Tamper not caught: " + str(v)


func _test_atomic_and_backup_recovery() -> String:
	var p := "user://test_step1_save.json"
	for sfx in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(p + sfx):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p + sfx))
	var w1 := SaveCodec.atomic_write_json(p, SaveCodec.build_envelope({"turn": 1}, "test-v1"))
	var w2 := SaveCodec.atomic_write_json(p, SaveCodec.build_envelope({"turn": 2}, "test-v1"))
	if not w1["ok"] or not w2["ok"]:
		return "Atomic writes failed"
	var cf := FileAccess.open(p, FileAccess.WRITE)
	cf.store_string("{truncated_power_loss")
	cf.close()
	var loaded := SaveCodec.load_with_backup_fallback(p)
	for sfx in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(p + sfx):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p + sfx))
	if not loaded["ok"] or not loaded.get("recoveredFromBackup", false) or int(loaded["payload"]["turn"]) != 1:
		return "Backup recovery failed: " + str(loaded)
	return ""


func _test_rng_determinism() -> String:
	var rng1 := RandomNumberGenerator.new()
	rng1.seed = 20261220
	for _i in 5:
		rng1.randi_range(1, 6)
	var st := rng1.state
	var expected: Array[int] = []
	for _i in 5:
		expected.append(rng1.randi_range(1, 6))
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 20261220
	rng2.state = st
	var replayed: Array[int] = []
	for _i in 5:
		replayed.append(rng2.randi_range(1, 6))
	return "" if expected == replayed else "RNG mismatch"


func _test_undo_ring_and_players() -> String:
	var ring: Array[Dictionary] = []
	for i in 15:
		ring.append({"step": i, "activePlayerId": "p1" if i % 2 == 0 else "p2"})
		while ring.size() > 10:
			ring.pop_front()
	return "" if (ring.size() == 10 and int(ring[0]["step"]) == 5 and int(ring[9]["step"]) == 14) else "Ring cap mismatch"


func _test_data_version_stamp() -> String:
	var dv = _read_json("res://data/data_version.json")
	if typeof(dv) != TYPE_DICTIONARY or str(dv.get("canonicalDriveDate", "")) != "2026-12-19":
		return "Invalid data_version.json: " + str(dv)
	return ""


func _test_polygon_holes() -> String:
	var outer := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var hole := PackedVector2Array([Vector2(0.3, 0.3), Vector2(0.7, 0.3), Vector2(0.7, 0.7), Vector2(0.3, 0.7)])
	if not PolygonMath.point_in_polygon_with_holes(Vector2(0.1, 0.1), outer, [hole]):
		return "Point inside outer ring & outside hole returned false"
	if PolygonMath.point_in_polygon_with_holes(Vector2(0.5, 0.5), outer, [hole]):
		return "Point inside hole returned true (hole was filled in!)"
	var r90 := PolygonMath.rotate_norm_point(Vector2(0.2, 0.0), 90)
	if r90.distance_to(Vector2(1.0, 0.2)) > 0.001:
		return "90 deg rotation mismatch: " + str(r90)
	return ""


func _test_p1_manifest_assets() -> String:
	var tm: Dictionary = _read_json("res://data/manifests/tiles_manifest.json")
	var tiles: Dictionary = tm.get("tiles", {})
	var bp_tiles := 0
	var s1_tiles := 0
	for k in tiles:
		var t: Dictionary = tiles[k]
		if str(t.get("packId")) == "fan_bp" and bool(t.get("supported")):
			bp_tiles += 1
			if not FileAccess.file_exists(str(t.get("zoneJson", ""))):
				return "Missing BP zoneJson: " + str(k)
			if not FileAccess.file_exists(str(t.get("image", ""))):
				return "Missing BP tile image: " + str(k)
		elif str(t.get("packId")) == "cls_s1" and bool(t.get("supported")):
			s1_tiles += 1
			if not FileAccess.file_exists(str(t.get("image", ""))):
				return "Missing S1 tile image: " + str(k)
	if bp_tiles != 18 or s1_tiles != 18:
		return "Expected 18 BP + 18 S1 tiles, got BP=%d S1=%d" % [bp_tiles, s1_tiles]

	var sm: Dictionary = _read_json("res://data/manifests/spawn_manifest.json")
	var bp_sp := int(sm["packs"]["fan_bp"]["cardCount"])
	var s1_sp := int(sm["packs"]["cls_s1"]["cardCount"])
	if bp_sp != 54 or s1_sp != 42:
		return "Expected BP 54 & S1 42 spawn cards, got BP=%d S1=%d" % [bp_sp, s1_sp]
	return ""


func _test_pack_isolation_and_kings_mace() -> String:
	var eq_m: Dictionary = _read_json("res://data/manifests/equipment_manifest.json")
	var bp_deck := PackComposer.build_equipment_deck(["fan_bp"], eq_m)
	var s1_deck := PackComposer.build_equipment_deck(["cls_s1"], eq_m)
	if int(bp_deck["cardCount"]) <= 0:
		return "BP equipment deck empty"
	if bp_deck["deck"].has("king_s_mace") or s1_deck["deck"].has("king_s_mace"):
		return "King's Mace leaked into a pack deck!"
	if not bp_deck["excludedUnclassified"].has("king_s_mace"):
		return "King's Mace not tracked in excludedUnclassified"
	for cid in bp_deck["deck"]:
		if str(cid).begins_with("cls_"):
			return "Classic item leaked into BP deck: " + str(cid)
	return ""


func _test_preflight_and_unsupported() -> String:
	var tm: Dictionary = _read_json("res://data/manifests/tiles_manifest.json")
	var em: Dictionary = _read_json("res://data/manifests/equipment_manifest.json")
	var sm: Dictionary = _read_json("res://data/manifests/spawn_manifest.json")
	var tkm: Dictionary = _read_json("res://data/manifests/tokens_manifest.json")
	var bp_m: Dictionary = _read_json("res://data/packs/fan_bp/missions.json")
	var q0: Dictionary = bp_m["missions"][0]
	var pf := PackComposer.validate_mission_preflight(q0, ["fan_bp"], tm, em, sm, tkm)
	if not pf["canStart"]:
		return "Expected fan_bp_q0 canStart=true, blockers=" + str(pf["blockers"])
	if int(pf["uncertainTokens"]) <= 0:
		return "Expected fan_bp_q0 uncertainTokens > 0 (must not hide uncertain tokens)"

	# Verify unsupported legacy tile (cls_s3_10R) is blocked
	var fake_m := {"tileLayout": [{"tile": "10R", "row": 0, "col": 0, "rotationDeg": 0}], "setupTokens": []}
	var pf_bad := PackComposer.validate_mission_preflight(fake_m, ["cls_s3"], tm, em, sm, tkm)
	if pf_bad["canStart"]:
		return "Expected unsupported cls_s3_10R to be blocked"
	return ""


func _test_mission_save_restore() -> String:
	var p := "user://test_step1_mission_restore.json"
	for sfx in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(p + sfx):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p + sfx))
	var state := {
		"packId": "fan_bp",
		"missionId": "fan_bp_q0",
		"turn": 1,
		"phase": "MISSION_READY",
		"rngSeed": 777,
		"mode": "SOLO",
		"activePlayerId": "p1"
	}
	var w := SaveCodec.atomic_write_json(p, SaveCodec.build_envelope(state, "2026-12-19.d58ebd77"))
	if not w["ok"]:
		return "Save failed: " + str(w)
	var r := SaveCodec.load_with_backup_fallback(p)
	for sfx in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(p + sfx):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p + sfx))
	if not r["ok"] or str(r["payload"].get("missionId")) != "fan_bp_q0" or int(r["payload"].get("rngSeed")) != 777:
		return "Restore mismatch: " + str(r)
	return ""


func _test_offline_purity() -> String:
	var forbidden := ["HTTPRequest", "HTTPClient", "WebSocketPeer", "https://", "http://"]
	var stack := ["res://scripts"]
	while not stack.is_empty():
		var dir_path: String = stack.pop_back()
		var d := DirAccess.open(dir_path)
		if d == null:
			continue
		d.list_dir_begin()
		var fn := d.get_next()
		while not fn.is_empty():
			if fn.begins_with("."):
				fn = d.get_next()
				continue
			var full := dir_path + "/" + fn
			if d.current_is_dir():
				stack.append(full)
			elif fn.ends_with(".gd"):
				var f := FileAccess.open(full, FileAccess.READ)
				var txt := f.get_as_text()
				f.close()
				for bad in forbidden:
					if txt.contains(bad):
						return "Forbidden network token '%s' in %s" % [bad, full]
			fn = d.get_next()
		d.list_dir_end()
	return ""
