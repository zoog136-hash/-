extends Node

const COORD = preload("res://scripts/maps/world_coordinates.gd")
const UI = preload("res://scripts/ui/renewal_theme.gd")
const NativeList = preload("res://scripts/ui/native_touch_list.gd")
const NativeButton = preload("res://scripts/ui/native_touch_button.gd")
const TOWN_NPCS = preload("res://scripts/npc/source523_town_npcs.gd")
const SPRITE_SCENE = preload("res://scripts/ui/original_ui/sprite_scene.gd")
## Ground tap: the original 523 click ring scene (Fx_Circle_01 + burst/spark,
## additive) with its own one-shot clip. TWILIGHT 근사: the client's world
## tap marker is not in the tables; the attack pad click effect is reused at
## the tapped ground point and follows that point while the camera moves.
const CLICK_FX_MEMBER := "UI/Effect/Effect_Source/Fx_Attackpad_Click.csb"
const CLICK_FX_CLIP := "Fx_Click"
const CLICK_FX_LIFETIME := 1.5
## Holding the finger/button on the ground repeats the ground tap each second.
const HOLD_REPEAT_SECONDS := 1.0
## Attack button on a selected target out of reach walks there and strikes once.
const ATTACK_ONCE_TIMEOUT := 10.0
const ATTACK_ONCE_REPATH := 0.5
const TRAIL_POINTS := 24
var world: Node
var selections: Array[Dictionary] = []
var panel: PanelContainer
var listing: ItemList
var overlay: Control
var pointer: int = -2
var origin: Vector2
var previous: Vector2
var dragging: bool = false
var marquee: bool = false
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

func configure(owner_world: Node) -> void:
	world = owner_world
	panel = PanelContainer.new()
	panel.name = "OrderedTargetSelection"
	panel.position = Vector2(12,132)
	panel.size = Vector2(256,160)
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
	listing.custom_minimum_size = Vector2(238,112)
	listing.item_selected.connect(_promote_row)
	column.add_child(listing)
	overlay = preload("res://scripts/input/selection_overlay.gd").new()
	overlay.name = "TargetSelectionMarquee"
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.z_index = 11
	overlay.pack_provider = source_pack
	world.hud.get_node("Root").add_child(overlay)
	panel.hide()
	get_window().focus_exited.connect(cancel_gesture)
	get_viewport().size_changed.connect(cancel_gesture)

func _process(delta: float) -> void:
	if pointer != -2 and (gesture_map != str(world.active_map_id) or bool(world.hud.class_picker_initial) or world.hud.workspace.visible != gesture_window_visible or str(world.hud.active_section) != gesture_section): cancel_gesture()
	prune_clock += delta
	if prune_clock >= 0.2:
		prune_clock = 0.0
		prune()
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
	world._set_click_destination(clicked)

func play_click_effect(world_point: Vector2) -> Dictionary:
	var pack: RefCounted = source_pack()
	if pack == null: return {"ok": false, "code": "source_ui_pack_unavailable"}
	var fx: Node2D = SPRITE_SCENE.new()
	fx.name = "GroundClickFx"
	fx.z_index = 10
	world.hud.get_node("Root").add_child(fx)
	var configured: Dictionary = fx.configure(pack, CLICK_FX_MEMBER)
	if not configured.get("ok", false):
		fx.queue_free()
		return {"ok": false, "code": str(configured.get("error", configured.get("code", "source_click_fx_unavailable")))}
	var played: Dictionary = fx.play(CLICK_FX_CLIP, false)
	if not played.get("ok", false):
		fx.queue_free()
		return {"ok": false, "code": str(played.get("error", "source_click_fx_clip_missing"))}
	fx.clip_finished.connect(func(_clip: String) -> void: if is_instance_valid(fx): fx.queue_free())
	var entry: Dictionary = {"node": fx, "world": world_point, "until": Time.get_ticks_msec() + int(CLICK_FX_LIFETIME * 1000.0)}
	click_effects.append(entry)
	fx.position = COORD.world_to_screen(get_viewport(), world_point)
	return {"ok": true, "member": CLICK_FX_MEMBER, "clip": CLICK_FX_CLIP}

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
	if selections.is_empty() and overlay.markers.is_empty() and not overlay.active and overlay.trail.is_empty(): return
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

func append_target(entry: Dictionary) -> void:
	if entry.is_empty() or not valid(entry): return
	for old: Dictionary in selections:
		if old.key == entry.key: return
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
			selections.push_front(entry)
			_sync_primary()
			_refresh()
			return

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
	panel.visible = not selections.is_empty()

func _all_targets() -> Array[Dictionary]:
	var targets: Array[Dictionary] = []
	for actor: Node in world.monsters_root.get_children():
		if actor is TwilightMonster and not actor.dead and not actor.concealed523 and actor.is_visible_in_tree() and not actor.is_queued_for_deletion(): targets.append(monster_entry(actor))
	targets.append_array(npc_entries())
	return targets

