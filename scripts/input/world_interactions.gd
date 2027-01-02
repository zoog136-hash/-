extends Node

const OPTION_PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const COORD = preload("res://scripts/maps/world_coordinates.gd")
const UI = preload("res://scripts/ui/renewal_theme.gd")
const NativeList = preload("res://scripts/ui/native_touch_list.gd")
const NativeButton = preload("res://scripts/ui/native_touch_button.gd")
const TOWN_NPCS = preload("res://scripts/npc/source523_town_npcs.gd")
const EVENT_PICTURES = preload("res://scripts/animation/event_pictures523.gd")
## Ground tap marker drawn in code (user-approved self-drawn effect,
## 2026-12-07), for a pack without the original touch-move marker
## (SpecialSprite MovementTouchSelector 13758).
const GROUND_CLICK_FX = preload("res://scripts/input/ground_click_fx.gd")
const CLICK_FX_LIFETIME := GROUND_CLICK_FX.LIFETIME
## Holding the finger/button on the ground repeats the ground tap each second.
const HOLD_REPEAT_SECONDS := 1.0
## Attack button on a selected target out of reach walks there and strikes once.
const ATTACK_ONCE_TIMEOUT := 10.0
const ATTACK_ONCE_REPATH := 0.5
const TRAIL_POINTS := 24
## A selected target whose whole body has left the screen is let go (user
## 2026-12-23 "시야에서 벗어났을때 선택 된거 해제"). TWILIGHT rule: the original
## tables hold no number for it. Two checks 0.2 s apart keep a body that only
## brushes the screen edge; a released target comes back by touching it again.
const OUT_OF_VIEW_CHECKS := 2
var world: Node
var _out_of_view: Dictionary[String, int] = {}
var selections: Array[Dictionary] = []
var panel: PanelContainer
var listing: ItemList
var overlay: Control
var pointer: int = -2
var origin: Vector2
var previous: Vector2
var dragging: bool = false
var first_target: Dictionary = {}
var gesture_map: String = ""
var gesture_window_visible: bool = false
var gesture_section: String = ""
var prune_clock: float = 0.0
var hold_clock: float = 0.0
var hold_repeats: int = 0
var gesture_before: Dictionary = {}
var click_effects: Array[Dictionary] = []
var last_ground_click: Dictionary = {}
var ground_click_count: int = 0
var attack_once: Dictionary = {}
var _pad_front: Dictionary = {}
var _pad_pressed: bool = false
var pad_ranks := preload("res://scripts/input/pad_target_ranks.gd").new()
## 픽업 셀렉터 사용: the target whose name shows while it is held.
var _named_target: Dictionary = {}

