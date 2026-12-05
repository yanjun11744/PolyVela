@tool
extends RefCounted

const Resampler = preload("contour_resampler.gd")
const Repair = preload("contour_repair.gd")
const Deviation = preload("contour_deviation.gd")
const SafeSimplify = preload("contour_simplify.gd")
const Validator = preload("contour_validator.gd")

# Only AUTO may switch modes. Explicit modes return their own outcome.
static func generate(reference: PackedVector2Array, size: Vector2i, target: Array, others: Array, requested_mode: String = "auto", options: Dictionary = {}) -> Dictionary:
	var started := Time.get_ticks_usec()
	var valid_reference := Validator.validate(reference, size, target, others)
	if not valid_reference.valid:
		return {"status": "FAILED", "valid": false, "can_apply": false, "requested_mode": requested_mode, "errors": valid_reference.errors, "fallback_reason": "invalid_reference", "candidate_count": 0, "valid_candidate_count": 0}
	var tolerance: float = options.get("tolerance", 1.5)
	var spacing: float = options.get("spacing", 15.0)
	var max_edge: float = options.get("max_edge", 30.0)
	var protected: PackedVector2Array = options.get("protected", PackedVector2Array())
	var simplified := PackedVector2Array()
	var simplification_fallback: bool = options.get("simplification_fallback", false)
	if options.has("source"):
		simplified = options.source
		var source_check := Validator.validate(simplified, size, target, others)
		var source_deviation := Deviation.validate_limit(reference, simplified, options.get("max_error", 3.0))
		for point in protected:
			if not simplified.has(point):
				source_check.valid = false
		if not source_check.valid or source_deviation.get("status", "invalid") != "pass":
			return {"status": "FAILED", "valid": false, "can_apply": false, "requested_mode": requested_mode, "errors": ["Cached source failed validation."], "candidate_count": 0, "valid_candidate_count": 0, "fallback_reason": "invalid_source"}
	else:
		var simplification := SafeSimplify.generate(reference, size, target, others, tolerance, protected, options.get("max_error", 3.0))
		if not simplification.valid:
			return {"status": "FAILED", "valid": false, "can_apply": false, "requested_mode": requested_mode, "errors": simplification.get("errors", []), "candidate_count": 0, "valid_candidate_count": 0, "fallback_reason": simplification.get("reason", "simplification_failed")}
		simplified = simplification.polygon
		simplification_fallback = not simplification.accepted
	var modes := ["adaptive", "uniform", "preserve", "reference"] if requested_mode == "auto" else [requested_mode]
	var candidates := []
	var best := {}
	var best_score := INF
	for mode in modes:
		if (Time.get_ticks_usec() - started) / 1000.0 > float(options.get("budget_ms", 10000.0)):
			break
		var poly := PackedVector2Array()
		match mode:
			"adaptive": poly = Resampler.adaptive(simplified, options.get("min_spacing", 5.0), spacing, maxf(spacing, max_edge), options.get("sensitivity", 0.5), options.get("max_error", 3.0), protected)
			"uniform": poly = Resampler.uniform(simplified, spacing, options.get("count", 0), protected)
			"preserve": poly = Resampler.subdivide(simplified, max_edge)
			"reference": poly = Resampler.subdivide(reference, max_edge)
			_: continue
		if poly.size() < 3:
			candidates.append({"mode": mode, "valid": false, "reason": "invalid_parameters_or_protected_vertex"})
			continue
		var r := Repair.repair(reference, poly, size, target, others, options)
		var candidate := {"mode": mode, "valid": r.valid, "termination": r.termination, "iterations": r.iterations}
		if r.valid:
			var v: Dictionary = r.validation
			# Quality is a multi-factor ranking, not a safety threshold.
			var score: float = r.polygon.size() / 100.0 + v.edge_length_coefficient_of_variation + v.short_edge_count * 0.02 + r.iterations * 0.02 + r.deviation.upper_bound / maxf(0.001, options.get("max_error", 3.0)) * 0.25
			candidate["score"] = score
			if score < best_score:
				best_score = score
				best = {"mode": mode, "result": r}
		candidates.append(candidate)
	if best.is_empty():
		return {"status": "FAILED", "valid": false, "can_apply": false, "requested_mode": requested_mode, "candidate_count": candidates.size(), "valid_candidate_count": 0, "candidates": candidates, "fallback_reason": "no_candidate_satisfied_hard_constraints", "processing_time_ms": (Time.get_ticks_usec() - started) / 1000.0}
	var result: Dictionary = best.result
	var nvalid := 0
	for c in candidates:
		if c.valid: nvalid += 1
	return {"status": "VALID", "valid": true, "can_apply": true, "requested_mode": requested_mode, "actual_mode": best.mode, "fallback_used": simplification_fallback or (requested_mode == "auto" and best.mode != "adaptive"), "fallback_reason": "unsafe simplification rejected" if simplification_fallback else ("AUTO selected the best validated candidate" if requested_mode == "auto" and best.mode != "adaptive" else ""), "candidate_count": candidates.size(), "valid_candidate_count": nvalid, "selected_candidate": best.mode, "repair_iterations": result.iterations, "validation_status": "valid", "warnings": [], "candidates": candidates, "polygon": result.polygon, "validation": result.validation, "deviation": result.deviation, "repair_operations": result.operations, "processing_time_ms": (Time.get_ticks_usec() - started) / 1000.0}
