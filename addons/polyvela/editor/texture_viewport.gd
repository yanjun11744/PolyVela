@tool
extends Control
signal point_selected(point: Vector2i)
signal rectangle_selected(rect: Rect2i)
signal status_changed(text: String)
signal zoom_changed(zoom: float)
const Mapper = preload("../adapters/coordinate_mapper.gd")
var mapper = Mapper.new()
var texture: Texture2D
var texture_size := Vector2i.ZERO
var original := PackedVector2Array()
var reference := PackedVector2Array()
var simplified := PackedVector2Array()
var generated := PackedVector2Array()
var mesh_vertices := PackedVector2Array()
var mesh_faces: Array = []
var mesh_joints := PackedVector2Array()
var joint_radius := 0.0
var mesh_weights := PackedFloat32Array()
var protected := PackedVector2Array()
var deviation_point: Array = []
var components: Array = []
var selected_id := -1
var hover_id := -1
var minimum_area := 10
var selection_mode := 1
var show_texture := true
var show_original := true
var show_reference := true
var show_simplified := false
var show_generated := true
var show_vertices := true
var show_indices := false
var show_components := true
var show_protected := true
var show_errors := true
var _panning := false
var _selecting := false
var _space_panning := false
var _drag_start := Vector2.ZERO
var _drag_end := Vector2.ZERO
var _checker: ImageTexture

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	custom_minimum_size = Vector2(400, 350)
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var dark := get_theme_color("dark_color_1", "Editor")
	if dark.a == 0: dark = Color(0.18, 0.18, 0.18)
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	image.fill(dark)
	image.fill_rect(Rect2i(0, 0, 16, 16), dark.lightened(0.12))
	image.fill_rect(Rect2i(16, 16, 16, 16), dark.lightened(0.12))
	_checker = ImageTexture.create_from_image(image)

func fit_texture() -> void:
	if texture_size.x > 0 and texture_size.y > 0:
		mapper.fit(Rect2(Vector2.ZERO, Vector2(texture_size)), size)
		zoom_changed.emit(mapper.zoom)
		queue_redraw()

func fit_component() -> void:
	if selected_id >= 0 and selected_id < components.size():
		mapper.fit(Rect2(components[selected_id].bounds), size)
		zoom_changed.emit(mapper.zoom)
		queue_redraw()

func reset_view() -> void:
	mapper.zoom = 1.0
	mapper.pan = (size - Vector2(texture_size)) * 0.5
	zoom_changed.emit(mapper.zoom)
	queue_redraw()

func zoom_centered(factor: float) -> void:
	mapper.zoom_at(size * 0.5, factor)
	zoom_changed.emit(mapper.zoom)
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMagnifyGesture:
		if event.factor > 0.0: mapper.zoom_at(event.position, event.factor)
		zoom_changed.emit(mapper.zoom)
		queue_redraw()
		accept_event()
	elif event is InputEventPanGesture:
		mapper.pan -= event.delta * 10.0
		queue_redraw()
		accept_event()
	elif event is InputEventMouseButton:
		var e: InputEventMouseButton = event
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			mapper.zoom_at(e.position, 1.15)
			zoom_changed.emit(mapper.zoom)
			queue_redraw()
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			mapper.zoom_at(e.position, 1.0 / 1.15)
			zoom_changed.emit(mapper.zoom)
			queue_redraw()
		elif e.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = e.pressed
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed and (Input.is_key_pressed(KEY_SPACE) or selection_mode == 3):
				_space_panning = true
			elif not e.pressed and _space_panning:
				_space_panning = false
			elif e.pressed and selection_mode == 2:
				_selecting = true
				_drag_start = e.position
				_drag_end = e.position
			elif not e.pressed and _selecting:
				_selecting = false
				var a := mapper.view_to_texture(_drag_start)
				var b := mapper.view_to_texture(e.position)
				var low := Vector2i(floori(minf(a.x,b.x)), floori(minf(a.y,b.y)))
				var high := Vector2i(ceili(maxf(a.x,b.x)), ceili(maxf(a.y,b.y)))
				rectangle_selected.emit(Rect2i(low, high - low))
				queue_redraw()
			elif e.pressed and selection_mode == 1:
				var p := mapper.view_to_texture(e.position)
				point_selected.emit(Vector2i(floori(p.x), floori(p.y)))
	elif event is InputEventMouseMotion:
		var e: InputEventMouseMotion = event
		if _panning or _space_panning:
			mapper.pan += e.relative
			queue_redraw()
		if _selecting:
			_drag_end = e.position
			queue_redraw()
		var p := mapper.view_to_texture(e.position)
		if show_components:
			var previous_hover := hover_id
			hover_id = -1
			var ip := Vector2i(floori(p.x), floori(p.y))
			for c in components:
				if c.bounds.has_point(ip) and c.mask.get_bitv(ip):
					hover_id = c.id
					break
			if hover_id != previous_hover: queue_redraw()
		status_changed.emit("X: %.1f   Y: %.1f" % [p.x, p.y])

