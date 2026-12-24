extends Node2D
class_name Source523TownNpcBodies

signal name_coverage_changed(id: String, covered: bool)
## Visible bodies of the original 523 town NPCs placed by source523_town_npcs.gd
## (field.data.npc_spawn). Pixels come only from the installed original source
## bank (the same current523 SP2 bank and shared prepared snapshots the field
## monsters use): EarthObjectClass.SpriteID, original idle action
## (ListSprAction 3) or, for sprites that declare no idle, the original
## walk action 0, facing EarthObjectSpawn.DirectionID. A sprite the bank does
## not carry leaves the NPC without a body (recorded in metrics); nothing is
## drawn, generated or substituted. Bodies are not monsters: they never join
## monsters_root, cannot be targeted or attacked, and talking still goes
## through the existing npc_spawn interaction (world_interactions / world.gd).
## Streaming: only NPCs within ACTIVE_RADIUS of the player get a body, at most
## one bank load per frame within FRAME_BUDGET_USEC; far bodies are released.
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const SOURCE = preload("res://scripts/resources/current523_source_bank.gd")
const COOKED_STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const SP2_BANK = preload("res://scripts/resources/reference_sp2_bank.gd")
const SP2_LOADER = preload("res://scripts/resources/sp2_background_loader.gd")
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const TOWN = preload("res://scripts/npc/source523_town_npcs.gd")
## Original ListSprAction rows: 3 = idle (MotionType 4), 0 = walk (MotionType 1).
## A sprite without idle stands in its first other original action
## (walk, hit, ...): TWILIGHT 근사 (user 2026-11-16 "근사치로 다 넣어").
const IDLE_ACTIONS: Array[int] = [3, 0, 2, 9, 8, 1]
const ACTIVE_RADIUS: float = 1500.0
const RELEASE_RADIUS: float = 2100.0
const FRAME_BUDGET_USEC: int = 6000
const LOADS_PER_FRAME: int = 1
const SCAN_INTERVAL: float = 0.35
const MAX_DEFERRALS: int = 40
## Same per-attempt bank budget as the current523 field population.
const ROLE_BUILDS_PER_LOAD: int = 1
const MEMBER_VERIFIES_PER_LOAD: int = 2
## Labels use the original DescData name already on the npc_spawn record.
## TWILIGHT 근사: the head until the body is drawn (the old fixed name
## offset's text bottom).
const FALLBACK_HEAD := -94.0
const NAME_CARD = preload("res://scripts/ui/original_ui/source_name_card.gd")
const OVERHEAD = preload("res://scripts/ui/original_ui/source_overhead.gd")
## ColorTable 53 NpcName.
const NPC_NAME_COLOR := Color("96dbff")
const FIELD_CAMERA = preload("res://scripts/maps/field_camera_scale.gd")

var world: Node = null
var records: Array = []
var bodies: Dictionary = {} ## npc id -> Node2D (holder with preview + label)
var _body_order: Array[Node2D] = [] # dictionary insertion order; changed on admission/release only
var _names_visible: bool = true
var _idle_clock: float = 0.0
var missing: Dictionary = {} ## npc id -> reason (no original body)
var _deferrals: Dictionary = {}
## Bodies whose original inputs are being read/parsed on worker threads
## (id -> loader keys); they are not attempted again until those are ready.
var _input_waits: Dictionary = {}
var _queue: Array[int] = []
var _scan_clock: float = 0.0
var _record_positions: PackedVector2Array = []
var _settled_scan_position: Vector2 = Vector2.INF
var _action_memo: Dictionary = {} ## sprite id -> working action id, or -1
var loads: int = 0
var released: int = 0
var create_usec_total: int = 0
var create_usec_max: int = 0

func _init() -> void:
	name = "Current523TownNpcs"
	y_sort_enabled = true

func configure(controller: Node, field: Object) -> void:
	clear()
	world = controller
	records = field.data.get("npc_spawn", []) if field != null and field.get("data") is Dictionary else []
	records = records.filter(func(record: Dictionary) -> bool: return TOWN.is_town_npc_id(str(record.get("id", ""))))
	for record: Dictionary in records:
		_record_positions.append(record_position(record))
	_scan_clock = 0.0

func clear() -> void:
	for id: String in bodies:
		var holder: Node = bodies[id]
		if is_instance_valid(holder):
			remove_child(holder)
			holder.queue_free()
		name_coverage_changed.emit(id,false)
	bodies.clear()
	_body_order.clear()
	_idle_clock=0.0
	missing.clear()
	_deferrals.clear()
	_input_waits.clear()
	_queue.clear()
	_record_positions.clear()
	_settled_scan_position = Vector2.INF
	records = []

