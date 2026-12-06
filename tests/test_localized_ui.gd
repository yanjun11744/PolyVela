extends SceneTree
const Workshop = preload("res://addons/polyvela/editor/workshop_window.gd")
const Reader = preload("res://addons/polyvela/adapters/polygon2d_reader.gd")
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
	var scene := (load("res://tests/fixtures/gbot_fixture.tscn") as PackedScene).instantiate()
	get_root().add_child(scene)
	var window := Workshop.new()
	get_root().add_child(window)
	await process_frame
	var skin: Polygon2D = scene.get_node("GBotBody_Skinned")
	window.set_selection(skin, Reader.read(skin), "")
	window._language_changed(1)
	check(window.mode_select.get_item_text(0) == "自动（推荐）", "Chinese mode")
	check(window.display_menu.get_popup().get_item_text(0) == "原始轮廓", "display menu is localized")
	check(window.display_menu.get_popup().is_item_checked(0) and window.viewport.show_original, "display menu reflects original contour")
	var generation_before_display: int = window.controller.generation
	window._display_menu_selected(0)
	check(not window.viewport.show_original and not window.display_menu.get_popup().is_item_checked(0) and window.controller.generation == generation_before_display, "display toggle does not rerun preview")
	window._display_menu_selected(window.DISPLAY_ITEMS.size() - 1)
	check(not window.live_preview.button_pressed and window.buttons.generate.visible, "live preview menu turns on manual generation")
	window._display_menu_selected(window.DISPLAY_ITEMS.size() - 1)
	check(window.live_preview.button_pressed and not window.buttons.generate.visible, "live preview menu restores automatic generation")
	window._zoom_submitted("150%")
	check(is_equal_approx(window.viewport.mapper.zoom, 1.5) and window.zoom_edit.text == "150.0%", "editable zoom sets percentage")
	window._zoom_submitted("not a number")
	check(is_equal_approx(window.viewport.mapper.zoom, 1.5) and window.zoom_edit.text == "150.0%", "invalid zoom restores current value")
	check(window.status.get_parent() == window.viewport and window.status.mouse_filter == Control.MOUSE_FILTER_IGNORE, "pointer status floats without intercepting input")
	check(window.advanced.is_ancestor_of(window.stats), "diagnostics are inside advanced settings")
	check(window.buttons.apply.get_parent() is HBoxContainer, "primary actions share a horizontal row")
	check(window.buttons.apply.text == "应用" and window.buttons.create.text == "新建多边形" and window.buttons.apply.disabled, "bound node offers separate localized actions")
	check(not window.advanced.visible and window.live_preview.button_pressed and not window.buttons.generate.visible, "advanced folded and live on")
	check(TranslationServer.get_locale() == original_locale, "host game locale unchanged")
	window._language_changed(2)
	check(window.mode_select.get_item_text(0) == "Auto" and window.buttons.apply.text == "Apply Contour" and window.buttons.create.text == "Create New Polygon2D", "English switch")
	window.live_preview.button_pressed = false
	check(window.buttons.generate.visible, "manual generate shown when live disabled")
	var unskinned: Polygon2D = scene.get_node("Unskinned")
	window.set_selection(unskinned, Reader.read(unskinned), "")
	check(window.buttons.apply.text == "Apply Contour" and window.buttons.apply.disabled, "unskinned main action locked")
	window._language_changed(0)
	check(window.locale.choice == "follow", "follow editor choice")
	var thumb_source := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	thumb_source.fill(Color.RED)
	thumb_source.set_pixel(2, 2, Color.BLUE)
	var thumb_mask := BitMap.new()
	thumb_mask.create(Vector2i(4, 4))
	thumb_mask.set_bit(2, 2, true)
	var thumb_data := {"id": 0, "bounds": Rect2i(0, 0, 4, 4), "mask": thumb_mask, "pixels": [Vector2i(2, 2)]}
	var thumb: Image = window._component_thumbnail(thumb_source, thumb_data).get_image()
	var has_blue := false
	var has_red := false
	for y in range(thumb.get_height()):
		for x in range(thumb.get_width()):
			var color := thumb.get_pixel(x, y)
			if color.a > 0.5:
				if color.b > 0.9: has_blue = true
				if color.r > 0.9: has_red = true
	check(has_blue and not has_red, "component thumbnail excludes unrelated pixels")
	window.viewport.mapper.zoom = 1.0
	window.viewport.mapper.pan = Vector2.ZERO
	var magnify := InputEventMagnifyGesture.new()
	magnify.position = Vector2(40, 60)
	magnify.factor = 1.2
	var anchor: Vector2 = window.viewport.mapper.view_to_texture(magnify.position)
	window.viewport._gui_input(magnify)
	check(window.viewport.mapper.view_to_texture(magnify.position).distance_to(anchor) < 0.001, "trackpad zoom keeps anchor")
	var pan := InputEventPanGesture.new()
	pan.delta = Vector2(1, 2)
	var previous: Vector2 = window.viewport.mapper.pan
	window.viewport._gui_input(pan)
	check(window.viewport.mapper.pan != previous, "trackpad pan changes view")
	window.controller.component_id = 0
	window.viewport.components = [{"id": 0}]
	window.live_preview.button_pressed = true
	window._close_preview()
	check(window.summary.text.is_empty() and window.controller.result.is_empty(), "close clears stale status")
	window.show()
	window.activate_preview()
	check(not window.debounce.is_stopped(), "reopen schedules a fresh live preview")
	window._close_preview()
	check(window.debounce.is_stopped(), "close cancels pending preview")
	window.queue_free()
	scene.queue_free()
	print("Localized UI checks: ", checks, "; failures: ", failures)
	quit(1 if failures else 0)
