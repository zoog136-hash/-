extends "res://tests/clan_merchant_purchase_main_test.gd"
## Original UI49 with the pinned 523 pack and a fresh, isolated XDG profile.
const DEFS := preload("res://scripts/resources/current523_definition_rows.gd")
const PANEL := preload("res://scripts/ui/source523_shop_panel.gd")
const KNIGHT_BOOK := 85 # 리덕션 아머, 기사
const SHARED_BOOK := 2322 # 파이어 볼, 요정/마법사
const COMMON_BOOK := 55 # 라이트, all 13 classes
const ORDINARY_ITEM := 1952 # 잡화상인 메이어's 마력의 돌 (각인)

var books: Dictionary = {}

func run() -> void:
	if OS.get_environment("TWILIGHT_SOURCE_BOOK_TEST") != "1" or OS.get_environment("XDG_DATA_HOME").is_empty():
		printerr("REQUIRES_ISOLATED_SOURCE_BOOK_PROFILE")
		quit(2)
		return
	root.size = Vector2i(2408, 1080)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if check(QA.enter_game(world, "기사"), "enter the actual Main"):
		await QA.wait_for_aden_source(self, world)
		await _skill_store_route()
	world.queue_free()
	await frames(3)
	print("SOURCE523_SKILL_MERCHANT_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "metrics":metrics}))
	quit(0 if failures.is_empty() else 1)

func _spawn(id: int) -> Dictionary:
	for npc: Dictionary in world.field_map.data.get("npc_spawn", []):
		if npc.get("source523_earth_object_spawn_id", 0) == id and "shop" in npc.get("source523_actions", []): return npc
	return {}

func _skill_store_route() -> void:
	var merchant: Dictionary = _spawn(258) # 기란 마법상인 사이먼
	var ordinary: Dictionary = _spawn(119) # 기란 잡화상인 메이어
	if not check(not merchant.is_empty() and not ordinary.is_empty(), "real shops spawned on the selected field"): return
	var runtime = world.source_shop
	var seller_link: Script = preload("res://scripts/ui/original_ui/source_main_store_window.gd")
	check(10 in seller_link.merchants_for(runtime.npc_definitions.records, 145), "the elf crystal merchant shares the same list")
	for row: Dictionary in runtime.catalog.merchant_goods_matching({10: true}):
		if row.get("DialogActionTypeID") != 1: continue
		# Independent of the sale filter's ItemBonus join. This merchant's
		# original repeated-buy rule names the same spell card for every book.
		var card: Dictionary = runtime.catalog.record("BuffCard", int(row.LimitRepeatedBuyCardID))
		var limits: Array[Dictionary] = DEFS.related("SpellLearnLimit", "SpellClassID", int(card.get("SpellClassID", 0)))
		var allowed: Array[int] = []
		for limit: Dictionary in limits:
			if limit.get("IsTutorialSpell") == false: allowed.append(int(limit.ClassID))
		if check(card.get("BuffCardDeckID") == 41 and not allowed.is_empty(), "source spell and classes for row #%s" % row.ID):
			books[int(row.ID)] = allowed
	if not check(books.size() == 137, "all original spell merchant rows have a class"): return
	metrics["wrong_class_refusals"] = 0
	for job: String in _jobs():
		if not check(QA.enter_game(world, job), "select " + job): continue
		world.level = 80
		world.gold = 1000000000
		await frames(4)
		var store: Object = await _open_by_touch(merchant)
		if not check(store != null, "touch the placed spell merchant as " + job): continue
		var native_class: int = world.BASE508.source_class_id(job)
		var expected: Array = books.keys().filter(func(id: int) -> bool: return native_class in books[id])
		# The original rows; the 스킬 교본 after them are skill_merchant_host_books_main_test's.
		var visible: Array = store.goods().filter(func(row: Dictionary) -> bool: return not row.has("host_skill_id")).map(func(row: Dictionary) -> int: return int(row.id))
		expected.sort()
		visible.sort()
		metrics.jobs[job] = {"expected":expected.size(), "visible":visible.size()}
		check(visible == expected and visible.has(COMMON_BOOK), "only same-class and shared spell books as " + job)
		if job in ["기사", "요정", "마법사"]:
			_check_remote_panel(runtime, expected, job)
		_check_refused(runtime, expected, job)
		if job == "기사":
			var name: String = await _purchase(store, KNIGHT_BOOK)
			store.close()
			if not name.is_empty() and check(await _read_book(name), "learn the purchased knight book from the bag"):
				var before: PackedByteArray = _balances()
				var result: Dictionary = runtime.buy_merchant(KNIGHT_BOOK, 1, RUNTIME.Delivery.BAG)
				check(not result.ok and str(result.reason).contains("이미 습득") and _balances() == before, "learned book cannot be charged again")
		elif job in ["요정", "마법사"]:
			check(visible.has(SHARED_BOOK), "fire ball is shared by " + job)
			await _purchase(store, SHARED_BOOK)
		store.close()
		await frames(2)
		if job == "기사":
			var regular_store: Object = await _open_by_touch(ordinary)
			if check(regular_store != null, "touch the ordinary merchant"):
				await _purchase(regular_store, ORDINARY_ITEM)
				regular_store.close()

func _check_remote_panel(runtime, expected: Array, job: String) -> void:
	var panel: Control = PANEL.new()
	world.hud.add_child(panel)
	panel.configure(runtime.catalog, world.hud, true)
	panel.focus_npc(runtime.npc_label(10))
	var visible: Array = panel.filtered.map(func(row: Dictionary) -> int: return int(row.id))
	visible.sort()
	check(visible == expected, "remote NPC listing follows the same job as " + job)
	panel.queue_free()

func _balances() -> PackedByteArray:
	var path: String = world.save_path()
	var saved_sha: String = FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
	return var_to_bytes([world.gold, world.inventory, world.item_instances, world.source_shop.export_state(), saved_sha])

func _check_refused(runtime, expected: Array, job: String) -> void:
	var before: PackedByteArray = _balances()
	var refused: int = 0
	for id: int in books:
		if expected.has(id): continue
		var result: Dictionary = runtime.buy_merchant(id, 1, RUNTIME.Delivery.BAG)
		if not result.ok and str(result.reason).contains("직업 조건"): refused += 1
	metrics.wrong_class_refusals += refused
	check(refused == books.size() - expected.size(), "funded purchases also reject other jobs as " + job)
	check(_balances() == before, "refusals preserve gold, bag, order state and save bytes")

func _purchase(store: Object, id: int) -> String:
	var goods: Array = store.goods()
	var index: int = goods.find_custom(func(row: Dictionary) -> bool: return int(row.id) == id)
	if not check(index >= 0, "a touchable purchase row #%d" % id): return ""
	var quote: Dictionary = world.source_shop.quote_merchant(id, 1)
	if not check(quote.ok, "purchase row #%d is allowed (%s)" % [id, str(quote.get("reason", ""))]): return ""
	var name: String = str(quote.name)
	var count: int = int(world.inventory.get(name, 0))
	var gold: int = int(world.gold)
	var result: Dictionary = await _buy_row(store, index)
	if not check(result.ok and int(world.gold) == gold - int(quote.payment.amount) \
			and int(world.inventory.get(name, 0)) == count + int(quote.goods[0].amount),
			"row #%d through tap, keypad and confirmation (%s)" % [id, str(result.get("reason", ""))]): return ""
	return name
