extends Node2D
class_name TwilightCombatVFX
signal source_frame_marker(sprite_id: String, source_frame: int)

## One drawing node, bounded reusable records. No per-hit nodes, tweens or RNG.
const FRAME_REGISTRATION = preload("res://scripts/animation/reviewed_frame_registration.gd")
const FRAME_HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const CAPACITY: int = 160
const VISUALS = preload("res://scripts/animation/impact_visuals.gd")
const FIELD_CAMERA = preload("res://scripts/maps/field_camera_scale.gd")
const SOURCE_ONLY = preload("res://scripts/animation/source_only_host_fx.gd")
const SOURCE_SPX = preload("res://scripts/animation/source_spx_player.gd")
var source_effects: Array[TwilightSourceSPXPlayer] = []
var source_csb_effects: Array[Node2D] = []
@export_range(0.0, 1.0, 0.05) var impact_intensity: float = 0.85
var active: Array[Dictionary] = []
var available: Array[Dictionary] = []
var high_water: int = 0
var emitted: int = 0
var detailed_draws: int = 0
var impact_visual_limit: int = CAPACITY
var impact_draws: int = 0
var source_result_visual: Callable
var source_head_result_visual: Callable
var show_result_titles: bool = true
var font: Font
var visuals = VISUALS.new()
var reduced_motion: bool = false
var detail_limit: int = VISUALS.DETAIL_LIMIT

func _init() -> void:
	for i: int in range(CAPACITY): available.append({})

func _ready() -> void:
	font = preload("res://assets/fonts/NotoSansKR.ttf")
	if not source_result_visual.is_valid(): visuals.prepare()
	set_process(false)

func _record(kind: String, point: Vector2, duration: float) -> Dictionary:
	var entry: Dictionary = available.pop_back() if not available.is_empty() else active.pop_front()
	entry.clear()
	entry.merge({"kind":kind, "point":point, "age":0.0, "duration":duration, "serial":emitted})
	active.append(entry)
	emitted += 1
	high_water = maxi(high_water, active.size())
	set_process(true)
	queue_redraw()
	return entry

## Main binds its original result renderer before entering the tree. Standalone
## presentation and validation scenes may still use the older drawing API.
func host_art_suppressed() -> bool:
	return source_result_visual.is_valid() or SOURCE_ONLY.active_for_world(get_parent())

func impact(point: Vector2, direction: Vector2, style: String, critical: bool = false) -> void:
	if host_art_suppressed(): return
	var entry: Dictionary = _record("impact", point, 0.22 if not critical else 0.30)
	entry.merge({"direction":direction.normalized(), "style":style, "family":VISUALS.family(style), "critical":critical})

## Screen-protection stand-in for an original hit/critical sprite the caller
## tried and could not draw (Android: the installed cooked pack has no track
## for it, raw SP2 decoding is off in play). The caller decides when the
## 523 original-only rule allows it; impact() above stays suppressed. This is
## TWILIGHT art, never an original-resource delivery.
func fallback_impact(point: Vector2, direction: Vector2, style: String, critical: bool = false) -> void:
	visuals.prepare()
	var entry: Dictionary = _record("impact", point, 0.22 if not critical else 0.30)
	entry.merge({"direction":direction.normalized(), "style":style, "family":VISUALS.family(style), "critical":critical, "fallback":true})

