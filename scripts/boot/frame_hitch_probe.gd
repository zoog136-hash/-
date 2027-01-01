extends Node
## First node processed every frame: closes the previous frame's hitch record.
## See frame_hitch_log.gd. Runs while paused so a stalled menu is measured too.
const MEMORY_PRESSURE = preload("res://scripts/boot/memory_pressure.gd")
const REPORT := preload("res://scripts/boot/performance_report_session.gd")
const FRAME_HITCH := preload("res://scripts/boot/frame_hitch_log.gd")
const BANDS := preload("res://scripts/boot/frame_hitch_bands.gd")
const DRAWS := preload("res://scripts/boot/frame_hitch_draws.gd")
const BOOT_LOG := preload("res://scripts/boot/boot_progress_log.gd")
const DEFINITIONS := preload("res://scripts/resources/current523_definition_rows.gd")
const SP2_ASSETS := preload("res://scripts/resources/reference_sp2_asset_service.gd")
const MEMORY_MAP := preload("res://scripts/boot/memory_map_report.gd")
const OPTION_PREFS := preload("res://scripts/ui/original_ui/source_option_prefs.gd")
## Gameplay heartbeat in boot_progress.log (with memory), so the next loading
## screen can say what the app was doing when the system closed it.
const ALIVE_MSEC: int = 5000
var _tail: Node
var _alive_at: int = 0
var _entered_at: int = Time.get_ticks_msec()

class ProcessTail extends Node:
	func _init() -> void:
		process_priority = 2147483647
		process_physics_priority = 2147483647
		process_mode = Node.PROCESS_MODE_ALWAYS
	func _process(_delta: float) -> void:
		FRAME_HITCH.process_tail()
	func _physics_process(_delta: float) -> void:
		FRAME_HITCH.physics_tail()

func _enter_tree() -> void:
	process_priority = -2147483647
	process_physics_priority = -2147483647
	process_mode = Node.PROCESS_MODE_ALWAYS
	# After one long frame the engine runs up to 8 catch-up physics steps
	# (every monster AI and the player, per step) before the next frame: the
	# phone's "after" span (262 ms behind a 4 s frame). The world just runs
	# slower during a stall; the idle cap has its own number (physics_steps).
	if not _headless and Engine.max_physics_steps_per_frame > MAX_PHYSICS_STEPS:
		Engine.max_physics_steps_per_frame = MAX_PHYSICS_STEPS
	# Both callbacks are delivered on the main thread. A separate render
	# thread defers post_draw, so its delivery cannot identify the same draw.
	FRAME_HITCH.configure_draw_delivery(RenderingServer.is_on_render_thread())
	if not RenderingServer.frame_pre_draw.is_connected(_on_pre_draw):
		RenderingServer.frame_pre_draw.connect(_on_pre_draw)
	if not RenderingServer.frame_post_draw.is_connected(_on_post_draw):
		RenderingServer.frame_post_draw.connect(_on_post_draw)
	get_tree().physics_frame.connect(_on_physics_dispatch)
	get_tree().process_frame.connect(_on_process_dispatch)
	get_tree().root.window_input.connect(_on_window_input)

func _ready() -> void:
	FRAME_HITCH.start()
	# Set softly: an update can run beside the APK's earlier boot log.
	var boot_log: Script = BOOT_LOG
	boot_log.set("memory_listener", MEMORY_MAP.note_heap)
	REPORT.ensure(get_tree())
	# Priority orders this process group only; deferred work, physics and
	# other groups are not bounded by this marker. Keep the child on re-entry.
	if _tail == null:
		_tail = ProcessTail.new()
		add_child(_tail)

func _exit_tree() -> void:
	MEMORY_MAP.finish()
	if RenderingServer.frame_pre_draw.is_connected(_on_pre_draw):
		RenderingServer.frame_pre_draw.disconnect(_on_pre_draw)
	if RenderingServer.frame_post_draw.is_connected(_on_post_draw):
		RenderingServer.frame_post_draw.disconnect(_on_post_draw)
	get_tree().physics_frame.disconnect(_on_physics_dispatch)
	get_tree().process_frame.disconnect(_on_process_dispatch)
	get_tree().root.window_input.disconnect(_on_window_input)

