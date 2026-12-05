@tool
extends RefCounted

const Pipeline = preload("contour_pipeline.gd")
const Reference = preload("contour_reference.gd")
const SafeSimplify = preload("contour_simplify.gd")
const Auto = preload("contour_auto.gd")

var _image: Image
var _threshold := 0.08
var _analysis := {}
var _references := {}
var _simplifications := {}
var analysis_runs := 0
var reference_runs := 0
var simplification_runs := 0

# Snapshot prevents external image mutation from making cached entries stale.
func set_image(image: Image) -> void:
	_image = image.duplicate() if image != null else null
	_invalidate_analysis()

func set_threshold(value: float) -> void:
	if value != _threshold:
		_threshold = value
		_invalidate_analysis()

func analysis() -> Dictionary:
	if _analysis.is_empty():
		_analysis = Pipeline.analyze(_image, _threshold)
		analysis_runs += 1
	return _analysis

func get_reference(id: int, padding: int) -> Dictionary:
	var key := "%d:%d" % [id, padding]
	if not _references.has(key):
		_references[key] = Reference.prepare(analysis(), id, padding)
		reference_runs += 1
	return _references[key]

func get_simplification(id: int, padding: int, tolerance: float, protected: PackedVector2Array = PackedVector2Array(), max_error: float = 3.0) -> Dictionary:
	var key := Marshalls.raw_to_base64(var_to_bytes([id, padding, tolerance, max_error, protected]))
	if not _simplifications.has(key):
		var ref := get_reference(id, padding)
		if not ref.valid:
			return {"valid": false, "errors": ref.errors}
		var simplified := SafeSimplify.generate(ref.reference, ref.size, ref.target, ref.others, tolerance, protected, max_error)
		_simplifications[key] = simplified
		simplification_runs += 1
	return _simplifications[key]

func generate(id: int, padding: int, mode: String, options: Dictionary = {}) -> Dictionary:
	var ref := get_reference(id, padding)
	if not ref.valid:
		return {"valid": false, "can_apply": false, "status": "FAILED", "errors": ref.errors, "conflict_component_id": ref.get("conflict_component_id", -1), "conflict_component_pixels": ref.get("conflict_component_pixels", 0), "conflict_pixel": ref.get("conflict_pixel", Vector2i(-1, -1))}
	var simplified := get_simplification(id, padding, options.get("tolerance", 1.5), options.get("protected", PackedVector2Array()), options.get("max_error", 3.0))
	if not simplified.valid:
		return {"valid": false, "can_apply": false, "status": "FAILED", "errors": ["Simplification failed."]}
	var inputs := options.duplicate()
	inputs["source"] = simplified.polygon
	inputs["simplification_fallback"] = not simplified.accepted
	return Auto.generate(ref.reference, ref.size, ref.target, ref.others, mode, inputs)

func _invalidate_analysis() -> void:
	_analysis = {}
	_references = {}
	_simplifications = {}