func _player_position() -> Vector2:
	if not is_instance_valid(world) or not is_instance_valid(world.get("player")): return Vector2.INF
	return world.player.global_position

static func record_position(record: Dictionary) -> Vector2:
	var p: Variant = record.get("position", [])
	return Vector2(float(p[0]), float(p[1])) if p is Array and p.size() == 2 else Vector2.INF

func _scan() -> void:
	var at: Vector2 = _player_position()
	if not at.is_finite() or at == _settled_scan_position: return
	_queue.clear()
	var wanted: Array = []
	for index: int in records.size():
		var record: Dictionary = records[index]
		var id: String = str(record.id)
		var distance: float = _record_positions[index].distance_to(at)
		if bodies.has(id):
			if distance > RELEASE_RADIUS: _release(id)
			continue
		if missing.has(id) or distance > ACTIVE_RADIUS: continue
		wanted.append([distance, index])
	wanted.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for entry: Array in wanted: _queue.append(int(entry[1]))
	# A deferred admission can leave the queue empty before the body exists.
	# Only a scan with no remaining candidates can settle this position.
	_settled_scan_position = at if wanted.is_empty() else Vector2.INF

func _release(id: String) -> void:
	_settled_scan_position = Vector2.INF
	var holder: Node = bodies.get(id)
	bodies.erase(id)
	_body_order.erase(holder)
	released += 1
	if is_instance_valid(holder):
		remove_child(holder)
		holder.queue_free()
	name_coverage_changed.emit(id,false)

func _process(delta: float) -> void:
	if records.is_empty(): return
	var started: int = HITCH.now()
	_scan_clock -= delta
	if _scan_clock <= 0.0:
		_scan_clock = SCAN_INTERVAL
		_scan()
	var frame_start: int = Time.get_ticks_usec()
	var made: int = 0
	while not _queue.is_empty() and made < LOADS_PER_FRAME and Time.get_ticks_usec() - frame_start < FRAME_BUDGET_USEC:
		var record: Dictionary = records[_queue.pop_front()]
		if bodies.has(str(record.id)) or missing.has(str(record.id)): continue
		if _input_waits.has(str(record.id)):
			if SP2_LOADER.pending(_input_waits[str(record.id)]): continue
			_input_waits.erase(str(record.id))
		made += 1
		var create_started: int = Time.get_ticks_usec()
		_create(record)
		var spent: int = Time.get_ticks_usec() - create_started
		create_usec_total += spent
		create_usec_max = maxi(create_usec_max, spent)
	_advance_bodies(delta)
	HITCH.detail("town_npc_bodies", started)

## Idle animation of the bodies near the screen, ADVANCES_PER_FRAME of them
## per frame in turn. Each body keeps the time it was not advanced and gets it
## on its turn, so every body plays at the original speed (a few frames of
## latency on a standing idle loop); bodies far from the player only bank
## their time until they come near.
const ADVANCES_PER_FRAME: int = 6
## Frame plans kept per town NPC preview (field actors keep 512).
const TOWN_FRAME_PLANS: int = 24
const ADVANCE_EVERY_FRAMES: int = 2
const ANIMATE_RADIUS: float = 1000.0
var _advance_cursor: int = 0
func set_npc_names_visible(enabled: bool) -> void:
	if _names_visible == enabled: return
	_names_visible = enabled
	for holder: Node2D in _body_order:
		if not is_instance_valid(holder) or holder.get_meta("source523_placed_portal",false): continue
		var label := holder.get_node_or_null("NpcName") as Label
		if label != null: label.visible = enabled

## 설정 > 픽업 셀렉터 사용: one name shows while its NPC is held.
func set_name_held(id: String, held: bool) -> void:
	var holder: Node2D = bodies.get(id)
	var label := holder.get_node_or_null("NpcName") as Label if is_instance_valid(holder) else null
	if label != null: label.visible = held or _names_visible or holder.get_meta("source523_placed_portal",false)

func _register_body(id: String, holder: Node2D) -> void:
	var label := holder.get_node_or_null("NpcName") as Label
	if label != null: label.visible = _names_visible or holder.get_meta("source523_placed_portal",false)
	_settled_scan_position = Vector2.INF
	holder.set_meta("last_idle_clock",_idle_clock)
	bodies[id]=holder
	_body_order.append(holder)
	if holder.has_node("NpcName"): name_coverage_changed.emit(id,true)

