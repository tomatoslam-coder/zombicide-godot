extends Control
## Mission Selection & Preflight Manifest Verification Screen (Step 1).

@onready var lbl_header: Label = $SafeMargin/VBox/TopBar/LblHeader
@onready var btn_back: Button = $SafeMargin/VBox/TopBar/BtnBack
@onready var mission_list: VBoxContainer = $SafeMargin/VBox/BodyHBox/MissionScroll/MissionList
@onready var lbl_preflight: Label = $SafeMargin/VBox/BodyHBox/PreflightPanel/VBox/LblPreflight
@onready var btn_start: Button = $SafeMargin/VBox/BodyHBox/PreflightPanel/VBox/BtnStart

var _pack_id: String = "fan_bp"
var _selected_mission: Dictionary = {}


func _ready() -> void:
	_pack_id = str(GameState.current_state.get("packId", "fan_bp"))
	lbl_header.text = "Mission Select  |  Pack: %s" % _pack_id.to_upper()
	btn_back.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	btn_start.pressed.connect(_on_start_mission)
	_populate_missions()


func _populate_missions() -> void:
	for child in mission_list.get_children():
		child.queue_free()
	var missions := DataRegistry.get_pack_missions(_pack_id)
	for m in missions:
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 40)
		btn.text = "%s — %s" % [str(m.get("id", "")), str(m.get("name", ""))]
		btn.pressed.connect(_select_mission.bind(m))
		mission_list.add_child(btn)
	if not missions.is_empty():
		_select_mission(missions[0])


func _select_mission(m: Dictionary) -> void:
	_selected_mission = m
	var pf := PackComposer.validate_mission_preflight(
		m,
		[_pack_id],
		DataRegistry.get_manifest("tiles"),
		DataRegistry.get_manifest("equipment"),
		DataRegistry.get_manifest("spawn"),
		DataRegistry.get_manifest("tokens")
	)
	var eq_res := PackComposer.build_equipment_deck([_pack_id], DataRegistry.get_manifest("equipment"))
	var lines: Array[String] = [
		"Mission: %s" % str(m.get("name", "")),
		"Tiles: %s" % ", ".join(PackedStringArray(m.get("tilesNeeded", []))),
		"Can Start: %s" % ("YES" if pf["canStart"] else "BLOCKED"),
		"Blockers: %s" % ("None" if pf["blockers"].is_empty() else ", ".join(pf["blockers"])),
		"Uncertain Setup Tokens: %d" % int(pf["uncertainTokens"]),
		"Null ZoneId Tokens: %d" % int(pf["nullZoneTokens"]),
		"Missing Pack Assets: %d" % pf["missingAssets"].size(),
		"Verified Equipment Deck Cards: %d" % int(eq_res["cardCount"]),
		"Excluded Unclassified: %s" % ", ".join(eq_res["excludedUnclassified"]),
		"Token Count Policy: %s" % str(pf["tokenCountPolicy"]),
	]
	lbl_preflight.text = "\n".join(lines)
	btn_start.disabled = not bool(pf["canStart"])


func _on_start_mission() -> void:
	if _selected_mission.is_empty():
		return
	GameState.current_state["packId"] = _pack_id
	GameState.current_state["missionId"] = str(_selected_mission.get("id", ""))
	get_tree().change_scene_to_file("res://scenes/tactical_board.tscn")
