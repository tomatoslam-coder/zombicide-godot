extends Control
## Step 4 Character Select & Custom Dashboard Screen (Fantasy 37 Available Characters).
## Displays real standee, ID card (or explicit placeholder), skills, and our custom-designed
## 2 HAND + 1 BODY + 5 BAG + 3 Independent HP panel (since official dashboard == null).

@onready var safe_margin: MarginContainer = $SafeMargin
@onready var btn_back: Button = $SafeMargin/VBox/TopBar/BtnBack
@onready var lbl_header: Label = $SafeMargin/VBox/TopBar/LblHeader
@onready var char_list: VBoxContainer = $SafeMargin/VBox/BodyHBox/ListScroll/CharList
@onready var tex_standee: TextureRect = $SafeMargin/VBox/BodyHBox/DetailPanel/VBox/HeroRow/TexStandee
@onready var tex_id_card: TextureRect = $SafeMargin/VBox/BodyHBox/DetailPanel/VBox/HeroRow/TexIdCard
@onready var lbl_char_info: Label = $SafeMargin/VBox/BodyHBox/DetailPanel/VBox/HeroRow/LblCharInfo
@onready var lbl_skills: Label = $SafeMargin/VBox/BodyHBox/DetailPanel/VBox/LblSkills
@onready var lbl_dash_note: Label = $SafeMargin/VBox/BodyHBox/DetailPanel/VBox/CustomDashboard/VBox/LblDashNote
@onready var lbl_footer: Label = $SafeMargin/VBox/FooterBar/LblFooter

var _chars: Array[Dictionary] = []


func _ready() -> void:
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)
	btn_back.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))

	_chars = PackComposer.get_available_fantasy_37(DataRegistry.get_manifest("characters"))
	lbl_header.text = "Character Select  |  Fantasy Available: %d (BP 6 + WB 4 + GH 6 + F&F 4 + HB 5 + WD 6 + EE 6)" % _chars.size()
	_populate_list()
	if not _chars.is_empty():
		_select_character(_chars[0])
	_update_footer()
	_maybe_capture_screenshot()


func _apply_safe_area() -> void:
	var safe := DisplayServer.get_display_safe_area()
	var win_size := Vector2(DisplayServer.window_get_size())
	var pad_l := 10
	var pad_r := 10
	var pad_t := 6
	var pad_b := 6
	if win_size.x > 0.0 and win_size.y > 0.0 and safe.size.x > 0 and safe.size.y > 0:
		pad_l = maxi(10, int(safe.position.x) + 4)
		pad_t = maxi(6, int(safe.position.y) + 4)
		pad_r = maxi(10, int(win_size.x - (safe.position.x + safe.size.x)) + 4)
		pad_b = maxi(6, int(win_size.y - (safe.position.y + safe.size.y)) + 4)
	safe_margin.add_theme_constant_override("margin_left", pad_l)
	safe_margin.add_theme_constant_override("margin_right", pad_r)
	safe_margin.add_theme_constant_override("margin_top", pad_t)
	safe_margin.add_theme_constant_override("margin_bottom", pad_b)
	_update_footer()


func _populate_list() -> void:
	for child in char_list.get_children():
		child.queue_free()
	for c in _chars:
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 34)
		btn.text = "%s [%s]" % [str(c.get("name", "")), str(c.get("packId", ""))]
		btn.pressed.connect(_select_character.bind(c))
		char_list.add_child(btn)


func _select_character(c: Dictionary) -> void:
	tex_standee.texture = DataRegistry.load_texture_by_res_path(c.get("standee"))
	tex_id_card.texture = DataRegistry.load_texture_by_res_path(c.get("idCard"))
	var id_status := "Loaded" if tex_id_card.texture != null else "PLACEHOLDER (ID art not bundled)"
	lbl_char_info.text = "%s (%s)\nPack: %s | ID Card: %s\nHP: [X][X][X] 3/3 (Independent Wounds)" % [
		str(c.get("name", "")),
		str(c.get("set", "")),
		str(c.get("packId", "")),
		id_status
	]
	var sk: Dictionary = c.get("skillIds", {})
	lbl_skills.text = "Skills | Blue: %s | Yellow: %s | Orange: %s | Red: %s" % [
		", ".join(PackedStringArray(sk.get("blue", []))),
		", ".join(PackedStringArray(sk.get("yellow", []))),
		", ".join(PackedStringArray(sk.get("orange", []))),
		", ".join(PackedStringArray(sk.get("red", [])))
	]
	lbl_dash_note.text = "Custom Dashboard Layout (Official dashboard: null — NOT guessed) | 2 HAND + 1 BODY + 5 BAG"


func _update_footer() -> void:
	if lbl_footer == null:
		return
	var win := DisplayServer.window_get_size()
	var vp := get_viewport_rect().size
	lbl_footer.text = "Data: %s | Viewport %dx%d == Window %dx%d | Offline PCK" % [
		DataRegistry.get_data_version(), int(vp.x), int(vp.y), win.x, win.y
	]


func _maybe_capture_screenshot() -> void:
	var out_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			out_path = arg.substr("--screenshot=".length())
	if out_path.is_empty():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(out_path)
		print("SCREENSHOT_SAVED:", out_path, " ", img.get_width(), "x", img.get_height())
	get_tree().quit(0)
