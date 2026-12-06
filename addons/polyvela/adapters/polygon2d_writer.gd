@tool
extends RefCounted
const Snapshot = preload("polygon2d_snapshot.gd")
const Compatibility = preload("polygon2d_compatibility.gd")
const Pipeline = preload("../core/contour_pipeline.gd")
const Reference = preload("../core/contour_reference.gd")
const Validator = preload("../core/contour_validator.gd")
const Deviation = preload("../core/contour_deviation.gd")

# Transactions revalidate compatibility and the final stored geometry before writing.
static func prepare(root: Node, node: Polygon2D, baseline: Dictionary, preview: Dictionary, request: Dictionary, current: Dictionary, intent: String) -> Dictionary:
	var eligibility := Compatibility.check(root, node, baseline, preview, request, current)
	var allowed: bool = eligibility.can_apply_to_existing if intent == "existing" else eligibility.can_create_new_polygon if intent == "new" else eligibility.get("can_clear_skin_and_apply", false) if intent == "clear_skin" else false
	if not allowed:
		return {"valid": false, "errors": eligibility.blocking_errors if intent == "existing" else eligibility.get("create_blocking_errors", ["Invalid intent."]) if intent == "new" else eligibility.get("clear_skin_blocking_errors", ["Invalid intent."])}
	if not request.has_all(["component_id", "padding", "threshold", "max_error", "max_edge"]):
		return {"valid": false, "errors": ["Missing preview settings."]}
	var image := node.texture.get_image()
	var analysis := Pipeline.analyze(image, request.threshold)
	var ref := Reference.prepare(analysis, int(request.component_id), int(request.padding), int(request.get("min_foreign_area", 1)))
	if not ref.valid: return {"valid": false, "errors": ref.errors}
	var polygon: PackedVector2Array = preview.get("polygon", PackedVector2Array()).duplicate()
	var validation := Validator.validate(polygon, image.get_size(), ref.target, ref.others, request.threshold, 5.0, request.max_edge)
	if not validation.valid or validation.max_edge_length > request.max_edge + 0.0001:
		return {"valid": false, "errors": validation.errors + ["Final polygon or maximum edge failed validation."]}
	var dev := Deviation.measure_scalar(ref.reference, polygon, 0.25)
	# Engineering margin is not a proof of universal float error bounds.
	if not dev.valid or dev.maximum + dev.maximum_error_bound + 0.01 > request.max_error:
		return {"valid": false, "errors": ["Numerical deviation is invalid or too close to the limit."]}
	# This mapping is only valid for the explicitly checked default mapping.
	return {"valid": true, "polygon": polygon, "uv": polygon.duplicate(), "validation": validation, "deviation": dev, "root_id": root.get_instance_id(), "node_id": node.get_instance_id(), "baseline": baseline.duplicate(true), "request": request.duplicate(true), "intent": intent, "fingerprint": _fingerprint(polygon, polygon, request)}

static func apply_existing(undo: Object, root: Node, node: Polygon2D, prepared: Dictionary, current_request: Dictionary) -> Dictionary:
	if not _still_current(root, node, prepared, current_request, "existing"): return {"valid": false, "error": "Preview is outdated or incompatible."}
	_create_action(undo, "Apply PolyVela Contour", root)
	undo.add_do_property(node, "polygon", prepared.polygon)
	undo.add_do_property(node, "uv", prepared.uv)
	undo.add_undo_property(node, "polygon", node.polygon.duplicate())
	undo.add_undo_property(node, "uv", node.uv.duplicate())
	undo.commit_action()
	return {"valid": true}

static func clear_skin_and_apply(undo: Object, root: Node, node: Polygon2D, prepared: Dictionary, current_request: Dictionary) -> Dictionary:
	if not _still_current(root, node, prepared, current_request, "clear_skin"): return {"valid": false, "error": "Preview is outdated or incompatible."}
	var bones := []
	for i in range(node.get_bone_count()):
		bones.append([node.get_bone_path(i), node.get_bone_weights(i).duplicate()])
	_create_action(undo, "Clear PolyVela Bone Data and Apply Contour", root)
	_add_do_method(undo, node, "clear_bones", [])
	undo.add_do_property(node, "skeleton", NodePath(""))
	undo.add_do_property(node, "polygon", prepared.polygon)
	undo.add_do_property(node, "uv", prepared.uv)
	undo.add_undo_property(node, "polygon", node.polygon.duplicate())
	undo.add_undo_property(node, "uv", node.uv.duplicate())
	undo.add_undo_property(node, "skeleton", node.skeleton)
	for bone in bones: _add_undo_method(undo, node, "add_bone", bone)
	undo.commit_action()
	return {"valid": true}

