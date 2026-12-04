@tool
extends EditorPlugin
const Reader = preload("adapters/polygon2d_reader.gd")
const Workshop = preload("editor/workshop_window.gd")
var dock: VBoxContainer
var selected_label: Label
var open_button: Button
var workshop: Window
var selection: EditorSelection

func _enter_tree() -> void:
	dock = VBoxContainer.new()
	dock.name = "Polygon Workshop"
	var heading := Label.new()
	heading.text = "Polygon Workshop"
	dock.add_child(heading)
	selected_label = Label.new()
	selected_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dock.add_child(selected_label)
	open_button = Button.new()
	open_button.text = "Open Workshop"
	open_button.pressed.connect(_open_workshop)
	dock.add_child(open_button)
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock)
	workshop = Workshop.new()
	workshop.visible = false
	add_child(workshop)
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
		selected_label.text = "%s\nTexture: %s\nVertices: %d\nBones: %d%s" % [snapshot.name, snapshot.texture_size, snapshot.polygon.size(), snapshot.bone_count, " (weights present)" if snapshot.has_weights else ""]
	else:
		selected_label.text = snapshot.get("error", "Select one Polygon2D.")
	open_button.disabled = not snapshot.get("valid", false)
	var root := EditorInterface.get_edited_scene_root()
	var path := root.scene_file_path if is_instance_valid(root) else ""
	if is_instance_valid(root) and is_instance_valid(node) and (node == root or root.is_ancestor_of(node)):
		snapshot["path"] = str(root.get_path_to(node))
	workshop.set_selection(node, snapshot, path)

func _open_workshop() -> void:
	workshop.popup_centered_ratio(0.85)
	workshop.call_deferred("activate_preview")
