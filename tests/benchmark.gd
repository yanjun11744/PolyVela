extends SceneTree
const Alpha = preload("res://addons/polygon_workshop/core/alpha_mask.gd")
const Components = preload("res://addons/polygon_workshop/core/connected_components.gd")
const Pipeline = preload("res://addons/polygon_workshop/core/contour_pipeline.gd")
const Resampler = preload("res://addons/polygon_workshop/core/contour_resampler.gd")
const Validator = preload("res://addons/polygon_workshop/core/contour_validator.gd")
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		quit(2)
		return
	var start := Time.get_ticks_usec()
	var t := start
	var image := Image.new()
	if image.load(args[0]) != OK:
		quit(2)
		return
	var result := {"image_loading_ms": _ms(t)}
	t = Time.get_ticks_usec()
	var mask := Alpha.make(image, 0.08)
	result.alpha_mask_ms = _ms(t)
	t = Time.get_ticks_usec()
	var components := Components.find(mask)
	result.connected_components_ms = _ms(t)
	var id := Components.at_point(components, Vector2i(180, 700))
	var c: Dictionary = components[id]
	var rect := Rect2i(Vector2i.ZERO, image.get_size())
	t = Time.get_ticks_usec()
	var grown := BitMap.new()
	grown.create(image.get_size())
	for p in c.pixels:
		grown.set_bitv(p, true)
	grown.grow_mask(3, rect)
	result.padding_ms = _ms(t)
	t = Time.get_ticks_usec()
	var reference := Pipeline._extract(grown, rect, 0.0)[0]
	result.contour_extraction_ms = _ms(t)
	t = Time.get_ticks_usec()
	var simplified := Pipeline._extract(grown, rect, 1.0)[0]
	result.simplification_ms = _ms(t)
	t = Time.get_ticks_usec()
	var uniform := Resampler.uniform(simplified, 15.0)
	result.uniform_resampling_ms = _ms(t)
	t = Time.get_ticks_usec()
	var adaptive := Resampler.adaptive(simplified, 5, 15, 30, 0.5, 3.0)
	result.adaptive_resampling_ms = _ms(t)
	t = Time.get_ticks_usec()
	var check := Validator.validate(uniform, image.get_size(), c.pixels)
	result.validation_ms = _ms(t)
	result.validation_valid = check.valid
	result.reference_vertices = reference.size()
	result.uniform_vertices = uniform.size()
	result.adaptive_vertices = adaptive.size()
	result.total_ms = _ms(start)
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	f.store_string(JSON.stringify(result, "  "))
	print(JSON.stringify(result))
	quit()
func _ms(t: int) -> float:
	return (Time.get_ticks_usec() - t) / 1000.0
