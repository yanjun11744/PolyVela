@tool
extends RefCounted
const Resampler = preload("contour_resampler.gd")
const Validator = preload("contour_validator.gd")
const Deviation = preload("contour_deviation.gd")

# A single proposed whole-contour simplification is accepted only if all hard
# checks pass. Otherwise retain the already-validated reference unchanged.
static func generate(reference: PackedVector2Array, size: Vector2i, target: Array, others: Array, tolerance: float, protected: PackedVector2Array = PackedVector2Array(), error_limit: float = 3.0) -> Dictionary:
	var reference_check := Validator.validate(reference, size, target, others)
	if not reference_check.valid:
		return {"valid": false, "accepted": false, "errors": reference_check.errors, "reason": "invalid_reference"}
	if tolerance < 0:
		return {"valid": false, "accepted": false, "errors": ["Invalid simplification tolerance."], "reason": "invalid_parameters"}
	for point in protected:
		if not reference.has(point):
			return {"valid": false, "accepted": false, "errors": ["Protected point is not on the reference."], "reason": "invalid_parameters"}
	var candidate := Resampler.simplify(reference, tolerance, protected)
	if candidate.size() < 3:
		var unchanged := Deviation.validate_limit(reference, reference, error_limit)
		if unchanged.get("status", "invalid") != "pass":
			return {"valid": false, "accepted": false, "errors": ["Reference deviation could not be certified."], "reason": "inconclusive_reference"}
		return {"valid": true, "accepted": false, "polygon": reference.duplicate(), "validation": reference_check, "deviation": unchanged, "reason": "degenerate_simplification_rejected"}
	var check := Validator.validate(candidate, size, target, others)
	var deviation := Deviation.validate_limit(reference, candidate, error_limit)
	if check.valid and deviation.get("status", "invalid") == "pass":
		return {"valid": true, "accepted": true, "polygon": candidate, "validation": check, "deviation": deviation}
	var unchanged := Deviation.validate_limit(reference, reference, error_limit)
	if unchanged.get("status", "invalid") != "pass":
		return {"valid": false, "accepted": false, "errors": ["Reference deviation could not be certified at the requested limit."], "reason": "inconclusive_reference"}
	return {"valid": true, "accepted": false, "polygon": reference.duplicate(), "validation": reference_check, "deviation": unchanged, "reason": "unsafe_simplification_rejected", "rejected_errors": check.errors}
