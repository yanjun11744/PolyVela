@tool
extends RefCounted

# Main-thread snapshot of the current pose, in texture coordinates. Only the
# identity UV mapping can be inverted without inferring an arbitrary warp.
static func read(node: Polygon2D) -> Dictionary:
 if not is_instance_valid(node) or not node.is_inside_tree():
  return {"valid": false, "error": "Polygon is not in the scene."}
 if node.texture_offset != Vector2.ZERO or not is_zero_approx(node.texture_rotation) or node.texture_scale != Vector2.ONE:
  return {"valid": false, "error": "Bone preview requires the default texture transform."}
 if not node.uv.is_empty() and node.uv != node.polygon:
  return {"valid": false, "error": "Bone preview does not support custom UV mapping."}
 if node.skeleton.is_empty():
  return {"valid": false, "error": "Assign a Skeleton2D to preview joint refinement."}
 var skeleton := node.get_node_or_null(node.skeleton) as Skeleton2D
 if not is_instance_valid(skeleton):
  return {"valid": false, "error": "Skeleton2D path is invalid."}
 if node.get_canvas_transform() != skeleton.get_canvas_transform():
  return {"valid": false, "error": "Polygon and skeleton must share a canvas."}
 var transform := node.global_transform
 if absf(transform.determinant()) < 0.000001:
  return {"valid": false, "error": "Polygon transform is not invertible."}
 var inverse := transform.affine_inverse()
 var joints := PackedVector2Array()
 var paths: Array[String] = []
 var segments: Array[Dictionary] = []
 for i in range(skeleton.get_bone_count()):
  var bone := skeleton.get_bone(i)
  if not is_instance_valid(bone): continue
  var point: Vector2 = inverse * bone.global_position - node.offset
  if not is_finite(point.x) or not is_finite(point.y):
   return {"valid": false, "error": "Bone has a non-finite position."}
  joints.append(point)
  var path := str(skeleton.get_path_to(bone))
  paths.append(path)
  var angle := bone.get_bone_angle()
  var tip: Vector2 = inverse * (bone.global_transform * (Vector2(cos(angle), sin(angle)) * bone.get_length())) - node.offset
  if not is_finite(tip.x) or not is_finite(tip.y): return {"valid": false, "error": "Bone has a non-finite position."}
  segments.append({"id": path, "start": point, "end": tip})
 if joints.is_empty(): return {"valid": false, "error": "Skeleton2D has no bones."}
 return {"valid": true, "joints": joints, "paths": paths, "segments": segments, "skeleton_id": skeleton.get_instance_id()}