func _draw() -> void:
	if _checker != null:
		draw_texture_rect(_checker, Rect2(Vector2.ZERO, size), true)
	if texture != null and show_texture:
		draw_texture_rect(texture, Rect2(mapper.pan, Vector2(texture_size) * mapper.zoom), false)
	if show_components:
		var font := get_theme_default_font()
		for c in components:
			var rect := Rect2(mapper.texture_to_view(Vector2(c.bounds.position)), Vector2(c.bounds.size) * mapper.zoom)
			var color := Color(1.0, 0.7, 0.2, 0.9) if c.id == selected_id else (Color(0.45, 1.0, 0.8, 0.9) if c.id == hover_id else Color(0.75, 0.75, 0.75, 0.5))
			if c.pixel_count < minimum_area: color.a *= 0.35
			draw_rect(rect, color, false, 1.0)
			var center := mapper.texture_to_view(c.centroid)
			draw_circle(center, 2.0, color)
			if font != null: draw_string(font, rect.position + Vector2(2, 14), str(c.id), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)
	if show_reference: _draw_polygon_line(reference, Color(0.75, 0.75, 0.75, 0.65), false)
	if show_simplified: _draw_polygon_line(simplified, Color(0.35, 0.9, 0.5), false)
	if show_original: _draw_polygon_line(original, Color(1.0, 0.3, 0.3), false)
	if show_generated and not mesh_faces.is_empty():
		for face in mesh_faces:
			for i in range(3):
				draw_line(mapper.texture_to_view(mesh_vertices[face[i]]), mapper.texture_to_view(mesh_vertices[face[(i + 1) % 3]]), Color(0.2, 0.8, 0.9, 0.65), 1.0)
		if show_vertices:
			for i in range(generated.size(), mesh_vertices.size()): draw_circle(mapper.texture_to_view(mesh_vertices[i]), 2.0, Color(0.2, 0.8, 0.9))
		for joint in mesh_joints:
			var center: Vector2 = mapper.texture_to_view(joint)
			draw_arc(center, joint_radius * mapper.zoom, 0.0, TAU, 32, Color(1.0, 0.7, 0.2, 0.6), 1.0)
			draw_circle(center, 3.5, Color(1.0, 0.7, 0.2))
	if show_generated: _draw_polygon_line(generated, Color(0.2, 0.65, 1.0), show_vertices)
	if show_generated and mesh_weights.size() == mesh_vertices.size() and not mesh_weights.is_empty():
		for i in range(mesh_vertices.size()):
			var color := Color(0.1, 0.3, 0.95).lerp(Color(1.0, 0.2, 0.1), clampf(mesh_weights[i], 0.0, 1.0))
			draw_circle(mapper.texture_to_view(mesh_vertices[i]), 3.0, color)
	if show_protected:
		for p in protected: draw_circle(mapper.texture_to_view(p), 4, Color(1.0, 0.65, 0.15))
	if show_errors and deviation_point.size() == 2:
		draw_circle(mapper.texture_to_view(Vector2(deviation_point[0], deviation_point[1])), 5, Color(1.0, 0.25, 0.8))
	if _selecting:
		draw_rect(Rect2(_drag_start, _drag_end - _drag_start).abs(), Color(1.0, 0.75, 0.2), false, 2)

func _draw_polygon_line(points: PackedVector2Array, color: Color, vertices: bool) -> void:
	if points.size() < 2: return
	var transformed := PackedVector2Array()
	transformed.resize(points.size() + 1)
	for i in range(points.size()): transformed[i] = mapper.texture_to_view(points[i])
	transformed[points.size()] = transformed[0]
	draw_polyline(transformed, color, 1.5, true)
	if not vertices: return
	var font := get_theme_default_font()
	for i in range(points.size()):
		var a := transformed[i]
		draw_circle(a, 3.0, color)
		if show_indices and font != null: draw_string(font, a + Vector2(4, -4), str(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, color)
