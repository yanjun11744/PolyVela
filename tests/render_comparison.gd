extends SceneTree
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
	var img := Image.create(260, 395, false, Image.FORMAT_RGBA8)
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var checker := 0.88 if (x / 10 + y / 10) % 2 == 0 else 0.76
			var pixel := src.get_pixel(x + 50, y + 555)
			img.set_pixel(x, y, Color(checker, checker, checker).lerp(pixel, pixel.a))
	_draw_path(img, report.scene_polygon, Color.RED)
	_draw_path(img, report.polygon, Color.DODGER_BLUE)
	img.resize(520, 790, Image.INTERPOLATE_NEAREST)
	var err := img.save_png(args[1])
	quit(0 if err == OK else 1)
func _draw_path(img: Image, points: Array, color: Color) -> void:
	for i in range(points.size()):
		var a := Vector2(float(points[i][0]) - 50, float(points[i][1]) - 555)
		var next: Array = points[(i + 1) % points.size()]
		var b := Vector2(float(next[0]) - 50, float(next[1]) - 555)
		var count := maxi(1, ceili(a.distance_to(b) * 2))
		for j in range(count + 1):
			var p := a.lerp(b, float(j) / count).round()
			if p.x >= 0 and p.y >= 0 and p.x < img.get_width() and p.y < img.get_height():
				img.set_pixel(int(p.x), int(p.y), color)
