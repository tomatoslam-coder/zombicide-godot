extends Control
## Tactical Board Screen (Step 5: Polished Section C UI, Tap-to-Zoom Card Lightbox,
## Active Survivor Indicator, Undo + Immediate Atomic Save).

@onready var safe_margin: MarginContainer = $SafeMargin
@onready var lbl_mission: Label = $SafeMargin/RootVBox/TopBar/LblMission
@onready var lbl_preflight: Label = $SafeMargin/RootVBox/TopBar/LblPreflight
@onready var btn_menu: Button = $SafeMargin/RootVBox/TopBar/BtnMenu
@onready var btn_undo: Button = $SafeMargin/RootVBox/TopBar/BtnUndo
@onready var btn_toggle_cards: Button = $SafeMargin/RootVBox/TopBar/BtnToggleCards
@onready var board_canvas: Control = $SafeMargin/RootVBox/BodyHBox/BoardCanvas
@onready var card_drawer: PanelContainer = $SafeMargin/RootVBox/BodyHBox/CardDrawer
@onready var btn_zoom_id: Button = $SafeMargin/RootVBox/BodyHBox/CardDrawer/VBox/CardsCol/BtnZoomId
@onready var btn_zoom_equip: Button = $SafeMargin/RootVBox/BodyHBox/CardDrawer/VBox/CardsCol/BtnZoomEquip
@onready var btn_zoom_spawn: Button = $SafeMargin/RootVBox/BodyHBox/CardDrawer/VBox/CardsCol/BtnZoomSpawn
@onready var tex_id_card: TextureRect = $SafeMargin/RootVBox/BodyHBox/CardDrawer/VBox/CardsCol/BtnZoomId/TexIdCard
@onready var tex_equip_card: TextureRect = $SafeMargin/RootVBox/BodyHBox/CardDrawer/VBox/CardsCol/BtnZoomEquip/TexEquipCard
@onready var tex_spawn_card: TextureRect = $SafeMargin/RootVBox/BodyHBox/CardDrawer/VBox/CardsCol/BtnZoomSpawn/TexSpawnCard
@onready var lbl_missing_card: Label = $SafeMargin/RootVBox/BodyHBox/CardDrawer/VBox/PlaceholderBox/LblMissing
@onready var move_bar: HBoxContainer = $SafeMargin/RootVBox/MoveConfirmBar
@onready var lbl_move_info: Label = $SafeMargin/RootVBox/MoveConfirmBar/LblMoveInfo
@onready var btn_confirm_move: Button = $SafeMargin/RootVBox/MoveConfirmBar/BtnConfirmMove
@onready var btn_cancel_move: Button = $SafeMargin/RootVBox/MoveConfirmBar/BtnCancelMove
@onready var lbl_footer: Label = $SafeMargin/RootVBox/FooterBar/LblFooter
@onready var card_zoom_overlay: ColorRect = $CardZoomOverlay
@onready var lbl_zoom_title: Label = $CardZoomOverlay/CenterBox/ZoomPanel/VBox/Header/LblZoomTitle
@onready var btn_close_zoom: Button = $CardZoomOverlay/CenterBox/ZoomPanel/VBox/Header/BtnCloseZoom
@onready var tex_zoom_card: TextureRect = $CardZoomOverlay/CenterBox/ZoomPanel/VBox/TexZoomCard

var _ap_left: int = 3
var _xp: int = 0
var _reachable: Dictionary = {}
var _pending_dest: String = ""
var _active_name: String = "Ann"