func _pending_idle(holder: Node2D) -> float:
	return _idle_clock-float(holder.get_meta("last_idle_clock",_idle_clock))

func _advance_bodies(delta: float) -> void:
	_advance_body_frame(delta,Engine.get_process_frames())

func _advance_body_frame(delta: float, frame: int) -> void:
	if _body_order.is_empty(): return
	# All resident bodies experience the same simulation delta. Keep a clock
	# instead of touching every idle node (even offscreen) on every frame.
	_idle_clock+=delta
	if frame%ADVANCE_EVERY_FRAMES!=0: return
	var at: Vector2 = _player_position()
	var count: int = _body_order.size()
	var advanced: int = 0
	var visited: int = 0
	while advanced < ADVANCES_PER_FRAME and visited < count:
		_advance_cursor = (_advance_cursor + 1) % count
		visited += 1
		var holder: Node2D = _body_order[_advance_cursor]
		if not is_instance_valid(holder) or not holder.is_visible_in_tree(): continue
		if at.is_finite() and holder.position.distance_to(at)>ANIMATE_RADIUS: continue
		var preview: Node = holder.get_meta("preview") if holder.has_meta("preview") else null
		if not is_instance_valid(preview): continue
		var pending: float = _pending_idle(holder)
		# The shown idle frame cannot change before this much banked time:
		# the advance would only move the clock (523.1250 phone: 6-12 ms per
		# frame in town). The time stays banked, so the clock is unchanged.
		if pending < float(holder.get_meta("idle_due", -1.0)):
			skipped_advances += 1
			continue
		holder.set_meta("last_idle_clock",_idle_clock)
		var role: String = str(holder.get_meta("role"))
		var direction: int = int(holder.get_meta("direction"))
		preview.advance_reference_source(pending,role,direction)
		holder.set_meta("idle_due", until_frame_change(preview,role,direction))
		advanced += 1

## Seconds of further clock time before `preview` would show another frame
## of its looping `role` track, or -1 when that is not known exactly (stub or
## cooked previews, static/one-shot tracks, child layers or overlays, which
## have their own timing): those bodies keep advancing on every turn.
## Mirrors original_source_preview._advance_selected_source() frame choice; a
## small margin makes the advance land at or just before the boundary, never
## after it.
const DUE_MARGIN: float = 0.000001
var skipped_advances: int = 0
static func until_frame_change(preview: Object, role: String, direction: int) -> float:
	if not is_instance_valid(preview) or preview.get("_cooked") != null: return -1.0
	var tracks: Variant = preview.get("_playback_tracks")
	var clock: Variant = preview.get("_clock")
	if not tracks is Dictionary or not (clock is float or clock is int): return -1.0
	var children: Variant = preview.get("_reference_source_children")
	var overlays: Variant = preview.get("_reference_overlay_parents")
	var record: Variant = preview.get("_record")
	if not children is Dictionary or not (children as Dictionary).is_empty() or not overlays is Dictionary or not (overlays as Dictionary).is_empty() or not record is Dictionary: return -1.0
	var layers: Variant = (record as Dictionary).get("independent_source_layers", {})
	if not layers is Dictionary or not ((layers as Dictionary).get(role, []) as Array).is_empty(): return -1.0
	var track: Variant = (tracks as Dictionary).get(role)
	if not track is Dictionary or not bool(track.get("loop", false)) or bool(track.get("static_pending_timing", false)): return -1.0
	var directions: Variant = track.get("directions")
	if not directions is Array or direction < 0 or direction >= (directions as Array).size(): return -1.0
	var frames: Variant = directions[direction]
	if not frames is Array or (frames as Array).size() < 2: return -1.0
	var total: float = 0.0
	for item: Variant in frames:
		if not item is Dictionary: return -1.0
		total += float(item.get("presentation_duration", item.get("duration", 0.0)))
	if not is_finite(total) or total <= 0.0: return -1.0
	var epsilon: float = 0.000000001 if (frames[0] as Dictionary).has("presentation_duration") else 0.0
	var time: float = fmod(float(clock), total)
	if total - time <= epsilon: time = 0.0
	for item: Dictionary in frames:
		var shown: float = float(item.get("presentation_duration", item.get("duration", 0.0)))
		if time + epsilon < shown: return maxf(0.0, shown - time - epsilon - DUE_MARGIN)
		time -= shown
	return -1.0

