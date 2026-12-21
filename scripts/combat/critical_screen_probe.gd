extends RefCounted
## Phone 2026-12-08 (seventh critical report, OTA ~523.1335): "크리티컬 여전히
## 안 나오고". Every desktop GL check draws the effect, and the game's own
## "drawn" count (original_source_preview.note_feedback_drawn) is node state
## only: a visible, textured, on-screen sprite. When the phone GPU puts no
## pixel on screen for that sprite, the game counted it drawn and said
## nothing. This probe asks the screen itself, on the device: for the first
## SAMPLES critical effects of a run, the final root picture (what the player
## sees: world render-scale SubViewport, HUD and all) is read back on a drawn
## frame of the effect, then the effect's sprites are hidden for exactly one
## frame and the picture is read again (then shown again: a one-frame blink
## of two effects per run). Inside the effect's screen box the pixels that
## differ are the effect's own; the target's hit reaction barely moves in one
## frame (a baseline taken after the effect ended counted ~600 such pixels).
## Few changed pixels = the effect put nothing on screen. A box of the same
## size away from it is the noise control. Each sample also records how the
## effect is drawn at that frame (material and blend, texture, z, canvas and
## visibility layers against the root and render-scale SubViewport masks,
## top-level, BackBufferCopy), so the phone report names the difference.
## Results: world.critical_effect_probe_rows, logcat/boot log "crit_probe",
## and the heartbeat fields of critical_fields(). A blank sample is told on the
## HUD like any other missing critical effect.
## Covered (523.1868 report, crit_blank 2/2 against 0 on 1854/1856): the root
## picture is the world under every CanvasLayer, so an effect drawn under an
## opaque window or HUD panel changes no root pixel and was told "blank" like
## an effect the GPU never drew. With the Android render scale the world is
## its own SubViewport picture (the effect sprites draw there, scaled_draws):
## the same shown/hidden pair is also read from it. Drawn in the world but not
## visible in the root picture = "covered": the effect was drawn, the UI hid
## it. It is counted apart (critical_effect_covered), says nothing on the HUD
## and gives its sample back (like off_screen). Blank now means the world
## picture lacks it as well.
const BOOT_LOG = preload("res://scripts/boot/boot_progress_log.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const SAMPLES: int = 2
## Effects looked at per run at most (an effect off camera or never drawn
## gives no verdict and does not use up a sample).
const ATTEMPTS: int = 6
## Shown/hidden readback pairs per sample, FRAMES_APART frames apart.
const PAIRS: int = 2
const FRAMES_APART: int = 3
## A pixel counts as changed when any channel moved by more than this.
const DELTA: float = 0.08
## Changed pixels above the control (and this share of the box) = on screen.
## The box is the effect sprites' own bounds: a drawn effect changed ~40% of
## it (desktop GL, 2996/7176); one frame of other motion inside it (damage
## number, hit reaction) changed ~3% (203/7176) with the effect culled.
const MIN_CHANGED: int = 60
const MIN_SHARE: float = 0.08
## Test hook: probe on every platform (default: Android only).
static var force: bool = false

static func wanted() -> bool:
	return force or OS.has_feature("android")

## Starts one sample for `overlay` when samples are left and none is running.
static func watch(world: Node, overlay: Node2D) -> void:
	if not wanted() or world == null or not is_instance_valid(overlay): return
	if bool(world.get("_critical_probe_running")) or int(world.get("critical_effect_probe_started")) >= SAMPLES: return
	if int(world.get("critical_effect_probe_attempts")) >= ATTEMPTS: return
	world.set("critical_effect_probe_attempts", int(world.get("critical_effect_probe_attempts")) + 1)
	if DisplayServer.get_name() == "headless": return
	world.set("_critical_probe_running", true)
	world.set("critical_effect_probe_started", int(world.get("critical_effect_probe_started")) + 1)
	_sample(world, overlay)

static func _sample(world: Node, overlay: Node2D) -> void:
	var root: Viewport = world.get_viewport()
	var row: Dictionary = {"sprite": int(overlay.reference_bank_status.get("source_actor_id", -1)),
		"consumer": str(overlay._reference_overlay_parent.get("consumer", "")), "cooked": overlay._cooked != null}
	var first_drawn: int = -1
	var frame: int = 0
	# Up to ~2 s for its first drawn frame.
	while frame < 120 and is_instance_valid(overlay) and not overlay.is_queued_for_deletion():
		await RenderingServer.frame_post_draw
		frame += 1
		if not is_instance_valid(overlay) or not is_instance_valid(world): break
		if int(overlay.get("feedback_drawn_frames")) > 0:
			first_drawn = frame
			break
	row["first_drawn_frame"] = first_drawn
	if first_drawn < 0:
		row.merge(describe(world, overlay) if is_instance_valid(overlay) else {}, false)
		row["verdict"] = "no_drawn_frame"
		_finish(world, row)
		return
	row.merge(describe(world, overlay), true)
	var best: int = -1
	var best_noise: int = 0
	var best_box := Rect2i()
	var size := Vector2i.ZERO
	# The same pair read from the world's own picture (render scale only).
	var world_view: Viewport = _world_viewport(world)
	var world_best: int = -1
	var world_noise: int = 0
	var world_area: int = 0
	for pair: int in PAIRS:
		if pair > 0:
			for i: int in FRAMES_APART: await RenderingServer.frame_post_draw
		if not is_instance_valid(world) or not is_instance_valid(overlay) or overlay.is_queued_for_deletion(): break
		var started: int = FRAME_HITCH.now()
		var shown: Image = root.get_texture().get_image()
		size = shown.get_size()
		var box: Rect2i = screen_box(overlay, size)
		if not box.has_area():
			FRAME_HITCH.detail("diag.crit_probe", started)
			continue
		var world_shown: Image = world_view.get_texture().get_image() if world_view != null else null
		var hidden_sprites: Array = []
		for sprite: Sprite2D in _sprites(overlay):
			sprite.visible = false
			hidden_sprites.append(sprite)
		FRAME_HITCH.detail("diag.crit_probe", started)
		await RenderingServer.frame_post_draw
		started = FRAME_HITCH.now()
		var without: Image = root.get_texture().get_image() if is_instance_valid(world) else null
		var world_without: Image = world_view.get_texture().get_image() if world_shown != null and is_instance_valid(world_view) else null
		for sprite: Variant in hidden_sprites:
			if is_instance_valid(sprite): (sprite as Sprite2D).visible = true
		FRAME_HITCH.detail("diag.crit_probe", started)
		if without == null or without.get_size() != size: break
		var control: Rect2i = control_box(box, size)
		var hit: int = changed(shown, without, box)
		var noise: int = changed(shown, without, control) if control.has_area() else 0
		if hit - noise > best - best_noise:
			best = hit
			best_noise = noise
			best_box = box
		if world_without != null and world_without.get_size() == world_shown.get_size():
			var world_box: Rect2i = scaled_box(box, size, world_shown.get_size())
			if world_box.has_area():
				var world_control: Rect2i = control_box(world_box, world_shown.get_size())
				var world_hit: int = changed(world_shown, world_without, world_box)
				var world_off: int = changed(world_shown, world_without, world_control) if world_control.has_area() else 0
				if world_hit - world_off > world_best - world_noise:
					world_best = world_hit
					world_noise = world_off
					world_area = world_box.get_area()
	if not is_instance_valid(world): return
	if not best_box.has_area():
		row["verdict"] = "off_screen"
		_finish(world, row)
		return
	row["screen"] = [size.x, size.y]
	row["box"] = [best_box.position.x, best_box.position.y, best_box.size.x, best_box.size.y]
	row["changed"] = best
	row["control_changed"] = best_noise
	row["area"] = best_box.get_area()
	var on_screen: bool = drawn(best, best_noise, best_box.get_area())
	if world_best >= 0:
		row["world_changed"] = world_best
		row["world_control_changed"] = world_noise
		row["world_area"] = world_area
	if on_screen: row["verdict"] = "on_screen"
	elif world_best >= 0 and drawn(world_best, world_noise, world_area): row["verdict"] = "covered"
	else: row["verdict"] = "blank"
	_finish(world, row)

## The on-screen rule of one readback pair: changed pixels above the control
## box, at least MIN_CHANGED and MIN_SHARE of the effect box.
static func drawn(hit: int, noise: int, area: int) -> bool:
	return hit - noise >= maxi(MIN_CHANGED, int(area * MIN_SHARE))

## The world SubViewport of the render scale while it draws the world (the
## effect sprites draw there, not in the root picture), else null.
static func _world_viewport(world: Node) -> Viewport:
	var scale: Node = world.get_node_or_null("WorldRenderScale")
	if scale == null or not bool(scale.get("active")): return null
	var view: Variant = scale.get("viewport")
	return view as Viewport if view is Viewport and is_instance_valid(view) else null

## `box` of a root picture of `from` pixels in a picture of `to` pixels: the
## world SubViewport is the root render target scaled by RENDER_SCALE
## (TwilightWorldRenderScale.sync), shown full size under the UI layers.
static func scaled_box(box: Rect2i, from: Vector2i, to: Vector2i) -> Rect2i:
	if from.x <= 0 or from.y <= 0: return Rect2i()
	var factor := Vector2(to) / Vector2(from)
	var start := Vector2i((Vector2(box.position) * factor).floor())
	var end := Vector2i((Vector2(box.end) * factor).ceil())
	return Rect2i(start, end - start).intersection(Rect2i(Vector2i.ZERO, to))

static func _finish(world: Node, row: Dictionary) -> void:
	if not is_instance_valid(world): return
	world.set("_critical_probe_running", false)
	if row.verdict in ["no_drawn_frame", "off_screen", "covered"]:
		world.set("critical_effect_probe_started", int(world.get("critical_effect_probe_started")) - 1)
	if row.verdict == "covered":
		world.set("critical_effect_covered", int(world.get("critical_effect_covered")) + 1)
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
	# A top-level item is drawn on the canvas itself: its scene parents'
	# layers do not apply (TwilightWorldRenderScale.follow_world).
	while node is CanvasItem:
		var item: CanvasItem = node as CanvasItem
		if (item.visibility_layer & root_mask) == 0: chain_ok_root = false
		if sub == null or (item.visibility_layer & sub_mask) == 0: chain_ok_scaled = false
		if item.top_level:
			top_level = true
			break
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