func _on_physics_dispatch() -> void:
	FRAME_HITCH.scene_dispatch(true)

## Emitted before the event reaches the scene, so it starts the handlers' time.
func _on_window_input(event: InputEvent) -> void:
	var press: bool = event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventKey
	BANDS.input_event(input_kind(event), _pressed_screen() if press else "")

## The open original window, else the pressed control's script. A finger never
## hovers, so on a phone the control was unknown (523.1910: every stall blank).
func _pressed_screen() -> String:
	var hud: Variant = get_parent().get("hud") if get_parent() != null else null
	var windows: Variant = hud.get("original_main_ui_controller") if hud is Object and is_instance_valid(hud) else null
	var window: String = windows.open_window_name() if windows is Object and is_instance_valid(windows) and windows.has_method("open_window_name") else ""
	return window if not window.is_empty() else input_screen(get_tree().root.gui_get_hovered_control())

static func input_kind(event: InputEvent) -> String:
	if event is InputEventScreenTouch: return "touch_down" if event.pressed else "touch_up"
	if event is InputEventMouseButton: return "mouse_down" if event.pressed else "mouse_up"
	if event is InputEventScreenDrag or event is InputEventMouseMotion: return "drag"
	return "key" if event is InputEventKey else "other"

## File name of the nearest scripted parent of the control under the pointer.
static func input_screen(control: Node) -> String:
	while control != null:
		var script: Script = control.get_script() as Script
		if script != null and not script.resource_path.is_empty(): return script.resource_path.get_file().get_basename()
		control = control.get_parent()
	return ""

func _on_process_dispatch() -> void:
	FRAME_HITCH.scene_dispatch(false)

func _physics_process(_delta: float) -> void:
	FRAME_HITCH.physics_head()

func _on_pre_draw() -> void:
	FRAME_HITCH.draw_pre()

func _on_post_draw() -> void:
	FRAME_HITCH.draw_post()

func _process(_delta: float) -> void:
	var host: Node = get_parent()
	var map_id: String = str(host.get("active_map_id")) if host != null else ""
	var previous_frame_usec: int = FRAME_HITCH._last_frame
	DRAWS.close_frame(host)
	BANDS.close_frame()
	FRAME_HITCH.frame(map_id)
	if previous_frame_usec > 0:
		REPORT.observe_frame_elapsed(FRAME_HITCH._last_frame - previous_frame_usec)
		MEMORY_MAP.frame(FRAME_HITCH._last_frame - previous_frame_usec)
	var now: int = Time.get_ticks_msec()
	if last_input_msec == 0: last_input_msec = now
	var player: Variant = host.get("player") if host != null else null
	var auto_enabled: bool = player is Object and is_instance_valid(player) and bool((player as Object).get("auto_enabled"))
	# Headless runs (tests, CI) keep the project frame cap.
	if not _headless:
		var cap: int = frame_cap(now, auto_enabled, last_input_msec, OPTION_PREFS.active_fps(), OPTION_PREFS.power_save_msec())
		if power_saving: cap = IDLE_FPS
		if Engine.max_fps != cap: Engine.max_fps = cap
		var steps: int = physics_steps(cap)
		if Engine.max_physics_steps_per_frame != steps: Engine.max_physics_steps_per_frame = steps
	if now - _alive_at >= ALIVE_MSEC:
		_alive_at = now
		var started: int = FRAME_HITCH.now()
		var fields: Dictionary = alive_fields(map_id)
		fields.merge(world_fields(host), true)
		var window: Dictionary = FRAME_HITCH.take_window()
		fields["fps"] = window.fps
		fields["frame_ms"] = window.frame_ms
		# Average draw per frame (frame_pre_draw -> frame_post_draw on the main
		# thread) and the last frame's canvas draw calls: splits a slow frame
		# into game script, rendering and the rest.
		# An OTA can run on an APK whose earlier frame_hitch_log.gd is already
		# loaded (no render_ms): read it softly.
		fields["render_ms"] = window.get("render_ms", 0.0)
		fields["draw_calls"] = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		if not str(window.cpu_top).is_empty(): fields["cpu_top"] = window.cpu_top
		if not str(window.get("detail_top", "")).is_empty(): fields["detail_top"] = window.detail_top
		fields["max_fps"] = Engine.max_fps
		fields.merge(MEMORY_MAP.take_slow(), true)
		# Only for the heartbeat that writes a sample's row.
		var counts: Dictionary = fields.merged({"tex_mb": int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) / 1048576,
			"save_kb": save_kb(host)}) if MEMORY_MAP._task >= 0 else {}
		var memory: Dictionary = MEMORY_MAP.heartbeat(float(now - _entered_at) / 1000.0, "/proc/self/smaps", counts)
		if not memory.is_empty(): BOOT_LOG.mark("memory_map", memory)
		MEMORY_MAP.KEPT_DATA.step()
		# The heap's change since the last heartbeat goes to the window opened in it.
		var opened: String = REPORT.UI_ACTIONS.take_window()
		MEMORY_MAP.note_heap("window." + opened if not opened.is_empty() else "play." + map_id)
		var marked: String = BOOT_LOG.mark("alive", fields)
		var report_fields: Dictionary = fields
		if host != null and host.has_method("critical_report_rows"):
			report_fields = fields.duplicate()
			report_fields["crit_rows"] = host.critical_report_rows()
		REPORT.sample(report_fields, marked)
		BANDS.close_window(BOOT_LOG.marked_number(marked, "majflt"), OS.get_name() == "Android")
		MEMORY_PRESSURE.observe(MEMORY_PRESSURE.available_kb(marked))
		MEMORY_MAP.note_available(MEMORY_PRESSURE.available_kb(marked))
		DEFINITIONS.remember_used_tables()
		FRAME_HITCH.detail("diag.heartbeat", started)