func configure(owner_world: Node) -> void:
	world = owner_world
	panel = PanelContainer.new()
	panel.name = "OrderedTargetSelection"
	# Below the left column's buttons (기란 마을로, 보스 기술).
	panel.position = Vector2(12,240)
	panel.minimum_size_changed.connect(panel.reset_size)
	panel.z_index = 12
	panel.add_theme_stylebox_override("panel",UI.box(Color(0.06,0.055,0.045,0.90),UI.BRONZE,7))
	world.hud.get_node("Root").add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var row := HBoxContainer.new()
	column.add_child(row)
	var title: Label = UI.label("선택 순서 · 누르면 우선 선택",12,UI.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var clear_button := NativeButton.new()
	clear_button.name = "ClearTargets"
	clear_button.text = "해제"
	clear_button.pressed.connect(clear_selection)
	row.add_child(clear_button)
	listing = NativeList.new()
	listing.name = "SelectedTargets"
	listing.size_flags_vertical = Control.SIZE_EXPAND_FILL
	listing.custom_minimum_size = Vector2(238,30)
	listing.item_selected.connect(_promote_row)
	column.add_child(listing)
	overlay = preload("res://scripts/input/selection_overlay.gd").new()
	overlay.name = "TargetSelectionMarquee"
	overlay.emphasis = OPTION_PREFS.enabled(OPTION_PREFS.TARGET_MARK_KEY,true)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.z_index = 11
	world.hud.get_node("Root").add_child(overlay)
	panel.hide()
	world.hud.joystick.center_pressed.connect(_remember_pad_front)
	world.hud.joystick.center_tapped.connect(_rotate_pad_selection)
	get_window().focus_exited.connect(cancel_gesture)
	get_viewport().size_changed.connect(cancel_gesture)

func _process(delta: float) -> void:
	if pointer != -2 and (gesture_map != str(world.active_map_id) or bool(world.hud.class_picker_initial) or world.hud.workspace.visible != gesture_window_visible or str(world.hud.active_section) != gesture_section): cancel_gesture()
	prune_clock += delta
	if prune_clock >= 0.2:
		prune_clock = 0.0
		prune()
		_release_out_of_view()
	if pointer != -2 and not dragging and first_target.is_empty():
		hold_clock += delta
		if hold_clock >= HOLD_REPEAT_SECONDS:
			hold_clock -= HOLD_REPEAT_SECONDS
			if world.hud.blocks_world_input(previous): cancel_gesture()
			else:
				hold_repeats += 1
				ground_click(previous)
	_tick_attack_once(delta)
	_follow_click_effects()
	_update_markers()

## The original UI source pack bound to the HUD, or null.
func source_pack() -> RefCounted:
	var controller: Variant = world.hud.get("original_main_ui_controller") if is_instance_valid(world) and is_instance_valid(world.hud) else null
	if not is_instance_valid(controller): return null
	var pack: Variant = (controller as Object).get("_pack")
	return pack as RefCounted if pack is RefCounted else null

## A tap on empty ground: move there and show the original click ring.
func ground_click(point: Vector2) -> void:
	cancel_attack_once()
	var clicked: Vector2 = COORD.screen_to_world(get_viewport(), point)
	ground_click_count += 1
	last_ground_click = {"screen": point, "world": clicked, "effect": play_click_effect(clicked)}
	world._set_click_destination(clicked,"",true)

func play_click_effect(world_point: Vector2) -> Dictionary:
	if EVENT_PICTURES.touch_ground(world, world_point): return {"ok": true, "kind": "original_touch_selector"}
	var fx: Node2D = GROUND_CLICK_FX.new()
	fx.name = "GroundClickFx"
	fx.z_index = 10
	world.hud.get_node("Root").add_child(fx)
	fx.position = COORD.world_to_screen(get_viewport(), world_point)
	click_effects.append({"node": fx, "world": world_point, "until": Time.get_ticks_msec() + int(CLICK_FX_LIFETIME * 1000.0) + 100})
	return {"ok": true, "kind": "self_drawn_ground_marker"}

func _follow_click_effects() -> void:
	if click_effects.is_empty(): return
	var now: int = Time.get_ticks_msec()
	for index: int in range(click_effects.size() - 1, -1, -1):
		var entry: Dictionary = click_effects[index]
		var fx: Node2D = entry.node as Node2D if is_instance_valid(entry.node) else null
		if fx == null or fx.is_queued_for_deletion() or now >= int(entry.until):
			if fx != null and not fx.is_queued_for_deletion(): fx.queue_free()
			click_effects.remove_at(index)
			continue
		fx.position = COORD.world_to_screen(get_viewport(), entry.world)

## Selection order numbers over each selected monster/NPC.
func _update_markers() -> void:
	if not is_instance_valid(overlay): return
	if selections.is_empty() and overlay.markers.is_empty() and overlay.trail.is_empty(): return
	var markers: Array[Dictionary] = []
	for index: int in range(selections.size()):
		var entry: Dictionary = selections[index]
		if not valid(entry): continue
		var foot: Vector2
		var height: float = 72.0
		if entry.kind == "monster":
			var actor: Node = entry.actor.get_ref()
			foot = actor.global_position
			height = maxf(56.0, float(actor.get("visual_height")))
		else: foot = COORD.array_vector(entry.record.position)
		markers.append({"order": index + 1, "kind": str(entry.kind), "foot": COORD.world_to_screen(get_viewport(), foot),
			"head": COORD.world_to_screen(get_viewport(), foot + Vector2(0, -height - 26.0))})
	overlay.markers = markers
	overlay.refresh()

## Attack button: one strike on the first selected monster. Out of reach it
## walks there first (TWILIGHT 근사), then strikes once; AUTO keeps its own
## sequential pursuit of the selection order.
func request_attack_once(target: Node) -> bool:
	if not is_instance_valid(target) or target.dead or world.player.auto_enabled: return false
	attack_once = {"actor": weakref(target), "life": int(target.life_id), "clock": 0.0, "repath": 0.0}
	return true

func cancel_attack_once() -> void:
	attack_once = {}

func _tick_attack_once(delta: float) -> void:
	if attack_once.is_empty(): return
	var target: TwilightMonster = attack_once.actor.get_ref() as TwilightMonster
	attack_once.clock = float(attack_once.clock) + delta
	if world.player.auto_enabled or not is_instance_valid(target) or target.dead or int(target.life_id) != int(attack_once.life) \
		or primary_monster() != target or float(attack_once.clock) > ATTACK_ONCE_TIMEOUT or world.player.has_manual_movement():
		attack_once = {}
		return
	var player_position: Vector2 = world.player.global_position
	var can_see: bool = world._has_line_of_sight_world(player_position, target.global_position)
	if can_see and world._target_in_current_weapon_range(target):
		world.player.clear_click_path()
		attack_once = {}
		world._attack()
		return
	attack_once.repath = float(attack_once.repath) - delta
	if float(attack_once.repath) > 0.0: return
	attack_once.repath = ATTACK_ONCE_REPATH
	var direct: bool = can_see and (world.field_map == null or not world.field_map.has_method("line_clear") or world.field_map.line_clear(player_position, target.global_position))
	var path: PackedVector2Array = world._auto_pursuit_path(target, direct)
	if path.is_empty():
		attack_once = {}
		world.hud.show_message("대상에게 이동할 경로가 없습니다")
		return
	world.player.set_click_path(path, target.global_position)

func monster_entry(monster: Node) -> Dictionary:
	return {"kind":"monster","key":"m:%d:%d" % [monster.get_instance_id(),int(monster.life_id)],"actor":weakref(monster),"life":int(monster.life_id),"map":str(world.active_map_id)}

func npc_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if world.field_map == null: return result
	var records: Array = world.field_map.data.get("npc_spawn",[])
	for index: int in range(records.size()):
		var record: Dictionary = records[index]
		result.append({"kind":"npc","key":"n:%s:%s" % [str(world.active_map_id),str(record.get("id",index))],"map":str(world.active_map_id),"index":index,"record":record})
	return result

func valid(entry: Dictionary) -> bool:
	if str(entry.get("map","")) != str(world.active_map_id): return false
	if entry.kind == "monster":
		var actor: Node = entry.actor.get_ref()
		return is_instance_valid(actor) and not actor.is_queued_for_deletion() and actor.get_parent() == world.monsters_root and not actor.dead and not actor.concealed523 and int(actor.life_id) == int(entry.life)
	if world.field_map == null: return false
	var records: Array = world.field_map.data.get("npc_spawn",[])
	var index: int = int(entry.index)
	return index >= 0 and index < records.size() and records[index] == entry.record

func primary_monster() -> TwilightMonster:
	if not selections.is_empty() and not valid(selections[0]): prune()
	if selections.is_empty() or selections[0].kind != "monster": return null
	return selections[0].actor.get_ref() as TwilightMonster

func primary_is_npc() -> bool:
	if not selections.is_empty() and not valid(selections[0]): prune()
	return not selections.is_empty() and selections[0].kind == "npc"

func prune() -> void:
	if selections.is_empty(): return
	var changed: bool = false
	for index: int in range(selections.size()-1,-1,-1):
		if not valid(selections[index]):
			selections.remove_at(index)
			changed = true
	if changed:
		_sync_primary()
		_refresh()

## Whether any part of a body `height` tall standing at `foot` is on screen.
func _body_in_view(foot: Vector2, height: float) -> bool:
	var half: float = clampf(height * 0.35, 20.0, 160.0)
	var body: Rect2 = get_viewport().get_canvas_transform() * Rect2(foot - Vector2(half, height), Vector2(half * 2.0, height))
	return get_viewport().get_visible_rect().intersects(body)

## The nominal box first; a large original body reaches past it, so its drawn
## bounds decide before the monster counts as off screen.
func monster_in_view(monster: TwilightMonster) -> bool:
	if _body_in_view(monster.global_position, maxf(56.0, monster.visual_height)): return true
	var body: Object = monster.overhead_body()
	if not is_instance_valid(body): return false
	var drawn: Rect2 = body.displayed_body_bounds()
	return drawn.has_area() and get_viewport().get_visible_rect().intersects(get_viewport().get_canvas_transform() * drawn)

func in_view(entry: Dictionary) -> bool:
	if entry.kind == "monster": return monster_in_view(entry.actor.get_ref())
	return _body_in_view(COORD.array_vector(entry.record.position), 72.0)

## AUTO's own pursuit follows its search range setting, not the screen; only
## targets the player chose, or struck with AUTO off, are let go here. The target
## button can choose one that is not on screen yet: it stays until it has been
## seen, so the player still walks to it. A target
## the equipment effect locks cannot be changed by walking away either.
## 대상 선택 상태 유지 On keeps the monsters; an NPC is still let go, since AUTO and
## the attack button wait while one is selected.
func _release_out_of_view() -> void:
	var keep: bool = OPTION_PREFS.enabled(OPTION_PREFS.KEEP_TARGET_KEY,false)
	var locked: Node = world._equipment523_locked_target()
	var counts: Dictionary[String, int] = {}
	var gone: Dictionary[String, bool] = {}
	for entry: Dictionary in selections:
		var shown: bool = in_view(entry)
		if shown: entry["seen"] = true
		if keep and entry.kind == "monster": continue
		if shown or not bool(entry.get("seen", false)) or (locked != null and entry.kind == "monster" and entry.actor.get_ref() == locked): continue
		counts[entry.key] = int(_out_of_view.get(entry.key, 0)) + 1
		if counts[entry.key] >= OUT_OF_VIEW_CHECKS: gone[entry.key] = true
	var loose: TwilightMonster = null
	if not keep and selections.is_empty() and not world.player.auto_enabled and is_instance_valid(world.selected_monster) and world.selected_monster != locked: loose = world.selected_monster
	if loose != null and not monster_in_view(loose):
		var key: String = str(monster_entry(loose).key)
		counts[key] = int(_out_of_view.get(key, 0)) + 1
		if counts[key] >= OUT_OF_VIEW_CHECKS:
			world.selected_monster = null
			if world.auto_target == loose: world.auto_target = null
	_out_of_view = counts
	if gone.is_empty(): return
	var primary: String = str(selections[0].key)
	selections = selections.filter(func(entry: Dictionary) -> bool: return not gone.has(entry.key))
	for key: String in gone: _out_of_view.erase(key)
	if gone.has(primary): _sync_primary()
	_refresh()

func append_target(entry: Dictionary) -> void:
	if entry.is_empty() or not valid(entry): return
	for old: Dictionary in selections:
		if old.key == entry.key: return
	entry["seen"] = in_view(entry)
	selections.append(entry)
	if selections.size() == 1: _sync_primary()
	_refresh()

func select_monster(monster: Node) -> void:
	if not is_instance_valid(monster) or monster.dead: return
	var entry: Dictionary = monster_entry(monster)
	append_target(entry)
	promote(str(entry.key))

func promote(key: String) -> void:
	prune()
	for index: int in range(selections.size()):
		if selections[index].key == key:
			var entry: Dictionary = selections[index]
			selections.remove_at(index)
			entry.erase("ranked") # chosen by hand now
			selections.push_front(entry)
			_sync_primary()
			_refresh()
			return

# NC mobile Arc Selector / 523 short selector 01C07070. Unlike selecting
# an explicit row, a tap sends the previous first entry all the way back.
func _pad_available() -> bool:
	return pointer == -2 and not world.hud.class_picker_initial and not world.hud.workspace.visible and not world.death_recovery.blocked()

func _remember_pad_front() -> void:
	_pad_front = selections[0] if selections.size() > 1 and _pad_available() else {}
	_pad_pressed = _pad_available()

func _rotate_pad_selection() -> void:
	var front: Dictionary = _pad_front
	var pressed: bool = _pad_pressed
	_pad_front = {}
	_pad_pressed = false
	if not _pad_available() or not OPTION_PREFS.enabled(OPTION_PREFS.PAD_SELECT_KEY,true): return
	prune()
	if front.is_empty():
		if pressed and selections.size() < 2: _select_by_rank()
		return
	if selections.size() < 2 or not is_same(front, selections[0]): return
	cancel_attack_once()
	selections.append(selections.pop_front())
	_sync_primary()
	_refresh()

## One target at a time: the pick replaces the selection, so taps go on through
## the ranks. Nothing found keeps what is selected.
func _select_by_rank() -> void:
	var target: TwilightMonster = pad_ranks.next(self, world)
	if target == null: return
	cancel_attack_once()
	selections.clear()
	var entry: Dictionary = monster_entry(target)
	entry["ranked"] = true
	append_target(entry)

## A target the pad's ranks picked, not the player's own finger: AUTO drops one
## it cannot reach, as it does with its own.
func primary_is_ranked() -> bool:
	return not selections.is_empty() and bool(selections[0].get("ranked", false))

func release_ranked() -> void:
	if not primary_is_ranked(): return
	selections.pop_front()
	_sync_primary()
	_refresh()

func _promote_row(index: int) -> void:
	if index >= 0 and index < listing.item_count: promote(str(listing.get_item_metadata(index)))

func clear_selection() -> void:
	selections.clear()
	_sync_primary()
	_refresh()

func _sync_primary() -> void:
	var target: TwilightMonster = null
	if not selections.is_empty() and selections[0].kind == "monster": target = selections[0].actor.get_ref() as TwilightMonster
	world.selected_monster = target
	world.auto_target = target
	world.auto_repath_timer = 0.0
	world.auto_stuck_time = 0.0
	world.auto_target_next_search_ms = 0
	if not world.player.has_manual_movement() and world.loot_pickup.mode == "idle": world.player.clear_click_path()

func _refresh() -> void:
	listing.clear()
	for index: int in range(selections.size()):
		var entry: Dictionary = selections[index]
		var caption: String
		if entry.kind == "monster":
			var actor: Node = entry.actor.get_ref()
			caption = "Lv.%d %s" % [int(actor.monster_level),str(actor.monster_name)]
		else: caption = "NPC · %s" % str(entry.record.get("name",entry.record.get("id","NPC")))
		var row: int = listing.add_item("%d. %s" % [index+1,caption])
		listing.set_item_metadata(row,entry.key)
	if listing.item_count > 0: listing.select(0)
	# As tall as its rows; more than five scroll.
	listing.custom_minimum_size.y = clampi(listing.item_count,1,5)*20+10
	panel.visible = not selections.is_empty()

func _all_targets() -> Array[Dictionary]:
	var targets: Array[Dictionary] = []
	for actor: Node in world.monsters_root.get_children():
		if actor is TwilightMonster and not actor.dead and not actor.concealed523 and not actor.hero_magic_only and actor.is_visible_in_tree() and not actor.is_queued_for_deletion(): targets.append(monster_entry(actor))
	targets.append_array(npc_entries())
	return targets

func _screen_center(entry: Dictionary) -> Vector2:
	var point: Vector2 = entry.actor.get_ref().global_position if entry.kind == "monster" else COORD.array_vector(entry.record.position)
	return COORD.world_to_screen(get_viewport(),point+Vector2(0,-28))

const PICK=preload("res://scripts/input/displayed_body_pick.gd")
const TARGET_INDEX=preload("res://scripts/skills/auto_area_targets.gd")
var _local_index: RefCounted
var using_actor_index:=false
var _npc_records: Array=[]
var _npc_count: int=-1
var _npc_id_lookup: Dictionary={}
var _npc_bins: Dictionary={}
const NPC_BIN:=256.0

func _index_npcs() -> void:
	var records: Array=world.field_map.data.get("npc_spawn",[]) if world.field_map!=null else []
	if is_same(records,_npc_records) and _npc_count==records.size():return
	_npc_count=records.size()
	_npc_records=records
	_npc_id_lookup.clear()
	_npc_bins.clear()
	for i: int in records.size():
		var row: Dictionary=records[i]
		_npc_id_lookup[str(row.get("id",i))]=i
		var cell:=Vector2i((COORD.array_vector(row.position)/NPC_BIN).floor())
		_npc_bins.get_or_add(cell,[]).append(i)

func _npc_at(i: int) -> Dictionary:
	var row: Dictionary=_npc_records[i]
	return {"kind":"npc","key":"n:%s:%s"%[str(world.active_map_id),str(row.get("id",i))],"map":str(world.active_map_id),"index":i,"record":row}

func _target_at(point: Vector2) -> Dictionary:
	_index_npcs()
	var controller: Variant=world.get("_current523_aden_play_controller")
	var bodies: Variant=controller.get("_town_npc_bodies") if controller!=null else null
	var named: String=bodies.name_at(point) if is_instance_valid(bodies) else ""
	if not named.is_empty() and _npc_id_lookup.has(named):return _npc_at(_npc_id_lookup[named])
	var front: Node2D
	var npc: int=-1
	var nearest: TwilightMonster
	var fraction:=1.0
	var at: Vector2=COORD.screen_to_world(get_viewport(),point)
	var inverse:=get_viewport().get_canvas_transform().affine_inverse()
	var pad:=maxf(inverse.x.length(),inverse.y.length())*76.0
	# The same position tracker owns movement notifications for touch and
	# area spells. Never attach two trackers to a moving actor.
	var index: RefCounted
	if world.original_skills!=null:
		index=world.original_skills._auto_area_targets
		using_actor_index=true
	else:
		if _local_index==null:_local_index=TARGET_INDEX.new()
		index=_local_index
	var bounds:=Rect2(at,Vector2.ZERO).grow(maxf(1024.0,pad))
	for monster: TwilightMonster in index.candidates(world.monsters_root,bounds):
		if monster.dead or monster.concealed523 or monster.hero_magic_only or not monster.is_visible_in_tree() or monster.is_queued_for_deletion():continue
		if not PICK.front(monster,front):continue
		var hit:=PICK.actor(monster,point)
		if hit==PICK.HIT:
			front=monster
		elif hit==PICK.NONE and front==null:
			# Legacy non-sprite fixtures and actors whose art is not mounted.
			var center: Vector2=COORD.world_to_screen(get_viewport(),monster.global_position+Vector2(0,-28))
			var radius:=clampf(float(monster.visual_height)*0.45,44.0,76.0)
			var value:=center.distance_squared_to(point)/(radius*radius)
			if value<fraction:
				fraction=value
				nearest=monster
	if is_instance_valid(bodies):
		# Use the same static spawn buckets for live NPCs and the legacy
		# proximity fallback. Only admitted nearby holders have body art.
		var first:=Vector2i((bounds.position/NPC_BIN).floor())
		var last:=Vector2i((bounds.end/NPC_BIN).floor())
		for x in range(first.x,last.x+1):
			for y in range(first.y,last.y+1):
				for i: int in _npc_bins.get(Vector2i(x,y),[]):
					var id:=str(_npc_records[i].get("id",""))
					var holder: Node2D=bodies.bodies.get(id)
					if not is_instance_valid(holder) or not holder.is_visible_in_tree() or not PICK.front(holder,front):continue
					if holder.has_meta("preview") and PICK.preview(holder.get_meta("preview"),point)==PICK.HIT:
						front=holder
						npc=i
	if front!=null:return _npc_at(npc) if npc>=0 else monster_entry(front)
	var small:=Rect2(at,Vector2.ZERO).grow(pad+32.0)
	var lo:=Vector2i((small.position/NPC_BIN).floor())
	var hi:=Vector2i((small.end/NPC_BIN).floor())
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1):
			for i: int in _npc_bins.get(Vector2i(x,y),[]):
				var entry:=_npc_at(i)
				if is_instance_valid(bodies) and bodies.bodies.has(str(entry.record.get("id",""))):continue
				var value:=_screen_center(entry).distance_squared_to(point)/(44.0*44.0)
				if value<fraction:
					fraction=value
					npc=i
	if npc>=0:return _npc_at(npc)
	return monster_entry(nearest) if nearest!=null else {}

