extends SceneTree
const Old = preload("res://tests/baseline_connected.gd")
const New = preload("res://addons/polygon_workshop/core/connected_components.gd")
const Alpha = preload("res://addons/polygon_workshop/core/alpha_mask.gd")
const Pipeline = preload("res://addons/polygon_workshop/core/contour_pipeline.gd")
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var image := Image.new()
	if args.size() < 2 or image.load(args[0]) != OK:
		quit(2)
		return
	var mask := Alpha.make(image, 0.08)
	# Warm each path once, then use five paired samples.
	Old.find(mask)
	New.find(mask)
	var times := {"components_old": [], "components_new": [], "padding_full": [], "padding_cropped": []}
	var same := true
	var same_contour := true
	var corrected_bounds := 0
	var bounds_contain_pixels := true
	for iteration in range(5):
		var t := Time.get_ticks_usec()
		var old := Old.find(mask)
		times.components_old.append(_ms(t))
		t = Time.get_ticks_usec()
		var current := New.find(mask)
		times.components_new.append(_ms(t))
		if old.size() != current.size():
			same = false
		for i in range(mini(old.size(), current.size())):
			if old[i].pixels != current[i].pixels:
				same = false
			if iteration == 0 and old[i].bounds != current[i].bounds:
				corrected_bounds += 1
			if iteration == 0:
				for point in current[i].pixels:
					if not current[i].bounds.has_point(point):
						bounds_contain_pixels = false
		var c: Dictionary = current[2]
		t = Time.get_ticks_usec()
		var full := BitMap.new()
		full.create(image.get_size())
		for p in c.pixels: full.set_bitv(p, true)
		full.grow_mask(3, Rect2i(Vector2i.ZERO, image.get_size()))
		times.padding_full.append(_ms(t))
		t = Time.get_ticks_usec()
		var crop: Rect2i = c.bounds.grow(4).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
		var local := BitMap.new()
		local.create(crop.size)
		for p in c.pixels: local.set_bitv(p - crop.position, true)
		local.grow_mask(3, Rect2i(Vector2i.ZERO, crop.size))
		times.padding_cropped.append(_ms(t))
		var a := Pipeline._extract(full, Rect2i(Vector2i.ZERO, image.get_size()), 0.0)
		var b := Pipeline._extract(local, Rect2i(Vector2i.ZERO, crop.size), 0.0)
		var restored := PackedVector2Array()
		for p in b[0]: restored.append(p + Vector2(crop.position))
		if a.size() != 1 or restored != a[0]: same_contour = false
	var stats := {}
	for key in times:
		var samples: Array = times[key]
		samples.sort()
		stats[key] = {"min": samples[0], "median": samples[2], "p95": samples[4], "max": samples[4], "samples": samples}
	var result := {"unit": "ms", "warmup_runs": 1, "measured_runs": 5, "p95_method": "nearest rank", "component_pixels_identical": same, "bounds_corrected_count": corrected_bounds, "bounds_contain_all_pixels": bounds_contain_pixels, "contours_identical": same_contour, "includes_deviation": false, "includes_repair": false, "includes_candidate_generation": false, "stats": stats}
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	f.store_string(JSON.stringify(result, "  "))
	print(JSON.stringify(result))
	quit(0 if same and same_contour and bounds_contain_pixels else 1)
func _ms(t: int) -> float:
	return (Time.get_ticks_usec() - t) / 1000.0
