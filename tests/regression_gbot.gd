extends SceneTree
const Pipeline = preload("res://addons/polyvela/core/contour_pipeline.gd")
const Reference = preload("res://addons/polyvela/core/contour_reference.gd")
const Cache = preload("res://addons/polyvela/core/contour_cache.gd")
func _initialize() -> void:
 var image := Image.load_from_file("res://tests/fixtures/gBot_pieces.png")
 var analysis := Pipeline.analyze(image, 0.08)
 var cache = Cache.new()
 cache.set_image(image)
 var rows := []
 for component in analysis.components:
  var reference: Dictionary = Reference.prepare(analysis, component.id, 3)
  var row := {"id": component.id, "pixels": component.pixel_count, "reference_valid": reference.valid, "errors": reference.get("errors", [])}
  if reference.valid:
   var result: Dictionary = cache.generate(component.id, 3, "preserve", {"spacing": 15.0, "max_edge": 30.0, "max_error": 3.0, "tolerance": 1.5})
   row["preview_valid"] = result.valid
   row["vertex_count"] = result.get("polygon", PackedVector2Array()).size()
   row["preview_errors"] = result.get("errors", [])
  rows.append(row)
 var report := {"image":"res://tests/fixtures/gBot_pieces.png", "alpha_threshold":0.08, "padding":3, "components":rows}
 var file := FileAccess.open("res://tests/output/gbot_regression.json", FileAccess.WRITE)
 file.store_string(JSON.stringify(report,"  "))
 print(JSON.stringify(report))
 quit()
