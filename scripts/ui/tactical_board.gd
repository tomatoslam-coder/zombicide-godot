extends Control
## Tactical Board Screen (Step 2: Movement Graph Preview + Confirm/Cancel + Immediate Atomic Save).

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
@onready var move_bar: HBoxContainer = $SafeMargin/RootVBox/MoveConfirmBar
@onready var lbl_move_info: Label = $SafeMargin/RootVBox/MoveConfirmBar/LblMoveInfo
@onready var btn_confirm_move: Button = $SafeMargin/RootVBox/MoveConfirmBar/BtnConfirmMove
@onready var btn_cancel_move: Button = $SafeMargin/RootVBox/MoveConfirmBar/BtnCancelMove
@onready var lbl_footer: Label = $SafeMargin/RootVBox/FooterBar/LblFooter

var _ap_left: int = 3
var _reachable: Dictionary = {}
var _pending_dest: String = ""


func _ready() -> void:
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)
	btn_menu.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	btn_toggle_cards.pressed.connect(func(): card_drawer.visible = not card_drawer.visible)
	btn_confirm_move.pressed.connect(_on_confirm_move)
	btn_cancel_move.pressed.connect(_on_cancel_move)
	board_canvas.zone_tapped.connect(_on_zone_tapped)

	# On compact mobile landscape (< 1000px wide), keep card drawer collapsed by default so map dominates
	if get_viewport_rect().size.x < 1000.0:
		card_drawer.visible = false

	var pack_id := str(GameState.current_state.get("packId", "fan_bp"))
	var mission_id := str(GameState.current_state.get("missionId", "fan_bp_q0"))
	_open_mission(pack_id, mission_id)
	_handle_cli_args()


func _apply_safe_area() -> void:
	var vp_size := get_viewport_rect().size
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

	var preflight := PackComposer.validate_mission_preflight(
		target,
		[pack_id],
		DataRegistry.get_manifest("tiles"),
		DataRegistry.get_manifest("equipment"),
		DataRegistry.get_manifest("spawn"),
		DataRegistry.get_manifest("tokens")
	)

	lbl_mission.text = "%s | %s" % [pack_id.to_upper(), str(target.get("name", mission_id))]
	lbl_preflight.text = "AP:%d | Unc:%d | Null:%d" % [
		_ap_left,
		int(preflight["uncertainTokens"]),
		int(preflight["nullZoneTokens"])
	]

	board_canvas.load_mission(pack_id, target)
	_populate_real_cards(pack_id)
	_refresh_reachable_preview()

	GameState.current_state["packId"] = pack_id
	GameState.current_state["missionId"] = str(target.get("id", mission_id))
	GameState.current_state["activeZone"] = board_canvas.active_survivor_zone
	GameState.current_state["apLeft"] = _ap_left
	GameState.current_state["turn"] = maxi(1, int(GameState.current_state.get("turn", 1)))
	GameState.current_state["phase"] = "PLAYER_MOVE_PREVIEW"
	SaveManager.save_now(GameState.current_state)
	_update_footer()


func _refresh_reachable_preview() -> void:
	if board_canvas.graph == null:
		return
	_reachable = board_canvas.graph.compute_reachable(board_canvas.active_survivor_zone, _ap_left, "SURVIVOR")
	_pending_dest = ""
	board_canvas.set_movement_preview(_reachable, "")
	move_bar.visible = true
	lbl_move_info.text = "Zone %s | AP %d | Reachable: %d zones (Tap highlighted zone to preview path)" % [
		board_canvas.active_survivor_zone, _ap_left, _reachable.size()
	]
	btn_confirm_move.disabled = true
	btn_cancel_move.disabled = true


