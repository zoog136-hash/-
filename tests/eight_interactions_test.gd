extends "res://tests/ui_pointer_transfer_test.gd"
## The input rules of docs/INTERACTION_FIXES_20261014_KO.md on actual Main by
## finger. Rewritten 2026-12-25: the previous version used the old item list, the
## old maps and their monsters, which left the game on 2026-12-09, so it stopped
## at its own first fixture. What it asserted and is held elsewhere:
##  - a stack to the floor, 취소, save and pick up: inventory_drag_drop523_test
##  - a canceled bag drag, flicks: ui_pointer_transfer_test
##  - old 지역 이동 list and map entry: gone with the old maps; teleport is the
##    original window (current523_map_teleport tests)
## Here: selecting and using by one and two taps, the name over the slot, one
## enhanced weapon over the floor and back, targets by drag, and the player's own
## walk before AUTO. Without the pack there is no ground to stand on: only the bag.
const COORD = preload("res://scripts/maps/world_coordinates.gd")
const POTION_ROW: Dictionary = {"name":"HP 물약","grade":"일반","type":"소모품","slot":"consumable","heal":55,"weight":3}
const SWORD_ROW: Dictionary = {"name":"낡은 장검","grade":"일반","type":"한손검","slot":"weapon","atk":5,"hit":0,"weight":50}
const FIELD := Vector2i(34212,32787)
var pack: bool = false
var swords: Array[String] = []

func run() -> void:
	snapshot_user("user://")
	root.size = Vector2i(1280,720)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000
	if not check(QA.enter_game(world,"기사"), "actual Main map entry"):
		finish(world)
		return
	hud = world.hud
	pack = PRESENCE.definitions()
	if pack: await QA.wait_for_aden_source(self,world)
	await frames(30)
	still()
	world._clear_monsters()
	if check(supply(), "three equal weapons and a stack of potions"):
		await taps()
		await name_over_slot()
		if not pack: await auto_button_and_target()
		if pack:
			await weapon_over_floor()
			if await out_of_the_village():
				await targets_by_drag()
				await own_walk_first()
	finish(world)

func still() -> void:
	world.set_process(false)
	world.save_timer = -100000
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	world.original_population.set_process(false)

func supply() -> bool:
	world.level = 80
	if pack:
		world.catalog_db["아이템"].append(world.source_item_definition(SWORD).get("native_record",{}))
		world._index_catalog_item_sources()
		var one: Dictionary = {"item_class_id":SWORD,"amount":1,"bless_raw":1,"enchant":0}
		for i: int in 3:
			if not SUPPLY.commit(world,[one.duplicate()],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}): return false
		for uid: String in world.item_instances:
			if int(world.item_instances[uid].get("record",{}).get("source_item_class_id",0)) == SWORD: swords.append(str(world.item_instances[uid].name)+"@@@"+uid)
		item = registrable_item(world)
	else:
		# Items come from the original pack only (2026-12-09): its own rows here.
		world.item_db.append(SWORD_ROW.duplicate())
		world.item_db.append(POTION_ROW.duplicate())
		world._grant_playtest_catalog_item(SWORD_ROW.name,3)
		for uid: String in world.item_instances:
			if world.item_instances[uid].name == SWORD_ROW.name: swords.append(SWORD_ROW.name+"@@@"+uid)
		item = POTION_ROW.name
		world.inventory[item] = 30
	swords.sort()
	world._update_hud()
	return swords.size() >= 3 and held() >= 2

func uid(ref: String) -> String: return ref.get_slice("@@@",1)

func open_bag(search: String = "") -> void:
	if not bag_open(): hud.toggle_inventory()
	await frames(30)
	evidence["bag"] = "original" if hud.original_inventory_is_open() else "twilight"
	if hud.original_inventory_is_open(): return
	var bag: Control = hud.lineage_inventory_ui
	bag.search_line.text = search
	bag._refresh_inventory_grid()
	bag._reflow()
	await frames()

## The middle of the slot that holds exactly this item.
func ref_point(ref: String) -> Vector2:
	if not hud.original_inventory_is_open():
		await open_bag(ref.get_slice("@@@",0))
		var slots: Dictionary = hud.lineage_inventory_ui.slot_buttons
		return center(slots[ref]) if slots.has(ref) else Vector2.INF
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	hud.original_inventory_scroll_by(4096.0)
	for attempt: int in 18:
		var slot: Variant = view._hits.get(ref,{}).get("control")
		if is_instance_valid(slot) and str(view.hit_at(center(slot)).get("reference","")) == ref: return center(slot)
		hud.original_inventory_scroll_by(-160.0)
		await process_frame
	return Vector2.INF

