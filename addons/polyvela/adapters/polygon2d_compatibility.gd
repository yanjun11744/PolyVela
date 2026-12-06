@tool
extends RefCounted
const Snapshot = preload("polygon2d_snapshot.gd")

# Reject geometry-affecting animation, inherited scenes, instances, unknown UV
# mapping, and unsupported per-vertex data instead of guessing how to migrate.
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
	if node.internal_vertex_count < 0 or node.internal_vertex_count > maxi(0, node.polygon.size() - 3):
		errors.append("Invalid internal vertex count.")
	for face in node.polygons:
		if face.size() < 3:
			errors.append("Invalid existing polygon face.")
			break
		for index in face:
			if index < 0 or index >= node.polygon.size():
				errors.append("Invalid existing polygon face.")
				break
	if node.offset != Vector2.ZERO or node.texture_offset != Vector2.ZERO or node.texture_rotation != 0.0 or node.texture_scale != Vector2.ONE:
		errors.append("Only default texture mapping and zero polygon offset are supported.")
	if node.invert_enabled: errors.append("Inverted polygons are not supported.")
	var custom_uv := not node.uv.is_empty() and node.uv != node.polygon
	if _animation_conflicts(root, node): errors.append("Animation may modify the selected node's geometry or weights.")
	var direct_errors := errors.duplicate()
	if custom_uv:
		direct_errors.append("Custom UV mapping is not supported.")
		errors.append("Custom UV mapping is not supported.")
	if not node.skeleton.is_empty() and not request.get("weights_enabled", false): direct_errors.append("A bound node requires regenerated weights.")
	elif node.skeleton.is_empty() and node.get_bone_count() > 0: warnings.append("Detached bone weights are preserved but may not match the new vertices.")
	if node == root: errors.append("Cannot create a sibling for the scene root.")
	return {"can_apply_to_existing": direct_errors.is_empty(), "can_create_new_polygon": errors.is_empty(), "blocking_errors": direct_errors, "create_blocking_errors": errors, "warnings": warnings}

static func _animation_conflicts(node: Node, target: Polygon2D) -> bool:
	if node is AnimationMixer:
		var mixer: AnimationMixer = node
		var animation_root := mixer.get_node_or_null(mixer.root_node)
		for animation_name in mixer.get_animation_list():
			var animation := mixer.get_animation(animation_name)
			if animation == null: return true
			for i in range(animation.get_track_count()):
				if not animation.track_is_enabled(i): continue
				if animation_root == null: return true
				var path := animation.track_get_path(i)
				var animated := animation_root.get_node_or_null(NodePath(str(path.get_concatenated_names())))
				if animated == null: return true
				# Method tracks can mutate any scene data, even from a different node.
				if animation.track_get_type(i) == Animation.TYPE_METHOD: return true
				if animated == target:
					if path.get_subname_count() == 0: return true
					var property := str(path.get_subname(0))
					if property in ["polygon", "uv", "polygons", "internal_vertex_count", "texture", "skeleton", "vertex_colors"] or property.begins_with("bones"):
						return true
	for child in node.get_children():
		if _animation_conflicts(child, target): return true
	return false
