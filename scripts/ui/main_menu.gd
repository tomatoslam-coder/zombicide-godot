extends Control
## Step 0 Skeleton Boot Screen — zero gameplay, zero emoji, safe-area aware,
## demonstrates responsive layout for Android Mobile (844x390) & iPad (1180x820).

@onready var safe_margin: MarginContainer = $SafeMargin
@onready var lbl_meta: Label = $SafeMargin/RootVBox/HeaderBar/LblMeta
@onready var lbl_status: Label = $SafeMargin/RootVBox/FooterBar/LblStatus


func _ready() -> void:
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)
	_refresh_labels()
	_maybe_capture_screenshot()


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
	var vp := get_viewport_rect().size
	if lbl_meta:
		lbl_meta.text = "Viewport %dx%d | Window %dx%d | Offline Mode" % [
			int(vp.x), int(vp.y), win.x, win.y
		]
	if lbl_status:
		lbl_status.text = "Data: %s | Save: user:// (Atomic + SHA-256 + .bak)" % [
			DataRegistry.get_data_version()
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
