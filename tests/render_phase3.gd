extends SceneTree
const Pipeline = preload("res://addons/polygon_workshop/core/contour_pipeline.gd")
const Resampler = preload("res://addons/polygon_workshop/core/contour_resampler.gd")
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		quit(2)
		return
	var image := Image.new()
	if image.load(args[0]) != OK:
		quit(2)
		return
	var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	var previous: Array = JSON.parse_string(FileAccess.get_file_as_string(args[2].path_join("diagnostics/stages.json")))
	var analysis := Pipeline.analyze(image, 0.08, 10)
	for row in report.results:
		if not row.modes.has("auto") or not row.modes.auto.valid: continue
		var c: Dictionary = analysis.components[int(row.id)]
		var crop: Rect2i = c.bounds.grow(14).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
		var base := _base(image, crop)
		var final: Array = row.modes.auto.polygon
		var ref: Array = row.modes.auto.reference
		var image_auto := base.duplicate()
		_draw(image_auto, final, crop.position, Color.DODGER_BLUE)
		if row.modes.auto.has("deviation_max_point"):
			var worst: Array = row.modes.auto.deviation_max_point
			_mark(image_auto, Vector2i(int(worst[0]), int(worst[1])) - crop.position, Color.RED, 2)
		image_auto.save_png(args[2].path_join("auto_quality/component_%d.png" % int(row.id)))
		if int(row.id) in [1, 5]:
			var reference_image := base.duplicate()
			_draw(reference_image, ref, crop.position, Color.CYAN)
			var old_mask := BitMap.new()
			old_mask.create(image.get_size())
			for point in c.pixels: old_mask.set_bitv(point, true)
			var rect := Rect2i(Vector2i.ZERO, image.get_size())
			old_mask.grow_mask(3, rect)
			var extracted := Pipeline._extract(old_mask, rect, 1.5)
			var prior := Resampler.subdivide(extracted[0], 15.0)
			var prior_image := base.duplicate()
			_draw(prior_image, _to_array(prior), crop.position, Color.ORANGE)
			for p in previous[int(row.id)].stages.subdivided.uncovered:
				_mark(prior_image, Vector2i(int(p[0]), int(p[1])) - crop.position, Color.MAGENTA, 3)
			_join([base, reference_image, prior_image, image_auto]).save_png(args[2].path_join("diagnostics/component_%d.png" % int(row.id)))
		if int(row.id) == 2 and row.modes.uniform.valid:
			var reference_poly := PackedVector2Array()
			for p in row.modes.uniform.reference: reference_poly.append(Vector2(p[0],p[1]))
			var simplified := Resampler.simplify(reference_poly, 1.5)
			var before := Resampler.uniform(simplified, 15.0)
			var before_image := base.duplicate()
			_draw(before_image, _to_array(before), crop.position, Color.ORANGE)
			var after_image := base.duplicate()
			_draw(after_image, row.modes.uniform.polygon, crop.position, Color.DODGER_BLUE)
			_join([before_image, after_image]).save_png(args[2].path_join("repair/near_arm_uniform.png"))
			_join([base, before_image, after_image, image_auto]).save_png(args[2].path_join("comparison.png"))
	quit()
func _base(source: Image, rect: Rect2i) -> Image:
	var result := Image.create(rect.size.x, rect.size.y, false, Image.FORMAT_RGBA8)
	for y in range(rect.size.y):
		for x in range(rect.size.x):
			var shade := 0.88 if (x / 10 + y / 10) % 2 == 0 else 0.76
			var color := source.get_pixel(rect.position.x + x, rect.position.y + y)
			result.set_pixel(x, y, Color(shade,shade,shade).lerp(color, color.a))
	return result
func _draw(img: Image, points: Array, origin: Vector2i, color: Color) -> void:
	for i in range(points.size()):
		var a := Vector2(points[i][0],points[i][1]) - Vector2(origin)
		var next: Array = points[(i + 1) % points.size()]
		var b := Vector2(next[0],next[1]) - Vector2(origin)
		var steps := maxi(1, ceili(a.distance_to(b) * 2))
		for j in range(steps + 1):
			var p := Vector2i(a.lerp(b, float(j) / steps).round())
			_mark(img,p,color,0)
		_mark(img,Vector2i(a.round()),Color.WHITE,1)
func _mark(img: Image, p: Vector2i, color: Color, radius: int) -> void:
	for y in range(p.y-radius,p.y+radius+1):
		for x in range(p.x-radius,p.x+radius+1):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height(): img.set_pixel(x,y,color)
func _join(images: Array) -> Image:
	var result := Image.create(images[0].get_width() * images.size(), images[0].get_height(), false, Image.FORMAT_RGBA8)
	for i in range(images.size()): result.blit_rect(images[i], Rect2i(Vector2i.ZERO, images[i].get_size()), Vector2i(i * images[0].get_width(),0))
	return result
func _to_array(poly: PackedVector2Array) -> Array:
	var result := []
	for p in poly: result.append([p.x,p.y])
	return result
