@tool
extends Window
signal language_changed(choice: String)
const Preview = preload("preview_controller.gd")
const TextureView = preload("texture_viewport.gd")
const PreviewWorker = preload("preview_worker.gd")
const Localization = preload("../localization/localization_manager.gd")
const Snapshot = preload("../adapters/polygon2d_snapshot.gd")
const Writer = preload("../adapters/polygon2d_writer.gd")
const Compatibility = preload("../adapters/polygon2d_compatibility.gd")
const Reader = preload("../adapters/polygon2d_reader.gd")
# Scene writes are enabled only after per-preview compatibility checks.
const RELEASE_WRITES = true
var writes_enabled := RELEASE_WRITES
var edit_root: WeakRef
var edit_undo: Object
var write_baseline := {}
var generated_request := {}
var locale = Localization.new()
var localized_controls := []
var localized_options := []
var language_select: OptionButton
var advanced: VBoxContainer
var summary: Label
var safety_notice: Label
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
	if Engine.is_editor_hint(): theme = EditorInterface.get_base_control().theme
	hide()
	title = "PolyVela"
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
	hide()
	if is_instance_valid(worker): worker.cancel()
	if is_instance_valid(debounce): debounce.stop()
	_invalidate_preview()
	_clear_generated()
	if summary != null: summary.text = ""
	if stats != null: stats.clear()

