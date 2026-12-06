@tool
extends Window
signal language_changed(choice: String)
signal texture_requested(resource: Resource)
signal preview_event(kind: String, result: Dictionary)
signal components_changed
signal component_selected(id: int)
const Preview = preload("preview_controller.gd")
const TextureView = preload("texture_viewport.gd")
const PreviewWorker = preload("preview_worker.gd")
const Localization = preload("../localization/localization_manager.gd")
const Snapshot = preload("../adapters/polygon2d_snapshot.gd")
const Writer = preload("../adapters/polygon2d_writer.gd")
const Compatibility = preload("../adapters/polygon2d_compatibility.gd")
const Reader = preload("../adapters/polygon2d_reader.gd")
const JointReader = preload("../adapters/skeleton_joint_reader.gd")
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
var language_select: MenuButton
var display_menu: MenuButton
var zoom_edit: LineEdit
var advanced: VBoxContainer
var summary: Label
var safety_notice: Label
var controller = Preview.new()
var viewport: Control
var info: Label
var status: Label
var stats: RichTextLabel
var component_list: OptionButton
var _component_thumbnails := {}
var mode_select: OptionButton
var selection_select: OptionButton
var tool_buttons := {}
var texture_picker: Control
var status_icon: TextureRect
var _syncing_texture_picker := false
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
var ignore_small_components: CheckBox
var mesh_enabled: CheckBox
var joint_enabled: CheckBox
var weight_bone_select: OptionButton
var _joint_check_elapsed := 0.0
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
	# A selection can arrive while the plugin is entering the tree, before the
	# controls exist. Bind that retained snapshot once the window is ready.
	if not controller.snapshot.is_empty():
		var selected: Node = node_ref.get_ref() if node_ref != null else null
		var retained: Dictionary = controller.snapshot
		set_selection(selected, retained, scene_path)

func _exit_tree() -> void:
	if is_instance_valid(worker):
		worker.shutdown()

func _process(delta: float) -> void:
	if not visible or not generated_request.has("joint_snapshot") or not controller.result.get("valid", false): return
	_joint_check_elapsed += delta
	if _joint_check_elapsed < 0.25: return
	_joint_check_elapsed = 0.0
	var node: Node = node_ref.get_ref() if node_ref != null else null
	if not is_instance_valid(node) or JointReader.read(node) != generated_request.joint_snapshot:
		_invalidate_preview()
		_clear_generated()
		if summary != null: summary.text = locale.text("Skeleton pose changed. Generate the preview again.")
		_schedule_live()

func _close_preview() -> void:
	hide()
	if is_instance_valid(worker): worker.cancel()
	if is_instance_valid(debounce): debounce.stop()
	_invalidate_preview()
	_clear_generated()
	if summary != null: summary.text = ""
	if stats != null: stats.clear()

const DISPLAY_ITEMS := [
	["Original contour", "show_original", true], ["Vertices", "show_vertices", true],
	["Texture", "show_texture", true], ["Generated contour", "show_generated", true],
	["Reference contour", "show_reference", false], ["Simplified contour", "show_simplified", false],
	["Protected vertices", "show_protected", false], ["Vertex indices", "show_indices", false],
	["Components", "show_components", false], ["Deviation marker", "show_errors", false],
	["Live Preview", "live_preview", true]
]

