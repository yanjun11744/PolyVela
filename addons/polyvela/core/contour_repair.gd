@tool
extends RefCounted

const Validator = preload("contour_validator.gd")
const Deviation = preload("contour_deviation.gd")
const Resampler = preload("contour_resampler.gd")
const Quality = preload("contour_quality.gd")

# Candidate edits restore actual reference vertices; never shift the whole path.
static func repair(reference: PackedVector2Array, candidate: PackedVector2Array, size: Vector2i, target: Array, others: Array, options: Dictionary = {}) -> Dictionary:
	var max_iterations: int = options.get("max_iterations", 16)
	var max_vertices: int = options.get("max_vertices", 2048)
	var limit: float = options.get("max_error", 3.0)
	var max_edge: float = options.get("max_edge", 30.0)
	var budget_ms: float = options.get("budget_ms", 10000.0)
	var started := Time.get_ticks_usec()
	if max_iterations < 0 or max_vertices < 3 or limit < 0 or max_edge <= 0 or budget_ms <= 0:
		return {"valid": false, "can_apply": false, "termination": "invalid_parameters", "errors": ["Invalid repair limits."], "iterations": 0, "operations": []}
	var protected: PackedVector2Array = options.get("protected", PackedVector2Array())
	for point in protected:
		if not reference.has(point) or not candidate.has(point):
			return {"valid": false, "can_apply": false, "termination": "missing_protected_vertex", "errors": ["Protected point is missing."], "iterations": 0, "operations": []}
	var ref_check := Validator.validate(reference, size, target, others)
	if not ref_check.valid:
		return {"valid": false, "can_apply": false, "termination": "invalid_reference", "errors": ref_check.errors, "iterations": 0, "operations": []}
	var poly := candidate.duplicate()
	var operations := []
	var termination := "iteration_limit"
	var check := {}
	var deviation := {}
	for iteration in range(max_iterations + 1):
		if poly.size() > max_vertices:
			termination = "vertex_limit"
			break
		if (Time.get_ticks_usec() - started) / 1000.0 > budget_ms:
			termination = "time_budget"
			break
		check = Validator.validate(poly, size, target, others, options.get("threshold", 0.08), options.get("min_spacing", 5.0), max_edge)
		deviation = Deviation.validate_limit(reference, poly, limit)
		if check.valid and deviation.get("status", "invalid") == "pass":
			if check.max_edge_length > max_edge + 0.0001:
				var subdivided := Resampler.subdivide(poly, max_edge)
				if subdivided.size() > max_vertices:
					termination = "vertex_limit"
					break
				operations.append({"type": "edge_length", "vertices_added": subdivided.size() - poly.size()})
				poly = subdivided
				# Revalidate the exact float coordinates after subdivision.
				check = Validator.validate(poly, size, target, others, options.get("threshold", 0.08), options.get("min_spacing", 5.0), max_edge)
				deviation = Deviation.validate_limit(reference, poly, limit)
			if check.valid and check.max_edge_length <= max_edge + 0.0001 and deviation.get("status", "invalid") == "pass":
				termination = "success"
				break
		if iteration >= max_iterations:
			break
		if poly.size() >= max_vertices:
			termination = "vertex_limit"
			break
		var worst := Quality._worst_reference_point(reference, poly)
		if worst.distance < 0.00001 or poly.has(worst.point):
			termination = "no_progress"
			break
		poly.insert(worst.edge + 1, worst.point)
		operations.append({"type": "restore_reference_vertex", "edge": worst.edge, "point": [worst.point.x, worst.point.y], "distance": worst.distance})
	var success := termination == "success"
	return {"valid": success, "can_apply": success, "termination": termination, "errors": check.get("errors", []), "polygon": poly, "iterations": operations.size(), "operations": operations, "validation": check, "deviation": deviation, "processing_time_ms": (Time.get_ticks_usec() - started) / 1000.0}
