extends Control
## Tactical Board Screen (Step 6: 2P Pass-and-Play with Handoff Gate, Arbitrary Assignment,
## Multi-Cue Ownership, Strict Turn-Only Undo, while keeping 1P Android Solo 100% untouched).

@onready var safe_margin: MarginContainer = $SafeMargin
@onready var lbl_mission: Label = $SafeMargin/RootVBox/TopBar/LblMission
@onready var lbl_preflight: Label = $SafeMargin/RootVBox/TopBar/LblPreflight
@onready var btn_menu: Button = $SafeMargin/RootVBox/TopBar/BtnMenu
@onready var btn_assign_2p: Button = $SafeMargin/RootVBox/TopBar/BtnAssign2P
@onready var btn_end_turn: Button = $SafeMargin/RootVBox/TopBar/BtnEndTurn
@onready var btn_undo: Button = $SafeMargin/RootVBox/TopBar/BtnUndo
@onready var btn_toggle_cards: Button = $SafeMargin/RootVBox/TopBar/BtnToggleCards
@onready var board_canvas: Control = $SafeMargin/RootVBox/BodyHBox/BoardCanvas
@onready var card_drawer: PanelContainer = $SafeMargin/RootVBox/BodyHBox/CardDrawer
@onready var lbl_drawer_title: Label = $SafeMargin/RootVBox/BodyHBox/CardDrawer/VBox/LblDrawerTitle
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

@onready var assign_2p_overlay: ColorRect = $Assign2POverlay
@onready var assign_rows_vbox: VBoxContainer = $Assign2POverlay/CenterBox/AssignPanel/VBox/RowsVBox
@onready var lbl_assign_status: Label = $Assign2POverlay/CenterBox/AssignPanel/VBox/LblAssignStatus
@onready var btn_start_2p: Button = $Assign2POverlay/CenterBox/AssignPanel/VBox/BtnStart2P

@onready var handoff_overlay: ColorRect = $HandoffGateOverlay
@onready var gate_panel: PanelContainer = $HandoffGateOverlay/CenterBox/GatePanel
@onready var lbl_gate_badge: Label = $HandoffGateOverlay/CenterBox/GatePanel/VBox/LblGateBadge
@onready var lbl_gate_title: Label = $HandoffGateOverlay/CenterBox/GatePanel/VBox/LblGateTitle
@onready var lbl_gate_sub: Label = $HandoffGateOverlay/CenterBox/GatePanel/VBox/LblGateSub
@onready var btn_gate_start: Button = $HandoffGateOverlay/CenterBox/GatePanel/VBox/BtnGateStart

var _ap_left: int = 3
var _xp: int = 0
var _reachable: Dictionary = {}
var _pending_dest: String = ""
var _active_name: String = "Ann"
var _is_2p: bool = false
var _active_player_id: String = "p1"
var _phase: String = "PLAYER"
var _handoff_open: bool = false
var _survivor_owners: Array[String] = ["p1", "p1", "p2", "p2"]
var _active_surv_idx: int = 0


func _ready() -> void:
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)
	btn_menu.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	btn_toggle_cards.pressed.connect(func(): card_drawer.visible = not card_drawer.visible)
	btn_assign_2p.pressed.connect(_open_assign_overlay)
	btn_end_turn.pressed.connect(_on_end_turn)
	btn_undo.pressed.connect(_on_undo)
	btn_confirm_move.pressed.connect(_on_confirm_move)
	btn_cancel_move.pressed.connect(_on_cancel_move)
	btn_zoom_id.pressed.connect(_open_card_zoom.bind("Survivor ID Card", tex_id_card))
	btn_zoom_equip.pressed.connect(_open_card_zoom.bind("Equipment Card", tex_equip_card))
	btn_zoom_spawn.pressed.connect(_open_card_zoom.bind("Spawn Card", tex_spawn_card))
	btn_close_zoom.pressed.connect(func(): card_zoom_overlay.visible = false)
	btn_start_2p.pressed.connect(_on_confirm_2p_assignment)
	btn_gate_start.pressed.connect(_on_confirm_handoff_start)
	board_canvas.zone_tapped.connect(_on_zone_tapped)

	if get_viewport_rect().size.x < 1000.0:
		card_drawer.visible = false

	# Migrate legacy 1P save payloads if resuming from Step 0-5
	PassAndPlay.migrate_save_payload(GameState.current_state)
	_is_2p = (str(GameState.current_state.get("mode", "SOLO")) == "PASS_AND_PLAY")
	_active_player_id = str(GameState.current_state.get("activePlayerId", "p1"))
	_handoff_open = bool(GameState.current_state.get("handoffGateOpen", false))
	_phase = str(GameState.current_state.get("phase", "PLAYER"))
	if _phase == "PLAYER_TURN" or _phase == "IDLE" or _phase.is_empty():
		_phase = "PLAYER"

	var pack_id := str(GameState.current_state.get("packId", "fan_bp"))
	var mission_id := str(GameState.current_state.get("missionId", "fan_bp_q1"))
	_open_mission(pack_id, mission_id)
	_handle_cli_args()


