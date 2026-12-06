extends SceneTree
const Workshop = preload("res://addons/polyvela/editor/workshop_window.gd")
const Reader = preload("res://addons/polyvela/adapters/polygon2d_reader.gd")
const Writer = preload("res://addons/polyvela/adapters/polygon2d_writer.gd")
var checks := 0
var failures := 0
func check(value: bool, message: String) -> void:
 checks += 1
 if not value:
  failures += 1
  printerr("FAIL: ", message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
 var scene := (load("res://tests/fixtures/gbot_fixture.tscn") as PackedScene).instantiate()
 get_root().add_child(scene)
 await process_frame
 var node: Polygon2D = scene.get_node("Unskinned")
 var old_polygon := node.polygon.duplicate()
 var old_uv := node.uv.duplicate()
 var undo := UndoRedo.new()
 var window := Workshop.new()
 get_root().add_child(window)
 await process_frame
 window.configure_write(scene,undo)
 window.set_selection(node,Reader.read(node),"")
 window.controller.component_id = 1
 window.mesh_enabled.button_pressed = true
 window._generate()
 var deadline := Time.get_ticks_msec() + 30000
 while window.controller.result.is_empty() and Time.get_ticks_msec() < deadline: await process_frame
 var result: Dictionary = window.controller.result
 check(result.get("valid", false), "mesh preview generated")
 if result.get("valid", false):
  check(not window.buttons.apply.disabled, "validated mesh can be applied")
  var expected: Dictionary = result.mesh.duplicate(true)
  var prepared := Writer.prepare(scene,node,window.write_baseline,result,window.generated_request,window.generated_request,"existing")
  check(prepared.valid, "mesh transaction independently revalidated")
  if prepared.valid:
   var altered := prepared.duplicate(true)
   altered.polygons[0][0] = 100000
   check(not Writer.apply_existing(undo,scene,node,altered,window.generated_request).valid, "modified topology rejected")
  window.buttons.apply.pressed.emit()
  check(node.polygon == expected.vertices and node.uv == expected.uv and node.polygons == expected.polygons and node.internal_vertex_count == expected.internal_vertex_count, "applies polygon UV topology and internal vertex count")
  check(undo.undo() and node.polygon == old_polygon and node.uv == old_uv and node.polygons.is_empty() and node.internal_vertex_count == 0, "undo restores original geometry")
  check(undo.redo() and node.polygons == expected.polygons and node.internal_vertex_count == expected.internal_vertex_count, "redo restores mesh")
  window.set_selection(node,Reader.read(node),"")
  check(window.controller.snapshot.texture_contour.size() == expected.vertices.size() - expected.internal_vertex_count, "existing mesh recovers its boundary")
  window.controller.component_id = 1
  window.spin.mesh_spacing.value = 45
  window._generate()
  deadline = Time.get_ticks_msec() + 30000
  while window.controller.result.is_empty() and Time.get_ticks_msec() < deadline: await process_frame
  check(window.controller.result.get("valid", false) and not window.buttons.apply.disabled, "existing mesh can be regenerated")
  window.buttons.apply.pressed.emit()
  check(node.internal_vertex_count != expected.internal_vertex_count, "new density replaces existing mesh")
  check(undo.undo() and node.polygon == expected.vertices and node.polygons == expected.polygons and node.internal_vertex_count == expected.internal_vertex_count, "undo restores previous mesh topology")
 window.queue_free()
 scene.queue_free()
 for i in range(5): await process_frame
 undo.free()
 print("Mesh write checks: ", checks, "; failures: ", failures)
 quit(1 if failures else 0)
