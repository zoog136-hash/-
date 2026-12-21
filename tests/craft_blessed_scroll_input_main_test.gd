extends SceneTree
## User report (523.1854): unique (유일) weapons could not be enchanted in
## practice. Their only scroll, #362518 [유일] 태고의 무기 마법 주문서 (각인),
## comes from one original craft, ItemCraftView 252898: 태고의 조각 #355223 x1000,
## blessed (ItemBlessCodeID 2) 무기 마법 주문서 #137 / (각인) #6401 x5, 축복 부여
## 주문서 #3581 / (각인) #65291 x500 and 신화 연금석 #258563 x1. The catalog had
## no blessed stack of #137/#6401, so the craft was refused at compile time
## (stack_state_cannot_be_represented) with 8 others naming a blessed stack
## (patch523_craft_approx.BLESSED_STACK_CRAFT_ITEMS).
## Actual Main with the 523 pack: the 9 crafts are admitted, 252898 is listed for
## #362518 (the item's 제작 list) and, with the materials in the bag, produces
## #362518 and takes the blessed scrolls. With the game pack's equipment523
## rules (TWILIGHT_EQUIPMENT523_PACK) the original 연금 Law recipe (RecipeTypeID
## 113) also pays 신화 연금석 #258563 from its AlchemyResult row.
## Without the pack nothing meaningful runs (skipped marker).
const MARK := "CRAFT_BLESSED_SCROLL_INPUT_RESULT"
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const INV2 = preload("res://scripts/loot/patch523_item_inventory.gd")
const ACQ = preload("res://scripts/acquisition523/item_acquisition523.gd")
const ALCHEMY = preload("res://scripts/equipment523/alchemy.gd")
const CRAFTS := ["100224", "131602", "146002", "183648", "252898", "259918", "259928", "259938", "259948"]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("CRAFT_BLESSED_SCROLL_INPUT_FAIL: ", label)
	return ok

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i: int in range(n): await process_frame

