extends SceneTree
const Snapshot = preload("res://addons/polyvela/adapters/polygon2d_snapshot.gd")
const Compatibility = preload("res://addons/polyvela/adapters/polygon2d_compatibility.gd")
const Writer = preload("res://addons/polyvela/adapters/polygon2d_writer.gd")
const Preview = preload("res://addons/polyvela/editor/preview_controller.gd")
var checks := 0
var failures := 0
func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", label)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var root := Node2D.new()
	root.name = "Scene"
	get_root().add_child(root)
	var image := Image.create(48, 48, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	image.fill_rect(Rect2i(10, 10, 20, 20), Color.WHITE)
	var node := Polygon2D.new()
	node.name = "Unskinned"
	node.texture = ImageTexture.create_from_image(image)
	node.polygon = PackedVector2Array([Vector2(8,8), Vector2(32,8), Vector2(32,32), Vector2(8,32)])
	node.position = Vector2(7, 9)
	root.add_child(node)
	node.owner = root
	var source_polygon := node.polygon.duplicate()
	var source_uv := node.uv.duplicate()
	var snap := Snapshot.capture(root, node)
	var preview = Preview.new()
	preview.set_snapshot({"valid": true, "image": image, "node_id": node.get_instance_id()})
	preview.component_id = 0
	preview.invalidate()
	var options := {"spacing": 8.0, "min_spacing": 5.0, "max_edge": 15.0, "max_error": 3.0, "tolerance": 1.5}
	var result: Dictionary = preview.generate("uniform", 2, options, preview.generation)
	check(result.valid and result.preview_status == "PREVIEW_VALID", "fixture preview is valid")
	var request := {"generation": preview.generation, "component_id": 0, "padding": 2, "threshold": 0.08, "max_error": 3.0, "max_edge": 15.0, "spacing": 8.0, "min_spacing": 5.0, "tolerance": 1.5, "mode": "uniform"}
	var allowed := Compatibility.check(root, node, snap, result, request, request)
	check(allowed.can_apply_to_existing and allowed.can_create_new_polygon, "default unskinned node eligible")
	var prepared := Writer.prepare(root, node, snap, result, request, request, "existing")
	check(prepared.valid and prepared.uv.size() == prepared.polygon.size(), "prepare validates stored polygon and UV")
	var undo := UndoRedo.new()
	if prepared.valid:
		var applied := Writer.apply_existing(undo, root, node, prepared, request)
		check(applied.valid and node.polygon == prepared.polygon and node.uv == prepared.uv and node.position == Vector2(7,9), "write maps coordinates and preserves transform")
		check(undo.undo() and node.polygon == source_polygon and node.uv == source_uv, "undo restores polygon and UV")
		check(undo.redo() and node.polygon == prepared.polygon and node.uv == prepared.uv, "redo restores both")
		undo.undo()
	var changed := request.duplicate()
	changed.spacing = 9.0
	check(not Writer.prepare(root, node, snap, result, request, changed, "existing").valid, "stale parameters rejected")
	var stale_result := result.duplicate(true)
	stale_result.request_generation += 1
	check(not Writer.prepare(root, node, snap, stale_result, request, request, "existing").valid, "wrong generation rejected")
	stale_result = result.duplicate(true)
	stale_result.request_image_hash = "different"
	check(not Writer.prepare(root, node, snap, stale_result, request, request, "existing").valid, "wrong source image rejected")
	node.polygon = PackedVector2Array([Vector2(1,1), Vector2(4,1), Vector2(4,4)])
	check(not Writer.prepare(root, node, snap, result, request, request, "existing").valid, "changed geometry rejected")
	node.polygon = source_polygon
	node.vertex_colors = PackedColorArray([Color.RED])
	check(not Compatibility.check(root, node, Snapshot.capture(root, node), result, request, request).can_apply_to_existing, "vertex colors rejected")
	node.vertex_colors = PackedColorArray()
	node.uv = PackedVector2Array([Vector2(0,0), Vector2(1,0), Vector2(1,1), Vector2(0,1)])
	check(not Compatibility.check(root, node, Snapshot.capture(root, node), result, request, request).can_create_new_polygon, "custom UV rejected")
	node.uv = source_uv
	node.internal_vertex_count = 1
	check(not Compatibility.check(root, node, Snapshot.capture(root, node), result, request, request).can_apply_to_existing, "internal vertices rejected")
	node.internal_vertex_count = 0
	node.polygons = [PackedInt32Array([0,1,2])]
	check(not Compatibility.check(root, node, Snapshot.capture(root, node), result, request, request).can_apply_to_existing, "custom topology rejected")
	node.polygons = []
	node.texture_offset = Vector2(1, 0)
	check(not Compatibility.check(root, node, Snapshot.capture(root, node), result, request, request).can_create_new_polygon, "unsupported mapping rejected")
	node.texture_offset = Vector2.ZERO
	var invalid := result.duplicate(true)
	invalid["valid"] = false
	check(not Writer.prepare(root, node, snap, invalid, request, request, "existing").valid, "invalid preview rejected")
	var numeric := result.duplicate(true)
	numeric["preview_status"] = "PREVIEW_WARNING"
	check(not Writer.prepare(root, node, snap, numeric, request, request, "existing").valid, "numerically uncertain preview rejected")
	var wrong := result.duplicate(true)
	wrong["polygon"] = PackedVector2Array([Vector2(0,0), Vector2(5,0), Vector2(5,5), Vector2(0,5)])
	check(not Writer.prepare(root, node, snap, wrong, request, request, "existing").valid, "final actual polygon is revalidated")
	var tampered := prepared.duplicate(true)
	if tampered.valid:
		tampered.polygon = PackedVector2Array([Vector2(0,0), Vector2(5,0), Vector2(5,5)])
		check(not Writer.apply_existing(undo, root, node, tampered, request).valid, "prepared data tampering rejected")
	var skinned := Polygon2D.new()
	skinned.name = "Skinned"
	skinned.texture = node.texture
	skinned.polygon = source_polygon
	skinned.position = Vector2(17,23)
	root.add_child(skinned)
	skinned.owner = root
	skinned.add_bone(NodePath("Bone"), PackedFloat32Array([1,1,1,1]))
	var skin_snap := Snapshot.capture(root, skinned)
	var skin_result := result.duplicate(true)
	skin_result.request_node_id = skinned.get_instance_id()
	var skin_allowed := Compatibility.check(root, skinned, skin_snap, skin_result, request, request)
	check(not skin_allowed.can_apply_to_existing and skin_allowed.can_create_new_polygon, "skinned overwrite denied but new node allowed")
	skinned.skeleton = NodePath("../Skeleton")
	skinned.add_bone(NodePath("Other"), PackedFloat32Array([0.2,0.3,0.4,0.5]))
	var custom_skin_uv := PackedVector2Array([Vector2(2,2),Vector2(5,2),Vector2(5,5),Vector2(2,5)])
	skinned.uv = custom_skin_uv
	skin_snap = Snapshot.capture(root, skinned)
	var clear_prepared := Writer.prepare(root, skinned, skin_snap, skin_result, request, request, "clear_skin")
	check(clear_prepared.valid, "explicit clear permits existing polygon")
	var skin_undo := UndoRedo.new()
	if clear_prepared.valid:
		var clear_result := Writer.clear_skin_and_apply(skin_undo, root, skinned, clear_prepared, request)
		check(clear_result.valid and skinned.get_bone_count() == 0 and skinned.skeleton.is_empty() and skinned.polygon == clear_prepared.polygon and skinned.uv == clear_prepared.uv, "clear and apply removes bone data in one action")
		check(skin_undo.undo() and skinned.polygon == source_polygon and skinned.uv == custom_skin_uv and skinned.skeleton == NodePath("../Skeleton") and skinned.get_bone_count() == 2 and skinned.get_bone_path(1) == NodePath("Other") and skinned.get_bone_weights(1) == PackedFloat32Array([0.2,0.3,0.4,0.5]), "undo restores polygon custom UV skeleton paths and weights")
		check(skin_undo.redo() and skinned.get_bone_count() == 0 and skinned.skeleton.is_empty() and skinned.polygon == clear_prepared.polygon, "redo repeats clear and apply")
		skin_undo.undo()
		var changed_skin_request := request.duplicate()
		changed_skin_request.spacing = 9.0
		check(not Writer.clear_skin_and_apply(skin_undo, root, skinned, clear_prepared, changed_skin_request).valid and skinned.get_bone_count() == 2, "stale explicit clear does not modify skin")
	skinned.polygon = PackedVector2Array()
	skinned.uv = PackedVector2Array()
	var empty_snap := Snapshot.capture(root, skinned)
	var empty_prepared := Writer.prepare(root, skinned, empty_snap, skin_result, request, request, "clear_skin")
	check(empty_prepared.valid and Writer.clear_skin_and_apply(skin_undo, root, skinned, empty_prepared, request).valid, "explicit clear applies to empty polygon")
	check(skin_undo.undo() and skinned.polygon.is_empty() and skinned.uv.is_empty() and skinned.get_bone_count() == 2, "undo empty polygon restores retained bone data")
	skin_undo.free()
	skinned.polygon = source_polygon
	skinned.clear_bones()
	skinned.skeleton = NodePath("")
	skinned.uv = PackedVector2Array()
	skinned.add_bone(NodePath("Bone"), PackedFloat32Array([1,1,1,1]))
	skin_snap = Snapshot.capture(root, skinned)
	var new_prepared := Writer.prepare(root, skinned, skin_snap, skin_result, request, request, "new")
	check(new_prepared.valid, "skinned source can prepare independent new node")
	if new_prepared.valid:
		check(not Writer.apply_existing(undo, root, skinned, new_prepared, request).valid, "new-node transaction cannot overwrite source")
		var created := Writer.create_new(undo, root, skinned, new_prepared, request)
		check(created.valid and created.node.owner == root and created.node.get_bone_count() == 0 and created.node.position == skinned.position, "new sibling is owned, unskinned and positioned")
		if created.valid:
			var new_node: Polygon2D = created.node
			check(undo.undo() and new_node.get_parent() == null, "undo removes new node")
			check(undo.redo() and new_node.get_parent() == root and new_node.owner == root, "redo restores node and owner")
			var packed := PackedScene.new()
			var path := "res://tests/output/write_fixture.tscn"
			check(packed.pack(root) == OK and ResourceSaver.save(packed, path) == OK, "save independent test scene")
			var loaded := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
			var copy := loaded.instantiate() if loaded else null
			check(copy != null and copy.has_node(NodePath(str(new_node.name))) and copy.get_node(NodePath(str(new_node.name))).polygon == new_node.polygon, "saved test scene reloads new polygon")
			if copy: copy.free()
	var mixer := AnimationPlayer.new()
	root.add_child(mixer)
	var library := AnimationLibrary.new()
	library.add_animation("move", Animation.new())
	mixer.add_animation_library("", library)
	check(not Compatibility.check(root, node, snap, result, request, request).can_apply_to_existing, "animated scene conservatively rejected")
	mixer.free()
	undo.free()
	root.free()
	print("Write transaction checks: ",checks,"; failures: ",failures)
	quit(1 if failures else 0)
