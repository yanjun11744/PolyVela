extends SceneTree
const InteriorMesh = preload("res://addons/polyvela/core/interior_mesh.gd")
const SkinWeights = preload("res://addons/polyvela/core/skin_weights.gd")
func _initialize() -> void: call_deferred("run")
func run() -> void:
 var viewport := SubViewport.new()
 viewport.size = Vector2i(128,128)
 viewport.transparent_bg = true
 viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
 get_root().add_child(viewport)
 var skeleton := Skeleton2D.new()
 skeleton.name = "Skeleton"
 viewport.add_child(skeleton)
 var bone := Bone2D.new()
 bone.name = "Left"
 bone.set_autocalculate_length_and_angle(false)
 bone.position = Vector2(35,50)
 bone.rest = Transform2D(0, Vector2(35,50))
 bone.set_length(25)
 skeleton.add_child(bone)
 var other := Bone2D.new()
 other.name = "Right"
 other.set_autocalculate_length_and_angle(false)
 other.position = Vector2(75,50)
 other.rest = Transform2D(0, Vector2(75,50))
 other.set_length(25)
 skeleton.add_child(other)
 var node := Polygon2D.new()
 node.name = "Mesh"
 viewport.add_child(node)
 var boundary := PackedVector2Array([Vector2(20,20),Vector2(90,20),Vector2(90,90),Vector2(20,90)])
 var mesh := InteriorMesh.generate(boundary,Vector2i(128,128),20)
 var skin := SkinWeights.generate(mesh.vertices,[{"id":"Left","start":Vector2(35,50),"end":Vector2(60,50)},{"id":"Right","start":Vector2(75,50),"end":Vector2(100,50)}])
 if not mesh.valid or not skin.valid:
  printerr("FAIL: mesh or weight generation")
  quit(1)
  return
 node.polygon = mesh.vertices
 node.uv = mesh.uv
 node.polygons = mesh.polygons
 node.internal_vertex_count = mesh.internal_vertex_count
 node.skeleton = NodePath("../Skeleton")
 node.add_bone(NodePath("Left"),skin.weights[0])
 node.add_bone(NodePath("Right"),skin.weights[1])
 var blended := false
 for weight in skin.weights[0]:
  if weight > 0.1 and weight < 0.9: blended = true
 for i in range(10): await process_frame
 var original := viewport.get_texture().get_image()
 other.rotation = 0.5
 for i in range(10): await process_frame
 var changed := viewport.get_texture().get_image()
 var before_data := original.get_data()
 var after_data := changed.get_data()
 var nonzero := false
 for value in before_data:
  if value != 0:
   nonzero = true
   break
 var passed := nonzero and blended and before_data != after_data
 print("Skin render: nonempty=",nonzero," blended=",blended," deformation_changed=",before_data != after_data)
 viewport.queue_free()
 await process_frame
 quit(0 if passed else 1)
