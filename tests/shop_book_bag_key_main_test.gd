extends SceneTree
## User report 2026-12-08 (OTA 523.1319, real save with the original 523
## pack): the same item lived under two bag keys - a bare name key
## ("마법서 (라이트)(각인)") and the 523 key "마법서 (라이트)(각인) · 원본#177192".
## The skill-book merchant granted its purchases under the bare bridge name
## (source523_skill_books install: source "twilight-shop523-book"). New grants
## of an item that is a registered 523 ItemClass now go to the exact 523 key
## with the shared supplier's receipt (scripts/loot/exact523_grant_key.gd).
## Actual Main WITH the original 523 pack (--source523-pack=<root>):
## 1. two spell books bought through the real NPC shop purchase
##    (source_shop.quote_merchant -> buy_merchant, delivery to the bag) each put
##    exactly one "<name> · 원본#<id>" key (receipted physical stack) in the
##    bag and no bare key; the shop shows the 523 name;
## 2. using the bought book from the bag learns the merchant contract's skill;
##    a learned book is refused again (repeat-buy rule) and nothing is charged;
## 3. the same rule on the other grant paths: the shop's stand-in binding
##    (드래곤의 다이아몬드 #549) and a catalog twin sold by a shop, a cash box
##    (상자) content that is the bridge book or a twin, and the playtest 도감
##    grant of a bare twin / bridge book (#1335/#1343 route) all grant the
##    523 key.
## Without the pack: SKIPPED (not a pass for the phone scene).
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const RUNTIME = preload("res://scripts/shop/source523_shop_runtime.gd")
const BOOKS = preload("res://scripts/shop/source523_skill_books.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const EXACT = preload("res://scripts/loot/exact523_grant_key.gd")
const CASH = preload("res://scripts/shop/source523_cash_packages.gd")
const LIGHT_BOOK: int = 177192 # 마법서 (라이트)(각인), every class
const BOLT_BOOK: int = 177212 # 마법서 (에너지 볼트)(각인)
const SKILL_MERCHANT: int = 10
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: _run.call_deferred()

func ck(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SHOP_BOOK_BAG_KEY_FAIL ", label)
	return ok

func finish(skipped: bool = false) -> void:
	print("SHOP_BOOK_BAG_KEY_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence, "skipped":skipped}))
	quit(0 if failures.is_empty() else 1)

func frames(count: int) -> void:
	for unused: int in count: await process_frame

## Every bag key that is this item (bare or 523), with its count.
func keys_of(w: Node, bare: String) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in w.inventory:
		var name_value: String = str(key)
		if name_value == bare or name_value.begins_with(bare + " · 원본#"): out[name_value] = int(w.inventory[key])
	return out

## Removes the item (both keys, physical stacks) so each run starts clean.
func clear_item(w: Node, bare: String) -> void:
	for key: String in keys_of(w, bare): w.inventory.erase(key)
	for uid: Variant in w.item_instances.keys():
		var entry: Variant = w.item_instances[uid]
		var name_value: String = str(entry.get("name", "")) if entry is Dictionary else ""
		if name_value == bare or name_value.begins_with(bare + " · 원본#"): w.item_instances.erase(uid)

func receipted_ids(w: Node, name_value: String) -> Array:
	var ids: Array = []
	for uid: Variant in w.item_instances:
		var entry: Variant = w.item_instances[uid]
		if entry is Dictionary and entry.get("name") == name_value and entry.has(STACK.RECEIPT): ids.append(str(uid))
	return ids

func offer_for(runtime, item_id: int) -> int:
	for row: Dictionary in runtime.catalog.merchant_goods_matching({SKILL_MERCHANT: true}):
		if int(row.get("DialogActionTypeID", 0)) == 1 and int(row.get("ItemClassID", 0)) == item_id: return int(row.ID)
	return 0

func _run() -> void:
	if SOURCE.not_installed():
		print("SHOP_BOOK_BAG_KEY SKIPPED: run with --source523-pack=<root>")
		finish(true)
		return
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w)
	w.save_timer = -100000
	if not ck(QA.enter_game(w, "마법사"), "actual Main entry as 마법사"):
		finish(); return
	await QA.wait_for_aden_source(self, w)
	await frames(4)
	if w.death_recovery.blocked(): w.death_recovery.resurrect()
	w.field_population.set_process(false)
	w.player.set_auto_enabled(false)
	# AI users are children of the monster root: let their owner drop them first.
	if w.ai_users.has_method("clear_actors"): w.ai_users.clear_actors()
	w._clear_monsters()
	w.level = 80
	w.gold = 1000000000
	# ci_core gives this test a fresh profile. Keep the real starter inventory
	# so an overweight kit or a weight-unit error remains an actual failure.
	evidence["initial_bag"] = {"inventory":w.inventory.duplicate(true), "weight":w._inventory_total_weight(), "weight_units":w._inventory_weight_units(), "scale":w.carried_weight.scale, "capacity":w._carrying_capacity()}
	var runtime = w.source_shop
	if not ck(runtime != null and runtime.catalog != null and runtime.catalog.available(), "the original shop model is loaded"):
		finish(); return
	for book: int in [LIGHT_BOOK, BOLT_BOOK]:
		await _buy_and_read(w, runtime, book)
	_other_paths(w, runtime)
	w.queue_free()
	await frames(2)
	finish()

func _buy_and_read(w: Node, runtime, item_id: int) -> void:
	var spec: Dictionary = BOOKS.contract(item_id)
	var bare: String = str(spec.get("name", ""))
	if not ck(not bare.is_empty(), "skill-book merchant contract for #%d" % item_id): return
	var native_name: String = "%s · 원본#%d" % [bare, item_id]
	var catalog = w.original_skills.catalog
	# Start clean: the shared local profile may hold this book or its skill.
	catalog.learned.erase(str(spec.skill_id))
	clear_item(w, bare)
	var offer: int = offer_for(runtime, item_id)
	if not ck(offer > 0, "merchant-10 sale row of #%d" % item_id): return
	var quote: Dictionary = runtime.quote_merchant(offer, 1)
	evidence["quote_%d" % item_id] = {"ok":quote.get("ok", false), "name":str(quote.get("name", "")), "reason":str(quote.get("reason", ""))}
	if not ck(quote.get("ok", false), "purchase of %s is allowed (%s)" % [bare, str(quote.get("reason", ""))]): return
	ck(str(quote.name) == native_name, "the shop sells the exact 523 item: " + str(quote.name))
	evidence["capacity_inputs_%d" % item_id] = {"weight_units":w._inventory_weight_units(), "capacity":w._carrying_capacity(), "scale":w.carried_weight.scale, "unit_weight_units":w.carried_weight.unit(str(quote.name), w.item_weight_index), "gold":w.gold, "quantity":quote.quantity, "maximum":quote.max_quantity, "goods":quote.goods, "payment":quote.payment}
	var limits: Dictionary = runtime.bag_limits(quote)
	evidence["limits_%d" % item_id] = limits
	if not ck(limits.get("ok", false), "the isolated bag can hold %s (%s)" % [bare, str(limits.get("reason", ""))]): return
	var gold: int = int(w.gold)
	var bought: Dictionary = runtime.buy_merchant(offer, 1, RUNTIME.Delivery.BAG)
	if not ck(bought.get("ok", false), "bought %s through the shop (%s)" % [bare, str(bought.get("reason", bought.get("error", "")))]): return
	var held: Dictionary = keys_of(w, bare)
	evidence["bag_%d" % item_id] = held
	ck(held == {native_name: 1}, "exactly one 523 key and no bare key for %s: %s" % [bare, JSON.stringify(held)])
	ck(int(w.gold) == gold - int(quote.payment.amount), "the quoted price was charged once")
	var ids: Array = receipted_ids(w, native_name)
	if not ck(ids.size() == 1, "one receipted physical stack of " + native_name): return
	var record: Dictionary = w.item_instances[ids[0]].get("record", {})
	ck(STACK.profile(record).get("kind") == "skill_book", "the bought book is the native skill book")
	# Read it from the bag (the bag's own activation route, exact stack).
	await w._activate_inventory_input(native_name + "@@@" + str(ids[0]))
	await frames(4)
	var learned: bool = catalog.learned.has(str(spec.skill_id))
	evidence["read_%d" % item_id] = {"learned":learned, "message":str(w.hud.message_label.text) if w.hud.get("message_label") != null else ""}
	ck(learned, "reading %s learns the merchant contract's skill %s" % [native_name, str(spec.skill_id)])
	ck(keys_of(w, bare).is_empty(), "the read book is used up and no bare key appeared")
	var before: int = int(w.gold)
	var again: Dictionary = runtime.buy_merchant(offer, 1, RUNTIME.Delivery.BAG)
	ck(not again.get("ok", false) and int(w.gold) == before and keys_of(w, bare).is_empty(), "a learned book is refused again (%s)" % str(again.get("reason", "")))

func _other_paths(w: Node, runtime) -> void:
	# Shop stand-in binding: the sold ItemClass #549 goes to its 523 key.
	var diamond: Dictionary = runtime._resolve(runtime._token(4, 549, 1), true, w.inventory, int(w.gold))
	if not runtime._native_supply_binding(549, 1).is_empty():
		ck(diamond.get("ok", false) and str(diamond.binding.get("name", "")) == "드래곤의 다이아몬드 · 원본#549" and diamond.binding.get("native_supply", false), "shop grant of #549 is the 523 item: " + str(diamond.get("binding", {}).get("name", diamond.get("reason", ""))))
	# A box (상자) content that is the skill-book merchant's book: the bridge
	# record is its TWILIGHT owner, the box gives the 523 book.
	var light_name: String = "%s · 원본#%d" % [str(BOOKS.contract(LIGHT_BOOK).get("name", "")), LIGHT_BOOK]
	var boxed: Dictionary = CASH.resolve(w, LIGHT_BOOK)
	ck(str(boxed.get("name", "")) == light_name and boxed.get("kind") in ["exact_native", "native"], "a box content #%d opens as the 523 book: %s %s" % [LIGHT_BOOK, str(boxed.get("kind", "")), str(boxed.get("name", ""))])
	# A catalog twin (legacy name -> 523 ItemClass; the rows themselves are
	# dropped from the catalog, #1335): shop and box grants are the 523 item.
	var twin_name: String = ""
	var twin_id: int = 0
	var twins: Variant = w.get("legacy_twin_ids")
	if twins is Dictionary:
		for name_value: Variant in twins:
			var id: int = int(twins[name_value])
			var native: Dictionary = w._catalog_item_from_source_id("m523:item:%d" % id)
			if not CASH.is_package(id) and native.get("slot") == "material" and not STACK.supply_profile(native).is_empty():
				twin_name = str(name_value); twin_id = id; break
	evidence["twin"] = [twin_name, twin_id]
	# 3f83d4ac4 (2026-12-09, original 523 only) deleted catalog_v19 / game_db_v17:
	# the item catalog holds no Inven ("source":"inven") row, so no bare-name
	# twin can exist and no grant path can meet one. Before that, a twin exists
	# and its grants are checked below.
	var inven_rows: int = 0
	for row: Variant in w.catalog_db.get("아이템", []):
		if row is Dictionary and row.get("source") == "inven": inven_rows += 1
	evidence["inven_catalog_rows"] = inven_rows
	if twin_id == 0:
		ck(inven_rows == 0 and twins is Dictionary and (twins as Dictionary).is_empty(), "no Inven catalog row remains, so no bare-name twin of a 523 item exists")
	elif ck(twin_id > 0, "a catalog twin of a 523 material exists"):
		var native_name: String = str(w._catalog_item_from_source_id("m523:item:%d" % twin_id).get("name", ""))
		var target: Dictionary = CASH.resolve(w, twin_id)
		ck(str(target.get("name", "")) == native_name and target.get("kind") in ["exact_native", "native"], "a box content that is the twin opens as the 523 item: %s %s" % [str(target.get("kind", "")), str(target.get("name", ""))])
		var shop: Dictionary = runtime._resolve(runtime._token(4, twin_id, 1), true, w.inventory, int(w.gold))
		ck(shop.get("ok", false) and str(shop.binding.get("name", "")) == native_name, "a shop grant of the twin is the 523 item: " + str(shop.get("binding", {}).get("name", shop.get("reason", ""))))
		# The playtest 도감 grant of the bare twin name.
		clear_item(w, twin_name)
		w._grant_playtest_catalog_item(twin_name, 3)
		var held: Dictionary = keys_of(w, twin_name)
		evidence["playtest_twin"] = held
		ck(held == {native_name: 3}, "the 도감 test grant of a bare twin gives the 523 key: " + JSON.stringify(held))
		clear_item(w, twin_name)
	# The playtest 도감 grant of the shop's bridge book name.
	var bare_book: String = str(BOOKS.contract(LIGHT_BOOK).get("name", ""))
	clear_item(w, bare_book)
	w._grant_playtest_catalog_item(bare_book, 1)
	var books: Dictionary = keys_of(w, bare_book)
	ck(books == {"%s · 원본#%d" % [bare_book, LIGHT_BOOK]: 1}, "the 도감 test grant of the bridge book gives the 523 key: " + JSON.stringify(books))
	clear_item(w, bare_book)
