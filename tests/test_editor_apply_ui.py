"""Exercise the window Apply button with EditorUndoRedoManager in a disposable editor project."""
import json
import os
import shutil
import subprocess
from pathlib import Path
project = Path(__file__).resolve().parent.parent
root = project / 'tests/output/editor_apply_project'
if root.exists(): shutil.rmtree(root)
(root / 'addons').mkdir(parents=True)
(root / 'assets').mkdir()
shutil.copytree(project / 'addons/polyvela', root / 'addons/polyvela', ignore=shutil.ignore_patterns('*.uid', '*.import'))
shutil.copyfile(project / 'tests/fixtures/gBot_pieces.png', root / 'assets/gBot_pieces.png')
plugin = root / 'addons/apply_test'
plugin.mkdir()
(plugin / 'plugin.cfg').write_text('[plugin]\nname="Apply Test"\ndescription="Isolated application test"\nauthor="Test"\nversion="1"\nscript="plugin.gd"\n')
(root / 'project.godot').write_text('config_version=5\n[application]\nconfig/name="PolyVela Apply Test"\n[editor_plugins]\nenabled=PackedStringArray("res://addons/apply_test/plugin.cfg")\n')
(root / 'edit.tscn').write_text('''[gd_scene load_steps=2 format=3]
[ext_resource type="Texture2D" path="res://assets/gBot_pieces.png" id="1"]
[node name="Root" type="Node2D"]
[node name="Target" type="Polygon2D" parent="."]
texture = ExtResource("1")
polygon = PackedVector2Array(87.143,-12.8573, 9.4287,3.1427, 13.4287,357.9998, 135.143,378.5712, 155.7144,296.2855, 164.2858,-5.4287)
uv = PackedVector2Array(87.143,-12.8573, 9.4287,3.1427, 13.4287,357.9998, 135.143,378.5712, 155.7144,296.2855, 164.2858,-5.4287)
''')
(plugin / 'plugin.gd').write_text('''@tool
extends EditorPlugin
const WindowScript = preload("res://addons/polyvela/editor/workshop_window.gd")
const Reader = preload("res://addons/polyvela/adapters/polygon2d_reader.gd")
func _enter_tree() -> void: call_deferred("run")
func run() -> void:
 EditorInterface.open_scene_from_path("res://edit.tscn")
 for i in range(6): await get_tree().process_frame
 var root := EditorInterface.get_edited_scene_root()
 if root == null:
  save_result({"error":"scene did not open"})
  return
 var node: Polygon2D = root.get_node("Target")
 var old_poly := node.polygon.duplicate()
 var old_uv := node.uv.duplicate()
 var window = WindowScript.new()
 add_child(window)
 await get_tree().process_frame
 window.configure_write(root, get_undo_redo())
 window.set_selection(node, Reader.read(node), root.scene_file_path)
 window.controller.component_id = 0
 window._generate()
 var deadline := Time.get_ticks_msec() + 30000
 while window.controller.result.is_empty() and Time.get_ticks_msec() < deadline:
  await get_tree().process_frame
 var valid: bool = window.controller.result.get("valid", false)
 var enabled: bool = not window.buttons.apply.disabled
 var generated: PackedVector2Array = window.controller.result.get("polygon", PackedVector2Array()).duplicate()
 if enabled: window.buttons.apply.pressed.emit()
 var applied: bool = not generated.is_empty() and node.polygon == generated and node.uv == generated
 var id := get_undo_redo().get_object_history_id(node)
 var history := get_undo_redo().get_history_undo_redo(id)
 var undone: bool = history != null and history.undo() and node.polygon == old_poly and node.uv == old_uv
 var redone: bool = history != null and history.redo() and node.polygon == generated and node.uv == generated
 save_result({"preview":valid,"enabled":enabled,"applied":applied,"undo":undone,"redo":redone,"history":id,"notice":window.safety_notice.text,"summary":window.summary.text})
 window.queue_free()
func save_result(data: Dictionary) -> void:
 var file := FileAccess.open("res://result.json",FileAccess.WRITE)
 file.store_string(JSON.stringify(data))
 print("EDITOR APPLY RESULT ",JSON.stringify(data))
 get_tree().quit()
''')
godot = os.environ.get('GODOT') or shutil.which('godot') or '/Applications/Godot.app/Contents/MacOS/Godot'
settings = root / 'project.godot'
configured = settings.read_text()
settings.write_text(configured.replace('enabled=PackedStringArray(\"res://addons/apply_test/plugin.cfg\")', 'enabled=PackedStringArray()'))
import_run = subprocess.run([godot, '--headless', '--editor', '--path', str(root), '--quit'], capture_output=True, text=True, timeout=60)
if import_run.returncode != 0:
    raise SystemExit(import_run.stderr)
settings.write_text(configured)
editor_args = [godot, '--editor', '--path', str(root), '--quit-after', '5000']
if os.environ.get('POLYVELA_GUI') != '1': editor_args.insert(1, '--headless')
run = subprocess.run(editor_args, capture_output=True, text=True, timeout=60)
result = json.loads((root / 'result.json').read_text()) if (root / 'result.json').exists() else {}
valid = run.returncode == 0 and all(result.get(k, False) for k in ['preview','enabled','applied','undo','redo']) and 'SCRIPT ERROR' not in run.stderr and 'ERROR:' not in run.stderr
(project / 'tests/output/editor_apply_report.json').write_text(json.dumps({'result':result,'valid':valid,'stderr':run.stderr,'exit_code':run.returncode},indent=2))
print('Editor apply UI:', result)
print(run.stderr)
raise SystemExit(0 if valid else 1)
