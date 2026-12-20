extends Control
## Tactical Board Screen (Step 1: real offline asset showcase + manifest preflight + atomic save proof).

@onready var safe_margin: MarginContainer = $SafeMargin
@onready var lbl_mission: Label = $SafeMargin/RootVBox/TopBar/LblMission
@onready var lbl_preflight: Label = $SafeMargin/RootVBox/TopBar/LblPreflight
@onready var btn_menu: Button = $SafeMargin/RootVBox/TopBar/BtnMenu
@onready var btn_toggle_cards: Button = $SafeMargin/RootVBox/TopBar/BtnToggleCards
@onready var board_canvas: Control = $SafeMargin/RootVBox/BodyHBox/BoardCanvas
@onready var card_drawer: PanelContainer = $SafeMargin/RootVBox/BodyHBox/CardDrawer
@onready var tex_id_card: TextureRect = $SafeMargin/RootVBox/BodyHBox/CardDrawer/VBox/CardsRow/IdCardBox/TexIdCard
@onready var tex_equip_card: TextureRect = $SafeMargin/RootVBox/BodyHBox/CardDrawer/VBox/CardsRow/EquipCardBox/TexEquipCard
@onready var tex_spawn_card: TextureRect = $SafeMargin/RootVBox/BodyHBox/CardDrawer/VBox/CardsRow/SpawnCardBox/TexSpawnCard
@onready var lbl_missing_card: Label = $SafeMargin/RootVBox/BodyHBox/CardDrawer/VBox/PlaceholderBox/LblMissing
@onready var lbl_footer: Label = $SafeMargin/RootVBox/FooterBar/LblFooter


func _ready() -> void:
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)
	btn_menu.pressed.connect(_on_back_to_menu)
	btn_toggle_cards.pressed.connect(func(): card_drawer.visible = not card_drawer.visible)

	var pack_id := str(GameState.current_state.get("packId", "fan_bp"))
	var mission_id := str(GameState.current_state.get("missionId", "fan_bp_q0"))
	_open_mission(pack_id, mission_id)
	_maybe_capture_screenshot()


func _apply_safe_area() -> void:
	var vp_size := get_viewport_rect().size
	var safe := DisplayServer.get_display_safe_area()
	var win_size := Vector2(DisplayServer.window_get_size())
	var pad_l := 10
	var pad_r := 10
	var pad_t := 6
	var pad_b := 6
	if win_size.x > 0.0 and win_size.y > 0.0 and safe.size.x > 0 and safe.size.y > 0:
		var sx := vp_size.x / win_size.x
		var sy := vp_size.y / win_size.y
		pad_l = maxi(10, int(safe.position.x * sx) + 6)
		pad_t = maxi(6, int(safe.position.y * sy) + 4)
		pad_r = maxi(10, int((win_size.x - (safe.position.x + safe.size.x)) * sx) + 6)
		pad_b = maxi(6, int((win_size.y - (safe.position.y + safe.size.y)) * sy) + 4)
	safe_margin.add_theme_constant_override("margin_left", pad_l)
	safe_margin.add_theme_constant_override("margin_right", pad_r)
	safe_margin.add_theme_constant_override("margin_top", pad_t)
	safe_margin.add_theme_constant_override("margin_bottom", pad_b)


func _open_mission(pack_id: String, mission_id: String) -> void:
	var missions := DataRegistry.get_pack_missions(pack_id)
	var target: Dictionary = {}
	for m in missions:
		if str(m.get("id", "")) == mission_id:
			target = m
			break
	if target.is_empty() and not missions.is_empty():
		target = missions[0]

	var preflight := PackComposer.validate_mission_preflight(
		target,
		[pack_id],
		DataRegistry.get_manifest("tiles"),
		DataRegistry.get_manifest("equipment"),
		DataRegistry.get_manifest("spawn"),
		DataRegistry.get_manifest("tokens")
	)

	lbl_mission.text = "%s | %s" % [pack_id.to_upper(), str(target.get("name", mission_id))]
	lbl_preflight.text = "Uncertain: %d | NullZone: %d | MissingArt: %d" % [
		int(preflight["uncertainTokens"]),
		int(preflight["nullZoneTokens"]),
		preflight["missingAssets"].size()
	]

	board_canvas.load_mission(pack_id, target)
	_populate_real_cards(pack_id)

	# Immediate atomic save on mission open (Step 1 save chain proof)
	GameState.current_state["packId"] = pack_id
	GameState.current_state["missionId"] = str(target.get("id", mission_id))
	GameState.current_state["turn"] = maxi(1, int(GameState.current_state.get("turn", 1)))
	GameState.current_state["phase"] = "MISSION_READY"
	var save_res := SaveManager.save_now(GameState.current_state)
	var save_tag := "SAVED (SHA-256 OK)" if save_res.get("ok", false) else "SAVE ERR"
	lbl_footer.text = "Data: %s | Offline PCK | %s" % [DataRegistry.get_data_version(), save_tag]


func _populate_real_cards(pack_id: String) -> void:
	# 1. Real Survivor ID Card
	var chars := DataRegistry.get_pack_characters(pack_id)
	for c in chars:
		var t := DataRegistry.load_texture_by_res_path(c.get("idCard"))
		if t:
			tex_id_card.texture = t
			break

	# 2. Real Equipment Card + Explicit Missing-Art Placeholder
	var eqs := DataRegistry.get_pack_equipment(pack_id)
	var missing_names: Array[String] = []
	for e in eqs:
		if tex_equip_card.texture == null and e.get("card") != null:
			tex_equip_card.texture = DataRegistry.load_texture_by_res_path(e.get("card"))
		if e.get("card") == null:
			missing_names.append(str(e.get("name", e.get("id"))))
	if missing_names.is_empty():
		lbl_missing_card.text = "PLACEHOLDER: None missing in this pack"
	else:
		lbl_missing_card.text = "MISSING ART [PLACEHOLDER]\n" + ", ".join(missing_names.slice(0, 3))

	# 3. Real Spawn Card
	var spawns := DataRegistry.get_pack_spawn_cards(pack_id)
	for s in spawns:
		var t := DataRegistry.load_texture_by_res_path(s.get("image"))
		if t:
			tex_spawn_card.texture = t
			break


func _on_back_to_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _maybe_capture_screenshot() -> void:
	var out_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			out_path = arg.substr("--screenshot=".length())
	if out_path.is_empty():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(out_path)
		print("SCREENSHOT_SAVED:", out_path, " ", img.get_width(), "x", img.get_height())
	get_tree().quit(0)
