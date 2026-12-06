@tool
extends RefCounted

# Independent of scene objects; endpoints and vertices must use the same space.
# Returns one weight array per input bone. A caller must explicitly decide how
# these weights map to a Skeleton2D and must validate the scene before writing.
static func generate(vertices: PackedVector2Array, bones: Array, max_influences: int = 4, falloff: float = 2.0, influence_radius: float = 80.0) -> Dictionary:
 if vertices.is_empty() or bones.is_empty() or bones.size() > 256 or max_influences < 1 or max_influences > 4 or not is_finite(falloff) or falloff < 0.5 or falloff > 8.0 or not is_finite(influence_radius) or influence_radius <= 0.0:
  return {"valid": false, "errors": ["Invalid vertices, bones, or weight parameters."]}
 var ids := {}
 var weights: Array[PackedFloat32Array] = []
 for bone in bones:
  if not bone is Dictionary or not bone.has_all(["id", "start", "end"]) or not bone.start is Vector2 or not bone.end is Vector2:
   return {"valid": false, "errors": ["Invalid bone description."]}
  var id := str(bone.id)
  if id.is_empty() or ids.has(id) or not is_finite(bone.start.x) or not is_finite(bone.start.y) or not is_finite(bone.end.x) or not is_finite(bone.end.y):
   return {"valid": false, "errors": ["Bone identifiers and positions must be unique and finite."]}
  ids[id] = true
  var values := PackedFloat32Array()
  values.resize(vertices.size())
  values.fill(0.0)
  weights.append(values)
 var fallback_vertex_count := 0
 for vertex_index in range(vertices.size()):
  var point := vertices[vertex_index]
  if not is_finite(point.x) or not is_finite(point.y):
   return {"valid": false, "errors": ["Vertex positions must be finite."]}
  var nearest := []
  for i in range(bones.size()):
   var a: Vector2 = bones[i].start
   var b: Vector2 = bones[i].end
   var d := b - a
   var t := clampf((point - a).dot(d) / d.length_squared(), 0.0, 1.0) if d.length_squared() > 0.000001 else 0.0
   nearest.append({"index": i, "distance": point.distance_to(a + d * t)})
  nearest.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
   return a.index < b.index if a.distance == b.distance else a.distance < b.distance
  )
  var count := mini(max_influences, nearest.size())
  var distance_floor := 0.001
  var minimum: float = maxf(distance_floor, nearest[0].distance)
  var factors := PackedFloat64Array()
  var total := 0.0
  for i in range(count):
   var distance: float = nearest[i].distance
   var taper := maxf(0.0, 1.0 - (distance / influence_radius) ** 2)
   # Compact support removes distant bones; the ratio avoids overflow at zero.
   var factor := pow(minimum / maxf(distance_floor, distance), falloff) * taper * taper
   factors.append(factor)
   total += factor
  if total <= 0.000000000001:
   # Every vertex needs a weight even if the radius reaches no bone.
   fallback_vertex_count += 1
   factors.fill(0.0)
   factors[0] = 1.0
   total = 1.0
  for i in range(count):
   var bone_index: int = nearest[i].index
   var bone_weights: PackedFloat32Array = weights[bone_index]
   bone_weights[vertex_index] = factors[i] / total
   weights[bone_index] = bone_weights
 return {"valid": true, "errors": [], "weights": weights, "bone_ids": bones.map(func(bone: Dictionary) -> String: return str(bone.id)), "max_influences": max_influences, "falloff": falloff, "influence_radius": influence_radius, "fallback_vertex_count": fallback_vertex_count}
