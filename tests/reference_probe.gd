extends SceneTree
const Pipeline = preload("res://addons/polygon_workshop/core/contour_pipeline.gd")
const Reference = preload("res://addons/polygon_workshop/core/contour_reference.gd")
func _initialize() -> void:
	var image := Image.new()
	if image.load(OS.get_cmdline_user_args()[0]) != OK:
		quit(2)
		return
	var a := Pipeline.analyze(image, 0.08, 10)
	for c in a.components:
		var x := Reference.prepare(a, c.id, 3)
		var old := Pipeline.generate(a, c.id, 3, 0.0, 15.0)
		print("id ",c.id," valid ",x.valid," old ",old.valid," identical ",x.get("reference",[]) == old.get("padded",[])," ", x.get("errors",[])," time ",x.get("processing_time_ms",0))
	quit()
