extends "res://tests/clan_merchant_purchase_main_test.gd"
## 스킬 교본 at the original skill merchant (사용자 결정 2026-12-22), actual Main:
## touch the placed 마법상인 -> Store_All row -> confirmation -> 아데나 and bag in
## one save -> two touches on the bag slot learn the skill -> reload keeps it.
## Learned, under-level, short of 아데나, cancelled and unsaved purchases cost
## nothing. Without the pack only the book rule is checked.
const BOOKS := preload("res://scripts/shop/host_skill_books523.gd")

func run() -> void:
	snapshot_user("user://")
	var book: Dictionary = {"book_name":BOOKS.PREFIX+"가 (기사)","book_cost":1450}
	check(BOOKS.is_book(book), "a priced 교본 is a merchant row")
	for change: Dictionary in [{"book_name":"마법서 (가)"},{"book_cost":null},{"reference_original_book523":true},{"source_bag_book":true},{"runtime_blocked":true}]:
		check(not BOOKS.is_book(book.merged(change,true)), "not a 교본 row: "+str(change))
	root.size = Vector2i(2000,897)
	for full: String in user_files:
		if full.get_file().begins_with("twilight_v20_save"): DirAccess.remove_absolute(full)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if check(QA.enter_game(world,"기사"),"normal Main entry"):
		await frames(10)
		var ctl: Variant = world.hud.get("original_main_ui_controller")
		var runtime: Variant = world.get("source_shop")
		pack_mode = is_instance_valid(ctl) and ctl.get("_pack") != null and runtime != null and runtime.npc_definitions.problem.is_empty() and not runtime.npc_definitions.loaded_sha256.is_empty()
		if pack_mode: await _merchant()
	print("SKILL_MERCHANT_HOST_BOOKS_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"metrics":metrics}, pack_mode, "스킬 교본 at the placed skill merchant")))
	world.queue_free()
	await frames(2)
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func _state() -> PackedByteArray:
	return var_to_bytes([world.gold, world.inventory, world.original_skills.catalog.learned])

func _host_rows(store: Object) -> Array:
	return store.goods().filter(func(row: Dictionary) -> bool: return row.has("host_skill_id"))

## Taps the goods row `index` after scrolling the list to it.
func _tap_row(store: Object, index: int) -> bool:
	var list: Object = store._list
	for scroll: int in 120:
		await frames(1)
		var content: Node2D = list.content
		var scale_y: float = absf(content.get_global_transform_with_canvas().get_scale().y)
		var first: Vector2 = button_point(routable_button(_slot_root(content.get_child(0))))
		if not first.is_finite(): return false
		var top_y: float = first.y - (content.position.y - float(list.top)) * scale_y
		var row_h: float = 82.0 * scale_y
		if index < content.get_child_count():
			var at: Vector2 = button_point(routable_button(_slot_root(content.get_child(index))))
			if at.y >= top_y - 4.0 and at.y <= top_y + row_h * 3.0:
				await tap(at, 3)
				await frames(3)
				return true
		var start: Vector2 = Vector2(first.x, top_y + row_h * 2.0)
		await drag(start, start + Vector2(0, -row_h * 2.5))
	return false

func _answer(accept: bool) -> bool:
	var dialog: Variant = world.hud.get_node_or_null("Root/TwilightConfirmation")
	if not is_instance_valid(dialog): return false
	var button: Control = dialog.confirm_button if accept else dialog.cancel_button
	await tap(button.get_global_transform_with_canvas() * (button.size * 0.5), 3)
	await frames(3)
	return true

func _refuse_save(_path: String, _payload: Dictionary) -> Error:
	return ERR_CANT_CREATE

func _merchant() -> void:
	var catalog: Object = world.original_skills.catalog
	var merchant: Dictionary = {}
	for npc: Dictionary in world.field_map.data.get("npc_spawn",[]):
		if npc.get("source523_earth_object_spawn_id",0) == 258 and "shop" in npc.get("source523_actions",[]): merchant = npc
	if not check(not merchant.is_empty(), "기란 마법상인 stands on the field"): return
	var per_job: Dictionary = {}
	for job: String in ["마법사","기사"]:
		if not check(QA.enter_game(world,job), "select "+job): return
		world.level = 60
		var rows: Array = BOOKS.offers(world)
		per_job[job] = rows.size()
		check(not rows.is_empty() and rows.all(func(row: Dictionary) -> bool: return catalog.permitted(catalog.record_for(row.host_skill_id))), job+" sees only its own 교본")
		check(rows.all(func(row: Dictionary) -> bool: return (int(row.price)-1000)%450 == 0 and int(row.price) > 1000), job+" 교본 keep 1000 + 450 x level")
	metrics["rows"] = per_job
	world.gold = 10000000
	await frames(4)
	var store: Object = await _open_by_touch(merchant)
	if not check(store != null, "touch the skill merchant"): return
	var t0: int = Time.get_ticks_usec()
	store.refresh()
	metrics["refresh_ms"] = snappedf((Time.get_ticks_usec()-t0)/1000.0,0.1)
	metrics["nodes"] = store._scene.find_children("*","",true,false).size()
	var host: Array = _host_rows(store)
	check(host.size() == per_job["기사"] and store.goods().size() > host.size(), "교본 follow the original goods")
	var index_of: Callable = func(want: Callable) -> int:
		return store.goods().find_custom(func(row: Dictionary) -> bool: return row.has("host_skill_id") and want.call(row))
	var index: int = index_of.call(func(row: Dictionary) -> bool: return row.ok)
	if not check(index >= 0, "a 교본 this knight can buy"): return
	var row: Dictionary = store.goods()[index]
	metrics["book"] = [row.name,row.price]
	check(not str(row.name).contains("(기사)") and str(row.book_name).ends_with("(기사)"), "the row leaves out the class it is filtered by; the bag key keeps it")
	var before: PackedByteArray = _state()
	if not check(await _tap_row(store,index) and await _answer(false), "the row asks before paying"): return
	check(_state() == before, "취소 costs nothing")
	world.equipment_collections.test_save_writer = _refuse_save
	await _tap_row(store,index)
	await _answer(true)
	world.equipment_collections.test_save_writer = Callable()
	check(_state() == before, "an unsaved purchase costs nothing: "+str(world.hud.message_label.text))
	world.gold = int(row.price)-1
	before = _state()
	await _tap_row(store,index)
	check(str(world.hud.message_label.text).contains("아데나 부족") and not await _answer(false) and _state() == before, "아데나 부족: "+str(world.hud.message_label.text))
	world.gold = 10000000
	var locked: int = index_of.call(func(entry: Dictionary) -> bool: return str(entry.reason).begins_with("Lv."))
	if check(locked >= 0, "an under-level 교본 stays listed"):
		before = _state()
		await _tap_row(store,locked)
		check(str(world.hud.message_label.text) == str(store.goods()[locked].reason) and _state() == before, "조건 미달: "+str(world.hud.message_label.text))
	await _tap_row(store,index)
	if not check(await _answer(true), "the confirmation opens again"): return
	check(int(world.gold) == 10000000-int(row.price) and int(world.inventory.get(row.book_name,0)) == 1, "one 교본 for its price: "+str(world.hud.message_label.text))
	store.close()
	world.hud._close_workspace()
	if not check(await _read_book(row.book_name) and int(catalog.learned.get(row.host_skill_id,0)) == 1 and int(world.inventory.get(row.book_name,0)) == 0, "the bag 교본 teaches the skill: "+str(metrics.get("read_problem_"+str(row.book_name),""))): return
	check(BOOKS.reason(world,catalog.record_for(row.host_skill_id)) == "이미 습득함" and not BOOKS.buy(world,row.host_skill_id).ok and int(world.gold) == 10000000-int(row.price), "a learned skill is refused")
	world._load_game(true)
	check(int(world.original_skills.catalog.learned.get(row.host_skill_id,0)) == 1 and int(world.gold) == 10000000-int(row.price), "재로드 keeps the skill and the payment")
