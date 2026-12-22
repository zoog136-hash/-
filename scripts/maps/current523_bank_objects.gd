extends Node2D
## 523 map objects (the S32 tail's sprite records: buildings, trees, props)
## drawn from the installed 523 SP2 bank, the same source that draws actors.
##
## Each record names a client sprite ID and a raw map point. The sprite's own
## declared action 3 (the map display action every Aden object declares;
## else 0, else its lowest action) plays looping in stored direction 0; a
## sprite without actions shows its client static picture. Layers keep the
## bank's order and offsets; layers with source attributes use the shared
## playback policy (hidden in strict mode, as for actors).
##
## Drop-in for current523_static_spr.gd: configure / refresh / metrics.
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const BANK = preload("res://scripts/resources/reference_sp2_bank.gd")
const POLICY = preload("res://scripts/animation/source_playback_policy.gd")
const PRESENTATION = preload("res://scripts/animation/source_presentation_policy.gd")
const SCOPE := "current523_map_objects"
const ACTION_PREFERENCE := [3, 0]
const MAX_DRAWN := 1024
const MAX_SPRITES := 512
const TEXTURE_BUDGET_BYTES := 96 * 1024 * 1024
## A teleport/map entry showed every new object sprite in one refresh: the
## phone-class run recorded map.object_refresh 932-1357 ms (10 cold bank loads
## of up to 424 ms) inside one "지도 그리기" frame. The field renderer sets this
## per-refresh load budget: once it is spent, remaining new sprites wait for
## the next frame's refresh (objects appear a few frames later, none is
## dropped, and an already loaded sprite is never delayed). -1 = load all.
const FRAME_SPRITE_LOAD_BUDGET_USEC := 12000
var sprite_load_budget_usec: int = -1
## With a load budget (the field renderer), cold sprite banks are prepared on
## worker threads (reference_sp2_bank.background_loading): a sprite whose
## inputs are not ready yet waits like a budget-deferred one, and the waiting
## refresh repeats only once a worker result arrived.
const LOADER = preload("res://scripts/resources/sp2_background_loader.gd")
var _waiting_serial: int = -1
## Input keys each deferred sprite waits for (reference_sp2_bank.background_wait).
## While one of them is still being prepared, or the loader has no free slot
## for the ones not started yet, another load_bank attempt can only defer
## again: the bank keeps scenery waiting while the loader is busy. Such an
## attempt re-validated the whole bank (~0.1-0.4 ms) on every worker result of
## any caller; the phone-setting boss run made 3,053 of them (355 ms, 29177 x399,
## 29179 x376), 97% with all slots taken by monster, NPC and AI user inputs.
var _sprite_waits: Dictionary = {}
var _deferred_ids: Dictionary = {}
var _malformed: int = 0
## Static picture IDs whose own attributes were found (see _resolve_static_attributes).
var _static_checked: Dictionary = {}
var _pending_refresh: bool = false

var problem: String = ""
var coordinates: RefCounted
var manifest_path: String = ""
var manifest_sha256: String = ""
var _mode: String = "strict"
var _bank: BANK = BANK.new()
var _sprites: Dictionary = {}
var _textures: Dictionary = {}
var _texture_bytes: int = 0
var _records: Array[Dictionary] = []
var _nodes: Array[Node2D] = []
## Record key of each holder in _nodes, and key -> [holder, shown sprite, mode].
var _node_keys: Array[Vector4] = []
var _holders: Dictionary = {}
# Source-order holders stay authoritative. This bounded index only avoids
# visiting static placements on every tick; clocks and redraw order are kept.
var _placement_sprite_ids: Dictionary = {}
var _animation_ids: Array = []
var _animated_nodes: Array[Node2D] = []
var _clock: float = 0.0
var _stats: Dictionary = {}
## Per-second CPU on the phone (523.545, 8 fps): map_objects 174 ms, i.e.
## every frame re-sampled and re-laid out every animated placement of the 25
## visible chunks, most of them off screen. Two bounds (approved ~90% quality):
## - the engine tick advances the shared clock at most ANIMATION_HZ times per
##   second (the elapsed time is carried, so the clock and frame choice stay
##   exact at each update, only drawn less often at 30 fps);
## - only placements whose drawn bounds meet the camera view grown by
##   CULL_MARGIN advance. The list is rebuilt when the view has moved more
##   than CULL_MARGIN - CULL_KEEP px, the animated set changed or a refresh
##   ran. A culled placement keeps its last frame until it comes back into
##   view, where its next update shows the clock's frame at once.
## Without a viewport (tools, tests out of the tree) every placement advances.
const ANIMATION_HZ: float = 15.0
const CULL_MARGIN: float = 160.0
const CULL_KEEP: float = 96.0
var offscreen_culling: bool = true
var animation_step: float = 1.0 / ANIMATION_HZ
var _tick_carry: float = 0.0
var _cull_view := Rect2()
var _shown_animated: Array[Node2D] = []