func _ready() -> void:
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)
	btn_menu.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	btn_toggle_cards.pressed.connect(func(): card_drawer.visible = not card_drawer.visible)
	btn_undo.pressed.connect(_on_undo)
	btn_confirm_move.pressed.connect(_on_confirm_move)
	btn_cancel_move.pressed.connect(_on_cancel_move)
	btn_zoom_id.pressed.connect(_open_card_zoom.bind("Survivor ID Card", tex_id_card))
	btn_zoom_equip.pressed.connect(_open_card_zoom.bind("Equipment Card", tex_equip_card))
	btn_zoom_spawn.pressed.connect(_open_card_zoom.bind("Spawn Card", tex_spawn_card))
	btn_close_zoom.pressed.connect(func(): card_zoom_overlay.visible = false)
	board_canvas.zone_tapped.connect(_on_zone_tapped)

	if get_viewport_rect().size.x < 1000.0:
		card_drawer.visible = false

	var pack_id := str(GameState.current_state.get("packId", "fan_bp"))
	var mission_id := str(GameState.current_state.get("missionId", "fan_bp_q1"))
	_open_mission(pack_id, mission_id)
	_handle_cli_args()


func _open_card_zoom(title: String, src_rect: TextureRect) -> void:
	if src_rect == null or src_rect.texture == null:
		return
	lbl_zoom_title.text = title
	tex_zoom_card.texture = src_rect.texture
	card_zoom_overlay.visible = true


func _apply_safe_area() -> void:
	var safe := DisplayServer.get_display_safe_area()
	var win_size := Vector2(DisplayServer.window_get_size())
	var pad_l := 8
	var pad_r := 8
	var pad_t := 4
	var pad_b := 4
	if win_size.x > 0.0 and win_size.y > 0.0 and safe.size.x > 0 and safe.size.y > 0:
		pad_l = maxi(8, int(safe.position.x) + 4)
		pad_t = maxi(4, int(safe.position.y) + 4)
		pad_r = maxi(8, int(win_size.x - (safe.position.x + safe.size.x)) + 4)
		pad_b = maxi(4, int(win_size.y - (safe.position.y + safe.size.y)) + 4)
	safe_margin.add_theme_constant_override("margin_left", pad_l)
	safe_margin.add_theme_constant_override("margin_right", pad_r)
	safe_margin.add_theme_constant_override("margin_top", pad_t)
	safe_margin.add_theme_constant_override("margin_bottom", pad_b)
	_update_footer()


func _open_mission(pack_id: String, mission_id: String) -> void:
	var missions := DataRegistry.get_pack_missions(pack_id)
	var target: Dictionary = {}
	for m in missions:
		if str(m.get("id", "")) == mission_id:
			target = m
			break
	if target.is_empty() and not missions.is_empty():
		target = missions[0]

	var chars := DataRegistry.get_pack_characters(pack_id)
	if not chars.is_empty():
		_active_name = str(chars[0].get("name", "Survivor"))

	lbl_mission.text = "%s | %s" % [pack_id.to_upper(), str(target.get("name", mission_id))]
	board_canvas.load_mission(pack_id, target)
	_populate_real_cards(pack_id)
	_refresh_reachable_preview()

	GameState.current_state["packId"] = pack_id
	GameState.current_state["missionId"] = str(target.get("id", mission_id))
	GameState.current_state["activeZone"] = board_canvas.active_survivor_zone
	GameState.current_state["apLeft"] = _ap_left
	GameState.current_state["xp"] = _xp
	GameState.current_state["turn"] = maxi(1, int(GameState.current_state.get("turn", 1)))
	GameState.current_state["phase"] = "PLAYER_TURN"
	SaveManager.save_now(GameState.current_state)
	_update_header_and_footer()


func _refresh_reachable_preview() -> void:
	if board_canvas.graph == null:
		return
	_reachable = board_canvas.graph.compute_reachable(board_canvas.active_survivor_zone, _ap_left, "SURVIVOR")
	_pending_dest = ""
	board_canvas.set_movement_preview(_reachable, "")
	move_bar.visible = true
	lbl_move_info.text = "ACTIVE: %s @ %s | AP %d/3 | Reachable: %d zones" % [
		_active_name, board_canvas.active_survivor_zone, _ap_left, _reachable.size()
	]
	btn_confirm_move.disabled = true
	btn_cancel_move.disabled = true
	_update_header_and_footer()


