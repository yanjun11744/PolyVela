extends SceneTree
const InteriorMesh = preload("res://addons/polyvela/core/interior_mesh.gd")
const Pipeline = preload("res://addons/polyvela/core/contour_pipeline.gd")
const Reference = preload("res://addons/polyvela/core/contour_reference.gd")
var checks := 0
var failures := 0
func check(value: bool, message: String) -> void:
 checks += 1
 if not value:
  failures += 1
  printerr("FAIL: ", message)
func _initialize() -> void:
 var concave := PackedVector2Array([Vector2(0,0), Vector2(100,0), Vector2(100,40), Vector2(40,40), Vector2(40,100), Vector2(0,100)])
 var coarse := InteriorMesh.generate(concave, Vector2i(110,110), 30)
 var fine := InteriorMesh.generate(concave, Vector2i(110,110), 15)
 check(coarse.valid and fine.valid, "concave geometry builds")
 if coarse.valid and fine.valid:
  check(fine.internal_vertex_count > coarse.internal_vertex_count, "density controls interior vertex count")
  check(fine.quality.triangle_count == concave.size() - 2 + 2 * fine.internal_vertex_count, "triangle count reflects conforming insertions")
  check(absf(fine.quality.area - 6400.0) < 0.01, "triangles cover concave polygon area")
  check(fine.vertices.slice(0,concave.size()) == concave, "boundary remains unchanged")
  check(fine.uv == fine.vertices, "default texture coordinates match mesh vertices")
  check(fine.vertices == InteriorMesh.generate(concave, Vector2i(110,110), 15).vertices and fine.polygons == InteriorMesh.generate(concave, Vector2i(110,110), 15).polygons, "deterministic mesh")
  var corrupt: Array = fine.polygons.duplicate(true)
  corrupt.remove_at(0)
  check(not InteriorMesh.validate(concave, fine.vertices, corrupt).valid, "missing triangle rejected")
 var refined := InteriorMesh.generate(concave, Vector2i(110,110), 30, Rect2(0,0,40,40), 0.5)
 check(refined.valid and refined.internal_vertex_count > coarse.internal_vertex_count, "local refinement adds vertices")
 if refined.valid and coarse.valid:
  var local_only := true
  for i in range(coarse.vertices.size(), refined.vertices.size()):
   if not Rect2(0,0,40,40).has_point(refined.vertices[i]): local_only = false
  check(local_only, "refinement adds vertices only in the requested region")
 check(not InteriorMesh.generate(concave, Vector2i(110,110), 0).valid, "invalid spacing rejected")
 var crossing := PackedVector2Array([Vector2(1,1),Vector2(50,50),Vector2(1,50),Vector2(50,1)])
 check(not InteriorMesh.generate(crossing,Vector2i(100,100),10).valid, "self intersection rejected")
 var image := (load("res://tests/fixtures/gBot_pieces.png") as Texture2D).get_image()
 var analysis := Pipeline.analyze(image, 0.08)
 var reference := Reference.prepare(analysis, 3, 1)
 check(reference.valid, "GBot reference valid")
 if reference.valid:
  var started := Time.get_ticks_msec()
  var real := InteriorMesh.generate(reference.reference, image.get_size(), 30)
  check(real.valid, "GBot mesh valid: " + str(real.get("errors", [])))
  if real.valid: print("GBot mesh: ", JSON.stringify(real.quality), "; elapsed_ms=", Time.get_ticks_msec() - started)
 print("Interior mesh checks: ", checks, "; failures: ", failures)
 quit(1 if failures else 0)
