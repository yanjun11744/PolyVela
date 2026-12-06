extends SceneTree
const SkinWeights = preload("res://addons/polyvela/core/skin_weights.gd")
var checks := 0
var failures := 0
func check(ok: bool, message: String) -> void:
 checks += 1
 if not ok:
  failures += 1
  printerr("FAIL: ", message)
func _initialize() -> void:
 var vertices := PackedVector2Array([Vector2(0,5),Vector2(10,5),Vector2(5,5),Vector2(100,100)])
 var bones := [{"id":"left","start":Vector2(0,0),"end":Vector2(0,10)},{"id":"right","start":Vector2(10,0),"end":Vector2(10,10)},{"id":"point","start":Vector2(50,50),"end":Vector2(50,50)}]
 var result := SkinWeights.generate(vertices,bones,2,2.0)
 check(result.valid, "valid input produces weights")
 if result.valid:
  for i in range(vertices.size()):
   var sum := 0.0
   var influences := 0
   for values in result.weights:
    sum += values[i]
    if values[i] > 0.0: influences += 1
   check(absf(sum - 1.0) < 0.00001 and influences <= 2, "weights are normalized and bounded")
  check(result.weights[0][0] > result.weights[1][0] and result.weights[1][1] > result.weights[0][1], "nearby bone has stronger weight")
  check(absf(result.weights[0][2] - result.weights[1][2]) < 0.00001, "equidistant bones blend evenly")
  check(result == SkinWeights.generate(vertices,bones,2,2.0), "output is deterministic")
 check(not SkinWeights.generate(vertices,[],2).valid, "empty skeleton rejected")
 check(not SkinWeights.generate(vertices,[bones[0],bones[0]],2).valid, "duplicate bone identifiers rejected")
 check(not SkinWeights.generate(vertices,bones,0).valid, "invalid influence count rejected")
 check(not SkinWeights.generate(vertices,bones,5).valid, "Godot Polygon2D supports at most four influences")
 var limited := SkinWeights.generate(PackedVector2Array([Vector2(1,5),Vector2(5,5),Vector2(100,100)]), bones, 4, 2.0, 6.0)
 check(limited.valid and limited.weights[1][0] == 0.0 and limited.weights[2][0] == 0.0, "bones outside radius have zero weight")
 check(limited.valid and limited.weights[0][1] > 0 and limited.weights[1][1] > 0, "nearby bones blend within the radius")
 check(limited.valid and limited.fallback_vertex_count == 1 and limited.weights[2][2] == 1.0, "uncovered vertex falls back to nearest bone")
 check(not SkinWeights.generate(vertices,bones,4,2.0,0.0).valid, "invalid influence radius rejected")
 check(not SkinWeights.generate(PackedVector2Array([Vector2(INF,0)]),bones).valid, "non-finite vertex rejected")
 print("Skin weight checks: ",checks,"; failures: ",failures)
 quit(1 if failures else 0)
