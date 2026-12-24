extends "res://tests/skill_merchant_host_books_main_test.gd"
## The books of 익스플로전, 크리티컬 크래쉬 and 아머 피어싱 by touch on actual Main:
## the placed 마법상인 -> its goods row -> the answer -> 아데나 and bag -> two
## touches on the bag slot -> learned -> kept by a reload.
const NEW_SKILLS = preload("res://scripts/skills/combat_book_spells523.gd")
const GOODS := 51722 # MerchantGoods of 335302, the book of 익스플로전

func run() -> void:
	snapshot_user("user://")
	root.size = Vector2i(2000,897)
	for full: String in user_files:
		if full.get_file().begins_with("twilight_v20_save"): DirAccess.remove_absolute(full)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if check(QA.enter_game(world,"광전사"),"normal Main entry"):
		await frames(10)
		var ctl: Variant = world.hud.get("original_main_ui_controller")
		var runtime: Variant = world.get("source_shop")
		pack_mode = is_instance_valid(ctl) and ctl.get("_pack") != null and runtime != null and runtime.npc_definitions.problem.is_empty() and not runtime.npc_definitions.loaded_sha256.is_empty()
		if pack_mode: await _books()
		else: check(NEW_SKILLS.SPELLS.keys().all(func(spell: int) -> bool: return not world.original_skills.catalog.by_id.has(NEW_SKILLS.skill_id(spell))), "no original rows, no such skills")
	print("MISSING_ORIGINAL_SKILLS_TOUCH_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"metrics":metrics}, pack_mode, "the three books at the placed skill merchant")))
	world.queue_free()
	await frames(2)
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func _books() -> void:
	var merchant: Dictionary = {}
	for npc: Dictionary in world.field_map.data.get("npc_spawn",[]):
		if npc.get("source523_earth_object_spawn_id",0) == 258 and "shop" in npc.get("source523_actions",[]): merchant = npc
	if not check(not merchant.is_empty(), "기란 마법상인 stands on the field"): return
	for entry: Array in [["광전사",NEW_SKILLS.EXPLOSION,29,30],["광전사",NEW_SKILLS.CRASH,69,70],["총사",NEW_SKILLS.PIERCING,64,65]]:
		if world.job_class != entry[0] and not check(QA.enter_game(world,entry[0]), "select "+entry[0]): return
		await _book(merchant, NEW_SKILLS.skill_id(entry[1]), entry[2], entry[3])

func _book(merchant: Dictionary, id: String, below: int, level: int) -> void:
	var catalog: Object = world.original_skills.catalog
	var name: String = catalog.by_id[id].name
	var original: bool = id == NEW_SKILLS.skill_id(NEW_SKILLS.EXPLOSION)
	var row_of: Callable = func(row: Dictionary) -> bool: return (int(row.get("id",0)) == GOODS and not row.has("host_skill_id")) if original else row.get("host_skill_id","") == id
	world.level = below
	world.gold = 20000000
	await frames(4)
	var store: Object = await _open_by_touch(merchant)
	if not check(store != null, name+": touch the skill merchant"): return
	var index: int = store.goods().find_custom(row_of)
	if not check(index >= 0, name+": its book is listed"): return
	var before: PackedByteArray = _state()
	await _tap_row(store,index)
	metrics[name+" below"] = str(world.hud.message_label.text)
	check(not await _answer(true) and _state() == before, name+" below the level: "+str(world.hud.message_label.text))
	store.close()
	world.level = level
	await frames(4)
	store = await _open_by_touch(merchant)
	if not check(store != null, name+": touch it again"): return
	index = store.goods().find_custom(row_of)
	var row: Dictionary = store.goods()[index]
	var bag: Dictionary = world.inventory.duplicate()
	if original: metrics["bought "+name] = await _buy_row(store,index)
	else:
		await _tap_row(store,index)
		check(await _answer(true), name+": it asks")
	var added: Array = world.inventory.keys().filter(func(key: String) -> bool: return int(world.inventory[key]) > int(bag.get(key,0)))
	var price: int = 10000000 if original else 1000+450*level
	if not check(added.size() == 1 and int(world.gold) == 20000000-price, name+": one book for %d: %s %d %s" % [price,added,world.gold,world.hud.message_label.text]): return
	store.close()
	world.hud._close_workspace()
	metrics["book "+name] = [added[0],row.get("name","")]
	check(await _read_book(added[0]) and int(catalog.learned.get(id,0)) == 1 and int(world.inventory.get(added[0],0)) == 0, name+": two touches in the bag teach it: "+str(world.hud.message_label.text))
	world._load_game(true)
	await frames(4)
	check(int(world.original_skills.catalog.learned.get(id,0)) == 1 and int(world.gold) == 20000000-price, name+": kept by a reload")
