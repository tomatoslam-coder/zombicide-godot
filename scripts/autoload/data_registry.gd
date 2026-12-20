extends Node
## DataRegistry Autoload — on-demand offline loader for converted manifests & pack data.
## Reads ONLY from res://data/ and res://assets/packs/<pack_id>/ (100% offline, zero network).

var _data_version: Dictionary = {}
var _manifests: Dictionary = {}
var _loaded_pack_missions: Dictionary = {}
var _loaded_tile_zones: Dictionary = {}


func _ready() -> void:
	_load_data_version()


func _load_data_version() -> void:
	var d = _read_json("res://data/data_version.json")
	if typeof(d) == TYPE_DICTIONARY and not d.is_empty():
		_data_version = d
	else:
		_data_version = {"dataVersion": "MISSING_DATA_VERSION", "canonicalDriveDate": "unknown"}


func get_data_version() -> String:
	if _data_version.is_empty():
		_load_data_version()
	return "%s (Drive %s)" % [
		str(_data_version.get("dataVersion", "unknown")),
		str(_data_version.get("canonicalDriveDate", "unknown"))
	]


func get_manifest(name: String) -> Dictionary:
	if not _manifests.has(name):
		var path := "res://data/manifests/%s_manifest.json" % name
		if name == "gap_report":
			path = "res://data/manifests/gap_report.json"
		var parsed = _read_json(path)
		_manifests[name] = parsed if typeof(parsed) == TYPE_DICTIONARY else {}
	return _manifests[name]


func get_pack_missions(pack_id: String) -> Array:
	if not _loaded_pack_missions.has(pack_id):
		var path := "res://data/packs/%s/missions.json" % pack_id
		var parsed = _read_json(path)
		if typeof(parsed) == TYPE_DICTIONARY and typeof(parsed.get("missions")) == TYPE_ARRAY:
			_loaded_pack_missions[pack_id] = parsed["missions"]
		else:
			_loaded_pack_missions[pack_id] = []
	return _loaded_pack_missions[pack_id]


func get_tile_zone_data(pack_id: String, tile_code: String) -> Dictionary:
	var key := "%s_%s" % [pack_id, tile_code]
	if not _loaded_tile_zones.has(key):
		var tiles_m: Dictionary = get_manifest("tiles").get("tiles", {})
		if not tiles_m.has(key):
			return {}
		var zpath = tiles_m[key].get("zoneJson", null)
		if zpath == null or str(zpath).is_empty():
			return {}
		var parsed = _read_json(str(zpath))
		_loaded_tile_zones[key] = parsed if typeof(parsed) == TYPE_DICTIONARY else {}
	return _loaded_tile_zones[key]


func get_pack_characters(pack_id: String) -> Array:
	var chars_m: Dictionary = get_manifest("characters").get("characters", {})
	var out: Array = []
	for cid in chars_m:
		var c: Dictionary = chars_m[cid]
		if str(c.get("packId", "")) == pack_id:
			out.append(c)
	out.sort_custom(func(a, b): return str(a.get("id", "")) < str(b.get("id", "")))
	return out


func get_pack_zombies(pack_id: String) -> Array:
	var z_m: Dictionary = get_manifest("zombies").get("zombies", {})
	var out: Array = []
	for zid in z_m:
		var z: Dictionary = z_m[zid]
		if str(z.get("packId", "")) == pack_id:
			out.append(z)
	out.sort_custom(func(a, b): return str(a.get("id", "")) < str(b.get("id", "")))
	return out


func get_pack_equipment(pack_id: String) -> Array:
	var eq_m: Dictionary = get_manifest("equipment").get("items", {})
	var out: Array = []
	for eid in eq_m:
		var e: Dictionary = eq_m[eid]
		if str(e.get("packId", "")) == pack_id:
			out.append(e)
	out.sort_custom(func(a, b): return str(a.get("id", "")) < str(b.get("id", "")))
	return out


func get_pack_spawn_cards(pack_id: String) -> Array:
	var sp_m: Dictionary = get_manifest("spawn").get("packs", {})
	if not sp_m.has(pack_id):
		return []
	return sp_m[pack_id].get("cards", [])


func get_pack_tokens(pack_id: String) -> Dictionary:
	var tk_m: Dictionary = get_manifest("tokens").get("tokens", {})
	var out: Dictionary = {}
	for tid in tk_m:
		var t: Dictionary = tk_m[tid]
		if str(t.get("packId", "")) == pack_id:
			out[tid] = t
	return out


func load_texture_by_res_path(res_path) -> Texture2D:
	if res_path == null or str(res_path).is_empty():
		return null
	var p := str(res_path)
	if not ResourceLoader.exists(p):
		return null
	var res := ResourceLoader.load(p)
	return res as Texture2D


func _read_json(path: String):
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var txt := f.get_as_text()
	f.close()
	return JSON.parse_string(txt)