## The bank selection the resource pack installer wrote, or {}.
static func bank_selection() -> Dictionary:
	var options: Dictionary = preload("res://scripts/resources/current523_source_bank.gd").options()
	if not options.get("ok", false): return {}
	var value: Dictionary = options.get("options", {})
	if str(value.get("manifest_path", "")).is_empty() or not BANK.valid_sha(value.get("manifest_sha256")): return {}
	return {"manifest_path":str(value.manifest_path),"manifest_sha256":str(value.manifest_sha256)}

func configure(selection: Dictionary, mapping: RefCounted) -> bool:
	if mapping == null or not bool(mapping.get("valid")):
		problem = "523 지도 좌표계가 유효하지 않습니다."; return false
	manifest_path = str(selection.get("manifest_path", ""))
	manifest_sha256 = str(selection.get("manifest_sha256", ""))
	if manifest_path.is_empty() or not FileAccess.file_exists(manifest_path) or not BANK.valid_sha(manifest_sha256):
		problem = "523 그림 은행이 설치되어 있지 않습니다."; return false
	coordinates = mapping
	_mode = POLICY.mode(manifest_path.get_base_dir())
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Same own presentation layer as the static SPR renderer it replaces.
	z_index = int(preload("res://scripts/maps/current523_static_spr.gd").DEFAULTS.layer)
	set_process(true)
	return true

