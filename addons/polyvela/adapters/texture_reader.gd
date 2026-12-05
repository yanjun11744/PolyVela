@tool
extends RefCounted

static func read(texture: Texture2D) -> Dictionary:
	if texture == null:
		return {"valid": false, "error": "Polygon2D has no texture."}
	if texture is AtlasTexture or texture is ViewportTexture:
		return {"valid": false, "error": "AtlasTexture and ViewportTexture are not supported; use a readable standalone texture."}
	var image := texture.get_image()
	if image == null or image.is_empty():
		return {"valid": false, "error": "Texture could not be read as an Image."}
	if image.get_size() != Vector2i(texture.get_size()):
		return {"valid": false, "error": "Texture image size differs from texture coordinates."}
	return {"valid": true, "image": image, "texture": texture, "size": image.get_size()}
