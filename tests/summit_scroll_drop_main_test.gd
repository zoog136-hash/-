extends SceneTree
## 오만의 탑 정상 이동 주문서 (160413) had no reachable source: its two original
## owners are never placed. The ordinary 10층 monsters that drop the 10층 scroll
## drop it too. Actual Main with the original pack: a real 10층 monster's own
## roll gives it, it lands on the floor, is picked up as the original item and
## takes the player from 10층 to 정상; other monsters and the rest of the 10층
## list are unchanged, and the item's page names the 10층 monsters.
const FRESH = preload("res://tests/support/fresh_start.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PROFILE = preload("res://tests/pack_profile.gd")
const ADDED = preload("res://scripts/loot/added_drops523.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const LOOT = preload("res://scripts/loot_drop.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const ACQUISITION = preload("res://scripts/acquisition523/item_acquisition523.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const TENTH: int = 22882
const SUMMIT: int = 22901
const TENTH_SCROLL: int = 130471
const WAIT_FRAMES: int = 900
const SEEDS: int = 60000
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SUMMIT_SCROLL_FAIL: ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var aside: Dictionary = FRESH.set_aside()
	check(not aside.has("error"), "the profile's earlier save is set aside: %s" % str(aside.get("error", "")))
	check(ADDED.items_of(53653) == [160413] and ADDED.items_of(53703).is_empty() and ADDED.npcs_of(TENTH_SCROLL).is_empty(), "only the 10층 kinds and only the summit scroll")
	# item_acquisition523.gd takes both answers as Array[int]: an untyped empty
	# list made the page of every other item a script error.
	check(ADDED.npcs_of(TENTH_SCROLL).is_typed() and ADDED.npcs_of(ADDED.SUMMIT_SCROLL).is_typed(), "the monsters of any item are a typed list")
	var installed: bool = PROFILE.pack_configured()
	if installed: await play()
	else: check(not "--summit-scroll" in OS.get_cmdline_user_args(), "the original pack is required")
	FRESH.restore(aside)
	print("SUMMIT_SCROLL_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, installed, "summit scroll from a real 10층 monster")))
	quit(0 if failures.is_empty() else 1)

func play() -> void:
	table()
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if check(QA.enter_game(world), "enter Main"):
		await QA.wait_for_aden_source(self, world)
		world.player.set_physics_process(false)
		world.player.set_auto_enabled(false)
		world.level = 95
		await tenth_floor()
	world.queue_free()
	await process_frame

## The added kinds are 10층's own and drop the 10층 scroll in the original.
func table() -> void:
	for npc: int in ADDED.SUMMIT_NPCS:
		check(DEF.related("NpcItemDropView", "NpcClassID", npc).any(func(row: Dictionary) -> bool: return int(row.ItemClassID) == TENTH_SCROLL), "%d drops the 10층 scroll" % npc)
	var shown: Dictionary = ACQUISITION.sources(ADDED.SUMMIT_SCROLL)
	var ids: Array = shown.get("drops", []).map(func(row: Dictionary) -> int: return int(row.npc_class_id))
	check(not ids.is_empty() and ids.all(func(id: int) -> bool: return id in ADDED.SUMMIT_NPCS), "the scroll's page names the 10층 monsters: %s" % [shown.get("drops", [])])
	evidence["page"] = shown.get("drops", []).slice(0, 5)
	var ordinary: Dictionary = ACQUISITION.sources(TENTH_SCROLL)
	check(ordinary.get("ok", false) and not ordinary.get("drops", []).is_empty(), "another item's page still lists its original monsters: %s" % [ordinary.get("problem", "")])

func tenth_floor() -> void:
	var regions: Array = []
	for territory: Dictionary in DEF.related("Territories", "LandID", TENTH):
		var entered: Dictionary = world.content523_enter_land(TENTH, [int(territory.StartX), int(territory.StartY), int(territory.EndX), int(territory.EndY)], world.ITEM523_SCROLL_ARRIVAL_WAIVE)
		if entered.ok: break
	if not check(int(world.orim_current_land().get("land_id", -1)) == TENTH, "10층 entered"): return
	regions = world.field_map.data.monster_spawn.filter(func(region: Dictionary) -> bool: return int(str(region.source_m_key).split(":")[2]) in ADDED.SUMMIT_NPCS)
	var kinds: Dictionary = {}
	for region: Dictionary in regions: kinds[int(str(region.source_m_key).split(":")[2])] = true
	check(kinds.size() >= 4, "10층 places these kinds: %s" % [kinds.keys()])
	var monster: Node = await living(regions)
	if not check(monster != null, "one of them stands on 10층"): return
	var plain: Dictionary = DROPS.candidates_for_roll(monster.loot_source_identity, world.loot_catalog, true)
	var started: int = Time.get_ticks_usec()
	var groups: Dictionary = ADDED.extend(plain, monster.loot_source_identity, world.loot_catalog)
	evidence["first_extend_ms"] = (Time.get_ticks_usec() - started) / 1000.0
	var expected: Array = plain.keys() + ["160413"]
	check(not plain.has("160413") and groups.keys() == expected, "exactly the scroll is added: %d -> %d" % [plain.size(), groups.size()])
	if not check(groups.has("160413") and plain.has(str(TENTH_SCROLL)) and groups["160413"].kind == plain[str(TENTH_SCROLL)].kind, "it is rolled in the group of the 10층 scroll"): return
	# The first roll of the game's own dice that gives it.
	var seed_found: int = -1
	var dice := RandomNumberGenerator.new()
	for value: int in SEEDS:
		dice.seed = value
		if LOOT.roll_detailed(monster.drop_items, false, world.loot_catalog, dice, monster.monster_name, monster.loot_source_identity).any(func(entry: Dictionary) -> bool: return int(entry.get("item_record", {}).get("source_item_class_id", 0)) == ADDED.SUMMIT_SCROLL):
			seed_found = value
			break
	evidence["kills_until_first"] = seed_found + 1
	if not check(seed_found >= 0, "the roll gives it within %d kills" % SEEDS): return
	# Out of reach until it lies there, so that nothing else picks it up first.
	world.player.global_position = monster.global_position + Vector2(400, 0)
	world.rng.seed = seed_found
	var before: Dictionary = world.inventory.duplicate()
	world._roll_drop(monster)
	var view: Node = await landed()
	if not check(view != null, "it lies on the floor"): return
	# A monster's stun can refuse a try, as in play. It wears off in the player's
	# own step, so that runs here; the 10층 monsters must not kill the taker.
	world.player.set_physics_process(true)
	var taken: bool = false
	var until: int = Time.get_ticks_msec() + 20000
	while not taken and is_instance_valid(view) and Time.get_ticks_msec() < until:
		# Where the item lies, as the game's own pickup walks to: the button's
		# corner is 45 px off and can be behind a wall.
		world.player.global_position = view.get_meta("world_position")
		world.hp = world._effective_max_hp()
		taken = world._collect_ground_drop(view)
		if not taken: await process_frame
	world.player.set_physics_process(false)
	check(taken, "it is picked up: %s" % world.hud.message_label.text)
	var name: String = scroll_name()
	check(int(world.inventory.get(name, 0)) == int(before.get(name, 0)) + 1, "%s is in the bag" % name)
	world.item_use_cooldowns.clear()
	world.portal_cooldown = 0.0
	var used: Dictionary = STACK.try_use(world, name)
	for frame: int in 3: await process_frame
	check(used.get("ok", false) and int(world.orim_current_land().get("land_id", -1)) == SUMMIT and int(world.inventory.get(name, 0)) == int(before.get(name, 0)), "10층 -> 정상, one scroll used: %s" % str(used.get("reason", used.get("message", ""))))
	check(await living(world.field_map.data.monster_spawn) != null, "monsters stand on 정상")
	world.portal_cooldown = 0.0
	var left: Dictionary = world.return_current523_source_to_aden()
	check(left.get("ok", false) and int(world.orim_current_land().get("land_id", -1)) == 4, "and the player can go home: %s" % str(left.get("reason", "")))

func living(regions: Array) -> Node:
	var ids: Dictionary = {}
	for region: Dictionary in regions: ids[region.id] = true
	for region: Dictionary in regions.slice(0, 12):
		var near: Dictionary = world.field_map.nearest_clear_point(world.field_map.coordinates.to_world(Vector2((region.source_rect as Rect2i).get_center())))
		if not near.ok: continue
		world.player.global_position = near.position
		for frame: int in WAIT_FRAMES / 10:
			await process_frame
			for slot: Dictionary in world.field_population.slots:
				if ids.has(slot.region.id) and is_instance_valid(slot.monster) and not slot.monster.dead: return slot.monster
	return null

## The scroll on the floor once it has been visible long enough to be taken.
func landed() -> Node:
	for frame: int in WAIT_FRAMES:
		await process_frame
		for id: String in world.ground_loot.records:
			var view: Node = world.ground_loot.views.get(id)
			if str(world.ground_loot.records[id]).contains(scroll_name()) and world.ground_loot.valid_view(view) and Time.get_ticks_msec() - view.visible_since > 1000: return view
	return null

func scroll_name() -> String: return str(DROPS.definition_id(str(ADDED.SUMMIT_SCROLL)).native_record.name)
