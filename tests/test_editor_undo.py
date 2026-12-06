"""Exercise the real EditorUndoRedoManager in an isolated temporary project."""
import json, shutil, subprocess
from pathlib import Path
import os
import shutil
project = Path(__file__).resolve().parent.parent
godot = os.environ.get('GODOT') or shutil.which('godot') or '/Applications/Godot.app/Contents/MacOS/Godot'
root = project / 'tests/output/editor_undo_project'
if root.exists(): shutil.rmtree(root)
(root/'addons').mkdir(parents=True)
shutil.copytree(project/'addons/polyvela', root/'addons/polyvela', ignore=shutil.ignore_patterns('*.uid','*.import'))
test = root/'addons/undo_test'
test.mkdir()
(test/'plugin.cfg').write_text('[plugin]\nname="Undo Test"\ndescription="Temporary editor transaction test"\nauthor="Test"\nversion="1"\nscript="plugin.gd"\n')
(root/'project.godot').write_text('config_version=5\n[application]\nconfig/name="Isolated Editor Undo Test"\n[editor_plugins]\nenabled=PackedStringArray("res://addons/undo_test/plugin.cfg")\n')
(root/'edit.tscn').write_text('[gd_scene format=3]\n\n[node name="Root" type="Node2D"]\n\n[node name="Target" type="Polygon2D" parent="."]\n')
(test/'plugin.gd').write_text('''@tool
extends EditorPlugin
const Snapshot = preload("res://addons/polyvela/adapters/polygon2d_snapshot.gd")
const Writer = preload("res://addons/polyvela/adapters/polygon2d_writer.gd")
const Preview = preload("res://addons/polyvela/editor/preview_controller.gd")
const JointReader = preload("res://addons/polyvela/adapters/skeleton_joint_reader.gd")
const SkinWeights = preload("res://addons/polyvela/core/skin_weights.gd")
func _enter_tree() -> void:
\tcall_deferred("run")
func run() -> void:
\tEditorInterface.open_scene_from_path("res://edit.tscn")
\tfor i in range(4): await get_tree().process_frame
\tvar root := EditorInterface.get_edited_scene_root()
\tif root == null:
\t\twrite_report({"error": "scene did not open"})
\t\treturn
\tvar node: Polygon2D = root.get_node("Target")
\tvar image := Image.create(48, 48, false, Image.FORMAT_RGBA8)
\timage.fill(Color.TRANSPARENT)
\timage.fill_rect(Rect2i(10,10,20,20), Color.WHITE)
\tnode.texture = ImageTexture.create_from_image(image)
\tnode.polygon = PackedVector2Array([Vector2(8,8),Vector2(32,8),Vector2(32,32),Vector2(8,32)])
\tvar old_polygon := node.polygon.duplicate()
\tvar old_uv := node.uv.duplicate()
\tvar snap := Snapshot.capture(root,node)
\tvar p = Preview.new()
\tp.set_snapshot({"valid": true, "image": image, "node_id": node.get_instance_id()})
\tp.component_id = 0
\tp.invalidate()
\tvar options := {"spacing": 8.0, "min_spacing": 5.0, "max_edge": 15.0, "max_error": 3.0, "tolerance": 1.5}
\tvar preview: Dictionary = p.generate("uniform",2,options,p.generation)
\tvar request := {"generation": p.generation, "component_id": 0, "padding": 2, "threshold": 0.08, "max_error": 3.0, "max_edge": 15.0, "spacing": 8.0, "min_spacing": 5.0, "tolerance": 1.5, "mode": "uniform"}
\tvar prepared := Writer.prepare(root,node,snap,preview,request,request,"existing")
\tif not prepared.valid:
\t\twrite_report({"error": str(prepared)})
\t\treturn
\tvar manager := get_undo_redo()
\tvar changed := Writer.apply_existing(manager,root,node,prepared,request)
\tvar applied: bool = changed.valid and node.polygon == prepared.polygon and node.uv == prepared.uv
\tvar id := manager.get_object_history_id(root)
\tvar history := manager.get_history_undo_redo(id)
\tvar undone: bool = history.undo() and node.polygon == old_polygon and node.uv == old_uv
\tvar redone: bool = history.redo() and node.polygon == prepared.polygon and node.uv == prepared.uv
\thistory.undo()
\tvar next := Writer.prepare(root,node,snap,preview,request,request,"new")
\tvar create := Writer.create_new(manager,root,node,next,request) if next.valid else {"valid": false}
\tvar added: bool = create.valid and create.node.owner == root
\tvar removed := false
\tvar restored := false
\tif create.valid:
\t\tvar created: Node = create.node
\t\tremoved = history.undo() and created.get_parent() == null
\t\trestored = history.redo() and created.get_parent() == root and created.owner == root
\tif restored: history.undo()
\tvar skeleton := Skeleton2D.new()
\tskeleton.name = "Skeleton"
\troot.add_child(skeleton)
\tskeleton.owner = root
\tvar bone := Bone2D.new()
\tbone.name = "Bone"
\tbone.set_autocalculate_length_and_angle(false)
\tbone.rest = Transform2D.IDENTITY
\tbone.set_length(20)
\tskeleton.add_child(bone)
\tbone.owner = root
\tawait get_tree().process_frame
\tnode.skeleton = NodePath("../Skeleton")
\tvar weights := PackedFloat32Array([0.2, 0.4, 0.6, 0.8])
\tnode.add_bone(NodePath("Bone"), weights)
\tvar joints := JointReader.read(node)
\tvar skin_request := request.duplicate(true)
\tskin_request["joint_snapshot"] = joints
\tskin_request["weights_enabled"] = true
\tskin_request["max_influences"] = 4
\tvar skin_preview := preview.duplicate(true)
\tskin_preview["skin"] = SkinWeights.generate(preview.polygon, joints.segments, 4)
\tvar skin_snap := Snapshot.capture(root, node)
\tvar skin_prepared := Writer.prepare(root, node, skin_snap, skin_preview, skin_request, skin_request, "existing")
\tvar skin_result := Writer.apply_existing(manager, root, node, skin_prepared, skin_request) if skin_prepared.valid else {"valid":false}
\tvar skin_applied: bool = skin_result.valid and node.get_bone_count() == 1 and node.skeleton == NodePath("../Skeleton") and node.polygon == skin_prepared.polygon and node.get_bone_weights(0).size() == node.polygon.size()
\tvar skin_undone: bool = history.undo() and node.polygon == old_polygon and node.uv == old_uv and node.skeleton == NodePath("../Skeleton") and node.get_bone_count() == 1 and node.get_bone_path(0) == NodePath("Bone") and node.get_bone_weights(0) == weights
\tvar skin_redone: bool = history.redo() and node.skeleton == NodePath("../Skeleton") and node.polygon == skin_prepared.polygon and node.get_bone_weights(0).size() == node.polygon.size()
\twrite_report({"applied": applied, "undone": undone, "redone": redone, "added": added, "removed": removed, "restored": restored, "skin_applied":skin_applied, "skin_undone":skin_undone, "skin_redone":skin_redone, "history_id": id})
func write_report(data: Dictionary) -> void:
\tvar f := FileAccess.open("res://result.json",FileAccess.WRITE)
\tf.store_string(JSON.stringify(data))
\tprint("EDITOR UNDO RESULT ", JSON.stringify(data))
''')
run = subprocess.run([godot,'--headless','--editor','--path',str(root),'--quit-after','180'], capture_output=True,text=True)
result = json.loads((root/'result.json').read_text()) if (root/'result.json').exists() else {}
valid = run.returncode == 0 and all(result.get(k, False) for k in ['applied','undone','redone','added','removed','restored','skin_applied','skin_undone','skin_redone']) and 'SCRIPT ERROR' not in run.stderr and 'ERROR:' not in run.stderr
(project/'tests/output/editor_undo_report.json').write_text(json.dumps({'result':result,'valid':valid,'stderr':run.stderr,'exit_code':run.returncode},indent=2))
print('EditorUndoRedoManager:',result)
print(run.stderr)
raise SystemExit(0 if valid else 1)
