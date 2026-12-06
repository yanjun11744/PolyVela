@tool
extends RefCounted

const Pipeline = preload("contour_pipeline.gd")
const Validator = preload("contour_validator.gd")

# Uses a cropped mask with enough margin for dilation; coordinates returned to
# callers are always in the original texture coordinate system.
static func prepare(analysis: Dictionary, id: int, padding: int = 3, min_foreign_area: int = 1) -> Dictionary:
	if not analysis.has("components") or id < 0 or id >= analysis.components.size() or padding < 0 or padding > 20 or min_foreign_area < 1:
		return {"valid": false, "errors": ["Invalid component or padding."]}
	var start := Time.get_ticks_usec()
	var c: Dictionary = analysis.components[id]
	var size: Vector2i = analysis.size
	var crop: Rect2i = c.bounds.grow(padding + 1).intersection(Rect2i(Vector2i.ZERO, size))
	# Polygon2D samples the original texture, so transparent islands can remain
	# transparent inside its exterior contour. Foreign opaque components are
	# still checked by the full pixel validation below.
	var grown := BitMap.new()
	grown.create(crop.size)
	for p in c.pixels:
		grown.set_bitv(p - crop.position, true)
	var local_rect := Rect2i(Vector2i.ZERO, crop.size)
	if padding > 0:
		grown.grow_mask(padding, local_rect)
	var others := []
	var ignored := []
	var ignored_components := 0
	for component in analysis.components:
		if component.id != id:
			if component.pixel_count < min_foreign_area:
				ignored_components += 1
				ignored.append_array(component.pixels)
				continue
			for p in component.pixels:
				others.append(p)
				if crop.has_point(p) and grown.get_bitv(p - crop.position):
					return {"valid": false, "errors": ["Padding touches another component."], "can_apply": false, "conflict_component_id": component.id, "conflict_component_pixels": component.pixel_count, "conflict_pixel": p}
	var extracted := Pipeline._extract(grown, local_rect, 0.0)
	if extracted.size() != 1:
		return {"valid": false, "errors": ["Unsupported hole or multiple contour islands."], "can_apply": false}
	var reference := PackedVector2Array()
	for point in extracted[0]:
		reference.append(point + Vector2(crop.position))
	var check := Validator.validate(reference, size, c.pixels, others, analysis.threshold)
	if not check.valid:
		check.errors.push_front("Dense reference failed validation; sampling stopped.")
	check.merge({"reference": reference, "others": others, "target": c.pixels, "ignored_pixels": ignored, "ignored_component_count": ignored_components, "min_foreign_area": min_foreign_area, "size": size, "id": id, "padding": padding, "crop_origin": crop.position, "processing_time_ms": (Time.get_ticks_usec() - start) / 1000.0})
	return check