func _build() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	info = Label.new()
	info.visible = false
	root.add_child(info)
	var tools := HBoxContainer.new()
	root.add_child(tools)
	var group := ButtonGroup.new()
	for entry in [["Click Component", 1, "ToolSelect", "↖"], ["Rectangle Selection", 2, "RectangleShape2D", "□"], ["Pan", 3, "ToolPan", "✋"]]:
		var tool := Button.new()
		tool.flat = true
		tool.toggle_mode = true
		tool.button_group = group
		tool.button_pressed = entry[1] == 1
		tool.tooltip_text = locale.text(entry[0])
		tool.text = entry[3]
		tool.set_meta("icon_only", true)
		tools.add_child(tool)
		if tool.has_theme_icon(entry[2], "EditorIcons"):
			tool.icon = tool.get_theme_icon(entry[2], "EditorIcons")
			tool.text = ""
		if entry[1] == 2:
			tool.icon = _toolbar_icon("selection")
			tool.text = ""
		localized_controls.append([tool, entry[0]])
		tool_buttons[entry[1]] = tool
		tool.pressed.connect(_selection_changed.bind(entry[1]))
	var match_button := Button.new()
	_localize(match_button, "Match")
	match_button.flat = true
	match_button.tooltip_text = locale.text("Match Existing Polygon")
	match_button.pressed.connect(_match_existing)
	tools.add_child(match_button)
	tools.add_child(VSeparator.new())
	var zoom_out := _tool_button(tools, "Zoom Out", "out", "", "−")
	zoom_out.custom_minimum_size.x = 30
	zoom_out.icon = _toolbar_icon("minus")
	zoom_out.text = ""
	zoom_edit = LineEdit.new()
	zoom_edit.custom_minimum_size.x = 50
	zoom_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	zoom_edit.text = "100%"
	zoom_edit.tooltip_text = locale.text("Zoom percentage")
	zoom_edit.text_submitted.connect(_zoom_submitted)
	zoom_edit.focus_exited.connect(func() -> void: _zoom_submitted(zoom_edit.text))
	tools.add_child(zoom_edit)
	var zoom_in := _tool_button(tools, "Zoom In", "in", "", "+")
	zoom_in.custom_minimum_size.x = 30
	zoom_in.icon = _toolbar_icon("plus")
	zoom_in.text = ""
	_tool_button(tools, "Fit Texture", "texture", "CenterView", "⌖")
	var fit_component := _tool_button(tools, "Fit Component", "component", "", "⊡")
	fit_component.icon = _toolbar_icon("fit")
	fit_component.text = ""
	tools.add_child(VSeparator.new())
	display_menu = MenuButton.new()
	_localize(display_menu, "Display")
	display_menu.flat = true
	tools.add_child(display_menu)
	var display_popup := display_menu.get_popup()
	for i in range(DISPLAY_ITEMS.size()):
		var entry: Array = DISPLAY_ITEMS[i]
		display_popup.add_check_item(locale.text(entry[0]), i)
		display_popup.set_item_checked(i, entry[2])
	display_popup.id_pressed.connect(_display_menu_selected)
	var more := MenuButton.new()
	_localize(more, "More")
	more.tooltip_text = locale.text("More")
	more.flat = true
	tools.add_child(more)
	export_select = OptionButton.new()
	_localized_items(export_select, ["Contour JSON", "PackedVector2Array text", "Statistics JSON", "Preview PNG"])
	export_select.visible = false
	root.add_child(export_select)
	for i in range(export_select.item_count): more.get_popup().add_item(export_select.get_item_text(i), i)
	more.get_popup().id_pressed.connect(func(id: int) -> void:
		export_select.select(id)
		_export()
	)
	more.set_meta("localized_export", true)
	language_select = MenuButton.new()
	language_select.flat = true
	_localize(language_select, "Language")
	language_select.tooltip_text = locale.text("Language")
	tools.add_child(language_select)
	tools.move_child(language_select, more.get_index())
	for name in ["Follow Editor", "Simplified Chinese", "English"]: language_select.get_popup().add_radio_check_item(locale.text(name))
	language_select.get_popup().set_item_checked(0, true)
	language_select.get_popup().id_pressed.connect(_language_changed)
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
	viewport.zoom_changed.connect(_sync_zoom)
	split.add_child(viewport)
	for entry in DISPLAY_ITEMS:
		if entry[1] != "live_preview": viewport.set(entry[1], entry[2])
	status = Label.new()
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	status.offset_left = 8
	status.offset_right = 230
	status.offset_top = -48
	status.offset_bottom = -12
	status.text = "X: —   Y: —"
	status.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	status.add_theme_constant_override("shadow_offset_x", 1)
	status.add_theme_constant_override("shadow_offset_y", 1)
	viewport.add_child(status)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 360 * (EditorInterface.get_editor_scale() if Engine.is_editor_hint() else 1.0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(scroll)
	var margins := MarginContainer.new()
	margins.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scale := EditorInterface.get_editor_scale() if Engine.is_editor_hint() else 1.0
	margins.add_theme_constant_override("margin_left", roundi(10 * scale))
	margins.add_theme_constant_override("margin_right", roundi(10 * scale))
	margins.add_theme_constant_override("margin_top", roundi(6 * scale))
	scroll.add_child(margins)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margins.add_child(side)
	_heading(side, "Contour Settings")
	side.add_child(HSeparator.new())
	if Engine.is_editor_hint():
		var picker := EditorResourcePicker.new()
		picker.base_type = "Texture2D"
		picker.resource_changed.connect(_texture_picker_changed)
		texture_picker = picker
		_add_row(side, "Texture", picker)
	mode_select = OptionButton.new()
	_localized_items(mode_select, ["Auto", "Preserve Shape", "Uniform", "Adaptive"])
	mode_select.item_selected.connect(_mode_changed)
	_add_row(side, "Mode", mode_select)
	_spin(side, "padding", "Padding (px)", 0, 20, 1, 3)
	_spin(side, "spacing", "Target spacing (px)", 5, 100, 1, 15)
	component_list = OptionButton.new()
	component_list.item_selected.connect(_component_changed)
	_add_row(side, "Component ID", component_list)
	side.add_child(HSeparator.new())
	var advanced_button := Button.new()
	advanced_button.toggle_mode = true
	advanced_button.flat = true
	advanced_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_localize(advanced_button, "More Options")
	advanced_button.set_meta("disclosure", true)
	advanced_button.text = "▸ " + locale.text("More Options")
	side.add_child(advanced_button)
	advanced = VBoxContainer.new()
	advanced.visible = false
	side.add_child(advanced)
	advanced_button.toggled.connect(func(on: bool) -> void:
		advanced.visible = on
		advanced_button.text = ("▾ " if on else "▸ ") + locale.text("More Options")
	)
	_spin(advanced, "alpha", "Alpha threshold", 0.01, 1.0, 0.01, 0.08)
	_spin(advanced, "area", "Minimum area (px²)", 1, 100000, 1, 10)
	ignore_small_components = CheckBox.new()
	_localize(ignore_small_components, "Ignore small foreign regions")
	ignore_small_components.tooltip_text = locale.text("Small regions may contain real artwork; they will not be protected from contour coverage.")
	advanced.add_child(ignore_small_components)
	ignore_small_components.toggled.connect(func(_value: bool) -> void:
		if _refreshing: return
		_invalidate_preview()
		if summary != null: summary.text = locale.text("Preview outdated. Generate a new preview before applying.")
		_schedule_live()
	)
	mesh_enabled = CheckBox.new()
	_localize(mesh_enabled, "Preview internal mesh (experimental)")
	advanced.add_child(mesh_enabled)
	mesh_enabled.toggled.connect(func(_value: bool) -> void:
		if _refreshing: return
		if is_instance_valid(joint_enabled): joint_enabled.disabled = not _value
		_invalidate_preview()
		_schedule_live()
	)
	_spin(advanced, "mesh_spacing", "Interior mesh spacing (px)", 5, 200, 1, 30)
	joint_enabled = CheckBox.new()
	joint_enabled.disabled = true
	_localize(joint_enabled, "Refine near skeleton joints (current pose)")
	advanced.add_child(joint_enabled)
	joint_enabled.toggled.connect(func(_value: bool) -> void:
		if _refreshing: return
		_invalidate_preview()
		_schedule_live()
	)
	_spin(advanced, "joint_radius", "Joint radius (px)", 5, 200, 1, 30)
	_spin(advanced, "max_influences", "Maximum bones per vertex", 1, 4, 1, 4)
	_spin(advanced, "influence_radius", "Bone influence radius (px)", 1, 2000, 1, 80)
	spin.influence_radius.tooltip_text = locale.text("Distance from each bone segment; vertices outside all radii use the nearest bone.")
	weight_bone_select = OptionButton.new()
	weight_bone_select.disabled = true
	weight_bone_select.tooltip_text = locale.text("Blue: zero weight; red: full weight.")
	weight_bone_select.item_selected.connect(_weight_bone_changed)
	_add_row(advanced, "Weight preview bone", weight_bone_select)
	_spin(advanced, "tolerance", "Simplification (px)", 0, 10, 0.1, 1.5)
	_spin(advanced, "error", "Deviation limit (px)", 0.25, 20, 0.25, 3)
	_spin(advanced, "count", "Target count (0 = spacing)", 0, 5000, 1, 0)
	_spin(advanced, "minimum", "Min spacing target (px)", 1, 30, 1, 5)
	_spin(advanced, "maximum", "Max edge length (px)", 5, 150, 1, 30)
	_spin(advanced, "sensitivity", "Curvature sensitivity", 0, 1, 0.05, 0.5)
	var details := Button.new()
	details.toggle_mode = true
	details.flat = true
	details.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_localize(details, "Details")
	details.set_meta("disclosure", true)
	details.text = "▸ " + locale.text("Details")
	advanced.add_child(details)
	stats = RichTextLabel.new()
	stats.fit_content = true
	stats.scroll_active = false
	stats.selection_enabled = true
	stats.visible = false
	advanced.add_child(stats)
	details.toggled.connect(func(on: bool) -> void:
		stats.visible = on
		details.text = ("▾ " if on else "▸ ") + locale.text("Details")
	)
	live_preview = CheckBox.new()
	live_preview.visible = false
	live_preview.button_pressed = true
	side.add_child(live_preview)
	live_preview.toggled.connect(_live_preview_changed)
	var summary_panel := PanelContainer.new()
	side.add_child(summary_panel)
	var summary_style := StyleBoxFlat.new()
	var panel_color := get_theme_color("base_color", "Editor")
	if panel_color.a == 0: panel_color = Color(0.23, 0.23, 0.23)
	summary_style.bg_color = panel_color.darkened(0.12)
	summary_style.set_corner_radius_all(4)
	summary_style.set_content_margin_all(4.0 * EditorInterface.get_editor_scale() if Engine.is_editor_hint() else 4.0)
	summary_panel.add_theme_stylebox_override("panel", summary_style)
	var summary_row := HBoxContainer.new()
	summary_panel.add_child(summary_row)
	status_icon = TextureRect.new()
	status_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	status_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_icon.visible = false
	summary_row.add_child(status_icon)
	summary = Label.new()
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_row.add_child(summary)
	safety_notice = Label.new()
	safety_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var hint_color := get_theme_color("font_color", "Label")
	if hint_color.a > 0: safety_notice.add_theme_color_override("font_color", hint_color * Color(1, 1, 1, 0.8))
	side.add_child(safety_notice)
	var generate := Button.new()
	_localize(generate, "Generate Preview")
	generate.pressed.connect(_generate)
	generate.visible = false
	generate.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	side.add_child(generate)
	buttons["generate"] = generate
	side.add_child(HSeparator.new())
	var bar := HBoxContainer.new()
	side.add_child(bar)
	var reset := Button.new()
	_localize(reset, "Reset Defaults")
	reset.pressed.connect(_reset)
	bar.add_child(reset)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(fill)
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
	_style_primary(apply)
	var create := Button.new()
	_localize(create, "Create New Polygon2D")
	create.disabled = true
	create.pressed.connect(func() -> void: _apply_contour("new"))
	buttons["create"] = create
	bar.add_child(create)
	file_dialog = FileDialog.new()
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	file_dialog.file_selected.connect(_write_export)
	add_child(file_dialog)
	_mode_changed(0)
	_update_info()

func _toolbar_icon(kind: String) -> Texture2D:
	var image := Image.new()
	var shapes := {
		"selection": '<rect x="3" y="3" width="12" height="12" stroke-dasharray="2 2"/>',
		"fit": '<path d="M2 6V2h4 M12 2h4v4 M2 12v4h4"/><circle cx="10" cy="10" r="3.5"/><path d="M12.6 12.6L16 16"/>',
		"minus": '<path d="M3 9h12"/>',
		"plus": '<path d="M3 9h12 M9 3v12"/>'
	}
	var scale := EditorInterface.get_editor_scale() if Engine.is_editor_hint() else 1.0
	image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 18 18"><g fill="none" stroke="#dddddd" stroke-width="1.7" stroke-linecap="round">' + shapes.get(kind, "") + '</g></svg>', scale)
	return ImageTexture.create_from_image(image)

func _tool_button(parent: Control, label: String, action: String, icon_name: String, fallback: String) -> Button:
	var button := Button.new()
	button.flat = true
	button.tooltip_text = locale.text(label)
	button.set_meta("icon_only", true)
	button.text = fallback
	parent.add_child(button)
	if not icon_name.is_empty() and button.has_theme_icon(icon_name, "EditorIcons"):
		button.icon = button.get_theme_icon(icon_name, "EditorIcons")
		button.text = ""
	localized_controls.append([button, label])
	button.pressed.connect(_view_action.bind(action))
	return button

func _texture_picker_changed(resource: Resource) -> void:
	if not _syncing_texture_picker: texture_requested.emit(resource)

func _sync_texture_picker() -> void:
	if not is_instance_valid(texture_picker): return
	var node: Node = node_ref.get_ref() if node_ref != null else null
	_syncing_texture_picker = true
	texture_picker.set("edited_resource", node.texture if node is Polygon2D else null)
	_syncing_texture_picker = false

func _set_status_icon(icon_name: String) -> void:
	if not is_instance_valid(status_icon): return
	status_icon.visible = not icon_name.is_empty() and status_icon.has_theme_icon(icon_name, "EditorIcons")
	if status_icon.visible: status_icon.texture = status_icon.get_theme_icon(icon_name, "EditorIcons")

func _display_menu_selected(id: int) -> void:
	if id < 0 or id >= DISPLAY_ITEMS.size(): return
	var popup := display_menu.get_popup()
	var enabled := not popup.is_item_checked(id)
	popup.set_item_checked(id, enabled)
	var property: String = DISPLAY_ITEMS[id][1]
	if property == "live_preview": live_preview.button_pressed = enabled
	else: _display_changed(enabled, property)

func _live_preview_changed(enabled: bool) -> void:
	if display_menu != null: display_menu.get_popup().set_item_checked(DISPLAY_ITEMS.size() - 1, enabled)
	if buttons.has("generate"): buttons.generate.visible = not enabled
	if enabled: _schedule_live()
	elif is_instance_valid(debounce): debounce.stop()

func _sync_zoom(zoom: float) -> void:
	if is_instance_valid(zoom_edit) and not zoom_edit.has_focus(): zoom_edit.text = "%.1f%%" % (zoom * 100.0)

func _zoom_submitted(text: String) -> void:
	var value := text.strip_edges().trim_suffix("%").strip_edges()
	if value.is_valid_float() and is_finite(value.to_float()) and value.to_float() > 0.0:
		viewport.zoom_centered(clampf(value.to_float() / 100.0, 0.02, 32.0) / viewport.mapper.zoom)
	zoom_edit.text = "%.1f%%" % (viewport.mapper.zoom * 100.0)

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
	for i in range(DISPLAY_ITEMS.size()): display_menu.get_popup().set_item_text(i, locale.text(DISPLAY_ITEMS[i][0]))
	for i in range(3):
		language_select.get_popup().set_item_text(i, locale.text(["Follow Editor", "Simplified Chinese", "English"][i]))
		language_select.get_popup().set_item_checked(i, i == index)
	zoom_edit.tooltip_text = locale.text("Zoom percentage")
	language_select.tooltip_text = locale.text("Language")
	ignore_small_components.tooltip_text = locale.text("Small regions may contain real artwork; they will not be protected from contour coverage.")
	weight_bone_select.tooltip_text = locale.text("Blue: zero weight; red: full weight.")
	spin.influence_radius.tooltip_text = locale.text("Distance from each bone segment; vertices outside all radii use the nearest bone.")
	for entry in localized_controls:
		if is_instance_valid(entry[0]):
			if entry[0].has_meta("disclosure"):
				entry[0].text = ("▾ " if entry[0].button_pressed else "▸ ") + locale.text(entry[1])
			elif not entry[0].has_meta("icon_only"): entry[0].set("text", locale.text(entry[1]))
			else:
				entry[0].tooltip_text = locale.text(entry[1])
				if entry[0].has_meta("localized_fallback"): entry[0].text = locale.text(entry[1])
			if entry[0].has_meta("localized_export"):
				for i in range(4): entry[0].get_popup().set_item_text(i, locale.text(["Contour JSON", "PackedVector2Array text", "Statistics JSON", "Preview PNG"][i]))
	for entry in localized_options:
		for i in range(entry[1].size()): entry[0].set_item_text(i, locale.text(entry[1][i]))
	_update_info()
	_refresh_components()

func _style_primary(button: Button) -> void:
	var accent := button.get_theme_color("accent_color", "Editor")
	if accent.a == 0.0: return
	for state in ["normal", "hover", "pressed"]:
		var original := button.get_theme_stylebox(state, "Button")
		if original is StyleBoxFlat:
			var style: StyleBoxFlat = original.duplicate()
			style.bg_color = accent.lightened(0.12) if state == "hover" else accent.darkened(0.14) if state == "pressed" else accent
			button.add_theme_stylebox_override(state, style)
	var foreground := Color.BLACK if accent.get_luminance() > 0.55 else Color.WHITE
	for name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: button.add_theme_color_override(name, foreground)

func _heading(parent: Control, text: String) -> void:
	var label := Label.new()
	_localize(label, text)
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
	if buttons.has("create"): buttons.create.disabled = true
	write_baseline = {}
	generated_request = {}
	if is_instance_valid(worker): worker.cancel()
	_source_id += 1
	_component_thumbnails.clear()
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
	_sync_texture_picker()
	viewport.texture = snapshot.get("texture") if snapshot.get("valid", false) else null
	viewport.texture_size = snapshot.get("texture_size", Vector2i.ZERO)
	viewport.original = snapshot.get("texture_contour", PackedVector2Array())
	viewport.reference = PackedVector2Array()
	viewport.simplified = PackedVector2Array()
	viewport.generated = PackedVector2Array()
	viewport.mesh_vertices = PackedVector2Array()
	viewport.mesh_faces = []
	viewport.mesh_joints = PackedVector2Array()
	viewport.mesh_weights = PackedFloat32Array()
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
	call_deferred("_fit_initial")

func _fit_initial() -> void:
	# Popup and split-container layout settle after the window becomes visible.
	await get_tree().process_frame
	await get_tree().process_frame
	if is_inside_tree() and visible and is_instance_valid(viewport): viewport.fit_texture()

func _update_info() -> void:
	if info == null: return
	_sync_texture_picker()
	var data: Dictionary = controller.snapshot
	if not data.get("valid", false):
		info.text = data.get("error", "Select exactly one Polygon2D in the editor.")
		if summary != null: summary.text = locale.text("Choose a texture to begin.") if node_ref != null else locale.text("Select one Polygon2D.")
		if safety_notice != null: safety_notice.text = ""
		title = "PolyVela"
		return
	var skin := _skin_notice(data.get("bone_count", 0), data.get("skeleton", ""))
	if safety_notice != null:
		safety_notice.text = locale.text("Generate a valid preview before applying.") if writes_enabled else locale.text("Preview-only development version; scene writing is not available.")
		if not skin.is_empty(): safety_notice.text += "  " + skin
	if buttons.has("apply"): buttons.apply.text = locale.text("Apply Contour")
	var texture_name: String = data.texture.resource_path.get_file()
	if texture_name.is_empty(): texture_name = data.texture.resource_name
	title = "PolyVela — %s · %s · %d %s" % [data.name, texture_name, data.polygon.size(), locale.text("vertices")]
	info.text = ""

func _skin_notice(bone_count: int, skeleton: String) -> String:
	if skeleton.is_empty() and bone_count > 0:
		return locale.text("Skeleton is detached. %d bone entries remain; their weights may not match the new vertices.") % bone_count
	if bone_count > 0 or not skeleton.is_empty():
		return locale.text("Skeleton is bound; applying will regenerate weights and can be undone.")
	return ""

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
			if not _component_thumbnails.has(c.id):
				_component_thumbnails[c.id] = _component_thumbnail(controller.snapshot.image, c)
			component_list.add_icon_item(_component_thumbnails[c.id], "%s %d — %d px" % [locale.text("Component"), c.id, c.pixel_count], c.id)
	_set_component_selection(controller.component_id)
	_refreshing = false
	components_changed.emit()
	viewport.queue_redraw()

func _component_thumbnail(source: Image, component: Dictionary) -> Texture2D:
	# Sample only this component's mask; other components inside its bounding
	# rectangle must never appear in the preview.
	const SIZE := 40
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	var bounds: Rect2i = component.bounds
	var mask: BitMap = component.mask
	var scale := minf(float(SIZE - 4) / bounds.size.x, float(SIZE - 4) / bounds.size.y)
	var width := maxi(1, roundi(bounds.size.x * scale))
	var height := maxi(1, roundi(bounds.size.y * scale))
	var offset := Vector2i((SIZE - width) / 2, (SIZE - height) / 2)
	var visible_pixels := 0
	for y in range(height):
		for x in range(width):
			var p := bounds.position + Vector2i(mini(bounds.size.x - 1, floori((x + 0.5) * bounds.size.x / width)), mini(bounds.size.y - 1, floori((y + 0.5) * bounds.size.y / height)))
			if mask.get_bitv(p):
				image.set_pixelv(offset + Vector2i(x, y), source.get_pixelv(p))
				visible_pixels += 1
	# Very thin components can fall between sampled pixels.
	if visible_pixels == 0 and not component.pixels.is_empty():
		var p: Vector2i = component.pixels[0]
		image.set_pixel(SIZE / 2, SIZE / 2, source.get_pixelv(p))
	return ImageTexture.create_from_image(image)

func _set_component_selection(id: int) -> void:
	for i in range(component_list.item_count):
		if component_list.get_item_id(i) == (2147483647 if id < 0 else id):
			component_list.select(i)
			break
	viewport.selected_id = id
	component_selected.emit(id)

func _component_changed(index: int) -> void:
	if _refreshing: return
	var id := component_list.get_item_id(index)
	controller.component_id = -1 if id == 2147483647 else id
	_invalidate_preview()
	_schedule_live()
	_clear_generated()
	viewport.selected_id = controller.component_id
	component_selected.emit(controller.component_id)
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
		_component_thumbnails.clear()
		controller.component_data = []
		viewport.components = []
		component_list.clear()
		components_changed.emit()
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
	_set_status_icon("")
	preview_event.emit("invalidated", {})
	if buttons.has("apply"): buttons.apply.disabled = true
	if buttons.has("create"): buttons.create.disabled = true

func _clear_generated() -> void:
	if buttons.has("apply"): buttons.apply.disabled = true
	if viewport == null: return
	# Packed arrays are shared by reference, including arrays in the worker's
	# reference cache. Replace the display arrays instead of clearing them.
	viewport.generated = PackedVector2Array()
	viewport.mesh_vertices = PackedVector2Array()
	viewport.mesh_faces = []
	viewport.mesh_joints = PackedVector2Array()
	viewport.mesh_weights = PackedFloat32Array()
	if is_instance_valid(weight_bone_select):
		weight_bone_select.clear()
		weight_bone_select.disabled = true
	viewport.reference = PackedVector2Array()
	viewport.simplified = PackedVector2Array()
	viewport.deviation_point = []
	viewport.queue_redraw()

func _view_action(action: String) -> void:
	match action:
		"match": _match_existing()
		"out": viewport.zoom_centered(1.0 / 1.15)
		"in": viewport.zoom_centered(1.15)
		"texture": viewport.fit_texture()
		"component": viewport.fit_component()
		"reset": viewport.reset_view()

func _reset() -> void:
	_refreshing = true
	ignore_small_components.button_pressed = false
	mesh_enabled.button_pressed = false
	joint_enabled.button_pressed = false
	joint_enabled.disabled = true
	spin.mesh_spacing.value = 30
	spin.joint_radius.value = 30
	spin.max_influences.value = 4
	spin.influence_radius.value = 80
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

func _mesh_and_skin_options(node: Polygon2D) -> Dictionary:
	var options := {}
	if mesh_enabled.button_pressed:
		options["mesh_enabled"] = true
		options["mesh_spacing"] = spin.mesh_spacing.value
	var refine := mesh_enabled.button_pressed and joint_enabled.button_pressed
	if not node.skeleton.is_empty() or refine:
		var snapshot := JointReader.read(node)
		if not snapshot.valid: return snapshot
		options["joint_snapshot"] = snapshot
		if refine:
			options["joints"] = snapshot.joints
			options["joint_radius"] = spin.joint_radius.value
		if not node.skeleton.is_empty():
			options["weights_enabled"] = true
			options["max_influences"] = int(spin.max_influences.value)
			options["influence_radius"] = spin.influence_radius.value
	return {"valid": true, "options": options}

func _generate() -> void:
	if node_ref == null or not is_instance_valid(node_ref.get_ref()):
		stats.text = locale.text("The selected node no longer exists. Select a Polygon2D again.")
		return
	if controller.component_id < 0:
		stats.text = locale.text("Select a component first.")
		return
	_invalidate_preview()
	var modes := ["auto", "preserve", "uniform", "adaptive"]
	var options := {"spacing": spin.spacing.value, "count": int(spin.count.value), "min_spacing": spin.minimum.value, "max_edge": spin.maximum.value, "sensitivity": spin.sensitivity.value, "max_error": spin.error.value, "tolerance": spin.tolerance.value, "threshold": controller.threshold, "min_foreign_area": controller.minimum_area if ignore_small_components.button_pressed else 1}
	var extra := _mesh_and_skin_options(node_ref.get_ref())
	if not extra.valid:
		var message := locale.text(extra.error)
		if summary != null: summary.text = message
		stats.text = message
		preview_event.emit("failed", {"errors": [message]})
		return
	options.merge(extra.options, true)
	var size: Vector2i = controller.snapshot.texture_size
	generated_request = options.duplicate(true)
	generated_request.merge({"generation": controller.generation, "component_id": controller.component_id, "padding": int(spin.padding.value), "mode": modes[mode_select.selected]}, true)
	var root: Node = edit_root.get_ref() if edit_root != null else null
	write_baseline = Snapshot.capture(root, node_ref.get_ref()) if is_instance_valid(root) else {}
	var request := {"generation": controller.generation, "source_id": _source_id, "width": size.x, "height": size.y, "mipmaps": _image_mipmaps, "format": _image_format, "bytes": _image_bytes, "component_id": controller.component_id, "node_id": node_ref.get_ref().get_instance_id(), "threshold": controller.threshold, "mode": modes[mode_select.selected], "padding": int(spin.padding.value), "options": options}
	stats.text = locale.text("Generating preview… Previous contour, if shown, is outdated.")
	if summary != null: summary.text = stats.text
	worker.submit(request)

func _preview_error_message(result: Dictionary) -> String:
	var errors: Array = result.get("errors", [])
	if errors.has("Padding touches another component."):
		var pixels: int = result.get("conflict_component_pixels", 0)
		if pixels > 0 and pixels < controller.minimum_area:
			return locale.text("Padding reaches a separate %d-pixel area. Reduce padding and generate again.") % pixels
		return locale.text("Padding touches another component. Reduce padding and generate the preview again.")
	var message := locale.text("Preview failed; open diagnostics.")
	if not errors.is_empty(): message += "\n" + "; ".join(errors)
	return message

func _preview_completed(token: int, result: Dictionary) -> void:
	if token != controller.generation or node_ref == null or not is_instance_valid(node_ref.get_ref()):
		return
	if result.get("kind", "") == "analysis":
		if result.valid:
			controller.component_data.assign(result.components)
			_refresh_components()
			stats.text = locale.text("Texture analyzed. Select a component.")
			if summary != null: summary.text = stats.text
			preview_event.emit("analysis", result)
		else:
			preview_event.emit("failed", result)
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
		preview_event.emit("match", result)
		viewport.queue_redraw()
		return
	controller.result = result
	if result.get("valid", false) and generated_request.has("joint_snapshot"):
		if JointReader.read(node_ref.get_ref()) != generated_request.joint_snapshot:
			controller.invalidate()
			if summary != null: summary.text = locale.text("Skeleton pose changed. Generate the preview again.")
			preview_event.emit("failed", {"errors": [locale.text("Skeleton pose changed. Generate the preview again.")]})
			return
	if not result.valid:
		_set_status_icon("StatusError")
		preview_event.emit("failed", result)
		var explanation := _preview_error_message(result)
		if summary != null: summary.text = explanation
		stats.text = explanation + "\n" + str(result.get("errors", result.get("fallback_reason", "Unknown error"))) + "\n" + str(result.get("candidates", []))
		return
	# Keep UI-owned arrays independent of the worker's cached geometry.
	viewport.generated = result.polygon.duplicate()
	viewport.mesh_vertices = result.get("mesh", {}).get("vertices", PackedVector2Array()).duplicate()
	if result.has("skin") and viewport.mesh_vertices.is_empty(): viewport.mesh_vertices = result.polygon.duplicate()
	viewport.mesh_faces = result.get("mesh", {}).get("polygons", []).duplicate(true)
	viewport.mesh_joints = result.get("mesh", {}).get("joints", PackedVector2Array()).duplicate()
	viewport.joint_radius = result.get("mesh", {}).get("joint_radius", 0.0)
	weight_bone_select.clear()
	var skin: Dictionary = result.get("skin", {})
	for path in skin.get("bone_ids", []): weight_bone_select.add_item(path)
	weight_bone_select.disabled = skin.is_empty()
	viewport.mesh_weights = skin.get("weights", [])[0].duplicate() if not skin.is_empty() else PackedFloat32Array()
	viewport.reference = result.reference.duplicate()
	viewport.simplified = result.simplified.duplicate()
	viewport.deviation_point = result.deviation.get("maximum_point", [])
	viewport.queue_redraw()
	_set_status_icon("StatusSuccess")
	if summary != null: summary.text = "%d → %d %s · %s" % [controller.snapshot.polygon.size(), result.polygon.size(), locale.text("vertices"), locale.text("Contour validation passed") if result.preview_status == "PREVIEW_VALID" else locale.text("Numeric uncertainty; writing unavailable.")]
	if ignore_small_components.button_pressed and summary != null:
		summary.text += "\n" + locale.text("Ignored: %d regions, %d pixels; %d pixels inside contour.") % [result.get("ignored_component_count", 0), result.get("ignored_pixel_count", 0), result.get("ignored_pixels_inside_contour", 0)]
	var source: Polygon2D = node_ref.get_ref()
	if is_instance_valid(source) and source.skeleton.is_empty() and source.get_bone_count() > 0 and summary != null:
		summary.text += "\n" + _skin_notice(source.get_bone_count(), str(source.skeleton))
	if result.has("mesh") and summary != null:
		summary.text += "\n" + locale.text("Mesh: %d interior vertices, %d triangles; minimum angle %.2f°.") % [result.mesh.internal_vertex_count, result.mesh.quality.triangle_count, result.mesh.quality.minimum_angle_degrees]
		if result.mesh.quality.minimum_angle_degrees < 5.0:
			summary.text += "\n" + locale.text("Warning: thin triangles may deform poorly.")
	if result.has("skin") and summary != null:
		summary.text += "\n" + locale.text("Experimental weights: %d bones. Test the deformation and edit weights as needed.") % result.skin.bone_ids.size()
		if result.skin.fallback_vertex_count > 0:
			summary.text += "\n" + locale.text("%d vertices outside the radius use their nearest bone.") % result.skin.fallback_vertex_count
	_refresh_write_state()
	preview_event.emit("preview", result)
	var v: Dictionary = result.validation
	var d: Dictionary = result.deviation
	stats.text = locale.text("%s — contour validation\nOriginal / generated vertices: %d / %d\nRequested / actual: %s / %s\nFallback: %s (%s)  |  Repairs: %d\nPerimeter / area: %.2f / %.2f\nMin / max / mean edge: %.2f / %.2f / %.2f px\nEdge CV: %.3f\nTarget coverage: %.4f%%  |  Uncovered: %d  |  Foreign: %d\nObserved deviation: %.4f px\nSampling bound: %.4f px  |  Geometric upper: %.4f px\nLimit: %.2f px  |  Sampling step: %.2f px\nEngineering margin: %.3f px (not a proof)\nTime: %.1f ms\n%s") % [result.preview_status, controller.snapshot.polygon.size(), v.vertex_count, result.requested_mode, result.actual_mode, result.fallback_used, result.fallback_reason, result.repair_iterations, v.perimeter, v.area, v.min_edge_length, v.max_edge_length, v.mean_edge_length, v.edge_length_coefficient_of_variation, v.coverage * 100.0, v.uncovered_pixel_count, v.foreign_pixel_count, d.maximum, d.maximum_error_bound, d.upper_bound, spin.error.value, d.sampling_spacing, result.engineering_margin, result.processing_time_ms, result.numeric_uncertainty]

func _weight_bone_changed(index: int) -> void:
	var skin: Dictionary = controller.result.get("skin", {})
	var weights: Array = skin.get("weights", [])
	viewport.mesh_weights = weights[index].duplicate() if index >= 0 and index < weights.size() else PackedFloat32Array()
	viewport.queue_redraw()

func _refresh_write_state() -> void:
	if not buttons.has("apply"): return
	buttons.apply.disabled = true
	buttons.create.disabled = true
	if not writes_enabled:
		if safety_notice != null: safety_notice.text = locale.text("Preview-only development version; scene writing is not available.")
		return
	var root: Node = edit_root.get_ref() if edit_root != null else null
	var node: Node = node_ref.get_ref() if node_ref != null else null
	if not is_instance_valid(root) or not is_instance_valid(node) or edit_undo == null:
		if safety_notice != null: safety_notice.text = locale.text("The selected node no longer exists. Select a Polygon2D again.")
		return
	buttons.apply.text = locale.text("Apply Contour")
	var eligibility := Compatibility.check(root, node, write_baseline, controller.result, generated_request, generated_request)
	buttons.apply.disabled = not eligibility.can_apply_to_existing
	buttons.create.disabled = not eligibility.can_create_new_polygon
	if safety_notice != null:
		if eligibility.can_apply_to_existing:
			safety_notice.text = _skin_notice(node.get_bone_count(), str(node.skeleton)) if node.get_bone_count() > 0 or not node.skeleton.is_empty() else locale.text("Ready to apply; changes can be undone.")
		else:
			safety_notice.text = locale.text("Cannot apply: ") + "; ".join(eligibility.get("blocking_errors", []))

func _apply_contour(explicit_intent: String = "") -> void:
	if not writes_enabled:
		if summary != null: summary.text = locale.text("Preview-only development version; scene writing is not available.")
		return
	var root: Node = edit_root.get_ref() if edit_root != null else null
	var node: Node = node_ref.get_ref() if node_ref != null else null
	if not is_instance_valid(root) or not is_instance_valid(node) or edit_undo == null:
		if summary != null: summary.text = locale.text("The selected node no longer exists. Select a Polygon2D again.")
		return
	var options := {"spacing": spin.spacing.value, "count": int(spin.count.value), "min_spacing": spin.minimum.value, "max_edge": spin.maximum.value, "sensitivity": spin.sensitivity.value, "max_error": spin.error.value, "tolerance": spin.tolerance.value, "threshold": controller.threshold, "min_foreign_area": controller.minimum_area if ignore_small_components.button_pressed else 1, "generation": controller.generation, "component_id": controller.component_id, "padding": int(spin.padding.value), "mode": ["auto", "preserve", "uniform", "adaptive"][mode_select.selected]}
	var extra := _mesh_and_skin_options(node)
	if not extra.valid:
		if summary != null: summary.text = locale.text(extra.error)
		return
	options.merge(extra.options, true)
	var intent := "new" if explicit_intent == "new" else "existing"
	var prepared := Writer.prepare(root, node, write_baseline, controller.result, generated_request, options, intent)
	if not prepared.get("valid", false):
		buttons.apply.disabled = true
		buttons.create.disabled = true
		summary.text = str(prepared.get("errors", []))
		return
	var outcome := Writer.create_new(edit_undo, root, node, prepared, options) if intent == "new" else Writer.apply_existing(edit_undo, root, node, prepared, options)
	if not outcome.get("valid", false):
		buttons.apply.disabled = true
		buttons.create.disabled = true
		summary.text = str(outcome.get("error", ""))
		return
	_invalidate_preview()
	_clear_generated()
	if intent == "existing":
		set_selection(node, Reader.read(node), scene_path)
		summary.text = locale.text("Contour applied. Use Undo to restore.")
	else:
		summary.text = (locale.text("Created skinned mesh: ") if options.get("weights_enabled", false) else locale.text("Created unskinned polygon: ")) + str(outcome.node.name) + ". " + locale.text("The original remains visible; the two nodes overlap.")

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
