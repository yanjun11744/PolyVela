extends SceneTree
const Pipeline = preload("res://addons/polygon_workshop/core/contour_pipeline.gd")
const Components = preload("res://addons/polygon_workshop/core/connected_components.gd")
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("Usage: -- IMAGE X Y [OUTPUT_JSON]")
		quit(2)
		return
	var image := Image.new()
	var err := image.load(args[0])
	if err != OK:
		printerr("Image loading failed: ", err)
		quit(2)
		return
	var start := Time.get_ticks_msec()
	var analysis := Pipeline.analyze(image, 0.08, 10)
	var id := Components.at_point(analysis.components, Vector2i(int(args[1]), int(args[2])))
	if id < 0:
		printerr("Point did not hit an opaque component.")
		quit(2)
		return
	var result := Pipeline.generate(analysis, id)
	var report := {"image": args[0], "size": str(image.get_size()), "component_count": analysis.components.size(), "component_id": id, "component_pixels": analysis.components[id].pixel_count, "bounds": str(analysis.components[id].bounds), "valid": result.valid, "errors": result.errors, "elapsed_ms": Time.get_ticks_msec() - start}
	if result.valid:
		for key in ["coverage", "vertex_count", "perimeter", "area", "min_edge", "max_edge", "average_edge", "edge_stddev", "warnings"]:
			report[key] = result[key]
		for key in ["original", "padded", "polygon"]:
			var points := []
			for p in result[key]:
				points.append([p.x, p.y])
			report[key] = points
	if args.size() >= 4:
		var file := FileAccess.open(args[3], FileAccess.WRITE)
		if file == null:
			printerr("Could not write report.")
			quit(2)
			return
		file.store_string(JSON.stringify(report, "  "))
	print(JSON.stringify(report))
	quit(0 if result.valid else 1)
