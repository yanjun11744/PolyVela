extends SceneTree
const Mapper = preload("res://addons/polygon_workshop/adapters/coordinate_mapper.gd")
const Reader = preload("res://addons/polygon_workshop/adapters/polygon2d_reader.gd")
const TextureReader = preload("res://addons/polygon_workshop/adapters/texture_reader.gd")
const Preview = preload("res://addons/polygon_workshop/editor/preview_controller.gd")
const Deviation = preload("res://addons/polygon_workshop/core/contour_deviation.gd")
const WindowScript = preload("res://addons/polygon_workshop/editor/workshop_window.gd")
var checks := 0
var failures := 0
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", message)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var edge_poly := PackedVector2Array([Vector2(0, 0), Vector2(10.49999, 0), Vector2(10.49999, 20), Vector2(0, 20)])
	var Validator = preload("res://addons/polygon_workshop/core/contour_validator.gd")
	check(Validator.validate(edge_poly, Vector2i(30, 30), [Vector2i(10, 10)]).coverage == 0.0, "outside pixel is not included by boundary tolerance")
	check(Preview.precision_flags(2.995, 0.0, 3.0).status == "PREVIEW_WARNING", "near-threshold result warns")
	check(Preview.precision_flags(3.01, 0.0, 3.0).status == "PREVIEW_INVALID", "observed excess is invalid")
	var mapper = Mapper.new()
	mapper.zoom = 2.5
	mapper.pan = Vector2(-34, 81)
	var p := Vector2(123.25, 520.75)
	check(mapper.view_to_texture(mapper.texture_to_view(p)).distance_to(p) < 0.0001, "coordinate round trip")
	var cursor := Vector2(200, 100)
	var anchor: Vector2 = mapper.view_to_texture(cursor)
	mapper.zoom_at(cursor, 3.0)
	check(mapper.view_to_texture(cursor).distance_to(anchor) < 0.0001, "zoom maintains cursor anchor")
	check(not TextureReader.read(null).valid, "missing texture rejected")
	var scene := load("res://tests/fixtures/workshop_fixture.tscn") as PackedScene
	check(scene != null, "fixture loads")
	if scene == null:
		quit(1)
		return
	var root := scene.instantiate()
	get_root().add_child(root)
	var node: Polygon2D = root.get_node("NearArm_Skinned")
	var before_polygon := node.polygon.duplicate()
	var before_uv := node.uv.duplicate()
	var before_skeleton := node.skeleton
	var before_weights := node.get_bone_weights(0).duplicate()
	var data: Dictionary = Reader.read(node)
	check(data.valid and data.has_weights and data.bone_count == 1, "skinned fixture is detected")
	check(data.texture_contour.size() == node.polygon.size(), "explicit UV contour read")
	check(not Reader.read(root.get_node("NoTexture")).valid, "missing texture reported")
	var empty: Dictionary = Reader.read(root.get_node("EmptyPolygon"))
	check(empty.valid and empty.texture_contour.is_empty(), "empty polygon retains texture preview")
	var mapped: Dictionary = Reader.read(root.get_node("NonDefaultMapping"))
	check(mapped.valid and not mapped.mapping_warning.is_empty() and mapped.texture_contour.is_empty(), "unsupported mapping does not show wrong contour")
	var controller = Preview.new()
	controller.set_snapshot(data)
	var match_result: Dictionary = controller.choose_existing()
	check(match_result.valid and match_result.id == 2, "existing polygon overlap selects NearArm")
	check(controller.choose_point(Vector2i(180, 700)) == 2, "click selects target")
	check(controller.choose_point(Vector2i(600, 30)) == -1, "transparent click selects nothing")
	var candidates: Array[Dictionary] = controller.candidates(Rect2i(50, 560, 540, 400))
	check(candidates.size() >= 2, "rectangle returns multiple candidates")
	controller.component_id = 2
	controller.invalidate()
	var options := {"spacing": 15.0, "count": 0, "min_spacing": 5.0, "max_edge": 30.0, "sensitivity": 0.5, "max_error": 3.0, "tolerance": 1.5, "threshold": 0.08}
	var modes := {}
	for mode in ["preserve", "uniform", "adaptive", "auto"]:
		var start := Time.get_ticks_msec()
		var result: Dictionary = controller.generate(mode, 3, options, controller.generation)
		check(result.valid and result.preview_status in ["PREVIEW_VALID", "PREVIEW_WARNING"], mode + " preview generated")
		modes[mode] = {"valid": result.valid, "vertices": result.get("validation", {}).get("vertex_count", 0), "actual_mode": result.get("actual_mode", ""), "ms": Time.get_ticks_msec() - start, "status": result.get("preview_status", ""), "deviation": result.get("deviation", {})}
		print("mode ", mode, " ", modes[mode])
	check(controller.cache.analysis_runs == 1 and controller.cache.reference_runs == 1 and controller.cache.simplification_runs == 1, "modes reuse cached stages")
	var old_generation: int = controller.generation
	controller.invalidate()
	var stale: Dictionary = controller.generate("preserve", 3, options, old_generation)
	check(stale.get("stale", false) and controller.result.is_empty(), "stale result discarded")
	check(node.polygon == before_polygon and node.uv == before_uv and node.skeleton == before_skeleton and node.get_bone_weights(0) == before_weights, "preview does not modify skinned node")
	controller.component_id = 3
	controller.invalidate()
	var component3_result: Dictionary = controller.generate("uniform", 3, options, controller.generation)
	check(component3_result.valid and component3_result.deviation.get("sampling_spacing", 0.0) == 0.25 and component3_result.deviation.get("method", "").contains("scalar"), "component 3 controller requests scalar high precision")
	controller.set_snapshot(Reader.read(root.get_node("NoTexture")))
	check(controller.component_id == -1 and controller.result.is_empty(), "node change clears preview state")
	var workshop := WindowScript.new()
	get_root().add_child(workshop)
	await process_frame
	workshop.set_selection(node, data, "")
	check(workshop.buttons.generate != null and workshop.buttons.apply.disabled and workshop.buttons.create.disabled, "window controls created and apply disabled")
	workshop.activate_preview()
	var analysis_deadline := Time.get_ticks_msec() + 30000
	while workshop.controller.component_data.is_empty() and Time.get_ticks_msec() < analysis_deadline:
		await process_frame
	check(not workshop.controller.component_data.is_empty(), "background component analysis completes")
	workshop.viewport.mapper.zoom = 0.5
	workshop.viewport.mapper.pan = Vector2(20, 30)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = workshop.viewport.mapper.texture_to_view(Vector2(180, 700))
	workshop.viewport.selection_mode = 1
	workshop.viewport._gui_input(click)
	check(workshop.controller.component_id == 2, "viewport click uses mapped texture coordinates")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = Vector2(120, 110)
	var zoom_anchor: Vector2 = workshop.viewport.mapper.view_to_texture(wheel.position)
	workshop.viewport._gui_input(wheel)
	check(workshop.viewport.mapper.view_to_texture(wheel.position).distance_to(zoom_anchor) < 0.0001, "viewport wheel zoom preserves cursor position")
	var middle := InputEventMouseButton.new()
	middle.button_index = MOUSE_BUTTON_MIDDLE
	middle.pressed = true
	workshop.viewport._gui_input(middle)
	var previous_pan: Vector2 = workshop.viewport.mapper.pan
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(100, 100)
	motion.relative = Vector2(8, -4)
	workshop.viewport._gui_input(motion)
	check(workshop.viewport.mapper.pan == previous_pan + motion.relative, "viewport middle drag pans")
	middle.pressed = false
	workshop.viewport._gui_input(middle)
	workshop.viewport.selection_mode = 2
	click.position = workshop.viewport.mapper.texture_to_view(Vector2(50, 560))
	click.pressed = true
	workshop.viewport._gui_input(click)
	click.position = workshop.viewport.mapper.texture_to_view(Vector2(590, 960))
	click.pressed = false
	workshop.viewport._gui_input(click)
	check(workshop.controller.component_id == -1 and workshop.stats.text.contains("Multiple candidates"), "viewport rectangle requests explicit candidate")
	workshop._component_changed(1)
	check(workshop.controller.component_id == 0, "component zero can be selected")
	workshop._component_changed(0)
	check(workshop.controller.component_id == -1, "none does not select component zero")
	workshop._match_existing()
	var match_deadline := Time.get_ticks_msec() + 30000
	while workshop.controller.component_id != 2 and Time.get_ticks_msec() < match_deadline: await process_frame
	check(workshop.controller.component_id == 2, "window matches existing polygon")
	workshop._generate()
	var deadline := Time.get_ticks_msec() + 30000
	while workshop.controller.result.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	check(workshop.controller.result.get("valid", false) and workshop.viewport.generated.size() > 0, "window generates visible preview")
	# Re-selecting the same component used to clear the cached reference array
	# through the viewport's shared PackedVector2Array, breaking the next run.
	workshop._point_selected(Vector2i(180, 700))
	workshop._generate()
	deadline = Time.get_ticks_msec() + 30000
	while workshop.controller.result.is_empty() and Time.get_ticks_msec() < deadline: await process_frame
	check(workshop.controller.result.get("valid", false) and workshop.viewport.generated.size() > 0, "reselecting the same component preserves cached reference")
	workshop._generate()
	deadline = Time.get_ticks_msec() + 30000
	while workshop.controller.result.is_empty() and Time.get_ticks_msec() < deadline: await process_frame
	check(workshop.controller.result.get("valid", false), "repeated generation remains valid")
	if workshop.controller.result.get("valid", false):
		for export_index in range(4):
			workshop.export_select.select(export_index)
			var suffix: String = ["json", "txt", "json", "png"][export_index]
			var path := ProjectSettings.globalize_path("res://tests/output/editor_export_%d.%s" % [export_index, suffix])
			workshop._write_export(path)
			check(FileAccess.file_exists(path) and FileAccess.get_file_as_bytes(path).size() > 0, "export type %d" % export_index)
	check(node.polygon == before_polygon and node.uv == before_uv and node.get_bone_weights(0) == before_weights, "window preview and exports leave geometry unchanged")
	workshop._close_preview()
	check(workshop.controller.result.is_empty() and workshop.viewport.generated.is_empty(), "closing preview invalidates its result")
	workshop.show()
	workshop._match_existing()
	var close_start := Time.get_ticks_msec()
	workshop._close_preview()
	check(Time.get_ticks_msec() - close_start < 500 and not workshop.visible, "close does not wait for background matching")
	var close_generation: int = workshop.controller.generation
	var close_deadline := Time.get_ticks_msec() + 30000
	while workshop.worker._thread != null and Time.get_ticks_msec() < close_deadline: await process_frame
	check(workshop.controller.generation == close_generation and workshop.controller.result.is_empty(), "cancelled match cannot overwrite closed window")
	var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/output/regression.json"))
	var item: Dictionary = report.results[3].modes.auto
	var reference := PackedVector2Array()
	var polygon := PackedVector2Array()
	for v in item.reference: reference.append(Vector2(v[0], v[1]))
	for v in item.polygon: polygon.append(Vector2(v[0], v[1]))
	var precise := Deviation.measure_scalar(reference, polygon, 0.25)
	check(precise.valid and precise.maximum + precise.maximum_error_bound < 3.0, "component 3 scalar 0.25 px recheck")
	var diagnostic := {"modes": modes, "component3_scalar": precise, "component3_preview": component3_result.get("deviation", {}), "engineering_margin": 0.01, "scalar_note": "GDScript scalar arithmetic; stored Vector2 coordinates remain float precision; margin is not a proof.", "checks": checks, "failures": failures}
	var file := FileAccess.open("res://tests/output/editor_integration.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(diagnostic, "  "))
	workshop.queue_free()
	root.queue_free()
	print("Editor integration checks: ", checks, "; failures: ", failures)
	quit(1 if failures else 0)
