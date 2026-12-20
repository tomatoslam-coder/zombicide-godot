extends Control
## Tactical Board Renderer (Step 8: Bundled CJK Theme Font, Clamped Pan, Focal-Point Pinch,
## World-Scaled Standees & Tokens, Nearest-Center Hit-Test + Overlap Disambiguation).

signal zone_tapped(zone_id: String)
signal survivor_tapped(survivor_index: int)
signal survivor_ambiguous_tapped(indices: Array)
signal door_tapped(edge_idx: int)

const TILE_PX := 360.0
const MIN_ZOOM := 0.85
const MAX_ZOOM := 3.20
const DRAG_THRESHOLD_PX := 16.0

var pack_id: String = "fan_bp"
var mission: Dictionary = {}
var graph: MovementGraph = null
var match_state: Dictionary = {}
var reachable_zones: Dictionary = {} # zone_id -> {"apCost": int, "path": Array[String]}
var pending_dest_zone: String = ""
var highlight_doors: Array[Dictionary] = []
var attack_target_zones: Array[String] = []

var _tile_textures: Dictionary = {}
var _tile_zones: Dictionary = {}
var _token_textures: Dictionary = {}
var _survivor_tex_by_id: Dictionary = {}
var _zombie_tex_by_type: Dictionary = {}
var _board_cols: int = 1
var _board_rows: int = 1
var _show_zones: bool = false

var _pan_offset: Vector2 = Vector2.ZERO
var _zoom: float = 1.0
var _fill_mode: bool = true
var _dragging: bool = false
var _using_touch: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _touches: Dictionary = {}
var _last_pinch_dist: float = 0.0
var _survivor_hitboxes: Array[Dictionary] = [] # [{"idx": int, "rect": Rect2, "center": Vector2}]
var _door_hitboxes: Array[Dictionary] = [] # [{"edgeIdx": int, "rect": Rect2}]


func load_mission(p_pack_id: String, p_mission: Dictionary, p_graph: MovementGraph) -> void:
	pack_id = p_pack_id
	mission = p_mission
	graph = p_graph
	_tile_textures.clear()
	_tile_zones.clear()
	_token_textures.clear()
	_survivor_tex_by_id.clear()
	_zombie_tex_by_type.clear()
	reachable_zones.clear()
	pending_dest_zone = ""
	highlight_doors.clear()
	attack_target_zones.clear()
	_pan_offset = Vector2.ZERO
	_zoom = 1.0
	_fill_mode = true

	var tiles_m: Dictionary = DataRegistry.get_manifest("tiles").get("tiles", {})
	var max_col := 0
	var max_row := 0
	for entry in mission.get("tileLayout", []):
		var tcode := str(entry.get("tile", ""))
		var key := "%s_%s" % [pack_id, tcode]
		max_col = maxi(max_col, int(entry.get("col", 0)))
		max_row = maxi(max_row, int(entry.get("row", 0)))
		if tiles_m.has(key):
			var tex := DataRegistry.load_texture_by_res_path(tiles_m[key].get("image"))
			if tex:
				_tile_textures[tcode] = tex
		_tile_zones[tcode] = DataRegistry.get_tile_zone_data(pack_id, tcode)

	_board_cols = max_col + 1
	_board_rows = max_row + 1

	var pack_tokens := DataRegistry.get_pack_tokens(pack_id)
	for tid in pack_tokens:
		var tinfo: Dictionary = pack_tokens[tid]
		var tex := DataRegistry.load_texture_by_res_path(tinfo.get("image"))
		if tex:
			_token_textures[tid] = {"tex": tex, "meta": tinfo}

	for c in DataRegistry.get_pack_characters(pack_id):
		var tex := DataRegistry.load_texture_by_res_path(c.get("standee"))
		if tex:
			_survivor_tex_by_id[str(c.get("id", ""))] = tex

	for z in DataRegistry.get_pack_zombies(pack_id):
		var tex := DataRegistry.load_texture_by_res_path(z.get("standee"))
		if tex:
			var nm := str(z.get("name", "")).to_lower()
			if "abomination" in nm and not _zombie_tex_by_type.has("abomination"):
				_zombie_tex_by_type["abomination"] = tex
			elif "fatty" in nm and not _zombie_tex_by_type.has("fatty"):
				_zombie_tex_by_type["fatty"] = tex
			elif "runner" in nm and not _zombie_tex_by_type.has("runner"):
				_zombie_tex_by_type["runner"] = tex
			elif "necromancer" in nm and not _zombie_tex_by_type.has("necromancer"):
				_zombie_tex_by_type["necromancer"] = tex
			elif not _zombie_tex_by_type.has("walker"):
				_zombie_tex_by_type["walker"] = tex

	queue_redraw()


