@tool
extends EditorPlugin
const Reader = preload("adapters/polygon2d_reader.gd")
const Workshop = preload("editor/workshop_window.gd")
const Localization = preload("localization/localization_manager.gd")
var locale = Localization.new()
var dock: VBoxContainer
var selected_label: Label
var open_button: Button
var workshop: Window
var selection: EditorSelection
var texture_picker: EditorResourcePicker
var texture_row: HBoxContainer
var texture_separator: HSeparator
var quick_mode: OptionButton
var quick_mode_row: HBoxContainer
var quick_padding: SpinBox
var quick_spacing: SpinBox
var quick_component: OptionButton
var quick_component_row: HBoxContainer
var quick_padding_row: HBoxContainer
var quick_spacing_row: HBoxContainer
var quick_padding_label: Label
var quick_spacing_label: Label
var quick_row_labels := {}
var quick_generate: Button
var quick_apply: Button
var quick_create: Button
var quick_status: Label
var _quick_stage := ""
var _syncing_texture := false
var _selected_state := {}

func _enter_tree() -> void:
	dock = VBoxContainer.new()
	dock.name = "PolyVela"
	selected_label = Label.new()
	selected_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dock.add_child(selected_label)
	texture_separator = HSeparator.new()
	dock.add_child(texture_separator)
	texture_picker = EditorResourcePicker.new()
	texture_picker.base_type = "Texture2D"
	texture_picker.tooltip_text = locale.text("Choose texture")
	texture_picker.resource_changed.connect(_texture_changed)
	texture_row = _dock_row("Texture", texture_picker)
	quick_mode = OptionButton.new()
	quick_mode.fit_to_longest_item = false
	quick_mode.clip_text = true
	for name in ["Auto", "Preserve Shape", "Uniform", "Adaptive"]: quick_mode.add_item(locale.text(name))
	quick_mode.item_selected.connect(func(index: int) -> void:
		if workshop.is_node_ready():
			workshop.mode_select.select(index)
			workshop._mode_changed(index)
	)
	quick_mode_row = _dock_row("Mode", quick_mode)
	quick_padding = SpinBox.new()
	quick_padding.min_value = 0
	quick_padding.max_value = 20
	quick_padding.step = 1
	quick_padding.suffix = "px"
	quick_padding.value = 3
	quick_padding.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick_padding.tooltip_text = locale.text("Padding (px)")
	quick_padding.value_changed.connect(func(value: float) -> void:
		if workshop.is_node_ready(): workshop.spin.padding.value = value
	)
	quick_padding_row = HBoxContainer.new()
	quick_padding_label = Label.new()
	quick_padding_label.text = locale.text("Padding (px)")
	quick_padding_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick_padding_row.add_child(quick_padding_label)
	quick_padding_row.add_child(quick_padding)
	dock.add_child(quick_padding_row)
	quick_spacing = SpinBox.new()
	quick_spacing.min_value = 5
	quick_spacing.max_value = 100
	quick_spacing.step = 1
	quick_spacing.suffix = "px"
	quick_spacing.value = 15
	quick_spacing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick_spacing.value_changed.connect(func(value: float) -> void:
		if workshop.is_node_ready(): workshop.spin.spacing.value = value
	)
	quick_spacing_row = HBoxContainer.new()
	quick_spacing_label = Label.new()
	quick_spacing_label.text = locale.text("Target spacing (px)")
	quick_spacing_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick_spacing_row.add_child(quick_spacing_label)
	quick_spacing_row.add_child(quick_spacing)
	dock.add_child(quick_spacing_row)
	quick_component = OptionButton.new()
	quick_component.fit_to_longest_item = false
	quick_component.clip_text = true
	quick_component.item_selected.connect(_quick_component_selected)
	quick_component_row = _dock_row("Component ID", quick_component)
	open_button = Button.new()
	open_button.text = locale.text("Advanced Settings")
	open_button.pressed.connect(_open_workshop)
	dock.add_child(open_button)
	quick_generate = Button.new()
	quick_generate.text = locale.text("Generate Preview")
	quick_generate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick_generate.pressed.connect(_quick_generate)
	dock.add_child(quick_generate)
	quick_apply = Button.new()
	quick_apply.text = locale.text("Apply Contour")
	quick_apply.disabled = true
	quick_apply.pressed.connect(_quick_apply)
	dock.add_child(quick_apply)
	quick_create = Button.new()
	quick_create.text = locale.text("Create New Polygon2D")
	quick_create.disabled = true
	quick_create.pressed.connect(_quick_create)
	dock.add_child(quick_create)
	quick_status = Label.new()
	quick_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dock.add_child(quick_status)
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock)
	workshop = Workshop.new()
	workshop.visible = false
	workshop.language_changed.connect(_language_changed)
	workshop.texture_requested.connect(_texture_changed)
	workshop.preview_event.connect(_quick_event)
	workshop.components_changed.connect(_sync_components)
	workshop.component_selected.connect(_sync_component_selection)
	workshop.ready.connect(_bind_quick, CONNECT_ONE_SHOT)
	add_child(workshop)
	selection = EditorInterface.get_selection()
	selection.selection_changed.connect(_selection_changed)
	scene_changed.connect(_scene_changed)
	get_undo_redo().version_changed.connect(_history_changed)
	var state_timer := Timer.new()
	state_timer.wait_time = 0.3
	state_timer.autostart = true
	state_timer.timeout.connect(_check_selected_state)
	add_child(state_timer)
	_selection_changed()

