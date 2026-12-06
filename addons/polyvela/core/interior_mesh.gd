@tool
extends RefCounted

const Validator = preload("contour_validator.gd")
const EPS := 0.00001
const MAX_CANDIDATES := 100000
const MAX_INTERNAL := 2000

# The boundary is never changed. Interior candidates split existing triangles,
# so no unconstrained Delaunay edge can cross a concave boundary.
static func generate(boundary: PackedVector2Array, size: Vector2i, spacing: float, refinement: Rect2 = Rect2(), refinement_factor: float = 0.5, joints: PackedVector2Array = PackedVector2Array(), joint_radius: float = 30.0) -> Dictionary:
 if not is_finite(spacing) or spacing < 2.0 or not is_finite(refinement_factor) or refinement_factor < 0.25 or refinement_factor > 1.0:
  return {"valid": false, "errors": ["Invalid mesh spacing or refinement factor."]}
 if joints.size() > 64 or not is_finite(joint_radius) or joint_radius <= 0.0:
  return {"valid": false, "errors": ["Invalid joint count or radius."]}
 for joint in joints:
  if not is_finite(joint.x) or not is_finite(joint.y): return {"valid": false, "errors": ["Invalid joint position."]}
 var boundary_check := Validator.validate(boundary, size)
 if not boundary_check.valid:
  return {"valid": false, "errors": boundary_check.errors}
 var indices := Geometry2D.triangulate_polygon(boundary)
 if indices.size() != (boundary.size() - 2) * 3:
  return {"valid": false, "errors": ["Boundary triangulation failed."]}
 var points := boundary.duplicate()
 var triangles: Array[PackedInt32Array] = []
 for i in range(0, indices.size(), 3):
  triangles.append(PackedInt32Array([indices[i], indices[i + 1], indices[i + 2]]))
 var bounds := Rect2(boundary[0], Vector2.ZERO)
 for p in boundary: bounds = bounds.expand(p)
 var candidates: Array[Vector2] = []
 var grids := [{"rect": bounds, "step": spacing}]
 if refinement.has_area():
  var selected := bounds.intersection(refinement)
  if selected.has_area(): grids.append({"rect": selected, "step": spacing * refinement_factor})
 for joint in joints:
  var selected := bounds.intersection(Rect2(joint - Vector2.ONE * joint_radius, Vector2.ONE * joint_radius * 2.0))
  if selected.has_area(): grids.append({"rect": selected, "step": spacing * refinement_factor, "joint": joint})
 for grid in grids:
  var rect: Rect2 = grid.rect
  var step: float = grid.step
  var columns := int(ceil(rect.size.x / step))
  var rows := int(ceil(rect.size.y / step))
  if float(columns) * float(rows) + candidates.size() > MAX_CANDIDATES:
   return {"valid": false, "errors": ["Mesh request exceeds candidate limit; increase spacing."]}
  for row in range(rows):
   for column in range(columns):
    var p := Vector2(rect.position.x + (float(column) + 0.5) * step, rect.position.y + (float(row) + 0.5) * step)
    if grid.has("joint") and p.distance_squared_to(grid.joint) > joint_radius * joint_radius: continue
    if rect.has_point(p) and Geometry2D.is_point_in_polygon(p, boundary): candidates.append(p)
 for p in candidates:
  var triangle_index := -1
  for i in range(triangles.size()):
   var t := triangles[i]
   if _strictly_inside(p, points[t[0]], points[t[1]], points[t[2]]):
    triangle_index = i
    break
  if triangle_index < 0: continue
  if points.size() - boundary.size() >= MAX_INTERNAL:
   return {"valid": false, "errors": ["Mesh request exceeds internal vertex limit; increase spacing."]}
  var old := triangles[triangle_index]
  var index := points.size()
  points.append(p)
  triangles[triangle_index] = PackedInt32Array([old[0], old[1], index])
  triangles.append(PackedInt32Array([old[1], old[2], index]))
  triangles.append(PackedInt32Array([old[2], old[0], index]))
 _improve_triangles(points, triangles)
 var quality := validate(boundary, points, triangles)
 if not quality.valid: return quality
 return {"valid": true, "errors": [], "vertices": points, "uv": points.duplicate(), "polygons": triangles, "internal_vertex_count": points.size() - boundary.size(), "quality": quality, "spacing": spacing, "refinement": refinement, "refinement_factor": refinement_factor, "joints": joints.duplicate(), "joint_radius": joint_radius}