func bind_match_state(p_state: Dictionary) -> void:
	match_state = p_state
	queue_redraw()


func set_movement_preview(p_reachable: Dictionary, p_pending_dest: String = "") -> void:
	reachable_zones = p_reachable
	pending_dest_zone = p_pending_dest
	queue_redraw()


func set_door_highlights(p_doors: Array) -> void:
	highlight_doors.clear()
	for d in p_doors:
		highlight_doors.append(d)
	queue_redraw()


func set_attack_target_zones(p_zones: Array) -> void:
	attack_target_zones.clear()
	for z in p_zones:
		attack_target_zones.append(str(z))
	queue_redraw()


func set_show_debug_zones(enabled: bool) -> void:
	_show_zones = enabled
	queue_redraw()


## Focal-point zoom: keeps the world point under `focal_screen_pos` stationary while zooming!
func zoom_at(factor: float, focal_screen_pos: Vector2) -> void:
	var old_tf := _compute_board_transform()
	var old_sc: float = old_tf["scale"]
	var old_orig: Vector2 = old_tf["origin"]
	var world_pt := (focal_screen_pos - old_orig) / maxf(0.0001, TILE_PX * old_sc)

	_zoom = clampf(_zoom * factor, MIN_ZOOM, MAX_ZOOM)
	var new_tf_zero := _compute_board_transform_raw(Vector2.ZERO)
	var new_sc: float = new_tf_zero["scale"]
	var new_orig_zero: Vector2 = new_tf_zero["origin"]
	var new_screen_zero := new_orig_zero + world_pt * TILE_PX * new_sc
	_pan_offset = focal_screen_pos - new_screen_zero
	_clamp_pan()
	queue_redraw()


func zoom_by(factor: float) -> void:
	zoom_at(factor, size * 0.5)


func reset_camera_fit(use_fill: bool = false) -> void:
	_fill_mode = use_fill
	_zoom = 1.0
	_pan_offset = Vector2.ZERO
	if _fill_mode:
		center_on_active_survivor()
	_clamp_pan()
	queue_redraw()


func center_on_active_survivor() -> void:
	if graph == null or match_state.is_empty():
		return
	var active_s := MatchEngine.get_active_survivor(match_state)
	var zid := str(active_s.get("zoneId", ""))
	if not graph.zones.has(zid):
		return
	var tf := _compute_board_transform_raw(Vector2.ZERO)
	var sc: float = tf["scale"]
	var orig: Vector2 = tf["origin"]
	var target_screen: Vector2 = orig + graph.zones[zid]["worldCentroid"] * TILE_PX * sc
	_pan_offset = (size * 0.5) - target_screen
	_clamp_pan()
	queue_redraw()


