extends Control
## Tactical Board Controller (Step 8: Bundled CJK Font, Portrait Guard, Unified Card Reveal,
## Card-Art Dashboard & Organize Slots, 3-Step Filtered Attack, Explicit Activate/Status Buttons,
## and Player-Language Zombie/Spawn Translator with zero raw internal codes).

@onready var board_canvas: Control = $BoardCanvas
@onready var safe_margin: MarginContainer = $SafeMargin
@onready var lbl_mission: Label = $SafeMargin/HudVBox/TopPanel/TopBar/LblMission
@onready var lbl_phase: Label = $SafeMargin/HudVBox/TopPanel/TopBar/LblPhase
@onready var btn_menu: Button = $SafeMargin/HudVBox/TopPanel/TopBar/BtnMenu
@onready var btn_zoom_out: Button = $SafeMargin/HudVBox/TopPanel/TopBar/BtnZoomOut
@onready var btn_zoom_in: Button = $SafeMargin/HudVBox/TopPanel/TopBar/BtnZoomIn
@onready var btn_fit: Button = $SafeMargin/HudVBox/TopPanel/TopBar/BtnFit
@onready var btn_assign_2p: Button = $SafeMargin/HudVBox/TopPanel/TopBar/BtnAssign2P
@onready var btn_undo: Button = $SafeMargin/HudVBox/TopPanel/TopBar/BtnUndo
@onready var btn_info: Button = $SafeMargin/HudVBox/TopPanel/TopBar/BtnInfo
@onready var survivor_list: VBoxContainer = $SafeMargin/HudVBox/MidHBox/SurvivorStripPanel/Scroll/SurvivorList
@onready var lbl_feedback: Label = $SafeMargin/HudVBox/FeedbackPanel/FeedbackBar/LblFeedback
@onready var btn_cancel_action: Button = $SafeMargin/HudVBox/FeedbackPanel/FeedbackBar/BtnCancelAction
@onready var btn_confirm_action: Button = $SafeMargin/HudVBox/FeedbackPanel/FeedbackBar/BtnConfirmAction

@onready var btn_move: Button = $SafeMargin/HudVBox/ActionBarPanel/ActionBar/BtnMove
@onready var btn_attack: Button = $SafeMargin/HudVBox/ActionBarPanel/ActionBar/BtnAttack
@onready var btn_search: Button = $SafeMargin/HudVBox/ActionBarPanel/ActionBar/BtnSearch
@onready var btn_noise: Button = $SafeMargin/HudVBox/ActionBarPanel/ActionBar/BtnNoise
@onready var btn_open_door: Button = $SafeMargin/HudVBox/ActionBarPanel/ActionBar/BtnOpenDoor
@onready var btn_organize: Button = $SafeMargin/HudVBox/ActionBarPanel/ActionBar/BtnOrganize
@onready var btn_end: Button = $SafeMargin/HudVBox/ActionBarPanel/ActionBar/BtnEnd

@onready var status_overlay: ColorRect = $StatusOverlay
@onready var lbl_status_title: Label = $StatusOverlay/Panel/VBox/Header/LblTitle
@onready var btn_status_org: Button = $StatusOverlay/Panel/VBox/Header/BtnOpenOrg
@onready var btn_status_close: Button = $StatusOverlay/Panel/VBox/Header/BtnClose
@onready var btn_id_zoom: Button = $StatusOverlay/Panel/VBox/BodyHBox/BtnIdZoom
@onready var tex_id_card: TextureRect = $StatusOverlay/Panel/VBox/BodyHBox/BtnIdZoom/TexIdCard
@onready var lbl_status_stats: Label = $StatusOverlay/Panel/VBox/BodyHBox/RightVBox/LblStats
@onready var slots_grid: GridContainer = $StatusOverlay/Panel/VBox/BodyHBox/RightVBox/SlotsScroll/SlotsGrid
@onready var lbl_status_skills: Label = $StatusOverlay/Panel/VBox/BodyHBox/RightVBox/LblSkills

@onready var organize_overlay: ColorRect = $OrganizeOverlay
@onready var btn_org_close: Button = $OrganizeOverlay/Panel/VBox/Header/BtnClose
@onready var lbl_org_info: Label = $OrganizeOverlay/Panel/VBox/LblInfo
@onready var org_list: VBoxContainer = $OrganizeOverlay/Panel/VBox/Scroll/OrgList

@onready var attack_overlay: ColorRect = $AttackOverlay
@onready var btn_atk_close: Button = $AttackOverlay/Panel/VBox/Header/BtnClose
@onready var lbl_atk_result: Label = $AttackOverlay/Panel/VBox/LblResult
@onready var atk_list: VBoxContainer = $AttackOverlay/Panel/VBox/Scroll/AttackList
@onready var btn_cancel_atk: Button = $AttackOverlay/Panel/VBox/ConfirmRow/BtnCancelAtk
@onready var btn_confirm_atk: Button = $AttackOverlay/Panel/VBox/ConfirmRow/BtnConfirmAtk

@onready var reveal_overlay: ColorRect = $CardRevealOverlay
@onready var lbl_reveal_title: Label = $CardRevealOverlay/Panel/VBox/LblTitle
@onready var lbl_reveal_summary: Label = $CardRevealOverlay/Panel/VBox/LblSummary
@onready var reveal_cards_vbox: VBoxContainer = $CardRevealOverlay/Panel/VBox/Scroll/CardsVBox
@onready var btn_reveal_next: Button = $CardRevealOverlay/Panel/VBox/BtnNext

@onready var info_overlay: ColorRect = $InfoOverlay
@onready var btn_info_close: Button = $InfoOverlay/Panel/VBox/Header/BtnClose
@onready var btn_toggle_zones: Button = $InfoOverlay/Panel/VBox/BtnToggleZones
@onready var lbl_debug: Label = $InfoOverlay/Panel/VBox/LblDebug

@onready var card_zoom_overlay: ColorRect = $CardZoomOverlay
@onready var lbl_zoom_title: Label = $CardZoomOverlay/ZoomPanel/VBox/Header/LblZoomTitle
@onready var btn_close_zoom: Button = $CardZoomOverlay/ZoomPanel/VBox/Header/BtnCloseZoom
@onready var tex_zoom_card: TextureRect = $CardZoomOverlay/ZoomPanel/VBox/TexZoomCard

@onready var assign_2p_overlay: ColorRect = $Assign2POverlay
@onready var assign_rows_vbox: VBoxContainer = $Assign2POverlay/AssignPanel/VBox/Scroll/RowsVBox
@onready var lbl_assign_status: Label = $Assign2POverlay/AssignPanel/VBox/LblAssignStatus
@onready var btn_start_2p: Button = $Assign2POverlay/AssignPanel/VBox/BtnStart2P

@onready var handoff_overlay: ColorRect = $HandoffGateOverlay
@onready var gate_panel: PanelContainer = $HandoffGateOverlay/GatePanel
@onready var lbl_gate_badge: Label = $HandoffGateOverlay/GatePanel/VBox/LblGateBadge
@onready var lbl_gate_title: Label = $HandoffGateOverlay/GatePanel/VBox/LblGateTitle
@onready var lbl_gate_sub: Label = $HandoffGateOverlay/GatePanel/VBox/LblGateSub
@onready var btn_gate_start: Button = $HandoffGateOverlay/GatePanel/VBox/BtnGateStart

@onready var portrait_guard: ColorRect = $PortraitGuardOverlay

var _graph: MovementGraph = null
var _equip_by_id: Dictionary = {}
var _spawn_by_id: Dictionary = {}
var _ui_mode: String = "IDLE" # "IDLE" | "MOVE" | "DOOR" | "CONFIRM_END"
var _reachable: Dictionary = {}
var _pending_dest: String = ""
var _pending_door_edge: int = -1
var _inspecting_surv_idx: int = 0
var _org_first_slot: String = ""
var _debug_zones_on: bool = false
var _fit_toggle: bool = true
var _assign_draft: Array[String] = []
var _reveal_next_action: String = "CLOSE" # "CLOSE" | "RUN_SPAWN" | "NEXT_ROUND" | "CONFIRM_END"

# 3-Step Attack State (never deducts AP until confirmed!)
var _atk_selected_slot: String = ""
var _atk_selected_zone: String = ""


