extends SceneTree

const CLASS_QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const ACQUIRE = preload("res://scripts/loot/source523_ground_acquisition.gd")
const LOOT = preload("res://scripts/loot_drop.gd")
const COMBAT = preload("res://scripts/ui/original_ui/source_main_combat_bindings.gd")
## Original 523 only (f7c4758b3 / 8abedfc6f / d7736a8b2, 2026-12-08..09): the
## Inven "HP 물약" name record, the name catalog's equipment_by_grade pools and
## name-pool ("drop") monsters are gone; an item reaches the floor only as an
## original drop entry. The suite uses the first original consumable that the
## original NpcItemDropView really drops (as hud_pickup_nearby_test does),
## original equipment records per grade from that same table, and original
## NPC actors from the field's own spawn records for the boss and real-kill rolls.
const FLOOR_CANDIDATES: Array[int] = [233, 887, 35201, 32422]

var world: TwilightWorld
var failures: Array[String] = []
var checks: int = 0
var potion: String = ""
var floor_metadata: Dictionary = {}
var evidence: Dictionary = {}

func _initialize() -> void: call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		print("GROUND_LOOT FAIL: ", message)

func age(view: Button) -> void:
	view.set("visible_since", Time.get_ticks_msec() - 900)

func clear() -> void:
	world.player.set_auto_enabled(false)
	world.loot_pickup.cancel()
	world._clear_drops()
	world._clear_combat_actions()
	world.player.clear_click_path()

func point_at(radius: float) -> Vector2:
	for i: int in range(32):
		var point: Vector2 = world.player.global_position + Vector2.from_angle(float(i) * TAU / 32) * radius
		if not world._is_walkable_world(point): continue
		var path: PackedVector2Array = world.find_world_path(world.player.global_position, point)
		# Direct source-grid routes legitimately contain one endpoint.
		if not path.is_empty() and path[-1].distance_to(point) < 50: return point
	return world.player.global_position

func walk_until_empty(limit: int = 360) -> int:
	var frames: int = 0
	while not world.ground_loot.views.is_empty() and frames < limit:
		world._process(1.0 / 60.0)
		await physics_frame
		frames += 1
	return frames


## A monster drop entry of ItemClass `id` (normal bless, no quest) with the
## proof an original NpcItemDropView row gives (hud_pickup_nearby_test).
func proven_entry(id: int) -> Dictionary:
	for row: Dictionary in DEF.related("NpcItemDropView","ItemClassID",id):
		var npc: Dictionary = DEF.row("NpcClass",int(row.get("NpcClassID",0)))
		if npc.is_empty(): continue
		D._current_source_document({"source_input_identity":DEF.identity(),"current_source_admitted":true,"source_npc_id":int(npc.ID),"source_sprite_id":npc.get("Sprite"),"source_desc_id":npc.get("DescId"),"source_name":npc.get("Name")})
		for drop: Variant in D.data().get("drops",{}).get(str(int(npc.ID)),[]):
			if not drop is Dictionary or int(drop.get("ItemClassID",0)) != id or int(drop.get("Bless",0)) != 1 or int(drop.get("RequiredQuestID",-1)) != 0: continue
			var item: Dictionary = D.variant_item(D.definition_id(str(id)).get("native_record",{}),1)
			item["source_m_item_id"] = id; item["bless_state"] = "normal"
			var proof: Dictionary = {"source_snapshot":"patch523","source_npc_id":int(npc.ID),"source_item_class_id":id,"bless_raw":1,"bless_state":"normal","required_quest_id":0,"source_rows":[drop.duplicate(true)],"selection_policy":"host_uniform_distinct_items_then_distinct_variants","quantity_policy":"host_one"}
			item["source_m_drop_proof"] = proof
			if ACQUIRE._proof_problem(item,proof,1).is_empty(): return {"item_name":str(item.name),"quantity":1,"item_record":item,"source_m_drop_proof":proof}
	return {}

func resolve_potion() -> bool:
	for id: int in FLOOR_CANDIDATES:
		var entry: Dictionary = proven_entry(id)
		if entry.is_empty(): continue
		floor_metadata = D.ground_metadata(entry)
		potion = str(entry.item_name)
		evidence["floor_item_class_id"] = id
		return true
	return false

## The proven original floor consumable, as a real drop entry places it.
func spawn_potion(at: Vector2, quantity: int = 1, batch: String = "") -> Button:
	return world._spawn_ground_drop(potion, at, quantity, batch, floor_metadata.duplicate(true))

