extends SceneTree
const Pipeline = preload("res://addons/polygon_workshop/core/contour_pipeline.gd")
const Reference = preload("res://addons/polygon_workshop/core/contour_reference.gd")
const Auto = preload("res://addons/polygon_workshop/core/contour_auto.gd")
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		quit(2)
		return
	var image := Image.new()
	if image.load(args[0]) != OK:
		quit(2)
		return
	var analysis := Pipeline.analyze(image, 0.08, 10)
	var results := []
	for c in analysis.components:
		var ref := Reference.prepare(analysis, c.id, 3)
		var row := {"id": c.id, "pixels": c.pixel_count, "reference_valid": ref.valid, "reference_errors": ref.errors, "modes": {}}
		if ref.valid:
			for mode in ["preserve", "uniform", "adaptive", "auto"]:
				var result := Auto.generate(ref.reference, analysis.size, ref.target, ref.others, mode, {"spacing": 15.0, "max_edge": 30.0, "max_error": 3.0, "tolerance": 1.5, "max_iterations": 8, "max_vertices": 2048, "budget_ms": 15000.0})
				var data := {"valid": result.valid, "can_apply": result.can_apply, "status": result.status, "actual_mode": result.get("actual_mode", ""), "fallback_used": result.get("fallback_used", false), "fallback_reason": result.get("fallback_reason", ""), "candidates": result.get("candidates", []), "processing_time_ms": result.get("processing_time_ms", 0), "repair_iterations": result.get("repair_iterations", 0)}
				if result.valid:
					var v: Dictionary = result.validation
					data.merge({"vertices": v.vertex_count, "coverage": v.coverage, "foreign_pixels": v.foreign_pixel_count, "min_edge": v.min_edge_length, "max_edge": v.max_edge_length, "mean_edge": v.mean_edge_length, "edge_cv": v.edge_length_coefficient_of_variation, "deviation_observed": result.deviation.maximum, "deviation_upper_bound": result.deviation.upper_bound, "deviation_step": result.deviation.sampling_spacing, "deviation_max_point": result.deviation.maximum_point, "deviation_nearest_point": result.deviation.nearest_point, "deviation_direction": result.deviation.direction, "polygon": _points(result.polygon), "reference": _points(ref.reference), "operations": result.repair_operations})
				row.modes[mode] = data
		results.append(row)
		print("component ", c.id, " complete")
	var file := FileAccess.open(args[1], FileAccess.WRITE)
	file.store_string(JSON.stringify({"image": args[0], "threshold": 0.08, "results": results}, "  "))
	quit()
func _points(poly: PackedVector2Array) -> Array:
	var out := []
	for p in poly: out.append([p.x,p.y])
	return out
