@tool
extends RefCounted

const Resampler = preload("contour_resampler.gd")
const Validator = preload("contour_validator.gd")
const Deviation = preload("contour_deviation.gd")

# Reuses a dense padded reference from the existing pipeline. Every candidate is
# independently validated; repair never applies a global outward expansion.
static func generate(reference: PackedVector2Array, size: Vector2i, target: Array, others: Array, mode: String, options: Dictionary = {}) -> Dictionary:
	var started := Time.get_ticks_usec()
	var spacing: float = options.get("spacing", 15.0)
	var error_limit: float = options.get("max_error", 1.5)
	var sample_gap: float = options.get("deviation_spacing", 2.0)
	var protected: PackedVector2Array = options.get("protected", PackedVector2Array()).duplicate()
	var source: PackedVector2Array = options.get("source", reference)
	if options.get("auto_corners", false):
		for point in Resampler.important_corners(source, options.get("corner_window", 8.0), options.get("corner_angle", 0.9)):
			if not protected.has(point):
				protected.append(point)
	var reference_check := Validator.validate(reference, size, target, others, options.get("threshold", 0.08))
	if not reference_check.valid:
		reference_check.errors.push_front("Dense reference is unsafe; sampling stopped.")
		reference_check["status"] = "invalid_reference"
		reference_check["can_apply"] = false
		return reference_check
	var polygon := PackedVector2Array()
	match mode:
		"original": polygon = source.duplicate()
		"preserve": polygon = Resampler.subdivide(source, spacing)
		"uniform": polygon = Resampler.uniform(source, spacing, options.get("count", 0), protected)
		"adaptive": polygon = Resampler.adaptive(source, options.get("min_spacing", 5.0), spacing, maxf(spacing, options.get("max_spacing", 30.0)), options.get("sensitivity", 0.5), error_limit, protected)
		_: return {"valid": false, "errors": ["Unknown sampling mode."]}
	if polygon.is_empty():
		return {"valid": false, "errors": ["Invalid parameters or protected vertices not in source."]}
	var geometry_us := Time.get_ticks_usec() - started
	var check_started := Time.get_ticks_usec()
	var check := Validator.validate(polygon, size, target, others, options.get("threshold", 0.08), options.get("min_spacing", 5.0), options.get("max_spacing", 30.0))
	var repair_count := 0
	if options.get("repair", true) and not check.valid and mode in ["uniform", "adaptive"]:
		# Insert the reference point most distant from the candidate at its nearest
		# candidate edge. Only reference points are restored; revalidate each step.
		for iteration in range(16):
			var repair := _worst_reference_point(reference, polygon)
			if repair.distance < 0.001:
				break
			polygon.insert(repair.edge + 1, repair.point)
			repair_count += 1
			check = Validator.validate(polygon, size, target, others, options.get("threshold", 0.08), options.get("min_spacing", 5.0), options.get("max_spacing", 30.0))
			if check.valid:
				break
	var deviation := Deviation.validate_limit(reference, polygon, error_limit, [sample_gap, sample_gap / 2.0, sample_gap / 4.0])
	if not deviation.valid:
		check.valid = false
		check.errors.append("Could not measure contour deviation.")
	elif deviation.status != "pass":
		check.valid = false
		check.errors.append("Approximate deviation plus sampling bound exceeds limit.")
	for point in protected:
		if not polygon.has(point):
			check.valid = false
			check.errors.append("Protected vertex was not retained.")
	check.merge({"polygon": polygon, "mode": mode, "maximum_contour_deviation": deviation.get("maximum", -1.0), "mean_contour_deviation": deviation.get("mean", -1.0), "deviation_sampling_spacing": deviation.get("sampling_spacing", sample_gap), "deviation_error_bound": deviation.get("maximum_error_bound", 0.0), "deviation_status": deviation.get("status", "invalid"), "deviation_upper_bound": deviation.get("upper_bound", -1.0), "deviation_method": deviation.get("method", "unavailable"), "repairs": repair_count, "sampling_time_ms": geometry_us / 1000.0, "validation_time_ms": (Time.get_ticks_usec() - check_started) / 1000.0, "processing_time_ms": (Time.get_ticks_usec() - started) / 1000.0, "protected_vertices": protected, "requested_count": options.get("count", 0), "actual_count": polygon.size(), "requested_count_satisfied": options.get("count", 0) <= 0 or polygon.size() == options.get("count", 0), "requested_spacing": spacing})
	return check

static func _worst_reference_point(reference: PackedVector2Array, polygon: PackedVector2Array) -> Dictionary:
	var maximum := -1.0
	var found := Vector2.ZERO
	var edge := 0
	for point in reference:
		var closest := INF
		var best_edge := 0
		for i in range(polygon.size()):
			var d := point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point, polygon[i], polygon[(i + 1) % polygon.size()]))
			if d < closest:
				closest = d
				best_edge = i
		if closest > maximum and not polygon.has(point):
			maximum = closest
			found = point
			edge = best_edge
	return {"point": found, "edge": edge, "distance": sqrt(maximum) if maximum >= 0 else 0.0}