func _dock_row(label: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	var title := Label.new()
	title.text = locale.text(label)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	dock.add_child(row)
	quick_row_labels[label] = title
	return row

func _exit_tree() -> void:
	if is_instance_valid(selection) and selection.selection_changed.is_connected(_selection_changed): selection.selection_changed.disconnect(_selection_changed)
	if scene_changed.is_connected(_scene_changed): scene_changed.disconnect(_scene_changed)
	if get_undo_redo().version_changed.is_connected(_history_changed): get_undo_redo().version_changed.disconnect(_history_changed)
	if is_instance_valid(workshop):
		workshop.controller.clear()
		workshop.queue_free()
	if is_instance_valid(dock):
		remove_control_from_docks(dock)
		dock.queue_free()

func _scene_changed(_root: Node) -> void:
	_selection_changed()

func _history_changed() -> void:
	# Defer until the complete undo/redo transaction has finished.
	call_deferred("_selection_changed")

func _selected_polygon() -> Polygon2D:
	if not is_instance_valid(selection): return null
	var nodes := selection.get_selected_nodes()
	return nodes[0] as Polygon2D if nodes.size() == 1 and nodes[0] is Polygon2D else null

func _node_state(node: Polygon2D) -> Dictionary:
	if not is_instance_valid(node): return {}
	var bones := []
	for i in range(node.get_bone_count()):
		bones.append([node.get_bone_path(i), node.get_bone_weights(i)])
	return {"id": node.get_instance_id(), "texture": node.texture, "polygon": node.polygon,
		"uv": node.uv, "skeleton": node.skeleton, "bones": bones,
		"offset": node.offset, "texture_offset": node.texture_offset,
		"texture_rotation": node.texture_rotation, "texture_scale": node.texture_scale,
		"internal_vertex_count": node.internal_vertex_count, "polygons": node.polygons.duplicate(true)}

func _check_selected_state() -> bool:
	if not is_instance_valid(selection) or not is_instance_valid(workshop): return false
	if _node_state(_selected_polygon()) == _selected_state: return false
	_selection_changed()
	return true

func _selection_changed() -> void:
	if not is_instance_valid(selection): return
	_quick_stage = ""
	var node := _selected_polygon()
	_selected_state = _node_state(node)
	var snapshot := Reader.read(node) if is_instance_valid(node) else {"valid": false, "error": "Select one Polygon2D."}
	if is_instance_valid(node):
		var skin_state := "Detached skeleton; bone data remains" if node.skeleton.is_empty() and node.get_bone_count() > 0 else "Skinned" if node.get_bone_count() > 0 or not node.skeleton.is_empty() else "Unskinned"
		selected_label.text = "%s\n%d %s · %s" % [node.name, node.polygon.size(), locale.text("vertices"), locale.text(skin_state)]
	else:
		selected_label.text = locale.text("Select one Polygon2D.")
	_syncing_texture = true
	texture_picker.edited_resource = node.texture if is_instance_valid(node) else null
	_syncing_texture = false
	texture_row.visible = is_instance_valid(node)
	texture_separator.visible = is_instance_valid(node)
	open_button.visible = is_instance_valid(node)
	open_button.disabled = not is_instance_valid(node)
	quick_mode_row.visible = snapshot.get("valid", false)
	quick_padding_row.visible = snapshot.get("valid", false)
	quick_spacing_row.visible = snapshot.get("valid", false)
	quick_component_row.visible = snapshot.get("valid", false)
	quick_generate.visible = snapshot.get("valid", false)
	quick_apply.visible = snapshot.get("valid", false)
	quick_create.visible = snapshot.get("valid", false)
	quick_apply.disabled = true
	quick_create.disabled = true
	quick_status.text = locale.text("Choose a texture to begin.") if is_instance_valid(node) and not snapshot.get("valid", false) else ""
	var root := EditorInterface.get_edited_scene_root()
	var path := root.scene_file_path if is_instance_valid(root) else ""
	if is_instance_valid(root) and is_instance_valid(node) and (node == root or root.is_ancestor_of(node)):
		snapshot["path"] = str(root.get_path_to(node))
	workshop.configure_write(root, get_undo_redo())
	workshop.set_selection(node, snapshot, path)
	_sync_components()
	if snapshot.get("valid", false) and is_instance_valid(node) and not workshop.visible:
		call_deferred("_analyze_for_selection", node.get_instance_id(), workshop._source_id)
	if workshop.buttons.has("apply"):
		quick_apply.text = workshop.buttons.apply.text

func _analyze_for_selection(node_id: int, source_id: int) -> void:
	var node := _selected_polygon()
	if not is_instance_valid(node) or node.get_instance_id() != node_id or workshop._source_id != source_id or workshop.visible or not workshop.is_node_ready() or not workshop.controller.component_data.is_empty() or not _quick_stage.is_empty(): return
	workshop._start_analysis()

func _sync_components() -> void:
	if not is_instance_valid(quick_component): return
	quick_component.clear()
	if is_instance_valid(workshop) and workshop.is_node_ready():
		for i in range(workshop.component_list.item_count):
			quick_component.add_icon_item(workshop.component_list.get_item_icon(i), workshop.component_list.get_item_text(i), workshop.component_list.get_item_id(i))
	if quick_component.item_count == 0: quick_component.add_item(locale.text("None"), 2147483647)
	_sync_component_selection(workshop.controller.component_id if is_instance_valid(workshop) else -1)

func _sync_component_selection(id: int) -> void:
	if not is_instance_valid(quick_component): return
	var target := id if id >= 0 else 2147483647
	for i in range(quick_component.item_count):
		if quick_component.get_item_id(i) == target:
			quick_component.select(i)
			return

func _quick_component_selected(index: int) -> void:
	if _check_selected_state() or not is_instance_valid(workshop) or not workshop.is_node_ready(): return
	var id := quick_component.get_item_id(index)
	for i in range(workshop.component_list.item_count):
		if workshop.component_list.get_item_id(i) == id:
			workshop.component_list.select(i)
			workshop._component_changed(i)
			if id != 2147483647:
				_quick_stage = ""
				quick_status.text = locale.text("Component selected. Generate a preview to apply.")
			else:
				quick_status.text = locale.text("Select a component first.")
			return

func _texture_changed(resource: Resource) -> void:
	if _syncing_texture: return
	var node := _selected_polygon()
	var root := EditorInterface.get_edited_scene_root()
	if not is_instance_valid(node) or not is_instance_valid(root) or (node != root and node.owner != root):
		_selection_changed()
		return
	if resource != null and not resource is Texture2D:
		_selection_changed()
		return
	if node.texture == resource: return
	var undo := get_undo_redo()
	undo.create_action(locale.text("Set Polygon2D Texture"), UndoRedo.MERGE_DISABLE, root)
	undo.add_do_property(node, "texture", resource)
	undo.add_undo_property(node, "texture", node.texture)
	undo.commit_action()
	_selection_changed()

func _open_workshop() -> void:
	_check_selected_state()
	workshop.popup_centered_ratio(0.85)
	workshop.call_deferred("activate_preview")

func _quick_generate() -> void:
	_check_selected_state()
	if not workshop.controller.snapshot.get("valid", false): return
	quick_apply.disabled = true
	quick_create.disabled = true
	if workshop.controller.component_data.is_empty():
		_quick_stage = "analysis"
		quick_status.text = locale.text("Analyzing texture in background…")
		workshop._start_analysis()
	elif workshop.controller.component_id >= 0:
		_quick_stage = "generate"
		quick_status.text = locale.text("Generating preview… Previous contour, if shown, is outdated.")
		workshop._generate()
	elif workshop.controller.snapshot.get("texture_contour", PackedVector2Array()).size() >= 3:
		_quick_stage = "match"
		workshop._match_existing()
	else:
		_quick_stage = "select"
		quick_status.text = locale.text("Select a component first.")

func _quick_event(kind: String, result: Dictionary) -> void:
	if not is_instance_valid(quick_apply): return
	if kind == "invalidated":
		quick_apply.disabled = true
		quick_create.disabled = true
		return
	if kind == "analysis":
		if _quick_stage == "analysis":
			_quick_stage = ""
			_quick_generate()
	elif kind == "match":
		if _quick_stage == "match":
			if result.get("valid", false):
				_quick_stage = "generate"
				workshop._generate()
			else:
				_quick_stage = "select"
				quick_status.text = locale.text("Select a component first.")
	elif kind == "preview":
		_quick_stage = ""
		quick_apply.disabled = workshop.buttons.apply.disabled
		quick_create.disabled = workshop.buttons.create.disabled
		quick_apply.text = workshop.buttons.apply.text
		quick_status.text = workshop.summary.text if not quick_apply.disabled else workshop.safety_notice.text
	elif kind == "failed":
		_quick_stage = ""
		quick_apply.disabled = true
		quick_create.disabled = true
		quick_status.text = workshop._preview_error_message(result)

func _quick_apply() -> void:
	if _check_selected_state(): return
	if quick_apply.disabled: return
	workshop._apply_contour()
	var message: String = workshop.summary.text
	_selection_changed()
	quick_status.text = message

func _quick_create() -> void:
	if _check_selected_state(): return
	if quick_create.disabled: return
	workshop._apply_contour("new")
	var message: String = workshop.summary.text
	_selection_changed()
	quick_status.text = message

func _language_changed(choice: String) -> void:
	locale.choice = choice
	for key in quick_row_labels: quick_row_labels[key].text = locale.text(key)
	open_button.text = locale.text("Advanced Settings")
	quick_generate.text = locale.text("Generate Preview")
	quick_create.text = locale.text("Create New Polygon2D")
	quick_padding.tooltip_text = locale.text("Padding (px)")
	quick_padding_label.text = locale.text("Padding (px)")
	quick_spacing_label.text = locale.text("Target spacing (px)")
	texture_picker.tooltip_text = locale.text("Choose texture")
	for i in range(4): quick_mode.set_item_text(i, locale.text(["Auto", "Preserve Shape", "Uniform", "Adaptive"][i]))
	_sync_components()
	if workshop.buttons.has("apply"): quick_apply.text = workshop.buttons.apply.text

func _bind_quick() -> void:
	workshop._style_primary(quick_apply)
	quick_padding.set_value_no_signal(workshop.spin.padding.value)
	quick_spacing.set_value_no_signal(workshop.spin.spacing.value)
	quick_mode.select(workshop.mode_select.selected)
	workshop.spin.padding.value_changed.connect(func(value: float) -> void: quick_padding.set_value_no_signal(value))
	workshop.spin.spacing.value_changed.connect(func(value: float) -> void: quick_spacing.set_value_no_signal(value))
	workshop.mode_select.item_selected.connect(func(index: int) -> void: quick_mode.select(index))