func _ready() -> void:
	_apply_safe_area()
	get_viewport().size_changed.connect(_on_viewport_resized)

	btn_menu.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	btn_zoom_out.pressed.connect(func(): board_canvas.zoom_by(0.82))
	btn_zoom_in.pressed.connect(func(): board_canvas.zoom_by(1.22))
	btn_fit.pressed.connect(_on_toggle_fit)
	btn_assign_2p.pressed.connect(_open_assign_overlay)
	btn_undo.pressed.connect(_on_undo)
	btn_info.pressed.connect(_open_info_overlay)

	btn_move.pressed.connect(_on_btn_move)
	btn_attack.pressed.connect(_on_btn_attack)
	btn_search.pressed.connect(_on_btn_search)
	btn_noise.pressed.connect(_on_btn_noise)
	btn_open_door.pressed.connect(_on_btn_open_door)
	btn_organize.pressed.connect(_on_btn_organize)
	btn_end.pressed.connect(_on_btn_end)

	btn_cancel_action.pressed.connect(_cancel_pending_action)
	btn_confirm_action.pressed.connect(_confirm_pending_action)

	btn_status_close.pressed.connect(_close_all_overlays)
	btn_status_org.pressed.connect(func(): _open_organize_overlay())
	btn_id_zoom.pressed.connect(func(): _open_card_zoom("角色卡 ID Card", tex_id_card.texture))
	btn_org_close.pressed.connect(_close_all_overlays)
	btn_atk_close.pressed.connect(_on_cancel_attack)
	btn_cancel_atk.pressed.connect(_on_cancel_attack)
	btn_confirm_atk.pressed.connect(_on_confirm_attack)
	btn_reveal_next.pressed.connect(_on_reveal_next)
	btn_info_close.pressed.connect(_close_all_overlays)
	btn_toggle_zones.pressed.connect(_on_toggle_debug_zones)
	btn_close_zoom.pressed.connect(func(): card_zoom_overlay.visible = false)
	btn_start_2p.pressed.connect(_on_confirm_2p_assignment)
	btn_gate_start.pressed.connect(_on_confirm_handoff_start)

	board_canvas.zone_tapped.connect(_on_zone_tapped)
	board_canvas.survivor_tapped.connect(_on_board_survivor_tapped)
	board_canvas.survivor_ambiguous_tapped.connect(_on_survivor_ambiguous_tapped)
	board_canvas.door_tapped.connect(_on_door_tapped)

	var pack_id := str(GameState.current_state.get("packId", "fan_bp"))
	var mission_id := str(GameState.current_state.get("missionId", "fan_bp_q1"))
	_init_or_resume_match(pack_id, mission_id)
	_update_portrait_guard()
	_handle_cli_args()


func _on_viewport_resized() -> void:
	_apply_safe_area()
	_update_portrait_guard()


func _update_portrait_guard() -> void:
	var vp := get_viewport_rect().size
	portrait_guard.visible = (vp.y > vp.x + 20.0)


func _apply_safe_area() -> void:
	var safe := DisplayServer.get_display_safe_area()
	var win_size := Vector2(DisplayServer.window_get_size())
	var pad_l := 6
	var pad_r := 6
	var pad_t := 4
	var pad_b := 4
	if win_size.x > 0.0 and win_size.y > 0.0 and safe.size.x > 0 and safe.size.y > 0:
		pad_l = maxi(6, int(safe.position.x) + 4)
		pad_t = maxi(4, int(safe.position.y) + 4)
		pad_r = maxi(6, int(win_size.x - (safe.position.x + safe.size.x)) + 4)
		pad_b = maxi(4, int(win_size.y - (safe.position.y + safe.size.y)) + 4)
	safe_margin.add_theme_constant_override("margin_left", pad_l)
	safe_margin.add_theme_constant_override("margin_right", pad_r)
	safe_margin.add_theme_constant_override("margin_top", pad_t)
	safe_margin.add_theme_constant_override("margin_bottom", pad_b)


func _init_or_resume_match(pack_id: String, mission_id: String) -> void:
	var missions := DataRegistry.get_pack_missions(pack_id)
	var target: Dictionary = {}
	for m in missions:
		if str(m.get("id", "")) == mission_id:
			target = m
			break
	if target.is_empty() and not missions.is_empty():
		target = missions[0]
		mission_id = str(target.get("id", mission_id))

	var tile_zones: Dictionary = {}
	for entry in target.get("tileLayout", []):
		var tc := str(entry.get("tile", ""))
		tile_zones[tc] = DataRegistry.get_tile_zone_data(pack_id, tc)
	_graph = MovementGraph.build_from_mission(target, tile_zones)

	_equip_by_id.clear()
	for e in DataRegistry.get_pack_equipment(pack_id):
		_equip_by_id[str(e.get("id", ""))] = e
	_spawn_by_id.clear()
	var spawn_cards := DataRegistry.get_pack_spawn_cards(pack_id)
	for s in spawn_cards:
		_spawn_by_id[str(s.get("id", ""))] = s

	var desired_mode := str(GameState.current_state.get("mode", "SOLO"))
	var has_valid_core_state: bool = (
		str(GameState.current_state.get("missionId", "")) == mission_id
		and GameState.current_state.has("survivors")
		and (GameState.current_state["survivors"] is Array)
		and not GameState.current_state["survivors"].is_empty()
		and GameState.current_state["survivors"][0].has("slots")
		and GameState.current_state.has("spawnState")
	)

	if has_valid_core_state:
		PassAndPlay.migrate_save_payload(GameState.current_state)
		if GameState.current_state.has("doorStates"):
			_graph.restore_door_states(GameState.current_state["doorStates"])
	else:
		var chars := DataRegistry.get_pack_characters(pack_id)
		var eq_deck: Array = []
		for e in DataRegistry.get_pack_equipment(pack_id):
			var cnt := int(e.get("count_total", 1)) if e.get("count_total", null) != null else 1
			for _ci in range(maxi(1, cnt)):
				eq_deck.append(str(e.get("id", "")))
		var seed_val := int(Time.get_unix_time_from_system()) % 1000000
		if not OS.get_cmdline_user_args().is_empty():
			seed_val = 20261220
		GameState.current_state = MatchEngine.create_new_match(
			pack_id, [pack_id], target, _graph, chars, eq_deck, spawn_cards, seed_val
		)
		GameState.current_state["mode"] = desired_mode
		if desired_mode == "PASS_AND_PLAY":
			var assign_map: Dictionary = {}
			var survs: Array = GameState.current_state["survivors"]
			var half: int = maxi(1, survs.size() / 2)
			for i in range(survs.size()):
				assign_map[str(survs[i]["id"])] = "p1" if i < half else "p2"
			PassAndPlay.configure_2p_match(GameState.current_state, assign_map, "Player 1", "Player 2")
		GameState.undo_ring.clear()
		SaveManager.save_now(GameState.current_state)

	lbl_mission.text = "%s" % str(target.get("name", mission_id))
	board_canvas.load_mission(pack_id, target, _graph)
	board_canvas.bind_match_state(GameState.current_state)
	board_canvas.call_deferred("center_on_active_survivor")

	var gear_parts: Array[String] = []
	for g in GameState.current_state.get("startingEquipmentLog", []):
		gear_parts.append("%s=%s" % [str(g["survivorName"]), _item_display_name(str(g["itemId"]))])
	var sp_rem: int = GameState.current_state["spawnState"]["deck"].size()
	_set_feedback("開局初始裝備：%s｜屍群牌組：%d 張（未抽）" % [", ".join(gear_parts.slice(0, 4)), sp_rem])
	_refresh_all_ui()


func _item_display_name(item_id: String) -> String:
	if item_id.is_empty():
		return "空"
	if _equip_by_id.has(item_id):
		return str(_equip_by_id[item_id].get("name", item_id))
	return item_id.capitalize()


func _item_card_texture(item_id: String) -> Texture2D:
	if item_id.is_empty() or not _equip_by_id.has(item_id):
		return null
	var cp = _equip_by_id[item_id].get("card", null)
	if cp == null:
		return null
	return DataRegistry.load_texture_by_res_path(str(cp))


