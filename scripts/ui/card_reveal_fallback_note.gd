extends RefCounted
## Why the last card result (카드 뽑기 / 합성 결과) fell back from the original
## window to the TWILIGHT CardRevealStage: "<window>:<code>[:<member>][:<detail>]",
## "" while the original windows open. The phone performance report carries
## it (frame_hitch_probe alive_fields "card_fallback"): a user saw the fallback
## stage on the phone (523.1335) while the original window opens on desktop.
static var last: String = ""
## One opened result cell's grade frame as drawn, once per run (heartbeat
## "card_cell"): "<Sp_Card node>:<texture w>x<h>:<blend src/dst>:<copy|fixed>:
## bb<BackBufferCopy mode>:vis<0|1>:a<alpha>:px<r>,<g>,<b>" where px is the
## average colour of the frame's lower-left corner on screen (its own
## background gradient, clear of the portrait), read back once from the
## viewport. On the phone the frame and grade lights were missing while
## Img_Bg and the portrait were drawn (523.1335); this tells whether the
## Sprite reached the screen. "" until a cell was opened.
static var cell: String = ""
static var _probing: bool = false
## Result cells whose card front (Nd_Character/CardSample) was still empty
## when their reel stopped (user 523.1728: one card stayed a black frame after
## its reel had stopped), and how many were bound again then (heartbeat
## "card_face": "<rebound>/<empty>.<last cell:reason>", "-" while none).
static var face: Dictionary = {"empty": 0, "rebound": 0, "last": ""}

static func note_face(cell_path: String, rebound: bool, reason: String) -> void:
	face.empty = int(face.empty) + 1
	if rebound: face.rebound = int(face.rebound) + 1
	face.last = (cell_path.get_file() + ":" + reason).replace(" ", "_").replace("=", "_").replace(":", ".").left(80)

static func face_field() -> String:
	if int(face.empty) == 0: return "-"
	return "%d/%d.%s" % [int(face.rebound), int(face.empty), str(face.last)]
## Screen rectangle of the last described frame (render-target pixels).
static var last_bounds: Rect2 = Rect2()
const SPRITE_BACK_BUFFER = preload("res://scripts/ui/original_ui/source_sprite_back_buffer.gd")
const BLEND = preload("res://scripts/ui/original_ui/source_blend.gd")
## Frames to wait for an opened cell, then frames for its clip to settle.
const WAIT_FRAMES: int = 1800
const SETTLE_FRAMES: int = 30

## Watches `root` (an open result window scene) for its first opened grade
## face and records it. Runs once per run; a closed window ends the watch.
static func probe(root: Node) -> void:
	if _probing or not cell.is_empty() or not is_instance_valid(root) or not root.is_inside_tree(): return
	# Nothing is drawn without a renderer (headless runs have no pixels).
	if DisplayServer.get_name() == "headless": return
	_probing = true
	var tree: SceneTree = root.get_tree()
	var frame: Node2D = null
	for wait: int in range(WAIT_FRAMES):
		await tree.process_frame
		if not is_instance_valid(root) or not root.is_inside_tree(): break
		frame = _shown_frame(root)
		if frame != null: break
	if frame != null:
		for wait: int in range(SETTLE_FRAMES): await tree.process_frame
		await RenderingServer.frame_post_draw
		if is_instance_valid(frame) and frame.is_inside_tree(): cell = describe(frame)
	_probing = false

static func _shown_frame(root: Node) -> Node2D:
	for face: Node in root.find_children("SourceAwardFace", "", true, false):
		if not (face as CanvasItem).is_visible_in_tree(): continue
		for node: Node in face.find_children("Sp_Card_*", "", true, false):
			if node is Node2D and (node as Node2D).is_visible_in_tree() and node.has_meta("source_sprite"): return node
	return null

## The frame node's sprite facts and its average on-screen colour.
static func describe(frame: Node2D) -> String:
	var sprite: Variant = frame.get_meta("source_sprite")
	if not sprite is Sprite2D or not is_instance_valid(sprite): return str(frame.name) + ":no_sprite"
	var pixels: Sprite2D = sprite
	var texture: Texture2D = pixels.texture
	var size: String = "%dx%d" % [texture.get_width(), texture.get_height()] if texture != null else "none"
	var back: String = "-"
	for sibling: Node in pixels.get_parent().get_children():
		if sibling is BackBufferCopy: back = str(int((sibling as BackBufferCopy).copy_mode))
	var parts: PackedStringArray = [str(frame.name), size, str(frame.get_meta("source_blend", "")).replace(":", "/"),
		"copy" if BLEND.screen_copy_available else "fixed", "bb" + back,
		"vis%d" % (1 if pixels.is_visible_in_tree() else 0), "a%.2f" % _alpha(pixels), "px" + _average(pixels)]
	parts.append("@%d,%d,%dx%d" % [int(last_bounds.position.x), int(last_bounds.position.y), int(last_bounds.size.x), int(last_bounds.size.y)])
	return ":".join(parts).replace(" ", "_").left(220)

static func _alpha(item: CanvasItem) -> float:
	var alpha: float = 1.0
	var at: Node = item
	while at is CanvasItem:
		alpha *= (at as CanvasItem).modulate.a * (at as CanvasItem).self_modulate.a
		at = at.get_parent()
	return alpha

## Average RGB of the sprite's inner screen rectangle (one viewport readback).
static func _average(pixels: Sprite2D) -> String:
	var viewport: Viewport = pixels.get_viewport()
	if viewport == null or pixels.texture == null: return "-"
	var image: Image = viewport.get_texture().get_image()
	if image == null or image.is_empty(): return "-"
	var final_transform: Transform2D = (viewport as Window).get_final_transform() if viewport is Window else Transform2D.IDENTITY
	var bounds: Rect2 = SPRITE_BACK_BUFFER.render_target_bounds(pixels.get_viewport_transform(), final_transform, pixels.get_global_transform(), Rect2(Vector2.ZERO, pixels.texture.get_size()))
	# The lower-left corner inside the border: the frame's own gradient, clear
	# of the portrait (CardSample is centred) and of the neighbouring cells.
	var inner := Rect2(bounds.position + bounds.size * Vector2(0.06, 0.82), bounds.size * Vector2(0.14, 0.12)).intersection(Rect2(Vector2.ZERO, Vector2(image.get_width(), image.get_height())))
	last_bounds = bounds
	if inner.size.x < 1.0 or inner.size.y < 1.0: return "offscreen"
	var sum := Vector3.ZERO
	var count: int = 0
	var step: int = 1
	for y: int in range(int(inner.position.y), int(inner.end.y), step):
		for x: int in range(int(inner.position.x), int(inner.end.x), step):
			var color: Color = image.get_pixel(x, y)
			sum += Vector3(color.r, color.g, color.b)
			count += 1
	if count == 0: return "-"
	sum = sum / float(count) * 255.0
	return "%d,%d,%d" % [int(sum.x), int(sum.y), int(sum.z)]
