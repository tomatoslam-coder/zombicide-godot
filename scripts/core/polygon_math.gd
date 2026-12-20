class_name PolygonMath
extends RefCounted
## Pure-logic 2D polygon & tile-rotation geometry (zero Node dependency).
## Explicitly supports polygons with holes (multi-polygon / cutouts) without filling them in.


static func rotate_norm_point(pt: Vector2, rotation_deg: int) -> Vector2:
	var deg := ((rotation_deg % 360) + 360) % 360
	match deg:
		0:
			return pt
		90:
			return Vector2(1.0 - pt.y, pt.x)
		180:
			return Vector2(1.0 - pt.x, 1.0 - pt.y)
		270:
			return Vector2(pt.y, 1.0 - pt.x)
		_:
			push_warning("Unsupported tile rotation: %d" % rotation_deg)
			return pt


static func rotate_norm_ring(ring: Array, rotation_deg: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in ring:
		if typeof(p) == TYPE_ARRAY and p.size() >= 2:
			out.append(rotate_norm_point(Vector2(float(p[0]), float(p[1])), rotation_deg))
		elif typeof(p) == TYPE_VECTOR2:
			out.append(rotate_norm_point(p, rotation_deg))
	return out


static func point_in_ring(pt: Vector2, ring: PackedVector2Array) -> bool:
	var n := ring.size()
	if n < 3:
		return false
	var inside := false
	var j := n - 1
	for i in range(n):
		var xi := ring[i].x
		var yi := ring[i].y
		var xj := ring[j].x
		var yj := ring[j].y
		var intersect := ((yi > pt.y) != (yj > pt.y)) and (pt.x < (xj - xi) * (pt.y - yi) / ((yj - yi) + 1e-12) + xi)
		if intersect:
			inside = not inside
		j = i
	return inside


## Returns true iff point is inside outer_ring AND NOT inside any hole ring.
static func point_in_polygon_with_holes(pt: Vector2, outer_ring: PackedVector2Array, holes: Array = []) -> bool:
	if not point_in_ring(pt, outer_ring):
		return false
	for h in holes:
		var h_ring: PackedVector2Array
		if typeof(h) == TYPE_PACKED_VECTOR2_ARRAY:
			h_ring = h
		elif typeof(h) == TYPE_ARRAY:
			h_ring = rotate_norm_ring(h, 0)
		else:
			continue
		if point_in_ring(pt, h_ring):
			return false
	return true