## Unified Card Slot Thumbnail Component (Step 8 Sections B & G — shared by Status Dashboard & Organize Panel!).
func _build_card_slot_tile(slot_label: String, item_id, on_tap: Callable, is_selected: bool = false) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(126, 126)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st_box := StyleBoxFlat.new()
	st_box.bg_color = Color(0.14, 0.22, 0.34, 0.96) if is_selected else Color(0.09, 0.13, 0.20, 0.95)
	st_box.border_color = Color(0.98, 0.86, 0.25, 1.0) if is_selected else Color(0.28, 0.42, 0.62, 0.9)
	st_box.set_border_width_all(2 if is_selected else 1)
	st_box.set_corner_radius_all(6)
	st_box.set_content_margin_all(5)
	panel.add_theme_stylebox_override("panel", st_box)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	panel.add_child(vbox)

	var lbl_top := Label.new()
	lbl_top.add_theme_font_size_override("font_size", 12)
	lbl_top.add_theme_color_override("font_color", Color(0.72, 0.86, 0.98, 1))
	lbl_top.text = slot_label
	lbl_top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(lbl_top)

	var btn := Button.new()
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(108, 76)
	btn.flat = true
	btn.pressed.connect(on_tap)
	vbox.add_child(btn)

	if item_id == null or str(item_id).is_empty():
		var lbl_empty := Label.new()
		lbl_empty.set_anchors_preset(Control.PRESET_FULL_RECT)
		lbl_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl_empty.add_theme_font_size_override("font_size", 14)
		lbl_empty.add_theme_color_override("font_color", Color(0.48, 0.56, 0.68, 1))
		lbl_empty.text = "空 (Empty)"
		btn.add_child(lbl_empty)
	else:
		var sid := str(item_id)
		var tex := _item_card_texture(sid)
		if tex != null:
			var tr := TextureRect.new()
			tr.set_anchors_preset(Control.PRESET_FULL_RECT)
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.texture = tex
			btn.add_child(tr)
		else:
			var lbl_miss := Label.new()
			lbl_miss.set_anchors_preset(Control.PRESET_FULL_RECT)
			lbl_miss.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl_miss.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			lbl_miss.add_theme_font_size_override("font_size", 12)
			lbl_miss.add_theme_color_override("font_color", Color(1.0, 0.72, 0.25, 1))
			lbl_miss.text = "缺圖 Placeholder"
			btn.add_child(lbl_miss)

	var lbl_name := Label.new()
	lbl_name.add_theme_font_size_override("font_size", 13)
	lbl_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_name.clip_text = true
	lbl_name.text = _item_display_name(str(item_id)) if item_id != null else "—"
	vbox.add_child(lbl_name)

	return panel


func _refresh_all_ui() -> void:
	var st: Dictionary = GameState.current_state
	var is_2p := (str(st.get("mode", "SOLO")) == "PASS_AND_PLAY")
	var phase := str(st.get("phase", "PLAYER"))
	var surv := MatchEngine.get_active_survivor(st)
	var sp_rem: int = st.get("spawnState", {}).get("deck", []).size()
	var sp_dis: int = st.get("spawnState", {}).get("discard", []).size()
	var turn_n: int = int(st.get("turn", 1))

	btn_assign_2p.visible = is_2p

	if is_2p:
		var pinfo := PassAndPlay.get_player_info(st, str(st.get("activePlayerId", "p1")))
		var pcol := Color(0.22, 0.74, 0.97, 1.0) if str(pinfo["id"]) == "p1" else Color(0.96, 0.45, 0.71, 1.0)
		lbl_phase.add_theme_color_override("font_color", pcol)
		if phase == "PLAYER":
			lbl_phase.text = "T%d [%s] %s | %s AP %d/%d | 牌組:%d" % [
				turn_n, pinfo["badge"], pinfo["name"],
				str(surv.get("name", "")), int(surv.get("ap", 0)), int(surv.get("maxAp", 3)), sp_rem
			]
		else:
			lbl_phase.text = "T%d 共用階段 | 牌組:%d (棄:%d)" % [turn_n, sp_rem, sp_dis]
	else:
		lbl_phase.add_theme_color_override("font_color", Color(0.98, 0.86, 0.28, 1.0))
		if phase == "PLAYER":
			lbl_phase.text = "T%d %s AP %d/%d | %s XP:%d | 牌組:%d" % [
				turn_n, str(surv.get("name", "")), int(surv.get("ap", 0)), int(surv.get("maxAp", 3)),
				MatchEngine.get_team_danger_level(st), int(surv.get("xp", 0)), sp_rem
			]
		else:
			var p_lbl := "喪屍階段" if phase == "ZOMBIE_PHASE" else "生成階段"
			lbl_phase.text = "T%d %s | 牌組:%d (棄:%d)" % [turn_n, p_lbl, sp_rem, sp_dis]

	_rebuild_survivor_strip()
	_refresh_action_bar_visuals()
	board_canvas.bind_match_state(st)

	if is_2p and bool(st.get("handoffGateOpen", false)):
		_show_handoff_gate()
	else:
		handoff_overlay.visible = false


## Explicit TWO-BUTTON Survivor Strip (Step 8 Section E: separate 啟動 & 狀態 buttons!).
func _rebuild_survivor_strip() -> void:
	for ch in survivor_list.get_children():
		ch.queue_free()
	var st: Dictionary = GameState.current_state
	var survs: Array = st.get("survivors", [])
	var act_idx: int = int(st.get("activeSurvivorIndex", 0))
	var is_2p := (str(st.get("mode", "SOLO")) == "PASS_AND_PLAY")

	for i in range(survs.size()):
		var s: Dictionary = survs[i]
		var is_act := (i == act_idx)
		var is_done := bool(s.get("actedDone", false))
		var is_dead := bool(s.get("eliminated", false))
		var hp_cur := maxi(0, int(s.get("maxHp", 3)) - int(s.get("wounds", 0)))

		var card := PanelContainer.new()
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.14, 0.19, 0.28, 0.96) if is_act else Color(0.08, 0.11, 0.17, 0.92)
		box.border_color = Color(0.98, 0.86, 0.25, 1.0) if is_act else Color(0.24, 0.34, 0.48, 0.8)
		box.set_border_width_all(2 if is_act else 1)
		box.set_corner_radius_all(6)
		box.set_content_margin_all(5)
		card.add_theme_stylebox_override("panel", box)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 3)
		card.add_child(vb)

		var prefix := ""
		if is_2p:
			prefix = "[P1] " if str(s.get("ownerPlayerId", "p1")) == "p1" else "[P2] "
		var lbl := Label.new()
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.text = "%s%s  AP %d/%d" % [prefix, str(s.get("name", "")).left(7), int(s.get("ap", 0)), int(s.get("maxAp", 3))]
		if is_act:
			lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.30, 1))
		elif is_done or is_dead:
			lbl.add_theme_color_override("font_color", Color(0.55, 0.60, 0.68, 1))
		vb.add_child(lbl)

		var btn_row := HBoxContainer.new()
		btn_row.add_theme_constant_override("separation", 4)
		vb.add_child(btn_row)

		var btn_activate := Button.new()
		btn_activate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn_activate.custom_minimum_size = Vector2(62, 32)
		btn_activate.add_theme_font_size_override("font_size", 13)
		btn_activate.text = "淘汰" if is_dead else ("已完成" if is_done else ("行動中" if is_act else "啟動"))
		btn_activate.disabled = (is_dead or is_done or is_act)
		btn_activate.pressed.connect(_on_activate_survivor.bind(i))
		btn_row.add_child(btn_activate)

		var btn_status := Button.new()
		btn_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn_status.custom_minimum_size = Vector2(58, 32)
		btn_status.add_theme_font_size_override("font_size", 13)
		btn_status.text = "狀態"
		btn_status.pressed.connect(_open_status_overlay.bind(i))
		btn_row.add_child(btn_status)

		survivor_list.add_child(card)


func _refresh_action_bar_visuals() -> void:
	var st: Dictionary = GameState.current_state
	var phase := str(st.get("phase", "PLAYER"))
	var surv := MatchEngine.get_active_survivor(st)
	var ap := int(surv.get("ap", 0))
	var in_player := (phase == "PLAYER") and (not bool(st.get("handoffGateOpen", false)))
	var adj_doors := _graph.get_adjacent_closed_doors(str(surv.get("zoneId", ""))) if _graph != null else []

	btn_move.modulate = Color.WHITE if (in_player and ap >= 1) else Color(0.55, 0.58, 0.64, 0.85)
	btn_attack.modulate = Color.WHITE if (in_player and ap >= 1) else Color(0.55, 0.58, 0.64, 0.85)
	btn_search.modulate = Color.WHITE if (in_player and ap >= 1 and not bool(surv.get("searchedThisTurn", false))) else Color(0.55, 0.58, 0.64, 0.85)
	btn_noise.modulate = Color.WHITE if (in_player and ap >= 1) else Color(0.55, 0.58, 0.64, 0.85)
	btn_open_door.modulate = Color.WHITE if (in_player and ap >= 1 and not adj_doors.is_empty()) else Color(0.55, 0.58, 0.64, 0.85)
	btn_organize.modulate = Color.WHITE if in_player else Color(0.55, 0.58, 0.64, 0.85)
	btn_end.modulate = Color.WHITE if in_player else Color(0.55, 0.58, 0.64, 0.85)


