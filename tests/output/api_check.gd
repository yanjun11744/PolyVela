extends SceneTree
func _initialize() -> void:
	for p in ClassDB.class_get_property_list("Polygon2D"):
		if p.usage & PROPERTY_USAGE_STORAGE: print(p.name)
	quit()