## Prevents the board from EVER flying off screen into black space!
## Keeps at least 75% of the board inside the viewport (max 25% edge overhang).
func _clamp_pan() -> void:
	var tf_zero := _compute_board_transform_raw(Vector2.ZERO)
	var sc: float = tf_zero["scale"]
	var orig_zero: Vector2 = tf_zero["origin"]
	var board_px := Vector2(float(_board_cols) * TILE_PX, float(_board_rows) * TILE_PX) * sc
	var avail := size
	if avail.x <= 0.0 or avail.y <= 0.0:
		return

	var min_orig_x := avail.x * 0.25 - board_px.x
	var max_orig_x := avail.x * 0.75
	var min_orig_y := avail.y * 0.25 - board_px.y
	var max_orig_y := avail.y * 0.75

	if board_px.x <= avail.x:
		min_orig_x = -avail.x * 0.15
		max_orig_x = avail.x - board_px.x + avail.x * 0.15
	if board_px.y <= avail.y:
		min_orig_y = -avail.y * 0.15
		max_orig_y = avail.y - board_px.y + avail.y * 0.15

	var cur_orig := orig_zero + _pan_offset
	cur_orig.x = clampf(cur_orig.x, minf(min_orig_x, max_orig_x), maxf(min_orig_x, max_orig_x))
	cur_orig.y = clampf(cur_orig.y, minf(min_orig_y, max_orig_y), maxf(min_orig_y, max_orig_y))
	_pan_offset = cur_orig - orig_zero


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_using_touch = true
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_dragging = true
				_press_pos = event.position
			elif _touches.size() == 2:
				var pts := _touches.values()
				_last_pinch_dist = pts[0].distance_to(pts[1])
		else:
			var was_single := (_touches.size() == 1)
			_touches.erase(event.index)
			if was_single and event.position.distance_to(_press_pos) < DRAG_THRESHOLD_PX:
				_handle_tap(event.position)
			_dragging = false
			_last_pinch_dist = 0.0
			if _touches.is_empty():
				_using_touch = false
	elif event is InputEventScreenDrag:
		_using_touch = true
		_touches[event.index] = event.position
		if _touches.size() == 2:
			var pts := _touches.values()
			var cur_d: float = pts[0].distance_to(pts[1])
			var mid: Vector2 = (pts[0] + pts[1]) * 0.5
			if _last_pinch_dist > 10.0 and cur_d > 10.0:
				zoom_at(cur_d / _last_pinch_dist, mid)
			_last_pinch_dist = cur_d
		elif _touches.size() == 1:
			_pan_offset += event.relative
			_clamp_pan()
			queue_redraw()
	elif event is InputEventMagnifyGesture:
		zoom_at(event.factor, event.position)
	elif event is InputEventMouseButton:
		# Avoid double-triggering emulated mouse clicks while real touch is active
		if _using_touch:
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_dragging = true
				_press_pos = event.position
			else:
				_dragging = false
				if event.position.distance_to(_press_pos) < DRAG_THRESHOLD_PX:
					_handle_tap(event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			zoom_at(1.14, event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			zoom_at(0.88, event.position)
	elif event is InputEventMouseMotion and _dragging and not _using_touch:
		_pan_offset += event.relative
		_clamp_pan()
		queue_redraw()


func _handle_tap(screen_pos: Vector2) -> void:
	if graph == null:
		return
	# 1. Check highlighted door hitboxes first
	for dh in _door_hitboxes:
		var r: Rect2 = dh["rect"]
		if r.has_point(screen_pos):
			door_tapped.emit(int(dh["edgeIdx"]))
			return

	# 2. Nearest-center survivor hit-test (with overlap disambiguation if >= 2 standees are stacked tightly!)
	if reachable_zones.is_empty():
		var hits: Array[Dictionary] = []
		for sh in _survivor_hitboxes:
			var r: Rect2 = sh["rect"]
			if r.has_point(screen_pos):
				var d: float = screen_pos.distance_to(sh["center"])
				hits.append({"idx": int(sh["idx"]), "dist": d})
		if not hits.is_empty():
			hits.sort_custom(func(a, b): return float(a["dist"]) < float(b["dist"]))
			var best_dist: float = float(hits[0]["dist"])
			var close_indices: Array[int] = [int(hits[0]["idx"])]
			for hi in range(1, hits.size()):
				if float(hits[hi]["dist"]) - best_dist <= 16.0:
					close_indices.append(int(hits[hi]["idx"]))
			if close_indices.size() > 1:
				survivor_ambiguous_tapped.emit(close_indices)
			else:
				survivor_tapped.emit(close_indices[0])
			return

	# 3. Exact canonical polygon hit-test (with holes!)
	var tf := _compute_board_transform()
	var sc: float = tf["scale"]
	var orig: Vector2 = tf["origin"]
	var world_norm := (screen_pos - orig) / (TILE_PX * sc)
	var col := int(floor(world_norm.x))
	var row := int(floor(world_norm.y))
	var local_pt := Vector2(world_norm.x - float(col), world_norm.y - float(row))
	for inst in graph.tile_instances:
		if int(inst["col"]) == col and int(inst["row"]) == row:
			var hit_zone := graph.find_zone_at_norm_point(str(inst["tileCode"]), local_pt)
			if not hit_zone.is_empty():
				zone_tapped.emit(hit_zone)
				return


func _compute_board_transform_raw(pan: Vector2) -> Dictionary:
	var board_w := float(_board_cols) * TILE_PX
	var board_h := float(_board_rows) * TILE_PX
	var avail := size
	if board_w <= 0.0 or board_h <= 0.0 or avail.x <= 0.0 or avail.y <= 0.0:
		return {"scale": 1.0, "origin": Vector2.ZERO}
	var fit_w := (avail.x - 8.0) / board_w
	var fit_h := (avail.y - 8.0) / board_h
	var base_scale := minf(fit_w, fit_h)
	if _fill_mode:
		var ratio_diff := maxf(fit_w / maxf(0.001, fit_h), fit_h / maxf(0.001, fit_w))
		if ratio_diff > 1.35:
			base_scale = lerpf(base_scale, maxf(fit_w, fit_h), 0.72)
	var sc := base_scale * _zoom
	var origin := (avail - Vector2(board_w, board_h) * sc) * 0.5 + pan
	return {"scale": sc, "origin": origin}


func _compute_board_transform() -> Dictionary:
	return _compute_board_transform_raw(_pan_offset)


func _world_to_screen(world_norm: Vector2, tf: Dictionary) -> Vector2:
	return tf["origin"] + world_norm * TILE_PX * float(tf["scale"])


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.10, 1.0))
	if mission.is_empty() or graph == null:
		return

	var ui_font: Font = get_theme_default_font()
	_survivor_hitboxes.clear()
	_door_hitboxes.clear()

	var tf := _compute_board_transform()
	var sc: float = tf["scale"]
	var orig: Vector2 = tf["origin"]
	var tile_map_layout: Dictionary = {}

	# 1. Draw clean map tiles
	for entry in mission.get("tileLayout", []):
		var tcode := str(entry.get("tile", ""))
		var col := int(entry.get("col", 0))
		var row := int(entry.get("row", 0))
		var rot_deg := int(entry.get("rotationDeg", 0))
		tile_map_layout[tcode] = entry

		var tile_top_left := orig + Vector2(float(col) * TILE_PX, float(row) * TILE_PX) * sc
		var tile_draw_size := Vector2(TILE_PX * sc, TILE_PX * sc)
		var tile_center := tile_top_left + tile_draw_size * 0.5

		if _tile_textures.has(tcode):
			draw_set_transform(tile_center, deg_to_rad(float(rot_deg)), Vector2.ONE)
			draw_texture_rect(_tile_textures[tcode], Rect2(-tile_draw_size * 0.5, tile_draw_size), false)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_rect(Rect2(tile_top_left, tile_draw_size), Color(0.28, 0.10, 0.14, 1.0), true)
			draw_string(ui_font, tile_top_left + Vector2(12, 28), "缺圖: " + tcode, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.85, 0.4))

	# 2. Draw reachable zones / attack target highlights / optional debug borders
	for zid in graph.zones:
		var z: Dictionary = graph.zones[zid]
		var poly_rot: PackedVector2Array = z["polygonRot"]
		if poly_rot.size() < 3:
			continue
		var is_reach := reachable_zones.has(zid)
		var is_atk_t := attack_target_zones.has(str(zid))
		if (not is_reach) and (not is_atk_t) and (not _show_zones):
			continue
		var tile_tl := orig + Vector2(float(z["col"]) * TILE_PX, float(z["row"]) * TILE_PX) * sc
		var tile_sz := Vector2(TILE_PX * sc, TILE_PX * sc)
		var screen_pts := PackedVector2Array()
		for p in poly_rot:
			screen_pts.append(tile_tl + p * tile_sz)

		if is_atk_t:
			draw_colored_polygon(screen_pts, Color(0.95, 0.22, 0.22, 0.30))
			var closed_a := screen_pts.duplicate()
			closed_a.append(screen_pts[0])
			draw_polyline(closed_a, Color(1.0, 0.35, 0.30, 0.95), 3.0, true)
		elif is_reach:
			var is_pending: bool = (str(zid) == pending_dest_zone)
			var fill_col := Color(0.20, 0.88, 0.45, 0.40) if is_pending else Color(0.18, 0.78, 0.55, 0.25)
			var border_col := Color(0.98, 0.92, 0.25, 0.95) if is_pending else Color(0.25, 0.95, 0.60, 0.92)
			draw_colored_polygon(screen_pts, fill_col)
			var closed := screen_pts.duplicate()
			closed.append(screen_pts[0])
			draw_polyline(closed, border_col, 3.0 if is_pending else 2.0, true)
		elif _show_zones:
			var closed := screen_pts.duplicate()
			closed.append(screen_pts[0])
			var col_line := Color(0.25, 0.85, 1.0, 0.45) if z["type"] == "STREET" else Color(1.0, 0.62, 0.25, 0.45)
			draw_polyline(closed, col_line, 1.4, true)

	# 3. Movement path preview
	if not pending_dest_zone.is_empty() and reachable_zones.has(pending_dest_zone):
		var path_ids: Array = reachable_zones[pending_dest_zone]["path"]
		if path_ids.size() >= 2:
			var path_pts := PackedVector2Array()
			for pid in path_ids:
				if graph.zones.has(pid):
					path_pts.append(_world_to_screen(graph.zones[pid]["worldCentroid"], tf))
			draw_polyline(path_pts, Color(1.0, 0.92, 0.22, 0.95), 4.5, true)
			for pt in path_pts:
				draw_circle(pt, 6.0, Color(1.0, 0.92, 0.22, 1.0))

	# 4. AP cost badges on reachable zones
	for zid in reachable_zones:
		var z: Dictionary = graph.zones[zid]
		var c_screen := _world_to_screen(z["worldCentroid"], tf)
		var ap_cost: int = reachable_zones[zid]["apCost"]
		var badge_rect := Rect2(c_screen - Vector2(30, 14), Vector2(60, 28))
		var bg := Color(0.95, 0.78, 0.15, 0.96) if zid == pending_dest_zone else Color(0.07, 0.46, 0.28, 0.94)
		var fg := Color(0.04, 0.06, 0.09, 1.0) if zid == pending_dest_zone else Color(0.98, 1.0, 0.98, 1.0)
		draw_rect(badge_rect, bg, true)
		draw_rect(badge_rect, Color(1, 1, 1, 0.85), false, 1.6)
		draw_string(ui_font, c_screen + Vector2(-18, 6), "%d AP" % ap_cost, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, fg)

	# 5. Setup tokens (world-scaled with map!)
	for tok in mission.get("setupTokens", []):
		var tok_type := str(tok.get("type", "other")).to_lower()
		if tok_type == "door" or tok_type == "zombie":
			continue
		var tcode := str(tok.get("tile", ""))
		if not tile_map_layout.has(tcode):
			continue
		var entry: Dictionary = tile_map_layout[tcode]
		var col := int(entry.get("col", 0))
		var row := int(entry.get("row", 0))
		var rot_deg := int(entry.get("rotationDeg", 0))
		var xy: Array = tok.get("approxTileXY", [0.5, 0.5])
		var norm_pt := PolygonMath.rotate_norm_point(Vector2(float(xy[0]), float(xy[1])), rot_deg)
		var world_pt := orig + (Vector2(float(col), float(row)) + norm_pt) * TILE_PX * sc

		var tok_color := str(tok.get("color", "")).to_lower()
		var tex := _resolve_token_texture(tok_type, tok_color)
		var icon_sz := clampf(38.0 * sc, 24.0, 92.0)
		var rect := Rect2(world_pt - Vector2(icon_sz, icon_sz) * 0.5, Vector2(icon_sz, icon_sz))
		if tex != null:
			draw_texture_rect(tex, rect, false)
		else:
			draw_rect(rect, Color(0.85, 0.35, 0.2, 0.92), true)
			draw_rect(rect, Color.WHITE, false, 1.5)
			draw_string(ui_font, world_pt + Vector2(-12, 5), tok_type.left(3).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)

		var is_uncertain := bool(tok.get("uncertain", false))
		var is_null_zone: bool = tok.get("zoneId", null) == null
		if is_uncertain or is_null_zone:
			var badge_col := Color(1.0, 0.78, 0.15, 0.95) if not is_null_zone else Color(1.0, 0.35, 0.35, 0.95)
			draw_arc(world_pt, icon_sz * 0.60, 0.0, TAU, 18, badge_col, 2.2, true)
			draw_string(ui_font, world_pt + Vector2(icon_sz * 0.32, -icon_sz * 0.32), "NULL" if is_null_zone else "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, badge_col)

	# 6. Dynamic DOOR edges (world-scaled!)
	var hl_door_set: Dictionary = {}
	for hd in highlight_doors:
		hl_door_set[int(hd["edgeIdx"])] = true

	for i in range(graph.edges.size()):
		var e: Dictionary = graph.edges[i]
		var conn: String = str(e["connection"])
		if conn != "DOOR_CLOSED" and conn != "DOOR_OPEN":
			continue
		var dpos := _world_to_screen(e["midpointWorld"], tf)
		var is_hl: bool = hl_door_set.has(i)
		var dsz := clampf(36.0 * sc, 26.0, 84.0)
		var drect := Rect2(dpos - Vector2(dsz, dsz) * 0.5, Vector2(dsz, dsz))
		if conn == "DOOR_CLOSED":
			var bg := Color(0.95, 0.72, 0.12, 0.96) if is_hl else Color(0.82, 0.26, 0.14, 0.94)
			draw_rect(drect, bg, true)
			draw_rect(drect, Color(1, 1, 1, 0.95), false, 2.6 if is_hl else 1.6)
			draw_string(ui_font, dpos + Vector2(-10, 5), "門", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.05, 0.07, 0.10, 1.0) if is_hl else Color.WHITE)
			if is_hl:
				_door_hitboxes.append({"edgeIdx": i, "rect": drect.grow(10.0)})
		else:
			draw_rect(drect, Color(0.14, 0.68, 0.36, 0.88), true)
			draw_rect(drect, Color(0.85, 1.0, 0.88, 0.95), false, 1.8)
			draw_string(ui_font, dpos + Vector2(-12, 5), "已開", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)

	# 7. Real noise badges
	var noise_tokens: Dictionary = match_state.get("noiseTokens", {})
	for zid in noise_tokens:
		var cnt: int = int(noise_tokens[zid])
		if cnt <= 0 or not graph.zones.has(zid):
			continue
		var npos := _world_to_screen(graph.zones[zid]["worldCentroid"], tf) + Vector2(-38, -40)
		var nrect := Rect2(npos, Vector2(78, 24))
		draw_rect(nrect, Color(0.95, 0.45, 0.10, 0.95), true)
		draw_rect(nrect, Color.WHITE, false, 1.5)
		draw_string(ui_font, npos + Vector2(8, 17), "噪音 +%d" % cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)

	# 8. World-scaled survivors from MatchEngine state (grow proportionally with zoom!)
	var survs: Array = match_state.get("survivors", [])
	var active_idx: int = int(match_state.get("activeSurvivorIndex", 0))
	var is_2p: bool = (str(match_state.get("mode", "SOLO")) == "PASS_AND_PLAY")
	var active_pid: String = str(match_state.get("activePlayerId", "p1"))
	var standee_h := clampf(68.0 * sc, 42.0, 152.0)

	var zone_groups: Dictionary = {}
	for i in range(survs.size()):
		var s: Dictionary = survs[i]
		if bool(s.get("eliminated", false)):
			continue
		var zid := str(s.get("zoneId", ""))
		if not zone_groups.has(zid):
			zone_groups[zid] = []
		zone_groups[zid].append(i)

	var grid_offsets: Array[Vector2] = [
		Vector2(-standee_h * 0.56, -standee_h * 0.28),
		Vector2(standee_h * 0.56, -standee_h * 0.28),
		Vector2(-standee_h * 0.56, standee_h * 0.40),
		Vector2(standee_h * 0.56, standee_h * 0.40),
		Vector2(0.0, -standee_h * 0.62),
		Vector2(0.0, standee_h * 0.66),
	]

	for zid in zone_groups:
		if not graph.zones.has(zid):
			continue
		var base_pos := _world_to_screen(graph.zones[zid]["worldCentroid"], tf)
		var group: Array = zone_groups[zid]
		for slot_i in range(group.size()):
			var s_idx: int = int(group[slot_i])
			var s: Dictionary = survs[s_idx]
			var sid := str(s.get("id", ""))
			var pos: Vector2 = base_pos if group.size() == 1 else (base_pos + grid_offsets[slot_i % grid_offsets.size()])
			var is_act: bool = (s_idx == active_idx)
			var is_done: bool = bool(s.get("actedDone", false))
			var owner_id: String = str(s.get("ownerPlayerId", "p1"))

			var owner_col: Color = Color(0.22, 0.74, 0.97, 1.0) if owner_id == "p1" else Color(0.96, 0.45, 0.71, 1.0)
			if is_act:
				draw_circle(pos + Vector2(0, 2), standee_h * 0.44, Color(0.98, 0.84, 0.20, 0.34))
				draw_arc(pos + Vector2(0, 2), standee_h * 0.44, 0.0, TAU, 24, Color(1.0, 0.88, 0.25, 0.98), 3.0, true)
			if is_2p:
				draw_arc(pos + Vector2(0, 2), standee_h * 0.36, 0.0, TAU, 24, owner_col, 2.2, true)

			var tint := Color(0.65, 0.68, 0.75, 0.72) if (is_done or (is_2p and owner_id != active_pid)) else Color.WHITE
			var tex: Texture2D = _survivor_tex_by_id.get(sid, null)
			var hit_rect: Rect2
			if tex != null:
				var aspect := float(tex.get_width()) / maxf(1.0, float(tex.get_height()))
				var sz := Vector2(standee_h * aspect, standee_h)
				hit_rect = Rect2(pos - Vector2(sz.x * 0.5, sz.y * 0.78), sz)
				draw_texture_rect(tex, hit_rect, false, tint)
			else:
				hit_rect = Rect2(pos - Vector2(18, 24), Vector2(36, 48))
				draw_rect(hit_rect, owner_col, true)
			_survivor_hitboxes.append({"idx": s_idx, "rect": hit_rect.grow(4.0), "center": hit_rect.get_center()})

			var tag := ""
			if is_2p:
				var p_b := "P1" if owner_id == "p1" else "P2"
				tag = (p_b + " ACT") if is_act else p_b
			else:
				tag = "ACT" if is_act else str(s.get("name", "")).left(5)
			var bw := maxf(38.0, float(tag.length()) * 9.0 + 10.0)
			var tag_rect := Rect2(pos + Vector2(-bw * 0.5, 6), Vector2(bw, 19))
			var tag_bg := Color(0.98, 0.84, 0.20, 0.96) if (is_act and not is_2p) else (owner_col if is_2p else Color(0.10, 0.15, 0.24, 0.92))
			var tag_fg := Color(0.04, 0.06, 0.09, 1.0) if (is_act or is_2p) else Color.WHITE
			draw_rect(tag_rect, tag_bg, true)
			draw_rect(tag_rect, Color(1, 0.92, 0.35, 1) if is_act else Color(0.4, 0.5, 0.65, 0.8), false, 1.4)
			draw_string(ui_font, tag_rect.position + Vector2(5, 15), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, tag_fg)

		if group.size() > 1:
			var cnt_rect := Rect2(base_pos + Vector2(standee_h * 0.65, -standee_h * 0.68), Vector2(36, 22))
			draw_rect(cnt_rect, Color(0.10, 0.22, 0.38, 0.94), true)
			draw_rect(cnt_rect, Color(0.65, 0.85, 1.0, 0.9), false, 1.4)
			draw_string(ui_font, cnt_rect.position + Vector2(6, 16), "x%d" % group.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)

	# 9. World-scaled real zombies from MatchEngine state
	var z_by_zone: Dictionary = {}
	for z in match_state.get("zombies", []):
		if bool(z.get("dead", false)):
			continue
		var zid := str(z.get("zoneId", ""))
		if not z_by_zone.has(zid):
			z_by_zone[zid] = []
		z_by_zone[zid].append(z)

	for zid in z_by_zone:
		if not graph.zones.has(zid):
			continue
		var zlist: Array = z_by_zone[zid]
		var zpos := _world_to_screen(graph.zones[zid]["worldCentroid"], tf) + Vector2(standee_h * 0.45, 12.0)
		var first_type := str(zlist[0].get("type", "walker")).to_lower()
		var ztex: Texture2D = _zombie_tex_by_type.get(first_type, _zombie_tex_by_type.get("walker", null))
		if ztex != null:
			var aspect := float(ztex.get_width()) / maxf(1.0, float(ztex.get_height()))
			var zh := standee_h * 0.88
			var zsz := Vector2(zh * aspect, zh)
			draw_texture_rect(ztex, Rect2(zpos - Vector2(zsz.x * 0.5, zsz.y * 0.85), zsz), false)
		var z_rect := Rect2(zpos + Vector2(-24, 4), Vector2(48, 20))
		draw_rect(z_rect, Color(0.75, 0.12, 0.16, 0.95), true)
		draw_rect(z_rect, Color.WHITE, false, 1.4)
		draw_string(ui_font, z_rect.position + Vector2(5, 15), "喪屍x%d" % zlist.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)


func _resolve_token_texture(tok_type: String, tok_color: String) -> Texture2D:
	for tid in _token_textures:
		var entry: Dictionary = _token_textures[tid]
		var meta: Dictionary = entry["meta"]
		var cat := str(meta.get("category", "")).to_lower()
		var nm := str(meta.get("name", "")).to_lower()
		if tok_type == "spawn" and (cat == "spawn" or "spawn" in nm):
			if tok_color.is_empty() or tok_color in nm:
				return entry["tex"]
		elif tok_type == "objective" and (cat == "objective" or "objective" in nm or "obj" in nm):
			if tok_color.is_empty() or tok_color in nm:
				return entry["tex"]
		elif tok_type == "exit" and ("exit" in nm or cat == "exit"):
			return entry["tex"]
		elif tok_type == "vault" and ("vault" in nm or cat == "vault"):
			return entry["tex"]
	for tid in _token_textures:
		var entry: Dictionary = _token_textures[tid]
		if str(entry["meta"].get("category", "")).to_lower() == tok_type:
			return entry["tex"]
	return null