func _build() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	info = Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.visible = false
	root.add_child(info)
	var tools := HBoxContainer.new()
	root.add_child(tools)
	selection_select = OptionButton.new()
	_localized_items(selection_select, ["Match Existing Polygon", "Click Component", "Rectangle Selection", "Pan"])
	selection_select.selected = 1
	selection_select.item_selected.connect(_selection_changed)
	tools.add_child(selection_select)
	for entry in [["Match Existing Polygon", "match", "ToolSelect"], ["Zoom Out", "out", "ZoomLess"], ["Zoom In", "in", "ZoomMore"], ["Fit Texture", "texture", "ZoomReset"], ["Fit Component", "component", "CenterView"], ["100% / Reset View", "reset", "Reload"]]:
		var button := Button.new()
		_localize(button, entry[0])
		tools.add_child(button)
		button.tooltip_text = locale.text(entry[0])
		if button.has_theme_icon(entry[2], "EditorIcons"):
			button.icon = button.get_theme_icon(entry[2], "EditorIcons")
			button.text = ""
			button.set_meta("icon_only", true)
		button.pressed.connect(_view_action.bind(entry[1]))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(spacer)
	language_select = OptionButton.new()
	_localized_items(language_select, ["Follow Editor", "Simplified Chinese", "English"])
	language_select.item_selected.connect(_language_changed)
	tools.add_child(language_select)
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(split)
	if Engine.is_editor_hint():
		var settings := EditorInterface.get_editor_settings()
		split.split_offset = int(settings.get_project_metadata("polyvela", "split_offset", settings.get_project_metadata("polykit", "split_offset", 0)))
		split.dragged.connect(func(offset: int) -> void: settings.set_project_metadata("polyvela", "split_offset", offset))
	viewport = TextureView.new()
	viewport.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	viewport.size_flags_vertical = Control.SIZE_EXPAND_FILL
	viewport.point_selected.connect(_point_selected)
	viewport.rectangle_selected.connect(_rectangle_selected)
	viewport.status_changed.connect(func(text: String) -> void: status.text = text)
	split.add_child(viewport)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 360 * (EditorInterface.get_editor_scale() if Engine.is_editor_hint() else 1.0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(scroll)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(side)
	_heading(side, "Contour Settings")
	mode_select = OptionButton.new()
	_localized_items(mode_select, ["Auto", "Preserve Shape", "Uniform", "Adaptive"])
	mode_select.item_selected.connect(_mode_changed)
	_add_row(side, "Mode", mode_select)
	_spin(side, "padding", "Padding (px)", 0, 20, 1, 3)
	_spin(side, "spacing", "Target spacing (px)", 5, 100, 1, 15)
	component_list = OptionButton.new()
	component_list.item_selected.connect(_component_changed)
	_add_row(side, "Component ID", component_list)
	var advanced_button := Button.new()
	advanced_button.toggle_mode = true
	_localize(advanced_button, "Advanced Settings")
	side.add_child(advanced_button)
	advanced = VBoxContainer.new()
	advanced.visible = false
	side.add_child(advanced)
	advanced_button.toggled.connect(func(on: bool) -> void: advanced.visible = on)
	_spin(advanced, "alpha", "Alpha threshold", 0.01, 1.0, 0.01, 0.08)
	_spin(advanced, "area", "Minimum area (px²)", 1, 100000, 1, 10)
	_spin(advanced, "tolerance", "Simplification (px)", 0, 10, 0.1, 1.5)
	_spin(advanced, "error", "Deviation limit (px)", 0.25, 20, 0.25, 3)
	_spin(advanced, "count", "Target count (0 = spacing)", 0, 5000, 1, 0)
	_spin(advanced, "minimum", "Min spacing target (px)", 1, 30, 1, 5)
	_spin(advanced, "maximum", "Max edge length (px)", 5, 150, 1, 30)
	_spin(advanced, "sensitivity", "Curvature sensitivity", 0, 1, 0.05, 0.5)
	live_preview = CheckBox.new()
	_localize(live_preview, "Live Preview")
	live_preview.button_pressed = true
	side.add_child(live_preview)
	live_preview.toggled.connect(func(on: bool) -> void:
		buttons.generate.visible = not on
		if on: _schedule_live()
	)
	var layers := HBoxContainer.new()
	root.add_child(layers)
	for entry in [["Original contour", "show_original", true], ["Vertices", "show_vertices", true]]:
		_add_display_toggle(layers, entry)
	var extra_button := Button.new()
	extra_button.toggle_mode = true
	_localize(extra_button, "Display")
	layers.add_child(extra_button)
	var extra := VBoxContainer.new()
	extra.visible = false
	side.add_child(extra)
	extra_button.toggled.connect(func(on: bool) -> void: extra.visible = on)
	for entry in [["Texture", "show_texture", true], ["Reference contour", "show_reference", false], ["Simplified contour", "show_simplified", false], ["Generated contour", "show_generated", true], ["Vertex indices", "show_indices", false], ["Components", "show_components", false], ["Protected vertices", "show_protected", false], ["Deviation marker", "show_errors", false]]:
		_add_display_toggle(extra, entry)
	var details := Button.new()
	details.toggle_mode = true
	_localize(details, "Details")
	side.add_child(details)
	stats = RichTextLabel.new()
	stats.fit_content = true
	stats.scroll_active = false
	stats.selection_enabled = true
	stats.visible = false
	side.add_child(stats)
	details.toggled.connect(func(on: bool) -> void: stats.visible = on)
	status = Label.new()
	status.text = locale.text("Wheel: zoom at cursor  |  Middle drag: pan")
	layers.add_child(status)
	summary = Label.new()
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(summary)
	safety_notice = Label.new()
	safety_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(safety_notice)
	var bar := VBoxContainer.new()
	side.add_child(bar)
	var reset := Button.new()
	_localize(reset, "Reset Defaults")
	reset.pressed.connect(_reset)
	bar.add_child(reset)
	var generate := Button.new()
	_localize(generate, "Generate Preview")
	generate.pressed.connect(_generate)
	generate.visible = false
	bar.add_child(generate)
	buttons["generate"] = generate
	export_select = OptionButton.new()
	_localized_items(export_select, ["Contour JSON", "PackedVector2Array text", "Statistics JSON", "Preview PNG"])
	export_select.visible = false
	bar.add_child(export_select)
	var more := MenuButton.new()
	_localize(more, "More")
	bar.add_child(more)
	for i in range(export_select.item_count): more.get_popup().add_item(export_select.get_item_text(i), i)
	more.get_popup().id_pressed.connect(func(id: int) -> void:
		export_select.select(id)
		_export()
	)
	more.set_meta("localized_export", true)
	localized_controls.append([more, "More"])
	var cancel := Button.new()
	_localize(cancel, "Cancel")
	cancel.pressed.connect(_close_preview)
	bar.add_child(cancel)
	var apply := Button.new()
	_localize(apply, "Apply Contour")
	apply.disabled = true
	apply.pressed.connect(_apply_contour)
	apply.tooltip_text = locale.text("Apply the validated contour. Changes can be undone.")
	buttons["apply"] = apply
	bar.add_child(apply)
	# Compatibility for existing integration callers; no second visible action.
	var create := Button.new()
	create.disabled = true
	create.visible = false
	buttons["create"] = create
	bar.add_child(create)
	file_dialog = FileDialog.new()
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	file_dialog.file_selected.connect(_write_export)
	add_child(file_dialog)
	_mode_changed(0)
	_update_info()

func _localize(control: Control, source: String) -> void:
	control.set("text", locale.text(source))
	localized_controls.append([control, source])

func _localized_items(control: OptionButton, sources: Array) -> void:
	for source in sources: control.add_item(locale.text(source))
	localized_options.append([control, sources])

func _language_changed(index: int) -> void:
	locale.choice = ["follow", "zh_CN", "en"][index]
	language_changed.emit(locale.choice)
	title = "PolyVela"
	for entry in localized_controls:
		if is_instance_valid(entry[0]):
			if not entry[0].has_meta("icon_only"): entry[0].set("text", locale.text(entry[1]))
			else: entry[0].tooltip_text = locale.text(entry[1])
			if entry[0].has_meta("localized_export"):
				for i in range(4): entry[0].get_popup().set_item_text(i, locale.text(["Contour JSON", "PackedVector2Array text", "Statistics JSON", "Preview PNG"][i]))
	for entry in localized_options:
		for i in range(entry[1].size()): entry[0].set_item_text(i, locale.text(entry[1][i]))
	_update_info()
	_refresh_components()

func _add_display_toggle(parent: Control, entry: Array) -> void:
	var toggle := CheckBox.new()
	_localize(toggle, entry[0])
	toggle.button_pressed = entry[2]
	viewport.set(entry[1], entry[2])
	toggle.toggled.connect(_display_changed.bind(entry[1]))
	parent.add_child(toggle)

func _heading(parent: Control, text: String) -> void:
	var label := Label.new()
	_localize(label, text)
	parent.add_child(HSeparator.new())
	parent.add_child(label)

func _add_row(parent: Control, label_text: String, widget: Control) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	_localize(label, label_text)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	widget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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

func configure_write(root: Node, undo: Object) -> void:
	edit_root = weakref(root) if is_instance_valid(root) else null
	edit_undo = undo

func set_selection(node: Node, snapshot: Dictionary, edited_scene_path: String) -> void:
	if buttons.has("apply"): buttons.apply.disabled = true
	write_baseline = {}
	generated_request = {}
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
	viewport.reference = PackedVector2Array()
	viewport.simplified = PackedVector2Array()
	viewport.generated = PackedVector2Array()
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
	if not controller.snapshot.get("valid", false): return
	if viewport.components.is_empty():
		_start_analysis()
	elif controller.component_id >= 0:
		if summary != null: summary.text = locale.text("Preparing preview…") if live_preview.button_pressed else locale.text("Generate Preview")
		_schedule_live()
	else:
		if summary != null: summary.text = locale.text("Texture analyzed. Select a component.")
	_fit_initial()

func _fit_initial() -> void:
	if is_instance_valid(viewport): viewport.fit_texture()

func _update_info() -> void:
	if info == null: return
	var data: Dictionary = controller.snapshot
	if not data.get("valid", false):
		info.text = data.get("error", "Select exactly one Polygon2D in the editor.")
		return
	var skin := locale.text("Skinned node; an independent unskinned node would be created.") if data.get("bone_count", 0) > 0 or not data.get("skeleton", "").is_empty() else ""
	if safety_notice != null:
		safety_notice.text = locale.text("Generate a valid preview before applying.") if writes_enabled else locale.text("Preview-only development version; scene writing is not available.")
		if not skin.is_empty(): safety_notice.text += "  " + skin
	if buttons.has("apply"): buttons.apply.text = locale.text("Create New Polygon2D" if not skin.is_empty() else "Apply Contour")
	var texture_name: String = data.texture.resource_path.get_file()
	if texture_name.is_empty(): texture_name = data.texture.resource_name
	title = "PolyVela — %s · %s · %d %s" % [data.name, texture_name, data.polygon.size(), locale.text("vertices")]
	info.text = ""

func _refresh_components() -> void:
	if not controller.snapshot.get("valid", false): return
	_refreshing = true
	var components := controller.components()
	viewport.components = components
	viewport.minimum_area = controller.minimum_area
	component_list.clear()
	component_list.add_item(locale.text("None"), 2147483647)
	for c in components:
		if c.pixel_count >= controller.minimum_area:
			component_list.add_item("%s %d — %d px" % [locale.text("Component"), c.id, c.pixel_count], c.id)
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
	_invalidate_preview()
	_schedule_live()
	_clear_generated()
	viewport.selected_id = controller.component_id
	viewport.queue_redraw()

func _point_selected(point: Vector2i) -> void:
	var id: int = controller.choose_point(point)
	_set_component_selection(id)
	_schedule_live()
	_clear_generated()
	stats.text = locale.text("No eligible component at that texture pixel.") if id < 0 else "%s %d" % [locale.text("Component"), id]
	if summary != null: summary.text = stats.text
	viewport.queue_redraw()

func _rectangle_selected(rect: Rect2i) -> void:
	var matches: Array[Dictionary] = controller.candidates(rect)
	if matches.size() == 1:
		controller.component_id = matches[0].id
		_invalidate_preview()
		_set_component_selection(controller.component_id)
		_schedule_live()
		stats.text = locale.text("Selected component %d; rectangle only identifies the whole component.") % controller.component_id
	elif matches.size() > 1:
		controller.component_id = -1
		_invalidate_preview()
		_set_component_selection(-1)
		var text := locale.text("Multiple candidates; choose a Component ID:\n")
		for m in matches: text += locale.text("%d: %d overlapping pixels\n") % [m.id, m.overlap]
		stats.text = text
	else:
		controller.component_id = -1
		_invalidate_preview()
		_set_component_selection(-1)
		stats.text = locale.text("No eligible component intersects the rectangle.")
	_clear_generated()
	if summary != null: summary.text = stats.text
	viewport.queue_redraw()

func _match_existing() -> void:
	if not controller.snapshot.get("valid", false) or not is_instance_valid(worker): return
	_invalidate_preview()
	_clear_generated()
	stats.text = locale.text("Matching component…")
	if summary != null: summary.text = stats.text
	var dimensions: Vector2i = controller.snapshot.texture_size
	worker.submit({"kind": "match", "generation": controller.generation, "source_id": _source_id, "width": dimensions.x, "height": dimensions.y, "mipmaps": _image_mipmaps, "format": _image_format, "bytes": _image_bytes, "threshold": controller.threshold, "minimum_area": controller.minimum_area, "contour": controller.snapshot.get("texture_contour", PackedVector2Array())})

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
		_invalidate_preview()
		stats.text = locale.text("Preview outdated. Generate a new preview before applying.")
		if summary != null: summary.text = stats.text
		_schedule_live()

func _mode_changed(index: int) -> void:
	if rows.is_empty(): return
	rows["Target spacing (px)"].visible = index != 1
	rows["Target count (0 = spacing)"].visible = index == 2
	rows["Min spacing target (px)"].visible = index == 0 or index == 3
	rows["Curvature sensitivity"].visible = index == 0 or index == 3
	_invalidate_preview()
	if stats != null: stats.text = locale.text("Preview outdated. Generate a new preview before applying.")
	if summary != null: summary.text = stats.text
	_schedule_live()

func _schedule_live() -> void:
	if visible and is_instance_valid(live_preview) and live_preview.button_pressed and is_instance_valid(debounce) and controller.component_id >= 0:
		debounce.start()

func _display_changed(value: bool, property: String) -> void:
	viewport.set(property, value)
	viewport.queue_redraw()

func _invalidate_preview() -> void:
	controller.invalidate()
	if buttons.has("apply"): buttons.apply.disabled = true

func _clear_generated() -> void:
	if buttons.has("apply"): buttons.apply.disabled = true
	if viewport == null: return
	# Packed arrays are shared by reference, including arrays in the worker's
	# reference cache. Replace the display arrays instead of clearing them.
	viewport.generated = PackedVector2Array()
	viewport.reference = PackedVector2Array()
	viewport.simplified = PackedVector2Array()
	viewport.deviation_point = []
	viewport.queue_redraw()

func _view_action(action: String) -> void:
	match action:
		"match": _match_existing()
		"out": viewport.mapper.zoom_at(viewport.size * 0.5, 1.0 / 1.15); viewport.queue_redraw()
		"in": viewport.mapper.zoom_at(viewport.size * 0.5, 1.15); viewport.queue_redraw()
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
	_invalidate_preview()
	controller.component_data = []
	viewport.components = []
	_mode_changed(0)
	_start_analysis()
	_clear_generated()

func _start_analysis() -> void:
	if not is_instance_valid(worker) or not controller.snapshot.get("valid", false): return
	_invalidate_preview()
	var dimensions: Vector2i = controller.snapshot.texture_size
	var request := {"kind": "analysis", "generation": controller.generation, "source_id": _source_id, "width": dimensions.x, "height": dimensions.y, "mipmaps": _image_mipmaps, "format": _image_format, "bytes": _image_bytes, "threshold": controller.threshold}
	if stats != null: stats.text = locale.text("Analyzing texture in background…")
	if summary != null: summary.text = stats.text
	worker.submit(request)

func _generate() -> void:
	if node_ref == null or not is_instance_valid(node_ref.get_ref()):
		stats.text = locale.text("The selected node no longer exists. Select a Polygon2D again.")
		return
	if controller.component_id < 0:
		stats.text = locale.text("Select a component first.")
		return
	_invalidate_preview()
	var modes := ["auto", "preserve", "uniform", "adaptive"]
	var options := {"spacing": spin.spacing.value, "count": int(spin.count.value), "min_spacing": spin.minimum.value, "max_edge": spin.maximum.value, "sensitivity": spin.sensitivity.value, "max_error": spin.error.value, "tolerance": spin.tolerance.value, "threshold": controller.threshold}
	var size: Vector2i = controller.snapshot.texture_size
	generated_request = options.duplicate(true)
	generated_request.merge({"generation": controller.generation, "component_id": controller.component_id, "padding": int(spin.padding.value), "mode": modes[mode_select.selected]}, true)
	var root: Node = edit_root.get_ref() if edit_root != null else null
	write_baseline = Snapshot.capture(root, node_ref.get_ref()) if is_instance_valid(root) else {}
	var request := {"generation": controller.generation, "source_id": _source_id, "width": size.x, "height": size.y, "mipmaps": _image_mipmaps, "format": _image_format, "bytes": _image_bytes, "component_id": controller.component_id, "node_id": node_ref.get_ref().get_instance_id(), "threshold": controller.threshold, "mode": modes[mode_select.selected], "padding": int(spin.padding.value), "options": options}
	stats.text = locale.text("Generating preview… Previous contour, if shown, is outdated.")
	if summary != null: summary.text = stats.text
	worker.submit(request)

func _preview_completed(token: int, result: Dictionary) -> void:
	if token != controller.generation or node_ref == null or not is_instance_valid(node_ref.get_ref()):
		return
	if result.get("kind", "") == "analysis":
		if result.valid:
			controller.component_data.assign(result.components)
			_refresh_components()
			stats.text = locale.text("Texture analyzed. Select a component.")
			if summary != null: summary.text = stats.text
		else:
			stats.text = locale.text("Texture analysis failed.") + " " + result.get("error", "")
			if summary != null: summary.text = stats.text
		return
	if result.get("kind", "") == "match":
		if result.get("valid", false):
			controller.component_id = result.id
			_set_component_selection(result.id)
			stats.text = locale.text("Matched component %d (%d overlapping pixel centers).") % [result.id, result.overlap]
			_schedule_live()
		else:
			controller.component_id = -1
			_set_component_selection(-1)
			stats.text = result.get("error", "")
		if summary != null: summary.text = stats.text
		viewport.queue_redraw()
		return
	controller.result = result
	if not result.valid:
		if summary != null: summary.text = locale.text("Preview failed; previous contour is outdated.")
		stats.text = locale.text("Preview failed; previous contour is outdated.") + "\n" + str(result.get("errors", result.get("fallback_reason", "Unknown error"))) + "\n" + str(result.get("candidates", []))
		return
	# Keep UI-owned arrays independent of the worker's cached geometry.
	viewport.generated = result.polygon.duplicate()
	viewport.reference = result.reference.duplicate()
	viewport.simplified = result.simplified.duplicate()
	viewport.deviation_point = result.deviation.get("maximum_point", [])
	viewport.queue_redraw()
	if summary != null: summary.text = "%d → %d %s · %s" % [controller.snapshot.polygon.size(), result.polygon.size(), locale.text("vertices"), locale.text("Contour validation passed") if result.preview_status == "PREVIEW_VALID" else locale.text("Numeric uncertainty; writing unavailable.")]
	_refresh_write_state()
	var v: Dictionary = result.validation
	var d: Dictionary = result.deviation
	stats.text = locale.text("%s — contour validation\nOriginal / generated vertices: %d / %d\nRequested / actual: %s / %s\nFallback: %s (%s)  |  Repairs: %d\nPerimeter / area: %.2f / %.2f\nMin / max / mean edge: %.2f / %.2f / %.2f px\nEdge CV: %.3f\nTarget coverage: %.4f%%  |  Uncovered: %d  |  Foreign: %d\nObserved deviation: %.4f px\nSampling bound: %.4f px  |  Geometric upper: %.4f px\nLimit: %.2f px  |  Sampling step: %.2f px\nEngineering margin: %.3f px (not a proof)\nTime: %.1f ms\n%s") % [result.preview_status, controller.snapshot.polygon.size(), v.vertex_count, result.requested_mode, result.actual_mode, result.fallback_used, result.fallback_reason, result.repair_iterations, v.perimeter, v.area, v.min_edge_length, v.max_edge_length, v.mean_edge_length, v.edge_length_coefficient_of_variation, v.coverage * 100.0, v.uncovered_pixel_count, v.foreign_pixel_count, d.maximum, d.maximum_error_bound, d.upper_bound, spin.error.value, d.sampling_spacing, result.engineering_margin, result.processing_time_ms, result.numeric_uncertainty]

func _refresh_write_state() -> void:
	if not buttons.has("apply"): return
	buttons.apply.disabled = true
	if not writes_enabled:
		if safety_notice != null: safety_notice.text = locale.text("Preview-only development version; scene writing is not available.")
		return
	var root: Node = edit_root.get_ref() if edit_root != null else null
	var node: Node = node_ref.get_ref() if node_ref != null else null
	if not is_instance_valid(root) or not is_instance_valid(node) or edit_undo == null:
		if safety_notice != null: safety_notice.text = locale.text("The selected node no longer exists. Select a Polygon2D again.")
		return
	var intent := "new" if node.get_bone_count() > 0 or not node.skeleton.is_empty() else "existing"
	var eligibility := Compatibility.check(root, node, write_baseline, controller.result, generated_request, generated_request)
	var allowed: bool = eligibility.can_create_new_polygon if intent == "new" else eligibility.can_apply_to_existing
	buttons.apply.disabled = not allowed
	if safety_notice != null:
		if allowed:
			safety_notice.text = locale.text("Skinned node; an independent unskinned node would be created.") if intent == "new" else locale.text("Ready to apply; changes can be undone.")
		else:
			var reasons: Array = eligibility.get("create_blocking_errors", []) if intent == "new" else eligibility.get("blocking_errors", [])
			safety_notice.text = locale.text("Cannot apply: ") + "; ".join(reasons)

func _apply_contour() -> void:
	if not writes_enabled:
		if summary != null: summary.text = locale.text("Preview-only development version; scene writing is not available.")
		return
	var root: Node = edit_root.get_ref() if edit_root != null else null
	var node: Node = node_ref.get_ref() if node_ref != null else null
	if not is_instance_valid(root) or not is_instance_valid(node) or edit_undo == null:
		if summary != null: summary.text = locale.text("The selected node no longer exists. Select a Polygon2D again.")
		return
	var options := {"spacing": spin.spacing.value, "count": int(spin.count.value), "min_spacing": spin.minimum.value, "max_edge": spin.maximum.value, "sensitivity": spin.sensitivity.value, "max_error": spin.error.value, "tolerance": spin.tolerance.value, "threshold": controller.threshold, "generation": controller.generation, "component_id": controller.component_id, "padding": int(spin.padding.value), "mode": ["auto", "preserve", "uniform", "adaptive"][mode_select.selected]}
	var intent := "new" if node.get_bone_count() > 0 or not node.skeleton.is_empty() else "existing"
	var prepared := Writer.prepare(root, node, write_baseline, controller.result, generated_request, options, intent)
	if not prepared.get("valid", false):
		buttons.apply.disabled = true
		summary.text = str(prepared.get("errors", []))
		return
	var outcome := Writer.create_new(edit_undo, root, node, prepared, options) if intent == "new" else Writer.apply_existing(edit_undo, root, node, prepared, options)
	if not outcome.get("valid", false):
		buttons.apply.disabled = true
		summary.text = str(outcome.get("error", ""))
		return
	_invalidate_preview()
	_clear_generated()
	if intent == "existing":
		set_selection(node, Reader.read(node), scene_path)
		summary.text = locale.text("Contour applied. Use Undo to restore.")
	else:
		summary.text = locale.text("Created unskinned polygon: ") + str(outcome.node.name) + ". " + locale.text("The original remains visible; the two nodes overlap.")

func _export() -> void:
	if not controller.result.get("valid", false):
		stats.text = locale.text("Generate a valid preview before exporting.")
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
		stats.text = locale.text("Export refused: destination is the source texture or scene.")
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
			stats.text = locale.text("Export failed: ") + str(FileAccess.get_open_error())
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
	stats.text = locale.text("Export complete: ") + path if error == OK else locale.text("Export failed: ") + str(error)
	if summary != null: summary.text = stats.text
