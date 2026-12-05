@tool
extends RefCounted
const TextureReader = preload("texture_reader.gd")

static func read(node: Node) -> Dictionary:
	if not is_instance_valid(node) or not node is Polygon2D:
		return {"valid": false, "error": "Select exactly one Polygon2D."}
	var p: Polygon2D = node
	var weights := []
	var has_weights := false
	for i in range(p.get_bone_count()):
		var w := p.get_bone_weights(i)
		weights.append({"path": str(p.get_bone_path(i)), "weights": w.duplicate()})
		for value in w:
			if value != 0.0:
				has_weights = true
	var source := TextureReader.read(p.texture)
	var result := {"valid": source.valid, "error": source.get("error", ""), "name": str(p.name), "path": str(p.get_path()), "texture": p.texture, "polygon": p.polygon.duplicate(), "uv": p.uv.duplicate(), "offset": p.offset, "position": p.position, "rotation": p.rotation, "scale": p.scale, "texture_offset": p.texture_offset, "texture_rotation": p.texture_rotation, "texture_scale": p.texture_scale, "internal_vertex_count": p.internal_vertex_count, "polygons": p.polygons.duplicate(true), "skeleton": str(p.skeleton), "bone_count": p.get_bone_count(), "bones": weights, "has_weights": has_weights}
	if not source.valid:
		return result
	result["image"] = source.image
	result["texture_size"] = source.size
	var reason := ""
	if p.texture_offset != Vector2.ZERO or not is_zero_approx(p.texture_rotation) or p.texture_scale != Vector2.ONE:
		reason = "Original contour mapping unavailable: non-default texture transform. Texture preview is still available."
	elif p.internal_vertex_count != 0 or not p.polygons.is_empty():
		reason = "Original contour mapping unavailable: internal vertices or custom topology. Texture preview is still available."
	elif p.uv.size() > 0 and p.uv.size() != p.polygon.size():
		reason = "Original contour mapping unavailable: UV and polygon vertex counts differ."
	elif p.uv.is_empty() and p.offset != Vector2.ZERO:
		reason = "Original contour mapping unavailable: non-default polygon offset without explicit UV."
	var outline := PackedVector2Array()
	if reason.is_empty():
		outline = p.uv.duplicate() if not p.uv.is_empty() else p.polygon.duplicate()
		for point in outline:
			if not is_finite(point.x) or not is_finite(point.y) or point.x < 0 or point.y < 0 or point.x > source.size.x or point.y > source.size.y:
				reason = "Original contour has UV coordinates outside the texture; use click or rectangle selection."
				outline.clear()
				break
	result["texture_contour"] = outline
	result["mapping_warning"] = reason
	return result
