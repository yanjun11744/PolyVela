extends SceneTree
const Pipeline = preload("res://addons/polygon_workshop/core/contour_pipeline.gd")
const Reference = preload("res://addons/polygon_workshop/core/contour_reference.gd")
const Validator = preload("res://addons/polygon_workshop/core/contour_validator.gd")
const Deviation = preload("res://addons/polygon_workshop/core/contour_deviation.gd")
const Resampler = preload("res://addons/polygon_workshop/core/contour_resampler.gd")
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var image := Image.new()
	if args.size() < 3 or image.load(args[0]) != OK:
		quit(2)
		return
	var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	var analysis := Pipeline.analyze(image, 0.08, 10)
	var output := []
	for component in analysis.components:
		var ref := Reference.prepare(analysis, component.id, 3)
		var row := {"id": component.id, "stages": {"original_component_mask": {"pixel_count": component.pixel_count}, "isolated_component_mask": {"pixel_count": component.pixel_count}}}
		if not ref.valid:
			row["errors"] = ref.errors
			output.append(row)
			continue
		row.stages["padded_mask"] = {"padding": 3, "bounds_origin": str(ref.crop_origin)}
		var simplified := Resampler.simplify(ref.reference, 1.5)
		var sampled := Resampler.uniform(simplified, 15.0)
		var final_data: Dictionary = report.results[component.id].modes.auto
		var final := PackedVector2Array()
		if final_data.valid:
			for p in final_data.polygon: final.append(Vector2(p[0],p[1]))
		for pair in [["dense_reference", ref.reference], ["simplified", simplified], ["resampled", sampled], ["final", final]]:
			var start := Time.get_ticks_usec()
			var poly: PackedVector2Array = pair[1]
			var check := Validator.validate(poly, analysis.size, ref.target, ref.others, 0.08, 5.0, 30.0)
			var dev := Deviation.validate_limit(ref.reference, poly, 3.0)
			row.stages[pair[0]] = {"valid": check.valid, "errors": check.errors, "vertex_count": check.vertex_count, "area": check.area, "perimeter": check.perimeter, "min_edge": check.min_edge, "max_edge": check.max_edge, "mean_edge": check.average_edge, "coverage": check.coverage, "uncovered_count": check.uncovered_pixel_count, "foreign_count": check.foreign_pixel_count, "deviation": dev, "validation_ms": (Time.get_ticks_usec()-start)/1000.0}
		row.stages["repaired"] = {"note": "see final and recorded repair operations", "iterations": final_data.get("repair_iterations", 0), "operations": final_data.get("operations", [])}
		row["first_invalid_stage"] = "none"
		for stage in ["dense_reference", "simplified", "resampled", "final"]:
			if not row.stages[stage].valid:
				row.first_invalid_stage = stage
				break
		output.append(row)
		print("diagnostic ", component.id)
	var f := FileAccess.open(args[2], FileAccess.WRITE)
	f.store_string(JSON.stringify(output, "  "))
	quit()