func worn() -> String: return str(world.equipped_items.get("weapon",{}).get("instance_id",""))

func taps() -> void:
	await open_bag()
	for ref: String in swords.slice(0,2):
		var at: Vector2 = await ref_point(ref)
		if not check(at.is_finite(), "the weapon has its own slot"): return
		hud.pointer_transfer.reset_tap_history()
		hud.lineage_inventory_ui.disarm_item_action()
		var before: String = worn()
		await tap(at)
		check(hud.lineage_inventory_ui.selected_item == ref and worn() == before, "one tap selects exactly this weapon and wears nothing")
		await tap(await ref_point(ref))
		check(worn() == uid(ref), "a second one wears exactly this one (%s, %s)" % [worn(),hud.message_label.text])
		await open_bag()
	world.hp = maxi(1,world._effective_max_hp()/4)
	world.item_use_cooldowns.clear()
	var count: int = held()
	var stack: String = item
	for entry: Dictionary in hud.lineage_inventory_ui._inventory_entries():
		if str(entry.get("name","")) == item and not str(entry.get("reference","")).is_empty(): stack = str(entry.reference)
	var potion: Vector2 = await ref_point(stack)
	if not check(potion.is_finite(), "the potion has a slot"): return
	hud.pointer_transfer.reset_tap_history()
	await tap(potion)
	check(held() == count, "one tap uses nothing")
	await tap(await ref_point(stack))
	check(held() == count-1, "a second one uses exactly one (%d -> %d, %s)" % [count,held(),hud.message_label.text])

