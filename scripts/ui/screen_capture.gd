extends RefCounted
## What the player's screen shows, as an image to save for review/evidence.
##
## The window surface is opaque (project.godot sets neither
## display/window/per_pixel_transparency nor rendering transparent_background,
## and no export preset does), so the screen never uses the render target's
## alpha. That alpha is not always 1: the exact original blend shaders
## (source_blend.gd) apply the original GL factors to alpha as Cocos'
## glBlendFunc does, e.g. 770:771 leaves a² + dst·(1−a). A plain
## get_image().save_png() keeps it, and a viewer then shows the original
## black Sp_Gradation fade (CharacterLayout) as a grey band the screen never
## had. These helpers drop alpha only; RGB is the render target's exact bytes.
##
## Only for captures of what a screen shows. Renders made on a transparent
## SubViewport to inspect a node's own coverage keep their alpha.

## The viewport's current pixels as RGB8 (every pixel opaque, RGB unchanged).
static func screen_image(viewport: Viewport) -> Image:
	if viewport == null: return null
	var texture: ViewportTexture = viewport.get_texture()
	if texture == null: return null
	return opaque(texture.get_image())

## A copy of image as RGB8: alpha dropped, RGB bytes unchanged.
static func opaque(image: Image) -> Image:
	if image == null or image.is_empty(): return image
	var result: Image = image.duplicate()
	if result.is_compressed() and result.decompress() != OK: return null
	if result.get_format() != Image.FORMAT_RGBA8 and result.get_format() != Image.FORMAT_RGB8:
		result.convert(Image.FORMAT_RGBA8)
	if result.get_format() == Image.FORMAT_RGBA8: result.convert(Image.FORMAT_RGB8)
	return result

## Save what the viewport shows as an opaque PNG.
static func save_screen(viewport: Viewport, path: String) -> Error:
	var image: Image = screen_image(viewport)
	if image == null or image.is_empty(): return ERR_UNAVAILABLE
	return image.save_png(path)
