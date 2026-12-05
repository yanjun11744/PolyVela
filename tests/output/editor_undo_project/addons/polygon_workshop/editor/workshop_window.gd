@tool
extends Window
const Preview = preload("preview_controller.gd")
const TextureView = preload("texture_viewport.gd")
const PreviewWorker = preload("preview_worker.gd")
var controller = Preview.new()
var viewport: Control
var info: Label
var status: Label
var stats: RichTextLabel
var component_list: OptionButton
var mode_select: OptionButton
var selection_select: OptionButton
var export_select: OptionButton
var file_dialog: FileDialog
var spin := {}
var rows := {}
var buttons := {}
var node_ref: WeakRef
var scene_path := ""
var _refreshing := false
var worker: Node
var live_preview: CheckBox
var debounce: Timer
var _source_id := 0
var _image_bytes := PackedByteArray()
var _image_format := 0
var _image_mipmaps := false

func _ready() -> void:
	hide()
	title = "Polygon Workshop — Preview Only"
	size = Vector2i(1250, 800)
	min_size = Vector2i(760, 520)
	close_requested.connect(_close_preview)
	_build()
	controller.async_components = true
	worker = PreviewWorker.new()
	worker.completed.connect(_preview_completed)
	get_tree().root.call_deferred("add_child", worker)
	debounce = Timer.new()
	debounce.one_shot = true
	debounce.wait_time = 0.25
	debounce.timeout.connect(_generate)
	add_child(debounce)

func _exit_tree() -> void:
	if is_instance_valid(worker):
		worker.shutdown()

func _close_preview() -> void:
	if is_instance_valid(worker): worker.cancel()
	if is_instance_valid(debounce): debounce.stop()
	controller.invalidate()
	_clear_generated()
	hide()

func _build() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	info = Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(info)
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(split)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(left)
	var tools := HBoxContainer.new()
	left.add_child(tools)
	for entry in [["Fit Texture", "texture"], ["Fit Component", "component"], ["100% / Reset View", "reset"]]:
		var button := Button.new()
		button.text = entry[0]
		button.pressed.connect(_view_action.bind(entry[1]))
		tools.add_child(button)
	status = Label.new()
	status.text = "Wheel: zoom at cursor  |  Middle drag: pan"
	left.add_child(status)
	viewport = TextureView.new()
	viewport.size_flags_vertical = Control.SIZE_EXPAND_FILL
	viewport.point_selected.connect(_point_selected)
	viewport.rectangle_selected.connect(_rectangle_selected)
	viewport.status_changed.connect(func(text: String) -> void: status.text = text)
	left.add_child(viewport)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 310
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(scroll)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(side)
	_heading(side, "Source")
	selection_select = OptionButton.new()
	for text in ["Existing Polygon", "Click Component", "Rectangle Selection"]: selection_select.add_item(text)
	selection_select.selected = 1
	selection_select.item_selected.connect(_selection_changed)
	_add_row(side, "Selection", selection_select)
	_spin(side, "alpha", "Alpha threshold", 0.01, 1.0, 0.01, 0.08)
	_spin(side, "area", "Minimum area (px²)", 1, 100000, 1, 10)
	component_list = OptionButton.new()
	component_list.item_selected.connect(_component_changed)
	_add_row(side, "Component ID", component_list)
	var match_button := Button.new()
	match_button.text = "Match Existing Polygon"
	match_button.pressed.connect(_match_existing)
	side.add_child(match_button)
	_heading(side, "Contour")
	_spin(side, "padding", "Padding (px)", 0, 20, 1, 3)
	_spin(side, "tolerance", "Simplification (px)", 0, 10, 0.1, 1.5)
	_spin(side, "error", "Deviation limit (px)", 0.25, 20, 0.25, 3)
	_heading(side, "Sampling")
	mode_select = OptionButton.new()
	for text in ["Auto", "Preserve Shape", "Uniform", "Adaptive"]: mode_select.add_item(text)
	mode_select.item_selected.connect(_mode_changed)
	_add_row(side, "Mode", mode_select)
	_spin(side, "spacing", "Target spacing (px)", 5, 100, 1, 15)
	_spin(side, "count", "Target count (0 = spacing)", 0, 5000, 1, 0)
	_spin(side, "minimum", "Min spacing target (px)", 1, 30, 1, 5)
	_spin(side, "maximum", "Max edge length (px)", 5, 150, 1, 30)
	_spin(side, "sensitivity", "Curvature sensitivity", 0, 1, 0.05, 0.5)
	_heading(side, "Display")
	for entry in [["Texture", "show_texture", true], ["Original contour", "show_original", true], ["Reference contour", "show_reference", true], ["Simplified contour", "show_simplified", false], ["Generated contour", "show_generated", true], ["Vertices", "show_vertices", true], ["Vertex indices", "show_indices", false], ["Components", "show_components", true], ["Protected vertices", "show_protected", true], ["Deviation marker", "show_errors", true]]:
		var toggle := CheckBox.new()
		toggle.text = entry[0]
		toggle.button_pressed = entry[2]
		toggle.toggled.connect(_display_changed.bind(entry[1]))
		side.add_child(toggle)
	_heading(side, "Validation / statistics")
	stats = RichTextLabel.new()
	stats.fit_content = true
	stats.scroll_active = false
	stats.selection_enabled = true
	stats.custom_minimum_size.y = 200
	side.add_child(stats)
	var bar := HBoxContainer.new()
	root.add_child(bar)
	var reset := Button.new()
	reset.text = "Reset Defaults"
	reset.pressed.connect(_reset)
	bar.add_child(reset)
	var generate := Button.new()
	generate.text = "Generate Preview"
	generate.pressed.connect(_generate)
	bar.add_child(generate)
	buttons["generate"] = generate
	live_preview = CheckBox.new()
	live_preview.text = "Live Preview"
	live_preview.tooltip_text = "Debounced; old previews remain visible but cannot be applied."
	bar.add_child(live_preview)
	var apply := Button.new()
	apply.text = "Apply (disabled)"
	apply.disabled = true
	apply.tooltip_text = "Scene writes and undo/redo are not available in this preview-only phase."
	buttons["apply"] = apply
	bar.add_child(apply)
	var create := Button.new()
	create.text = "Create New (locked)"
	create.disabled = true
	create.tooltip_text = "Scene writes remain locked until real-editor GUI and safety acceptance are complete."
	buttons["create"] = create
	bar.add_child(create)
	export_select = OptionButton.new()
	for text in ["Contour JSON", "PackedVector2Array text", "Statistics JSON", "Preview PNG"]: export_select.add_item(text)
	bar.add_child(export_select)
	var export_button := Button.new()
	export_button.text = "Export…"
	export_button.pressed.connect(_export)
	bar.add_child(export_button)
	file_dialog = FileDialog.new()
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	file_dialog.file_selected.connect(_write_export)
	add_child(file_dialog)
	_mode_changed(0)
	_update_info()

