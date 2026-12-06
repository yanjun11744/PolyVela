extends SceneTree
const Workshop = preload("res://addons/polyvela/editor/workshop_window.gd")
const Reader = preload("res://addons/polyvela/adapters/polygon2d_reader.gd")
const InteriorMesh = preload("res://addons/polyvela/core/interior_mesh.gd")
const Writer = preload("res://addons/polyvela/adapters/polygon2d_writer.gd")
var checks := 0
var failures := 0
func check(ok: bool, message: String) -> void:
 checks += 1
 if not ok:
  failures += 1
  printerr("FAIL: ", message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
 var scene := (load("res://tests/fixtures/gbot_fixture.tscn") as PackedScene).instantiate()
 get_root().add_child(scene)
 await process_frame
 var node: Polygon2D = scene.get_node("GBotBody_Skinned")
 var bone: Bone2D = scene.get_node("Skeleton2D/BodyBone")
 var old_polygon := node.polygon.duplicate()
 var old_uv := node.uv.duplicate()
 var old_weights := node.get_bone_weights(0).duplicate()
 var old_skeleton := node.skeleton
 var undo := UndoRedo.new()
 var window := Workshop.new()
 get_root().add_child(window)
 await process_frame
 window.configure_write(scene,undo)
 window.set_selection(node,Reader.read(node),"")
 window.controller.component_id = 1
 window.mesh_enabled.button_pressed = true
 window.joint_enabled.button_pressed = true
 window._generate()
 var deadline := Time.get_ticks_msec() + 30000
 while window.controller.result.is_empty() and Time.get_ticks_msec() < deadline: await process_frame
 var result: Dictionary = window.controller.result
 check(result.get("valid", false), "GBot skinned preview succeeds: " + str(result.get("errors", [])))
 if result.get("valid", false):
  print("GBot skin radius: ", result.skin.influence_radius, "; vertices: ", result.mesh.vertices.size(), "; nearest-bone fallback: ", result.skin.fallback_vertex_count)
  check(result.mesh.joints.size() == 2 and window.viewport.mesh_joints.size() == 2, "actual skeleton joints shown")
  check(result.has("skin") and result.skin.weights.size() == 2 and window.viewport.mesh_weights.size() == result.mesh.vertices.size(), "automatic weights calculated and visible")
  check(result.mesh.internal_vertex_count > 0 and not window.buttons.apply.disabled, "mesh generated and validated for a new node")
  var baseline := InteriorMesh.generate(result.polygon, Vector2i(node.texture.get_size()), 30)
  check(baseline.valid and result.mesh.internal_vertex_count > baseline.internal_vertex_count, "real fixture joints increase local density")
  check(result.mesh.joints[0].distance_to(Vector2(430,170)) < 0.01, "real fixture joint coordinates")
  var before_weights := node.get_bone_weights(0).duplicate()
  var before_path := node.get_bone_path(0)
  window.buttons.apply.pressed.emit()
  check(node.skeleton == old_skeleton and node.get_bone_count() == 2 and node.get_bone_weights(0).size() == node.polygon.size(), "bound node applies with regenerated weights")
  var generated_weights := node.get_bone_weights(0).duplicate()
  var direct_pack := PackedScene.new()
  var direct_path := "res://tests/output/skin_direct_roundtrip.tscn"
  var direct_saved := direct_pack.pack(scene) == OK and ResourceSaver.save(direct_pack, direct_path) == OK
  var loaded_pack := ResourceLoader.load(direct_path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene if direct_saved else null
  var loaded_scene := loaded_pack.instantiate() if loaded_pack != null else null
  var loaded_node := loaded_scene.get_node_or_null("GBotBody_Skinned") as Polygon2D if loaded_scene != null else null
  check(loaded_node != null and loaded_node.skeleton == old_skeleton and loaded_node.polygon == node.polygon and loaded_node.get_bone_weights(0) == generated_weights, "direct application persists geometry skeleton and weights")
  if loaded_scene != null: loaded_scene.free()
  check(undo.undo() and node.polygon == old_polygon and node.uv == old_uv and node.skeleton == old_skeleton and node.get_bone_count() == 1 and node.get_bone_path(0) == before_path and node.get_bone_weights(0) == before_weights, "undo restores original bound geometry and weights")
  check(undo.redo() and node.skeleton == old_skeleton and node.get_bone_count() == 2 and node.get_bone_weights(0) == generated_weights, "redo restores regenerated weights")
  check(undo.undo() and node.get_bone_weights(0) == before_weights, "second undo restores original weights")
  window.mesh_enabled.button_pressed = false
  window.set_selection(node,Reader.read(node),"")
  window.controller.component_id = 1
  window._generate()
  deadline = Time.get_ticks_msec() + 30000
  while window.controller.result.is_empty() and Time.get_ticks_msec() < deadline: await process_frame
  check(window.controller.result.get("valid", false) and window.controller.result.has("skin") and not window.buttons.apply.disabled, "contour-only preview regenerates weights")
  window.buttons.apply.pressed.emit()
  check(node.internal_vertex_count == 0 and node.skeleton == old_skeleton and node.get_bone_weights(0).size() == node.polygon.size(), "contour-only application keeps skeleton and updates weights")
  check(undo.undo() and node.polygon == old_polygon and node.get_bone_weights(0) == before_weights, "contour-only undo restores weights")
  window.mesh_enabled.button_pressed = true
  window.set_selection(node,Reader.read(node),"")
  window.controller.component_id = 1
  window._generate()
  deadline = Time.get_ticks_msec() + 30000
  while window.controller.result.is_empty() and Time.get_ticks_msec() < deadline: await process_frame
  result = window.controller.result
  var altered := result.duplicate(true)
  altered.skin.weights[0] = PackedFloat32Array([1.0])
  check(not Writer.prepare(scene,node,window.write_baseline,altered,window.generated_request,window.generated_request,"new").valid, "tampered weights rejected")
  var changed_radius := window.generated_request.duplicate(true)
  changed_radius.influence_radius += 1.0
  check(not Writer.prepare(scene,node,window.write_baseline,result,window.generated_request,changed_radius,"new").valid, "changing influence radius rejects stale preview")
  bone.position += Vector2(5,0)
  check(not Writer.prepare(scene,node,window.write_baseline,result,window.generated_request,window.generated_request,"new").valid, "changed pose rejects stale weights")
  window.show()
  window._process(0.3)
  check(window.controller.result.is_empty() and window.viewport.mesh_faces.is_empty(), "pose change invalidates displayed preview")
  window._generate()
  deadline = Time.get_ticks_msec() + 30000
  while window.controller.result.is_empty() and Time.get_ticks_msec() < deadline: await process_frame
  check(window.controller.result.get("valid", false), "preview regenerates after pose change")
  var expected_faces: Array = window.controller.result.get("mesh", {}).get("polygons", []).duplicate(true)
  window.buttons.create.pressed.emit()
  var created := scene.get_node_or_null("GBotBody_Skinned_Contour") as Polygon2D
  check(created != null and created.polygons == expected_faces and created.internal_vertex_count > 0 and created.get_node_or_null(created.skeleton) == scene.get_node("Skeleton2D") and created.get_bone_count() == 2, "bound source creates skinned mesh sibling")
  if created != null and created.get_bone_count() == 2:
   var normalized := true
   var first := created.get_bone_weights(0)
   var second := created.get_bone_weights(1)
   for i in range(created.polygon.size()):
    if absf(first[i] + second[i] - 1.0) > 0.00001: normalized = false
   check(normalized, "created weights are normalized")
  check(undo.undo() and scene.get_node_or_null("GBotBody_Skinned_Contour") == null, "undo removes mesh sibling")
  check(undo.redo() and scene.get_node_or_null("GBotBody_Skinned_Contour") == created and created.get_bone_count() == 2, "redo restores skinned mesh")
  var packed := PackedScene.new()
  var destination := "res://tests/output/skin_mesh_roundtrip.tscn"
  var saved := packed.pack(scene) == OK and ResourceSaver.save(packed, destination) == OK
  check(saved, "skinned mesh scene saves")
  if saved:
   var reloaded := ResourceLoader.load(destination, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
   var copy := reloaded.instantiate() if reloaded != null else null
   var saved_node := copy.get_node_or_null("GBotBody_Skinned_Contour") as Polygon2D if copy != null else null
   check(saved_node != null and saved_node.internal_vertex_count == created.internal_vertex_count and saved_node.polygons == created.polygons and saved_node.get_bone_count() == 2 and saved_node.get_bone_weights(0) == created.get_bone_weights(0), "saved scene reload preserves mesh and weights")
   if copy != null: copy.free()
 check(node.polygon == old_polygon and node.uv == old_uv and node.skeleton == old_skeleton and node.get_bone_weights(0) == old_weights, "preview preserves polygon UV skeleton and weights")
 window.queue_free()
 scene.queue_free()
 for i in range(5): await process_frame
 undo.free()
 print("Bone preview checks: ",checks,"; failures: ",failures)
 quit(1 if failures else 0)