func _open_card_zoom(title: String, src_rect: TextureRect) -> void:
	if _handoff_open or assign_2p_overlay.visible:
		return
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

	lbl_mission.text = "%s | %s" % [pack_id.to_upper(), str(target.get("name", mission_id))]
	board_canvas.load_mission(pack_id, target)
	_populate_real_cards(pack_id)
	_sync_survivors_from_canvas()

	GameState.current_state["packId"] = pack_id
	GameState.current_state["missionId"] = str(target.get("id", mission_id))
	GameState.current_state["activeZone"] = board_canvas.active_survivor_zone
	GameState.current_state["apLeft"] = _ap_left
	GameState.current_state["xp"] = _xp
	GameState.current_state["turn"] = maxi(1, int(GameState.current_state.get("turn", 1)))
	GameState.current_state["phase"] = _phase
	GameState.current_state["mode"] = "PASS_AND_PLAY" if _is_2p else "SOLO"
	GameState.current_state["activePlayerId"] = _active_player_id
	GameState.current_state["handoffGateOpen"] = _handoff_open
	GameState.current_state["handsPublic"] = true
	GameState.current_state["kidModeEnabled"] = false
	GameState.current_state["crossHandoffUndoSupported"] = false
	if not GameState.current_state.has("stepLog"):
		GameState.current_state["stepLog"] = []
	_sync_2p_ui()
	SaveManager.save_now(GameState.current_state)
	_refresh_reachable_preview()


func _sync_survivors_from_canvas() -> void:
	var loaded: Array[Dictionary] = board_canvas.get_loaded_survivors()
	_survivor_owners.clear()
	var saved_survs: Array = GameState.current_state.get("survivors", [])
	for i in range(loaded.size()):
		var default_owner: String = "p1" if i < 2 else "p2"
		if not _is_2p:
			default_owner = "p1"
		elif i < saved_survs.size() and saved_survs[i].has("ownerPlayerId"):
			default_owner = str(saved_survs[i]["ownerPlayerId"])
		_survivor_owners.append(default_owner)

	var new_survs: Array = []
	for i in range(loaded.size()):
		new_survs.append({
			"id": str(loaded[i].get("id", "s%d" % i)),
			"name": str(loaded[i].get("name", "Survivor %d" % (i + 1))),
			"ownerPlayerId": _survivor_owners[i],
			"ap": 3,
			"maxAp": 3,
			"eliminated": false,
		})
	GameState.current_state["survivors"] = new_survs
	_pick_active_survivor_for_player()


func _pick_active_survivor_for_player() -> void:
	var loaded: Array[Dictionary] = board_canvas.get_loaded_survivors()
	_active_surv_idx = 0
	if _is_2p:
		for i in range(_survivor_owners.size()):
			if _survivor_owners[i] == _active_player_id:
				_active_surv_idx = i
				break
	if _active_surv_idx < loaded.size():
		_active_name = str(loaded[_active_surv_idx].get("name", "Survivor"))


func _sync_2p_ui() -> void:
	btn_assign_2p.visible = _is_2p
	btn_end_turn.visible = _is_2p
	_pick_active_survivor_for_player()
	board_canvas.set_2p_ownership(_is_2p, _active_player_id, _survivor_owners, _active_surv_idx)

	if _is_2p:
		var pinfo: Dictionary = PassAndPlay.get_player_info(GameState.current_state, _active_player_id)
		var pcol: Color = Color(0.22, 0.74, 0.97, 1.0) if _active_player_id == "p1" else Color(0.96, 0.45, 0.71, 1.0)
		lbl_preflight.add_theme_color_override("font_color", pcol)
		lbl_drawer_title.text = "[%s] %s Cards (Public)" % [pinfo["badge"], pinfo["name"]]
		btn_end_turn.text = "End %s Turn" % str(pinfo["badge"]) if _phase == "PLAYER" else "Next Round"
		if _handoff_open:
			_show_handoff_gate()
		else:
			handoff_overlay.visible = false
	else:
		lbl_preflight.add_theme_color_override("font_color", Color(0.98, 0.85, 0.25, 1.0))
		lbl_drawer_title.text = "Cards (Tap to Zoom)"
		handoff_overlay.visible = false
		assign_2p_overlay.visible = false

	_update_header_and_footer()


