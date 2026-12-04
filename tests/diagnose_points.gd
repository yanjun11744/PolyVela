extends SceneTree
const Pipeline = preload("res://addons/polygon_workshop/core/contour_pipeline.gd")
const Resampler = preload("res://addons/polygon_workshop/core/contour_resampler.gd")
func inside(p: Vector2, poly: PackedVector2Array) -> bool:
	var yes := false
	var j := poly.size() - 1
	for i in range(poly.size()):
		var a := poly[j]
		var b := poly[i]
		if (a.y > p.y) != (b.y > p.y):
			var cross_x: float = float(a.x) + (float(p.y) - float(a.y)) * (float(b.x) - float(a.x)) / (float(b.y) - float(a.y))
			if p.x < cross_x:
				yes = not yes
		j = i
	return yes
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var image := Image.new()
	image.load(args[0])
	var a := Pipeline.analyze(image)
	var diagnostic: Array = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	for id in [1, 5]:
		var c: Dictionary = a.components[id]
		var mask := BitMap.new()
		mask.create(image.get_size())
		for p in c.pixels: mask.set_bitv(p,true)
		var rect := Rect2i(Vector2i.ZERO,image.get_size())
		mask.grow_mask(3,rect)
		for stage in ["dense", "simplified", "subdivided"]:
			var ps := Pipeline._extract(mask,rect,0.0 if stage == "dense" else 1.5)
			var poly := Resampler.subdivide(ps[0],15) if stage == "subdivided" else ps[0]
			for coords in diagnostic[id].stages[stage].uncovered:
				var p := Vector2(coords[0] + 0.5, coords[1] + 0.5)
				print(id," ",stage," ",p," precise=",inside(p,poly))
	quit()
