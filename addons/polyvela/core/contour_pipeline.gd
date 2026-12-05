@tool
extends RefCounted

const AlphaMask = preload("alpha_mask.gd")
const Components = preload("connected_components.gd")
const Validator = preload("contour_validator.gd")
const Resampler = preload("contour_resampler.gd")

static func analyze(image: Image, threshold: float = 0.08, minimum_area: int = 1) -> Dictionary:
	if image == null or image.is_empty() or threshold < 0.01 or threshold > 1.0 or minimum_area < 1:
		return {"error": "Invalid image, threshold, or minimum area."}
	var mask = AlphaMask.make(image, threshold)
	# Keep every component for collision checks, including filtered noise.
	var all = Components.find(mask)
	var eligible: Array[Dictionary] = []
	for c in all:
		if c.pixel_count >= minimum_area:
			eligible.append(c)
	return {"size": image.get_size(), "mask": mask, "components": all, "eligible": eligible, "threshold": threshold}

static func generate(analysis: Dictionary, id: int, padding: int = 3, tolerance: float = 1.5, max_edge: float = 15.0) -> Dictionary:
	if not analysis.has("components") or id < 0 or id >= analysis.components.size() or padding < 0 or padding > 20 or tolerance < 0 or tolerance > 10 or max_edge <= 0:
		return {"valid": false, "errors": ["Invalid analysis or parameters."]}
	var component: Dictionary = analysis.components[id]
	var isolated: BitMap = component.mask
	var size: Vector2i = analysis.size
	var rect := Rect2i(Vector2i.ZERO, size)
	# Duplicate so the analyzed mask remains unchanged. Padding stays inside texture bounds.
	var grown := BitMap.new()
	grown.create(size)
	for p in component.pixels:
		grown.set_bitv(p, true)
	if padding:
		grown.grow_mask(padding, rect)
	var other_pixels: Array = []
	for c in analysis.components:
		if c.id != id:
			for p in c.pixels:
				other_pixels.append(p)
				if grown.get_bitv(p):
					return {"valid": false, "errors": ["Padding touches another component; reduce padding."], "component_id": id}
	# A background island not connected to the texture edge is a hole.
	if _has_hole(isolated, size):
		return {"valid": false, "errors": ["Component contains a hole; a single Polygon2D contour cannot represent it."], "component_id": id}
	var original := _extract(isolated, rect, 0.0)
	var padded := _extract(grown, rect, 0.0)
	if original.size() != 1 or padded.size() != 1:
		return {"valid": false, "errors": ["Contour extraction did not produce exactly one island."], "component_id": id}
	var reference_check := Validator.validate(padded[0], size, component.pixels, other_pixels, analysis.threshold)
	if not reference_check.valid:
		reference_check.errors.push_front("Dense reference failed validation; sampling stopped.")
		reference_check.merge({"padded": padded[0], "original": original[0], "component_id": id, "can_apply": false, "status": "invalid_reference"})
		return reference_check
	var simplified := _extract(grown, rect, tolerance)
	var chosen: PackedVector2Array = simplified[0] if simplified.size() == 1 else padded[0]
	var check := Validator.validate(chosen, size, component.pixels, other_pixels, analysis.threshold)
	var fallback := false
	if not check.valid:
		chosen = padded[0]
		fallback = true
	var output := Resampler.subdivide(chosen, max_edge)
	var validation := Validator.validate(output, size, component.pixels, other_pixels, analysis.threshold)
	if fallback:
		validation.warnings.append("Simplification was unsafe; restored the unsimplified contour.")
	validation.merge({"polygon": output, "original": original[0], "padded": padded[0], "component_id": id})
	return validation

static func _extract(mask: BitMap, rect: Rect2i, epsilon: float) -> Array[PackedVector2Array]:
	var polygons := mask.opaque_to_polygons(rect, epsilon)
	var result: Array[PackedVector2Array] = []
	for p in polygons:
		result.append(_canonical(p))
	return result

static func _canonical(poly: PackedVector2Array) -> PackedVector2Array:
	var p := poly.duplicate()
	var area := 0.0
	for i in range(p.size()):
		area += p[i].cross(p[(i + 1) % p.size()])
	if area < 0:
		p.reverse()
	if p.is_empty():
		return p
	var first := 0
	for i in range(1, p.size()):
		if p[i].y < p[first].y or (p[i].y == p[first].y and p[i].x < p[first].x):
			first = i
	var out := PackedVector2Array()
	for i in range(p.size()):
		out.append(p[(first + i) % p.size()])
	return out

static func _has_hole(mask: BitMap, size: Vector2i) -> bool:
	var seen := PackedByteArray()
	seen.resize(size.x * size.y)
	var queue: Array[Vector2i] = []
	for x in range(size.x):
		for y in [0, size.y - 1]:
			var p := Vector2i(x, y)
			if not mask.get_bitv(p) and seen[y * size.x + x] == 0:
				seen[y * size.x + x] = 1
				queue.append(p)
	for y in range(size.y):
		for x in [0, size.x - 1]:
			var p := Vector2i(x, y)
			if not mask.get_bitv(p) and seen[y * size.x + x] == 0:
				seen[y * size.x + x] = 1
				queue.append(p)
	var i := 0
	while i < queue.size():
		var p := queue[i]
		i += 1
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var q: Vector2i = p + d
			if q.x >= 0 and q.y >= 0 and q.x < size.x and q.y < size.y and not mask.get_bitv(q) and seen[q.y * size.x + q.x] == 0:
				seen[q.y * size.x + q.x] = 1
				queue.append(q)
	for y in range(size.y):
		for x in range(size.x):
			if not mask.get_bit(x, y) and seen[y * size.x + x] == 0:
				return true
	return false