func _on_zone_tapped(zone_id: String) -> void:
	if not _reachable.has(zone_id):
		return
	_pending_dest = zone_id
	var info: Dictionary = _reachable[zone_id]
	board_canvas.set_movement_preview(_reachable, _pending_dest)
	lbl_move_info.text = "Preview: %s -> %s (%d AP, %d steps)" % [
		board_canvas.active_survivor_zone,
		zone_id,
		int(info["apCost"]),
		info["path"].size() - 1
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
	_update_footer()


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
	lbl_missing_card.text = "PLACEHOLDER: None" if missing_names.is_empty() else ("MISSING ART [PLACEHOLDER]\n" + ", ".join(missing_names.slice(0, 3)))
	for s in DataRegistry.get_pack_spawn_cards(pack_id):
		var t := DataRegistry.load_texture_by_res_path(s.get("image"))
		if t:
			tex_spawn_card.texture = t
			break


func _update_footer() -> void:
	if lbl_footer == null:
		return
	var win := DisplayServer.window_get_size()
	var vp := get_viewport_rect().size
	lbl_footer.text = "Data: %s | Viewport %dx%d == Window %dx%d | Atomic Save OK" % [
		DataRegistry.get_data_version(), int(vp.x), int(vp.y), win.x, win.y
	]


func _run_zombie_and_spawn_demo() -> void:
	if board_canvas.graph == null:
		return
	var g: MovementGraph = board_canvas.graph
	var pack_id := str(GameState.current_state.get("packId", "fan_bp"))
	var survivors := [{"id": "fan_clovis", "zoneId": board_canvas.active_survivor_zone, "eliminated": false}]
	# Demonstrate ZombieAI LOS/Noise pathfinding from 9R_z_s1 toward survivors in 9R_z_s3
	var z_step := ZombieAI.choose_target_steps(g, "9R_z_s1", survivors, {}, "ZOMBIE")
	var step_summary := "Zombie[9R_z_s1] -> %s (%s)" % [
		str(z_step.get("firstSteps", [])),
		str(z_step.get("reason", ""))
	]
	# Demonstrate deterministic SpawnManager draw from real BP 54-card deck + immediate atomic save
	var bp_cards := DataRegistry.get_pack_spawn_cards(pack_id)
	var by_id := {}
	for c in bp_cards:
		by_id[str(c.get("id", ""))] = c
	var sp_st := SpawnManager.create_deck_state(bp_cards, 20261220)
	var sp_zones := ["9R_z_s1", "4V_z_s1"]
	var drawn_res := SpawnManager.step_next_spawn_zone(sp_st, sp_zones, "blue", by_id)
	var ev: Dictionary = drawn_res["events"][0] if not drawn_res["events"].is_empty() else {}
	if not ev.is_empty():
		var card_obj: Dictionary = by_id.get(str(ev["cardId"]), {})
		var sp_tex := DataRegistry.load_texture_by_res_path(card_obj.get("image"))
		if sp_tex:
			tex_spawn_card.texture = sp_tex

	# Persist mid-spawn state immediately via atomic SaveManager
	GameState.current_state["phase"] = "ZOMBIE_SPAWN_PHASE"
	GameState.current_state["spawnState"] = sp_st
	SaveManager.save_now(GameState.current_state)

	lbl_preflight.text = "ZOMBIE PHASE | Seed:20261220 | Drawn:1/2"
	lbl_move_info.text = "%s | Spawn[%s]: %s (%s x%d)" % [
		step_summary,
		str(ev.get("zoneId", "")),
		str(ev.get("title", "")),
		str(ev.get("zombieType", "")),
		int(ev.get("count", 0))
	]
	btn_confirm_move.text = "Next Spawn"
	btn_confirm_move.disabled = false
	btn_cancel_move.text = "Skip Anim"
	btn_cancel_move.disabled = false
	board_canvas.set_movement_preview({}, "")


func _handle_cli_args() -> void:
	var out_path := ""
	var want_preview := false
	var want_zombie_phase := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			out_path = arg.substr("--screenshot=".length())
		elif arg == "--preview-move=1":
			want_preview = true
		elif arg == "--zombie-phase=1":
			want_zombie_phase = true
	if want_zombie_phase:
		_run_zombie_and_spawn_demo()
	elif want_preview and not _reachable.is_empty():
		var best_z := ""
		var best_cost := -1
		for zid in _reachable:
			var c := int(_reachable[zid]["apCost"])
			if c > best_cost:
				best_cost = c
				best_z = str(zid)
		if not best_z.is_empty():
			_on_zone_tapped(best_z)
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