## Lays out `records` in their dense source order. A holder already showing
## the same record (sprite ID, raw point and occurrence) with the same loaded
## sprite and mode is kept as it is; only new or changed records are shown
## again (user report 2026-11-20: while running into new ground every visible
## record was re-laid out on each refresh, and a refresh repeats each time a
## worker delivers a sprite, a stall about every 0.25 s on the phone).
func refresh(records: Array[Dictionary], malformed: int = 0) -> void:
	var started: int = FRAME_HITCH.now()
	_records = records
	_malformed = malformed
	_pending_refresh = false
	var load_spent: int = 0
	var deferred: int = 0
	_placement_sprite_ids.clear()
	_animation_ids.clear()
	_animated_nodes.clear()
	_shown_animated.clear()
	_cull_view = Rect2()
	var created: int = 0
	var reused: int = 0
	var trimmed: int = 0
	var drawn: int = 0
	var unresolved: Dictionary = {}
	_deferred_ids.clear()
	# The state of one sprite ID is the same for all its records: ask once.
	# null = waits for a later refresh, else the sprite record.
	var by_id: Dictionary = {}
	var needs_static: bool = false
	var rows: Array[Dictionary] = []
	for row: Dictionary in records:
		if rows.size() >= MAX_DRAWN: break
		var id: int = int(row.sprite_id)
		if not by_id.has(id):
			var state: Variant = null
			if sprite_load_budget_usec >= 0 and not _sprites.has(id):
				if _inputs_waiting(id): FRAME_HITCH.count("map.object_sprite_wait_skipped")
				elif load_spent < sprite_load_budget_usec:
					var load_started: int = Time.get_ticks_usec()
					var loading: Dictionary = _sprite(id)
					load_spent += Time.get_ticks_usec() - load_started
					if not loading.get("background_pending", false): state = loading
			else: state = _sprite(id)
			by_id[id] = state
			if state == null: _deferred_ids[id] = true
			elif not state.ok: unresolved[str(row.sprite_id)] = state.get("error", "unresolved")
			else:
				_placement_sprite_ids[id] = true
				if state.has("static_declaration") and not state.has("own_attributes") and not _static_checked.has(id): needs_static = true
		var sprite: Variant = by_id[id]
		if sprite == null: deferred += 1
		elif sprite.ok: rows.append(row)
	if needs_static:
		var entries: Array = []
		for row: Dictionary in rows: entries.append([row, by_id[int(row.sprite_id)]])
		_resolve_static_attributes(entries, deferred == 0)
		for entry: Array in entries: by_id[int(entry[0].sprite_id)] = entry[1]
	# Holders by record: sprite ID, raw point and occurrence (duplicates keep
	# their order). A listed record keeps its holder; holders of records no
	# longer listed are reused for new records (bounded allocation), then the
	# rest are detached.
	var previous: Dictionary = _holders
	var next: Dictionary = {}
	var keys: Array[Vector4] = []
	var seen: Dictionary = {}
	for row: Dictionary in rows:
		var key := Vector4(row.sprite_id, row.raw_x, row.raw_y, 0.0)
		var occurrence: int = int(seen.get(key, 0))
		seen[key] = occurrence + 1
		key.w = occurrence
		keys.append(key)
		var held: Variant = previous.get(key)
		if held != null and is_instance_valid(held[0]): next[key] = held
	var pool: Array[Node2D] = []
	if next.size() < _nodes.size():
		for index: int in _nodes.size():
			var node: Node2D = _nodes[index]
			if is_instance_valid(node) and node.get_parent() == self and not next.has(_node_keys[index]): pool.append(node)
	var next_nodes: Array[Node2D] = []
	var pool_at: int = 0
	var kept: int = 0
	for index: int in rows.size():
		var row: Dictionary = rows[index]
		var sprite: Dictionary = by_id[int(row.sprite_id)]
		var key: Vector4 = keys[index]
		var held: Variant = next.get(key)
		var node: Node2D
		if held != null:
			node = held[0]
			reused += 1
		else:
			if pool_at < pool.size():
				node = pool[pool_at]
				pool_at += 1
				reused += 1
			else:
				node = Node2D.new()
				add_child(node)
				created += 1
			node.set_meta("sprite_id", int(row.sprite_id))
			held = [node, null, ""]
			next[key] = held
		next_nodes.append(node)
		var point: Vector2 = coordinates.to_world(Vector2(row.raw_x, row.raw_y), false)
		if node.position != point: node.position = point
		if held[1] is Dictionary and is_same(held[1], sprite) and held[2] == _mode: kept += 1
		else:
			# A new record, a replaced sprite record or another playback mode
			# shows frame zero again; a kept one keeps its current frame.
			held[1] = sprite
			held[2] = _mode
			node.set_meta("frame", -1)
			node.set_meta("shown_sprite", sprite)
			_show(node, sprite, 0)
		drawn += 1
	_holders = next
	_node_keys = keys
	FRAME_HITCH.count("map.object_holders_kept", kept)
	# Unused holders are detached at once (never drawn again).
	for index: int in range(pool_at, pool.size()):
		remove_child(pool[index])
		pool[index].queue_free()
		trimmed += 1
	# Children follow the dense source order (draw order).
	for index: int in next_nodes.size():
		if next_nodes[index].get_index() != index: move_child(next_nodes[index], index)
	_nodes = next_nodes
	FRAME_HITCH.count("map.object_holders_created", created)
	FRAME_HITCH.count("map.object_holders_reused", reused)
	FRAME_HITCH.count("map.object_holders_trimmed", trimmed)
	_waiting_serial = LOADER.serial if deferred > 0 and LOADER.busy() else -1
	if deferred > 0:
		_pending_refresh = true
		FRAME_HITCH.count("map.object_sprites_deferred", deferred)
	_stats = {"policy":"OWN_BANK_ACTION3_DIRECTION0_LOOP_V1","raw_records":records.size(),"malformed_tails":malformed,"drawn_records":drawn,"unresolved_records":records.size() - drawn - deferred,"unresolved_source_ids":unresolved,"cached_sprites":_sprites.size(),"texture_bytes":_texture_bytes,"playback_mode":_mode,"native_M_placement_action_timing_verified":false}
	if sprite_load_budget_usec >= 0: _stats["deferred_records"] = deferred
	FRAME_HITCH.detail("map.object_refresh", started)

