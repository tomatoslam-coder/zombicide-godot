class_name SaveCodec
extends RefCounted
## Pure-logic save envelope encoder/decoder & atomic file writer.
## Zero scene/Node dependency so it can be unit-tested in --headless mode.

const SAVE_SCHEMA_VERSION := 1


static func _canonical_normalize(v):
	match typeof(v):
		TYPE_FLOAT:
			if is_finite(v) and v == floor(v) and abs(v) <= 9007199254740991.0:
				return int(v)
			return v
		TYPE_DICTIONARY:
			var out := {}
			var keys: Array = v.keys()
			keys.sort()
			for k in keys:
				out[k] = _canonical_normalize(v[k])
			return out
		TYPE_ARRAY:
			var arr := []
			for item in v:
				arr.append(_canonical_normalize(item))
			return arr
		_:
			return v


static func compute_checksum(payload_dict: Dictionary) -> String:
	var canonical := JSON.stringify(_canonical_normalize(payload_dict), "", true)
	return canonical.sha256_text()


static func build_envelope(state_dict: Dictionary, data_version: String) -> Dictionary:
	return {
		"schemaVersion": SAVE_SCHEMA_VERSION,
		"dataVersion": data_version,
		"savedAtUnix": int(Time.get_unix_time_from_system()),
		"checksumSha256": compute_checksum(state_dict),
		"payload": state_dict
	}


static func verify_envelope(envelope: Dictionary) -> Dictionary:
	if typeof(envelope) != TYPE_DICTIONARY:
		return {"ok": false, "error": "ENVELOPE_NOT_DICT"}
	if not envelope.has("schemaVersion") or not envelope.has("checksumSha256") or not envelope.has("payload"):
		return {"ok": false, "error": "ENVELOPE_MISSING_FIELDS"}
	if typeof(envelope["payload"]) != TYPE_DICTIONARY:
		return {"ok": false, "error": "PAYLOAD_NOT_DICT"}
	var expected := compute_checksum(envelope["payload"])
	if str(envelope["checksumSha256"]) != expected:
		return {"ok": false, "error": "CHECKSUM_MISMATCH"}
	return {"ok": true, "schemaVersion": int(envelope["schemaVersion"]), "payload": envelope["payload"]}


static func atomic_write_json(target_path: String, envelope: Dictionary) -> Dictionary:
	var tmp_path := target_path + ".tmp"
	var bak_path := target_path + ".bak"
	var raw := JSON.stringify(envelope)

	# 1. Write to temp file and flush
	var wf := FileAccess.open(tmp_path, FileAccess.WRITE)
	if wf == null:
		return {"ok": false, "error": "TMP_OPEN_FAILED"}
	wf.store_string(raw)
	wf.flush()
	wf.close()

	# 2. Read-back verification before replacing live save
	var rf := FileAccess.open(tmp_path, FileAccess.READ)
	if rf == null:
		return {"ok": false, "error": "TMP_VERIFY_OPEN_FAILED"}
	var parsed = JSON.parse_string(rf.get_as_text())
	rf.close()
	var check := verify_envelope(parsed if typeof(parsed) == TYPE_DICTIONARY else {})
	if not check["ok"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
		return {"ok": false, "error": "TMP_VERIFY_FAILED:" + str(check["error"])}

	# 3. Rotate current live save -> .bak (if it exists)
	var abs_target := ProjectSettings.globalize_path(target_path)
	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var abs_bak := ProjectSettings.globalize_path(bak_path)
	if FileAccess.file_exists(target_path):
		var copy_err := DirAccess.copy_absolute(abs_target, abs_bak)
		if copy_err != OK:
			return {"ok": false, "error": "BAK_ROTATE_FAILED:" + str(copy_err)}

	# 4. Atomic rename .tmp -> live save
	var ren_err := DirAccess.rename_absolute(abs_tmp, abs_target)
	if ren_err != OK:
		return {"ok": false, "error": "RENAME_FAILED:" + str(ren_err)}

	return {"ok": true, "checksum": envelope["checksumSha256"]}


static func load_with_backup_fallback(target_path: String) -> Dictionary:
	var primary := _try_read_and_verify(target_path)
	if primary["ok"]:
		return {
			"ok": true,
			"recoveredFromBackup": false,
			"payload": primary["payload"],
			"schemaVersion": primary["schemaVersion"]
		}

	var bak_path := target_path + ".bak"
	if FileAccess.file_exists(bak_path):
		var backup := _try_read_and_verify(bak_path)
		if backup["ok"]:
			return {
				"ok": true,
				"recoveredFromBackup": true,
				"primaryError": primary["error"],
				"payload": backup["payload"],
				"schemaVersion": backup["schemaVersion"]
			}

	return {
		"ok": false,
		"recoveredFromBackup": false,
		"error": primary["error"]
	}


static func _try_read_and_verify(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "FILE_NOT_FOUND"}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "error": "OPEN_FAILED"}
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "error": "JSON_PARSE_FAILED"}
	return verify_envelope(parsed)
