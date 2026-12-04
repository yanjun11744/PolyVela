extends SceneTree
const Pipeline = preload("res://addons/polygon_workshop/core/contour_pipeline.gd")
const Alpha = preload("res://addons/polygon_workshop/core/alpha_mask.gd")
const Components = preload("res://addons/polygon_workshop/core/connected_components.gd")
const Quality = preload("res://addons/polygon_workshop/core/contour_quality.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		quit(2)
		return
	var all_start := Time.get_ticks_usec()
	var image := Image.new()
	var t := Time.get_ticks_usec()
	if image.load(args[0]) != OK:
		quit(2)
		return
	var load_ms := (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	var mask := Alpha.make(image, 0.08)
	var mask_ms := (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	var components := Components.find(mask)
	var components_ms := (Time.get_ticks_usec() - t) / 1000.0
	var analysis := {"size": image.get_size(), "mask": mask, "components": components, "threshold": 0.08}
	var id := Components.at_point(components, Vector2i(180, 700))
	if id < 0:
		printerr("NearArm selection failed")
		quit(1)
		return
	var entries := []
	var chosen := {}
	var prep := []
	var c: Dictionary = components[id]
	var others := _nearby(components, id, c.bounds.grow(40))
	for padding in [1, 2, 3, 4, 5]:
		t = Time.get_ticks_usec()
		var base := Pipeline.generate(analysis, id, padding, 0.0, 15.0)
		var base_ms := (Time.get_ticks_usec() - t) / 1000.0
		if not base.has("padded"):
			prep.append({"padding": padding, "errors": base.errors, "total_ms": base_ms})
			continue
		var grown := BitMap.new()
		grown.create(image.get_size())
		for p in c.pixels:
			grown.set_bitv(p, true)
		t = Time.get_ticks_usec()
		grown.grow_mask(padding, Rect2i(Vector2i.ZERO, image.get_size()))
		var padding_ms := (Time.get_ticks_usec() - t) / 1000.0
		for tolerance in [0.5, 1.0, 1.5, 2.0, 3.0]:
			t = Time.get_ticks_usec()
			var simplified := Pipeline._extract(grown, Rect2i(Vector2i.ZERO, image.get_size()), tolerance)
			var simplify_ms := (Time.get_ticks_usec() - t) / 1000.0
			if simplified.size() != 1:
				continue
			for spacing in [8.0, 10.0, 15.0, 20.0, 25.0, 30.0]:
				for mode in ["original", "preserve", "uniform", "adaptive"]:
					var result := Quality.generate(base.padded, image.get_size(), c.pixels, others, mode, {"source": simplified[0], "spacing": spacing, "min_spacing": 5.0, "max_spacing": 30.0, "max_error": 3.0, "deviation_spacing": 2.0, "repair": false})
					var row := {"padding": padding, "tolerance": tolerance, "spacing": spacing, "mode": mode, "valid": result.valid, "errors": result.errors, "vertices": result.get("vertex_count", 0), "mean_edge": result.get("mean_edge_length", 0), "edge_cv": result.get("edge_length_coefficient_of_variation", 0), "min_edge": result.get("min_edge_length", 0), "max_edge": result.get("max_edge_length", 0), "short_edges": result.get("short_edge_count", 0), "long_edges": result.get("long_edge_count", 0), "deviation": result.get("maximum_contour_deviation", -1), "mean_deviation": result.get("mean_contour_deviation", -1), "deviation_step": result.get("deviation_sampling_spacing", 0), "deviation_upper_bound": result.get("deviation_upper_bound", -1), "coverage": result.get("target_pixel_coverage", 0), "foreign_pixels": result.get("foreign_pixel_count", 0), "processing_time_ms": result.get("processing_time_ms", 0), "sampling_time_ms": result.get("sampling_time_ms", 0), "validation_time_ms": result.get("validation_time_ms", 0)}
					entries.append(row)
					if padding == 3 and tolerance == 1.5 and spacing == 15.0:
						chosen[mode] = {"row": row, "polygon": _points(result.get("polygon", PackedVector2Array())), "reference": _points(base.padded)}
			prep.append({"padding": padding, "tolerance": tolerance, "padding_ms": padding_ms, "simplification_ms": simplify_ms, "baseline_pipeline_ms": base_ms})
		print("Scanned padding ", padding, ", results ", entries.size())
	var regression := []
	for component in components:
		t = Time.get_ticks_usec()
		var result := Pipeline.generate(analysis, component.id, 3, 1.5, 15.0)
		regression.append({"id": component.id, "pixels": component.pixel_count, "bounds": str(component.bounds), "valid": result.valid, "errors": result.errors, "vertices": result.get("vertex_count", 0), "coverage": result.get("coverage", 0), "elapsed_ms": (Time.get_ticks_usec() - t) / 1000.0})
	var report := {"image": args[0], "threshold": 0.08, "near_arm_id": id, "scan_count": entries.size(), "max_deviation_limit": 3.0, "deviation_sampling_spacing": 2.0, "acceptance": "graded sampling; observed maximum + spacing/2 <= 3 px", "repair_during_scan": false, "entries": entries, "chosen": chosen, "components": regression, "preparation": prep, "timing": {"image_loading_ms": load_ms, "alpha_mask_ms": mask_ms, "connected_components_ms": components_ms, "total_ms": (Time.get_ticks_usec() - all_start) / 1000.0}}
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	if f == null:
		quit(2)
		return
	f.store_string(JSON.stringify(report, "  "))
	print("Completed ", entries.size(), " candidates")
	quit(0)

func _nearby(components: Array[Dictionary], id: int, bounds: Rect2i) -> Array:
	var result := []
	for c in components:
		if c.id != id and c.bounds.intersects(bounds):
			for p in c.pixels:
				if bounds.has_point(p):
					result.append(p)
	return result

func _points(poly: PackedVector2Array) -> Array:
	var out := []
	for p in poly:
		out.append([p.x, p.y])
	return out