static func _strictly_inside(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
 var x := (b - a).cross(p - a)
 var y := (c - b).cross(p - b)
 var z := (a - c).cross(p - c)
 var tolerance := EPS * maxf(1.0, absf((b - a).cross(c - a)))
 return (x > tolerance and y > tolerance and z > tolerance) or (x < -tolerance and y < -tolerance and z < -tolerance)

static func _triangle_quality(a: Vector2, b: Vector2, c: Vector2) -> float:
 var area := absf((b - a).cross(c - a))
 var sum := a.distance_squared_to(b) + b.distance_squared_to(c) + c.distance_squared_to(a)
 return 2.0 * sqrt(3.0) * area / sum if sum > EPS else 0.0

# Flip only shared edges of convex quads, and only when the worse face improves.
static func _improve_triangles(points: PackedVector2Array, triangles: Array[PackedInt32Array]) -> void:
 for pass_index in range(16):
  var edges := {}
  for i in range(triangles.size()):
   var t := triangles[i]
   for edge in [[t[0],t[1],t[2]], [t[1],t[2],t[0]], [t[2],t[0],t[1]]]:
    var key := "%d:%d" % [mini(edge[0],edge[1]), maxi(edge[0],edge[1])]
    if not edges.has(key): edges[key] = []
    edges[key].append([i,edge[0],edge[1],edge[2]])
  var used := {}
  var flips := 0
  for key in edges:
   var pair: Array = edges[key]
   if pair.size() != 2: continue
   var f: Array = pair[0]; var g: Array = pair[1]
   if used.has(f[0]) or used.has(g[0]): continue
   var a: int = f[1]; var b: int = f[2]; var c: int = f[3]; var d: int = g[3]
   if c == d: continue
   var pa := points[a]; var pb := points[b]; var pc := points[c]; var pd := points[d]
   if (pb - pa).cross(pc - pa) * (pb - pa).cross(pd - pa) >= -EPS: continue
   if (pd - pc).cross(pa - pc) * (pd - pc).cross(pb - pc) >= -EPS: continue
   var before := minf(_triangle_quality(pa,pb,pc), _triangle_quality(pa,pb,pd))
   var after := minf(_triangle_quality(pc,pd,pa), _triangle_quality(pc,pd,pb))
   if after <= before + 0.000001: continue
   triangles[f[0]] = _ccw(points, c, d, a)
   triangles[g[0]] = _ccw(points, d, c, b)
   used[f[0]] = true
   used[g[0]] = true
   flips += 1
  if flips == 0: break

static func _ccw(points: PackedVector2Array, a: int, b: int, c: int) -> PackedInt32Array:
 return PackedInt32Array([a,b,c]) if (points[b] - points[a]).cross(points[c] - points[a]) > 0 else PackedInt32Array([a,c,b])

# Topology and coverage checks apply to results generated by this module.
static func validate(boundary: PackedVector2Array, points: PackedVector2Array, triangles: Array) -> Dictionary:
 var errors: Array[String] = []
 if points.size() < boundary.size() or triangles.is_empty(): return {"valid": false, "errors": ["Missing mesh geometry."]}
 for i in range(boundary.size()):
  if points[i] != boundary[i]: errors.append("Boundary was modified.")
 var edges := {}
 var area := 0.0
 var min_angle := 180.0
 var min_quality := 1.0
 for triangle in triangles:
  if triangle.size() != 3: return {"valid": false, "errors": ["Non-triangle face."]}
  var a: int = triangle[0]
  var b: int = triangle[1]
  var c: int = triangle[2]
  if mini(a, mini(b, c)) < 0 or maxi(a, maxi(b, c)) >= points.size() or a == b or b == c or c == a:
   return {"valid": false, "errors": ["Invalid face indices."]}
  var p: Vector2 = points[a]; var q: Vector2 = points[b]; var r: Vector2 = points[c]
  var twice := absf((q - p).cross(r - p))
  if twice < EPS: errors.append("Degenerate triangle."); continue
  area += twice * 0.5
  var lengths := [p.distance_to(q), q.distance_to(r), r.distance_to(p)]
  var sum_sq: float = lengths[0] ** 2 + lengths[1] ** 2 + lengths[2] ** 2
  min_quality = minf(min_quality, 2.0 * sqrt(3.0) * twice / sum_sq)
  for k in range(3):
   var l1: float = lengths[k]; var l2: float = lengths[(k + 1) % 3]; var opposite: float = lengths[(k + 2) % 3]
   min_angle = minf(min_angle, rad_to_deg(acos(clampf((l1*l1 + l2*l2 - opposite*opposite) / (2.0*l1*l2), -1.0, 1.0))))
  for edge in [[a,b], [b,c], [c,a]]:
   var key := "%d:%d" % [mini(edge[0],edge[1]), maxi(edge[0],edge[1])]
   edges[key] = edges.get(key, 0) + 1
 var boundary_edges := {}
 var boundary_area := 0.0
 for i in range(boundary.size()):
  var j := (i + 1) % boundary.size()
  boundary_edges["%d:%d" % [mini(i,j), maxi(i,j)]] = true
  boundary_area += boundary[i].cross(boundary[j])
 for key in edges:
  if edges[key] != (1 if boundary_edges.has(key) else 2): errors.append("Non-manifold edge or missing boundary.")
 for key in boundary_edges:
  if edges.get(key, 0) != 1: errors.append("Missing boundary edge.")
 if absf(area - absf(boundary_area) * 0.5) > maxf(0.01, absf(boundary_area) * 0.0001): errors.append("Triangle area does not match boundary.")
 return {"valid": errors.is_empty(), "errors": errors, "triangle_count": triangles.size(), "internal_vertex_count": points.size() - boundary.size(), "area": area, "minimum_angle_degrees": min_angle, "minimum_triangle_quality": min_quality}