## The text heading ("Critical" / "결정타") of the newest critical number at
## `point`, for a critical whose original result sprite was not drawn. Text
## is outside the original-only art rule; its glow/shear stay suppressed with
## the host art. False when no such number is live or a heading is already up.
func critical_heading(point: Vector2) -> bool:
	var target: Dictionary = {}
	for index: int in range(active.size() - 1, -1, -1):
		var entry: Dictionary = active[index]
		if entry.kind != "number" or not bool(entry.critical): continue
		if (entry.point as Vector2).distance_squared_to(point) > 1.0: continue
		target = entry
		break
	if target.is_empty() or bool(target.caption) or bool(target.original_caption): return false
	for previous: Dictionary in active:
		if previous.kind != "number" or not bool(previous.get("caption",false)) or previous.title != target.title: continue
		if float(previous.age) < 0.11 and (previous.point as Vector2).distance_squared_to(point) < 576.0: return false
	target.caption = true
	target.critical_width = font.get_string_size(str(target.title), HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x if font != null else 0.0
	queue_redraw()
	return true

func number(point: Vector2, value: String, color: Color, critical: bool = false, final_blow: bool = false, align_above: bool = false) -> void:
	if value == "MISS" and not show_result_titles: return
	var result_visual: Callable = source_head_result_visual if align_above and source_head_result_visual.is_valid() else source_result_visual
	if value == "MISS" and result_visual.is_valid() and result_visual.call("miss",point): return
	var caption: bool = critical and show_result_titles
	var title: String = "결정타" if final_blow else "Critical"
	# Rapid multi-hits keep every number, but do not stack identical headings.
	if caption:
		for previous: Dictionary in active:
			if previous.kind != "number" or not bool(previous.get("caption",false)) or previous.title != title: continue
			if float(previous.age) < 0.11 and (previous.point as Vector2).distance_squared_to(point) < 576.0:
				caption = false
				break
	var caption_point: Vector2 = point - Vector2(0.0,21.0 * FIELD_CAMERA.text_scale()) if align_above else point
	var original_caption: bool = caption and result_visual.is_valid() and result_visual.call("final_blow" if final_blow else "critical",caption_point)
	var entry: Dictionary = _record("number", point, 0.65 if not critical else 0.8)
	var size: int = 25 if critical else 18
	var display: String = value.trim_prefix("CRIT ") if critical else value
	var width: float = font.get_string_size(display, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x if font != null else 0.0
	entry.merge({"host_art_suppressed":host_art_suppressed(), "text":value,
		"display":display, "color":color, "critical":critical, "caption":caption, "original_caption":original_caption,
		"width":width, "title":title, "critical_width":font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x if caption and not original_caption and font != null else 0.0})

func death_pose(point: Vector2, texture: Texture2D, scale_value: Vector2, offset: Vector2, frames: SpriteFrames = null, animation: String = "", registration_base_scale: Vector2 = Vector2.ZERO) -> void:
	var entry: Dictionary = _record("death", point, 0.8)
	entry.merge({"texture":texture, "scale":scale_value, "offset":offset})
	if registration_base_scale.x > 0.0 and registration_base_scale.y > 0.0: entry["registration_base_scale"] = registration_base_scale
	if frames != null and not animation.is_empty() and frames.has_animation(animation):
		entry["frames"] = frames
		entry["animation"] = animation
		var ticks: float = 0.0
		for index: int in range(frames.get_frame_count(animation)):
			ticks += frames.get_frame_duration(animation, index)
		# Play the source track at its declared speed. The old p*2 compressed
		# every death into .4s, dropping phases during ordinary slow rendering.
		var speed: float = frames.get_animation_speed(animation)
		entry["pose_duration"] = ticks / speed if speed > 0.0 and ticks > 0.0 else .4
		entry.duration = maxf(float(entry.duration), float(entry.pose_duration) + .15)
		if frames.has_meta("twilight_canvas_size"):
			# The live actor already normalizes sheets of different resolutions.
			# Preserve that displayed canvas when its death uses another sheet.
			entry["canvas_size"] = texture.get_size() * scale_value

static func _death_draw_geometry(entry: Dictionary, texture: Texture2D) -> Dictionary:
	if entry.has("frames") and entry.has("registration_base_scale"):
		var registered: Dictionary = FRAME_REGISTRATION.geometry(entry.frames, str(entry.animation), _death_frame_at_age(entry), entry.registration_base_scale)
		if not registered.is_empty(): return {"scale":registered.scale,"offset":registered.position,"texture_offset":registered.texture_offset}
	var scale_value: Vector2 = (entry.canvas_size as Vector2) / texture.get_size() if entry.has("canvas_size") else entry.scale
	return {"scale":scale_value,"offset":entry.offset,"texture_offset":Vector2.ZERO}

static func _death_draw_scale(entry: Dictionary, texture: Texture2D) -> Vector2:
	return _death_draw_geometry(entry, texture).scale

func ring(point: Vector2, radius: float, color: Color) -> void:
	if host_art_suppressed(): return
	var entry: Dictionary = _record("ring", point, 0.3)
	entry.merge({"radius":clampf(radius, 16, 150), "color":color})

func clear() -> void:
	for effect in source_effects:
		if is_instance_valid(effect): effect.queue_free()
	source_effects.clear()
	for effect in source_csb_effects:
		if is_instance_valid(effect): effect.queue_free()
	source_csb_effects.clear()
	for entry: Dictionary in active:
		entry.clear()
		available.append(entry)
	active.clear()
	detailed_draws = 0
	impact_draws = 0
	set_process(false)
	queue_redraw()

func source_skill_event(skill_id: String, phase: String, point: Vector2) -> bool:
	# Only an explicit, reviewed DB ID binding can opt in. Similar names and
	# SPX file IDs confer no identity. The private candidate manifest has none.
	var manifest := SOURCE_SPX.read_manifest()
	var binding: Dictionary = manifest.get("skill_bindings", {}).get(skill_id, {})
	if not bool(binding.get("approved", false)): return false
	var event: Dictionary = binding.get("events", {}).get(phase, {})
	if event.is_empty(): return false
	return play_source_effect(str(event.get("group", "")), str(event.get("action", "0")), point)

func _prune_source_effects() -> void:
	for index in range(source_effects.size()-1,-1,-1):
		if not is_instance_valid(source_effects[index]): source_effects.remove_at(index)
	for index in range(source_csb_effects.size()-1,-1,-1):
		if not is_instance_valid(source_csb_effects[index]): source_csb_effects.remove_at(index)

func play_source_effect(group: String, action: String, point: Vector2, preview: bool = false) -> bool:
	_prune_source_effects()
	if source_effects.size() >= 16: return false
	var effect := SOURCE_SPX.new()
	if not effect.configure(group, action, 0, preview):
		effect.free()
		return false
	add_child(effect)
	effect.global_position = point
	effect.play_source_audio = true
	effect.raw_source_marker.connect(func(id: String, frame: int): source_frame_marker.emit(id,frame))
	source_effects.append(effect)
	effect.play()
	return true

func play_source_csb(id: String, point: Vector2, preview: bool = false) -> bool:
	_prune_source_effects()
	var path := "res://data/external_spx/csb_effects.json"
	if not FileAccess.file_exists(path): return false
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not manifest is Dictionary: return false
	var entry: Dictionary = manifest.get(id, {})
	if entry.is_empty() or (not preview and not bool(entry.get("production_approved", false))): return false
	if source_csb_effects.size() >= 8: return false
	var resource := load(str(entry.scene)) as PackedScene
	if resource == null: return false
	var effect := resource.instantiate() as Node2D
	var animation := effect.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if animation == null: effect.free(); return false
	add_child(effect)
	effect.global_position = point
	animation.animation_finished.connect(func(_name: StringName): effect.queue_free(), CONNECT_ONE_SHOT)
	source_csb_effects.append(effect)
	animation.play("source")
	return true

func _process(delta: float) -> void:
	for i: int in range(active.size() - 1, -1, -1):
		var entry: Dictionary = active[i]
		entry.age += maxf(0.0, delta)
		if float(entry.age) >= float(entry.duration):
			active.remove_at(i)
			entry.clear()
			available.append(entry)
	queue_redraw()
	if active.is_empty(): set_process(false)

func _draw() -> void:
	if font == null: return
	var started: int=FRAME_HITCH.now()
	var nested_before: int=FRAME_HITCH.nested()
	# Canvas draw transforms do not change this Node2D world transform.
	detailed_draws = 0
	impact_draws = 0
	if active.is_empty():return
	var draw_inverse: Transform2D=get_global_transform().affine_inverse()
	var view: Rect2 = get_viewport_rect().grow(160)
	var canvas: Transform2D = get_global_transform_with_canvas()
	# Corpse/rings below impacts, all text above them; pool insertion order must
	# not let a later impact obscure an earlier damage number.
	for entry: Dictionary in active:
		var kind: String=str(entry.kind)
		if kind!="death" and kind!="ring":continue
		var point: Vector2 = draw_inverse * (entry.point as Vector2)
		if not view.has_point(canvas * point): continue
		var p: float = float(entry.age) / float(entry.duration)
		var alpha: float = 1.0 - p
		match kind:
			"death":
				var texture: Texture2D = entry.texture
				var lean: float = 0.0 if reduced_motion else minf(1.0, p * 2.0) * 1.3
				if entry.has("frames"):
					var frames: SpriteFrames = entry.frames
					var animation: String = entry.animation
					texture = frames.get_frame_texture(animation, _death_frame_at_age(entry))
					lean = 0.0
				var geometry: Dictionary = _death_draw_geometry(entry, texture)
				draw_set_transform(point + (geometry.offset as Vector2).rotated(lean), lean, geometry.scale)
				draw_texture(texture, -texture.get_size() * 0.5 + geometry.texture_offset, Color(1.0, 0.7, 0.65, alpha))
				draw_set_transform(Vector2.ZERO)
			"ring":
				var color: Color = entry.color
				color.a = alpha * 0.65
				draw_arc(point, float(entry.radius) * (0.6 + p * 0.4), 0, TAU, 32, color, 1.8, true)
	# Reserve detailed geometry for recent criticals first. Overflow retains a
	# compact contact mark; damage, text, projectile arrival and RNG are untouched.
	for priority: bool in [true, false]:
		for i: int in range(active.size() - 1, -1, -1):
			var entry: Dictionary = active[i]
			if str(entry.kind) != "impact" or bool(entry.critical) != priority: continue
			var point: Vector2 = draw_inverse * (entry.point as Vector2)
			if not view.has_point(canvas * point): continue
			if impact_draws >= impact_visual_limit: continue
			impact_draws += 1
			var detailed: bool = detailed_draws < detail_limit
			if detailed: detailed_draws += 1
			visuals.draw_impact(self, point, entry, detailed, impact_intensity)
	for entry: Dictionary in active:
		if str(entry.kind) != "number": continue
		var point: Vector2 = draw_inverse * (entry.point as Vector2)
		if view.has_point(canvas * point): _draw_number(point, entry)
	FRAME_HITCH.detail("vfx.draw",started)
	FRAME_HITCH.add_self("combat_vfx_draw",started,nested_before)

func _draw_number(point: Vector2, entry: Dictionary) -> void:
	var critical: bool = entry.critical
	var age: float = float(entry.age)
	var p: float = age / float(entry.duration)
	var size: int = 25 if critical else 18
	var text_value: String = entry.get("display", entry.text)
	var width: float = entry.width
	var alpha: float = minf(1.0, (1.0 - p) * 2.0)
	var color: Color = entry.color
	color.a *= alpha
	# Screen size and drift stay as at camera zoom 1.0 (field camera distance).
	var keep: float = FIELD_CAMERA.text_scale()
	point += Vector2((int(entry.serial) % 3 - 1) * 8.0, 0.0 if reduced_motion else -p * 35.0) * keep
	var scale_value: float = (1.0 if reduced_motion else VISUALS.number_scale(age, critical)) * keep
	draw_set_transform(point, 0.0, Vector2.ONE * scale_value)
	var baseline: Vector2 = Vector2(-width * 0.5, 0.0)
	draw_string_outline(font, baseline, text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0.025, 0.025, 0.03, color.a))
	draw_string(font, baseline, text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	draw_set_transform(Vector2.ZERO)

	if not bool(entry.get("caption", false)) or bool(entry.get("original_caption",false)): return
	var title_point: Vector2 = point + Vector2(0.0, -27.0) * keep
	var title_width: float = float(entry.critical_width)
	var host_art: bool = not bool(entry.get("host_art_suppressed",false))
	if host_art:
		visuals.halo(self, title_point + Vector2(0.0, -8.0) * keep, Vector2(title_width * 1.8, 42.0) * keep, Color(1.0, 0.72, 0.24, alpha * 0.65 * impact_intensity))
	# Shear just the heading; normal numbers, MISS and healing keep their color.
	draw_set_transform_matrix(Transform2D(Vector2(scale_value, 0.0), Vector2(-0.16 * scale_value if host_art else 0.0, scale_value), title_point))
	var title_base: Vector2 = Vector2(-title_width * 0.5, 0.0)
	var title: String = entry.title
	draw_string_outline(font, title_base, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, 5, Color(0.18, 0.055, 0.01, alpha))
	if host_art: draw_string_outline(font, title_base, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, 2, Color(1.0, 0.48, 0.10, alpha))
	draw_string(font, title_base, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color(1.0, 0.91, 0.53, alpha))
	draw_set_transform(Vector2.ZERO)

static func _death_frame_at_age(entry: Dictionary) -> int:
	return _death_frame(entry.frames, str(entry.animation), float(entry.age) / maxf(.001, float(entry.pose_duration)))

static func _death_frame(frames: SpriteFrames, animation: String, progress: float) -> int:
	# Authored death tracks can contain unequal frame ticks just like attacks.
	var count: int = frames.get_frame_count(animation)
	var duration: float = 0.0
	for index: int in range(count): duration += frames.get_frame_duration(animation, index)
	var point: float = clampf(progress, 0.0, 1.0) * duration
	for index: int in range(count):
		point -= frames.get_frame_duration(animation, index)
		if point < 0.0: return index
	return maxi(0, count - 1)