## Own draw attributes of client static pictures (device report 2026-12-06,
## 신념의 탑 1층 32871,32862: opaque white/lavender mist, pink spikes and a
## red hand by the boss stairs). The bank's static picture branch keeps no
## SPR104 field, so a static picture was drawn as plain opaque pixels. The
## native no-action branch still draws the picture with its own104 field, and
## those pictures are typically the "_mu" multiply half of an effect placed at
## the same point: 21371 (list_21.spr:8339, attr 128) is the clothes layer of
## the 21370 glow effect (attr 8), both in the same S32 tail record pair.
## A static picture takes the own104 attributes that a co-located action
## sprite's loaded frames declare for it as a clothes layer with the very same
## literal declaration (source file and line). Without such a declaration the
## picture is drawn as before. Checked once per sprite ID (per refresh until
## every co-located sprite has loaded), never per frame.
func _resolve_static_attributes(entries: Array, complete: bool = true) -> void:
	var pending: Array = []
	for entry: Array in entries:
		var sprite: Dictionary = entry[1]
		if sprite.has("static_declaration") and not sprite.has("own_attributes") and not _static_checked.has(int(entry[0].sprite_id)): pending.append(entry)
	if pending.is_empty(): return
	var by_point: Dictionary = {}
	for entry: Array in entries:
		var point: String = "%s:%s" % [str(entry[0].raw_x), str(entry[0].raw_y)]
		if not by_point.has(point): by_point[point] = []
		(by_point[point] as Array).append(entry[1])
	var resolved: Dictionary = {}
	for entry: Array in pending:
		var id: int = int(entry[0].sprite_id)
		if resolved.has(id): continue
		var point: String = "%s:%s" % [str(entry[0].raw_x), str(entry[0].raw_y)]
		for other: Dictionary in by_point[point]:
			if other.has("static_declaration"): continue
			var found: Dictionary = static_layer_declaration(other, id, entry[1].static_declaration)
			if found.is_empty(): continue
			var sprite: Dictionary = (entry[1] as Dictionary).duplicate()
			var layers: Array = []
			for layer: Dictionary in sprite.frames[0].layers:
				var shown: Dictionary = layer.duplicate()
				if shown.get("kind") == "body" and int(shown.get("source_sprite_id", -1)) == id: shown.merge(found, true)
				layers.append(shown)
			sprite.frames = [{"layers":layers,"duration":0.0}]
			sprite["own_attributes"] = found
			resolved[id] = sprite
			_sprites[id] = sprite
			_static_checked[id] = true
			FRAME_HITCH.count("map.object_static_attributes")
			break
	# With every listed sprite loaded, an unmatched static picture keeps its
	# plain draw and is not looked at again (no rescans on later refreshes).
	if complete:
		for entry: Array in pending: _static_checked[int(entry[0].sprite_id)] = true
	if resolved.is_empty(): return
	for entry: Array in entries:
		var id: int = int(entry[0].sprite_id)
		if resolved.has(id): entry[1] = resolved[id]

## The own104 attribute fields a loaded action sprite declares for `id` as a
## clothes (effect) layer whose literal declaration is `declaration`, or {}.
static func static_layer_declaration(sprite: Dictionary, id: int, declaration: Variant) -> Dictionary:
	if not declaration is Dictionary or declaration.get("alias_target") != null or not declaration.get("source_file") is String: return {}
	for frame: Variant in sprite.get("frames", []):
		if not frame is Dictionary: continue
		for layer: Variant in frame.get("effect_layers", []):
			if not layer is Dictionary or layer.has("client_null") or int(layer.get("source_sprite_id", -1)) != id: continue
			var path: Variant = layer.get("source_attribute_declarations")
			if not path is Array or (path as Array).size() != 1 or not path[0] is Dictionary: continue
			var own: Dictionary = path[0]
			if int(own.get("sprite_id", -1)) != id or str(own.get("source_file", "")) != str(declaration.source_file) or int(own.get("source_line", -1)) != int(declaration.get("source_line", -2)): continue
			if not layer.get("source_attributes") is Array: continue
			return {"source_attributes":(layer.source_attributes as Array).duplicate(),"source_attributes_unresolved":bool(layer.get("source_attributes_unresolved", false)),
				"source_attribute_declarations":(path as Array).duplicate(true),"source_attribute_projection":layer.get("source_attribute_projection", {})}
	return {}

func metrics() -> Dictionary:
	return _stats.duplicate(true)

