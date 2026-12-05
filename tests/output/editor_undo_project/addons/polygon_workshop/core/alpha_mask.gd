@tool
extends RefCounted

# Alpha is strictly greater than the threshold, matching BitMap's API.
static func make(image: Image, threshold: float) -> BitMap:
	var mask := BitMap.new()
	mask.create_from_image_alpha(image, threshold)
	return mask
