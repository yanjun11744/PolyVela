extends SceneTree
const Pipeline = preload("res://addons/polygon_workshop/core/contour_pipeline.gd")
const Validator = preload("res://addons/polygon_workshop/core/contour_validator.gd")
const Resampler = preload("res://addons/polygon_workshop/core/contour_resampler.gd")
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var image := Image.new()
	if args.size() < 2 or image.load(args[0]) != OK:
		quit(2)
		return
	var analysis := Pipeline.analyze(image, 0.08, 10)
	var report := []
	for c in analysis.components:
		var grown := BitMap.new()
		grown.create(image.get_size())
		for p in c.pixels:
			grown.set_bitv(p, true)
		var rect := Rect2i(Vector2i.ZERO, image.get_size())
		grown.grow_mask(3, rect)
		var dense := Pipeline._extract(grown, rect, 0.0)
		var simplified := Pipeline._extract(grown, rect, 1.5)
		if dense.size() != 1 or simplified.size() != 1:
			report.append({"id": c.id, "error": "multiple contours"})
			continue
		var row := {"id": c.id, "stages": {}}
		for stage in ["dense", "simplified", "subdivided"]:
			var poly: PackedVector2Array = dense[0] if stage == "dense" else (simplified[0] if stage == "simplified" else Resampler.subdivide(simplified[0], 15.0))
			var missing := []
			for p in c.pixels:
				if not Geometry2D.is_point_in_polygon(Vector2(p) + Vector2(0.5, 0.5), poly):
					missing.append([p.x,p.y])
			row.stages[stage] = {"vertices": poly.size(), "uncovered_count": missing.size(), "uncovered": missing}
		report.append(row)
		print("component ", c.id, " ", row.stages.dense.uncovered_count, " ", row.stages.simplified.uncovered_count, " ", row.stages.subdivided.uncovered_count)
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	quit()
