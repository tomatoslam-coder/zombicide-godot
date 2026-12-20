extends Control
## Main Menu (Step 1: Series Selector + Save Recovery Banner + Data Version Stamp).

@onready var safe_margin: MarginContainer = $SafeMargin
@onready var lbl_meta: Label = $SafeMargin/RootVBox/HeaderBar/LblMeta
@onready var lbl_status: Label = $SafeMargin/RootVBox/FooterBar/LblStatus
@onready var btn_mode: Button = $SafeMargin/RootVBox/HeaderBar/BtnMode
@onready var btn_resume: Button = $SafeMargin/RootVBox/HeaderBar/BtnResume
@onready var btn_s1: Button = $SafeMargin/RootVBox/RealmGrid/CardS1/VBox/BtnOpen
@onready var btn_bp: Button = $SafeMargin/RootVBox/RealmGrid/CardBP/VBox/BtnOpen

var _saved_payload: Dictionary = {}
var _selected_mode: String = "SOLO"


func _ready() -> void:
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)
	btn_mode.pressed.connect(_on_toggle_mode)
	btn_s1.pressed.connect(_open_pack.bind("cls_s1"))
	btn_bp.pressed.connect(_open_pack.bind("fan_bp"))
	btn_resume.pressed.connect(_on_resume_saved)
	_selected_mode = str(GameState.current_state.get("mode", "SOLO"))
	_update_mode_button()

	# Check existing offline atomic save (with legacy 1P migration)
	var loaded := SaveManager.load_latest()
	if loaded.get("ok", false):
		var mig: Dictionary = PassAndPlay.migrate_save_payload(loaded["payload"])
		_saved_payload = mig["payload"]
		var mode_tag: String = "[2P]" if str(_saved_payload.get("mode", "SOLO")) == "PASS_AND_PLAY" else "[1P]"
		var tag := " (Recovered from .bak)" if loaded.get("recoveredFromBackup", false) else ""
		btn_resume.visible = true
		btn_resume.text = "Resume %s %s%s" % [mode_tag, str(_saved_payload.get("missionId", "Match")), tag]
	else:
		btn_resume.visible = false

	_refresh_labels()
	_handle_cli_args()


func _on_toggle_mode() -> void:
	_selected_mode = "PASS_AND_PLAY" if _selected_mode == "SOLO" else "SOLO"
	GameState.current_state["mode"] = _selected_mode
	_update_mode_button()


func _update_mode_button() -> void:
	if btn_mode == null:
		return
	if _selected_mode == "PASS_AND_PLAY":
		btn_mode.text = "Mode: 2P Pass-and-Play"
	else:
		btn_mode.text = "Mode: 1P Solo"


func _open_pack(pack_id: String) -> void:
	GameState.current_state["packId"] = pack_id
	GameState.current_state["mode"] = _selected_mode
	get_tree().change_scene_to_file("res://scenes/mission_select.tscn")


func _on_resume_saved() -> void:
	if _saved_payload.is_empty():
		return
	GameState.current_state = _saved_payload.duplicate(true)
	get_tree().change_scene_to_file("res://scenes/tactical_board.tscn")


func _apply_safe_area() -> void:
	var vp_size := get_viewport_rect().size
	var safe := DisplayServer.get_display_safe_area()
	var win_size := Vector2(DisplayServer.window_get_size())
	var pad_l := 16
	var pad_r := 16
	var pad_t := 12
	var pad_b := 12
	if win_size.x > 0.0 and win_size.y > 0.0 and safe.size.x > 0 and safe.size.y > 0:
		var sx := vp_size.x / win_size.x
		var sy := vp_size.y / win_size.y
		pad_l = maxi(16, int(safe.position.x * sx) + 8)
		pad_t = maxi(12, int(safe.position.y * sy) + 8)
		pad_r = maxi(16, int((win_size.x - (safe.position.x + safe.size.x)) * sx) + 8)
		pad_b = maxi(12, int((win_size.y - (safe.position.y + safe.size.y)) * sy) + 8)
	safe_margin.add_theme_constant_override("margin_left", pad_l)
	safe_margin.add_theme_constant_override("margin_right", pad_r)
	safe_margin.add_theme_constant_override("margin_top", pad_t)
	safe_margin.add_theme_constant_override("margin_bottom", pad_b)
	_refresh_labels()


func _refresh_labels() -> void:
	var win := DisplayServer.window_get_size()
	if lbl_meta:
		lbl_meta.text = "Window %dx%d | Offline PCK" % [win.x, win.y]
	if lbl_status:
		lbl_status.text = "Data: %s | Save: user:// (Atomic + SHA-256 + .bak) | KidMode: OFF" % [
			DataRegistry.get_data_version()
		]


func _handle_cli_args() -> void:
	var open_mission := ""
	var open_char_select := false
	var out_path := ""
	var cli_mode := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--open-mission="):
			open_mission = arg.substr("--open-mission=".length())
		elif arg == "--open-char-select=1":
			open_char_select = true
		elif arg.begins_with("--mode="):
			cli_mode = arg.substr("--mode=".length())
		elif arg.begins_with("--screenshot="):
			out_path = arg.substr("--screenshot=".length())

	if cli_mode == "2p":
		_selected_mode = "PASS_AND_PLAY"
		GameState.current_state["mode"] = "PASS_AND_PLAY"
		_update_mode_button()
	elif cli_mode == "1p":
		_selected_mode = "SOLO"
		GameState.current_state["mode"] = "SOLO"
		_update_mode_button()

	if open_char_select:
		get_tree().call_deferred("change_scene_to_file", "res://scenes/survivor_sheet.tscn")
		return

	if not open_mission.is_empty():
		var pack_id := "fan_bp"
		if open_mission.begins_with("cls_s1"):
			pack_id = "cls_s1"
		elif open_mission.begins_with("cls_s2"):
			pack_id = "cls_s2"
		GameState.current_state["packId"] = pack_id
		GameState.current_state["missionId"] = open_mission
		get_tree().call_deferred("change_scene_to_file", "res://scenes/tactical_board.tscn")
		return

	if not out_path.is_empty():
		await get_tree().process_frame
		await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		if img != null:
			img.save_png(out_path)
			print("SCREENSHOT_SAVED:", out_path, " ", img.get_width(), "x", img.get_height())
		get_tree().quit(0)