func begin(event: InputEvent) -> void:
	if pointer != -2 or event.device == InputEvent.DEVICE_ID_EMULATION: return
	var pressed: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed or event is InputEventScreenTouch and event.pressed and not event.canceled
	if not pressed or world.hud.blocks_world_input(event.position): return
	var started: int = FRAME_HITCH.now()
	pointer = event.index if event is InputEventScreenTouch else -1
	origin = event.position
	previous = origin
	dragging = false
	first_target = _target_at(origin)
	if OPTION_PREFS.enabled(OPTION_PREFS.PRESS_NAME_KEY,false): _show_held_name(first_target)
	hold_clock = 0.0
	hold_repeats = 0
	gesture_before = {}
	for entry: Dictionary in selections: gesture_before[entry.key] = true
	gesture_map = str(world.active_map_id)
	gesture_window_visible = world.hud.workspace.visible
	gesture_section = str(world.hud.active_section)
	get_viewport().set_input_as_handled()
	FRAME_HITCH.detail("input.world_press", started)

func _show_held_name(entry: Dictionary) -> void:
	if not _named_target.is_empty(): _set_held_name(_named_target, false)
	_named_target = entry
	if not entry.is_empty(): _set_held_name(entry, true)

func _set_held_name(entry: Dictionary, shown: bool) -> void:
	if entry.kind == "monster":
		var actor: TwilightMonster = entry.actor.get_ref()
		if is_instance_valid(actor): actor.set_name_held(shown)
		return
	var controller: Variant = world.get("_current523_aden_play_controller")
	var bodies: Variant = controller.get("_town_npc_bodies") if controller != null else null
	if is_instance_valid(bodies): bodies.set_name_held(str(entry.record.get("id","")), shown)