func _open_assign_overlay() -> void:
	if not _is_2p:
		return
	for child in assign_rows_vbox.get_children():
		child.queue_free()
	var loaded: Array[Dictionary] = board_canvas.get_loaded_survivors()
	for i in range(loaded.size()):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var lbl_name := Label.new()
		lbl_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl_name.add_theme_font_size_override("font_size", 16)
		lbl_name.text = "%d. %s" % [i + 1, str(loaded[i].get("name", "Survivor"))]
		row.add_child(lbl_name)

		var owner_id: String = _survivor_owners[i] if i < _survivor_owners.size() else "p1"
		var is_p1: bool = (owner_id == "p1")
		var btn_owner := Button.new()
		btn_owner.custom_minimum_size = Vector2(220, 42)
		btn_owner.add_theme_font_size_override("font_size", 15)
		btn_owner.text = "[P1] Player 1 (Tap to Switch)" if is_p1 else "[P2] Player 2 (Tap to Switch)"
		btn_owner.add_theme_color_override("font_color", Color(0.22, 0.74, 0.97, 1.0) if is_p1 else Color(0.96, 0.45, 0.71, 1.0))
		btn_owner.pressed.connect(_on_toggle_survivor_owner.bind(i))
		row.add_child(btn_owner)
		assign_rows_vbox.add_child(row)

	_validate_assign_status()
	assign_2p_overlay.visible = true


func _on_toggle_survivor_owner(idx: int) -> void:
	if idx < 0 or idx >= _survivor_owners.size():
		return
	_survivor_owners[idx] = "p2" if _survivor_owners[idx] == "p1" else "p1"
	_open_assign_overlay()


func _validate_assign_status() -> void:
	var p1_c: int = 0
	var p2_c: int = 0
	for o in _survivor_owners:
		if o == "p1":
			p1_c += 1
		else:
			p2_c += 1
	if p1_c >= 1 and p2_c >= 1:
		lbl_assign_status.text = "[P1] Player 1: %d survivor(s)  |  [P2] Player 2: %d survivor(s) — Valid Split" % [p1_c, p2_c]
		lbl_assign_status.add_theme_color_override("font_color", Color(0.35, 0.92, 0.62, 1.0))
		btn_start_2p.disabled = false
	else:
		lbl_assign_status.text = "Each player must control at least 1 survivor (P1=%d, P2=%d)." % [p1_c, p2_c]
		lbl_assign_status.add_theme_color_override("font_color", Color(1.0, 0.42, 0.42, 1.0))
		btn_start_2p.disabled = true


func _on_confirm_2p_assignment() -> void:
	var assign_map: Dictionary = {}
	var survs: Array = GameState.current_state.get("survivors", [])
	for i in range(mini(survs.size(), _survivor_owners.size())):
		assign_map[str(survs[i]["id"])] = _survivor_owners[i]
	var res: Dictionary = PassAndPlay.configure_2p_match(GameState.current_state, assign_map, "Player 1", "Player 2")
	if not res.get("ok", false):
		return
	_active_player_id = "p1"
	_handoff_open = false
	_phase = "PLAYER"
	assign_2p_overlay.visible = false
	SaveManager.save_now(GameState.current_state)
	_sync_2p_ui()
	_refresh_reachable_preview()


func _show_handoff_gate() -> void:
	var pinfo: Dictionary = PassAndPlay.get_player_info(GameState.current_state, _active_player_id)
	var pcol: Color = Color(0.22, 0.74, 0.97, 1.0) if _active_player_id == "p1" else Color(0.96, 0.45, 0.71, 1.0)
	lbl_gate_badge.add_theme_color_override("font_color", pcol)
	lbl_gate_badge.text = "HANDOFF GATE — BOARD & ACTIONS LOCKED"
	lbl_gate_title.text = "PASS DEVICE TO: [%s] %s" % [pinfo["badge"], pinfo["name"]]
	lbl_gate_sub.text = "Map & buttons are locked to prevent accidental taps while passing the iPad.\nUndo boundary: current player's current turn only (no cross-handoff undo)."
	btn_gate_start.text = "TAP TO START [%s] %s TURN" % [pinfo["badge"], str(pinfo["name"]).to_upper()]
	var style := gate_panel.get_theme_stylebox("panel")
	if style is StyleBoxFlat:
		var dup: StyleBoxFlat = style.duplicate()
		dup.border_color = pcol
		gate_panel.add_theme_stylebox_override("panel", dup)
	handoff_overlay.visible = true