func _set_feedback(msg: String, show_confirm: bool = false, confirm_text: String = "確認") -> void:
	lbl_feedback.text = msg
	btn_confirm_action.visible = show_confirm
	btn_cancel_action.visible = show_confirm
	if show_confirm:
		btn_confirm_action.text = confirm_text


func _close_all_overlays() -> void:
	status_overlay.visible = false
	organize_overlay.visible = false
	attack_overlay.visible = false
	reveal_overlay.visible = false
	info_overlay.visible = false
	card_zoom_overlay.visible = false
	assign_2p_overlay.visible = false
	board_canvas.set_attack_target_zones([])


func _on_toggle_fit() -> void:
	_fit_toggle = not _fit_toggle
	board_canvas.reset_camera_fit(_fit_toggle)
	btn_fit.text = "全圖" if _fit_toggle else "特寫"


func _on_activate_survivor(idx: int) -> void:
	var st: Dictionary = GameState.current_state
	if bool(st.get("handoffGateOpen", false)):
		return
	_cancel_pending_action()
	var sel := MatchEngine.select_active_survivor(st, idx)
	if sel["ok"]:
		var s: Dictionary = st["survivors"][idx]
		SaveManager.save_now(st)
		_set_feedback("輪到 %s 行動（剩餘 AP %d/%d）" % [str(s["name"]), int(s["ap"]), int(s["maxAp"])])
		board_canvas.center_on_active_survivor()
		_refresh_all_ui()
	else:
		_set_feedback(str(sel.get("message", "無法切換角色")))


func _on_board_survivor_tapped(idx: int) -> void:
	_open_status_overlay(idx)


func _on_survivor_ambiguous_tapped(indices: Array) -> void:
	# Overlap disambiguation picker (Step 8 Section D.3 — never guesses!)
	_close_all_overlays()
	_reveal_next_action = "CLOSE"
	lbl_reveal_title.text = "請選擇要查看的角色"
	lbl_reveal_summary.text = "該位置有多位倖存者重疊，請選擇其中一位查看狀態或切換啟動："
	for ch in reveal_cards_vbox.get_children():
		ch.queue_free()
	var st: Dictionary = GameState.current_state
	for raw_i in indices:
		var idx: int = int(raw_i)
		var s: Dictionary = st["survivors"][idx]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var b_st := Button.new()
		b_st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_st.custom_minimum_size = Vector2(0, 44)
		b_st.add_theme_font_size_override("font_size", 16)
		b_st.text = "睇 %s 狀態（AP %d/%d）" % [str(s["name"]), int(s["ap"]), int(s["maxAp"])]
		b_st.pressed.connect(func(): _open_status_overlay(idx))
		row.add_child(b_st)
		var b_act := Button.new()
		b_act.custom_minimum_size = Vector2(120, 44)
		b_act.add_theme_font_size_override("font_size", 15)
		b_act.text = "切換啟動"
		b_act.disabled = bool(s.get("actedDone", false))
		b_act.pressed.connect(func():
			_close_all_overlays()
			_on_activate_survivor(idx)
		)
		row.add_child(b_act)
		reveal_cards_vbox.add_child(row)
	btn_reveal_next.text = "取消"
	reveal_overlay.visible = true


func _on_btn_move() -> void:
	var st: Dictionary = GameState.current_state
	var surv := MatchEngine.get_active_survivor(st)
	if str(st.get("phase", "PLAYER")) != "PLAYER":
		_set_feedback("現在唔係玩家階段，無法移動。")
		return
	var ap := int(surv.get("ap", 0))
	if ap <= 0:
		_set_feedback("%s 已無剩餘 AP（0/%d），請㩒「結束」。" % [str(surv["name"]), int(surv["maxAp"])])
		return
	_close_all_overlays()
	_ui_mode = "MOVE"
	_pending_dest = ""
	var z_counts := MatchEngine.get_zombie_counts_by_zone(st)
	_reachable = _graph.compute_reachable(str(surv["zoneId"]), ap, "SURVIVOR", z_counts)
	board_canvas.set_door_highlights([])
	board_canvas.set_movement_preview(_reachable, "")
	var z_here := int(z_counts.get(str(surv["zoneId"]), 0))
	var extra_note := "（同格有 %d 隻喪屍，離格額外 +%d AP）" % [z_here, z_here] if z_here > 0 else ""
	_set_feedback("移動 %s（剩餘 AP %d/%d）%s：請點選綠色可達格" % [str(surv["name"]), ap, int(surv["maxAp"]), extra_note])


func _on_zone_tapped(zone_id: String) -> void:
	if _ui_mode != "MOVE":
		return
	if not _reachable.has(zone_id):
		_set_feedback("該格不在目前 AP 可達範圍內（或被牆／關門阻擋）。")
		return
	_pending_dest = zone_id
	var info: Dictionary = _reachable[zone_id]
	var cost: int = int(info["apCost"])
	board_canvas.set_movement_preview(_reachable, _pending_dest)
	var surv := MatchEngine.get_active_survivor(GameState.current_state)
	_set_feedback("預覽移動 %s（扣 %d AP）" % [str(surv["name"]), cost], true, "確認移動 (扣 %d AP)" % cost)


func _on_btn_open_door() -> void:
	var st: Dictionary = GameState.current_state
	var surv := MatchEngine.get_active_survivor(st)
	if str(st.get("phase", "PLAYER")) != "PLAYER":
		_set_feedback("現在唔係玩家階段，無法開門。")
		return
	if int(surv.get("ap", 0)) < 1:
		_set_feedback("開門需要 1 AP（%s 剩餘 0 AP）。" % str(surv["name"]))
		return
	var adj_doors := _graph.get_adjacent_closed_doors(str(surv["zoneId"]))
	if adj_doors.is_empty():
		_set_feedback("附近冇未開嘅門（請先移到橙色「門」標記隔籬）。")
		return
	_close_all_overlays()
	_ui_mode = "DOOR"
	board_canvas.set_movement_preview({}, "")
	board_canvas.set_door_highlights(adj_doors)
	if adj_doors.size() == 1:
		_pending_door_edge = int(adj_doors[0]["edgeIdx"])
		_set_feedback("準備開啟相鄰門（扣 1 AP，首次開建築會逐間房抽屍群卡）", true, "確認開門 (扣 1 AP)")
	else:
		_pending_door_edge = -1
		_set_feedback("請點選地圖上黃色高亮嘅門開啟（共 %d 道）" % adj_doors.size())


func _on_door_tapped(edge_idx: int) -> void:
	if _ui_mode != "DOOR":
		return
	_pending_door_edge = edge_idx
	_set_feedback("準備開啟所選門（扣 1 AP，首次開建築會逐間房抽屍群卡）", true, "確認開門 (扣 1 AP)")


## Unified Search Card Reveal (Step 8 Section G.1 — shows big card art + destination slot!).
func _on_btn_search() -> void:
	var st: Dictionary = GameState.current_state
	if str(st.get("phase", "PLAYER")) != "PLAYER":
		_set_feedback("現在唔係玩家階段，無法搜索。")
		return
	_cancel_pending_action()
	var res := MatchEngine.action_search(st, _graph, _equip_by_id, GameState.undo_ring)
	if not res["ok"]:
		_set_feedback("無法搜索：%s" % str(res.get("message", res.get("reason", ""))))
		return
	SaveManager.save_now(st)
	_refresh_all_ui()
	var surv := MatchEngine.get_active_survivor(st)
	var cid := str(res.get("cardId", ""))
	if bool(res.get("ambush", false)):
		_show_card_reveal(
			"搜索伏擊：Aaahh!!",
			UiFeedback.translate_spawn_event({"type": "AAAHH_AMBUSH"}),
			[{"title": "Aaahh!!（伏擊）", "subtitle": "立即生成 1 隻行屍 Walker", "tex": null}],
			"知道了",
			"CLOSE"
		)
	else:
		var cname := _item_display_name(cid)
		var slot_txt := str(res.get("placedSlot", "背包")).to_upper()
		_show_card_reveal(
			"搜索獲得裝備：%s" % cname,
			"%s 成功搜索到「%s」，已自動放入【%s】槽位！（扣 1 AP，剩餘 %d AP）" % [str(surv["name"]), cname, slot_txt, int(surv["ap"])],
			[{"title": cname, "subtitle": "放入槽位：%s" % slot_txt, "tex": _item_card_texture(cid)}],
			"收好裝備／繼續",
			"CLOSE"
		)