func _sprite(id: int) -> Dictionary:
	if _sprites.has(id): return _sprites[id]
	if _sprites.size() >= MAX_SPRITES: return {"ok":false,"error":"map_object_sprite_cache_full"}
	var started: int = FRAME_HITCH.now()
	# Input preparation only (LOADER.inputs_on(): also on Android, where the
	# worker role builds stay off); this plain load_bank never builds roles on
	# workers. The phone recorded map.object_sprite_load 846 ms here when it
	# read, hashed, parsed and packed a new object's members synchronously.
	BANK.background_loading = sprite_load_budget_usec >= 0 and LOADER.inputs_on()
	_bank.defer_running_inputs = BANK.background_loading
	var result: Dictionary = _load_sprite(id)
	BANK.background_loading = false
	FRAME_HITCH.detail("map.object_sprite_load", started)
	if result.get("background_pending", false):
		# Not a result: asked again after its worker tasks finished.
		FRAME_HITCH.count("map.object_sprite_background_wait")
		_sprite_waits[id] = BANK.background_wait.duplicate()
		return result
	_sprite_waits.erase(id)
	FRAME_HITCH.count("map.object_sprite_loads")
	_sprites[id] = result
	return result

## True while a deferred sprite's next load_bank attempt is sure to defer again:
## one of its inputs is still being prepared, or no loader slot is free to
## start the rest.
func _inputs_waiting(id: int) -> bool:
	var waits: Variant = _sprite_waits.get(id)
	if not waits is Array or not LOADER.inputs_on(): return false
	if (waits as Array).is_empty(): return false
	return LOADER.full() or LOADER.pending(waits)

func _load_sprite(id: int) -> Dictionary:
	var actions: Array = ACTION_PREFERENCE.duplicate()
	var last_error: String = ""
	var index: int = 0
	while index < actions.size():
		var action: int = int(actions[index])
		index += 1
		var loaded: Dictionary = _bank.load_bank(manifest_path, manifest_sha256, id, {"idle":action}, {"idle":true}, SCOPE)
		if not loaded.get("ok", false):
			last_error = str(loaded.get("error", ""))
			if last_error == BANK.ROLE_DEFERRED: return {"ok":false,"error":last_error,"background_pending":true}
			if not last_error.begins_with("Exact source action record"): break
			if index == ACTION_PREFERENCE.size():
				# Neither display action: the sprite's other declared actions, lowest first.
				var declared: Variant = _bank.call("_actor_registry", "sprite:" + str(id))
				if declared is Dictionary:
					var others: Array = []
					for key: Variant in declared:
						if str(key).is_valid_int() and not int(str(key)) in actions: others.append(int(str(key)))
					others.sort()
					actions.append_array(others)
			continue
		var track: Dictionary = loaded.record.tracks.get("idle", {})
		var directions: Variant = track.get("directions")
		var frames: Array = directions[0] if directions is Array and not directions.is_empty() else []
		if frames.is_empty(): continue
		var total: float = 0.0
		# End time of each frame, so the shown frame is a binary search per
		# draw instead of re-reading every frame's duration (map objects:
		# ~2,000 duration reads per second while hunting).
		var ends: PackedFloat64Array = PackedFloat64Array()
		for frame: Dictionary in frames:
			total += PRESENTATION.duration(frame)
			ends.append(total)
		return {"ok":true,"action":action,"frames":frames,"total":total,"frame_ends":ends,"static":bool(track.get("static_pending_timing", false)) or total <= 0.0}
	# A sprite without actions: its client static picture.
	var picture: Dictionary = _bank.load_static(manifest_path, manifest_sha256, id)
	if picture.get("error", "") == BANK.ROLE_DEFERRED: return {"ok":false,"error":BANK.ROLE_DEFERRED,"background_pending":true}
	if picture.get("ok", false):
		return {"ok":true,"action":-1,"frames":[{"layers":picture.layers,"duration":0.0}],"total":0.0,"static":true,"static_declaration":picture.get("source_declaration",{})}
	return {"ok":false,"error":last_error if not last_error.is_empty() else str(picture.get("error", "map_object_source_absent"))}

