extends SceneTree
const Old = preload("res://tests/baseline_connected.gd")
const New = preload("res://addons/polygon_workshop/core/connected_components.gd")
const Alpha = preload("res://addons/polygon_workshop/core/alpha_mask.gd")
func _initialize() -> void:
	var im := Image.new()
	im.load(OS.get_cmdline_user_args()[0])
	var mask := Alpha.make(im, 0.08)
	var a := Old.find(mask)
	var b := New.find(mask)
	for i in range(a.size()):
		print(i, " points_equal=", a[i].pixels == b[i].pixels, " bounds=", a[i].bounds, " -> ", b[i].bounds)
	quit()