func _on_btn_noise() -> void:
	var st: Dictionary = GameState.current_state
	if str(st.get("phase", "PLAYER")) != "PLAYER":
		_set_feedback("現在唔係玩家階段，無法製造噪音。")
		return
	_cancel_pending_action()
	var res := MatchEngine.action_make_noise(st, GameState.undo_ring)
	if not res["ok"]:
		_set_feedback("無法製造噪音：%s" % str(res.get("message", res.get("reason", ""))))
		return
	SaveManager.save_now(st)
	_refresh_all_ui()
	_set_feedback("製造噪音成功：當前格噪音總數 = %d（剩餘 AP %d）" % [int(res["totalNoise"]), int(res["apLeft"])])


func _on_btn_attack() -> void:
	var st: Dictionary = GameState.current_state
	if str(st.get("phase", "PLAYER")) != "PLAYER":
		_set_feedback("現在唔係玩家階段，無法攻擊。")
		return
	_cancel_pending_action()
	_open_attack_overlay()


func _on_btn_organize() -> void:
	var st: Dictionary = GameState.current_state
	if str(st.get("phase", "PLAYER")) != "PLAYER":
		_set_feedback("現在唔係玩家階段，無法整理裝備。")
		return
	_cancel_pending_action()
	_open_organize_overlay()


## Big End-Turn Confirmation Panel showing remaining AP and WHO IS NEXT (Step 8 Section E.2!).
func _on_btn_end() -> void:
	var st: Dictionary = GameState.current_state
	if str(st.get("phase", "PLAYER")) != "PLAYER":
		_set_feedback("現在唔係玩家階段。")
		return
	var surv := MatchEngine.get_active_survivor(st)
	var ap := int(surv.get("ap", 0))
	var next_name := _peek_next_survivor_name()
	var next_msg := "結束後將自動輪到【%s】行動。" % next_name if not next_name.is_empty() else "結束後所有角色完成行動，將進入【喪屍階段】！"
	if ap > 0:
		_show_card_reveal(
			"確認結束 %s 回合？" % str(surv["name"]),
			"%s 仲有 %d AP 未用完！%s" % [str(surv["name"]), ap, next_msg],
			[],
			"確認結束 %s 回合" % str(surv["name"]),
			"CONFIRM_END"
		)
	else:
		_execute_end_survivor_turn()


func _peek_next_survivor_name() -> String:
	var st: Dictionary = GameState.current_state
	var act_idx := int(st.get("activeSurvivorIndex", 0))
	var survs: Array = st.get("survivors", [])
	var is_2p := (str(st.get("mode", "SOLO")) == "PASS_AND_PLAY")
	var cur_pid := str(st.get("activePlayerId", "p1"))
	for i in range(survs.size()):
		if i == act_idx:
			continue
		var s: Dictionary = survs[i]
		if bool(s.get("eliminated", false)) or bool(s.get("actedDone", false)):
			continue
		if (not is_2p) or str(s.get("ownerPlayerId", "p1")) == cur_pid:
			return str(s["name"])
	return ""


func _confirm_pending_action() -> void:
	var st: Dictionary = GameState.current_state
	if _ui_mode == "MOVE" and not _pending_dest.is_empty():
		var res := MatchEngine.action_move(st, _graph, _pending_dest, GameState.undo_ring)
		_cancel_pending_action()
		if res["ok"]:
			SaveManager.save_now(st)
			_set_feedback("移動完成（扣 %d AP，剩餘 %d AP）" % [int(res["apCost"]), int(res["apLeft"])])
			_refresh_all_ui()
		else:
			_set_feedback(str(res.get("message", "移動失敗")))
	elif _ui_mode == "DOOR" and _pending_door_edge != -1:
		var res := MatchEngine.action_open_door(st, _graph, _pending_door_edge, _spawn_by_id, _equip_by_id, GameState.undo_ring)
		_cancel_pending_action()
		if not res["ok"]:
			_set_feedback("無法開門：%s" % str(res.get("message", res.get("reason", ""))))
			return
		SaveManager.save_now(st)
		_refresh_all_ui()
		var sp_evs: Array = res.get("spawnEvents", [])
		var rooms: Array = res.get("spawnRooms", [])
		if not sp_evs.is_empty():
			var cards_payload: Array[Dictionary] = []
			for i in range(sp_evs.size()):
				var ev: Dictionary = sp_evs[i]
				var cid := str(ev.get("cardId", ""))
				var sc: Dictionary = _spawn_by_id.get(cid, {})
				var tex: Texture2D = DataRegistry.load_texture_by_res_path(sc.get("image", null))
				cards_payload.append({
					"title": "第 %d 間房（抽卡 #%d）" % [i + 1, i + 1],
					"subtitle": UiFeedback.translate_spawn_event(ev, "房間 %d" % (i + 1)),
					"tex": tex,
				})
			_show_card_reveal(
				"開門觸發建築生怪",
				"今次開咗 %d 間房，共抽咗 %d 張屍群卡！（牌組剩餘 %d 張）" % [rooms.size(), sp_evs.size(), st["spawnState"]["deck"].size()],
				cards_payload,
				"知道了／繼續玩家階段",
				"CLOSE"
			)
		else:
			_set_feedback(str(res.get("message", "開門完成（此建築先前已開過，不會重複生怪）")))


func _cancel_pending_action() -> void:
	_ui_mode = "IDLE"
	_pending_dest = ""
	_pending_door_edge = -1
	_reachable.clear()
	board_canvas.set_movement_preview({}, "")
	board_canvas.set_door_highlights([])
	btn_confirm_action.visible = false
	btn_cancel_action.visible = false


func _execute_end_survivor_turn() -> void:
	var st: Dictionary = GameState.current_state
	MatchEngine.action_end_survivor_turn(st, GameState.undo_ring)
	SaveManager.save_now(st)
	_refresh_all_ui()
	var phase := str(st.get("phase", "PLAYER"))
	if phase == "ZOMBIE_PHASE" or phase == "SHARED_ZOMBIE":
		_run_and_show_zombie_phase()
	elif not bool(st.get("handoffGateOpen", false)):
		var nxt := MatchEngine.get_active_survivor(st)
		_set_feedback("輪到【%s】行動（AP %d/%d）" % [str(nxt.get("name", "")), int(nxt.get("ap", 0)), int(nxt.get("maxAp", 3))])
		board_canvas.center_on_active_survivor()


## Zombie Phase Summary-First Scrollable Panel (Step 8 Section G.3-G.4 — 100% Player Language, ZERO truncation!).
func _run_and_show_zombie_phase() -> void:
	var st: Dictionary = GameState.current_state
	var zres := MatchEngine.execute_zombie_phase(st, _graph)
	SaveManager.save_now(st)
	_refresh_all_ui()
	var sum := UiFeedback.summarize_zombie_phase(zres.get("events", []))
	_show_card_reveal(
		"喪屍階段 Zombie Phase",
		str(sum["summary"]),
		[],
		"進入屍群生成階段",
		"RUN_SPAWN",
		sum["lines"]
	)


## Spawn Phase Multi-Card Reveal (Step 8 Section F.4 & G.1 — shows ALL spawn points & card images!).
func _run_and_show_spawn_phase() -> void:
	var st: Dictionary = GameState.current_state
	var sres := MatchEngine.execute_spawn_phase(st, _graph, _spawn_by_id)
	SaveManager.save_now(st)
	_refresh_all_ui()
	var sp_rem: int = st["spawnState"]["deck"].size()
	var sp_dis: int = st["spawnState"]["discard"].size()
	var evs: Array = sres.get("events", [])
	var cards_payload: Array[Dictionary] = []
	for i in range(evs.size()):
		var ev: Dictionary = evs[i]
		var cid := str(ev.get("cardId", ""))
		var sc: Dictionary = _spawn_by_id.get(cid, {})
		var tex: Texture2D = DataRegistry.load_texture_by_res_path(sc.get("image", null))
		cards_payload.append({
			"title": "重生點 #%d" % (i + 1),
			"subtitle": UiFeedback.translate_spawn_event(ev, "重生點 #%d" % (i + 1)),
			"tex": tex,
		})
	_show_card_reveal(
		"屍群生成階段 Spawn Phase",
		"今次共於 %d 個重生點抽咗 %d 張卡（牌組剩餘 %d 張｜棄牌堆 %d 張）" % [st.get("spawnZones", []).size(), evs.size(), sp_rem, sp_dis],
		cards_payload,
		"進入下一回合",
		"NEXT_ROUND"
	)