func _frame_index(sprite: Dictionary) -> int:
	if sprite.static: return 0
	var time: float = fmod(_clock, sprite.total)
	var frames: Array = sprite.frames
	var ends: Variant = sprite.get("frame_ends")
	if ends is PackedFloat64Array and (ends as PackedFloat64Array).size() == frames.size():
		# First frame whose end is after `time` (same answer as the walk below:
		# time < length after subtracting earlier lengths <=> time < end).
		return mini((ends as PackedFloat64Array).bsearch(time, false), frames.size() - 1)
	for index: int in frames.size():
		var length: float = PRESENTATION.duration(frames[index])
		if time < length: return index
		time -= length
	return frames.size() - 1

func _texture(layer: Dictionary) -> Texture2D:
	var key: String = "%s:%d:%d" % [str(layer.get("member", "")), int(layer.get("group_bit", -1)), int(layer.get("frame_index", -1))]
	if _textures.has(key): return _textures[key]
	var rendered: Dictionary = _bank.render_layer(layer, true)
	if not rendered.get("ok", false) or rendered.get("empty", false): _textures[key] = null; return null
	var image: Image = rendered.image
	var bytes: int = image.get_width() * image.get_height() * 4
	if _texture_bytes + bytes > TEXTURE_BUDGET_BYTES: return null
	var started: int = FRAME_HITCH.now()
	var texture := ImageTexture.create_from_image(image)
	FRAME_HITCH.detail("map.object_texture_create", started)
	_textures[key] = texture
	_texture_bytes += bytes
	return texture

func _show(node: Node2D, sprite: Dictionary, index: int) -> void:
	if int(node.get_meta("frame")) == index: return
	node.set_meta("frame", index)
	FRAME_HITCH.count("map.object_frames_shown")
	var frame: Dictionary = sprite.frames[index]
	var order: int = 0
	var created: int = 0
	for layer: Dictionary in frame.get("layers", []):
		if layer.has("client_null"): continue
		var attributes: Array = layer.get("source_attributes", [])
		var style: Dictionary = {"enabled":true,"blend_mode":CanvasItemMaterial.BLEND_MODE_MIX,"alpha":1.0}
		if not attributes.is_empty() or bool(layer.get("source_attributes_unresolved", false)):
			style = POLICY.effect(attributes, _mode)
			if bool(layer.get("source_attributes_unresolved", false)) or not bool(style.get("enabled", false)): continue
		var texture: Texture2D = _texture(layer)
		if texture == null: continue
		# Placement-owned children keep source-visible order; no shared playback
		# nodes or high-water pool retains unused textures after a smaller frame.
		var picture: Sprite2D = node.get_child(order) as Sprite2D if order < node.get_child_count() else null
		if picture == null:
			picture = Sprite2D.new()
			node.add_child(picture)
			node.move_child(picture, order)
			created += 1
		picture.centered = false
		picture.texture = texture
		picture.position = Vector2.ZERO
		var offset: Variant = layer.get("offset", [0, 0])
		if offset is Array and offset.size() == 2: picture.position = Vector2(float(offset[0]), float(offset[1]))
		elif layer.has("member"):
			var rendered: Dictionary = _bank.render_layer(layer, false)
			if rendered.get("ok", false): picture.position = Vector2(rendered.offset)
		picture.z_index = -1 if layer.get("kind") == "shadow" else order
		if int(style.blend_mode) == CanvasItemMaterial.BLEND_MODE_MUL:
			picture.material = preload("res://scripts/animation/source_sp2_compositor.gd").multiply_material()
		elif int(style.blend_mode) != CanvasItemMaterial.BLEND_MODE_MIX:
			var material: CanvasItemMaterial = picture.material as CanvasItemMaterial
			if material == null:
				material = CanvasItemMaterial.new()
				picture.material = material
			material.blend_mode = int(style.blend_mode)
		else:
			picture.material = null
		picture.modulate = Color(1.0, 1.0, 1.0, float(style.alpha))
		order += 1
	# Detach before deferred deletion, including multiple updates in one frame.
	# Thus stale layers are neither reused nor drawn while deletion is queued.
	while node.get_child_count() > order:
		var unused: Node = node.get_child(node.get_child_count() - 1)
		node.remove_child(unused)
		unused.queue_free()
	FRAME_HITCH.count("map.object_layer_nodes_created", created)
	# Holder-local drawn bounds of this frame, for the off-screen cull.
	var bounds := Rect2()
	for index_child: int in order:
		var shown: Sprite2D = node.get_child(index_child) as Sprite2D
		var rect := Rect2(shown.position, shown.texture.get_size())
		bounds = rect if index_child == 0 else bounds.merge(rect)
	node.set_meta("bounds", bounds)