func _heading(parent: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	parent.add_child(HSeparator.new())
	parent.add_child(label)

func _add_row(parent: Control, label_text: String, widget: Control) -> void:
	var row := VBoxContainer.new()
	var label := Label.new()
	label.text = label_text
	row.add_child(label)
	row.add_child(widget)
	parent.add_child(row)
	rows[label_text] = row

func _spin(parent: Control, key: String, label_text: String, minimum: float, maximum: float, step: float, value: float) -> void:
	var widget := SpinBox.new()
	widget.min_value = minimum
	widget.max_value = maximum
	widget.step = step
	widget.value = value
	widget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	widget.value_changed.connect(_parameter_changed.bind(key))
	spin[key] = widget
	_add_row(parent, label_text, widget)

func set_selection(node: Node, snapshot: Dictionary, edited_scene_path: String) -> void:
	if is_instance_valid(worker): worker.cancel()
	_source_id += 1
	_image_bytes = PackedByteArray()
	if snapshot.get("valid", false):
		var image: Image = snapshot.image
		_image_bytes = image.get_data()
		_image_format = image.get_format()
		_image_mipmaps = image.has_mipmaps()
	node_ref = weakref(node) if is_instance_valid(node) else null
	scene_path = edited_scene_path
	controller.set_snapshot(snapshot)
	if not is_node_ready(): return
	viewport.texture = snapshot.get("texture") if snapshot.get("valid", false) else null
	viewport.texture_size = snapshot.get("texture_size", Vector2i.ZERO)
	viewport.original = snapshot.get("texture_contour", PackedVector2Array())
	viewport.reference.clear()
	viewport.simplified.clear()
	viewport.generated.clear()
	viewport.components = []
	viewport.selected_id = -1
	viewport.deviation_point = []
	component_list.clear()
	stats.clear()
	_update_info()
	if snapshot.get("valid", false) and visible:
		_start_analysis()
		call_deferred("_fit_initial")
	viewport.queue_redraw()

func activate_preview() -> void:
	if controller.snapshot.get("valid", false) and viewport.components.is_empty():
		_start_analysis()
	_fit_initial()

func _fit_initial() -> void:
	if is_instance_valid(viewport): viewport.fit_texture()

func _update_info() -> void:
	if info == null: return
	var data: Dictionary = controller.snapshot
	if not data.get("valid", false):
		info.text = data.get("error", "Select exactly one Polygon2D in the editor.")
		return
	var skin := "Skinned Polygon2D detected. Preview only; geometry and bone weights are protected." if data.has_weights else "Preview only; scene writing is disabled."
	info.text = "%s  |  %s  |  Texture %s  |  %d vertices  |  %d bones\n%s\n%s" % [data.name, data.path, data.texture_size, data.polygon.size(), data.bone_count, skin, data.get("mapping_warning", "")]

func _refresh_components() -> void:
	if not controller.snapshot.get("valid", false): return
	_refreshing = true
	var components := controller.components()
	viewport.components = components
	viewport.minimum_area = controller.minimum_area
	component_list.clear()
	component_list.add_item("None", 2147483647)
	for c in components:
		if c.pixel_count >= controller.minimum_area:
			component_list.add_item("Component %d — %d px" % [c.id, c.pixel_count], c.id)
	_set_component_selection(controller.component_id)
	_refreshing = false
	viewport.queue_redraw()

func _set_component_selection(id: int) -> void:
	for i in range(component_list.item_count):
		if component_list.get_item_id(i) == (2147483647 if id < 0 else id):
			component_list.select(i)
			break
	viewport.selected_id = id

func _component_changed(index: int) -> void:
	if _refreshing: return
	var id := component_list.get_item_id(index)
	controller.component_id = -1 if id == 2147483647 else id
	controller.invalidate()
	_clear_generated()
	viewport.selected_id = controller.component_id
	viewport.queue_redraw()

func _point_selected(point: Vector2i) -> void:
	var id: int = controller.choose_point(point)
	_set_component_selection(id)
	_clear_generated()
	stats.text = "No eligible component at that texture pixel." if id < 0 else "Selected component %d." % id
	viewport.queue_redraw()

func _rectangle_selected(rect: Rect2i) -> void:
	var matches: Array[Dictionary] = controller.candidates(rect)
	if matches.size() == 1:
		controller.component_id = matches[0].id
		controller.invalidate()
		_set_component_selection(controller.component_id)
		stats.text = "Selected component %d; rectangle only identifies the whole component." % controller.component_id
	elif matches.size() > 1:
		controller.component_id = -1
		controller.invalidate()
		_set_component_selection(-1)
		var text := "Multiple candidates; choose a Component ID:\n"
		for m in matches: text += "%d: %d overlapping pixels\n" % [m.id, m.overlap]
		stats.text = text
	else:
		controller.component_id = -1
		controller.invalidate()
		_set_component_selection(-1)
		stats.text = "No eligible component intersects the rectangle."
	_clear_generated()
	viewport.queue_redraw()

func _match_existing() -> void:
	if not controller.snapshot.get("valid", false): return
	stats.text = "Matching component…"
	var match_result: Dictionary = controller.choose_existing()
	_clear_generated()
	if match_result.valid:
		_set_component_selection(match_result.id)
		stats.text = "Matched component %d (%d overlapping pixel centers)." % [match_result.id, match_result.overlap]
	else:
		stats.text = match_result.error
	viewport.queue_redraw()

func _selection_changed(index: int) -> void:
	viewport.selection_mode = index
	if index == 0: _match_existing()

func _parameter_changed(value: float, key: String) -> void:
	if _refreshing: return
	if key == "alpha":
		controller.set_threshold(value)
		controller.component_data = []
		viewport.components = []
		component_list.clear()
		_start_analysis()
	elif key == "area":
		controller.minimum_area = int(value)
		if controller.component_id >= 0:
			var components := controller.components()
			if components[controller.component_id].pixel_count < controller.minimum_area: controller.component_id = -1
		_refresh_components()
	if key != "alpha":
		controller.invalidate()
		stats.text = "Preview outdated. Generate a new preview before applying."
		_schedule_live()

func _mode_changed(index: int) -> void:
	if rows.is_empty(): return
	rows["Target spacing (px)"].visible = index != 1
	rows["Target count (0 = spacing)"].visible = index == 2
	rows["Min spacing target (px)"].visible = index == 0 or index == 3
	rows["Curvature sensitivity"].visible = index == 0 or index == 3
	controller.invalidate()
	if stats != null: stats.text = "Preview outdated. Generate a new preview before applying."
	_schedule_live()

func _schedule_live() -> void:
	if is_instance_valid(live_preview) and live_preview.button_pressed and is_instance_valid(debounce) and controller.component_id >= 0:
		debounce.start()

func _display_changed(value: bool, property: String) -> void:
	viewport.set(property, value)
	viewport.queue_redraw()

func _clear_generated() -> void:
	if viewport == null: return
	viewport.generated.clear()
	viewport.reference.clear()
	viewport.simplified.clear()
	viewport.deviation_point = []
	viewport.queue_redraw()

func _view_action(action: String) -> void:
	match action:
		"texture": viewport.fit_texture()
		"component": viewport.fit_component()
		"reset": viewport.reset_view()

func _reset() -> void:
	_refreshing = true
	for entry in [["alpha", 0.08], ["area", 10], ["padding", 3], ["tolerance", 1.5], ["error", 3], ["spacing", 15], ["count", 0], ["minimum", 5], ["maximum", 30], ["sensitivity", 0.5]]: spin[entry[0]].value = entry[1]
	mode_select.select(0)
	_refreshing = false
	controller.minimum_area = 10
	controller.set_threshold(0.08)
	controller.invalidate()
	controller.component_data = []
	viewport.components = []
	_mode_changed(0)
	_start_analysis()
	_clear_generated()

func _start_analysis() -> void:
	if not is_instance_valid(worker) or not controller.snapshot.get("valid", false): return
	controller.invalidate()
	var dimensions: Vector2i = controller.snapshot.texture_size
	var request := {"kind": "analysis", "generation": controller.generation, "source_id": _source_id, "width": dimensions.x, "height": dimensions.y, "mipmaps": _image_mipmaps, "format": _image_format, "bytes": _image_bytes, "threshold": controller.threshold}
	if stats != null: stats.text = "Analyzing texture in background…"
	worker.submit(request)

func _generate() -> void:
	if node_ref == null or not is_instance_valid(node_ref.get_ref()):
		stats.text = "The selected node no longer exists. Select a Polygon2D again."
		return
	if controller.component_id < 0:
		stats.text = "Select a component first."
		return
	controller.invalidate()
	var modes := ["auto", "preserve", "uniform", "adaptive"]
	var options := {"spacing": spin.spacing.value, "count": int(spin.count.value), "min_spacing": spin.minimum.value, "max_edge": spin.maximum.value, "sensitivity": spin.sensitivity.value, "max_error": spin.error.value, "tolerance": spin.tolerance.value, "threshold": controller.threshold}
	var size: Vector2i = controller.snapshot.texture_size
	var request := {"generation": controller.generation, "source_id": _source_id, "width": size.x, "height": size.y, "mipmaps": _image_mipmaps, "format": _image_format, "bytes": _image_bytes, "component_id": controller.component_id, "node_id": node_ref.get_ref().get_instance_id(), "threshold": controller.threshold, "mode": modes[mode_select.selected], "padding": int(spin.padding.value), "options": options}
	stats.text = "Generating preview… Previous contour, if shown, is outdated."
	worker.submit(request)

func _preview_completed(token: int, result: Dictionary) -> void:
	if token != controller.generation or node_ref == null or not is_instance_valid(node_ref.get_ref()):
		return
	if result.get("kind", "") == "analysis":
		if result.valid:
			controller.component_data.assign(result.components)
			_refresh_components()
			stats.text = "Texture analyzed. Select a component."
		else:
			stats.text = "Texture analysis failed: " + result.get("error", "unknown error")
		return
	controller.result = result
	if not result.valid:
		stats.text = "PREVIEW_INVALID — previous contour, if shown, is stale\n" + str(result.get("errors", result.get("fallback_reason", "Unknown error"))) + "\n" + str(result.get("candidates", []))
		return
	viewport.generated = result.polygon
	viewport.reference = result.reference
	viewport.simplified = result.simplified
	viewport.deviation_point = result.deviation.get("maximum_point", [])
	viewport.queue_redraw()
	var v: Dictionary = result.validation
	var d: Dictionary = result.deviation
	stats.text = "%s — geometry preview only; Apply unavailable\nOriginal / generated vertices: %d / %d\nRequested / actual: %s / %s\nFallback: %s (%s)  |  Repairs: %d\nPerimeter / area: %.2f / %.2f\nMin / max / mean edge: %.2f / %.2f / %.2f px\nEdge CV: %.3f\nTarget coverage: %.4f%%  |  Uncovered: %d  |  Foreign: %d\nObserved deviation: %.4f px\nSampling bound: %.4f px  |  Geometric upper: %.4f px\nLimit: %.2f px  |  Sampling step: %.2f px\nEngineering margin: %.3f px (not a proof)\nTime: %.1f ms\n%s" % [result.preview_status, controller.snapshot.polygon.size(), v.vertex_count, result.requested_mode, result.actual_mode, result.fallback_used, result.fallback_reason, result.repair_iterations, v.perimeter, v.area, v.min_edge_length, v.max_edge_length, v.mean_edge_length, v.edge_length_coefficient_of_variation, v.coverage * 100.0, v.uncovered_pixel_count, v.foreign_pixel_count, d.maximum, d.maximum_error_bound, d.upper_bound, spin.error.value, d.sampling_spacing, result.engineering_margin, result.processing_time_ms, result.numeric_uncertainty]

func _export() -> void:
	if not controller.result.get("valid", false):
		stats.text = "Generate a valid preview before exporting."
		return
	var extensions := ["*.json ; Contour JSON", "*.txt ; PackedVector2Array text", "*.json ; Statistics JSON", "*.png ; Preview PNG"]
	file_dialog.clear_filters()
	file_dialog.add_filter(extensions[export_select.selected])
	file_dialog.current_file = ["contour.json", "contour.txt", "statistics.json", "preview.png"][export_select.selected]
	file_dialog.popup_centered_ratio(0.7)

func _write_export(path: String) -> void:
	var resource_path: String = controller.snapshot.texture.resource_path
	var source_path := ProjectSettings.globalize_path(resource_path).simplify_path()
	var absolute_scene := ProjectSettings.globalize_path(scene_path).simplify_path() if not scene_path.is_empty() else ""
	var destination := path.simplify_path()
	if destination == source_path or (not absolute_scene.is_empty() and destination == absolute_scene):
		stats.text = "Export refused: destination is the source texture or scene."
		return
	var result: Dictionary = controller.result
	var vertices := []
	for p in result.polygon: vertices.append([p.x, p.y])
	var error := OK
	if export_select.selected == 3:
		var image: Image = controller.snapshot.image.duplicate()
		image.convert(Image.FORMAT_RGBA8)
		for i in range(result.polygon.size()):
			var a: Vector2 = result.polygon[i]
			var b: Vector2 = result.polygon[(i + 1) % result.polygon.size()]
			var count := maxi(1, ceili(a.distance_to(b) * 2))
			for j in range(count + 1):
				var p := Vector2i(a.lerp(b, float(j) / count).round())
				if p.x >= 0 and p.y >= 0 and p.x < image.get_width() and p.y < image.get_height(): image.set_pixelv(p, Color.DODGER_BLUE)
		error = image.save_png(path)
	else:
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			stats.text = "Export failed: " + str(FileAccess.get_open_error())
			return
		if export_select.selected == 1:
			var numbers := PackedStringArray()
			for p in result.polygon:
				numbers.append(str(p.x)); numbers.append(str(p.y))
			file.store_string("# Texture pixel coordinates; do not overwrite skinned geometry.\nPackedVector2Array(" + ", ".join(numbers) + ")\n")
		elif export_select.selected == 0:
			file.store_string(JSON.stringify({"coordinate_system": "texture pixels", "component_id": controller.component_id, "vertices": vertices}, "  "))
		else:
			file.store_string(JSON.stringify({"coordinate_system": "texture pixels", "component_id": controller.component_id, "requested_mode": result.requested_mode, "actual_mode": result.actual_mode, "fallback": result.fallback_used, "repair_iterations": result.repair_iterations, "validation": result.validation, "deviation": result.deviation, "numeric_uncertainty": result.numeric_uncertainty, "preview_status": result.preview_status}, "  "))
	stats.text = "Export complete: " + path if error == OK else "Export failed: " + str(error)
