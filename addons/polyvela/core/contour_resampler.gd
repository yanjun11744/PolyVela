@tool
extends RefCounted

static func subdivide(poly: PackedVector2Array, max_length: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if poly.size() < 3 or max_length <= 0.0:
		return out
	for i in range(poly.size()):
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var count := maxi(1, ceili(a.distance_to(b) / max_length))
		for j in range(count):
			out.append(a.lerp(b, float(j) / count))
	return out

# Protected points are coordinates, not mutable indices; they must be vertices of poly.
static func uniform(poly: PackedVector2Array, spacing: float = 15.0, count: int = 0, protected: PackedVector2Array = PackedVector2Array()) -> PackedVector2Array:
	if poly.size() < 3 or (spacing <= 0 and count < 3):
		return PackedVector2Array()
	var lengths := _cumulative(poly)
	var total: float = lengths[-1]
	if total <= 0:
		return PackedVector2Array()
	var n := count if count >= 3 else maxi(3, roundi(total / spacing))
	var positions: Array[float] = []
	for i in range(n):
		positions.append(total * i / n)
	for point in protected:
		var index := poly.find(point)
		if index < 0:
			return PackedVector2Array()
		var at: float = lengths[index]
		var already_present := false
		for position in positions:
			if is_equal_approx(position, at):
				already_present = true
				break
		if already_present:
			continue
		# Replace the nearest unprotected sampling position, preserving requested count when possible.
		var nearest := -1
		var distance := INF
		for i in range(positions.size()):
			var d := absf(positions[i] - at)
			d = minf(d, total - d)
			var occupied := false
			for other in protected:
				var oi := poly.find(other)
				if oi >= 0 and is_equal_approx(positions[i], lengths[oi]):
					occupied = true
			if not occupied and d < distance:
				nearest = i
				distance = d
		if nearest >= 0:
			positions[nearest] = at
		elif not positions.has(at):
			positions.append(at)
	positions.sort()
	var out := PackedVector2Array()
	for at in positions:
		out.append(_point_at(poly, lengths, at))
	return out

# Local turn uses a physical arc-length window; pixel staircases do not drive curvature.
static func important_corners(poly: PackedVector2Array, window: float = 8.0, angle: float = 0.9) -> PackedVector2Array:
	var result := PackedVector2Array()
	if poly.size() < 3 or window <= 0:
		return result
	var lengths := _cumulative(poly)
	var total: float = lengths[-1]
	if total <= 0:
		return result
	var scores := PackedFloat32Array()
	for i in range(poly.size()):
		var before := _point_at(poly, lengths, fposmod(lengths[i] - window, total))
		var after := _point_at(poly, lengths, fposmod(lengths[i] + window, total))
		var v1 := (poly[i] - before).normalized()
		var v2 := (after - poly[i]).normalized()
		scores.append(absf(v1.angle_to(v2)))
	for i in range(poly.size()):
		if scores[i] >= angle and scores[i] >= scores[(i - 1 + poly.size()) % poly.size()] and scores[i] >= scores[(i + 1) % poly.size()]:
			result.append(poly[i])
	return result

# Recursive error-bounded reduction anchored at protected vertices, followed by
# arc-length-based subdivision. Source coordinates are never smoothed.
static func adaptive(poly: PackedVector2Array, min_spacing: float = 5.0, target_spacing: float = 15.0, max_spacing: float = 30.0, sensitivity: float = 0.5, max_error: float = 1.5, protected: PackedVector2Array = PackedVector2Array()) -> PackedVector2Array:
	if poly.size() < 3 or min_spacing <= 0 or target_spacing < min_spacing or max_spacing < target_spacing or max_error <= 0 or sensitivity < 0 or sensitivity > 1:
		return PackedVector2Array()
	var reduced := simplify(poly, max_error * (1.0 - 0.5 * sensitivity), protected)
	if reduced.size() < 3:
		return PackedVector2Array()
	# Curved regions retain more RDP vertices; straight regions use the larger limit.
	return subdivide(reduced, lerpf(max_spacing, target_spacing, sensitivity))

# Protection is expressed by position; reject points absent from the source.
static func simplify(poly: PackedVector2Array, tolerance: float, protected: PackedVector2Array = PackedVector2Array()) -> PackedVector2Array:
	if poly.size() < 3 or tolerance < 0:
		return PackedVector2Array()
	var anchors: Array[int] = [0]
	for point in protected:
		var idx := poly.find(point)
		if idx < 0:
			return PackedVector2Array()
		if not anchors.has(idx):
			anchors.append(idx)
	var far := 1
	for i in range(2, poly.size()):
		if poly[0].distance_squared_to(poly[i]) > poly[0].distance_squared_to(poly[far]):
			far = i
	if not anchors.has(far):
		anchors.append(far)
	anchors.sort()
	var keep := PackedByteArray()
	keep.resize(poly.size())
	for i in range(anchors.size()):
		var start: int = anchors[i]
		var end: int = anchors[(i + 1) % anchors.size()]
		if end <= start:
			end += poly.size()
		_reduce(poly, start, end, tolerance, keep)
	var reduced := PackedVector2Array()
	for i in range(poly.size()):
		if keep[i]:
			reduced.append(poly[i])
	return reduced

static func _reduce(poly: PackedVector2Array, start: int, end: int, tolerance: float, keep: PackedByteArray) -> void:
	var stack: Array[Vector2i] = [Vector2i(start, end)]
	var n := poly.size()
	while not stack.is_empty():
		var pair: Vector2i = stack.pop_back()
		keep[pair.x % n] = 1
		keep[pair.y % n] = 1
		var a := poly[pair.x % n]
		var b := poly[pair.y % n]
		var best := tolerance
		var split := -1
		for i in range(pair.x + 1, pair.y):
			var p := poly[i % n]
			var dist := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
			if dist > best:
				best = dist
				split = i
		if split >= 0:
			stack.append(Vector2i(pair.x, split))
			stack.append(Vector2i(split, pair.y))

static func _cumulative(poly: PackedVector2Array) -> PackedFloat64Array:
	var result := PackedFloat64Array([0.0])
	for i in range(poly.size()):
		result.append(result[-1] + poly[i].distance_to(poly[(i + 1) % poly.size()]))
	return result

static func _point_at(poly: PackedVector2Array, lengths: PackedFloat64Array, distance: float) -> Vector2:
	var lo := 0
	var hi := poly.size()
	while lo + 1 < hi:
		var mid := (lo + hi) / 2
		if lengths[mid] <= distance:
			lo = mid
		else:
			hi = mid
	var segment := lengths[lo + 1] - lengths[lo]
	return poly[lo].lerp(poly[(lo + 1) % poly.size()], (distance - lengths[lo]) / segment if segment > 0 else 0.0)
