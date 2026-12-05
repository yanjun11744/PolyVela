@tool
extends EditorPlugin
const Snapshot = preload("res://addons/polygon_workshop/adapters/polygon2d_snapshot.gd")
const Writer = preload("res://addons/polygon_workshop/adapters/polygon2d_writer.gd")
const Preview = preload("res://addons/polygon_workshop/editor/preview_controller.gd")
func _enter_tree() -> void:
	call_deferred("run")
func run() -> void:
	EditorInterface.open_scene_from_path("res://edit.tscn")
	for i in range(4): await get_tree().process_frame
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		write_report({"error": "scene did not open"})
		return
	var node: Polygon2D = root.get_node("Target")
	var image := Image.create(48, 48, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	image.fill_rect(Rect2i(10,10,20,20), Color.WHITE)
	node.texture = ImageTexture.create_from_image(image)
	node.polygon = PackedVector2Array([Vector2(8,8),Vector2(32,8),Vector2(32,32),Vector2(8,32)])
	var old_polygon := node.polygon.duplicate()
	var old_uv := node.uv.duplicate()
	var snap := Snapshot.capture(root,node)
	var p = Preview.new()
	p.set_snapshot({"valid": true, "image": image, "node_id": node.get_instance_id()})
	p.component_id = 0
	p.invalidate()
	var options := {"spacing": 8.0, "min_spacing": 5.0, "max_edge": 15.0, "max_error": 3.0, "tolerance": 1.5}
	var preview: Dictionary = p.generate("uniform",2,options,p.generation)
	var request := {"generation": p.generation, "component_id": 0, "padding": 2, "threshold": 0.08, "max_error": 3.0, "max_edge": 15.0, "spacing": 8.0, "min_spacing": 5.0, "tolerance": 1.5, "mode": "uniform"}
	var prepared := Writer.prepare(root,node,snap,preview,request,request,"existing")
	if not prepared.valid:
		write_report({"error": str(prepared)})
		return
	var manager := get_undo_redo()
	var changed := Writer.apply_existing(manager,root,node,prepared,request)
	var applied: bool = changed.valid and node.polygon == prepared.polygon and node.uv == prepared.uv
	var id := manager.get_object_history_id(root)
	var history := manager.get_history_undo_redo(id)
	var undone: bool = history.undo() and node.polygon == old_polygon and node.uv == old_uv
	var redone: bool = history.redo() and node.polygon == prepared.polygon and node.uv == prepared.uv
	history.undo()
	var next := Writer.prepare(root,node,snap,preview,request,request,"new")
	var create := Writer.create_new(manager,root,node,next,request) if next.valid else {"valid": false}
	var added: bool = create.valid and create.node.owner == root
	var removed := false
	var restored := false
	if create.valid:
		var created: Node = create.node
		removed = history.undo() and created.get_parent() == null
		restored = history.redo() and created.get_parent() == root and created.owner == root
	write_report({"applied": applied, "undone": undone, "redone": redone, "added": added, "removed": removed, "restored": restored, "history_id": id})
func write_report(data: Dictionary) -> void:
	var f := FileAccess.open("res://result.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	print("EDITOR UNDO RESULT ", JSON.stringify(data))
