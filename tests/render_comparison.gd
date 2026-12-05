extends SceneTree
var crop := Rect2i()
# For multi-mode output use render_scan.gd, which adds vertices, edge classes and optional labels.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		quit(2)
		return
	var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var src := Image.new()
	if src.load(report.image) != OK:
		quit(2)
		return
	var points: Array = report.get("polygon", [])
	if points.is_empty():
		quit(2)
		return
	var bounds := Rect2(Vector2(points[0][0], points[0][1]), Vector2.ZERO)
	for p in points: bounds = bounds.expand(Vector2(p[0], p[1]))
	crop = Rect2i(Vector2i(bounds.position.floor()), Vector2i(bounds.size.ceil()) + Vector2i.ONE).grow(15).intersection(Rect2i(Vector2i.ZERO, src.get_size()))
	var img := Image.create(crop.size.x, crop.size.y, false, Image.FORMAT_RGBA8)
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var checker := 0.88 if (x / 10 + y / 10) % 2 == 0 else 0.76
			var pixel := src.get_pixel(x + crop.position.x, y + crop.position.y)
			img.set_pixel(x, y, Color(checker, checker, checker).lerp(pixel, pixel.a))
	_draw_path(img, report.get("scene_polygon", []), Color.RED)
	_draw_path(img, report.polygon, Color.DODGER_BLUE)
	img.resize(crop.size.x * 2, crop.size.y * 2, Image.INTERPOLATE_NEAREST)
	var err := img.save_png(args[1])
	quit(0 if err == OK else 1)
func _draw_path(img: Image, points: Array, color: Color) -> void:
	for i in range(points.size()):
		var a := Vector2(float(points[i][0]) - crop.position.x, float(points[i][1]) - crop.position.y)
		var next: Array = points[(i + 1) % points.size()]
		var b := Vector2(float(next[0]) - crop.position.x, float(next[1]) - crop.position.y)
		var count := maxi(1, ceili(a.distance_to(b) * 2))
		for j in range(count + 1):
			var p := a.lerp(b, float(j) / count).round()
			if p.x >= 0 and p.y >= 0 and p.x < img.get_width() and p.y < img.get_height():
				img.set_pixel(int(p.x), int(p.y), color)
