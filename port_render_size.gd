extends RefCounted

## Pixel dimensions of the colour target, excluding window letterboxes.
## Canvas coordinates and ViewportTexture's reported size can each differ
## from the rendered image when a desktop window scales the game UI.
static func pixels(viewport: Viewport) -> Vector2i:
	if viewport is SubViewport:
		return (viewport as SubViewport).size
	var window := viewport as Window
	if window.content_scale_mode==Window.CONTENT_SCALE_MODE_DISABLED:
		return window.size
	var extent := window.get_visible_rect().size
	if window.content_scale_mode==Window.CONTENT_SCALE_MODE_CANVAS_ITEMS:
		extent *= window.get_stretch_transform().get_scale()
	return Vector2i(extent.round()).max(Vector2i.ONE)
