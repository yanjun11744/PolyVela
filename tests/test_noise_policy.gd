extends SceneTree
const Pipeline = preload("res://addons/polyvela/core/contour_pipeline.gd")
const Reference = preload("res://addons/polyvela/core/contour_reference.gd")
const Preview = preload("res://addons/polyvela/editor/preview_controller.gd")
const Snapshot = preload("res://addons/polyvela/adapters/polygon2d_snapshot.gd")
const Writer = preload("res://addons/polyvela/adapters/polygon2d_writer.gd")
var checks := 0
var failures := 0
func check(condition: bool, message: String) -> void:
 checks += 1
 if not condition:
  failures += 1
  printerr("FAIL: ", message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
 var image := (load("res://tests/fixtures/gBot_pieces.png") as Texture2D).get_image()
 var analysis := Pipeline.analyze(image, 0.08)
 var regression := []
 for component in analysis.components:
  if component.pixel_count < 10: continue
  var normal := Reference.prepare(analysis, component.id, 3)
  var optional := Reference.prepare(analysis, component.id, 3, 10)
  regression.append({"id":component.id,"pixels":component.pixel_count,"strict":normal.valid,"opt_in":optional.valid,"ignored_pixels":optional.get("ignored_pixels", []).size(),"errors":optional.get("errors", [])})
 print("GBot component reference regression: ", JSON.stringify(regression))
 var strict := Reference.prepare(analysis, 3, 3)
 var relaxed := Reference.prepare(analysis, 3, 3, 10)
 check(not strict.valid and strict.get("conflict_component_pixels", 0) == 2, "strict mode protects the two-pixel island")
 check(relaxed.valid and relaxed.ignored_component_count > 0 and relaxed.ignored_pixels.size() >= 2, "opt-in ignores and records small regions")
 var p = Preview.new()
 p.set_snapshot({"valid":true,"image":image})
 p.component_id = 3
 p.invalidate()
 var options := {"spacing":15.0,"count":0,"min_spacing":5.0,"max_edge":30.0,"sensitivity":0.5,"max_error":3.0,"tolerance":1.5,"threshold":0.08,"min_foreign_area":10}
 var result: Dictionary = p.generate("auto",3,options,p.generation)
 check(result.valid and result.ignored_pixel_count >= 2 and result.ignored_pixels_inside_contour > 0, "GBot head valid with counted ignored pixels")
 options.min_foreign_area = 1
 p.invalidate()
 var again: Dictionary = p.generate("auto",3,options,p.generation)
 check(not again.valid, "switching policy invalidates cached reference")
 var synthetic := Image.create(40,40,false,Image.FORMAT_RGBA8)
 synthetic.fill(Color.TRANSPARENT)
 synthetic.fill_rect(Rect2i(5,5,10,10),Color.WHITE)
 synthetic.fill_rect(Rect2i(17,5,5,5),Color.WHITE)
 var a := Pipeline.analyze(synthetic,0.08)
 check(not Reference.prepare(a,0,3,10).valid, "large foreign component remains protected")
 var root := Node2D.new()
 get_root().add_child(root)
 var node := Polygon2D.new()
 root.add_child(node)
 node.owner = root
 node.texture = ImageTexture.create_from_image(image)
 var baseline := Snapshot.capture(root,node)
 result.request_node_id = node.get_instance_id()
 var request := {"generation": result.request_generation,"component_id":3,"padding":3,"threshold":0.08,"max_error":3.0,"max_edge":30.0,"spacing":15.0,"count":0,"min_spacing":5.0,"sensitivity":0.5,"tolerance":1.5,"mode":"auto","min_foreign_area":10}
 var prepared := Writer.prepare(root,node,baseline,result,request,request,"existing")
 check(prepared.valid, "writer revalidates using same opt-in policy")
 var changed := request.duplicate()
 changed.min_foreign_area = 1
 check(not Writer.prepare(root,node,baseline,result,request,changed,"existing").valid, "policy change rejects stale preview")
 root.free()
 print("Noise policy checks: ",checks,"; failures: ",failures)
 quit(1 if failures else 0)
