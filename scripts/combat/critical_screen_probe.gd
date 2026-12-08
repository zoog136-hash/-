extends RefCounted
## Phone 2026-12-08 (seventh critical report, OTA ~523.1335): "크리티컬 여전히
## 안 나오고". Every desktop GL check draws the effect, and the game's own
## "drawn" count (original_source_preview.note_feedback_drawn) is node state
## only: a visible, textured, on-screen sprite. When the phone GPU puts no
## pixel on screen for that sprite, the game counted it drawn and said
## nothing. This probe asks the screen itself, on the device:
## the first SAMPLES critical effects of a run are read back from the final
## root picture (what the player sees: world render-scale SubViewport, HUD and
## all), inside the effect's screen box, on its first drawn frames, and once
## more right after it ended (same box, no effect). Few changed pixels =
## the effect was not on screen. A box of the same size away from it is the
## noise control. Each sample also records how the effect is drawn (material
## and blend, texture, z, canvas/visibility layers, render-scale SubViewport,
## BackBufferCopy), so the phone report names the difference.
## Results: world.critical_effect_probe_rows, logcat/boot log "crit_probe",
## and the heartbeat fields of critical_fields(). A blank sample is told on the
## HUD like any other missing critical effect.
const BOOT_LOG = preload("res://scripts/boot/boot_progress_log.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const SAMPLES: int = 2
## Readbacks while the effect is up (frames after its first drawn frame).
const DURING_FRAMES: Array[int] = [0, 3]
## A pixel counts as changed when any channel moved by more than this.
const DELTA: float = 0.08
## Changed pixels above the control (and this share of the box) = on screen.
const MIN_CHANGED: int = 40
const MIN_SHARE: float = 0.01
## Test hook: probe on every platform (default: Android only).
static var force: bool = false

static func wanted() -> bool:
	return force or OS.has_feature("android")

## Starts one sample for `overlay` when samples are left and none is running.
static func watch(world: Node, overlay: Node2D) -> void:
	if not wanted() or world == null or not is_instance_valid(overlay): return
	if bool(world.get("_critical_probe_running")) or int(world.get("critical_effect_probe_started")) >= SAMPLES: return
	if DisplayServer.get_name() == "headless": return
	world.set("_critical_probe_running", true)
	world.set("critical_effect_probe_started", int(world.get("critical_effect_probe_started")) + 1)
	_sample(world, overlay)

static func _sample(world: Node, overlay: Node2D) -> void:
	var root: Viewport = world.get_viewport()
	var row: Dictionary = {"sprite": int(overlay.reference_bank_status.get("source_actor_id", -1)),
		"consumer": str(overlay._reference_overlay_parent.get("consumer", "")), "cooked": overlay._cooked != null}
	row.merge(describe(world, overlay), true)
	var during: Array = []
	var box := Rect2i()
	var first_drawn: int = -1
	var frame: int = 0
	# Up to ~2 s for its first drawn frame, then the chosen frames after it.
	while frame < 120 and is_instance_valid(overlay) and not overlay.is_queued_for_deletion():
		await RenderingServer.frame_post_draw
		frame += 1
		if not is_instance_valid(overlay) or not is_instance_valid(world): break
		if first_drawn < 0:
			if int(overlay.get("feedback_drawn_frames")) <= 0: continue
			first_drawn = frame
		var offset: int = frame - first_drawn
		if not (offset in DURING_FRAMES):
			if offset > DURING_FRAMES.back(): break
			continue
		var started: int = FRAME_HITCH.now()
		var image: Image = root.get_texture().get_image()
		var now_box: Rect2i = screen_box(overlay, image.get_size())
		FRAME_HITCH.detail("diag.crit_probe", started)
		if not now_box.has_area(): continue
		box = now_box if not box.has_area() else box.merge(now_box)
		during.append(image)
	row["first_drawn_frame"] = first_drawn
	if during.is_empty() or not box.has_area():
		row["verdict"] = "no_drawn_frame" if first_drawn < 0 else "off_screen"
		_finish(world, row)
		return
	# The same box once the effect has gone (it lives well under 2 s).
	var waited: int = 0
	while is_instance_valid(overlay) and not overlay.is_queued_for_deletion() and waited < 180:
		await RenderingServer.frame_post_draw
		waited += 1
	await RenderingServer.frame_post_draw
	if not is_instance_valid(world):
		return
	var started_after: int = FRAME_HITCH.now()
	var after: Image = root.get_texture().get_image()
	FRAME_HITCH.detail("diag.crit_probe", started_after)
	var size: Vector2i = after.get_size()
	box = box.intersection(Rect2i(Vector2i.ZERO, size))
	var control: Rect2i = control_box(box, size)
	var best: int = -1
	var best_noise: int = 0
	for image: Image in during:
		var hit: int = changed(image, after, box)
		var noise: int = changed(image, after, control) if control.has_area() else 0
		if hit - noise > best - best_noise:
			best = hit
			best_noise = noise
	row["screen"] = [size.x, size.y]
	row["box"] = [box.position.x, box.position.y, box.size.x, box.size.y]
	row["changed"] = best
	row["control_changed"] = best_noise
	row["area"] = box.get_area()
	var shown: bool = best - best_noise >= maxi(MIN_CHANGED, int(box.get_area() * MIN_SHARE))
	row["verdict"] = "on_screen" if shown else "blank"
	_finish(world, row)

static func _finish(world: Node, row: Dictionary) -> void:
	if not is_instance_valid(world): return
	world.set("_critical_probe_running", false)
	var rows: Array = world.get("critical_effect_probe_rows")
	rows.append(row)
	BOOT_LOG.mark("crit_probe", row)
	if row.verdict == "blank":
		world.set("critical_effect_gpu_blank", int(world.get("critical_effect_gpu_blank")) + 1)
		world.call("_report_missing_critical_effect", "화면에 픽셀이 나오지 않음 (원본 %d, %s)" % [int(row.sprite), str(row.get("draw", ""))])

## Pixels of `box` where any channel differs by more than DELTA.
static func changed(a: Image, b: Image, box: Rect2i) -> int:
	var count: int = 0
	for y: int in range(box.position.y, box.end.y):
		for x: int in range(box.position.x, box.end.x):
			var p: Color = a.get_pixel(x, y)
			var q: Color = b.get_pixel(x, y)
			if absf(p.r - q.r) > DELTA or absf(p.g - q.g) > DELTA or absf(p.b - q.b) > DELTA: count += 1
	return count

## A box of the same size away from the effect (the other half of the screen).
static func control_box(box: Rect2i, size: Vector2i) -> Rect2i:
	var x: int = 8 if box.get_center().x > size.x / 2 else size.x - box.size.x - 8
	var y: int = 8 if box.get_center().y > size.y / 2 else size.y - box.size.y - 8
	return Rect2i(Vector2i(maxi(0, x), maxi(0, y)), box.size).intersection(Rect2i(Vector2i.ZERO, size))

static func _sprites(overlay: Node2D) -> Array:
	var out: Array = []
	for value: Variant in overlay._layers + overlay._cooked_sprites + overlay._effect_nodes.values() + overlay._composite_nodes.values():
		var sprite: Sprite2D = value as Sprite2D
		if sprite != null and is_instance_valid(sprite) and sprite.texture != null and sprite.is_visible_in_tree(): out.append(sprite)
	return out

## The effect's box in root render-target pixels (the picture get_image reads).
static func screen_box(overlay: Node2D, size: Vector2i) -> Rect2i:
	var bounds := Rect2()
	for sprite: Sprite2D in _sprites(overlay):
		var viewport: Viewport = sprite.get_viewport()
		var screen: Transform2D = viewport.get_stretch_transform() * viewport.global_canvas_transform * sprite.get_canvas_transform() * sprite.get_global_transform()
		var rect: Rect2 = screen * sprite.get_rect()
		if rect.has_area(): bounds = bounds.merge(rect) if bounds.has_area() else rect
	if not bounds.has_area(): return Rect2i()
	var start: Vector2i = Vector2i(bounds.position.floor())
	return Rect2i(start, Vector2i(bounds.end.ceil()) - start).intersection(Rect2i(Vector2i.ZERO, size))

## How the effect is drawn: one short "draw" line plus per-sprite rows.
static func describe(world: Node, overlay: Node2D) -> Dictionary:
	var scale: Node = world.get_node_or_null("WorldRenderScale")
	var scaled: bool = scale != null and bool(scale.get("active"))
	var root: Viewport = world.get_viewport()
	var rows: Array = []
	var kinds: Dictionary = {}
	for sprite: Sprite2D in _sprites(overlay).slice(0, 6):
		var info: Dictionary = sprite_info(sprite, root, scale)
		rows.append(info)
		kinds[str(info.material)] = true
	return {"render_scale": scaled, "renderer": RenderingServer.get_current_rendering_driver_name(),
		"adapter": RenderingServer.get_video_adapter_name(), "sprites": rows,
		"draw": ",".join(kinds.keys()) + (" · SubViewport" if scaled else "")}

static func material_name(material: Material) -> String:
	if material == null: return "none"
	if material is CanvasItemMaterial:
		return "canvas_blend_%d" % int((material as CanvasItemMaterial).blend_mode)
	if material is ShaderMaterial:
		var shader: Shader = (material as ShaderMaterial).shader
		var code: String = shader.code if shader != null else ""
		var mode: String = ""
		for word: String in ["blend_add", "blend_sub", "blend_mul", "blend_premul_alpha", "blend_disabled", "blend_mix"]:
			if code.contains(word): mode = word
		var screen: String = "+screen" if code.contains("hint_screen_texture") else ""
		return "shader_" + (mode if not mode.is_empty() else "mix") + screen
	return material.get_class()

static func sprite_info(sprite: Sprite2D, root: Viewport, scale: Node) -> Dictionary:
	var texture: Texture2D = sprite.texture
	var layers: int = sprite.visibility_layer
	var chain_ok_root: bool = true
	var chain_ok_scaled: bool = true
	var root_mask: int = root.canvas_cull_mask
	var sub: Viewport = scale.get("viewport") if scale != null and bool(scale.get("active")) else null
	var sub_mask: int = sub.canvas_cull_mask if sub != null else 0
	var node: Node = sprite
	var top_level: bool = false
	var back_buffer: bool = false
	while node is CanvasItem:
		var item: CanvasItem = node as CanvasItem
		if item.top_level: top_level = true
		if (item.visibility_layer & root_mask) == 0: chain_ok_root = false
		if sub == null or (item.visibility_layer & sub_mask) == 0: chain_ok_scaled = false
		node = node.get_parent()
	for child: Node in sprite.get_children():
		if child is BackBufferCopy: back_buffer = (child as BackBufferCopy).copy_mode != BackBufferCopy.COPY_MODE_DISABLED or back_buffer
	var layer: CanvasLayer = sprite.get_canvas_layer_node()
	var material: Material = sprite.material
	var parent: CanvasItem = sprite.get_parent() as CanvasItem
	if material == null and sprite.use_parent_material and parent != null: material = parent.material
	return {"material": material_name(material), "texture": texture.get_class() if texture != null else "",
		"tex_size": [texture.get_width(), texture.get_height()] if texture != null else [],
		"z": sprite.z_index, "z_rel": sprite.z_as_relative, "layer": layer.layer if layer != null else 0,
		"vis": layers, "top_level": top_level, "root_draws": chain_ok_root, "scaled_draws": chain_ok_scaled,
		"back_buffer": back_buffer, "a": snappedf(sprite.modulate.a * sprite.self_modulate.a, 0.01),
		"region": sprite.region_enabled, "light_mask": sprite.light_mask, "clip": sprite.clip_children}