## One original equipment record per drop grade, taken from items the original
## NpcItemDropView table really drops (first row order; no name catalog).
## A grade the drop table never drops (e.g. 유일) is taken from the original
## ItemClass table instead: such an item reaches the floor only when a player
## drops it, and its floor visual is the same grade visual.
func equipment_by_grade() -> Dictionary:
	var found: Dictionary = {}
	var seen: Dictionary = {}
	var origin: Dictionary = {}
	for source: Array in [["NpcItemDropView","ItemClassID"],["ItemClass","ID"]]:
		var ids: Variant = DEF.column(str(source[0]),str(source[1]))
		if ids == null: continue
		for raw: Variant in ids:
			if found.size() == TwilightDropVisual.GRADES.size(): break
			var id: int = int(raw)
			if id <= 0 or seen.has(id): continue
			seen[id] = true
			var item: Dictionary = D.variant_item(D.definition_id(str(id)).get("native_record",{}),1)
			if item.is_empty() or not D.equipment(item): continue
			var grade: String = str(item.get("grade",""))
			if grade in TwilightDropVisual.GRADES and not found.has(grade):
				found[grade] = item
				origin[grade] = "%s#%d" % [source[0],id]
	evidence["graded_equipment"] = {"scanned_items":seen.size(),"origin":origin}
	return found

func spawn_record(item: Dictionary, at: Vector2) -> Button:
	return world._spawn_ground_drop(str(item.name), at, 1, "", {"item_record":item.duplicate(true)})

## The field's own spawn records (field_population.records, admitted as
## _spawn does). A record built from the NPC table alone has no spawn view or
## territory: Monster.setup refuses it (partial_source_identity) and frees the
## actor. The first bank of a body may also be spread over frames: try again.
func field_actor() -> TwilightMonster:
	var population: Node = world.field_population
	var map_id: String = str(world.field_map.data.map_id)
	var best: Dictionary = {}
	var tried: int = 0
	for name: String in population.record_kinds():
		var resolved: Dictionary = population._patch523_resolved_admission(population.record_of(name))
		if not resolved.get("ok", false) or not resolved.get("applied", false): continue
		var record: Dictionary = population.SOURCE_M_PORT.apply(resolved.record, map_id)
		if record.is_empty(): continue
		var projected: Dictionary = world.patch523_npc_spells.catalog.project_actor_record(record)
		if int(projected.get("xp", 0)) < 1: continue
		var identity: Dictionary = D.identity(projected, world.patch523_npc_spells.catalog)
		if identity.get("current_source_admitted") != true: continue
		var seed_value: int = drop_seed_of(identity, false)
		tried += 1
		# The NPC whose unchanged original rates drop soonest.
		if seed_value > 0 and (best.is_empty() or seed_value < int(best.seed)): best = {"record":record, "seed":seed_value}
		if tried >= 40: break
	evidence["field_records"] = tried
	if best.is_empty(): return null
	for attempt: int in 600:
		var actor: TwilightMonster = world.MONSTER_SCENE.instantiate()
		world.monsters_root.add_child(actor)
		if actor.setup(best.record.duplicate(true), world.player, world, null): return actor
		evidence["spawn_hold"] = str(actor.get_meta("patch523_spawn_hold", ""))
		await process_frame
	return null

## A production Monster.tscn actor from the field, as the boss or a normal roll.
func native_actor(boss: bool) -> TwilightMonster:
	var catalog: Variant = world.patch523_npc_spells.catalog if world.get("patch523_npc_spells") != null else null
	if catalog == null: return null
	var actor: TwilightMonster = await field_actor()
	if actor == null: return null
	actor.set_physics_process(false)
	evidence["native_actor_%s" % ("boss" if boss else "normal")] = {"npc":actor.source_m_npc_id,"name":actor.monster_name}
	check(actor.loot_source_identity.get("current_source_admitted") == true, "the field's own spawn carries its admitted drop identity")
	# Fixture: the boss roll set on this original NPC (no original boss flag).
	if boss: actor.is_boss = true
	return actor

## The first seed whose unchanged original-rate roll for `actor` (called
## directly through world._roll_drop, as the boss section does) yields a drop.
## Candidates and chances are untouched.
func drop_seed(actor: TwilightMonster) -> int:
	return -1 if actor == null else drop_seed_of(actor.loot_source_identity, actor.rolls_boss_drops())