func _process(delta: float) -> void:
	var hitch_started: int = FRAME_HITCH.now()
	var hitch_nested: int = FRAME_HITCH.nested()
	_tick_carry += maxf(delta, 0.0)
	if _tick_carry + 0.0005 >= animation_step:
		var step: float = _tick_carry
		_tick_carry = 0.0
		_process_step(step)
	else:
		FRAME_HITCH.count("map.object_ticks_skipped")
	FRAME_HITCH.add_self("map_objects", hitch_started, hitch_nested)

## The camera view in this node's coordinates, or an empty rect without one.
func _local_view() -> Rect2:
	if not offscreen_culling or not is_inside_tree(): return Rect2()
	var screen: Rect2 = get_viewport_rect()
	if not screen.has_area(): return Rect2()
	var inverse: Transform2D = get_global_transform_with_canvas().affine_inverse()
	var view := Rect2(inverse * screen.position, Vector2.ZERO)
	for point: Vector2 in [Vector2(screen.end.x, screen.position.y), screen.end, Vector2(screen.position.x, screen.end.y)]:
		view = view.expand(inverse * point)
	return view

## The animated placements this update advances (all of them without a view).
func _advanced_nodes() -> Array[Node2D]:
	var view: Rect2 = _local_view()
	if not view.has_area(): return _animated_nodes
	if _cull_view.has_area() and _cull_view.encloses(view.grow(CULL_MARGIN - CULL_KEEP)): return _shown_animated
	var started: int = FRAME_HITCH.now()
	_cull_view = view.grow(CULL_MARGIN)
	_shown_animated.clear()
	for node: Node2D in _animated_nodes:
		var bounds: Variant = node.get_meta("bounds") if node.has_meta("bounds") else null
		if not bounds is Rect2 or _cull_view.intersects(Rect2(node.position + (bounds as Rect2).position, (bounds as Rect2).size).grow(1.0)):
			_shown_animated.append(node)
	FRAME_HITCH.count("map.object_cull_rebuilds")
	FRAME_HITCH.detail("map.object_cull", started)
	return _shown_animated

func _process_step(delta: float) -> void:
	_clock += maxf(delta, 0.0)
	# A refresh waiting only for worker results repeats once one arrived.
	if _pending_refresh and (_waiting_serial < 0 or LOADER.serial != _waiting_serial or not LOADER.busy()) and _retry_ready(): refresh(_records, _malformed)
	# Check the live cached record per visible source ID, including static IDs:
	# a replacement or static/animated transition must take effect this tick.
	var frames: Dictionary = {}
	for id: int in _placement_sprite_ids:
		var sprite: Dictionary = _sprites.get(id, {})
		if sprite.get("ok", false) and not sprite.static:
			frames[id] = _frame_index(sprite)
	var active_ids: Array = frames.keys()
	if active_ids != _animation_ids:
		_animation_ids = active_ids
		_animated_nodes.clear()
		_cull_view = Rect2()
		# Preserve dense source order, even for interleaved duplicate IDs.
		if not frames.is_empty():
			FRAME_HITCH.count("map.object_index_holders_scanned", _nodes.size())
			for node: Node2D in _nodes:
				if frames.has(int(node.get_meta("sprite_id"))): _animated_nodes.append(node)
	var advanced: Array[Node2D] = _advanced_nodes()
	for node: Node2D in advanced:
		var id: int = int(node.get_meta("sprite_id"))
		_show(node, _sprites[id], int(frames[id]))
	FRAME_HITCH.count("map.object_timeline_samples", frames.size())
	FRAME_HITCH.count("map.object_placements_visited", advanced.size())
	FRAME_HITCH.count("map.object_placements_culled", _animated_nodes.size() - advanced.size())
	FRAME_HITCH.count("map.object_sprite_states_checked", _placement_sprite_ids.size())

## A waiting refresh repeats once one of its deferred sprites can progress
## (a budget-deferred one always can).
func _retry_ready() -> bool:
	if _deferred_ids.is_empty(): return true
	for id: int in _deferred_ids:
		if not _inputs_waiting(id): return true
	FRAME_HITCH.count("map.object_refresh_wait_skipped")
	return false