func _on_end_turn() -> void:
	if not _is_2p or _handoff_open:
		return
	if _phase == "PLAYER":
		var res: Dictionary = PassAndPlay.end_player_turn(GameState.current_state, GameState.undo_ring)
		_active_player_id = str(GameState.current_state.get("activePlayerId", "p1"))
		_handoff_open = bool(GameState.current_state.get("handoffGateOpen", false))
		_phase = str(GameState.current_state.get("phase", "PLAYER"))
		_ap_left = 3
		GameState.current_state["apLeft"] = _ap_left
		SaveManager.save_now(GameState.current_state)
		_sync_2p_ui()
		_refresh_reachable_preview()
	else:
		PassAndPlay.finish_shared_phases_next_round(GameState.current_state, GameState.undo_ring)
		_active_player_id = str(GameState.current_state.get("activePlayerId", "p1"))
		_handoff_open = bool(GameState.current_state.get("handoffGateOpen", true))
		_phase = str(GameState.current_state.get("phase", "PLAYER"))
		_ap_left = 3
		GameState.current_state["apLeft"] = _ap_left
		SaveManager.save_now(GameState.current_state)
		_sync_2p_ui()
		_refresh_reachable_preview()


func _on_confirm_handoff_start() -> void:
	var res: Dictionary = PassAndPlay.confirm_handoff_start(GameState.current_state)
	if not res.get("ok", false):
		return
	_handoff_open = false
	handoff_overlay.visible = false
	SaveManager.save_now(GameState.current_state)
	_sync_2p_ui()
	_refresh_reachable_preview()


func _refresh_reachable_preview() -> void:
	if board_canvas.graph == null:
		return
	if _is_2p and _phase != "PLAYER":
		_reachable = {}
		_pending_dest = ""
		board_canvas.set_movement_preview({}, "")
		var dec: Dictionary = PassAndPlay.get_player_info(GameState.current_state, str(GameState.current_state.get("sharedDecisionOwner", "p1")))
		lbl_move_info.text = "SHARED PHASE (%s) — Decision Owner: [%s] %s | Survivor controls locked" % [_phase, dec["badge"], dec["name"]]
		btn_confirm_move.disabled = true
		btn_cancel_move.disabled = true
		_update_header_and_footer()
		return

	_reachable = board_canvas.graph.compute_reachable(board_canvas.active_survivor_zone, _ap_left, "SURVIVOR")
	_pending_dest = ""
	board_canvas.set_movement_preview(_reachable, "")
	move_bar.visible = true
	if _is_2p:
		var pinfo: Dictionary = PassAndPlay.get_player_info(GameState.current_state, _active_player_id)
		lbl_move_info.text = "[%s] %s | ACT: %s @ %s | AP %d/3 | Reachable: %d zones" % [
			pinfo["badge"], pinfo["name"], _active_name, board_canvas.active_survivor_zone, _ap_left, _reachable.size()
		]
	else:
		lbl_move_info.text = "ACTIVE: %s @ %s | AP %d/3 | Reachable: %d zones" % [
			_active_name, board_canvas.active_survivor_zone, _ap_left, _reachable.size()
		]
	btn_confirm_move.disabled = true
	btn_cancel_move.disabled = true
	_update_header_and_footer()


