extends RefCounted

static func validate(poly: PackedVector2Array, size: Vector2i, target: Array = [], others: Array = [], threshold: float = 0.08, short_limit: float = 5.0, long_limit: float = 30.0) -> Dictionary:
	var errors: Array[String] = []
	var lengths: Array[float] = []
	var perimeter := 0.0
	var twice_area := 0.0
	var n := poly.size()
	if n < 3:
		errors.append("At least three vertices are required.")
	for i in range(n):
		var a := poly[i]
		var b := poly[(i + 1) % n]
		if not is_finite(a.x) or not is_finite(a.y):
			errors.append("Non-finite vertex.")
		if a.x < 0 or a.y < 0 or a.x > size.x or a.y > size.y:
			errors.append("Vertex outside texture bounds.")
		var length := a.distance_to(b)
		if length < 0.00001:
			errors.append("Zero-length edge.")
		lengths.append(length)
		perimeter += length
		twice_area += a.cross(b)
		for j in range(i + 1, n):
			if a.distance_squared_to(poly[j]) < 0.0000000001:
				errors.append("Duplicate vertex.")
			if j == i + 1 or (i == 0 and j == n - 1):
				continue
			if _segments_intersect(a, b, poly[j], poly[(j + 1) % n]):
				errors.append("Self-intersection.")
	if absf(twice_area) < 0.00001:
		errors.append("Degenerate area.")
	var covered := 0
	var foreign_count := 0
	var bounds := Rect2()
	if n > 0:
		bounds = Rect2(poly[0], Vector2.ZERO)
		for point in poly:
			bounds = bounds.expand(point)
	var rows := {}
	if n >= 3:
		for p in target:
			if _contains_pixel(poly, p, bounds, rows):
				covered += 1
		if covered != target.size():
			errors.append("Target pixel centers are clipped.")
		for p in others:
			if _contains_pixel(poly, p, bounds, rows):
				foreign_count += 1
		if foreign_count > 0:
			errors.append("Contour contains another component.")
	var mean := perimeter / n if n else 0.0
	var variance := 0.0
	for length in lengths:
		variance += (length - mean) ** 2
	var sorted := lengths.duplicate()
	sorted.sort()
	var median := 0.0
	if n > 0:
		median = sorted[n / 2] if n % 2 else (sorted[n / 2 - 1] + sorted[n / 2]) / 2.0
	var short_count := 0
	var long_count := 0
	for length in lengths:
		if length < short_limit:
			short_count += 1
		if length > long_limit:
			long_count += 1
	var stddev := sqrt(variance / n) if n else 0.0
	return {"min_edge_length": lengths.min() if n else 0.0, "max_edge_length": lengths.max() if n else 0.0, "mean_edge_length": mean, "median_edge_length": median, "edge_length_standard_deviation": stddev, "edge_length_coefficient_of_variation": stddev / mean if mean > 0 else 0.0, "short_edge_count": short_count, "long_edge_count": long_count, "foreign_pixel_count": foreign_count, "uncovered_pixel_count": target.size() - covered, "target_pixel_coverage": float(covered) / target.size() if not target.is_empty() else 1.0, "valid": errors.is_empty(), "errors": errors, "warnings": [], "vertex_count": n, "perimeter": perimeter, "area": absf(twice_area) / 2.0, "signed_area": twice_area / 2.0, "min_edge": lengths.min() if n else 0.0, "max_edge": lengths.max() if n else 0.0, "average_edge": mean, "edge_stddev": sqrt(variance / n) if n else 0.0, "coverage": float(covered) / target.size() if not target.is_empty() else 1.0, "alpha_threshold": threshold}


# Half-pixel centers evaluated with double-precision scalar arithmetic. Rows
# cache sorted ray intersections, avoiding Godot's single-precision polygon test.
# Boundary centers are treated as included.
static func _contains_pixel(poly: PackedVector2Array, pixel: Vector2i, bounds: Rect2, rows: Dictionary) -> bool:
	var x: float = float(pixel.x) + 0.5
	var y: float = float(pixel.y) + 0.5
	if x < bounds.position.x or x > bounds.end.x or y < bounds.position.y or y > bounds.end.y:
		return false
	if not rows.has(pixel.y):
		var crossings: Array[float] = []
		var horizontal: Array[Vector2] = []
		for i in range(poly.size()):
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			if float(a.y) == y:
				horizontal.append(Vector2(a.x, a.x))
			if float(a.y) == y and float(b.y) == y:
				horizontal.append(Vector2(minf(a.x, b.x), maxf(a.x, b.x)))
			elif (float(a.y) > y) != (float(b.y) > y):
				var cross_x: float = float(a.x) + (y - float(a.y)) * (float(b.x) - float(a.x)) / (float(b.y) - float(a.y))
				crossings.append(cross_x)
		crossings.sort()
		rows[pixel.y] = {"crossings": crossings, "horizontal": horizontal}
	var row: Dictionary = rows[pixel.y]
	for segment in row.horizontal:
		if x >= segment.x - 0.0000001 and x <= segment.y + 0.0000001:
			return true
	var right := 0
	for cross_x in row.crossings:
		if absf(cross_x - x) <= 0.0000001:
			return true
		if cross_x > x:
			right += 1
	return right % 2 == 1


# Godot's segment intersection may omit collinear overlap.
static func _segments_intersect(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	if maxf(a.x, b.x) < minf(c.x, d.x) - 0.0000001 or maxf(c.x, d.x) < minf(a.x, b.x) - 0.0000001 or maxf(a.y, b.y) < minf(c.y, d.y) - 0.0000001 or maxf(c.y, d.y) < minf(a.y, b.y) - 0.0000001:
		return false
	if Geometry2D.segment_intersects_segment(a, b, c, d) != null:
		return true
	var dx: float = float(b.x) - float(a.x)
	var dy: float = float(b.y) - float(a.y)
	var cross_c: float = dx * (float(c.y) - float(a.y)) - dy * (float(c.x) - float(a.x))
	var cross_d: float = dx * (float(d.y) - float(a.y)) - dy * (float(d.x) - float(a.x))
	if absf(cross_c) > 0.0000001 or absf(cross_d) > 0.0000001:
		return false
	return maxf(minf(a.x, b.x), minf(c.x, d.x)) <= minf(maxf(a.x, b.x), maxf(c.x, d.x)) + 0.0000001 and maxf(minf(a.y, b.y), minf(c.y, d.y)) <= minf(maxf(a.y, b.y), maxf(c.y, d.y)) + 0.0000001