func name_over_slot() -> void:
	await open_bag()
	var ref: String = swords[2]
	var at: Vector2 = await ref_point(ref)
	if not check(at.is_finite(), "the third weapon has a slot"): return
	hud.pointer_transfer.reset_tap_history()
	await tap(at)
	var bag: Control = hud.lineage_inventory_ui
	var hint: Label = bag.item_name_hint
	check(hint.is_visible_in_tree() and not hint.text.is_empty() and not hint.text.contains("@@@"), "the name shows over the slot without the item's own number: "+hint.text)
	check(hint.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the name takes no touch")
	var left: int = bag.item_name_until-Time.get_ticks_msec()
	check(left > 1500 and left <= 3000, "it stays three seconds: %d" % left)
	await create_timer(3.2,true,false,true).timeout
	await frames(2)
	check(not hint.visible and bag.selected_item == ref, "then only the name goes, the selection stays")
	if not pack: await preload("res://tests/inventory_item_name_checks.gd").run(self,swords[1],ref)

## The AUTO button by finger, no 지역 이동 window of our own, and no target
## readout at the top any more.
func auto_button_and_target() -> void:
	if bag_open(): hud.toggle_inventory()
	hud._close_workspace()
	await frames()
	var purse: int = world.gold
	var map: String = str(world.active_map_id)
	hud.open_npc_teleport()
	await frames()
	check(hud.workspace.find_child("NpcTeleportDestinations",true,false) == null and not hud.workspace.visible and world.gold == purse and str(world.active_map_id) == map, "without the original teleport window nothing opens, charges or travels")
	world.player.set_auto_enabled(true)
	await tap(center(hud.v20_auto_button))
	check(not world.player.auto_enabled, "a tap on the AUTO button turns it off")
	hud.show_target("must not reappear",10,10)
	world._update_target_hud()
	await frames()
	check(not is_instance_valid(hud.v20_target_panel) and not is_instance_valid(hud.target_panel) and hud.get_node_or_null("Root/TargetPanel") == null, "the removed target readout cannot be shown again")

## The bag of a run without the pack, searched: inventory_item_name_checks.gd.
func bag_search(text: String) -> Control:
	await open_bag(text)
	hud.lineage_inventory_ui.detail_active = false
	hud.lineage_inventory_ui._reflow()
	hud.pointer_transfer.cancel()
	await frames()
	return hud.lineage_inventory_ui

func point(control: Control) -> Vector2: return center(control)

func field_point() -> Vector2:
	var size: Vector2 = root.get_visible_rect().size
	for y: int in range(int(size.y*0.3),int(size.y*0.7),16):
		for x: int in range(16,int(size.x*0.5),16):
			if not hud.blocks_world_input(Vector2(x,y)) and not hud.original_source_pointer_capture_blocked(Vector2(x,y)): return Vector2(x,y)
	return Vector2.INF

func plain(value: Variant) -> Variant: return JSON.parse_string(JSON.stringify(value,"",true,true))

func on_floor(id: String) -> String:
	for key: String in world.ground_loot.records:
		if str(world.ground_loot.records[key].get("physical_item",{}).get("id","")) == id: return key
	return ""

func weapon_over_floor() -> void:
	var ref: String = swords[2]
	var id: String = uid(ref)
	var name: String = ref.get_slice("@@@",0)
	world.item_instances[id]["level"] = 7
	world._update_hud()
	var before: Variant = plain(world.item_instances[id])
	var count: int = int(world.inventory[name])
	await open_bag()
	var from: Vector2 = await ref_point(ref)
	var to: Vector2 = field_point()
	if not check(from.is_finite() and to.is_finite(), "the weapon and open ground are on screen"): return
	await lift(from,Vector2(-60,-10))
	drag(to,to-from)
	await process_frame
	touch(to,false)
	await frames(8)
	if not check(hud.original_drop_confirm_is_open() and world.item_instances.has(id), "the drop is asked about first"): return
	var popup: RefCounted = hud.original_main_ui_controller.drop_confirm_popup()
	if popup.stage == "keypad": popup._keypad_done()
	popup._confirm()
	await frames()
	var key: String = on_floor(id)
	if not check(not key.is_empty() and not world.item_instances.has(id) and int(world.inventory.get(name,0)) == count-1, "exactly this weapon lies on the floor (%s)" % hud.message_label.text): return
	check(plain(world.ground_loot.records[key].physical_item.data) == before, "the floor keeps its enhancement and everything else")
	check(world._save_game(true) == OK, "saved with the weapon on the floor")
	world._load_game(true)
	await QA.wait_for_aden_source(self,world)
	still()
	world._clear_monsters()
	key = on_floor(id)
	if not check(not key.is_empty() and not world.item_instances.has(id), "a load brings back the floor item, not a second one in the bag"): return
	var view: Button = world.ground_loot.views[key]
	world.player.global_position = view.get_meta("world_position")
	view.visible_since = Time.get_ticks_msec()-900
	world.player.set_auto_enabled(true)
	for i: int in 30:
		world._run_auto_ground_pickup()
		await process_frame
	check(world.ground_loot.valid_view(view) and world.loot_pickup.target_id != key, "AUTO leaves what the player put down")
	world.loot_pickup.select(view)
	world.loot_pickup.request_selected()
	await frames()
	check(world.player.auto_enabled and world.item_instances.has(id) and int(world.inventory.get(name,0)) == count, "picked up by hand while AUTO stays on")
	check(world.item_instances.has(id) and plain(world.item_instances[id]) == before, "the same weapon with everything it had")
	world.player.set_auto_enabled(false)
	world._set_item_locked(ref,true)
	check(not world._drop_inventory_reference(ref,world.player.global_position) and world.item_instances.has(id), "a locked weapon is not put down")
	world._set_item_locked(ref,false)
	var worn_ref: String = name+"@@@"+worn()
	check(not world._drop_inventory_reference(worn_ref,world.player.global_position) and world.item_instances.has(uid(worn_ref)), "the worn weapon is not put down")

## 글루디오 field: no townspeople under the finger, and AUTO may hunt.
func out_of_the_village() -> bool:
	if bag_open(): hud.toggle_inventory()
	hud._close_workspace()
	var waive: Array = world.ITEM523_TELEPORT_WAIVE.duplicate()+["MinLevel","LandCondition","CompetitionDungeonLand","NoSpell"]
	var entered: Dictionary = await world.content523_enter_land_loading(4,[FIELD.x-6,FIELD.y-6,FIELD.x+6,FIELD.y+6],waive,{})
	await frames(30)
	still()
	world._clear_monsters()
	world.player.camera.reset_smoothing()
	await frames()
	return check(entered.get("ok",false) and not world.field_map.is_safe(world.player.global_position), "in the field: %s" % str(entered))

func monster(at: Vector2) -> TwilightMonster:
	var made: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(made)
	made.setup({"name":"시험 몬스터","hp":900000,"ac":0},world.player,world,null)
	made.set_physics_process(false)
	made.global_position = COORD.screen_to_world(root,at)+Vector2(0,28)
	return made

func targets_by_drag() -> void:
	var actors: Array[TwilightMonster] = []
	for i: int in 3: actors.append(monster(Vector2(460+i*120,320)))
	await frames()
	var interaction: Node = world.world_interactions
	interaction.clear_selection()
	world.player.clear_click_path()
	await sweep(Vector2(460,320),Vector2(700,320))
	var chosen: Array = interaction.selections.map(func(entry: Dictionary) -> Object: return entry.actor.get_ref() if entry.kind == "monster" else null)
	if not check(chosen == actors and world.player.click_path.is_empty(), "a drag over three monsters selects them in order and does not walk"): return
	await tap(interaction.listing.get_global_transform_with_canvas()*interaction.listing.get_item_rect(2).get_center())
	chosen = interaction.selections.map(func(entry: Dictionary) -> Object: return entry.actor.get_ref() if entry.kind == "monster" else null)
	check(chosen == [actors[2],actors[0],actors[1]] and world.selected_monster == actors[2] and world.auto_target == actors[2], "its row in the list makes the third the first and keeps the others")
	actors[2].dead = true
	interaction.prune()
	check(interaction.selections.size() == 2 and world.selected_monster == actors[0], "a dead one goes, the next is the target")
	actors[0].life_id += 1
	interaction.prune()
	check(interaction.selections.size() == 1 and world.selected_monster == actors[1], "a monster that came back to life is not selected any more")
	var spot: Vector2 = COORD.screen_to_world(root,Vector2(810,320))+Vector2(0,28)
	var npc: Dictionary = {"id":"qa_selection_npc","name":"선택 시험 NPC","role":"guide","position":[spot.x,spot.y]}
	world.field_map.data.npc_spawn.append(npc)
	for entry: Dictionary in interaction.npc_entries():
		if entry.record == npc: interaction.selections.assign([entry])
	interaction._sync_primary()
	world.player.set_auto_enabled(true)
	world._run_auto_hunt()
	check(interaction.primary_is_npc() and world.player.auto_enabled and world.pending_attack.is_empty() and world.auto_target == null, "with an NPC selected AUTO waits and stays on")
	world.field_map.data.npc_spawn.erase(npc)
	interaction.prune()
	check(interaction.selections.is_empty(), "an NPC that is gone is not selected any more")
	world.player.set_auto_enabled(false)
	world._clear_monsters()
	await frames()

func sweep(from: Vector2, to: Vector2) -> void:
	touch(from,true)
	for step: int in range(1,5): drag(from.lerp(to,step/4.0),(to-from)/4.0)
	touch(to,false)
	await frames()

func own_walk_first() -> void:
	world.world_interactions.clear_selection()
	var goal: Vector2 = Vector2.INF
	var here: Vector2 = world.player.global_position
	for way: Vector2 in [Vector2(120,0),Vector2(-120,0),Vector2(0,90),Vector2(0,-90),Vector2(90,60),Vector2(-90,60)]:
		var at: Vector2 = COORD.world_to_screen(root,here+way)
		if world._is_walkable_world(here+way) and world._has_walk_line(here,here+way) and not hud.blocks_world_input(at): goal = here+way; break
	if not check(goal.is_finite(), "open ground to walk to"): return
	world.player.set_auto_enabled(true)
	await tap(COORD.world_to_screen(root,goal))
	var path: PackedVector2Array = world.player.click_path.duplicate()
	var foe: TwilightMonster = monster(Vector2.ZERO)
	foe.global_position = world.field_map.nearest_clear_point(goal+(goal-here)*0.4,24).position
	foe.home_position = foe.global_position
	check(world._is_walkable_world(foe.global_position) and not world.find_world_path(goal,foe.global_position).is_empty(), "a monster AUTO can reach from there")
	world._run_auto_hunt()
	check(world.player.auto_enabled and world.player.manual_navigation and not path.is_empty() and world.player.click_path == path, "a tap on the ground walks there; AUTO stays on and does not change the way")
	world.player.set_physics_process(true)
	var began: int = Time.get_ticks_msec()
	while Time.get_ticks_msec()-began < 15000 and world.player.has_manual_movement():
		await physics_frame
		world._run_auto_hunt()
	world.player.set_physics_process(false)
	check(not world.player.has_manual_movement() and world.player.global_position.distance_to(goal) <= 16.0, "it arrives (%.1f px off)" % world.player.global_position.distance_to(goal))
	began = Time.get_ticks_msec()
	while Time.get_ticks_msec()-began < 5000 and world.auto_target != foe and world.pending_attack.is_empty():
		world._run_auto_hunt()
		await process_frame
	check(world.player.auto_enabled and (world.auto_target == foe or not world.pending_attack.is_empty()), "then AUTO hunts again")
	world.player.set_touch_vector(Vector2(1,0))
	world._run_auto_hunt()
	check(world.player.auto_enabled and world.player.has_manual_movement(), "the stick goes first too and keeps AUTO on")
	world.player.set_touch_vector(Vector2.ZERO)
	world.player.set_auto_enabled(false)

func finish(target: Node) -> void:
	target.queue_free()
	await process_frame
	await process_frame
	restore_user("user://")
	print("EIGHT_INTERACTIONS_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, pack and evidence.get("bag") == "original", "the ground, the original bag and original gear")))
	quit(0 if failures.is_empty() else 1)