func _run() -> void:
	var pack: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--source523-pack="): pack = true
	if pack: await _main()
	print(MARK, " ", JSON.stringify(PRESENCE.skipped({"checks": checks, "failures": failures, "evidence": evidence}, pack and evidence.has("crafts"), "blessed scroll craft inputs on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _amount(world: Node, item_class_id: int, bless: int = 1) -> int:
	var total: int = 0
	for key: String in world.inventory:
		var record: Dictionary = world._catalog_item_from_source_id("m523:item:%d%s" % [item_class_id, "" if bless == 1 else ":bless:%d" % bless])
		if not record.is_empty() and key == str(record.name): total += int(world.inventory[key])
	return total

func _main() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000
	if not check(QA.enter_game(world), "actual Main map entry"):
		world.queue_free()
		return
	for i: int in range(600):
		await process_frame
		if world.current523_aden_source_active(): break
	if not world.current523_aden_source_active():
		evidence["main"] = "original 523 map not installed: skipped"
		world.queue_free()
		return
	world.gold = 1000000000
	var recipes: Dictionary = world.crafting.recipes
	var admitted: Array = CRAFTS.filter(func(id: String) -> bool: return recipes.has("patch523:" + id))
	evidence["crafts"] = admitted
	check(admitted.size() == CRAFTS.size(), "the 9 crafts naming a blessed stack are admitted: %s" % str(admitted))
	check(not world._catalog_item_from_source_id("m523:item:137:bless:2").is_empty() and not world._catalog_item_from_source_id("m523:item:6401:bless:2").is_empty(), "the catalog holds the blessed 무기 마법 주문서 #137 / #6401 stacks")
	var links: Array = ACQ.connected_crafts(362518, recipes).map(func(link: Dictionary) -> String: return str(link.recipe_id))
	evidence["362518_crafts"] = links
	check(links.has("patch523:252898"), "#362518's 제작 list shows craft 252898: %s" % str(links))
	# Materials of 252898 in the bag (slot 2: #137 blessed, slot 3: #65291).
	check(INV2.commit(world, [{"item_class_id": 355223, "amount": 1000, "bless_raw": 1, "enchant": 0},
		{"item_class_id": 137, "amount": 5, "bless_raw": 2, "enchant": 0},
		{"item_class_id": 65291, "amount": 500, "bless_raw": 1, "enchant": 0},
		{"item_class_id": 258563, "amount": 1, "bless_raw": 1, "enchant": 0}], {"kind": "twilight_debug_catalog", "initial_level_origin": "twilight_debug_default_zero"}), "issue the 252898 materials")
	await _frames(3)
	var before: Dictionary = {"scroll": _amount(world, 362518), "blessed": _amount(world, 137, 2), "shard": _amount(world, 355223), "stone": _amount(world, 258563)}
	var quote: Dictionary = world._craft_quote("patch523:252898", 1)
	evidence["quote"] = str(quote.get("reason", "ok" if quote.get("ok", false) else ""))
	check(quote.get("ok", false), "craft 252898 quotes with the materials in the bag: %s" % evidence.quote)
	world._craft_requested("patch523:252898", 1)
	await _frames(30)
	var after: Dictionary = {"scroll": _amount(world, 362518), "blessed": _amount(world, 137, 2), "shard": _amount(world, 355223), "stone": _amount(world, 258563)}
	evidence["craft"] = {"before": before, "after": after, "message": str(world.hud.message_label.text)}
	check(after.scroll == before.scroll + 1, "craft 252898 produces #362518 태고의 무기 마법 주문서: %s" % JSON.stringify(evidence.craft))
	check(after.blessed == before.blessed - 5 and after.shard == before.shard - 1000 and after.stone == before.stone - 1, "it takes the blessed scrolls, 태고의 조각 and 신화 연금석 as written: %s" % JSON.stringify(evidence.craft))
	await _alchemy(world)
	world.queue_free()
	await _frames(3)

## 연금 (Law, RecipeTypeID 113) pays 신화 연금석 from its own AlchemyResult rows
## (88333-92333): four 6000-priced materials score 24000 (row 91333, 4%). The
## RNG state that rolls row 91333 is searched on the pure roll, then used for
## the real commit (one seeded sequence: each roll starts where the last ended).
func _alchemy(world: Node) -> void:
	var service: Variant = world.get("equipment523")
	if service == null or service.store.pack.is_empty():
		evidence["alchemy"] = "equipment523 rules not installed: alchemy part not run"
		return
	check(INV2.commit(world, [{"item_class_id": 438, "amount": 1, "bless_raw": 1, "enchant": 0}, {"item_class_id": 439, "amount": 1, "bless_raw": 1, "enchant": 0},
		{"item_class_id": 447, "amount": 1, "bless_raw": 1, "enchant": 0}, {"item_class_id": 460, "amount": 1, "bless_raw": 1, "enchant": 0}], {"kind": "twilight_debug_catalog", "initial_level_origin": "twilight_debug_default_zero"}), "issue four 연금 materials")
	await _frames(3)
	var ids: Array = []
	for id: String in world.item_instances:
		if int(world.item_instances[id].get("record", {}).get("source_item_class_id", 0)) in [438, 439, 447, 460] and not world._is_instance_equipped(id): ids.append(id)
	var action: Dictionary = {"kind": "alchemy", "recipe_type": 113, "material_ids": ids.slice(0, 4)}
	var quote: Dictionary = service.quote(world, action)
	if not check(quote.get("ok", false), "the 연금 Law quote: %s" % str(quote.get("error", quote.get("detail", "")))): return
	var rng := RandomNumberGenerator.new()
	var state: int = -1
	var first: Dictionary = {}
	rng.seed = 523
	for value: int in range(20000):
		var start: int = rng.state
		var rolled: Dictionary = ALCHEMY.roll(service.store.pack, quote, rng)
		if first.is_empty(): first = rolled
		if int(rolled.get("result_id", 0)) == 91333:
			state = start
			break
	if not check(state >= 0, "the score-24000 pool contains 신화 연금석 row 91333: first roll %s" % JSON.stringify(first).substr(0, 300)): return
	var stones: int = _amount(world, 258563)
	world.rng.state = state
	var committed: Dictionary = service.commit(world, action)
	await _frames(3)
	evidence["alchemy"] = {"score": quote.get("alchemy", {}).get("score"), "result_id": committed.get("result_id"), "stones": [stones, _amount(world, 258563)]}
	check(committed.get("ok", false) and int(committed.get("result_id", 0)) == 91333 and _amount(world, 258563) == stones + 1, "연금 pays 신화 연금석 #258563 into the bag: %s" % JSON.stringify(evidence.alchemy))
