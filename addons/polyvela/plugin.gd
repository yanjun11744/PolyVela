@tool
extends EditorPlugin
const Reader = preload("adapters/polygon2d_reader.gd")
const Workshop = preload("editor/workshop_window.gd")
const Localization = preload("localization/localization_manager.gd")
var locale = Localization.new()
var heading: Label
var dock: VBoxContainer
var selected_label: Label
var open_button: Button
var workshop: Window
var selection: EditorSelection
var quick_mode: OptionButton
var quick_padding: SpinBox

func _enter_tree() -> void:
	dock = VBoxContainer.new()
	dock.name = "PolyVela"
	heading = Label.new()
	heading.text = "PolyVela"
	dock.add_child(heading)
	selected_label = Label.new()
	selected_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dock.add_child(selected_label)
	open_button = Button.new()
	open_button.text = locale.text("Open Workshop")
	open_button.pressed.connect(_open_workshop)
	dock.add_child(open_button)
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock)
	workshop = Workshop.new()
	workshop.visible = false
	workshop.language_changed.connect(_language_changed)
	workshop.ready.connect(_bind_quick, CONNECT_ONE_SHOT)
	add_child(workshop)
	quick_mode = OptionButton.new()
	for name in ["Auto", "Preserve Shape", "Uniform", "Adaptive"]: quick_mode.add_item(locale.text(name))
	quick_mode.item_selected.connect(func(index: int) -> void:
		if workshop.is_node_ready():
			workshop.mode_select.select(index)
			workshop._mode_changed(index)
	)
	dock.add_child(quick_mode)
	quick_padding = SpinBox.new()
	quick_padding.min_value = 0
	quick_padding.max_value = 20
	quick_padding.step = 1
	quick_padding.suffix = "px"
	quick_padding.value = 3
	quick_padding.tooltip_text = locale.text("Padding (px)")
	quick_padding.value_changed.connect(func(value: float) -> void:
		if workshop.is_node_ready(): workshop.spin.padding.value = value
	)
	dock.add_child(quick_padding)
	selection = EditorInterface.get_selection()
	selection.selection_changed.connect(_selection_changed)
	scene_changed.connect(_scene_changed)
	_selection_changed()

func _exit_tree() -> void:
	if is_instance_valid(selection) and selection.selection_changed.is_connected(_selection_changed): selection.selection_changed.disconnect(_selection_changed)
	if scene_changed.is_connected(_scene_changed): scene_changed.disconnect(_scene_changed)
	if is_instance_valid(workshop):
		workshop.controller.clear()
		workshop.queue_free()
	if is_instance_valid(dock):
		remove_control_from_docks(dock)
		dock.queue_free()

func _scene_changed(_root: Node) -> void:
	_selection_changed()

func _selection_changed() -> void:
	if not is_instance_valid(selection): return
	var nodes := selection.get_selected_nodes()
	var node: Node = nodes[0] if nodes.size() == 1 else null
	var snapshot := {}
	if nodes.is_empty(): snapshot = {"valid": false, "error": "Select one Polygon2D."}
	elif nodes.size() != 1: snapshot = {"valid": false, "error": "Multiple nodes selected. Select exactly one Polygon2D."}
	else: snapshot = Reader.read(node)
	if snapshot.get("valid", false):
		selected_label.text = "%s\n%d %s · %s" % [snapshot.name, snapshot.polygon.size(), locale.text("vertices"), locale.text("Skinned" if snapshot.has_weights else "Unskinned")]
	else:
		selected_label.text = locale.text("Select one Polygon2D.")
	quick_mode.visible = snapshot.get("valid", false)
	quick_padding.visible = snapshot.get("valid", false)
	open_button.visible = snapshot.get("valid", false)
	open_button.disabled = not snapshot.get("valid", false)
	var root := EditorInterface.get_edited_scene_root()
	var path := root.scene_file_path if is_instance_valid(root) else ""
	if is_instance_valid(root) and is_instance_valid(node) and (node == root or root.is_ancestor_of(node)):
		snapshot["path"] = str(root.get_path_to(node))
	workshop.configure_write(root, get_undo_redo())
	workshop.set_selection(node, snapshot, path)

func _open_workshop() -> void:
	workshop.popup_centered_ratio(0.85)
	workshop.call_deferred("activate_preview")

func _language_changed(choice: String) -> void:
	locale.choice = choice
	heading.text = "PolyVela"
	open_button.text = locale.text("Open Workshop")
	quick_padding.tooltip_text = locale.text("Padding (px)")
	for i in range(4): quick_mode.set_item_text(i, locale.text(["Auto", "Preserve Shape", "Uniform", "Adaptive"][i]))
	var data: Dictionary = workshop.controller.snapshot
	if data.get("valid", false):
		selected_label.text = "%s\n%d %s · %s" % [data.name, data.polygon.size(), locale.text("vertices"), locale.text("Skinned" if data.has_weights else "Unskinned")]
	else:
		selected_label.text = locale.text("Select one Polygon2D.")

func _bind_quick() -> void:
	quick_padding.set_value_no_signal(workshop.spin.padding.value)
	quick_mode.select(workshop.mode_select.selected)
	workshop.spin.padding.value_changed.connect(func(value: float) -> void: quick_padding.set_value_no_signal(value))
	workshop.mode_select.item_selected.connect(func(index: int) -> void: quick_mode.select(index))
