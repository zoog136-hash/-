extends SceneTree
## One failed disk write (a full phone) during a card draw, an item use, 출석 or
## a warehouse move stopped every later save until the game was reloaded, and
## all progress after it was lost, although the save file was untouched.
## Actual Main with the original pack and a real write error (the writer cannot
## create its temporary file). For each action: it is refused, currency, bag
## and file stay byte for byte, the next save works, and the same action then
## succeeds once at its exact price. After a reload the bag is the same.
## A failure that did reach the disk still blocks until a reload.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const DRAW := 1331
const DRAW_PRICE := 1200
const DIAMOND := "다이아"
const POTION := 233
const SCROLL := 313
const JEWEL := 549
const BOX := 123393
const MATERIAL := 254
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
var world: Node
var hud: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SAVE_REFUSAL_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func run() -> void:
	if PRESENCE.definitions():
		root.size = Vector2i(2000, 897)
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		hud = world.hud
		await frames(6)
		if check(QA.enter_game(world, "마법사"), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			world.background_transactions_enabled = false
			pack_ran = true
			world.level = 85
			world.gold = 1000000000
			world.inventory[DIAMOND] = 500000
			check(INV.commit(world, [POTION, SCROLL, JEWEL, BOX, MATERIAL].map(func(id: int) -> Dictionary: return {"item_class_id":id, "amount":5, "bless_raw":1, "enchant":0}), {"kind":"save_refusal_test"}), "items held: " + str(hud.message_label.text))
			check(world._save_game(true) == OK, "saved")
			await draw()
			for id: int in [SCROLL, JEWEL, BOX]: await use(id)
			await attendance()
			await warehouse()
			await drop()
			await pick_up()
			await cast()
			await reloaded()
			await uncertain()
		world.queue_free()
		await frames()
	print("SAVE_REFUSAL_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "failed writes on actual Main")))
	quit(0 if failures.is_empty() else 1)

func units(id: int) -> int:
	var sum: int = 0
	for name: Variant in world.inventory: if str(name).ends_with("원본#%d" % id): sum += int(world.inventory[name])
	return sum

func reference(id: int) -> String:
	for uid: String in world.item_instances:
		if int(world.item_instances[uid].get("record", {}).get("source_item_class_id", 0)) == id: return "%s@@@%s" % [world.item_instances[uid].name, uid]
	return ""

func wealth() -> Dictionary:
	var events: Dictionary = world.unconfirmed523.state.duplicate(true)
	# The clock watermark follows the wall clock every second; it is no reward.
	events.domains.jade_grail.erase("latest_at")
	return {"gold":world.gold, "bag":world.inventory.duplicate(true), "items":world.item_instances.duplicate(true), "warehouse":world.warehouse.snapshot().duplicate(true),
		"cards":world.card_draw_fusion.export_state().duplicate(true), "events":events, "shop":world.source_shop.export_state().duplicate(true), "blessing":world.ain_service.blessing}

func moved(before: Dictionary) -> Array:
	var now: Dictionary = wealth()
	var out: Array = []
	for key: String in before: differ(before[key], now[key], key, out)
	return out

func differ(a: Variant, b: Variant, at: String, out: Array) -> void:
	if a is Dictionary and b is Dictionary:
		for key: Variant in a.keys() + b.keys().filter(func(k: Variant) -> bool: return not a.has(k)): differ(a.get(key), b.get(key), at + "." + str(key), out)
	elif var_to_str(a) != var_to_str(b): out.append("%s %s → %s" % [at, str(a).left(60), str(b).left(60)])

func file() -> String: return FileAccess.get_sha256(world.save_path())

## Runs `act` while the save cannot be written, then checks that nothing moved
## and that the next save works.
func refused(label: String, act: Callable) -> void:
	var before: Dictionary = wealth()
	var stored: String = file()
	var block: String = world.save_path() + ".tmp"
	if FileAccess.file_exists(block): DirAccess.remove_absolute(block)
	if not check(DirAccess.make_dir_absolute(block) == OK, label + ": the writer is blocked"): return
	hud.message_label.text = ""
	await act.call()
	await frames()
	var said: String = str(hud.message_label.text)
	DirAccess.remove_absolute(block)
	evidence[label] = said
	check(moved(before).is_empty() and file() == stored, label + ": a failed write takes and gives nothing; moved %s, file %s (%s)" % [moved(before), file() == stored, said])
	check(world._save_game(true) == OK and world.patch523_owner_state_problem.is_empty(), label + ": the game saves again (%s)" % world.patch523_owner_state_problem)
	world.gold += 1
	check(world._save_game(true) == OK and file() != stored, label + ": and later progress reaches the file")
	world.item_use_cooldowns = {}
	world.portal_cooldown = 0.0

func draw() -> void:
	var results: Array = []
	var act: Callable = func() -> void: results.append(world.source_shop.buy(DRAW, 1))
	await refused("카드 뽑기", act)
	evidence["카드 뽑기"] = str(results[0].get("reason", ""))
	check(not results[0].get("ok", true) and str(results[0].get("reason", "")).contains("그대로"), "카드 뽑기: refused in plain words: " + str(results[0].get("reason", "")))
	var held: int = world.inventory[DIAMOND]
	await act.call()
	check(results[1].get("ok", false) and world.inventory[DIAMOND] == held - DRAW_PRICE and results[1].get("draw_results", []).size() == 11, "카드 뽑기: then 11 cards for %d 다이아 once: %d (%s)" % [DRAW_PRICE, held - int(world.inventory[DIAMOND]), str(results[1].get("reason", ""))])

func use(id: int) -> void:
	var act: Callable = func() -> void: world._on_inventory_item_activated(reference(id))
	await refused("사용 #%d" % id, act)
	var held: int = units(id)
	await act.call()
	await frames(10)
	check(units(id) == held - 1, "사용 #%d: then one is used: %d -> %d (%s)" % [id, held, units(id), hud.message_label.text])

func days() -> int:
	var best: int = 0
	for key: String in world.unconfirmed523.state.domains.events.attendance: best = maxi(best, int(world.unconfirmed523.state.domains.events.attendance[key].count))
	return best

func attendance() -> void:
	var act: Callable = func() -> void:
		hud._close_workspace()
		await frames()
		hud._navigate("attendance")
		await frames(30)
	var before: int = days()
	await refused("출석", act)
	check(days() == before, "출석: the day is not counted by a failed write")
	await act.call()
	check(days() == before + 1, "출석: then the day counts once: %d -> %d (%s)" % [before, days(), hud.message_label.text])
	hud._close_workspace()
	await frames()

func warehouse() -> void:
	var act: Callable = func() -> void:
		var parts: PackedStringArray = reference(POTION).split("@@@")
		world._warehouse_transfer(parts[0], 2, "deposit", parts[1])
	await refused("창고", act)
	var held: int = units(POTION)
	await act.call()
	check(units(POTION) == held - 2, "창고: then two are stored: %d -> %d (%s)" % [held, units(POTION), hud.message_label.text])

func drop() -> void:
	var act: Callable = func() -> void: world._drop_inventory_reference(reference(POTION), world.player.global_position, 1)
	var floor: int = world.ground_loot.records.size()
	await refused("버리기", act)
	check(world.ground_loot.records.size() == floor, "버리기: nothing lies on the floor")
	var held: int = units(POTION)
	await act.call()
	check(units(POTION) == held - 1 and world.ground_loot.records.size() == floor + 1, "버리기: then one is dropped")

func pick_up() -> void:
	var view: Button = world.ground_loot.views.values().back()
	view.set("visible_since", Time.get_ticks_msec() - 10000)
	var act: Callable = func() -> void: world._collect_ground_drop(view)
	var floor: int = world.ground_loot.records.size()
	await refused("줍기", act)
	check(world.ground_loot.records.size() == floor, "줍기: the item still lies there")
	var held: int = units(POTION)
	await act.call()
	check(units(POTION) == held + 1 and world.ground_loot.records.size() == floor - 1, "줍기: then it is picked up once: %d -> %d (%s)" % [held, units(POTION), hud.message_label.text])

## A cast paid with an original material writes at once, and auto hunt casts
## again in the next tick: after a refusal no write is tried for a while.
func cast() -> void:
	var catalog: Object = world.original_skills.catalog
	var skill: Dictionary = {}
	for row: Dictionary in catalog.records:
		if str(row.name) == "위크니스" and (row.get("classes", [row.get("class", "")]) as Array).has("마법사"): skill = catalog.resolve(row)
	for key: Variant in world.inventory.keys():
		if str(key) in ["마력의 돌", "마력의 돌 (각인)"]: world.inventory.erase(key)
	world.mp = 1000
	world.hp = 1000
	check(world._save_game(true) == OK, "스킬 재료: saved before")
	if not check(world.original_skills.material_plan(skill).get("physical_materials", []).size() == 1, "스킬 재료: 위크니스 is paid with 마력의 돌"): return
	var results: Array = []
	var act: Callable = func() -> void: results.append(STACK.spend_original_skill_materials(world, skill, world.original_skills.material_plan(skill)))
	var mp: int = world.mp
	await refused("스킬 재료", act)
	check(not results[0].get("ok", true) and str(results[0].get("reason", "")).contains("그대로") and world.mp == mp, "스킬 재료: refused in plain words, MP kept: %s" % results[0])
	var held: int = units(MATERIAL)
	var writes: int = world.equipment_collections.save_writes
	await act.call()
	check(STACK.save_paused() and not results[1].get("ok", true) and world.equipment_collections.save_writes == writes and units(MATERIAL) == held, "스킬 재료: the next try waits without writing: %s" % results[1])
	STACK._refused_until_ms = 0
	await act.call()
	check(results[2].get("ok", false) and units(MATERIAL) == held - 1, "스킬 재료: then one is paid: %d -> %d (%s)" % [held, units(MATERIAL), str(results[2].get("reason", ""))])

func reloaded() -> void:
	var before: Array = [world.gold, world.inventory.duplicate(true), days()]
	check(world._save_game(true) == OK, "saved after all of it")
	world._load_game(true)
	await QA.wait_for_aden_source(self, world)
	check([world.gold, world.inventory, days()] == before, "a reload gives the same bag")

## The write reached the disk and still reported an error: not to be repeated.
func uncertain() -> void:
	world.equipment_collections.test_save_writer = func(path: String, data: Dictionary) -> Error:
		data["gold"] = int(data.get("gold", 0)) - 1
		var out := FileAccess.open(path, FileAccess.WRITE)
		out.store_string(JSON.stringify(data))
		out.close()
		return ERR_CANT_CREATE
	var bought: Dictionary = world.source_shop.buy(DRAW, 1)
	world.equipment_collections.test_save_writer = Callable()
	check(not bought.get("ok", true) and world.source_shop.save_blocked and world._save_game(true) != OK, "a changed file still stops saving until a reload: " + str(bought.get("reason", "")))
