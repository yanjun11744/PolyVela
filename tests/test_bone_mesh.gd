extends SceneTree
const JointReader = preload("res://addons/polyvela/adapters/skeleton_joint_reader.gd")
const InteriorMesh = preload("res://addons/polyvela/core/interior_mesh.gd")
var checks := 0
var failures := 0
func check(ok: bool, message: String) -> void:
 checks += 1
 if not ok:
  failures += 1
  printerr("FAIL: ", message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
 var root := Node2D.new()
 get_root().add_child(root)
 var skeleton := Skeleton2D.new()
 skeleton.name = "Skeleton"
 skeleton.position = Vector2(40, 30)
 root.add_child(skeleton)
 var bone := Bone2D.new()
 bone.name = "Joint"
 bone.set_autocalculate_length_and_angle(false)
 bone.rest = Transform2D.IDENTITY
 bone.position = Vector2(10, 20)
 skeleton.add_child(bone)
 var node := Polygon2D.new()
 node.name = "Polygon"
 node.position = Vector2(5, 3)
 node.offset = Vector2(2, 4)
 root.add_child(node)
 node.skeleton = NodePath("../Skeleton")
 await process_frame
 var before := JointReader.read(node)
 check(before.valid and before.joints.size() == 1, "find skeleton joint")
 if before.valid:
  check(before.joints[0].distance_to(Vector2(43,43)) < 0.001, "convert transformed joint to texture space")
  bone.position += Vector2(10,0)
  var moved := JointReader.read(node)
  check(moved.valid and moved.joints[0].distance_to(Vector2(53,43)) < 0.001 and moved != before, "pose changes alter snapshot")
  var outline := PackedVector2Array([Vector2(0,0),Vector2(100,0),Vector2(100,100),Vector2(0,100)])
  var base := InteriorMesh.generate(outline, Vector2i(100,100), 30)
  var result := InteriorMesh.generate(outline, Vector2i(100,100), 30, Rect2(), 0.5, moved.joints, 22)
  check(base.valid and result.valid and result.internal_vertex_count > base.internal_vertex_count, "joint adds internal density")
  if result.valid and base.valid:
   var local := true
   for i in range(base.vertices.size(), result.vertices.size()):
    if result.vertices[i].distance_to(moved.joints[0]) > 22.001: local = false
   check(local, "additional vertices stay inside joint radius")
   var repeat := InteriorMesh.generate(outline, Vector2i(100,100), 30, Rect2(), 0.5, moved.joints, 22)
   check(result.vertices == repeat.vertices and result.polygons == repeat.polygons, "joint refinement is deterministic")
 node.polygon = PackedVector2Array([Vector2(0,0),Vector2(10,0),Vector2(0,10)])
 node.uv = PackedVector2Array([Vector2(3,3),Vector2(20,0),Vector2(0,20)])
 check(not JointReader.read(node).valid, "custom UV rejected")
 node.uv = PackedVector2Array()
 node.skeleton = NodePath("../Missing")
 check(not JointReader.read(node).valid, "broken skeleton path rejected")
 node.skeleton = NodePath("")
 check(not JointReader.read(node).valid, "missing skeleton rejected")
 root.free()
 print("Bone mesh checks: ",checks,"; failures: ",failures)
 quit(1 if failures else 0)
