@tool
extends RefCounted

# Samples each source edge with a maximum gap of spacing, in both directions.
# The true directed maximum lies between the measured maximum and maximum + gap/2,
# because distance to a closed set is 1-Lipschitz. This is not exact Hausdorff.
static func measure(a: PackedVector2Array, b: PackedVector2Array, spacing: float = 2.0) -> Dictionary:
	if a.size() < 3 or b.size() < 3 or spacing <= 0:
		return {"valid": false}
	var ab := _directed(a, b, spacing)
	var ba := _directed(b, a, spacing)
	var worst: Dictionary = ab if ab.maximum >= ba.maximum else ba
	return {"maximum_point": worst.maximum_point, "nearest_point": worst.nearest_point, "direction": "reference_to_candidate" if ab.maximum >= ba.maximum else "candidate_to_reference", "valid": true, "maximum": maxf(ab.maximum, ba.maximum), "mean": (ab.sum + ba.sum) / (ab.count + ba.count), "sampling_spacing": spacing, "maximum_error_bound": spacing / 2.0, "method": "bidirectional edge sampling; point-to-segment"}

static func _directed(a: PackedVector2Array, b: PackedVector2Array, spacing: float) -> Dictionary:
	var maximum := 0.0
	var total := 0.0
	var count := 0
	var maximum_point := Vector2.ZERO
	var nearest_point := Vector2.ZERO
	for i in range(a.size()):
		var p := a[i]
		var q := a[(i + 1) % a.size()]
		var steps := maxi(1, ceili(p.distance_to(q) / spacing))
		for j in range(steps):
			var sample := p.lerp(q, float(j) / steps)
			var closest := INF
			var nearest := Vector2.ZERO
			for k in range(b.size()):
				var projected := Geometry2D.get_closest_point_to_segment(sample, b[k], b[(k + 1) % b.size()])
				var dist := sample.distance_squared_to(projected)
				if dist < closest:
					closest = dist
					nearest = projected
			var d := sqrt(closest)
			if d > maximum:
				maximum = d
				maximum_point = sample
				nearest_point = nearest
			total += d
			count += 1
	return {"maximum": maximum, "sum": total, "count": count, "maximum_point": [maximum_point.x, maximum_point.y], "nearest_point": [nearest_point.x, nearest_point.y]}

# Refine only ambiguous comparisons. Spacing/2 bounds the unsampled directed
# maximum because every point on a closed edge is within spacing/2 of a sample
# and distance to the other closed contour is 1-Lipschitz.
static func validate_limit(a: PackedVector2Array, b: PackedVector2Array, limit: float, steps: Array = [2.0, 1.0, 0.5]) -> Dictionary:
	if limit < 0 or steps.is_empty():
		return {"valid": false, "status": "invalid_parameters"}
	var last := {}
	for step in steps:
		last = measure(a, b, float(step))
		if not last.valid:
			return {"valid": false, "status": "invalid_geometry"}
		last["upper_bound"] = last.maximum + last.maximum_error_bound
		last["limit"] = limit
		if last.upper_bound <= limit:
			last["status"] = "pass"
			return last
		if last.maximum > limit:
			last["status"] = "fail"
			return last
	last["status"] = "inconclusive"
	return last

# Uses GDScript scalar floats for interpolation and point-to-segment distance;
# input vertices remain limited by PackedVector2Array storage precision.
static func measure_scalar(a: PackedVector2Array, b: PackedVector2Array, spacing: float) -> Dictionary:
	if a.size() < 3 or b.size() < 3 or spacing <= 0:
		return {"valid": false}
	var ab := _scalar_directed(a, b, spacing)
	var ba := _scalar_directed(b, a, spacing)
	var worst: Dictionary = ab if ab.maximum >= ba.maximum else ba
	return {"valid": true, "maximum": maxf(ab.maximum, ba.maximum), "mean": (ab.sum + ba.sum) / (ab.count + ba.count), "sampling_spacing": spacing, "maximum_error_bound": spacing / 2.0, "maximum_point": worst.maximum_point, "nearest_point": worst.nearest_point, "direction": "reference_to_candidate" if ab.maximum >= ba.maximum else "candidate_to_reference", "method": "bidirectional scalar point-to-segment samples"}

static func _scalar_directed(a: PackedVector2Array, b: PackedVector2Array, spacing: float) -> Dictionary:
	var maximum := 0.0
	var total := 0.0
	var count := 0
	var max_point := [0.0, 0.0]
	var nearest_point := [0.0, 0.0]
	for i in range(a.size()):
		var p := a[i]
		var q := a[(i + 1) % a.size()]
		var dx: float = float(q.x) - float(p.x)
		var dy: float = float(q.y) - float(p.y)
		var steps := maxi(1, ceili(sqrt(dx * dx + dy * dy) / spacing))
		for j in range(steps):
			var x: float = float(p.x) + dx * j / steps
			var y: float = float(p.y) + dy * j / steps
			var best := INF
			var nx := 0.0
			var ny := 0.0
			for k in range(b.size()):
				var start := b[k]
				var end := b[(k + 1) % b.size()]
				var ex: float = float(end.x) - float(start.x)
				var ey: float = float(end.y) - float(start.y)
				var len2: float = ex * ex + ey * ey
				var t := clampf(((x - float(start.x)) * ex + (y - float(start.y)) * ey) / len2, 0.0, 1.0) if len2 > 0.0 else 0.0
				var tx: float = float(start.x) + t * ex
				var ty: float = float(start.y) + t * ey
				var distance: float = (x - tx) ** 2 + (y - ty) ** 2
				if distance < best:
					best = distance
					nx = tx
					ny = ty
			var d := sqrt(best)
			if d > maximum:
				maximum = d
				max_point = [x, y]
				nearest_point = [nx, ny]
			total += d
			count += 1
	return {"maximum": maximum, "sum": total, "count": count, "maximum_point": max_point, "nearest_point": nearest_point}