func cancel_gesture() -> void:
	pointer = -2
	dragging = false
	first_target = {}
	_show_held_name({})
	hold_clock = 0.0
	hold_repeats = 0
	if is_instance_valid(overlay):
		overlay.trail = PackedVector2Array()
		overlay.refresh()

func _input(event: InputEvent) -> void:
	if pointer == -2: return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		cancel_gesture()
		get_viewport().set_input_as_handled()
		return
	if event.device == InputEvent.DEVICE_ID_EMULATION: return
	if event is InputEventScreenTouch and event.index == pointer and event.canceled:
		cancel_gesture()
		get_viewport().set_input_as_handled()
		return
	var move: bool = event is InputEventMouseMotion and pointer == -1 or event is InputEventScreenDrag and event.index == pointer
	var release: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and pointer == -1 or event is InputEventScreenTouch and not event.pressed and event.index == pointer
	if not move and not release: return
	if gesture_map != str(world.active_map_id):
		cancel_gesture()
		return
	var started: int = FRAME_HITCH.now()
	var point: Vector2 = event.position
	if move:
		if not dragging and point.distance_to(origin) >= 10.0:
			dragging = true
			_show_held_name({})
			append_target(first_target)
		if dragging:
			# Every drag draws the sweep trail and selects what it crosses
			# (no rectangle: user 2026-12-08 "사각형은 없애").
			_sweep(previous,point)
			var trail: PackedVector2Array = overlay.trail
			if trail.is_empty(): trail.append(origin)
			trail.append(point)
			if trail.size() > TRAIL_POINTS: trail = trail.slice(trail.size() - TRAIL_POINTS)
			overlay.trail = trail
			overlay.refresh()
		previous = point
	elif release:
		if dragging:
			_sweep(previous,point)
			# A drag that picked exactly one target is the same as tapping it.
			var added: Array[Dictionary] = []
			for entry: Dictionary in selections:
				if not gesture_before.has(entry.key): added.append(entry)
			if added.size() == 1 and valid(added[0]): _tap_target(added[0], _screen_center(added[0]))
		elif hold_repeats > 0: pass # the held ground press already clicked each second
		elif not world.hud.blocks_world_input(point):
			var target: Dictionary = _target_at(point)
			if not target.is_empty(): _tap_target(target, point)
			else: ground_click(point)
		cancel_gesture()
	get_viewport().set_input_as_handled()
	FRAME_HITCH.detail("input.world_drag" if move else "input.world_tap", started)

func _tap_target(target: Dictionary, point: Vector2) -> void:
	cancel_attack_once()
	append_target(target)
	promote(str(target.key))
	if target.kind == "npc":
		var id: String=str(target.record.get("id",""))
		var clicked: Vector2=COORD.screen_to_world(get_viewport(),point)
		if TOWN_NPCS.is_town_npc_id(id):world._set_click_destination(clicked,id)
		else:world._set_click_destination(COORD.array_vector(target.record.position))

func _sweep(a: Vector2,b: Vector2) -> void:
	var segment: Vector2 = b-a
	var hits: Array[Dictionary] = []
	for entry: Dictionary in _all_targets():
		var center: Vector2 = _screen_center(entry)
		var fraction: float = clampf((center-a).dot(segment)/maxf(segment.length_squared(),0.001),0.0,1.0)
		if center.distance_to(a+segment*fraction) <= 36.0: hits.append({"entry":entry,"fraction":fraction})
	hits.sort_custom(func(x: Dictionary,y: Dictionary) -> bool: return x.fraction < y.fraction)
	for hit: Dictionary in hits: append_target(hit.entry)
