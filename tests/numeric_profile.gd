extends SceneTree
func _initialize() -> void:
	var tiny := pow(2.0, -30.0)
	var scalar := 1.0 + tiny
	var vector := Vector2(scalar, 0)
	var packed := PackedVector2Array([vector])
	var report := {"godot": Engine.get_version_info(), "scalar_delta": scalar - 1.0, "vector_delta": float(vector.x) - 1.0, "packed_delta": float(packed[0].x) - 1.0, "note": "Observed representation for this build, not a proof of all numeric error bounds."}
	var f := FileAccess.open("res://tests/output/numeric_profile.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	print(JSON.stringify(report))
	quit()
