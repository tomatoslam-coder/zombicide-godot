extends Control
## Real offline tactical board renderer (Step 1: real map tiles, polygon zones with holes,
## real repaired tokens with uncertain/null badges, and real survivor & zombie standees).
## Zero network calls, zero emoji, zero screen shake/flashing; smooth pan/zoom touch-friendly.

const TILE_PX := 360.0

var pack_id: String = "fan_bp"
var mission: Dictionary = {}
var _tile_textures: Dictionary = {}
var _tile_zones: Dictionary = {}
var _token_textures: Dictionary = {}
var _survivor_textures: Array[Dictionary] = []
var _zombie_textures: Array[Dictionary] = []
var _board_cols: int = 1
var _board_rows: int = 1
var _show_zones: bool = true

var _pan_offset: Vector2 = Vector2.ZERO
var _zoom: float = 1.0
var _dragging: bool = false


func load_mission(p_pack_id: String, p_mission: Dictionary) -> void:
	pack_id = p_pack_id
	mission = p_mission
	_tile_textures.clear()
	_tile_zones.clear()
	_token_textures.clear()
	_survivor_textures.clear()
	_zombie_textures.clear()
	_pan_offset = Vector2.ZERO
	_zoom = 1.0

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

	# Load real repaired tokens for this pack by manifest ID
	var pack_tokens := DataRegistry.get_pack_tokens(pack_id)
	for tid in pack_tokens:
		var tinfo: Dictionary = pack_tokens[tid]
		var tex := DataRegistry.load_texture_by_res_path(tinfo.get("image"))
		if tex:
			_token_textures[tid] = {"tex": tex, "meta": tinfo}

	# Load real survivor standees for this pack (first 4 core survivors)
	var chars := DataRegistry.get_pack_characters(pack_id)
	for c in chars:
		var tex := DataRegistry.load_texture_by_res_path(c.get("standee"))
		if tex and _survivor_textures.size() < 4:
			_survivor_textures.append({"id": c.get("id"), "name": c.get("name"), "tex": tex})

	# Load real zombie standees for this pack
	var zombies := DataRegistry.get_pack_zombies(pack_id)
	for z in zombies:
		var tex := DataRegistry.load_texture_by_res_path(z.get("standee"))
		if tex:
			_zombie_textures.append({"id": z.get("id"), "name": z.get("name"), "category": z.get("category"), "tex": tex})

	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag:
		_pan_offset += event.relative
		queue_redraw()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom = clampf(_zoom * 1.1, 0.5, 2.2)
			queue_redraw()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom = clampf(_zoom / 1.1, 0.5, 2.2)
			queue_redraw()
	elif event is InputEventMouseMotion and _dragging:
		_pan_offset += event.relative
		queue_redraw()