func _selected(sprite_id: int, action: int, options: Dictionary) -> Dictionary:
	return {"manifest_path": str(options.manifest_path), "manifest_sha256": str(options.manifest_sha256),
		"sprite_id": sprite_id, "consumer": "npc", "role_actions": {"idle": action}, "loop_policy": {"idle": true}}

func _create(record: Dictionary) -> void:
	var id: String = str(record.id)
	var sprite_id: int = int(record.get("source523_sprite_id", 0))
	if sprite_id <= 0:
		missing[id] = "earth_object_sprite_missing"
		return
	var supplied: Dictionary = SOURCE.options()
	if not supplied.get("ok", false):
		missing[id] = "current523_source_bank_unavailable"
		return
	var options: Dictionary = supplied.options
	var actions: Array[int] = IDLE_ACTIONS.duplicate()
	# The cooked pack holds this body's town entry for the first idle action
	# the bank declares (tools/cook/cook_actors.gd town_job). Ask it first so
	# the phone game pack (cooked mandatory, no original fallback for cooked
	# sprites) never tries an idle action this sprite does not have.
	if COOKED_STORE.available():
		for action: int in IDLE_ACTIONS:
			if COOKED_STORE.has_entry(COOKED_STORE.selection_inputs(_selected(sprite_id, action, options))):
				actions = [action]
				break
	if _action_memo.has(sprite_id):
		if int(_action_memo[sprite_id]) < 0:
			missing[id] = "original_sprite_action_unavailable"
			return
		actions = [int(_action_memo[sprite_id])]
	var preview := PREVIEW.new()
	# Cached frame plans / composited layer groups, as for field monsters and
	# the player (original_source_preview.gd). Without them every visible NPC
	# re-verified each layer every frame: 523.607 town_npc_bodies 541 ms/s,
	# preview.layers_same 273 ms over 107 calls per second.
	preview.cached_frames = true
	# Dozens of town NPCs: each keeps only its idle loop's plans (each plan
	# holds that frame's layer textures).
	preview.frame_plan_max = TOWN_FRAME_PLANS
	var configured: bool = false
	var problem: String = ""
	loads += 1
	for action: int in actions:
		SP2_BANK.role_build_budget = ROLE_BUILDS_PER_LOAD
		SP2_BANK.member_verify_budget = MEMBER_VERIFIES_PER_LOAD
		# Original inputs (file read, SHA check, SP2 parse) are prepared on
		# worker threads, also on Android, as for field monsters and map
		# objects; the bank build itself stays on this thread. Phone-setting
		# benchmark 2026-12-08: a town NPC body parsed 8-48 ms per member here.
		SP2_BANK.background_loading = SP2_LOADER.inputs_on()
		SP2_BANK.background_wait.clear()
		configured = preview._configure_selected_roles(_selected(sprite_id, action, options), "idle")
		SP2_BANK.background_loading = false
		SP2_BANK.role_build_budget = -1
		SP2_BANK.member_verify_budget = -1
		problem = str(preview.reference_bank_status.get("error", ""))
		if configured:
			_action_memo[sprite_id] = action
			break
		if problem == SP2_BANK.ROLE_DEFERRED:
			# The bank build continues on a later frame (same as field monsters).
			preview.free()
			if not SP2_BANK.background_wait.is_empty():
				# Waiting for worker inputs is progress, not a failed attempt.
				_input_waits[id] = SP2_BANK.background_wait.duplicate()
				SP2_BANK.background_wait.clear()
				return
			_deferrals[id] = int(_deferrals.get(id, 0)) + 1
			if int(_deferrals[id]) > MAX_DEFERRALS: missing[id] = "bank_build_deferred_too_often"
			return
	if not configured:
		preview.free()
		_action_memo[sprite_id] = -1
		missing[id] = "original_sprite_action_unavailable:" + problem.left(80)
		return
	var holder := Node2D.new()
	holder.name = id.replace(":", "_")
	holder.position = record_position(record)
	holder.set_meta("source523_npc_id", id)
	holder.set_meta("source523_sprite_id", sprite_id)
	holder.set_meta("source523_placed_portal",TOWN.is_placed_portal(record))
	holder.set_meta("role", "idle")
	var direction: int = int(record.get("source523_direction_id", 4))
	holder.set_meta("direction", direction if direction >= 0 and direction <= 7 else 4)
	holder.set_meta("preview", preview)
	holder.add_child(preview)
	# The original overhead name text (source_name_card) in ColorTable NpcName;
	# "[title] name" is the job title (UIOverhead JobName, Order 7) under the
	# name (Name, Order 8), each its own card (source_overhead).
	var shown: Dictionary = split_title(str(record.get("name", "")))
	var hud: Variant = world.get("hud") if is_instance_valid(world) else null
	var font: FontFile = hud.original_world_name_font() if is_instance_valid(hud) and hud.has_method("original_world_name_font") else null
	var label := Label.new()
	label.name="NpcName"
	label.text = str(shown.name)
	NAME_CARD.style(label, font, NPC_NAME_COLOR)
	OVERHEAD.lift(label)
	holder.add_child(label)
	if not str(shown.title).is_empty():
		var job := Label.new()
		job.name = "NpcJobName"
		job.text = str(shown.title)
		NAME_CARD.style(job, font, NPC_NAME_COLOR)
		label.add_child(job)
	add_child(holder)
	place_name(holder, NAN)
	_finish_first_frame(id,holder,preview)

