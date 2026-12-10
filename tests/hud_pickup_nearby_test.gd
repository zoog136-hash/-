extends SceneTree
const ITEM_FIXTURE = preload("res://tests/support/original_item_fixture.gd")
## User list 2026-11-21 #25: a pickup button beside the 셀프 (self/auto)
## button. With the original UI pack it is the original Hud_AttackPad
## Nd_PickUp (Hud_Btn_Pad_Get.png, placed by the original beside Nd_Self),
## now always shown; a real ScreenTouch on it collects the nearby floor items
## one after another, walks to a farther one, and still takes a selected drop
## first. Without the pack the same controller entry is exercised directly.
## Everything written under user:// is put back at the end.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const COMBAT = preload("res://scripts/ui/original_ui/source_main_combat_bindings.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const ACQUIRE = preload("res://scripts/loot/source523_ground_acquisition.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var user_files: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("HUD_PICKUP_NEARBY_FAIL: ",label)
	return condition

func _initialize() -> void: call_deferred("run")

func frames(count: int = 6) -> void:
	for frame: int in range(count): await process_frame

func tap(at: Vector2) -> void:
	for pressed: bool in [true,false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.position = at; event.pressed = pressed
		root.push_input(event,true)
		await process_frame
	await frames(6)

func snapshot_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for file: String in dir.get_files(): user_files[path.path_join(file)] = FileAccess.get_file_as_bytes(path.path_join(file))
	for sub: String in dir.get_directories(): snapshot_user(path.path_join(sub))

func restore_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for sub: String in dir.get_directories(): restore_user(path.path_join(sub))
	for file: String in dir.get_files():
		var full: String = path.path_join(file)
		if not user_files.has(full): DirAccess.remove_absolute(full)
	for full: String in user_files:
		if full.get_base_dir() != path: continue
		var current: PackedByteArray = FileAccess.get_file_as_bytes(full) if FileAccess.file_exists(full) else PackedByteArray()
		if current != user_files[full]:
			var out := FileAccess.open(full,FileAccess.WRITE)
			if out != null: out.store_buffer(user_files[full]); out.close()

## Ground metadata the drops carry (a real kill's proven original entry with
## the pack; none for the fixture).
var floor_metadata: Dictionary = {}

func spawn(world: Node, item: String, at: Vector2) -> Button:
	var view: Button = world._spawn_ground_drop(item,at,1,"",floor_metadata.duplicate(true))
	if is_instance_valid(view): view.set("visible_since",Time.get_ticks_msec()-900)
	return view

## Original consumables proven as monster drops (NpcItemDropView), in order.
const FLOOR_CANDIDATES: Array[int] = [233, 887, 35201, 32422]

func floor_item(world: Node) -> String:
	# Original 523 only (#1513, 2026-12-09): the floor catalog by name held the
	# Inven "HP 물약" row; an original item reaches the floor only as a monster
	# drop entry with its NpcItemDropView proof (world._roll_drop ->
	# PATCH523_DROPS.ground_metadata), so the drops here are such entries.
	# #233 has no NpcItemDropView row in the original pack (②-helper pack run
	# 2026-12-10), so the first consumable that the original drop table really
	# drops (normal bless, no quest) is used: 887 (1014 rows), 35201, 32422.
	if not DEF.not_installed():
		for id: int in FLOOR_CANDIDATES:
			var entry: Dictionary = proven_entry(id)
			if entry.is_empty(): continue
			floor_metadata = D.ground_metadata(entry)
			evidence["floor_item_class_id"] = id
			return str(entry.item_name)
		# With the pack, a non-original fixture would only hide a broken proof.
		check(false, "the original pack proves a floor drop for one of %s" % str(FLOOR_CANDIDATES))
		return ""
	# No original pack (CI): the test fixture's potion
	# (tests/support/original_item_fixture.gd).
	return str(ITEM_FIXTURE.install(world, ["potion"]).get("potion", {}).get("name", ""))

## A monster drop entry of ItemClass `id` (normal bless, no quest) with the
## proof an original NpcItemDropView row gives, or {} without the pack.
func proven_entry(id: int) -> Dictionary:
	if DEF.not_installed(): return {}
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

## The original pickup button's touch area, or null.
func pickup_control(hud: Node) -> Control:
	var controller: Variant = hud.get("original_main_ui_controller")
	if not is_instance_valid(controller): return null
	var scene: Variant = controller.get("_combat_scene")
	if not is_instance_valid(scene): return null
	var node: Variant = scene.get("source_nodes").get(COMBAT.PICKUP_BUTTON)
	var button: Variant = node.get_meta("source_button") if is_instance_valid(node) and node.has_meta("source_button") else null
	var area: Variant = button.get("_input_area") if is_instance_valid(button) else null
	return area if area is Control else null

func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas()*(control.size*0.5)

func press(world: Node, control: Control) -> void:
	if control != null: await tap(center(control))
	else:
		world.loot_pickup.request_nearby()
		await frames(4)

func finish(world: Node) -> void:
	world.queue_free()
	await frames(4)
	restore_user("user://")
	print("HUD_PICKUP_NEARBY_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not evidence.has("floor"), "nearby drops collected with the pickup button on the source field")))
	quit(1 if not failures.is_empty() else 0)

func pickup_refusal(world: TwilightWorld) -> void:
	# The state machine needs a walkable floor even in CI without an installed
	# map. Use a small open grid with the actual Main pickup/ownership checks.
	var previous_field = world.field_map
	var previous_grid: AStarGrid2D = world.astar
	var previous_position: Vector2 = world.player.global_position
	var previous_auto: bool = world.player.auto_enabled
	world.field_map = null
	world.astar = AStarGrid2D.new()
	world.astar.region = Rect2i(0,0,12,12)
	world.astar.cell_size = Vector2.ONE * world.tile_size
	world.astar.update()
	var origin: Vector2 = world._cell_to_world(Vector2i(5,5))
	world.player.global_position = origin
	world.player.auto_enabled = true
	var item: String = "pickup regression"
	var metadata: Dictionary = {"item_record":{"name":item,"grade":"일반","slot":"material"}}
	var fresh: Button = world.ground_loot.spawn(item,origin,1,"",metadata)
	check(fresh != null, "fixture drop is placed by the real manager")
	if fresh != null:
		var fresh_id: String = fresh.get_meta("id")
		check(world._run_auto_ground_pickup() and world.loot_pickup.target_id == fresh_id and not world.loot_pickup.blocked.has(fresh_id), "a new drop waits for the visual lifetime")
		fresh.set("visible_since",Time.get_ticks_msec()-900)
		check(world._run_auto_ground_pickup() and int(world.inventory.get(item,0)) == 1, "the same drop is collected once after the wait")
	var collision_id := "pickup-regression-existing-owner"
	var physical_data: Dictionary = {"name":item}
	world.item_instances[collision_id] = physical_data
	var refused: Button = world.ground_loot.spawn(item,origin,1,"",metadata.merged({"physical_item":{"id":collision_id,"data":physical_data}}))
	var available: Button = world.ground_loot.spawn(item,origin+Vector2(40,0),1,"",metadata)
	check(refused != null and available != null, "fixture has a refused drop and an eligible neighbor")
	if refused != null and available != null:
		var refused_id: String = refused.get_meta("id")
		var refused_record: Dictionary = world.ground_loot.records[refused_id].duplicate(true)
		refused.set("visible_since",Time.get_ticks_msec()-900)
		available.set("visible_since",Time.get_ticks_msec()-900)
		check(world._run_auto_ground_pickup() and int(world.inventory.get(item,0)) == 2, "AUTO skips the refused drop and collects the next candidate")
		check(world.loot_pickup.blocked.has(refused_id) and not world._run_auto_ground_pickup(), "a mature refusal releases AUTO and throttles retries")
		check(world.ground_loot.records.get(refused_id) == refused_record and world.item_instances.get(collision_id) == physical_data, "failed acquisition preserves the floor record and existing owner")
		world.loot_pickup.select(refused)
		world.loot_pickup.request_selected()
		check(world.loot_pickup.mode == "idle" and world.pending_ground_pickup == null, "manual refusal clears the pending action")
	world.loot_pickup.map_changed()
	world.ground_loot.clear_map(world.ground_loot.current_map)
	world.inventory.erase(item)
	world.item_instances.erase(collision_id)
	world.field_map = previous_field
	world.astar = previous_grid
	world.player.global_position = previous_position
	world.player.auto_enabled = previous_auto

func run() -> void:
	snapshot_user("user://")
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	world._clear_monsters()
	if world.get("field_population") != null: world.field_population.set_process(false)
	await frames(30)
	var hud: Node = world.hud
	var player: Node2D = world.player
	evidence["origin"] = str(player.global_position)
	world._clear_drops()
	pickup_refusal(world)
	var item: String = floor_item(world)
	if not check(not item.is_empty(), "a floor item can be spawned"):
		await finish(world); return
	evidence["item"] = item
	check(world.loot_pickup.has_method("request_nearby"), "the pickup controller collects nearby drops")
	var control: Control = pickup_control(hud)
	evidence["original_button"] = control != null
	if control != null:
		var controller: Node = hud.original_main_ui_controller
		var scene: Node2D = controller._combat_scene
		var group: Node2D = scene.get("source_nodes").get(COMBAT.PICKUP_GROUP)
		check(is_instance_valid(group) and group.is_visible_in_tree() and control.is_visible_in_tree(), "the original pickup button shows with nothing selected")
		var self_node: Node2D = scene.get("source_nodes").get(22536)
		if is_instance_valid(self_node):
			var distance: float = center(control).distance_to(self_node.get_global_transform_with_canvas().origin)
			evidence["self_distance"] = distance
			check(distance < 140.0, "it sits beside the 셀프 button (%.0f px)" % distance)
	# 1. three drops within reach, nothing selected -> one press takes all
	var before: int = int(world.inventory.get(item,0))
	var spawned: int = 0
	for offset: Vector2 in [Vector2(14,0),Vector2(-12,8),Vector2(4,-14)]:
		if is_instance_valid(spawn(world,item,player.global_position+offset)): spawned += 1
	evidence["spawned"] = spawned
	if spawned == 0 and DEF.not_installed():
		# CI without the original pack has no source field to place drops on;
		# the button press has nothing to act on there.
		evidence["floor"] = "no source field without the original pack"
		check(not world.loot_pickup.request_nearby() and world.loot_pickup.mode == "idle", "no drop: the pickup request does nothing")
		await finish(world); return
	check(spawned == 3, "three floor drops are placed around the player")
	check(world.loot_pickup.selected_id.is_empty(), "no drop is selected")
	await press(world,control)
	evidence["near"] = [before,int(world.inventory.get(item,0)),world.ground_loot.views.size(),world.loot_pickup.mode,world.loot_pickup.blocked.size(),str(world.hud.get("last_message")) if world.hud.get("last_message") != null else ""]
	check(int(world.inventory.get(item,0)) == before+3 and world.ground_loot.views.is_empty(), "one press collects the three nearby drops")
	# 2. a farther drop: the press walks to it, then it is collected
	var far: Vector2 = player.global_position+Vector2(150,0)
	if bool(world._is_walkable_world(far)):
		spawn(world,item,far)
		before = int(world.inventory.get(item,0))
		await press(world,control)
		check(world.loot_pickup.mode == "manual" and not (player.get("click_path") as PackedVector2Array).is_empty(), "a farther drop starts the walk to it")
		player.global_position = far
		world._tick_manual_ground_pickup()
		await frames(2)
		check(int(world.inventory.get(item,0)) == before+1, "and it is collected on arrival")
	else: evidence["far"] = "not walkable here"
	# 3. a selected drop is taken first
	var selected: Button = spawn(world,item,player.global_position+Vector2(10,0))
	spawn(world,item,player.global_position+Vector2(-10,0))
	world.loot_pickup.select(selected)
	before = int(world.inventory.get(item,0))
	await press(world,control)
	check(not is_instance_valid(selected) or selected.is_queued_for_deletion() or not world.ground_loot.views.values().has(selected), "the selected drop is collected")
	check(int(world.inventory.get(item,0)) == before+2 and world.ground_loot.views.is_empty(), "the press takes the selected drop and then the other one")
	# 4. nothing around: the press does nothing
	before = int(world.inventory.get(item,0))
	await press(world,control)
	evidence["empty"] = [before,int(world.inventory.get(item,0)),world.loot_pickup.mode,world.ground_loot.views.size()]
	check(int(world.inventory.get(item,0)) == before and world.loot_pickup.mode == "idle", "with no drop around nothing happens")
	await finish(world)
