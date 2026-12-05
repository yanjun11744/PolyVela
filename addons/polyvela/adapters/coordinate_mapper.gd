@tool
extends RefCounted

var zoom := 1.0
var pan := Vector2.ZERO

func texture_to_view(point: Vector2) -> Vector2:
	return point * zoom + pan

func view_to_texture(point: Vector2) -> Vector2:
	return (point - pan) / zoom

func zoom_at(point: Vector2, factor: float) -> void:
	var anchor := view_to_texture(point)
	zoom = clampf(zoom * factor, 0.02, 32.0)
	pan = point - anchor * zoom

func fit(rect: Rect2, viewport: Vector2, margin: float = 24.0) -> void:
	if rect.size.x <= 0 or rect.size.y <= 0 or viewport.x <= margin * 2 or viewport.y <= margin * 2:
		return
	zoom = clampf(minf((viewport.x - 2 * margin) / rect.size.x, (viewport.y - 2 * margin) / rect.size.y), 0.02, 32.0)
	pan = viewport * 0.5 - rect.get_center() * zoom
