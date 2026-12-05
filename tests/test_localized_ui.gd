extends SceneTree
const Workshop = preload("res://addons/polygon_workshop/editor/workshop_window.gd")
const Reader = preload("res://addons/polygon_workshop/adapters/polygon2d_reader.gd")
var checks := 0
var failures := 0
func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		printerr("FAIL: ", label)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var original_locale := TranslationServer.get_locale()
	var scene := (load("res://tests/fixtures/workshop_fixture.tscn") as PackedScene).instantiate()
	get_root().add_child(scene)
	var window := Workshop.new()
	get_root().add_child(window)
	await process_frame
	var skin: Polygon2D = scene.get_node("NearArm_Skinned")
	window.set_selection(skin, Reader.read(skin), "")
	window._language_changed(1)
	check(window.mode_select.get_item_text(0) == "自动（推荐）", "Chinese mode")
	check(window.buttons.apply.text == "新建多边形" and window.buttons.apply.disabled, "skinned main action locked")
	check(not window.advanced.visible and window.live_preview.button_pressed and not window.buttons.generate.visible, "advanced folded and live on")
	check(TranslationServer.get_locale() == original_locale, "host game locale unchanged")
	window._language_changed(2)
	check(window.mode_select.get_item_text(0) == "Auto" and window.buttons.apply.text == "Create New Polygon2D", "English switch")
	window.live_preview.button_pressed = false
	check(window.buttons.generate.visible, "manual generate shown when live disabled")
	var unskinned: Polygon2D = scene.get_node("Unskinned")
	window.set_selection(unskinned, Reader.read(unskinned), "")
	check(window.buttons.apply.text == "Apply Contour" and window.buttons.apply.disabled, "unskinned main action locked")
	window._language_changed(0)
	check(window.locale.choice == "follow", "follow editor choice")
	window.queue_free()
	scene.queue_free()
	print("Localized UI checks: ", checks, "; failures: ", failures)
	quit(1 if failures else 0)
