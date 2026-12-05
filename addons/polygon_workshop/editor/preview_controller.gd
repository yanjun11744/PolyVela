@tool
extends RefCounted
const Cache = preload("../core/contour_cache.gd")
const Components = preload("../core/connected_components.gd")
const Validator = preload("../core/contour_validator.gd")
const Deviation = preload("../core/contour_deviation.gd")

var cache = Cache.new()
var snapshot := {}
var component_id := -1
var result := {}
var generation := 0
var threshold := 0.08
var minimum_area := 10
var async_components := false
var component_data: Array[Dictionary] = []
var image_hash := ""

func clear() -> void:
	generation += 1
	snapshot = {}
	image_hash = ""
	component_data = []
	component_id = -1
	result = {}
	cache = Cache.new()

func set_snapshot(value: Dictionary) -> void:
	clear()
	snapshot = value
	if value.get("valid", false):
		var context := HashingContext.new()
		context.start(HashingContext.HASH_SHA256)
		context.update(value.image.get_data())
		image_hash = context.finish().hex_encode()
		cache.set_image(value.image)
		cache.set_threshold(threshold)

func invalidate() -> void:
	generation += 1
	result = {}

func set_threshold(value: float) -> void:
	if not is_equal_approx(threshold, value):
		threshold = value
		cache.set_threshold(value)
		component_id = -1
		invalidate()

func components() -> Array:
	if async_components:
		return component_data
	if not snapshot.get("valid", false):
		return []
	return cache.analysis().get("components", [])

func choose_point(point: Vector2i) -> int:
	var items: Array[Dictionary] = components()
	var id := Components.at_point(items, point)
	if id >= 0 and items[id].pixel_count < minimum_area:
		id = -1
	component_id = id
	invalidate()
	return id

func candidates(rect: Rect2i) -> Array[Dictionary]:
	var items: Array[Dictionary] = components()
	var found := Components.in_rect(items, rect)
	var result_items: Array[Dictionary] = []
	for item in found:
		if items[item.id].pixel_count >= minimum_area:
			result_items.append(item)
	return result_items

func choose_existing() -> Dictionary:
	var polygon: PackedVector2Array = snapshot.get("texture_contour", PackedVector2Array())
	if polygon.size() < 3:
		return {"valid": false, "error": snapshot.get("mapping_warning", "") if not snapshot.get("mapping_warning", "").is_empty() else "No mapped original contour; use click or rectangle selection."}
	var bounds := Rect2(polygon[0], Vector2.ZERO)
	for p in polygon: bounds = bounds.expand(p)
	var matches := []
	for c in components():
		if c.pixel_count < minimum_area or not Rect2(c.bounds).intersects(bounds): continue
		var count := 0
		var rows := {}
		for p in c.pixels:
			if Validator._contains_pixel(polygon, p, bounds, rows): count += 1
		if count > 0: matches.append({"id": c.id, "overlap": count})
	matches.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.overlap > b.overlap if a.overlap != b.overlap else a.id < b.id)
	if matches.is_empty():
		return {"valid": false, "error": "Existing contour does not overlap a component."}
	if matches.size() > 1 and matches[0].overlap == matches[1].overlap:
		return {"valid": false, "error": "Multiple components have equal overlap; select one manually."}
	component_id = matches[0].id
	invalidate()
	return {"valid": true, "id": component_id, "overlap": matches[0].overlap}

func generate(mode: String, padding: int, options: Dictionary, request_id: int) -> Dictionary:
	if request_id != generation:
		return {"stale": true, "valid": false}
	if component_id < 0 or not snapshot.get("valid", false):
		return {"valid": false, "errors": ["Select a component first."]}
	var value: Dictionary = cache.generate(component_id, padding, mode, options)
	if request_id != generation:
		return {"stale": true, "valid": false}
	if value.valid:
		var ref := cache.get_reference(component_id, padding)
		value["reference"] = ref.reference
		var simple := cache.get_simplification(component_id, padding, options.get("tolerance", 1.5), PackedVector2Array(), options.get("max_error", 3.0))
		value["simplified"] = simple.get("polygon", PackedVector2Array())
		var dev: Dictionary = value.deviation
		var limit: float = options.get("max_error", 3.0)
		var risk_margin := 0.01
		if dev.upper_bound > limit - 0.02 and dev.sampling_spacing > 0.25:
			dev = Deviation.measure_scalar(ref.reference, value.polygon, 0.25)
			dev["upper_bound"] = dev.maximum + dev.maximum_error_bound
			dev["limit"] = limit
			dev["status"] = "pass" if dev.upper_bound <= limit else ("fail" if dev.maximum > limit else "inconclusive")
			value["deviation"] = dev
		value["numeric_uncertainty"] = "Floating-point rounding is not bounded; 0.01 px is an engineering margin, not a proof."
		var flags := precision_flags(dev.get("maximum", INF), dev.get("maximum_error_bound", INF), limit, risk_margin)
		value["near_threshold"] = flags.near_threshold
		value["requires_refinement"] = flags.requires_refinement
		value["preview_status"] = flags.status
		value["engineering_margin"] = risk_margin
		if flags.status == "PREVIEW_INVALID":
			value["valid"] = false
			value["errors"] = ["High-precision observed deviation exceeds the configured limit."]
	else:
		value["preview_status"] = "PREVIEW_INVALID"
	value["request_image_hash"] = image_hash
	value["request_image_size"] = snapshot.image.get_size()
	value["request_image_format"] = snapshot.image.get_format()
	value["request_node_id"] = snapshot.get("node_id", 0)
	value["request_threshold"] = threshold
	value["request_generation"] = request_id
	value["request_component"] = component_id
	value["request_mode"] = mode
	value["request_padding"] = padding
	value["request_options"] = options.duplicate(true)
	result = value
	return value


static func precision_flags(observed: float, geometric_bound: float, limit: float, margin: float = 0.01) -> Dictionary:
	var upper := observed + geometric_bound
	if not is_finite(observed) or not is_finite(upper) or observed > limit:
		return {"status": "PREVIEW_INVALID", "near_threshold": true, "requires_refinement": false}
	var near := upper + margin > limit
	return {"status": "PREVIEW_WARNING" if near else "PREVIEW_VALID", "near_threshold": near, "requires_refinement": near}
