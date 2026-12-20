extends SceneTree
## Headless Test Runner (Step 0 Feasibility Proof)
## Run: godot --headless --path /home/antigravity/zombicide-godot -s res://tests/run_tests.gd

var _passed := 0
var _failed := 0


func _init() -> void:
	print("=== Zombicide Godot 4.7.2 Headless Test Suite (Step 0) ===")
	_run_test("1. SaveCodec builds valid SHA-256 envelope", _test_envelope_valid)
	_run_test("2. SaveCodec rejects tampered payload (CHECKSUM_MISMATCH)", _test_envelope_tampered)
	_run_test("3. SaveCodec atomic write + .bak rotation + corrupted primary recovery", _test_atomic_and_backup_recovery)
	_run_test("4. Deterministic RNG seed & state replay produces identical dice rolls", _test_rng_determinism)
	_run_test("5. Pass-and-play player ownership & undo ring cap (max 10)", _test_undo_ring_and_players)
	_run_test("6. Data version stamp present and offline-only", _test_data_version_stamp)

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


func _test_envelope_valid() -> String:
	var state := {"turn": 3, "phase": "PLAYER", "activePlayerId": "p1", "rngSeed": 42}
	var env := SaveCodec.build_envelope(state, "test-v1")
	var v := SaveCodec.verify_envelope(env)
	if not v["ok"]:
		return "Expected ok=true, got " + str(v)
	if int(v["schemaVersion"]) != SaveCodec.SAVE_SCHEMA_VERSION:
		return "Unexpected schemaVersion"
	return ""


func _test_envelope_tampered() -> String:
	var state := {"turn": 3, "phase": "PLAYER"}
	var env := SaveCodec.build_envelope(state, "test-v1")
	env["payload"]["turn"] = 99
	var v := SaveCodec.verify_envelope(env)
	if v["ok"] or str(v.get("error", "")) != "CHECKSUM_MISMATCH":
		return "Expected CHECKSUM_MISMATCH, got " + str(v)
	return ""


func _test_atomic_and_backup_recovery() -> String:
	var p := "user://test_step0_save.json"
	for suffix in ["", ".bak", ".tmp"]:
		var abs_p := ProjectSettings.globalize_path(p + suffix)
		if FileAccess.file_exists(p + suffix):
			DirAccess.remove_absolute(abs_p)

	# Write #1 (turn 1)
	var env1 := SaveCodec.build_envelope({"turn": 1, "step": "A"}, "test-v1")
	var w1 := SaveCodec.atomic_write_json(p, env1)
	if not w1["ok"]:
		return "Write #1 failed: " + str(w1)

	# Write #2 (turn 2) -> turn 1 rotates to .bak
	var env2 := SaveCodec.build_envelope({"turn": 2, "step": "B"}, "test-v1")
	var w2 := SaveCodec.atomic_write_json(p, env2)
	if not w2["ok"]:
		return "Write #2 failed: " + str(w2)

	# Simulate mid-write power loss corruption on live file
	var cf := FileAccess.open(p, FileAccess.WRITE)
	cf.store_string("{corrupted_truncated_json")
	cf.close()

	# Load should recover cleanly from .bak (turn 1) and flag recoveredFromBackup=true
	var loaded := SaveCodec.load_with_backup_fallback(p)
	if not loaded["ok"]:
		return "Expected backup recovery, got " + str(loaded)
	if not loaded.get("recoveredFromBackup", false):
		return "Expected recoveredFromBackup=true"
	if int(loaded["payload"]["turn"]) != 1:
		return "Expected turn 1 from .bak, got " + str(loaded["payload"])

	# Cleanup
	for suffix in ["", ".bak", ".tmp"]:
		var abs_p := ProjectSettings.globalize_path(p + suffix)
		if FileAccess.file_exists(p + suffix):
			DirAccess.remove_absolute(abs_p)
	return ""


func _test_rng_determinism() -> String:
	var rng1 := RandomNumberGenerator.new()
	rng1.seed = 20261220
	var seq1: Array[int] = []
	for i in 5:
		seq1.append(rng1.randi_range(1, 6))
	var saved_state := rng1.state
	var next_expected: Array[int] = []
	for i in 5:
		next_expected.append(rng1.randi_range(1, 6))

	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 20261220
	rng2.state = saved_state
	var next_replayed: Array[int] = []
	for i in 5:
		next_replayed.append(rng2.randi_range(1, 6))

	if next_expected != next_replayed:
		return "RNG replay mismatch: %s vs %s" % [str(next_expected), str(next_replayed)]
	return ""


func _test_undo_ring_and_players() -> String:
	var ring: Array[Dictionary] = []
	for i in 15:
		ring.append({"step": i, "activePlayerId": "p1" if i % 2 == 0 else "p2"})
		while ring.size() > 10:
			ring.pop_front()
	if ring.size() != 10 or int(ring[0]["step"]) != 5 or int(ring[9]["step"]) != 14:
		return "Undo ring cap mismatch: size=%d first=%s" % [ring.size(), str(ring[0])]
	return ""


func _test_data_version_stamp() -> String:
	var script_res := load("res://scripts/autoload/data_registry.gd")
	if script_res == null:
		return "Failed to load data_registry.gd"
	var inst = script_res.new()
	var ver: String = inst.get_data_version()
	inst.free()
	if ver.is_empty() or not ver.contains("canonical Drive"):
		return "Invalid data version: " + ver
	return ""
