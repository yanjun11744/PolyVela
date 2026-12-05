@tool
extends RefCounted

# Main-thread snapshot. Mutable arrays are copied and texture pixels are hashed.
static func capture(root: Node, node: Polygon2D) -> Dictionary:
	if not is_instance_valid(root) or not is_instance_valid(node) or not (node == root or root.is_ancestor_of(node)):
		return {"valid": false, "error": "Node is not in the supplied scene."}
	var texture := node.texture
	if texture == null or texture is AtlasTexture or texture is ViewportTexture:
		return {"valid": false, "error": "Unsupported or missing texture."}
	var image := texture.get_image()
	if image == null or image.is_empty() or image.get_size() != Vector2i(texture.get_size()):
		return {"valid": false, "error": "Texture image is unavailable or mismatched."}
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(image.get_data())
	var bones := []
	for i in range(node.get_bone_count()):
		bones.append({"path": node.get_bone_path(i), "weights": node.get_bone_weights(i).duplicate()})
	return {"valid": true, "root_id": root.get_instance_id(), "root_path": root.scene_file_path, "node_id": node.get_instance_id(), "parent_id": node.get_parent().get_instance_id() if node.get_parent() else 0, "owner_id": node.owner.get_instance_id() if node.owner else 0, "node_path": str(root.get_path_to(node)), "texture_id": texture.get_instance_id(), "texture_path": texture.resource_path, "texture_size": image.get_size(), "texture_format": image.get_format(), "texture_hash": hashing.finish().hex_encode(), "polygon": node.polygon.duplicate(), "uv": node.uv.duplicate(), "internal_vertex_count": node.internal_vertex_count, "polygons": node.polygons.duplicate(true), "vertex_colors": node.vertex_colors.duplicate(), "bones": bones, "skeleton": node.skeleton, "position": node.position, "rotation": node.rotation, "scale": node.scale, "skew": node.skew, "offset": node.offset, "texture_offset": node.texture_offset, "texture_rotation": node.texture_rotation, "texture_scale": node.texture_scale, "color": node.color, "invert_enabled": node.invert_enabled, "invert_border": node.invert_border, "top_level": node.top_level, "clip_children": node.clip_children, "light_mask": node.light_mask, "visibility_layer": node.visibility_layer, "use_parent_material": node.use_parent_material, "antialiased": node.antialiased, "z_index": node.z_index, "z_as_relative": node.z_as_relative, "y_sort_enabled": node.y_sort_enabled, "visible": node.visible, "modulate": node.modulate, "self_modulate": node.self_modulate, "show_behind_parent": node.show_behind_parent, "texture_filter": node.texture_filter, "texture_repeat": node.texture_repeat, "material_id": node.material.get_instance_id() if node.material else 0}

static func matches(root: Node, node: Polygon2D, baseline: Dictionary) -> bool:
	if not baseline.get("valid", false): return false
	return capture(root, node) == baseline
