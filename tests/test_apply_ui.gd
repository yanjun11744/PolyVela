extends SceneTree
const Workshop = preload("res://addons/polyvela/editor/workshop_window.gd")
const Reader = preload("res://addons/polyvela/adapters/polygon2d_reader.gd")
const Pipeline = preload("res://addons/polyvela/core/contour_pipeline.gd")
const Reference = preload("res://addons/polyvela/core/contour_reference.gd")
const Preview = preload("res://addons/polyvela/editor/preview_controller.gd")
var checks := 0
var failures := 0
func check(value: bool, label: String) -> void:
 checks += 1
 if not value:
  failures += 1
  printerr("FAIL: ",label)
func _initialize() -> void: call_deferred("run")
func run() -> void:
 var scene := Node2D.new()
 scene.name = "Fixture"
 get_root().add_child(scene)
 var node := Polygon2D.new()
 node.name = "Polygon2D"
 node.texture = load("res://tests/fixtures/gBot_pieces.png")
 node.polygon = PackedVector2Array([Vector2(87.143,-12.8573),Vector2(9.4287,3.1427),Vector2(13.4287,357.9998),Vector2(135.143,378.5712),Vector2(155.7144,296.2855),Vector2(164.2858,-5.4287)])
 node.uv = node.polygon.duplicate()
 scene.add_child(node)
 node.owner = scene
 var old_polygon := node.polygon.duplicate()
 var old_uv := node.uv.duplicate()
 var undo := UndoRedo.new()
 var window := Workshop.new()
 get_root().add_child(window)
 await process_frame
 window.configure_write(scene, undo)
 var data := Reader.read(node)
 window.set_selection(node, data, "")
 var matcher = Preview.new()
 matcher.set_snapshot(data)
 var match_result: Dictionary = matcher.choose_existing()
 check(match_result.get("valid", false) and match_result.id == 0, "existing contour with out-of-bounds UV still matches the arm")
 var analysis: Dictionary = Pipeline.analyze(data.image, 0.08)
 var ref := Reference.prepare(analysis, 0, 3)
 check(ref.valid and ref.coverage == 1.0 and ref.foreign_pixel_count == 0, "transparent holes preserve coverage and prevent foreign intrusion")
 window.controller.component_id = 0
 window._generate()
 var deadline := Time.get_ticks_msec() + 30000
 while window.controller.result.is_empty() and Time.get_ticks_msec() < deadline: await process_frame
 check(window.controller.result.get("valid", false), "GBot arm preview passes")
 check(not window.buttons.apply.disabled, "compatible preview enables Apply")
 var generated: PackedVector2Array = window.controller.result.get("polygon", PackedVector2Array()).duplicate()
 window.buttons.apply.pressed.emit()
 check(node.polygon == generated and node.uv == generated, "Apply writes validated polygon and UV")
 check(window.buttons.apply.disabled, "Apply invalidates used preview")
 check(undo.undo() and node.polygon == old_polygon and node.uv == old_uv, "Undo restores exact original arrays")
 check(undo.redo() and node.polygon == generated and node.uv == generated, "Redo restores new arrays")
 undo.undo()
 window.controller.component_id = 0
 window._generate()
 deadline = Time.get_ticks_msec() + 30000
 while window.controller.result.is_empty() and Time.get_ticks_msec() < deadline: await process_frame
 node.position = Vector2(5, 2)
 window.buttons.apply.pressed.emit()
 check(node.polygon == old_polygon and node.uv == old_uv, "node changes reject stale preview")
 check(window.buttons.apply.disabled, "rejected stale preview disables Apply")
 var skinned := Polygon2D.new()
 skinned.name = "Skinned"
 skinned.texture = node.texture
 skinned.polygon = old_polygon.duplicate()
 skinned.uv = old_uv.duplicate()
 scene.add_child(skinned)
 skinned.owner = scene
 var weights := PackedFloat32Array()
 weights.resize(old_polygon.size())
 weights.fill(1.0)
 skinned.add_bone(NodePath("Bone"), weights)
 window.set_selection(skinned, Reader.read(skinned), "")
 window.controller.component_id = 0
 window._generate()
 deadline = Time.get_ticks_msec() + 30000
 while window.controller.result.is_empty() and Time.get_ticks_msec() < deadline: await process_frame
 check(not window.buttons.apply.disabled and window.buttons.apply.text == window.locale.text("Apply Contour"), "detached bone data offers direct apply")
 window.buttons.apply.pressed.emit()
 check(skinned.polygon != old_polygon and skinned.get_bone_count() == 1 and skinned.get_bone_weights(0) == weights, "direct apply preserves detached bone data")
 check(undo.undo() and skinned.polygon == old_polygon and skinned.get_bone_weights(0) == weights, "undo restores detached contour and retains bones")
 var skeleton := Skeleton2D.new()
 skeleton.name = "Skeleton"
 scene.add_child(skeleton)
 var bone := Bone2D.new()
 bone.name = "Bone"
 bone.set_autocalculate_length_and_angle(false)
 bone.rest = Transform2D.IDENTITY
 bone.position = Vector2(80, 100)
 bone.set_length(100)
 skeleton.add_child(bone)
 await process_frame
 skinned.skeleton = NodePath("../Skeleton")
 window.set_selection(skinned, Reader.read(skinned), "")
 window.controller.component_id = 0
 window._generate()
 deadline = Time.get_ticks_msec() + 30000
 while window.controller.result.is_empty() and Time.get_ticks_msec() < deadline: await process_frame
 check(not window.buttons.apply.disabled and not window.buttons.create.disabled and not window.buttons.has("clear_apply"), "bound node offers apply and create without clear action")
 window.buttons.apply.pressed.emit()
 check(skinned.skeleton == NodePath("../Skeleton") and skinned.polygon != old_polygon and skinned.get_bone_weights(0).size() == skinned.polygon.size(), "direct apply regenerates weights and keeps skeleton")
 check(undo.undo() and skinned.polygon == old_polygon and skinned.uv == old_uv and skinned.get_bone_count() == 1 and skinned.get_bone_weights(0) == weights, "undo restores original skin and geometry")
 window.set_selection(skinned, Reader.read(skinned), "")
 window.controller.component_id = 0
 window._generate()
 deadline = Time.get_ticks_msec() + 30000
 while window.controller.result.is_empty() and Time.get_ticks_msec() < deadline: await process_frame
 window.buttons.create.pressed.emit()
 var created := scene.get_node_or_null("Skinned_Contour") as Polygon2D
 check(created != null and created.get_bone_count() == 1 and skinned.polygon == old_polygon and skinned.get_bone_weights(0) == weights, "create keeps original skin and adds skinned sibling")
 if created != null:
  check(undo.undo() and scene.get_node_or_null("Skinned_Contour") == null, "undo removes created node")
 var ring := Image.create(30, 30, false, Image.FORMAT_RGBA8)
 ring.fill(Color.TRANSPARENT)
 ring.fill_rect(Rect2i(2,2,24,24),Color.WHITE)
 ring.fill_rect(Rect2i(7,7,14,14),Color.TRANSPARENT)
 ring.fill_rect(Rect2i(12,12,3,3),Color.WHITE)
 var ring_analysis := Pipeline.analyze(ring, 0.08)
 check(not Reference.prepare(ring_analysis,0,0).valid, "foreign component inside hole is rejected")
 window.queue_free()
 undo.free()
 scene.queue_free()
 print("Apply UI checks: ",checks,"; failures: ",failures)
 quit(1 if failures else 0)
