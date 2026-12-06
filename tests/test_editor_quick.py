"""Exercise dock workflow and native texture picker in an isolated editor project."""
import json
import os
import shutil
import subprocess
from pathlib import Path
project = Path(__file__).resolve().parent.parent
root = project / 'tests/output/editor_quick_project'
if root.exists(): shutil.rmtree(root)
(root / 'addons').mkdir(parents=True)
(root / 'assets').mkdir()
shutil.copytree(project / 'addons/polyvela', root / 'addons/polyvela', ignore=shutil.ignore_patterns('*.uid', '*.import'))
shutil.copyfile(project / 'tests/fixtures/gBot_pieces.png', root / 'assets/gBot_pieces.png')
probe = root / 'addons/quick_test'
probe.mkdir()
(probe / 'plugin.cfg').write_text('[plugin]\nname="Quick Test"\ndescription="Dock integration test"\nauthor="Test"\nversion="1"\nscript="plugin.gd"\n')
(root / 'edit.tscn').write_text('[gd_scene format=3]\n[node name="Root" type="Node2D"]\n[node name="Target" type="Polygon2D" parent="."]\n')
(root / 'project.godot').write_text('config_version=5\n[application]\nconfig/name="PolyVela Quick Test"\n[editor_plugins]\nenabled=PackedStringArray()\n')
(probe / 'plugin.gd').write_text('''@tool
extends EditorPlugin
func _enter_tree() -> void: call_deferred("run")
func find_plugin(node: Node) -> Node:
 var script = node.get_script()
 if script != null and script.resource_path == "res://addons/polyvela/plugin.gd": return node
 for child in node.get_children():
  var result := find_plugin(child)
  if result != null: return result
 return null
func run() -> void:
 EditorInterface.open_scene_from_path("res://edit.tscn")
 for i in range(8): await get_tree().process_frame
 var root := EditorInterface.get_edited_scene_root()
 var plugin := find_plugin(get_tree().root)
 if root == null or plugin == null:
  finish({"error":"scene or plugin missing"})
  return
 var node: Polygon2D = root.get_node("Target")
 var selected := EditorInterface.get_selection()
 selected.clear()
 selected.add_node(node)
 for i in range(3): await get_tree().process_frame
 var picker_visible: bool = plugin.texture_picker.visible and plugin.open_button.visible
 var stacked_buttons: bool = plugin.quick_generate.get_parent() == plugin.dock and plugin.quick_apply.get_parent() == plugin.dock and plugin.quick_apply.get_index() == plugin.quick_generate.get_index() + 1
 var shared_style: bool = plugin.quick_apply.has_theme_stylebox_override("normal") and plugin.quick_apply.get_theme_stylebox("normal").bg_color == plugin.workshop.buttons.apply.get_theme_stylebox("normal").bg_color
 var input_expands: bool = plugin.quick_padding.size_flags_horizontal == Control.SIZE_EXPAND_FILL and plugin.quick_spacing.size_flags_horizontal == Control.SIZE_EXPAND_FILL
 var texture := load("res://assets/gBot_pieces.png") as Texture2D
 plugin.texture_picker.resource_changed.emit(texture)
 var assigned: bool = node.texture == texture and node.polygon.is_empty()
 var id := get_undo_redo().get_object_history_id(node)
 var history := get_undo_redo().get_history_undo_redo(id)
 var undo_texture: bool = history != null and history.undo() and node.texture == null
 var redo_texture: bool = history != null and history.redo() and node.texture == texture
 for i in range(4): await get_tree().process_frame
 plugin._selection_changed()
 plugin.quick_spacing.value = 20
 plugin.quick_padding.value = 4
 var parameters_to_window: bool = plugin.workshop.spin.spacing.value == 20 and plugin.workshop.spin.padding.value == 4
 plugin.workshop.spin.spacing.value = 15
 plugin.workshop.spin.padding.value = 3
 var parameters_to_dock: bool = plugin.quick_spacing.value == 15 and plugin.quick_padding.value == 3
 plugin.quick_generate.pressed.emit()
 var deadline := Time.get_ticks_msec() + 30000
 while plugin.workshop.controller.component_data.is_empty() and Time.get_ticks_msec() < deadline: await get_tree().process_frame
 var needs_editor: bool = plugin.workshop.controller.component_id < 0 and plugin.quick_apply.disabled and not plugin.quick_status.text.is_empty()
 var index := -1
 for i in range(plugin.workshop.component_list.item_count):
  if plugin.workshop.component_list.get_item_id(i) == 1: index = i
 var available := index >= 0
 var thumbnail_visible: bool = available and plugin.workshop.component_list.get_item_icon(index) != null and plugin.workshop.component_list.get_item_icon(index).get_size() == Vector2(40, 40)
 var dock_index := -1
 for i in range(plugin.quick_component.item_count):
  if plugin.quick_component.get_item_id(i) == 1: dock_index = i
 var dock_thumbnail: bool = dock_index >= 0 and plugin.quick_component.get_item_icon(dock_index) == plugin.workshop.component_list.get_item_icon(index)
 var head_index := -1
 for i in range(plugin.quick_component.item_count):
  if plugin.quick_component.get_item_id(i) == 3: head_index = i
 if head_index >= 0:
  plugin.quick_component.select(head_index)
  plugin.quick_component.item_selected.emit(head_index)
 var switch_only: bool = head_index >= 0 and plugin.quick_component.get_selected_id() == 3 and plugin.workshop.controller.component_id == 3 and plugin._quick_stage == ""
 plugin.quick_generate.pressed.emit()
 deadline = Time.get_ticks_msec() + 30000
 while plugin._quick_stage != "" and Time.get_ticks_msec() < deadline: await get_tree().process_frame
 var padding_explained: bool = head_index >= 0 and plugin.quick_component.get_selected_id() == 3 and plugin.quick_apply.disabled and plugin.quick_status.text == plugin.locale.text("Padding reaches a separate %d-pixel area. Reduce padding and generate again.") % 2
 plugin.workshop.ignore_small_components.button_pressed = true
 plugin.quick_generate.pressed.emit()
 deadline = Time.get_ticks_msec() + 30000
 while plugin._quick_stage != "" and Time.get_ticks_msec() < deadline: await get_tree().process_frame
 var noise_opt_in: bool = plugin.workshop.controller.result.get("valid", false) and plugin.workshop.controller.result.get("ignored_pixels_inside_contour", 0) > 0 and not plugin.quick_apply.disabled
 plugin.workshop.ignore_small_components.button_pressed = false
 var noise_change_invalidates: bool = plugin.quick_apply.disabled
 plugin.quick_padding.value = 1
 plugin.quick_generate.pressed.emit()
 deadline = Time.get_ticks_msec() + 30000
 while plugin._quick_stage != "" and Time.get_ticks_msec() < deadline: await get_tree().process_frame
 var head_at_one: bool = plugin.workshop.controller.result.get("valid", false) and plugin.workshop.controller.component_id == 3
 plugin.workshop.mesh_enabled.button_pressed = true
 plugin.quick_generate.pressed.emit()
 deadline = Time.get_ticks_msec() + 30000
 while plugin._quick_stage != "" and Time.get_ticks_msec() < deadline: await get_tree().process_frame
 var mesh_result: Dictionary = plugin.workshop.controller.result.get("mesh", {})
 var mesh_preview: bool = mesh_result.get("valid", false) and mesh_result.get("internal_vertex_count", 0) > 0 and not plugin.workshop.viewport.mesh_faces.is_empty()
 var mesh_write_ready: bool = not plugin.quick_apply.disabled and not plugin.workshop.buttons.apply.disabled
 plugin.workshop.mesh_enabled.button_pressed = false
 plugin.quick_padding.value = 3
 if available:
  plugin.quick_component.select(dock_index)
  plugin.quick_component.item_selected.emit(dock_index)
  plugin.quick_generate.pressed.emit()
 var dock_to_window: bool = plugin.workshop.controller.component_id == 1 and plugin.workshop.component_list.get_selected_id() == 1
 plugin.workshop._set_component_selection(0)
 var window_to_dock: bool = plugin.quick_component.get_selected_id() == 0
 plugin.workshop._set_component_selection(1)
 deadline = Time.get_ticks_msec() + 30000
 while plugin.quick_apply.disabled and Time.get_ticks_msec() < deadline: await get_tree().process_frame
 var ready: bool = not plugin.quick_apply.disabled and not plugin.workshop.visible
 var quick_create_ready: bool = plugin.quick_create.visible and not plugin.quick_create.disabled
 if quick_create_ready: plugin.quick_create.pressed.emit()
 var quick_created := root.get_node_or_null("Target_Contour") as Polygon2D
 var quick_create_works: bool = quick_created != null and node.polygon.is_empty() and history.undo() and root.get_node_or_null("Target_Contour") == null
 plugin._selection_changed()
 deadline = Time.get_ticks_msec() + 30000
 while plugin.workshop.controller.component_data.is_empty() and Time.get_ticks_msec() < deadline: await get_tree().process_frame
 for i in range(plugin.quick_component.item_count):
  if plugin.quick_component.get_item_id(i) == 1:
   plugin.quick_component.select(i)
   plugin.quick_component.item_selected.emit(i)
   break
 plugin.quick_generate.pressed.emit()
 deadline = Time.get_ticks_msec() + 30000
 while plugin.quick_apply.disabled and Time.get_ticks_msec() < deadline: await get_tree().process_frame
 ready = not plugin.quick_apply.disabled
 if ready: plugin.quick_apply.pressed.emit()
 var applied: bool = node.polygon.size() >= 3 and node.uv.size() == node.polygon.size()
 var undo_poly: bool = history.undo() and node.polygon.is_empty() and node.uv.is_empty() and node.texture == texture
 var redo_poly: bool = history.redo() and node.polygon.size() >= 3 and node.texture == texture
 for i in range(4): await get_tree().process_frame
 plugin._selection_changed()
 plugin.quick_generate.pressed.emit()
 deadline = Time.get_ticks_msec() + 30000
 while plugin.quick_apply.disabled and Time.get_ticks_msec() < deadline: await get_tree().process_frame
 var matched_existing: bool = not plugin.quick_apply.disabled and plugin.workshop.controller.component_id == 1
 var alternate_image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
 alternate_image.fill(Color.WHITE)
 var alternate := ImageTexture.create_from_image(alternate_image)
 var had_polygon := node.polygon.duplicate()
 plugin.workshop.texture_picker.resource_changed.emit(alternate)
 var window_picker: bool = node.texture == alternate and node.polygon == had_polygon
 var undo_window_texture: bool = history.undo() and node.texture == texture and node.polygon == had_polygon
 for i in range(4): await get_tree().process_frame
 node.skeleton = NodePath("../Skeleton")
 node.add_bone(NodePath("Bone"), PackedFloat32Array([1.0]))
 await get_tree().create_timer(0.7).timeout
 var skin_refreshed: bool = plugin.workshop.controller.snapshot.get("bone_count", 0) == 1 and plugin.workshop.buttons.apply.text == plugin.workshop.locale.text("Apply Contour")
 var dock_skinned: bool = plugin.quick_apply.text == plugin.workshop.locale.text("Apply Contour")
 node.skeleton = NodePath("")
 await get_tree().create_timer(0.7).timeout
 var detached_preserved: bool = node.get_bone_count() == 1 and plugin.workshop.buttons.apply.text == plugin.workshop.locale.text("Apply Contour") and plugin.quick_apply.text == plugin.workshop.locale.text("Apply Contour")
 node.clear_bones()
 await get_tree().create_timer(0.7).timeout
 var skin_cleared: bool = plugin.workshop.controller.snapshot.get("bone_count", -1) == 0 and plugin.workshop.buttons.apply.text == plugin.workshop.locale.text("Apply Contour")
 var dock_unskinned: bool = plugin.quick_apply.text == plugin.workshop.locale.text("Apply Contour") and plugin.selected_label.text.contains(plugin.locale.text("Unskinned"))
 node.texture = null
 await get_tree().create_timer(0.7).timeout
 var texture_cleared: bool = plugin.texture_picker.edited_resource == null and plugin.workshop.viewport.texture == null and not plugin.workshop.controller.snapshot.get("valid", true) and plugin.quick_apply.disabled
 finish({"quick_create_works":quick_create_works,"quick_create_ready":quick_create_ready,"detached_preserved":detached_preserved,"mesh_preview":mesh_preview,"mesh_write_ready":mesh_write_ready,"noise_opt_in":noise_opt_in,"noise_change_invalidates":noise_change_invalidates,"picker_visible":picker_visible,"stacked_buttons":stacked_buttons,"shared_style":shared_style,"input_expands":input_expands,"assigned":assigned,"undo_texture":undo_texture,"redo_texture":redo_texture,"needs_editor":needs_editor,"parameters_to_window":parameters_to_window,"parameters_to_dock":parameters_to_dock,"components":available,"thumbnail_visible":thumbnail_visible,"dock_thumbnail":dock_thumbnail,"dock_to_window":dock_to_window,"window_to_dock":window_to_dock,"switch_only":switch_only,"padding_explained":padding_explained,"head_at_one":head_at_one,"ready_without_window":ready,"applied":applied,"undo_polygon":undo_poly,"redo_polygon":redo_poly,"matched_existing":matched_existing,"window_picker":window_picker,"undo_window_texture":undo_window_texture,"skin_refreshed":skin_refreshed,"skin_cleared":skin_cleared,"texture_cleared":texture_cleared,"dock_skinned":dock_skinned,"dock_unskinned":dock_unskinned})
func finish(data: Dictionary) -> void:
 var file := FileAccess.open("res://result.json",FileAccess.WRITE)
 file.store_string(JSON.stringify(data))
 print("QUICK TEST ",JSON.stringify(data))
 get_tree().quit()
''')
godot = os.environ.get('GODOT') or shutil.which('godot') or '/Applications/Godot.app/Contents/MacOS/Godot'
first = subprocess.run([godot, '--headless', '--editor', '--path', str(root), '--quit'], capture_output=True, text=True, timeout=60)
if first.returncode != 0: raise SystemExit(first.stderr)
(root / 'project.godot').write_text('config_version=5\n[application]\nconfig/name="PolyVela Quick Test"\n[editor_plugins]\nenabled=PackedStringArray("res://addons/polyvela/plugin.cfg", "res://addons/quick_test/plugin.cfg")\n')
run = subprocess.run([godot, '--headless', '--editor', '--path', str(root), '--quit-after', '15000'], capture_output=True, text=True, timeout=120)
result = json.loads((root / 'result.json').read_text()) if (root / 'result.json').exists() else {}
required = ['quick_create_works','quick_create_ready','detached_preserved','mesh_preview','mesh_write_ready','noise_opt_in','noise_change_invalidates','picker_visible','stacked_buttons','shared_style','input_expands','assigned','undo_texture','redo_texture','needs_editor','parameters_to_window','parameters_to_dock','components','thumbnail_visible','dock_thumbnail','dock_to_window','window_to_dock','switch_only','padding_explained','head_at_one','ready_without_window','applied','undo_polygon','redo_polygon','matched_existing','window_picker','undo_window_texture','skin_refreshed','skin_cleared','texture_cleared','dock_skinned','dock_unskinned']
valid = run.returncode == 0 and all(result.get(key, False) for key in required) and 'SCRIPT ERROR' not in run.stderr and 'ERROR:' not in run.stderr
(project / 'tests/output/editor_quick_report.json').write_text(json.dumps({'result': result, 'valid': valid, 'stderr': run.stderr, 'exit_code': run.returncode}, ensure_ascii=False, indent=2))
print('Editor quick workflow:',result)
print(run.stderr)
raise SystemExit(0 if valid else 1)