func _compute_board_transform() -> Dictionary:
	var board_w := float(_board_cols) * TILE_PX
	var board_h := float(_board_rows) * TILE_PX
	var avail := size
	if board_w <= 0.0 or board_h <= 0.0 or avail.x <= 0.0 or avail.y <= 0.0:
		return {"scale": 1.0, "origin": Vector2.ZERO}
	var fit_scale := minf((avail.x - 24.0) / board_w, (avail.y - 24.0) / board_h) * _zoom
	var origin := (avail - Vector2(board_w, board_h) * fit_scale) * 0.5 + _pan_offset
	return {"scale": fit_scale, "origin": origin}


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.10, 1.0))
	if mission.is_empty():
		return

	var tf := _compute_board_transform()
	var sc: float = tf["scale"]
	var orig: Vector2 = tf["origin"]
	var tile_map_layout: Dictionary = {}

	# 1. Draw real map tile art (rotated by tileLayout.rotationDeg)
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
			# Explicit missing-art placeholder (never substitute another tile)
			draw_rect(Rect2(tile_top_left, tile_draw_size), Color(0.28, 0.10, 0.14, 1.0), true)
			draw_string(ThemeDB.fallback_font, tile_top_left + Vector2(12, 28), "MISSING TILE: " + tcode, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.85, 0.4))

		# Subtle tile border
		draw_rect(Rect2(tile_top_left, tile_draw_size), Color(0.85, 0.9, 1.0, 0.35), false, 1.5)

		# 2. Draw canonical zone polygons (including holes)
		if _show_zones and _tile_zones.has(tcode):
			var zdoc: Dictionary = _tile_zones[tcode]
			var t_obj: Dictionary = zdoc.get("tile", {})
			for z in t_obj.get("zones", []):
				var ring := PolygonMath.rotate_norm_ring(z.get("polygonNorm", []), rot_deg)
				if ring.size() >= 3:
					var pts := PackedVector2Array()
					for p in ring:
						pts.append(tile_top_left + p * tile_draw_size)
					pts.append(pts[0])
					var col_line := Color(0.25, 0.85, 1.0, 0.55) if str(z.get("type", "")) == "STREET" else Color(1.0, 0.62, 0.25, 0.55)
					draw_polyline(pts, col_line, 1.5, true)
				# Draw polygon holes distinctly so cutouts are never filled in
				for hole in z.get("holes", []):
					var hring := PolygonMath.rotate_norm_ring(hole, rot_deg)
					if hring.size() >= 3:
						var hpts := PackedVector2Array()
						for hp in hring:
							hpts.append(tile_top_left + hp * tile_draw_size)
						hpts.append(hpts[0])
						draw_polyline(hpts, Color(1.0, 0.25, 0.65, 0.75), 1.5, true)

	# 3. Draw real repaired setup tokens (with clear uncertain / zoneId:null badges)
	var start_world_pos: Vector2 = orig + Vector2(TILE_PX * 0.5, TILE_PX * 0.5) * sc
	var zombie_anchor_positions: Array[Vector2] = []

	for tok in mission.get("setupTokens", []):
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

		var tok_type := str(tok.get("type", "other")).to_lower()
		var tok_color := str(tok.get("color", "")).to_lower()
		var tok_note := str(tok.get("note", "")).to_lower()

		if tok_type == "start" or "start" in tok_note:
			start_world_pos = world_pt
		if tok_type == "spawn" or "fatty" in tok_note or "walker" in tok_note or "runner" in tok_note:
			zombie_anchor_positions.append(world_pt)

		var tex := _resolve_token_texture(tok_type, tok_color)
		var icon_sz := clampf(30.0 * sc, 20.0, 42.0)
		var rect := Rect2(world_pt - Vector2(icon_sz, icon_sz) * 0.5, Vector2(icon_sz, icon_sz))
		if tex != null:
			draw_texture_rect(tex, rect, false)
		else:
			draw_rect(rect, Color(0.85, 0.35, 0.2, 0.9), true)
			draw_rect(rect, Color.WHITE, false, 1.5)
			draw_string(ThemeDB.fallback_font, world_pt + Vector2(-8, 4), tok_type.left(3).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)

		# Explicitly flag uncertain or zoneId == null tokens (never hide or silently drop)
		var is_uncertain := bool(tok.get("uncertain", false))
		var is_null_zone: bool = tok.get("zoneId", null) == null
		if is_uncertain or is_null_zone:
			var badge_col := Color(1.0, 0.78, 0.15, 0.95) if not is_null_zone else Color(1.0, 0.35, 0.35, 0.95)
			draw_arc(world_pt, icon_sz * 0.62, 0.0, TAU, 20, badge_col, 2.0, true)
			var tag := "NULL" if is_null_zone else "?"
			draw_string(ThemeDB.fallback_font, world_pt + Vector2(icon_sz * 0.35, -icon_sz * 0.35), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, badge_col)

	# 4. Draw real BP survivor standees around starting zone
	var standee_h := clampf(62.0 * sc, 42.0, 78.0)
	for i in range(_survivor_textures.size()):
		var s_info: Dictionary = _survivor_textures[i]
		var tex: Texture2D = s_info["tex"]
		var aspect := float(tex.get_width()) / maxf(1.0, float(tex.get_height()))
		var sz := Vector2(standee_h * aspect, standee_h)
		var offset := Vector2((float(i) - 1.5) * (standee_h * 0.55), 0.0)
		var pos := start_world_pos + offset
		draw_texture_rect(tex, Rect2(pos - Vector2(sz.x * 0.5, sz.y * 0.85), sz), false)

	# 5. Draw real BP zombie standees at mission spawn/zombie anchors
	for j in range(mini(_zombie_textures.size(), zombie_anchor_positions.size())):
		var z_info: Dictionary = _zombie_textures[j]
		var tex: Texture2D = z_info["tex"]
		var aspect := float(tex.get_width()) / maxf(1.0, float(tex.get_height()))
		var z_h := standee_h * 0.92
		var sz := Vector2(z_h * aspect, z_h)
		var pos := zombie_anchor_positions[j] + Vector2(18.0, 8.0)
		draw_texture_rect(tex, Rect2(pos - Vector2(sz.x * 0.5, sz.y * 0.85), sz), false)


func _resolve_token_texture(tok_type: String, tok_color: String) -> Texture2D:
	# Lookup strictly inside manifest-loaded _token_textures by category & color
	for tid in _token_textures:
		var entry: Dictionary = _token_textures[tid]
		var meta: Dictionary = entry["meta"]
		var cat := str(meta.get("category", "")).to_lower()
		var nm := str(meta.get("name", "")).to_lower()
		if tok_type == "door" and cat == "door":
			if tok_color.is_empty() or tok_color in nm:
				return entry["tex"]
		elif tok_type == "spawn" and (cat == "spawn" or "spawn" in nm):
			if tok_color.is_empty() or tok_color in nm:
				return entry["tex"]
		elif tok_type == "objective" and (cat == "objective" or "objective" in nm or "obj" in nm):
			if tok_color.is_empty() or tok_color in nm:
				return entry["tex"]
		elif tok_type == "exit" and ("exit" in nm or cat == "exit"):
			return entry["tex"]
		elif tok_type == "vault" and ("vault" in nm or cat == "vault"):
			return entry["tex"]
	# Fallback within same category if exact color variant not present
	for tid in _token_textures:
		var entry: Dictionary = _token_textures[tid]
		var cat := str(entry["meta"].get("category", "")).to_lower()
		if cat == tok_type:
			return entry["tex"]
	return null