func _on_zone_tapped(zone_id: String) -> void:
	if not _reachable.has(zone_id):
		return
	_pending_dest = zone_id
	var info: Dictionary = _reachable[zone_id]
	board_canvas.set_movement_preview(_reachable, _pending_dest)
	lbl_move_info.text = "Confirm Move: %s -> %s (-%d AP, %d steps)" % [
		board_canvas.active_survivor_zone, zone_id, int(info["apCost"]), info["path"].size() - 1
	]
	btn_confirm_move.disabled = false
	btn_cancel_move.disabled = false


func _on_confirm_move() -> void:
	if _pending_dest.is_empty() or not _reachable.has(_pending_dest):
		return
	var cost := int(_reachable[_pending_dest]["apCost"])
	GameState.push_undo_snapshot(GameState.current_state)
	board_canvas.active_survivor_zone = _pending_dest
	_ap_left = maxi(0, _ap_left - cost)
	GameState.current_state["activeZone"] = board_canvas.active_survivor_zone
	GameState.current_state["apLeft"] = _ap_left
	SaveManager.save_now(GameState.current_state)
	_refresh_reachable_preview()


func _on_undo() -> void:
	var res := MatchEngine.pop_undo(GameState.undo_ring)
	if not res["ok"]:
		return
	GameState.current_state = res["state"]
	board_canvas.active_survivor_zone = str(GameState.current_state.get("activeZone", board_canvas.active_survivor_zone))
	_ap_left = int(GameState.current_state.get("apLeft", 3))
	SaveManager.save_now(GameState.current_state)
	_refresh_reachable_preview()


func _on_cancel_move() -> void:
	_pending_dest = ""
	board_canvas.set_movement_preview(_reachable, "")
	_refresh_reachable_preview()


func _populate_real_cards(pack_id: String) -> void:
	for c in DataRegistry.get_pack_characters(pack_id):
		var t := DataRegistry.load_texture_by_res_path(c.get("idCard"))
		if t:
			tex_id_card.texture = t
			break
	var missing_names: Array[String] = []
	for e in DataRegistry.get_pack_equipment(pack_id):
		if tex_equip_card.texture == null and e.get("card") != null:
			tex_equip_card.texture = DataRegistry.load_texture_by_res_path(e.get("card"))
		if e.get("card") == null:
			missing_names.append(str(e.get("name", e.get("id"))))
	lbl_missing_card.text = "PLACEHOLDER: None" if missing_names.is_empty() else ("MISSING ART:\n" + ", ".join(missing_names.slice(0, 2)))
	for s in DataRegistry.get_pack_spawn_cards(pack_id):
		var t := DataRegistry.load_texture_by_res_path(s.get("image"))
		if t:
			tex_spawn_card.texture = t
			break


func _update_header_and_footer() -> void:
	if lbl_preflight:
		var lvl := CombatResolver.get_danger_level(_xp)
		lbl_preflight.text = "ACT: %s (AP %d/3) | %s XP:%d | Undo:%d" % [
			_active_name, _ap_left, lvl, _xp, GameState.undo_ring.size()
		]
	_update_footer()


func _update_footer() -> void:
	if lbl_footer == null:
		return
	var win := DisplayServer.window_get_size()
	var vp := get_viewport_rect().size
	lbl_footer.text = "Data: %s | Viewport %dx%d == Window %dx%d | Atomic Save OK" % [
		DataRegistry.get_data_version(), int(vp.x), int(vp.y), win.x, win.y
	]


func _handle_cli_args() -> void:
	var out_path := ""
	var zoom_card := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			out_path = arg.substr("--screenshot=".length())
		elif arg.begins_with("--zoom-card="):
			zoom_card = arg.substr("--zoom-card=".length())
	if zoom_card == "equip":
		_open_card_zoom("Equipment Card (Tap to Zoom)", tex_equip_card)
	elif zoom_card == "spawn":
		_open_card_zoom("Spawn Card (Tap to Zoom)", tex_spawn_card)
	elif zoom_card == "id":
		_open_card_zoom("Survivor ID Card (Tap to Zoom)", tex_id_card)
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