func drop_seed_of(source: Dictionary, boss: bool) -> int:
	# _on_monster_died stamps the clock offset before the roll; do the same.
	var identity: Dictionary = source.duplicate(true)
	identity["source_clock_offset_minutes"] = int(world.ui_preferences.get("patch523_source_clock_offset_minutes",540))
	var groups: Dictionary = D.candidates_for_roll(identity, world.loot_catalog, true)
	var rng := RandomNumberGenerator.new()
	for seed_value: int in range(1, 5000):
		rng.seed = seed_value
		if not LOOT.roll_patch523(groups, boss, rng).is_empty(): return seed_value
	return -1

func finish_skipped(reason: String) -> void:
	print("GROUND_LOOT_SYSTEM_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"evidence":evidence}, false, reason)))
	world.queue_free()
	await process_frame
	quit(1 if not failures.is_empty() else 0)

## A walkable, non-safe 523 host floor point within the AUTO scan radius that
## the production route query cannot reach from a walkable start. Starts: the
## loot arena, then seeded landings on the same field. Nothing is edited.
func unreachable_pair(origin: Vector2) -> Array[Vector2]:
	var f: PlayableField = world.field_map as PlayableField
	var found: Array[Vector2] = []
	if f == null: return found
	var starts: Array[Vector2] = [origin]
	if f.has_method("random_landing"):
		var random := RandomNumberGenerator.new()
		random.seed = 523
		for attempt: int in 24:
			var p: Vector2 = f.random_landing(random, origin, 480.0, 4800.0)
			if p.is_finite() and f.walkable(p) and not f.is_safe(p): starts.append(p)
	var radius: float = world._ground_pickup_radius()
	var searched: int = 0
	for start: Vector2 in starts:
		for ring: int in range(6, 23, 2):
			var distance: float = float(ring) * 20.0
			for side: int in range(24):
				var q: Vector2 = start + Vector2.from_angle(float(side) * TAU / 24.0) * distance
				if not f.walkable(q) or f.is_safe(q): continue
				searched += 1
				var route: PackedVector2Array = world.find_world_path(start, q)
				if route.is_empty() or route[-1].distance_to(q) > radius:
					evidence["unreachable"] = {"start":[start.x,start.y],"end":[q.x,q.y],"searched":searched}
					found.assign([start, q])
					return found
	evidence["unreachable"] = {"searched":searched}
	return found

func isolate_population() -> void:
	# Map and save/load transitions can respawn enemies immediately even when
	# population _process is paused. This suite tests ground-loot physics, GUI,
	# AUTO, and persistence, not hundreds of unrelated combat AI actors.
	world.field_population.set_process(false)
	# The AI users hunt on the same field and hit the next monster themselves
	# (ai_user_service.resolve_strike), which is not this hero's attack.
	world.ui_preferences[world.ai_users.SETTING_ENABLED] = false
	world.ai_users.clear_actors()
	world._clear_monsters()
	check(world.monsters_root.get_child_count() == 0, "ground loot isolation clears map transition mobs")

## The pickup control the player actually sees: with the original 523 UI the
## TWILIGHT overlay's 줍기 button is hidden (source_main_hud
## sync_legacy_visibility, since 49cddad6e) and the original Hud_AttackPad
## Nd_PickUp takes the selected drop first; without it, the overlay button.
func pickup_target() -> Control:
	var controller: Variant = world.hud.get("original_main_ui_controller")
	if is_instance_valid(controller) and bool(controller.get("_combat_owns_pickup")):
		var scene: Variant = controller.get("_combat_scene")
		var node: Variant = scene.get("source_nodes").get(COMBAT.PICKUP_BUTTON) if is_instance_valid(scene) else null
		var button: Variant = node.get_meta("source_button") if is_instance_valid(node) and node.has_meta("source_button") else null
		var area: Variant = button.get("_input_area") if is_instance_valid(button) else null
		if area is Control: return area
	return world.loot_pickup.pickup_button

func pointer(view: Control, use_touch: bool) -> void:
	var point: Vector2 = view.get_global_transform_with_canvas() * (view.size * 0.5)
	for pressed_value: bool in [true, false]:
		if use_touch:
			var touch := InputEventScreenTouch.new()
			touch.index = 0
			touch.position = point
			touch.pressed = pressed_value
			root.push_input(touch, true)
		else:
			var mouse := InputEventMouseButton.new()
			mouse.button_index = MOUSE_BUTTON_LEFT
			mouse.position = point
			mouse.pressed = pressed_value
			root.push_input(mouse, true)

## The control the GUI hit test finds at `control`'s centre (diagnostics).
func hovered_at(control: Control) -> String:
	var motion := InputEventMouseMotion.new()
	motion.position = control.get_global_transform_with_canvas() * (control.size * 0.5)
	root.push_input(motion, true)
	var hovered: Control = root.gui_get_hovered_control()
	return str(hovered.get_path()) if hovered != null else "<none>"

func _run() -> void:
	# The former legacy_aden_faith_fixture redirect re-ran this suite on the
	# pre-PNG A3 layout only when the native PNG pack was installed. That pack,
	# its registry and the fixture were removed in f7c4758b3 (2026-12-09: the
	# original 523 host field is the only field), so the suite runs directly on
	# the 523 host. It was a runner redirect, not an assertion.
	world = (load("res://Main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	check(CLASS_QA.enter_game(world), "actual class selection enters gameplay")
	world.set_process(false)
	world.save_timer = -10000
	isolate_population()
	# Without the original 523 pack there is no host field and no original item
	# or drop record: nothing in this suite can run.
	if not PRESENCE.definitions() or world.field_map == null:
		await finish_skipped("523 host field, original floor items and NPC drop rolls")
		return
	check(resolve_potion(), "the original pack proves a floor drop for one of %s" % str(FLOOR_CANDIDATES))
	if potion.is_empty(): quit(1); return
	var origin: Vector2 = preload("res://tests/active_source_test_positions.gd").combat(world,[Vector2(30,0),Vector2(90,0),Vector2(-90,0),Vector2(260,0)])
	check(origin.is_finite(),"loot arena has real walkable source paths")
	if not origin.is_finite(): quit(1); return
	world.player.global_position = origin
	var before: int = int(world.inventory.get(potion, 0))
	var view: Button = spawn_potion(origin)
	check(view != null and world.ground_loot.records.size() == 1, "spawn creates an authoritative world record")
	check(int(world.inventory.get(potion, 0)) == before, "spawn never grants inventory")
	check(not world._collect_ground_drop(view), "minimum visual lifetime prevents instant collection")
	view.pressed.emit()
	check(world.loot_pickup.selected_id == str(view.get_meta("id")), "first click selects ID")
	check(world.loot_pickup.overlay.visible and int(world.inventory.get(potion, 0)) == before, "selection shows name and grade without grant")
	age(view)
	world.loot_pickup.pickup_button.pressed.emit()
	check(int(world.inventory.get(potion, 0)) == before + 1, "pickup button grants nearby item")
	check(world.drops_root.get_child_count() == 0, "collection removes sprite and effects synchronously")
	check(not world._collect_ground_drop(view), "stale ID cannot grant twice")
	clear()

	# Every grade uses actual DB images when available; forced generation occurs
	# only in this development test, with the real probability table untouched.
	var graded: Dictionary = equipment_by_grade()
	for grade: String in TwilightDropVisual.GRADES:
		check(graded.has(grade), "available original equipment grade " + grade)
		if not graded.has(grade): continue
		view = spawn_record(graded[grade], origin)
		check(view != null, "original equipment floor record " + grade)
		if view == null: continue
		var visual: TwilightDropVisual = view.get("visual")
		check(str(view.get_meta("grade")) == grade, "grade uses the original record " + grade)
		check(visual.rank == TwilightDropVisual.GRADES.find(grade), "correct beam threshold " + grade)
		check(visual.texture != null or not (world.catalog_image_index as Dictionary).get("아이템",{}).has(str(graded[grade].name)), "uses actual image or fallback " + grade)
		check(world._is_walkable_world(view.get_meta("world_position")), "drop is on walkable terrain " + grade)
		for other: Button in world.ground_loot.views.values():
			if other != view: check((other.get_meta("world_position") as Vector2).distance_to(view.get_meta("world_position")) >= 35.9, "simultaneous drops spread without overlapping")
	check(TwilightDropVisual.COLORS[2] == Color("3b99ff"), "Rare blue")
	check(TwilightDropVisual.COLORS[3] == Color("ff5360"), "Hero red")
	check(TwilightDropVisual.COLORS[4] == Color("bd79ff"), "Legendary purple")
	check(TwilightDropVisual.COLORS[5] == Color("ffd450"), "Mythic gold")
	check(TwilightDropVisual.COLORS[6] == Color("4cf9cf"), "Unique emerald")
	clear()

	# Walk with the real CharacterBody2D physics, never teleport to the item.
	var distant: Vector2 = point_at(240)
	# An original drop entry is always one item (proof quantity_policy
	# "host_one", source523_ground_acquisition refuses any other count); the
	# former 3-count "HP 물약" floor stack has no original drop equivalent.
	view = spawn_potion(distant)
	age(view)
	before = int(world.inventory.get(potion, 0))
	view.pressed.emit()
	view.pressed.emit()
	check(world.loot_pickup.mode == "manual" and not world.player.click_path.is_empty(), "reclick starts manual path")
	check(int(world.inventory.get(potion, 0)) == before, "distant reclick cannot bypass radius")
	await walk_until_empty()
	check(world.player.global_position.distance_to(origin) > 100, "manual pickup physically walks")
	check(int(world.inventory.get(potion, 0)) == before + 1, "quantity granted after real manual walk")
	check(world.loot_pickup.mode == "idle", "manual path finishes cleanly")
	clear()
	world.player.global_position = origin

	# Pickup order: current hunt, then distance, then grade on tied distance.
	var near: Button = spawn_potion(point_at(100))
	var far: Button = spawn_potion(point_at(260), 1, world.ground_loot.begin_hunt_batch())
	age(near); age(far)
	world.player.set_auto_enabled(true)
	check(world._run_auto_ground_pickup(), "AUTO starts collection")
	check(world.loot_pickup.target_id == str(far.get_meta("id")), "current kill batch takes precedence")
	world.player.set_auto_enabled(false)
	check(world.loot_pickup.target_id.is_empty() and world.player.click_path.is_empty(), "AUTO OFF immediately clears pickup path")
	clear()
	world.player.global_position = origin
	var auto_items: Array[Button] = []
	for radius: float in [180.0, 280.0, 360.0]:
		view = spawn_potion(point_at(radius))
		age(view)
		auto_items.append(view)
	before = int(world.inventory.get(potion, 0))
	world.player.set_auto_enabled(true)
	check(world._run_auto_ground_pickup(), "AUTO acquires first distant drop")
	check(world.loot_pickup.target_id == str(auto_items[0].get_meta("id")), "nearest item first without kill batch")
	await walk_until_empty(600)
	check(world.ground_loot.views.is_empty(), "AUTO sequentially collects all three")
	check(int(world.inventory.get(potion, 0)) == before + 3, "three drops produce exactly three inventory grants")
	check(world.player.global_position.distance_to(origin) > 100, "AUTO walks using existing physics")
	check(world.player.auto_enabled, "AUTO remains on for combat resumption")
	check(world.loot_pickup.scan_count < 30, "scan frequency is bounded during movement")
	clear()
	world.player.global_position = origin

	# A stuck actor must stop retrying this ID and let the hunt continue.
	view = spawn_potion(point_at(240))
	age(view)
	world.player.set_auto_enabled(true)
	world._run_auto_ground_pickup()
	var blocked_id: String = str(view.get_meta("id"))
	world.loot_pickup.stuck_time = 2.3
	check(not world._run_auto_ground_pickup(), "stuck target does not hold AUTO forever")
	check(world.loot_pickup.blocked.has(blocked_id), "stuck ID receives a retry cooldown")
	check(world.ground_loot.valid_view(view), "skipping unreachable loot leaves it on the ground")
	world.loot_pickup.clock += 16
	world.loot_pickup.scan_time = 0
	world._run_auto_ground_pickup()
	world._set_click_destination(point_at(130))
	check(world.player.auto_enabled and world.loot_pickup.target_id.is_empty() and world.player.manual_navigation, "manual move cancels pickup task, retains AUTO and owns navigation")
	clear()

	# Identity, inaccessible endpoints, priority ties and vanished selections.
	world.player.global_position = origin
	view = spawn_potion(origin)
	age(view)
	var true_id: String = str(view.get_meta("id"))
	view.set_meta("id", "nonexistent")
	check(not world._collect_ground_drop(view), "unknown ID cannot grant inventory")
	view.set_meta("id", true_id)
	view.pressed.emit()
	world.ground_loot.records[true_id]["expires_at"] = Time.get_unix_time_from_system() - 1
	world.ground_loot.tick(0.5)
	world.loot_pickup.tick(0.1)
	check(world.loot_pickup.selected_id.is_empty() and not world.loot_pickup.overlay.visible, "expired selection cancels and hides pickup panel")
	clear()
	# Genuinely unreachable loot on the ORIGINAL 523 host grid. The former A3
	# disconnected_pair (RemakePlayableField, source c22aa61e...) and the legacy
	# AStar blocker branch were removed with those fields in f7c4758b3; the 523
	# host field has no AStar to edit. The same guarantee is asserted on the
	# live field: a walkable floor point for which the production route query
	# (world.find_world_path -> host field path) yields no route is skipped and
	# throttled. Original move masks are never modified.
	var unreachable: Array[Vector2] = unreachable_pair(origin)
	check(unreachable.size()==2,"523 host topology has a walkable loot endpoint with no original-grid route")
	if unreachable.size()!=2: quit(1); return
	world.player.global_position = unreachable[0]
	var impossible: Button = spawn_potion(unreachable[1])
	check(impossible!=null and (impossible.get_meta("world_position") as Vector2).distance_to(unreachable[1]) < 1.0,"unreachable endpoint is kept exactly by the real spawn")
	check(impossible!=null,"unreachable ground loot is an actual spawned world record")
	if impossible==null: quit(1); return
	var impossible_id: String = str(impossible.get_meta("id"))
	world.player.set_auto_enabled(true)
	# AUTO searches the route in slices (hunt_path_step): it holds the drop
	# while the search is pending and never walks, then lets it go.
	var stood: Vector2 = world.player.global_position
	var slices: int = 0
	while world._run_auto_ground_pickup() and slices < 600:
		slices += 1
		check(not world.loot_pickup._auto_route_work.is_empty() and world.player.click_path.is_empty(), "a pending search neither walks nor collects")
		await process_frame
	evidence["unreachable_slices"] = slices
	check(slices < 600 and world.player.global_position == stood and world.ground_loot.valid_view(impossible), "inaccessible endpoint is skipped after %d slices" % slices)
	check(world.loot_pickup.blocked.has(impossible_id), "inaccessible ID is throttled")
	clear()
	world.player.global_position = origin
	# Lowest and highest original grades found above (일반 vs the top one).
	var top_grade: String = "일반"
	for grade: String in TwilightDropVisual.GRADES:
		if graded.has(grade): top_grade = grade
	check(graded.has("일반") and top_grade != "일반", "two different original grades for the tie-break")
	var lower: Button = spawn_record(graded.get("일반",{}), origin + Vector2(90,0))
	var higher: Button = spawn_record(graded.get(top_grade,{}), origin - Vector2(90,0))
	var higher_id: String = str(higher.get_meta("id"))
	world.ground_loot.records[str(lower.get_meta("id"))]["position"] = [origin.x + 90, origin.y]
	world.ground_loot.records[higher_id]["position"] = [origin.x - 90, origin.y]
	check(world.loot_pickup._ranked_candidates(false,2) == [higher_id,str(lower.get_meta("id"))], "same-distance priority favors higher grade")
	clear()

	# Save all maps; retain IDs and real-time expiry; discard collected/duplicate
	# entries. Loading does not modify inventory.
	world.player.global_position = origin
	view = spawn_potion(origin)
	var saved_id: String = str(view.get_meta("id"))
	var saved_time: float = world.ground_loot.records[saved_id]["expires_at"]
	# One host map remains (world.maps; _set_map refuses any other id since
	# f7c4758b3). Other original Lands open through 523 travel, whose ground
	# loot step is exactly ground_loot.activate(<land map id>) +
	# loot_pickup.map_changed() (current523_aden_play_controller
	# _attach_source_population). That step is used here for a second Land.
	var original_map: String = world.ground_loot.current_map
	var second_map: String = "m523_land_1" if original_map != "m523_land_1" else "m523_land_2"
	world.ground_loot.activate(second_map)
	world.loot_pickup.map_changed()
	check(world.ground_loot.records.has(saved_id) and not world.ground_loot.views.has(saved_id), "map change hides old loot while retaining record")
	spawn_potion(world.player.global_position)
	var saved: Array = world._ground_drops_snapshot()
	check(saved.size() == 2, "snapshot covers two maps")
	before = int(world.inventory.get(potion, 0))
	world._save_game(true)
	world._clear_drops()
	world._load_game(true)
	isolate_population()
	check(world.ground_loot.records.size() == 2 and int(world.inventory.get(potion, 0)) == before, "real save file restores two maps without grant")
	world.ground_loot.activate(original_map)
	world.loot_pickup.map_changed()
	isolate_population()
	check(world.ground_loot.views.has(saved_id), "returning to region restores same ID")
	check(absf(float(world.ground_loot.records[saved_id]["expires_at"]) - saved_time) < 0.01, "travel/load do not reset expiry")
	world.player.global_position = origin
	view = world.ground_loot.views[saved_id]
	age(view)
	check(world._collect_ground_drop(view), "restored item can be picked up once")
	world._save_game(true)
	world._load_game(true)
	isolate_population()
	check(not world.ground_loot.records.has(saved_id), "collected item does not resurrect after save/load")
	var duplicate: Array = saved.duplicate(true)
	duplicate.append(duplicate[0].duplicate(true))
	duplicate[0]["state"] = "collected"
	duplicate[1]["expires_at"] = Time.get_unix_time_from_system() - 1
	world._restore_ground_drops(duplicate)
	check(world.ground_loot.records.size() == 1, "restore ignores collected and expired entries")
	world._restore_ground_drops([saved[0], saved[0]])
	check(world.ground_loot.records.size() == 1, "duplicate persisted IDs deduplicate")
	world.ground_loot.records[saved_id]["expires_at"] = Time.get_unix_time_from_system() - 1
	world.ground_loot.tick(0.5)
	check(world.ground_loot.records.is_empty() and world.drops_root.get_child_count() == 0, "10-minute expiry removes item and effects")
	clear()
	world.player.global_position = origin

	# Reloads repopulate ambient actors. Keep the GUI hit-test fixture stationary;
	# real player physics is exercised by the walking and combat sections.
	world._clear_monsters()
	world.player.set_physics_process(false)
	# Native mouse/touch through viewport GUI dispatch at different camera zooms.
	for viewport_size: Vector2i in [Vector2i(1280,720), Vector2i(960,540), Vector2i(1920,1080)]:
		root.size = viewport_size
		await process_frame
		for zoom: float in [0.8, 1.3]:
			world.player.camera.zoom = Vector2.ONE * zoom
			world.player.camera.position_smoothing_enabled = false
			world.player.camera.force_update_scroll()
			await process_frame
			for use_touch: bool in [false, true]:
				view = spawn_potion(origin + Vector2(35,0))
				age(view)
				before = int(world.inventory.get(potion, 0))
				await process_frame
				pointer(view, use_touch)
				check(world.loot_pickup.selected_id == str(view.get_meta("id")), "input selects at viewport %s zoom %s touch %s" % [viewport_size,zoom,use_touch])
				check(int(world.inventory.get(potion, 0)) == before, "first pointer interaction only selects")
				pointer(view, use_touch)
				check(int(world.inventory.get(potion, 0)) == before + 1, "second pointer interaction collects once")
				clear()
				view = spawn_potion(origin + Vector2(35,0))
				age(view)
				await process_frame
				pointer(view, use_touch)
				# Selecting puts the item's original icon on the pickup button, which
				# re-lays out the panel on the next frame; a player taps after it.
				await process_frame
				await process_frame
				var target: Control = pickup_target()
				var button_ready: Dictionary = {"selected":world.loot_pickup.selected_id,"target":str(target.get_path()),"visible":target.is_visible_in_tree(),"hovered":hovered_at(target)}
				pointer(target, use_touch)
				check(int(world.inventory.get(potion, 0)) == before + 2, "pickup button supports viewport %s zoom %s touch %s %s" % [viewport_size,zoom,use_touch,JSON.stringify(button_ready)])
				clear()
	root.size = Vector2i(1280,720)
	world.player.camera.zoom = Vector2.ONE
	world.player.set_physics_process(true)

	# Deterministic original-rate boss roll: discovered seed yields exactly
	# up to three equipment rolls and one separate potion; fixed seed is not a guarantee of three successes.
	# Original deterministic grade seed is preserved, but strict per-monster
	# loot pools now require an explicit item for every rolled grade.
	# Since f09d7c980 (2026-12-07) a boss repeats its roll set up to
	# BOSS_DROP_PASSES times and keeps at most MAX_BOSS_DROP_ITEMS; name-pool
	# monsters drop nothing (d7736a8b2), so the boss is an original NPC actor.
	var boss: TwilightMonster = await native_actor(true)
	check(boss != null, "an admitted original NPC actor for the boss roll")
	if boss == null: quit(1); return
	boss.global_position = origin
	var boss_seed: int = drop_seed(boss)
	check(boss_seed > 0, "a seed gives the original NPC boss roll a drop at unchanged chances")
	world.rng.seed = boss_seed
	before = int(world.inventory.get(potion, 0))
	var inventory_snapshot: Dictionary = world.inventory.duplicate(true)
	world._roll_drop(boss)
	var boss_cap: int = LOOT.MAX_BOSS_DROP_ITEMS + (1 if world.titles.source.powder_npcs.has(boss.source_m_npc_id) else 0)
	evidence["boss_drops"] = world.ground_loot.records.size()
	check(world.ground_loot.records.size() >= 1 and world.ground_loot.records.size() <= boss_cap, "boss original-rate rolls spawn at most the boss item cap")
	check(world.inventory == inventory_snapshot, "boss roll deposits only on ground")
	clear()
	world._clear_monsters()
	world.player.global_position = origin
	world.equipped_items.weapon = {"name":"테스트 활", "type":"활", "slot":"weapon", "attackKind":"ranged", "attackRangeCells":10, "ammo":"화살"}
	world.inventory["화살"] = 1000
	world.attack_power = 10000
	world.dex_stat = 100
	world.hp = 100000
	world.quickslots = []
	# An original NPC (normal roll: one potion, gear, material, currency and
	# graded material draw at most), killed by the real ranged AUTO attack.
	var live: TwilightMonster = await native_actor(false)
	check(live != null, "an admitted original NPC actor for the real kill")
	if live == null: quit(1); return
	live.hp = 1
	live.global_position = point_at(230)
	# The original fixed seed of this section. A dry-run seed search cannot
	# predict this roll: the death path draws from world.rng and applies the
	# Einasad/source-reward weights before _roll_drop.
	var live_seed: int = 146103
	check(not live.dead and not live.is_queued_for_deletion(), "the monster stands on the field before the attack")
	live.died.connect(func(monster: TwilightMonster) -> void:
		world.rng.seed = live_seed
		world._on_monster_died(monster))
	world.auto_target = live
	world.selected_monster = live
	world.auto_attack_timer = 0
	world.rng.seed = live_seed
	before = int(world.inventory.get(potion, 0))
	var inventory_before: Dictionary = world.inventory.duplicate(true)
	var xp_before: int = world.experience
	var gold_before: int = world.gold
	world.player.set_auto_enabled(true)
	for i: int in range(360):
		world._process(1.0 / 60.0)
		await physics_frame
		if world.drops_root.get_child_count() > 0: break
	check(world.drops_root.get_child_count() > 0, "real ranged AUTO attack kills and creates ground loot")
	check(int(world.inventory.get(potion, 0)) == before, "real ranged kill does not grant before pickup")
	evidence["real_kill_drops"] = world.ground_loot.records.size()
	check(world.ground_loot.records.size() >= 1 and world.ground_loot.records.size() <= 5, "real death respects the one-pass roll (potion, gear, material, currency, graded material)")
	check(world.experience > xp_before and world.gold > gold_before, "real death retains experience and adena")
	var expected_grants: Dictionary = {}
	for record: Dictionary in world.ground_loot.records.values():
		var item_name: String = str(record["item_name"])
		# Wallet currency and physical gear are owned by their own keys, not an
		# inventory count under the floor name; their pickup is covered by the
		# floor emptying below.
		var floor_item: Dictionary = record.get("item_record",{})
		if not (D.equipment(floor_item) or str(floor_item.get("slot","")) == "currency"):
			expected_grants[item_name] = int(expected_grants.get(item_name, 0)) + int(record["quantity"])
		check(int(world.inventory.get(item_name, 0)) == int(inventory_before.get(item_name, 0)), "real drop remains ungranted before walking " + item_name)
		check(world.ground_loot.views.has(str(record["id"])), "real drop creates a visible ID-backed view")
	var chase: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(chase)
	chase.setup({"name":"다음 사냥 대상", "hp":999999, "atk":1, "ac":0}, world.player, world, null)
	chase.global_position = point_at(320)
	chase.set_physics_process(false)
	var landed: int = world.player_attacks_landed
	await walk_until_empty(720)
	check(world.player_attacks_landed == landed and world.pending_attack.is_empty(), "the hero starts no attack before the drops are collected")
	check(world.ground_loot.views.is_empty() and world.player.global_position.distance_to(origin) > 80, "real kill loot is collected by walking")
	check(chase.damage_hit_count == 0, "all remaining drops precede the next attack")
	for item_name: String in expected_grants:
		check(int(world.inventory.get(item_name, 0)) == int(inventory_before.get(item_name, 0)) + int(expected_grants[item_name]), "real AUTO batch grants exactly once " + item_name)
	var resumed: bool = false
	for i: int in range(180):
		world._process(1.0 / 60.0)
		await physics_frame
		if not world.pending_attack.is_empty() or chase.hp < chase.max_hp:
			resumed = true
			break
	check(resumed and world.player.auto_enabled, "AUTO resumes attack against next monster after pickup")
	clear()
	world.queue_free()
	await process_frame
	print("GROUND_LOOT_SYSTEM checks=", checks)
	print("GROUND_LOOT_SYSTEM_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	if failures.is_empty():
		print("GROUND_LOOT_SYSTEM_OK: movement, GUI input, effects, IDs, AUTO, save and maps")
		quit(0)
	else:
		print("GROUND_LOOT_SYSTEM_FAILED: ", failures.size())
		quit(1)
