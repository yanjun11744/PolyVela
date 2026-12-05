@tool
extends RefCounted
const Snapshot = preload("polygon2d_snapshot.gd")

# Conservative first version: any scene animation, inherited scene, instance,
# unknown UV mapping or per-vertex data blocks editing instead of guessing.
static func check(root: Node, node: Polygon2D, baseline: Dictionary, preview: Dictionary, request: Dictionary, current: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	if not is_instance_valid(root) or not is_instance_valid(node):
		return {"can_apply_to_existing": false, "can_create_new_polygon": false, "blocking_errors": ["Node or scene no longer exists."], "warnings": warnings}
	if not Snapshot.matches(root, node, baseline): errors.append("Preview is outdated: source node, scene, or texture changed.")
	if request != current: errors.append("Preview is outdated: parameters or component changed.")
	if preview.get("request_node_id", 0) != node.get_instance_id() or preview.get("request_image_hash", "") != baseline.get("texture_hash", "") or preview.get("request_image_size", Vector2i.ZERO) != baseline.get("texture_size", Vector2i(-1,-1)) or preview.get("request_image_format", -1) != baseline.get("texture_format", -2):
		errors.append("Preview does not match the source node or texture snapshot.")
	if preview.get("request_threshold", -1.0) != request.get("threshold", -2.0):
		errors.append("Preview alpha threshold does not match.")
	if not request.has_all(["generation", "component_id", "padding", "mode"]):
		errors.append("Preview binding is incomplete.")
	elif preview.get("request_generation", -1) != request.generation or preview.get("request_component", -1) != request.component_id or preview.get("request_padding", -1) != request.padding or preview.get("request_mode", "") != request.mode:
		errors.append("Preview does not belong to this generation, component, or mode.")
	var preview_options: Dictionary = preview.get("request_options", {})
	for key in preview_options:
		if not request.has(key) or request[key] != preview_options[key]:
			errors.append("Preview parameter binding differs: " + str(key))
			break
	if not preview.get("valid", false) or preview.get("preview_status", "") != "PREVIEW_VALID" or preview.get("near_threshold", true): errors.append("Preview failed validation or has numeric uncertainty.")
	if node != root and node.owner != root: errors.append("Node is not owned by the edited scene root.")
	if node.get_parent() == null: errors.append("Node has no parent.")
	var ancestor: Node = node
	while ancestor != null and ancestor != root:
		if not ancestor.scene_file_path.is_empty():
			errors.append("Instanced subscenes are not supported.")
			break
		ancestor = ancestor.get_parent()
	if not root.scene_file_path.is_empty() and not ResourceLoader.exists(root.scene_file_path, "PackedScene"):
		errors.append("Scene resource is unavailable for inheritance checking.")
	elif not root.scene_file_path.is_empty():
		var packed := load(root.scene_file_path) as PackedScene
		if packed == null or packed.get_state().get_base_scene_state() != null:
			errors.append("Inherited or unreadable scene is not supported.")
	if node.material != null or node.use_parent_material: errors.append("Custom or inherited materials are not supported.")
	if not node.vertex_colors.is_empty(): errors.append("Per-vertex colors require migration.")
	if node.internal_vertex_count != 0 or not node.polygons.is_empty(): errors.append("Internal vertices or custom topology are not supported.")
	if node.offset != Vector2.ZERO or node.texture_offset != Vector2.ZERO or node.texture_rotation != 0.0 or node.texture_scale != Vector2.ONE:
		errors.append("Only default texture mapping and zero polygon offset are supported.")
	if node.invert_enabled: errors.append("Inverted polygons are not supported.")
	var custom_uv := not node.uv.is_empty() and node.uv != node.polygon
	if _has_animation(root): errors.append("Scene contains animations; geometry dependencies require manual review.")
	var direct_errors := errors.duplicate()
	if custom_uv:
		direct_errors.append("Custom UV mapping is not supported.")
		errors.append("Custom UV mapping is not supported.")
	var has_skin := node.get_bone_count() > 0 or not node.skeleton.is_empty()
	if has_skin: direct_errors.append("Skinned or skeleton-bound nodes cannot be overwritten.")
	var clear_errors := errors.duplicate()
	if custom_uv: clear_errors.erase("Custom UV mapping is not supported.")
	if not has_skin: clear_errors.append("No bone data or skeleton path to clear.")
	if node == root: errors.append("Cannot create a sibling for the scene root.")
	return {"can_apply_to_existing": direct_errors.is_empty(), "can_create_new_polygon": errors.is_empty(), "can_clear_skin_and_apply": clear_errors.is_empty(), "blocking_errors": direct_errors, "create_blocking_errors": errors, "clear_skin_blocking_errors": clear_errors, "warnings": warnings}

static func _has_animation(node: Node) -> bool:
	if node is AnimationMixer and not node.get_animation_list().is_empty(): return true
	for child in node.get_children():
		if _has_animation(child): return true
	return false
