"""Copy only the plugin to a disposable project and toggle it twice."""
import json
import shutil
import subprocess
from pathlib import Path
import os
import shutil
project = Path(__file__).resolve().parent.parent
godot = os.environ.get('GODOT') or shutil.which('godot') or '/Applications/Godot.app/Contents/MacOS/Godot'
root = project / 'tests/output/portability'
if root.exists():
    shutil.rmtree(root)
(root / 'addons').mkdir(parents=True)
shutil.copytree(project / 'addons/polyvela', root / 'addons/polyvela', ignore=shutil.ignore_patterns('*.uid', '*.import'))
plugin = root / 'addons/toggle_test'
plugin.mkdir()
(plugin / 'plugin.cfg').write_text('[plugin]\nname="Toggle Test"\ndescription="Temporary lifecycle test"\nauthor="Test"\nversion="1"\nscript="plugin.gd"\n')
(plugin / 'plugin.gd').write_text('''@tool
extends EditorPlugin
func _enter_tree() -> void:
\tcall_deferred("run")
func count_docks(node: Node) -> int:
\tvar count := 1 if node.name == "PolyVela" else 0
\tfor child in node.get_children():
\t\tcount += count_docks(child)
\treturn count
func run() -> void:
\tvar initial := EditorInterface.is_plugin_enabled("polyvela")
\tEditorInterface.set_plugin_enabled("polyvela", false)
\tawait get_tree().process_frame
\tvar disabled := not EditorInterface.is_plugin_enabled("polyvela")
\tEditorInterface.set_plugin_enabled("polyvela", true)
\tawait get_tree().process_frame
\tvar enabled := EditorInterface.is_plugin_enabled("polyvela")
\tEditorInterface.set_plugin_enabled("polyvela", false)
\tawait get_tree().process_frame
\tEditorInterface.set_plugin_enabled("polyvela", true)
\tawait get_tree().process_frame
\tvar second := EditorInterface.is_plugin_enabled("polyvela")
\tvar count := count_docks(EditorInterface.get_base_control())
\tvar file := FileAccess.open("res://toggle_result.json", FileAccess.WRITE)
\tfile.store_string(JSON.stringify({"initial": initial, "disabled": disabled, "reenabled": enabled, "repeated": second, "dock_count": count}))
\tprint("TOGGLE TEST ", initial, " ", disabled, " ", enabled, " ", second, " dock_count=", count)
''')
(root / 'project.godot').write_text('config_version=5\n[application]\nconfig/name="PolyVela Portability Test"\n[editor_plugins]\nenabled=PackedStringArray("res://addons/polyvela/plugin.cfg", "res://addons/toggle_test/plugin.cfg")\n')
run = subprocess.run([godot, '--headless', '--editor', '--path', str(root), '--quit-after', '120'], text=True, capture_output=True)
report = json.loads((root / 'toggle_result.json').read_text()) if (root / 'toggle_result.json').exists() else {}
print('Plugin lifecycle:', report)
print(run.stderr)
valid = run.returncode == 0 and all(report.get(k, False) for k in ['initial', 'disabled', 'reenabled', 'repeated']) and report.get('dock_count') == 1 and 'ERROR:' not in run.stderr and 'SCRIPT ERROR' not in run.stderr
(project / 'tests/output/portability_report.json').write_text(json.dumps({'result': report, 'exit_code': run.returncode, 'stderr': run.stderr, 'valid': valid}, ensure_ascii=False, indent=2))
raise SystemExit(0 if valid else 1)