## Unified Card Reveal & Phase Summary Component (supports 1 card, multi-card grid, or full scrollable text list!).
func _show_card_reveal(
	title: String,
	summary_txt: String,
	cards: Array,
	btn_txt: String,
	next_action: String,
	text_lines: Array = []
) -> void:
	_close_all_overlays()
	_reveal_next_action = next_action
	lbl_reveal_title.text = title
	lbl_reveal_summary.text = summary_txt
	btn_reveal_next.text = btn_txt

	for ch in reveal_cards_vbox.get_children():
		ch.queue_free()

	if not cards.is_empty():
		var grid := GridContainer.new()
		grid.columns = mini(cards.size(), 3)
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)
		for c in cards:
			var card_p := PanelContainer.new()
			card_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var vb := VBoxContainer.new()
			vb.add_theme_constant_override("separation", 4)
			card_p.add_child(vb)

			var lt := Label.new()
			lt.add_theme_font_size_override("font_size", 15)
			lt.add_theme_color_override("font_color", Color(0.98, 0.88, 0.35, 1))
			lt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lt.text = str(c.get("title", ""))
			vb.add_child(lt)

			var tex: Texture2D = c.get("tex", null)
			if tex != null:
				var tr := TextureRect.new()
				tr.custom_minimum_size = Vector2(140, 155)
				tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				tr.texture = tex
				vb.add_child(tr)
			else:
				var lm := Label.new()
				lm.custom_minimum_size = Vector2(140, 80)
				lm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				lm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				lm.add_theme_color_override("font_color", Color(1.0, 0.72, 0.25, 1))
				lm.text = "缺圖 Placeholder"
				vb.add_child(lm)

			var ls := Label.new()
			ls.add_theme_font_size_override("font_size", 14)
			ls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			ls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ls.text = str(c.get("subtitle", ""))
			vb.add_child(ls)
			grid.add_child(card_p)
		reveal_cards_vbox.add_child(grid)

	for ln in text_lines:
		var lbl := Label.new()
		lbl.add_theme_font_size_override("font_size", 15)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.text = str(ln)
		reveal_cards_vbox.add_child(lbl)

	reveal_overlay.visible = true


func _on_reveal_next() -> void:
	var act := _reveal_next_action
	reveal_overlay.visible = false
	if act == "CONFIRM_END":
		_execute_end_survivor_turn()
	elif act == "RUN_SPAWN":
		_run_and_show_spawn_phase()
	elif act == "NEXT_ROUND":
		var st: Dictionary = GameState.current_state
		MatchEngine.advance_next_round(st, GameState.undo_ring)
		SaveManager.save_now(st)
		_refresh_all_ui()
		var nxt := MatchEngine.get_active_survivor(st)
		_set_feedback("第 %d 回合開始！所有倖存者 AP 已重置，輪到【%s】行動。" % [int(st["turn"]), str(nxt.get("name", ""))])


func _on_undo() -> void:
	var st: Dictionary = GameState.current_state
	var chk := PassAndPlay.can_undo(st, GameState.undo_ring)
	if not chk["ok"]:
		_set_feedback("無法撤銷（僅限當前玩家今個回合，唔支援跨交接撤銷）。")
		return
	var res := MatchEngine.pop_undo(GameState.undo_ring, _graph)
	if not res["ok"]:
		return
	GameState.current_state = res["state"]
	SaveManager.save_now(GameState.current_state)
	_cancel_pending_action()
	_refresh_all_ui()
	_set_feedback("已撤銷上一步（門狀態、位置與 AP 已同步回復）。")


## Full-Sheet Status Dashboard with Real Card Thumbnails in Every Slot (Step 8 Section B!).
func _open_status_overlay(surv_idx: int) -> void:
	_close_all_overlays()
	_inspecting_surv_idx = surv_idx
	var st: Dictionary = GameState.current_state
	var s: Dictionary = st["survivors"][surv_idx]
	var is_2p := (str(st.get("mode", "SOLO")) == "PASS_AND_PLAY")
	var own_tag := ""
	if is_2p:
		var pinfo := PassAndPlay.get_player_info(st, str(s.get("ownerPlayerId", "p1")))
		own_tag = " [%s %s]" % [pinfo["badge"], pinfo["name"]]
	lbl_status_title.text = "角色狀態：%s%s" % [str(s["name"]), own_tag]
	var hp_cur := maxi(0, int(s.get("maxHp", 3)) - int(s.get("wounds", 0)))
	lbl_status_stats.text = "AP: %d/%d  ｜  生命: %d/%d  ｜  經驗: %d (%s)" % [
		int(s["ap"]), int(s["maxAp"]), hp_cur, int(s["maxHp"]), int(s["xp"]), str(s["dangerLevel"])
	]
	tex_id_card.texture = DataRegistry.load_texture_by_res_path(s.get("idCard", null))

	for ch in slots_grid.get_children():
		ch.queue_free()
	var is_classic := str(st.get("packId", "")).begins_with("cls_")
	var slot_defs: Array = [["HAND 1", "hand1"], ["HAND 2", "hand2"]]
	if not is_classic:
		slot_defs.append(["BODY", "body"])
	var bag: Array = s["slots"]["bag"]
	for bi in range(bag.size()):
		slot_defs.append(["BAG %d" % (bi + 1), "bag_%d" % bi])

	for sd in slot_defs:
		var iid = MatchEngine._get_slot(s["slots"], str(sd[1]))
		var tile := _build_card_slot_tile(str(sd[0]), iid, func():
			if iid != null:
				_open_card_zoom(_item_display_name(str(iid)), _item_card_texture(str(iid)))
		)
		slots_grid.add_child(tile)

	var sk_lines: Array[String] = []
	for sk in s.get("skills", []):
		var status_s := "已解鎖" if bool(sk.get("unlocked", false)) else "未解鎖"
		var impl_s := "" if bool(sk.get("implemented", false)) else "（未實作）"
		sk_lines.append("%s（%s - %s）%s" % [str(sk["name"]), str(sk["level"]), status_s, impl_s])
	lbl_status_skills.text = "技能：" + ("、".join(sk_lines) if not sk_lines.is_empty() else "無")
	status_overlay.visible = true


## Organize & Trade Overlay with Real Card Art in Every Slot (Step 8 Section B.3!).
func _open_organize_overlay() -> void:
	_close_all_overlays()
	_org_first_slot = ""
	_rebuild_organize_ui()
	organize_overlay.visible = true


func _rebuild_organize_ui() -> void:
	var st: Dictionary = GameState.current_state
	var act_idx := int(st.get("activeSurvivorIndex", 0))
	var s: Dictionary = st["survivors"][act_idx]
	if _org_first_slot.is_empty():
		lbl_org_info.text = "0 AP 檢視中（%s 剩餘 %d AP）— 點選兩個槽位交換（確認扣 1 AP），或與同格隊友交易（扣 1 AP）。" % [str(s["name"]), int(s["ap"])]
	for ch in org_list.get_children():
		ch.queue_free()

	var is_classic := str(st.get("packId", "")).begins_with("cls_")
	var keys := ["hand1", "hand2", "bag_0", "bag_1", "bag_2"]
	if not is_classic:
		keys = ["hand1", "hand2", "body", "bag_0", "bag_1", "bag_2", "bag_3", "bag_4"]

	var slots_g := GridContainer.new()
	slots_g.columns = 4
	slots_g.add_theme_constant_override("h_separation", 8)
	slots_g.add_theme_constant_override("v_separation", 8)
	for k in keys:
		var iid = MatchEngine._get_slot(s["slots"], k)
		var tile := _build_card_slot_tile(k.to_upper(), iid, _on_org_slot_tapped.bind(k), _org_first_slot == k)
		slots_g.add_child(tile)
	org_list.add_child(slots_g)

	var mates_grid := GridContainer.new()
	mates_grid.columns = 3
	mates_grid.add_theme_constant_override("h_separation", 8)
	mates_grid.add_theme_constant_override("v_separation", 6)
	var survs: Array = st["survivors"]
	for i in range(survs.size()):
		if i == act_idx or bool(survs[i].get("eliminated", false)):
			continue
		if str(survs[i]["zoneId"]) == str(s["zoneId"]):
			var tbtn := Button.new()
			tbtn.custom_minimum_size = Vector2(180, 44)
			tbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tbtn.add_theme_font_size_override("font_size", 14)
			var td := PassAndPlay.describe_trade_confirmation(st, act_idx, i, _item_display_name(str(s["slots"]["hand1"])))
			tbtn.text = "俾 Hand1 予 %s (扣 1 AP)" % str(survs[i]["name"])
			tbtn.pressed.connect(_on_trade_hand1.bind(i, str(td.get("prompt", ""))))
			mates_grid.add_child(tbtn)
	if mates_grid.get_child_count() > 0:
		org_list.add_child(mates_grid)


