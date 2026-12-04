extends SceneTree
const Pipeline = preload("res://addons/polygon_workshop/core/contour_pipeline.gd")
const Reference = preload("res://addons/polygon_workshop/core/contour_reference.gd")
const Validator = preload("res://addons/polygon_workshop/core/contour_validator.gd")
const Resampler = preload("res://addons/polygon_workshop/core/contour_resampler.gd")
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var image := Image.new()
	if args.is_empty() or image.load(args[0]) != OK:
		quit(2)
		return
	var analysis := Pipeline.analyze(image, 0.08, 10)
	var failures := 0
	for c in analysis.components:
		var ref := Reference.prepare(analysis, c.id, 3)
		if not ref.valid:
			printerr("unsafe reference ",c.id, " ",ref.errors)
			failures += 1
			continue
		var simplified := Resampler.simplify(ref.reference, 1.5)
		var a := Validator.validate(simplified, analysis.size, ref.target, ref.others)
		var b := Validator.validate(Resampler.subdivide(simplified, 15.0), analysis.size, ref.target, ref.others)
		if a.uncovered_pixel_count != b.uncovered_pixel_count or a.foreign_pixel_count != b.foreign_pixel_count:
			printerr("subdivision coverage differs for component ",c.id," ",a.coverage," vs ",b.coverage)
			failures += 1
		print("component ", c.id, ": reference valid; subdivision before=", a.coverage, " after=", b.coverage)
	print("Real component invariants: ",analysis.components.size(),"; failures: ",failures)
	quit(1 if failures else 0)
