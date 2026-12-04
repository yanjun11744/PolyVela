extends RefCounted

# Four-connected components, in top-to-bottom, left-to-right discovery order.
static func find(mask: BitMap, minimum_area: int = 1) -> Array[Dictionary]:
	var size := mask.get_size()
	var seen := PackedByteArray()
	seen.resize(size.x * size.y)
	var result: Array[Dictionary] = []
	for y in range(size.y):
		for x in range(size.x):
			var start := Vector2i(x, y)
			if seen[y * size.x + x] != 0 or not mask.get_bitv(start):
				continue
			var queue: Array[Vector2i] = [start]
			seen[y * size.x + x] = 1
			var index := 0
			var points: Array[Vector2i] = []
			var bounds := Rect2i(start, Vector2i.ONE)
			var sum := Vector2.ZERO
			while index < queue.size():
				var p := queue[index]
				index += 1
				points.append(p)
				sum += Vector2(p) + Vector2(0.5, 0.5)
				bounds = bounds.expand(p + Vector2i.ONE)
				for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var n: Vector2i = p + d
					if n.x < 0 or n.y < 0 or n.x >= size.x or n.y >= size.y:
						continue
					var k: int = n.y * size.x + n.x
					if seen[k] == 0 and mask.get_bitv(n):
						seen[k] = 1
						queue.append(n)
			if points.size() >= minimum_area:
				var isolated := BitMap.new()
				isolated.create(size)
				for p in points:
					isolated.set_bitv(p, true)
				result.append({"id": result.size(), "pixel_count": points.size(), "bounds": bounds, "centroid": sum / points.size(), "mask": isolated, "pixels": points})
	return result

static func at_point(components: Array[Dictionary], point: Vector2i) -> int:
	for c in components:
		if c.bounds.has_point(point) and c.mask.get_bitv(point):
			return c.id
	return -1

# Returns all intersections, sorted by overlap descending, then stable component ID.
static func in_rect(components: Array[Dictionary], rect: Rect2i) -> Array[Dictionary]:
	var matches: Array[Dictionary] = []
	for c in components:
		var count := 0
		for p in c.pixels:
			if rect.has_point(p):
				count += 1
		if count > 0:
			matches.append({"id": c.id, "overlap": count})
	matches.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.overlap > b.overlap if a.overlap != b.overlap else a.id < b.id)
	return matches