func _on_org_slot_tapped(slot_k: String) -> void:
	if _org_first_slot.is_empty():
		_org_first_slot = slot_k
		lbl_org_info.text = "已選【%s】— 再點選第二個槽位完成交換（扣 1 AP）" % slot_k.to_upper()
		_rebuild_organize_ui()
		return
	if _org_first_slot == slot_k:
		_org_first_slot = ""
		_rebuild_organize_ui()
		return
	var st: Dictionary = GameState.current_state
	var s := MatchEngine.get_active_survivor(st)
	MatchEngine.push_undo(GameState.undo_ring, st)
	var res := MatchEngine.action_swap_slots(s, _org_first_slot, slot_k, _equip_by_id, true)
	if not res["ok"]:
		MatchEngine.pop_undo(GameState.undo_ring, _graph)
		lbl_org_info.text = "無法交換：%s" % str(res.get("message", res.get("reason", "")))
		_org_first_slot = ""
		_rebuild_organize_ui()
		return
	_org_first_slot = ""
	SaveManager.save_now(st)
	_refresh_all_ui()
	_rebuild_organize_ui()
	lbl_org_info.text = "交換成功！扣 1 AP（剩餘 %d AP）" % int(s["ap"])


func _on_trade_hand1(receiver_idx: int, prompt: String) -> void:
	var st: Dictionary = GameState.current_state
	var act_idx := int(st.get("activeSurvivorIndex", 0))
	var res := MatchEngine.action_trade(st, act_idx, receiver_idx, "hand1", "", GameState.undo_ring)
	if not res["ok"]:
		lbl_org_info.text = "無法交易：%s" % str(res.get("message", res.get("reason", "")))
		return
	SaveManager.save_now(st)
	_refresh_all_ui()
	_rebuild_organize_ui()
	lbl_org_info.text = "交易完成：%s" % prompt


## 3-Step Attack Overlay (Step 8 Section C: 1. Pick Weapon -> 2. Filtered Legal Targets -> 3. Confirm!).
func _open_attack_overlay() -> void:
	_close_all_overlays()
	_atk_selected_slot = ""
	_atk_selected_zone = ""
	btn_confirm_atk.disabled = true
	_rebuild_attack_ui()
	attack_overlay.visible = true


func _get_legal_attack_targets(weapon: Dictionary, from_zone: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var val := CombatResolver.validate_weapon(weapon)
	if not val["ok"]:
		return out
	var rmin := int(weapon["range_min"])
	var rmax := int(weapon["range_max"])
	var sp := ZombieAI.shortest_paths_from(_graph, from_zone, "SURVIVOR")
	var st: Dictionary = GameState.current_state
	var z_by_zone: Dictionary = {}
	for z in st.get("zombies", []):
		if not bool(z.get("dead", false)):
			var zid := str(z["zoneId"])
			if not z_by_zone.has(zid):
				z_by_zone[zid] = []
			z_by_zone[zid].append(str(z["type"]))

	for zid in z_by_zone:
		var dist := 0 if str(zid) == from_zone else int(sp["dist"].get(zid, 999))
		if dist < rmin or dist > rmax:
			continue
		if dist > 0 and not ZombieAI.has_los(_graph, from_zone, str(zid)):
			continue
		var allies := 0
		var active_id := str(MatchEngine.get_active_survivor(st).get("id", ""))
		for s in st.get("survivors", []):
			if not bool(s.get("eliminated", false)) and str(s["zoneId"]) == str(zid) and str(s["id"]) != active_id:
				allies += 1
		out.append({
			"zoneId": str(zid),
			"dist": dist,
			"zombieCount": z_by_zone[zid].size(),
			"alliesInZone": allies,
		})
	return out


func _rebuild_attack_ui() -> void:
	for ch in atk_list.get_children():
		ch.queue_free()
	var st: Dictionary = GameState.current_state
	var s := MatchEngine.get_active_survivor(st)
	var from_z := str(s["zoneId"])

	# Step 1: Weapon selector row (with card art + stats)
	var lbl_s1 := Label.new()
	lbl_s1.add_theme_font_size_override("font_size", 15)
	lbl_s1.text = "步驟 1：選擇手牌武器（%s 剩餘 %d AP）" % [str(s["name"]), int(s["ap"])]
	atk_list.add_child(lbl_s1)

	var wep_row := HBoxContainer.new()
	wep_row.add_theme_constant_override("separation", 10)
	for sk in ["hand1", "hand2"]:
		var wid = s["slots"].get(sk, null)
		if wid == null:
			continue
		var w: Dictionary = _equip_by_id.get(str(wid), {})
		var val := CombatResolver.validate_weapon(w)
		var stat_txt := "骰:%s 命中:%s+ 傷:%s 射程:%s-%s" % [
			str(w.get("dice", "?")), str(w.get("accuracy", "?")), str(w.get("damage", "?")),
			str(w.get("range_min", "?")), str(w.get("range_max", "?"))
		] if val["ok"] else "未結構化／不支援：%s" % str(val["reason"])
		var tile := _build_card_slot_tile("%s | %s" % [sk.to_upper(), stat_txt], wid, _on_select_attack_weapon.bind(sk), _atk_selected_slot == sk)
		wep_row.add_child(tile)
	atk_list.add_child(wep_row)

	# Step 2: Filtered legal targets ONLY
	var legal_zone_ids: Array[String] = []
	if not _atk_selected_slot.is_empty():
		var wid = s["slots"].get(_atk_selected_slot, null)
		var w: Dictionary = _equip_by_id.get(str(wid), {})
		var legal := _get_legal_attack_targets(w, from_z)
		var lbl_s2 := Label.new()
		lbl_s2.add_theme_font_size_override("font_size", 15)
		lbl_s2.text = "步驟 2：選擇射程與視線內合法目標（共 %d 格）" % legal.size()
		atk_list.add_child(lbl_s2)
		if legal.is_empty():
			var l_none := Label.new()
			l_none.add_theme_font_size_override("font_size", 15)
			l_none.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45, 1))
			l_none.text = "此武器目前射程／視線內沒有可攻擊嘅喪屍目標。"
			atk_list.add_child(l_none)
		else:
			for lt in legal:
				var zid := str(lt["zoneId"])
				legal_zone_ids.append(zid)
				var ff_warn := "【注意：有 %d 名隊友，有誤傷風險！】" % int(lt["alliesInZone"]) if int(lt["alliesInZone"]) > 0 else ""
				var tb := Button.new()
				tb.custom_minimum_size = Vector2(0, 44)
				tb.add_theme_font_size_override("font_size", 15)
				var sel_mark := "✓ 已選：" if _atk_selected_zone == zid else ""
				tb.text = "%s距離 %d 格｜喪屍 x%d %s" % [sel_mark, int(lt["dist"]), int(lt["zombieCount"]), ff_warn]
				tb.pressed.connect(_on_select_attack_target.bind(zid))
				atk_list.add_child(tb)

	board_canvas.set_attack_target_zones(legal_zone_ids)
	btn_confirm_atk.disabled = (_atk_selected_slot.is_empty() or _atk_selected_zone.is_empty())


func _on_select_attack_weapon(slot_k: String) -> void:
	_atk_selected_slot = slot_k
	_atk_selected_zone = ""
	lbl_atk_result.text = "已選武器【%s】，請選擇下方射程內目標格，再按「確認攻擊」。" % _item_display_name(str(MatchEngine.get_active_survivor(GameState.current_state)["slots"].get(slot_k, "")))
	_rebuild_attack_ui()


func _on_select_attack_target(zone_id: String) -> void:
	_atk_selected_zone = zone_id
	lbl_atk_result.text = "準備攻擊目標格！確認後將扣 1 AP 並擲骰。"
	_rebuild_attack_ui()


func _on_cancel_attack() -> void:
	_atk_selected_slot = ""
	_atk_selected_zone = ""
	board_canvas.set_attack_target_zones([])
	attack_overlay.visible = false