## "[title] name" (source523_town_npc_inputs.display_name) -> {title, name}.
static func split_title(display: String) -> Dictionary:
	if display.begins_with("[") and display.contains("] "):
		var close: int = display.find("] ")
		return {"title": display.substr(0, close + 1), "name": display.substr(close + 2)}
	return {"title": "", "name": display}

## Lays the name stack above `head` (local y of the drawn body's top; NAN =
## the fallback head until the body is drawn): job title, then the name.
func place_name(holder: Node2D, head: float) -> void:
	var label := holder.get_node_or_null("NpcName") as Label
	if label == null: return
	if is_nan(head): head = FALLBACK_HEAD
	var job := label.get_node_or_null("NpcJobName") as Label
	OVERHEAD.place_name(label, head - (OVERHEAD.name_step() if job != null else 0.0), head)
	FIELD_CAMERA.keep_screen_size(label, label.pivot_offset)
	if job != null:
		job.size = label.size
		job.position = Vector2(0.0, OVERHEAD.name_step())
	# Name taps hit the shown text (and the title under it).
	var font: Font = label.get_theme_font("font")
	var size: int = label.get_theme_font_size("font_size")
	var width: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if job != null: width = maxf(width, font.get_string_size(job.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	width = minf(label.size.x, width + 8.0)
	label.set_meta("touch_bounds", Rect2((label.size.x - width) * 0.5, 0.0, width, label.size.y + (OVERHEAD.name_step() if job != null else 0.0)))

func _finish_first_frame(id: String, holder: Node2D, preview: Node) -> void:
	if not preview.advance_reference_source(0.0,"idle",int(holder.get_meta("direction"))):
		# This holder is not registered yet. Looking it up through _release
		# leaked the staged preview and its visible name label into the map.
		remove_child(holder)
		holder.queue_free()
		missing[id]="original_first_frame_unavailable"
		return
	holder.set_meta("idle_due", until_frame_change(preview,"idle",int(holder.get_meta("direction"))))
	# The first drawn pose gives the head the names stand on.
	place_name(holder, OVERHEAD.head_y(holder, preview))
	_register_body(id,holder)

## Name taps use the same camera and zoom as the visible label.
func name_at(point: Vector2) -> String:
	var closest: String=""
	var distance: float=INF
	for holder: Node2D in _body_order:
		if not is_instance_valid(holder) or not holder.is_visible_in_tree():continue
		var label: Label=holder.get_node_or_null("NpcName")
		if label==null or not label.is_visible_in_tree():continue
		var transform: Transform2D=label.get_global_transform_with_canvas()
		var bounds: Rect2=label.get_meta("touch_bounds")
		if not bounds.has_point(transform.affine_inverse()*point):continue
		var candidate: float=point.distance_squared_to(transform*bounds.get_center())
		if candidate<distance:
			distance=candidate
			closest=str(holder.get_meta("source523_npc_id"))
	return closest

func metrics() -> Dictionary:
	var reasons: Dictionary = {}
	for reason: Variant in missing.values():
		var key: String = str(reason).get_slice(":", 0)
		reasons[key] = int(reasons.get(key, 0)) + 1
	return {"records": records.size(), "bodies": bodies.size(), "missing": missing.size(), "missing_reasons": reasons,
		"queued": _queue.size(), "loads": loads, "released": released, "skipped_advances": skipped_advances, "sprites_known": _action_memo.size(),
		"create_ms_total": create_usec_total / 1000.0, "create_ms_max": create_usec_max / 1000.0}