## The save's size, 0 before the first save: get_size() logs an engine error for
## a file that is not there.
static func save_kb(host: Object) -> int:
	if host == null or not host.has_method("save_path"): return 0
	var path: String = str(host.save_path())
	return maxi(FileAccess.get_size(path), 0) / 1024 if FileAccess.file_exists(path) else 0

## What holds memory, so the next loading screen can name it (MB, counts).
static func alive_fields(map_id: String) -> Dictionary:
	var fields: Dictionary = {"map": map_id}
	for kind: String in SP2_ASSETS.KINDS:
		fields["sp2_" + kind + "_mb"] = SP2_ASSETS.accounted_bytes(kind) / 1048576
		fields["sp2_" + kind + "_n"] = SP2_ASSETS.entry_count(kind)
	fields["nodes"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	fields["resources"] = int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
	fields["tables"] = DEFINITIONS._tables.size()
	fields["objects"] = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	# CPU-side image caches with their own budgets (MB), next to GPU texture MB.
	# Loaded here, not preloaded: this autoload starts before those scripts' packs.
	var cooked: Dictionary = load("res://scripts/resources/cooked_actor_store.gd").stats()
	fields["cook_mb"] = int(cooked.get("bytes", 0)) / 1048576
	# Actor pages of this run: read when first drawn (on the main thread), read
	# ahead for a boss or large body, needed before that read was done, dropped
	# undrawn, and read ahead again soon after they were dropped.
	for row: Array in [["cook_read", "page_demand_read"], ["cook_ahead", "page_ahead_upload"], ["cook_ahead_late", "page_ahead_late"],
			["cook_ahead_unseen", "page_ahead_dropped"], ["cook_ahead_again", "page_ahead_again"], ["cook_ahead_stopped", "ahead_stopped"]]:
		fields[row[0]] = int(cooked.counters.get(row[1], 0))
	fields["uipage_mb"] = int(load("res://scripts/ui/original_ui/source_pack_page_cache.gd").owned_bytes()) / 1048576
	# What one full inventory build added (KB / nodes, last and max).
	var inventory: Dictionary = load("res://scripts/ui/original_ui/source_main_inventory_view.gd").memory_probe
	for key: String in ["builds", "tex_kb", "tex_kb_max", "nodes", "nodes_max", "uipage_kb", "uipage_kb_max"]:
		fields["inv_" + key] = int(inventory.get(key, -1))
	# Why the last card result fell back to the TWILIGHT stage ("-" when not).
	var fallback: String = str(load("res://scripts/ui/card_reveal_fallback_note.gd").last)
	fields["card_fallback"] = fallback if not fallback.is_empty() else "-"
	var cell: String = str(load("res://scripts/ui/card_reveal_fallback_note.gd").cell)
	fields["card_cell"] = cell if not cell.is_empty() else "-"
	fields["card_face"] = str(load("res://scripts/ui/card_reveal_fallback_note.gd").face_field())
	# Which original-UI sprite blend path draws this run (BLEND pairs such as the
	# card frames Sp_Card_<grade> and grade lights): "copy" (destination copy)
	# or "fixed" (Android fixed-function), and whether the per-sprite
	# BackBufferCopy rect is the verified engine's.
	fields["ui_blend"] = "copy" if bool(load("res://scripts/ui/original_ui/source_blend.gd").screen_copy_available) else "fixed"
	fields["ui_bb_rect"] = 1 if load("res://scripts/ui/original_ui/source_sprite_back_buffer.gd").supports_runtime(Engine.get_version_info(), RenderingServer.get_current_rendering_method()) else 0
	return fields

## 523 field/renderer/actor sizes from the world, for the same heartbeat.
static func world_fields(world: Node) -> Dictionary:
	var fields: Dictionary = {}
	if world == null: return fields
	var renderer: Variant = world.get("field_renderer")
	if renderer is Object and is_instance_valid(renderer):
		for key: String in ["_raw_chunks", "_frame_atlases", "_frame_commands", "_static_tails", "_chunk_rects", "_blocks"]:
			var value: Variant = (renderer as Object).get(key)
			if value is Dictionary: fields["r" + key] = (value as Dictionary).size()
	var monsters: Variant = world.get("monsters_root")
	if monsters is Node and is_instance_valid(monsters): fields["actors"] = (monsters as Node).get_child_count()
	var field: Variant = world.get("field_map")
	if field is Object and is_instance_valid(field):
		var chunks: Variant = (field as Object).get("chunk_table")
		if chunks is Dictionary: fields["field_chunks"] = (chunks as Dictionary).size()
	fields.merge(owned_rows(world))
	# Critical effects: struck / spawned / undrawn / screen samples (phone report).
	if world.has_method("critical_fields"): fields.merge(world.critical_fields(), true)
	var hud: Variant = world.get("hud")
	if hud is Object and is_instance_valid(hud): fields["ain_hud"] = ain_hud_field(hud)
	return fields

## How many rows the bag and the use journals hold: actions that copy or check
## all of them get slower with them. Counts only, no row is read.
## use_rows: stacks used since the save was loaded (loading drops most of them);
## journal_rows: the other journals of consumable_service.gd.
const JOURNALS: Array[String] = ["source_native_stack_merges", "source_native_stack_partitions", "source_alchemy_item_uses",
	"source_quest_craft_receipts", "source_monsterbook_grants", "source_skill_book_receipts", "quest_equipment_receipts"]

static func owned_rows(world: Node) -> Dictionary:
	var fields: Dictionary = {}
	var items: Variant = world.get("item_instances")
	if items is Dictionary: fields["bag_rows"] = (items as Dictionary).size()
	var service: Variant = world.get("consumable_service")
	if not service is Object or not is_instance_valid(service): return fields
	var uses: Variant = (service as Object).get("source_native_stack_uses")
	if uses is Dictionary: fields["use_rows"] = (uses as Dictionary).size()
	var rows: int = 0
	for name: String in JOURNALS:
		var journal: Variant = (service as Object).get(name)
		if journal is Dictionary or journal is Array: rows += journal.size()
	fields["journal_rows"] = rows
	return fields

## The original HUD 아인하사드 slot (Hud_EinSlot) build result for the phone
## report: "ok", or its code with member / offset ("-" without the original
## HUD). On 523.1719 the slot showed without its icon on the phone while the
## same ui52 pack mounts it on desktop.
static func ain_hud_field(hud: Variant) -> String:
	if not hud is Object or not is_instance_valid(hud): return "-"
	var controller: Variant = (hud as Object).get("original_main_ui_controller")
	if not controller is Object or not is_instance_valid(controller) or not (controller as Object).has_method("source_blessing_status"): return "-"
	var status: Variant = (controller as Object).call("source_blessing_status")
	if not status is Dictionary or (status as Dictionary).is_empty(): return "none"
	if bool(status.get("ok", false)): return "ok"
	var parts: PackedStringArray = [str(status.get("code", status.get("error", "unknown")))]
	for key: String in ["member", "offset", "stage", "reason"]:
		if status.has(key): parts.append(str(status[key]).get_file())
	return ":".join(parts).replace(" ", "_").left(120)

## Frame cap while nobody touches the screen and auto hunting is off: the
## world keeps running, it is just drawn less often (heat).
## Physics steps one frame may catch up. 6 fed a spiral on the phone: a slow
## frame ran six full monster/player steps, which made the next frame slower
## (523.747: 6 steps 158 ms in the worst frame, 5 fps at the end, player
## 367 ms/s, monsters 288 ms/s). 2 steps still keep full game speed down to
## 30 fps at 60 Hz; below that the world runs slower instead of stalling.
const MAX_PHYSICS_STEPS: int = 2

## The steps a frame may run under the frame cap `cap` (0: none). At 15 fps and
## 60 Hz a frame owes four steps: two of them ran the game at half speed while
## nobody touched the phone. One step more covers a late frame.
static func physics_steps(cap: int, ticks: int = Engine.physics_ticks_per_second) -> int:
	if cap <= 0 or cap * MAX_PHYSICS_STEPS >= ticks: return MAX_PHYSICS_STEPS
	return ceili(float(ticks) / float(cap)) + 1

## Frame cap while playing (60 by the user's request, 2026-11-20; was 30).
const ACTIVE_FPS: int = 60
const IDLE_FPS: int = 15
const IDLE_AFTER_MSEC: int = 15000
static var last_input_msec: int = 0
## The 절전 모드 screen is open (power_saving_mode.gd): the idle cap holds.
static var power_saving: bool = false
var _headless: bool = DisplayServer.get_name() == "headless"

## `active`: 설정 > 환경 > 게임 프레임 조절 (0: no cap). `auto_idle_after`:
## 설정 > 조작 > 절전 모드, the untouched time after which auto hunting also
## drops to the idle cap (0: auto hunting keeps the active cap).
static func frame_cap(now_msec: int, auto_enabled: bool, last_input: int, active: int = ACTIVE_FPS, auto_idle_after: int = 0) -> int:
	var idle: bool = now_msec - last_input >= IDLE_AFTER_MSEC
	if auto_enabled: idle = auto_idle_after > 0 and now_msec - last_input >= auto_idle_after
	return IDLE_FPS if idle else active

func _input(event: InputEvent) -> void:
	# Input is dispatched between the previous draw and the next physics step:
	# a long frame whose game work sits there (523.1250: 14-22 s frames with
	# saves and HUD publishes after frame_post_draw) shows whether it came
	# from input handlers.
	FRAME_HITCH.count_untrailed("input.events")
	if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouseButton or event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		last_input_msec = Time.get_ticks_msec()
		var active: int = OPTION_PREFS.active_fps()
		if Engine.max_fps != active: Engine.max_fps = active
	var pressed: bool = (event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed)
	if not pressed: return
	var control: Control = get_viewport().gui_get_hovered_control()
	var started: int = FRAME_HITCH.now()
	BOOT_LOG.mark("touch", {"at": str(control.name) if control != null else "world"})
	FRAME_HITCH.detail("diag.touch", started)

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED: FRAME_HITCH.lifecycle(0)
		NOTIFICATION_APPLICATION_RESUMED: FRAME_HITCH.lifecycle(1)
		NOTIFICATION_APPLICATION_FOCUS_OUT: FRAME_HITCH.lifecycle(2)
		NOTIFICATION_APPLICATION_FOCUS_IN: FRAME_HITCH.lifecycle(3)
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_PREDELETE]:
		FRAME_HITCH.flush()