static func create_new(undo: Object, root: Node, node: Polygon2D, prepared: Dictionary, current_request: Dictionary) -> Dictionary:
	if not _still_current(root, node, prepared, current_request, "new"): return {"valid": false, "error": "Preview is outdated or incompatible."}
	var parent := node.get_parent()
	if not is_instance_valid(parent): return {"valid": false, "error": "Parent no longer exists."}
	var created := Polygon2D.new()
	var basename := str(node.name) + "_Contour"
	var candidate := basename
	var suffix := 2
	while parent.has_node(NodePath(candidate)):
		candidate = basename + str(suffix)
		suffix += 1
	created.name = candidate
	created.texture = node.texture
	created.polygon = prepared.polygon.duplicate()
	created.uv = prepared.uv.duplicate()
	created.position = node.position
	created.rotation = node.rotation
	created.scale = node.scale
	created.skew = node.skew
	created.color = node.color
	created.z_index = node.z_index
	created.z_as_relative = node.z_as_relative
	created.y_sort_enabled = node.y_sort_enabled
	created.visible = node.visible
	created.modulate = node.modulate
	created.self_modulate = node.self_modulate
	created.show_behind_parent = node.show_behind_parent
	created.texture_filter = node.texture_filter
	created.texture_repeat = node.texture_repeat
	created.material = node.material
	created.use_parent_material = node.use_parent_material
	created.top_level = node.top_level
	created.clip_children = node.clip_children
	created.light_mask = node.light_mask
	created.visibility_layer = node.visibility_layer
	created.antialiased = node.antialiased
	_create_action(undo, "Create PolyVela Polygon2D", root)
	_add_do_method(undo, parent, "add_child", [created])
	_add_do_method(undo, created, "set_owner", [root])
	undo.add_do_reference(created)
	_add_undo_method(undo, parent, "remove_child", [created])
	undo.commit_action()
	return {"valid": true, "node": created, "warning": "New node is unskinned and overlaps the original."}

static func _still_current(root: Node, node: Polygon2D, prepared: Dictionary, current_request: Dictionary, intent: String) -> bool:
	if not prepared.get("valid", false) or not is_instance_valid(root) or not is_instance_valid(node) or prepared.get("intent", "") != intent:
		return false
	if prepared.root_id != root.get_instance_id() or prepared.node_id != node.get_instance_id() or prepared.request != current_request or not Snapshot.matches(root, node, prepared.baseline):
		return false
	if prepared.uv.size() != prepared.polygon.size() or prepared.fingerprint != _fingerprint(prepared.polygon, prepared.uv, current_request):
		return false
	var preview := {"valid": true, "preview_status": "PREVIEW_VALID", "near_threshold": false, "request_generation": current_request.get("generation", -1), "request_component": current_request.get("component_id", -1), "request_padding": current_request.get("padding", -1), "request_mode": current_request.get("mode", ""), "request_options": {}, "request_node_id": node.get_instance_id(), "request_image_hash": prepared.baseline.get("texture_hash", ""), "request_image_size": prepared.baseline.get("texture_size", Vector2i.ZERO), "request_image_format": prepared.baseline.get("texture_format", -1), "request_threshold": current_request.get("threshold", -1.0)}
	var eligibility := Compatibility.check(root, node, prepared.baseline, preview, prepared.request, current_request)
	return eligibility.can_apply_to_existing if intent == "existing" else eligibility.can_create_new_polygon if intent == "new" else eligibility.get("can_clear_skin_and_apply", false) if intent == "clear_skin" else false

static func _fingerprint(polygon: PackedVector2Array, uv: PackedVector2Array, request: Dictionary) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes([polygon, uv, request]))
	return context.finish().hex_encode()

static func _create_action(undo: Object, name: String, root: Node) -> void:
	if undo is EditorUndoRedoManager:
		undo.create_action(name, UndoRedo.MERGE_DISABLE, root)
	else:
		undo.create_action(name)


static func _add_do_method(undo: Object, object: Object, method: StringName, args: Array) -> void:
	if undo is EditorUndoRedoManager:
		undo.callv("add_do_method", [object, method] + args)
	else:
		undo.add_do_method(Callable(object, method).bindv(args))

static func _add_undo_method(undo: Object, object: Object, method: StringName, args: Array) -> void:
	if undo is EditorUndoRedoManager:
		undo.callv("add_undo_method", [object, method] + args)
	else:
		undo.add_undo_method(Callable(object, method).bindv(args))