func _screen_center(entry: Dictionary) -> Vector2:
	var point: Vector2 = entry.actor.get_ref().global_position if entry.kind == "monster" else COORD.array_vector(entry.record.position)
	return COORD.world_to_screen(get_viewport(),point+Vector2(0,-28))

func _target_at(point: Vector2) -> Dictionary:
	# Only a tap builds the final weak-ref entry. Large bosses have a wider
	# on-screen hit region while regular monsters keep their existing 44px radius.
	var closest: Node = null
	var nearest_fraction: float = 1.0
	for node: Node in world.monsters_root.get_children():
		if not node is TwilightMonster: continue
		var monster: TwilightMonster = node
		if monster.dead or monster.concealed523 or not monster.is_visible_in_tree() or monster.is_queued_for_deletion(): continue
		var center: Vector2 = COORD.world_to_screen(get_viewport(), monster.global_position + Vector2(0, -28))
		var radius: float = clampf(float(monster.visual_height) * 0.45, 44.0, 76.0)
		var fraction: float = center.distance_squared_to(point) / (radius * radius)
		if fraction < nearest_fraction:
			nearest_fraction = fraction
			closest = node
	var npc_match: Dictionary = {}
	var controller: Variant=world.get("_current523_aden_play_controller")
	var bodies: Variant=controller.get("_town_npc_bodies") if controller!=null else null
	var named: String=bodies.name_at(point) if is_instance_valid(bodies) else ""
	for entry: Dictionary in npc_entries():
		if not named.is_empty() and entry.record.get("id")==named:return entry
		var npc_distance: float = _screen_center(entry).distance_squared_to(point) / (44.0 * 44.0)
		if npc_distance < nearest_fraction:
			nearest_fraction = npc_distance
			npc_match = entry
			closest = null
	if closest != null: return monster_entry(closest)
	return npc_match

func begin(event: InputEvent) -> void:
	if pointer != -2 or event.device == InputEvent.DEVICE_ID_EMULATION: return
	var pressed: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed or event is InputEventScreenTouch and event.pressed and not event.canceled
	if not pressed or world.hud.blocks_world_input(event.position): return
	pointer = event.index if event is InputEventScreenTouch else -1
	origin = event.position
	previous = origin
	dragging = false
	first_target = _target_at(origin)
	marquee = first_target.is_empty()
	hold_clock = 0.0
	hold_repeats = 0
	gesture_before = {}
	for entry: Dictionary in selections: gesture_before[entry.key] = true
	gesture_map = str(world.active_map_id)
	gesture_window_visible = world.hud.workspace.visible
	gesture_section = str(world.hud.active_section)
	get_viewport().set_input_as_handled()

func cancel_gesture() -> void:
	pointer = -2
	dragging = false
	first_target = {}
	hold_clock = 0.0
	hold_repeats = 0
	if is_instance_valid(overlay):
		overlay.active = false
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
	var point: Vector2 = event.position
	if move:
		if not dragging and point.distance_to(origin) >= 10.0:
			dragging = true
			if not marquee: append_target(first_target)
		if dragging:
			if marquee:
				overlay.selection_rect = Rect2(origin,point-origin).abs()
				overlay.active = true
				overlay.refresh()
			else:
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
			if marquee:
				var rect: Rect2 = Rect2(origin,point-origin).abs()
				var candidates: Array[Dictionary] = _all_targets()
				candidates.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return _screen_center(a).distance_squared_to(origin) < _screen_center(b).distance_squared_to(origin))
				for entry: Dictionary in candidates:
					if rect.has_point(_screen_center(entry)): append_target(entry)
			else: _sweep(previous,point)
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

func _tap_target(target: Dictionary, point: Vector2) -> void:
	cancel_attack_once()
	append_target(target)
	promote(str(target.key))
	if target.kind == "npc":
		var id: String=str(target.record.get("id",""))
		var clicked: Vector2=COORD.screen_to_world(get_viewport(),point)
		if TOWN_NPCS.is_town_npc_id(id):world._set_click_destination(clicked,id)
		else:world._set_click_destination(clicked)

func _sweep(a: Vector2,b: Vector2) -> void:
	var segment: Vector2 = b-a
	var hits: Array[Dictionary] = []
	for entry: Dictionary in _all_targets():
		var center: Vector2 = _screen_center(entry)
		var fraction: float = clampf((center-a).dot(segment)/maxf(segment.length_squared(),0.001),0.0,1.0)
		if center.distance_to(a+segment*fraction) <= 36.0: hits.append({"entry":entry,"fraction":fraction})
	hits.sort_custom(func(x: Dictionary,y: Dictionary) -> bool: return x.fraction < y.fraction)
	for hit: Dictionary in hits: append_target(hit.entry)
