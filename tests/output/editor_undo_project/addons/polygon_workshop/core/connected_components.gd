@tool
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
			var queue := PackedInt32Array([y * size.x + x])
			seen[y * size.x + x] = 1
			var index := 0
			var points: Array[Vector2i] = []
			var min_x := x
			var min_y := y
			var max_x := x
			var max_y := y
			var sum_x: int = 0
			var sum_y: int = 0
			while index < queue.size():
				var k := queue[index]
				index += 1
				var px := k % size.x
				var py := k / size.x
				points.append(Vector2i(px, py))
				sum_x += px
				sum_y += py
				min_x = mini(min_x, px)
				min_y = mini(min_y, py)
				max_x = maxi(max_x, px)
				max_y = maxi(max_y, py)
				if px > 0 and seen[k - 1] == 0 and mask.get_bit(px - 1, py):
					seen[k - 1] = 1
					queue.append(k - 1)
				if px + 1 < size.x and seen[k + 1] == 0 and mask.get_bit(px + 1, py):
					seen[k + 1] = 1
					queue.append(k + 1)
				if py > 0 and seen[k - size.x] == 0 and mask.get_bit(px, py - 1):
					seen[k - size.x] = 1
					queue.append(k - size.x)
				if py + 1 < size.y and seen[k + size.x] == 0 and mask.get_bit(px, py + 1):
					seen[k + size.x] = 1
					queue.append(k + size.x)
			var bounds := Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)
			var centroid := Vector2(float(sum_x) / points.size() + 0.5, float(sum_y) / points.size() + 0.5)
			if points.size() >= minimum_area:
				var isolated := BitMap.new()
				isolated.create(size)
				for p in points:
					isolated.set_bitv(p, true)
				result.append({"id": result.size(), "pixel_count": points.size(), "bounds": bounds, "centroid": centroid, "mask": isolated, "pixels": points})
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
