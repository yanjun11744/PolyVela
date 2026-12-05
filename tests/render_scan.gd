extends SceneTree
const Pipeline = preload("res://addons/polyvela/core/contour_pipeline.gd")
const Components = preload("res://addons/polyvela/core/connected_components.gd")
var crop := Rect2i()
const FONT = {"0":[7,5,5,5,7],"1":[2,6,2,2,7],"2":[7,1,7,4,7],"3":[7,1,7,1,7],"4":[5,5,7,1,1],"5":[7,4,7,1,7],"6":[7,4,7,5,7],"7":[7,1,1,1,1],"8":[7,5,7,5,7],"9":[7,5,7,1,7],".":[0,0,0,0,2],"-":[0,0,7,0,0]}
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		quit(2)
		return
	var scan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var baseline: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	var src := Image.new()
	if src.load(scan.image) != OK:
		quit(2)
		return
	var analysis := Pipeline.analyze(src, 0.08, 10)
	var component: Dictionary = analysis.components[scan.selected_component_id]
	crop = component.bounds.grow(15).intersection(Rect2i(Vector2i.ZERO, src.get_size()))
	var labels := args.has("--indices")
	var lengths := args.has("--lengths")
	var modes := ["texture", "manual", "reference", "preserve", "uniform", "adaptive"]
	var panels := []
	for mode in modes:
		var img := _base(src)
		var points: Array = []
		if mode == "manual":
			points = baseline.get("scene_polygon", baseline.get("polygon", []))
		elif mode == "reference":
			points = scan.chosen.preserve.reference
		elif scan.chosen.has(mode):
			points = scan.chosen[mode].polygon
		if not points.is_empty():
			_draw_path(img, points, labels, lengths)
			var poly := PackedVector2Array()
			for p in points:
				poly.append(Vector2(p[0], p[1]))
			for p in component.pixels:
				if not Geometry2D.is_point_in_polygon(Vector2(p) + Vector2(0.5, 0.5), poly):
					_paint(img, (p.x - crop.position.x) * 2, (p.y - crop.position.y) * 2, Color.MAGENTA)
		img.save_png(args[2].path_join(mode + ".png"))
		panels.append(img)
	var combined := Image.create(crop.size.x * 2 * panels.size(), crop.size.y * 2, false, Image.FORMAT_RGBA8)
	for i in range(panels.size()):
		combined.blit_rect(panels[i], Rect2i(Vector2i.ZERO, crop.size * 2), Vector2i(i * crop.size.x * 2, 0))
	combined.save_png(args[2].path_join("comparison.png"))
	quit()

func _base(src: Image) -> Image:
	var img := Image.create(crop.size.x * 2, crop.size.y * 2, false, Image.FORMAT_RGBA8)
	for y in range(crop.size.y):
		for x in range(crop.size.x):
			var checker := 0.88 if (x / 10 + y / 10) % 2 == 0 else 0.76
			var pixel := src.get_pixel(x + crop.position.x, y + crop.position.y)
			var color := Color(checker, checker, checker).lerp(pixel, pixel.a)
			for dy in range(2):
				for dx in range(2):
					img.set_pixel(x * 2 + dx, y * 2 + dy, color)
	return img

func _draw_path(img: Image, points: Array, show_indices: bool, show_lengths: bool) -> void:
	for i in range(points.size()):
		var a := Vector2((points[i][0] - crop.position.x) * 2, (points[i][1] - crop.position.y) * 2)
		var next: Array = points[(i + 1) % points.size()]
		var b := Vector2((next[0] - crop.position.x) * 2, (next[1] - crop.position.y) * 2)
		var edge := a.distance_to(b) / 2.0
		var color := Color.YELLOW if edge < 5 else (Color.RED if edge > 30 else Color.DODGER_BLUE)
		var n := maxi(1, ceili(a.distance_to(b)))
		for j in range(n + 1):
			var p := a.lerp(b, float(j) / n).round()
			_paint(img, int(p.x), int(p.y), color)
		for dx in range(-2, 3):
			for dy in range(-2, 3):
				_paint(img, int(a.x) + dx, int(a.y) + dy, Color.WHITE)
		if show_indices:
			_text(img, str(i), int(a.x) + 3, int(a.y) + 3)
		if show_lengths:
			var mid := (a + b) / 2
			_text(img, "%.1f" % edge, int(mid.x), int(mid.y))

func _paint(img: Image, x: int, y: int, color: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, color)

func _text(img: Image, value: String, x: int, y: int) -> void:
	for ch in value:
		var glyph: Array = FONT.get(ch, [0,0,0,0,0])
		for row in range(5):
			for col in range(3):
				if glyph[row] & (1 << (2 - col)):
					_paint(img, x + col, y + row, Color.BLACK)
		x += 4