func _on_zone_tapped(zone_id: String) -> void:
	if _handoff_open or assign_2p_overlay.visible or _phase != "PLAYER":
		return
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
	if _handoff_open or _phase != "PLAYER":
		return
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
	var chk: Dictionary = PassAndPlay.can_undo(GameState.current_state, GameState.undo_ring)
	if not chk.get("ok", false):
		lbl_move_info.text = "Undo blocked: %s (Current turn only)" % str(chk.get("reason", ""))
		return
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
		if _is_2p:
			var pinfo: Dictionary = PassAndPlay.get_player_info(GameState.current_state, _active_player_id)
			if _phase != "PLAYER":
				var dec: Dictionary = PassAndPlay.get_player_info(GameState.current_state, str(GameState.current_state.get("sharedDecisionOwner", "p1")))
				lbl_preflight.text = "SHARED (%s) | Owner:[%s] %s | %s XP:%d" % [_phase, dec["badge"], dec["name"], lvl, _xp]
			else:
				lbl_preflight.text = "[%s] %s | ACT: %s (AP %d/3) | %s XP:%d | Undo:%d" % [
					pinfo["badge"], pinfo["name"], _active_name, _ap_left, lvl, _xp, GameState.undo_ring.size()
				]
		else:
			lbl_preflight.text = "ACT: %s (AP %d/3) | %s XP:%d | Undo:%d" % [
				_active_name, _ap_left, lvl, _xp, GameState.undo_ring.size()
			]
	_update_footer()


func _update_footer() -> void:
	if lbl_footer == null:
		return
	var win := DisplayServer.window_get_size()
	var vp := get_viewport_rect().size
	var mode_lbl: String = "2P Pass-and-Play (Hands:Public, KidMode:OFF)" if _is_2p else "1P Solo"
	lbl_footer.text = "Data: %s | %s | Viewport %dx%d == Window %dx%d | Atomic Save OK" % [
		DataRegistry.get_data_version(), mode_lbl, int(vp.x), int(vp.y), win.x, win.y
	]


func _handle_cli_args() -> void:
	var out_path := ""
	var zoom_card := ""
	var open_assign := false
	var open_handoff := ""
	var set_active_player := ""
	var split_arg := ""
	var cli_mode := ""
	var shared_phase := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			out_path = arg.substr("--screenshot=".length())
		elif arg.begins_with("--zoom-card="):
			zoom_card = arg.substr("--zoom-card=".length())
		elif arg.begins_with("--mode="):
			cli_mode = arg.substr("--mode=".length())
		elif arg == "--open-assign=1":
			open_assign = true
		elif arg == "--shared-phase=1":
			shared_phase = true
		elif arg.begins_with("--split="):
			split_arg = arg.substr("--split=".length())
		elif arg.begins_with("--open-handoff="):
			open_handoff = arg.substr("--open-handoff=".length())
		elif arg.begins_with("--active-player="):
			set_active_player = arg.substr("--active-player=".length())

	if cli_mode == "2p":
		_is_2p = true
		GameState.current_state["mode"] = "PASS_AND_PLAY"
	elif cli_mode == "1p":
		_is_2p = false
		GameState.current_state["mode"] = "SOLO"

	if not split_arg.is_empty() and _is_2p:
		var parts := split_arg.split(",")
		if parts.size() == 2:
			var p1_n: int = int(parts[0])
			for i in range(_survivor_owners.size()):
				_survivor_owners[i] = "p1" if i < p1_n else "p2"
			var assign_map: Dictionary = {}
			var survs: Array = GameState.current_state.get("survivors", [])
			for i in range(mini(survs.size(), _survivor_owners.size())):
				assign_map[str(survs[i]["id"])] = _survivor_owners[i]
			PassAndPlay.configure_2p_match(GameState.current_state, assign_map, "Player 1", "Player 2")

	if not set_active_player.is_empty() and _is_2p:
		_active_player_id = set_active_player
		GameState.current_state["activePlayerId"] = _active_player_id
		_handoff_open = false
		_phase = "PLAYER"
		GameState.current_state["phase"] = "PLAYER"
		GameState.current_state["handoffGateOpen"] = false
		_sync_2p_ui()
		_refresh_reachable_preview()

	if shared_phase and _is_2p:
		_phase = "SHARED_ZOMBIE"
		_handoff_open = false
		GameState.current_state["phase"] = "SHARED_ZOMBIE"
		GameState.current_state["sharedDecisionOwner"] = "p1"
		GameState.current_state["handoffGateOpen"] = false
		_sync_2p_ui()
		_refresh_reachable_preview()
	elif open_assign and _is_2p:
		_sync_2p_ui()
		_open_assign_overlay()
	elif not open_handoff.is_empty() and _is_2p:
		_active_player_id = open_handoff
		GameState.current_state["activePlayerId"] = _active_player_id
		_handoff_open = true
		GameState.current_state["handoffGateOpen"] = true
		SaveManager.save_now(GameState.current_state)
		_sync_2p_ui()
	else:
		_sync_2p_ui()
		_refresh_reachable_preview()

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