func _on_confirm_attack() -> void:
	if _atk_selected_slot.is_empty() or _atk_selected_zone.is_empty():
		return
	var st: Dictionary = GameState.current_state
	var res := MatchEngine.action_attack(st, _graph, _atk_selected_slot, _atk_selected_zone, _equip_by_id, GameState.undo_ring)
	if not res["ok"]:
		lbl_atk_result.text = "攻擊失敗：%s" % str(res.get("message", res.get("reason", "")))
		return
	SaveManager.save_now(st)
	_refresh_all_ui()
	_on_cancel_attack()
	var dice_str := str(res["diceRolls"])
	var summary := "擲骰結果：%s（需 %d+）｜命中 %d 次｜擊殺 %d 隻喪屍（+%d XP）" % [
		dice_str, int(res["accuracy"]), int(res["hits"]), res["killed"].size(), int(res["xpGained"])
	]
	_show_card_reveal("攻擊擲骰結果", summary, [], "知道了／繼續", "CLOSE")


func _open_info_overlay() -> void:
	_close_all_overlays()
	var win := DisplayServer.window_get_size()
	var vp := get_viewport_rect().size
	var st: Dictionary = GameState.current_state
	btn_toggle_zones.text = "顯示除錯格線：%s" % ("開" if _debug_zones_on else "關")
	var gear_lines: Array[String] = []
	for g in st.get("startingEquipmentLog", []):
		gear_lines.append("%s：%s（%s）" % [str(g["survivorName"]), _item_display_name(str(g["itemId"])), str(g["source"])])
	lbl_debug.text = "數據版本：%s\n畫面解析度：%dx%d（Window %dx%d）｜即時 Atomic 存檔正常｜Kid Mode：關\n\n開局初始裝備：\n%s" % [
		DataRegistry.get_data_version(), int(vp.x), int(vp.y), win.x, win.y, "\n".join(gear_lines)
	]
	info_overlay.visible = true


func _on_toggle_debug_zones() -> void:
	_debug_zones_on = not _debug_zones_on
	board_canvas.set_show_debug_zones(_debug_zones_on)
	btn_toggle_zones.text = "顯示除錯格線：%s" % ("開" if _debug_zones_on else "關")


func _open_card_zoom(title: String, tex: Texture2D) -> void:
	if tex == null:
		return
	lbl_zoom_title.text = title
	tex_zoom_card.texture = tex
	card_zoom_overlay.visible = true


func _open_assign_overlay() -> void:
	_close_all_overlays()
	var survs: Array = GameState.current_state.get("survivors", [])
	_assign_draft.clear()
	for s in survs:
		_assign_draft.append(str(s.get("ownerPlayerId", "p1")))
	_rebuild_assign_rows()
	assign_2p_overlay.visible = true


func _rebuild_assign_rows() -> void:
	for ch in assign_rows_vbox.get_children():
		ch.queue_free()
	var survs: Array = GameState.current_state.get("survivors", [])
	var p1_c := 0
	var p2_c := 0
	for i in range(survs.size()):
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 15)
		lbl.text = "%d. %s" % [i + 1, str(survs[i]["name"])]
		row.add_child(lbl)
		var is_p1 := (_assign_draft[i] == "p1")
		if is_p1: p1_c += 1
		else: p2_c += 1
		var b := Button.new()
		b.custom_minimum_size = Vector2(210, 40)
		b.text = "[P1] Player 1（點按切換）" if is_p1 else "[P2] Player 2（點按切換）"
		b.add_theme_color_override("font_color", Color(0.22, 0.74, 0.97, 1) if is_p1 else Color(0.96, 0.45, 0.71, 1))
		b.pressed.connect(func():
			_assign_draft[i] = "p2" if _assign_draft[i] == "p1" else "p1"
			_rebuild_assign_rows()
		)
		row.add_child(b)
		assign_rows_vbox.add_child(row)
	lbl_assign_status.text = "[P1] Player 1: %d 位 ｜ [P2] Player 2: %d 位" % [p1_c, p2_c]
	btn_start_2p.disabled = (p1_c < 1 or p2_c < 1)


func _on_confirm_2p_assignment() -> void:
	var st: Dictionary = GameState.current_state
	var survs: Array = st["survivors"]
	var assign_map: Dictionary = {}
	for i in range(mini(survs.size(), _assign_draft.size())):
		assign_map[str(survs[i]["id"])] = _assign_draft[i]
	PassAndPlay.configure_2p_match(st, assign_map, "Player 1", "Player 2")
	assign_2p_overlay.visible = false
	SaveManager.save_now(st)
	_refresh_all_ui()


func _show_handoff_gate() -> void:
	var st: Dictionary = GameState.current_state
	var pid := str(st.get("activePlayerId", "p1"))
	var pinfo := PassAndPlay.get_player_info(st, pid)
	var pcol := Color(0.22, 0.74, 0.97, 1.0) if pid == "p1" else Color(0.96, 0.45, 0.71, 1.0)
	lbl_gate_badge.add_theme_color_override("font_color", pcol)
	lbl_gate_title.text = "輪到：[%s] %s" % [pinfo["badge"], pinfo["name"]]
	btn_gate_start.text = "點一下開始 [%s] %s 回合" % [pinfo["badge"], pinfo["name"]]
	var style := gate_panel.get_theme_stylebox("panel")
	if style is StyleBoxFlat:
		var dup: StyleBoxFlat = style.duplicate()
		dup.border_color = pcol
		gate_panel.add_theme_stylebox_override("panel", dup)
	handoff_overlay.visible = true


func _on_confirm_handoff_start() -> void:
	var st: Dictionary = GameState.current_state
	PassAndPlay.confirm_handoff_start(st)
	handoff_overlay.visible = false
	SaveManager.save_now(st)
	_refresh_all_ui()


func _handle_cli_args() -> void:
	var out_path := ""
	var open_status := false
	var open_org := false
	var open_attack := false
	var open_search_demo := false
	var open_door_after := false
	var open_zombie := false
	var open_spawn := false

	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			out_path = arg.substr("--screenshot=".length())
		elif arg == "--open-status=1":
			open_status = true
		elif arg == "--open-organize=1":
			open_org = true
		elif arg == "--open-attack=1":
			open_attack = true
		elif arg == "--open-search-demo=1":
			open_search_demo = true
		elif arg == "--open-door-after=1":
			open_door_after = true
		elif arg == "--open-zombie=1":
			open_zombie = true
		elif arg == "--open-spawn=1":
			open_spawn = true

	await get_tree().process_frame
	_update_portrait_guard()

	if open_status:
		var st: Dictionary = GameState.current_state
		if str(st.get("packId", "")) == "cls_s1":
			st["survivors"][0]["slots"]["hand2"] = "pistol"
		_open_status_overlay(0)
	elif open_org:
		var st: Dictionary = GameState.current_state
		if str(st.get("packId", "")) == "cls_s1":
			st["survivors"][0]["slots"]["hand2"] = "pistol"
		_open_organize_overlay()
	elif open_search_demo:
		var st: Dictionary = GameState.current_state
		# Place Amy in a searchable building room & trigger real Search drawing Pistol!
		for zid in _graph.zones:
			if _graph.zones[zid]["type"] == "BUILDING":
				st["survivors"][0]["zoneId"] = str(zid)
				break
		st["zombies"].clear()
		_on_btn_search()
	elif open_attack:
		var st: Dictionary = GameState.current_state
		var surv := MatchEngine.get_active_survivor(st)
		surv["slots"]["hand1"] = "axe"
		st["zombies"].append({"id": "z_demo_atk", "type": "walker", "zoneId": str(surv["zoneId"]), "dead": false})
		_open_attack_overlay()
		_on_select_attack_weapon("hand1")
		_on_select_attack_target(str(surv["zoneId"]))
	elif open_door_after:
		var st: Dictionary = GameState.current_state
		var surv := MatchEngine.get_active_survivor(st)
		for i in range(_graph.edges.size()):
			var e: Dictionary = _graph.edges[i]
			if e["connection"] == "DOOR_CLOSED":
				var street_ep: String = e["a"] if _graph.zones[e["a"]]["type"] == "STREET" else e["b"]
				surv["zoneId"] = street_ep
				surv["slots"]["hand1"] = "axe"
				_ui_mode = "DOOR"
				_pending_door_edge = i
				_confirm_pending_action()
				break
	elif open_zombie:
		var st: Dictionary = GameState.current_state
		# Add 1 trapped zombie behind closed door + 1 moving walker to demonstrate human-readable Zombie Phase summary!
		for zid in _graph.zones:
			if _graph.zones[zid]["type"] == "BUILDING":
				st["zombies"].append({"id": "z_trapped_demo", "type": "walker", "zoneId": str(zid), "dead": false})
				break
		_run_and_show_zombie_phase()
	elif open_spawn:
		_run_and_show_spawn_phase()

	if out_path.is_empty():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(out_path)
		print("SCREENSHOT_SAVED:", out_path, " ", img.get_width(), "x", img.get_height())
	get_tree().quit(0)
