extends SceneTree
const Pipeline = preload("res://addons/polygon_workshop/core/contour_pipeline.gd")
const Quality = preload("res://addons/polygon_workshop/core/contour_quality.gd")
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
		var base := Pipeline.generate(analysis, c.id, 3, 1.5, 15.0)
		var row := {"id": c.id, "name": "NearArm" if c.id == 2 else "Component " + str(c.id), "pixels": c.pixel_count, "bounds": str(c.bounds), "base_valid": base.valid, "base_errors": base.errors, "modes": {}}
		if base.has("padded"):
			var others := []
			for other in analysis.components:
				if other.id != c.id and other.bounds.intersects(c.bounds.grow(40)):
					for p in other.pixels:
						if c.bounds.grow(40).has_point(p):
							others.append(p)
			for mode in ["preserve", "uniform", "adaptive"]:
				var r := Quality.generate(base.padded, image.get_size(), c.pixels, others, mode, {"source": base.polygon, "spacing": 15.0, "max_error": 3.0, "deviation_spacing": 2.0, "repair": false})
				row.modes[mode] = {"valid": r.valid, "errors": r.errors, "vertices": r.get("vertex_count", 0), "coverage": r.get("target_pixel_coverage", 0), "foreign_pixels": r.get("foreign_pixel_count", 0), "deviation": r.get("maximum_contour_deviation", -1), "edge_cv": r.get("edge_length_coefficient_of_variation", 0)}
		results.append(row)
		print("Component ", c.id, " done")
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	f.store_string(JSON.stringify({"image": args[0], "results": results}, "  "))
	quit()
