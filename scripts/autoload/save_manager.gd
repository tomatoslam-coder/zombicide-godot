extends Node
## SaveManager Autoload — immediate atomic persistence to user:// after every action/die/phase.

const DEFAULT_SAVE_PATH := "user://active_match.json"

signal backup_recovered(reason: String)
signal save_corrupted(reason: String)


func save_now(state_dict: Dictionary, path: String = DEFAULT_SAVE_PATH) -> Dictionary:
	var envelope := SaveCodec.build_envelope(state_dict, DataRegistry.get_data_version())
	return SaveCodec.atomic_write_json(path, envelope)


func load_latest(path: String = DEFAULT_SAVE_PATH) -> Dictionary:
	var res := SaveCodec.load_with_backup_fallback(path)
	if res["ok"] and res.get("recoveredFromBackup", false):
		backup_recovered.emit(str(res.get("primaryError", "UNKNOWN")))
	elif not res["ok"] and str(res.get("error", "")) != "FILE_NOT_FOUND":
		save_corrupted.emit(str(res.get("error", "UNKNOWN")))
	return res
