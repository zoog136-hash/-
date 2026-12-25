extends SceneTree
## User decision 2026-12-08 (relayed by the coordinator): the cash box
## entries no 523 supplier can issue under "<name> · 원본#<id>" (an Inven name
## row only, or no owner at all -> "cash523:<id>") are taken out of the boxes;
## the 8 system wallets / existing owners stay. Original 523 pack, actual Main:
## 1. every box entry reachable from the installed offers: no removed item is
##    left in a box, and the kept wallets still are;
## 2. a box whose every entry was removed is no box (is_package false), is
##    not sold, and is removed from the boxes containing it (cascade); a held
##    emptied box is kept, refused with the original sentence and deletable;
##    the list is reported;
## 3. a bag box that lost entries rolls only kept entries (seeded rolls) and
##    an actual bag opening lands no removed item; a selection box offers only
##    kept entries;
## 4. an old save holding "cash523:320802" (빛나는 장비 강화 주문서, issued
##    under that record before it left the removal on 2026-12-20) loads as the
##    original #320802 stack with the same quantity, keeps it through a
##    save/reload (save preserved) and is deletable through the bag (#1370).
## Without the pack: SKIPPED (not a pass for the phone scene).
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const CASH = preload("res://scripts/shop/source523_cash_packages.gd")
const REMOVED = preload("res://scripts/shop/cash_box_removed523.gd")
const DELETE = preload("res://scripts/loot/inventory_item_delete.gd")
const RETIRED = preload("res://scripts/loot/retired_enhancement_items523.gd")
const RUNTIME_RETIRED = preload("res://scripts/loot/retired_runtime_items523.gd")
## System wallets and existing owners that stay in the boxes.
const KEPT_WALLETS: Array[int] = [26, 3242, 3631, 246058, 3252, 7641, 7651, 754, 147672, 184652]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: _run.call_deferred()

func ck(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("CASH_BOX_REMOVED_FAIL ", label)
	return ok

func finish(skipped: bool = false) -> void:
	var result: Dictionary = {"checks":checks, "failures":failures.slice(0, 40), "evidence":evidence}
	if skipped:
		result["skipped"] = true
		result["skip_reason"] = "needs the original 523 pack (--source523-pack=<root>)"
	print("CASH_BOX_REMOVED_RESULT ", JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)

func _run() -> void:
	# 77 -> 76 (user decision 2026-12-20): 빛나는 장비 강화 주문서 #320802 left
	# NO_OWNER. Original basis: the diamond accessory selection boxes (인장
	# 선택 상자 #195264, 스냅퍼 반지 선택 상자 #313544, 빛나는 팔찌 선택 상자
	# #264431, 룸티스 귀걸이 선택 상자 #346903) open inner boxes whose
	# LuckyBag fixed rows are the accessory ×1 and #320802 ×8 (e.g. 수호의 인장
	# 상자 #30701, 스냅퍼의 용사 반지 상자 #2471, 룸티스의 푸른빛 귀걸이 상자
	# #2361), and its 523 stack has a supply route since 08985dffc.
	# 76 -> 74 (2026-12-23, boxes as the original): 수호석 #147672 is the wallet
	# of the guardian growth and 숙련 옵션 변경 티켓 #184652 the mastery ticket.
	# 12 + 74 -> 7 + 28 (2026-12-23): the 45 수련의 서, 기사단의 증표 #215394,
	# three 카탈리스트 and two 염령의 장갑 have an original use here again.
	# 28 -> 24 (2026-12-24): so have the four 속성 무기 강화 주문서 (각인).
	# 24 -> 23 (2026-12-24): and 그랑카인의 신탁서 #352344.
	# 23 -> 21 (2026-12-25): 라우풀 회복 주문서 #262498 and 그랑카인의 심안
	# #111242 are used from the bag, so 기란 성 and 아덴 성's spoils boxes are boxes.
	ck(REMOVED.INVEN_ONLY.size() == 7 and REMOVED.NO_OWNER.size() == 21, "the decision lists 7 + 21 items (+2 kept by substitute)")
	if not SOURCE.not_installed():
		for row: Array in [[261688, [[262498, 3]]], [261718, [[262498, 3], [111242, 1]]]]:
			var spoils: Dictionary = CASH.definition(row[0])
			ck(CASH.is_package(row[0]) and spoils.get("entries", []).map(func(e: Dictionary) -> Array: return [int(e.item_class_id), int(e.amount)]) == row[1], "box %d gives %s: %s" % [row[0], row[1], spoils.get("entries", [])])
	for id: int in KEPT_WALLETS: ck(not REMOVED.item(id), "kept wallet/owner %d is not removed" % id)
	# The box substitutes are kept apart from the craft list (a bake producer
	# input) on purpose; every box pair must equal the craft pair. Read as a
	# constant map so the craft list's name (USER_KEPT_SUBSTITUTES, or the
	# TEST_ITEM_SUBSTITUTES it was held in while #1414 was reverted) is checked
	# without a compile-time reference.
	var craft_script: Script = load("res://scripts/crafting/patch523_craft_approx.gd")
	var craft_consts: Dictionary = craft_script.get_script_constant_map()
	var craft_name: String = "USER_KEPT_SUBSTITUTES" if craft_consts.has("USER_KEPT_SUBSTITUTES") else "TEST_ITEM_SUBSTITUTES"
	var craft_pairs: Dictionary = craft_consts.get(craft_name, {})
	evidence["craft_substitute_list"] = craft_name
	ck(not REMOVED.KEPT_SUBSTITUTES.is_empty(), "box substitutes are listed")
	for id: int in REMOVED.KEPT_SUBSTITUTES:
		ck(craft_pairs.has(id) and int(craft_pairs[id]) == int(REMOVED.KEPT_SUBSTITUTES[id]),
			"box substitute %d→%d equals craft %s %s" % [id, int(REMOVED.KEPT_SUBSTITUTES[id]), craft_name, str(craft_pairs.get(id, "missing"))])
	if SOURCE.not_installed():
		print("CASH_BOX_REMOVED_ITEMS SKIPPED: run with --source523-pack=<root>")
		finish(true)
		return
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer = -100000
	if not ck(QA.enter_game(w), "actual Main entry (new game)"):
		finish(); return
	w.field_population.set_process(false); w.player.set_physics_process(false); w.player.auto_enabled = false
	# 1. Every box entry.
	var shop: Object = w.source_shop
	var seen: Dictionary = {}; var stack: Array = []; var left: Array = []; var wallets: Dictionary = {}; var wallets_removed: Array = []
	var shrunk_bag: int = 0; var shrunk_select: int = 0; var entries: int = 0
	for key: String in shop._bindings:
		if key.begins_with("4:"): stack.append(int(key.substr(2)))
	var listed: Array = stack.duplicate()
	while not stack.is_empty():
		var id: int = stack.pop_back()
		if seen.has(id): continue
		seen[id] = true
		var spec: Dictionary = CASH.definition(id)
		if not spec.get("removed_entries", []).is_empty():
			# The opening samples need a box the game still opens: a box that
			# is itself a dated removal (e.g. #374698 잭의 행운 카드 상자, no
			# keeping offer) has no record, and a bag still listing an unusable
			# entry is refused before any roll (roll_bag keeps the box).
			var usable: bool = not RUNTIME_RETIRED.item(id) and (spec.get("entries", []) as Array).all(func(e: Dictionary) -> bool: return not ((bool(e.get("given", false)) or int(e.get("probability", 0)) > 0) and RETIRED.item(e.get("item_class_id"))))
			if spec.kind == "bag" and shrunk_bag == 0 and usable: shrunk_bag = id
			if spec.kind == "select" and shrunk_select == 0 and usable: shrunk_select = id
		for e: Dictionary in spec.get("removed_entries", []):
			if int(e.get("item_class_id", 0)) in KEPT_WALLETS: wallets_removed.append([id, int(e.item_class_id)])
		for e: Dictionary in spec.get("entries", []):
			var eid: int = int(e.item_class_id)
			stack.append(eid)
			if spec.get("kind") == "gotcha": continue
			entries += 1
			if REMOVED.item(eid): left.append([id, eid])
			if eid in KEPT_WALLETS: wallets[eid] = true
	evidence["entries"] = entries
	ck(entries > 1000, "box entries walked: %d" % entries)
	ck(left.is_empty(), "no removed item is left in a box: %s" % str(left.slice(0, 8)))
	# Original 523 only (#1513, 2026-12-09): the walk starts from the offers
	# the original shops list (CashMarket, MarketDisplay, NPC goods). Before
	# #1513 every Inven name row matching an ItemClass was also bound, so boxes
	# no original offer sells were walked too and reached all 8 wallets. The
	# removal rule itself is that no box loses a kept wallet/owner entry.
	evidence["wallets_reached"] = wallets.keys()
	ck(not wallets.is_empty() and wallets.keys().all(func(id: int) -> bool: return id in KEPT_WALLETS), "kept wallets/owners stay in the offered boxes: %s" % str(wallets.keys()))
	ck(wallets_removed.is_empty(), "no box lost a kept wallet/owner entry: %s" % str(wallets_removed.slice(0, 8)))
	# 2. Boxes emptied by the removal.
	var emptied: Dictionary = CASH.emptied_boxes()
	var emptied_rows: Array = []
	for box: int in emptied:
		emptied_rows.append({"id":box, "name":CASH.label(box), "listed_offer":listed.has(box), "removed":emptied[box]})
		ck(not CASH.is_package(box), "emptied box %d is no box" % box)
	evidence["emptied_boxes"] = emptied_rows
	# The fixed list the shop and install use equals the computed one.
	for box: int in REMOVED.EMPTIED_BOXES: CASH.definition(box)
	var computed: Array = CASH.emptied_boxes().keys(); computed.sort()
	var listed_fixed: Array = REMOVED.EMPTIED_BOXES.keys(); listed_fixed.sort()
	ck(computed == listed_fixed, "the fixed emptied-box list matches the definitions (%s vs %s)" % [str(computed), str(listed_fixed)])
	# How an emptied box is still offered or nested (reported for a decision).
	var sold: Array = []; var nested: Array = []
	for box: int in REMOVED.EMPTIED_BOXES:
		if shop._bindings.has("4:%d" % box): sold.append([box, CASH.label(box), str(CASH.resolve(w, box, false).get("kind", ""))])
		for parent: int in seen:
			var parent_spec: Dictionary = CASH.definition(parent)
			if parent_spec.get("kind") in ["bag", "select"] and parent_spec.entries.any(func(e: Dictionary) -> bool: return int(e.item_class_id) == box): nested.append([parent, CASH.label(parent), box])
	evidence["emptied_sold"] = sold
	evidence["emptied_nested"] = nested
	ck(sold.is_empty(), "no emptied box is sold: %s" % str(sold))
	ck(nested.is_empty(), "no emptied box is left inside another box (cascade): %s" % str(nested))
	# 2b. User decision 2026-12-20 (option (a)): with #320802 kept, the three
	# 카탈리스트 상자 give their original rows, #320802 ×8 and the catalyst
	# (back 2026-12-23), and the 카탈리스트 선택 상자 keep their three
	# sub-boxes, so none of the 6 is emptied. Each is sold only where an
	# original MarketDisplay row lists a purchase delivering it.
	var displayed: Array[int] = CASH.displayed_purchases(shop.catalog)
	var catalyst_rows: Dictionary = {292882:[289322], 292892:[289072], 292902:[289062]}
	var catalyst_sale: Array = []
	for box: int in [292882, 292892, 292902, 292662, 328068, 367202]:
		var spec: Dictionary = CASH.definition(box)
		var rows: Array = spec.get("entries", []).map(func(e: Dictionary) -> Array: return [int(e.item_class_id), int(e.amount)])
		var removed_rows: Array = spec.get("removed_entries", []).map(func(e: Dictionary) -> int: return int(e.item_class_id))
		ck(CASH.is_package(box) and not REMOVED.EMPTIED_BOXES.has(box) and not CASH.emptied_boxes().has(box), "catalyst box %d is a box again (not emptied)" % box)
		if catalyst_rows.has(box): ck(rows.size() == 2 and [320802, 8] in rows and [catalyst_rows[box][0], 1] in rows and removed_rows.is_empty(), "catalyst box %d gives its original rows, the catalyst and #320802 ×8: %s removed %s" % [box, str(rows), str(removed_rows)])
		else: ck(rows == [[292902, 1], [292892, 1], [292882, 1]] and removed_rows.is_empty(), "catalyst selection box %d keeps its three sub-boxes: %s" % [box, str(rows)])
		var display_purchases: Array = []
		for purchase: int in displayed:
			if box in Array(CASH._install_products(shop.catalog, purchase, true)): display_purchases.append(purchase)
		var cash_market: Array = []
		for key: String in CASH.CashMarket.data().entries:
			if box in Array(CASH._install_products(shop.catalog, int(key), false)): cash_market.append(int(key))
		var bound: bool = shop._bindings.has("4:%d" % box)
		# A listed box can still be out of sale by the earlier rules (an
		# "(이벤트)" display item, a dated removal: retired_runtime_items523).
		var retired: bool = RUNTIME_RETIRED.item(box)
		catalyst_sale.append({"id":box, "name":CASH.label(box), "sold":bound, "market_display_purchases":display_purchases, "cash_market_purchases":cash_market, "retired":retired, "retired_display":RETIRED.item(box)})
		ck(bound == (not display_purchases.is_empty() and not retired) and cash_market.all(func(id: int) -> bool: return id in display_purchases), "catalyst box %d is sold exactly when an original MarketDisplay row lists it (and no earlier rule retires it): %s" % [box, str(catalyst_sale.back())])
	evidence["catalyst_sale"] = catalyst_sale
	# A held emptied box: kept, refused with the original sentence, deletable.
	var held_box: int = 196031 # 국왕의 코인 상자: only the removed coin
	if ck(emptied.has(held_box), "국왕의 코인 상자 is emptied"):
		var box_record: Dictionary = {}
		for record: Variant in w.catalog_db.get("아이템", []):
			if record is Dictionary and int(record.get("source_item_class_id", 0)) == held_box and str(record.get("source", "")) == CASH.TAG: box_record = record; break
		if ck(not box_record.is_empty(), "the emptied box keeps its catalog record (held boxes load)"):
			var box_name: String = str(box_record.name)
			w.inventory[box_name] = 2
			var bag_before: Dictionary = w.inventory.duplicate(true)
			ck(CASH.try_use(w, box_name), "using the held emptied box is handled")
			evidence["held_box_use"] = {"box":box_name, "message":str(w.hud.message_label.text)}
			ck(w.inventory == bag_before and str(w.hud.message_label.text) == RETIRED.REASON, "the held emptied box is kept and refused with the original sentence: %s" % str(evidence.held_box_use))
			ck(DELETE.quote(w, box_name).get("ok", false), "the held emptied box is deletable")
			w.inventory.erase(box_name)
	# 3. Openings.
	var class_id: int = CASH.current_class(w)
	# Since 2026-12-23 no offered bag lost an entry; a dropped one still did.
	if shrunk_bag == 0: shrunk_bag = 8521 # 행운상자
	if ck(not CASH.definition(shrunk_bag).get("removed_entries", []).is_empty(), "a bag box lost removed entries"):
		var spec: Dictionary = CASH.definition(shrunk_bag)
		var rng := RandomNumberGenerator.new(); rng.seed = 5238
		var bad_roll: Array = []; var rolled: int = 0
		for i: int in 300:
			var roll: Dictionary = CASH.roll_bag(spec, class_id, rng)
			if not roll.get("ok", false): continue
			rolled += 1
			for r: Dictionary in roll.rewards:
				if REMOVED.item(int(r.item_class_id)): bad_roll.append(int(r.item_class_id))
		evidence["bag"] = {"id":shrunk_bag, "name":CASH.label(shrunk_bag), "rolled":rolled, "removed":spec.removed_entries.map(func(e: Dictionary) -> int: return int(e.item_class_id))}
		ck(rolled > 0 and bad_roll.is_empty(), "the bag rolls only kept entries (%d rolls): %s" % [rolled, str(bad_roll.slice(0, 5))])
		var box_name: String = str(CASH.box_record(w, shrunk_bag).get("name", ""))
		if ck(not box_name.is_empty(), "the bag box has its catalog record"):
			w.inventory[box_name] = int(w.inventory.get(box_name, 0)) + 1
			var before: Dictionary = w.inventory.duplicate(true)
			CASH.try_use(w, box_name)
			for frame: int in 3: await process_frame
			var added: Array = []
			for key: String in w.inventory:
				if int(w.inventory[key]) > int(before.get(key, 0)): added.append(key)
			var removed_names: Array = []
			for key: String in added:
				var record: Dictionary = w._find_catalog_item_record(key)
				if REMOVED.item(int(record.get("source_item_class_id", 0))): removed_names.append(key)
			evidence["bag_open"] = {"box":box_name, "added":added, "message":str(w.hud.message_label.text)}
			ck(int(w.inventory.get(box_name, 0)) == int(before[box_name]) - 1 and not added.is_empty() and removed_names.is_empty(), "an actual bag opening lands only kept items: %s" % str(evidence.bag_open))
	# Since 2026-12-24 (그랑카인의 신탁서) every selection box has its original rows.
	ck(shrunk_select == 0, "no usable selection box lacks an original row: %d" % shrunk_select)
	# 3b. The 드래곤의 다이아몬드 boxes stay and give the kept substitute
	# (user decision 2026-12-08, cash_box_removed523.KEPT_SUBSTITUTES), in the rows' amounts.
	for box: int in [265778, 245961]:
		var spec: Dictionary = CASH.definition(box)
		# Kept (a box, not emptied). Whether a shop sells it depends on an
		# original offer listing it; its Inven name-row binding went with #1513.
		evidence["diamond_box_%d_offered" % box] = shop._bindings.has("4:%d" % box)
		ck(CASH.is_package(box) and not emptied.has(box) and not shop._bindings.get("4:%d" % box, {}).has("gold"), "드래곤의 다이아몬드 box %d is kept" % box)
		var given: Dictionary = CASH.resolve(w, 113892)
		ck(given.get("name") == "드래곤의 다이아몬드 · 원본#549" and int(given.get("substituted_from", 0)) == 113892, "the box row gives 드래곤의 다이아몬드 · 원본#549: " + str(given.get("name")))
		var record: Dictionary = CASH.box_record(w, box)
		if spec.get("kind") == "bag" and ck(not record.is_empty(), "box %d has its record" % box):
			var box_name: String = str(record.name)
			w.inventory[box_name] = int(w.inventory.get(box_name, 0)) + 1
			var held: int = int(w.inventory.get("드래곤의 다이아몬드 · 원본#549", 0))
			var amount: int = 0
			for e: Dictionary in spec.entries: if bool(e.given): amount += int(e.amount)
			CASH.try_use(w, box_name)
			for frame: int in 3: await process_frame
			evidence["diamond_%d" % box] = {"before":held, "after":int(w.inventory.get("드래곤의 다이아몬드 · 원본#549", 0)), "given_rows_amount":amount, "message":str(w.hud.message_label.text)}
			ck(int(w.inventory.get("드래곤의 다이아몬드 · 원본#549", 0)) > held and not w.inventory.has("드래곤의 다이아몬드 (각인)"), "opening box %d lands the 523 diamond: %s" % [box, str(evidence["diamond_%d" % box])])
	# 4. A held "cash523:320802" stack (user decision 2026-12-20). Before
	# #320802 left NO_OWNER, boxes issued 빛나는 장비 강화 주문서 under that
	# plain record. Its record stays registered (an old save loads) and the
	# load migrates the stack to the original 523 stack #320802 with the same
	# quantity; a save/reload round-trip then keeps it (save preserved).
	var held_id: int = 320802
	var held_count: int = 7
	var held: Dictionary = {}
	for record: Variant in w.catalog_db.get("아이템", []):
		if record is Dictionary and str(record.get("sourceId", "")) == "cash523:%d" % held_id: held = record; break
	var native: Dictionary = CASH.native_record(w, held_id)
	evidence["held_legacy"] = {"name":held.get("name"), "source":held.get("source"), "native":native.get("name")}
	if ck(not held.is_empty() and held.get("source") == CASH.ITEM_TAG and int(held.get("source_item_class_id", 0)) == held_id, "the old record cash523:%d stays registered (held stacks load): %s" % [held_id, str(evidence.held_legacy)]) \
			and ck(not native.is_empty() and str(native.name) != str(held.name), "#%d has its original 523 stack: %s" % [held_id, str(evidence.held_legacy)]):
		var name: String = str(held.name)
		var native_name: String = str(native.name)
		for key: String in w.inventory.keys():
			if key == native_name: w.inventory.erase(key)
		for uid: Variant in w.item_instances.keys():
			if w.item_instances[uid] is Dictionary and str(w.item_instances[uid].get("name", "")) == native_name: w.item_instances.erase(uid)
		w.inventory[name] = held_count
		ck(w._save_game(true) == OK, "an old save holding cash523:%d ×%d commits" % [held_id, held_count])
		w.inventory.erase(name)
		w._load_game(true)
		w.field_population.set_process(false); w.player.set_physics_process(false)
		var native_units: int = 0
		for uid: Variant in w.item_instances:
			if w.item_instances[uid] is Dictionary and str(w.item_instances[uid].get("name", "")) == native_name: native_units += 1
		evidence["held_migrated"] = {"legacy":w.inventory.get(name), "native":w.inventory.get(native_name), "native_units":native_units}
		ck(not w.inventory.has(name) and int(w.inventory.get(native_name, 0)) == held_count and native_units > 0, "the load migrates cash523:%d ×%d to the original stack ×%d: %s" % [held_id, held_count, held_count, str(evidence.held_migrated)])
		ck(w._save_game(true) == OK, "a save after the migration commits")
		w.inventory.erase(native_name)
		w._load_game(true)
		w.field_population.set_process(false); w.player.set_physics_process(false)
		evidence["held_round_trip"] = {"legacy":w.inventory.get(name), "native":w.inventory.get(native_name)}
		ck(not w.inventory.has(name) and int(w.inventory.get(native_name, 0)) == held_count, "the migrated stack survives a save/reload unchanged: %s" % str(evidence.held_round_trip))
		# A native stack is deleted by its receipted unit (name@@@uid).
		var unit: String = ""
		for uid: Variant in w.item_instances:
			if w.item_instances[uid] is Dictionary and str(w.item_instances[uid].get("name", "")) == native_name: unit = native_name + "@@@" + str(uid)
		var quote: Dictionary = DELETE.quote(w, unit)
		evidence["delete_quote"] = {"unit":unit, "quote":quote}
		ck(not unit.is_empty() and quote.get("ok", false), "the migrated stack is deletable: %s" % str(evidence.delete_quote))
	# 4a. A held 수호석 상자 (특수던전) #197541 (a box again 2026-12-23, sold by
	# no offer) still has its record, loads and opens into the 수호석 wallet.
	var stone_box: Dictionary = {}
	for record: Variant in w.catalog_db.get("아이템", []):
		if record is Dictionary and str(record.get("sourceId", "")) == "cash523:197541": stone_box = record; break
	if ck(not stone_box.is_empty(), "the old record cash523:197541 stays registered"):
		var stones: int = int(w.inventory.get("수호석", 0))
		w.inventory[str(stone_box.name)] = 1
		ck(w._save_game(true) == OK, "an old save holding cash523:197541 commits")
		w.inventory.erase(str(stone_box.name))
		w._load_game(true)
		w.field_population.set_process(false); w.player.set_physics_process(false)
		var box_key: String = ""
		for key: String in w.inventory:
			if CASH.definition_id_of(w, key) == 197541: box_key = key
		if ck(not box_key.is_empty(), "the held box is still in the bag after a load"):
			await w._activate_inventory_input(box_key)
			for frame: int in 3: await process_frame
			ck(not w.inventory.has(box_key) and int(w.inventory.get("수호석", 0)) == stones + 1, "it opens into the 수호석 wallet: %d -> %d %s" % [stones, int(w.inventory.get("수호석", 0)), w.hud.message_label.text])
	# 4a-2. 기란 성 and 아덴 성's spoils boxes open into the original stacks the
	# bag uses: 라우풀 회복 주문서 and (아덴) 그랑카인의 심안.
	for box: int in [261688, 261718]:
		var spoils: String = str(CASH.box_record(w, box).get("name", ""))
		if not ck(not spoils.is_empty(), "box %d has its record" % box): continue
		var scroll: String = str(CASH.native_record(w, 262498).name)
		var insight: String = str(CASH.native_record(w, 111242).name)
		var had: Array = [int(w.inventory.get(scroll, 0)), int(w.inventory.get(insight, 0))]
		w.inventory[spoils] = 1
		await w._activate_inventory_input(spoils)
		for frame: int in 3: await process_frame
		var got: Array = [int(w.inventory.get(scroll, 0)) - had[0], int(w.inventory.get(insight, 0)) - had[1]]
		ck(not w.inventory.has(spoils) and got == [3, 1 if box == 261718 else 0], "box %d gives %s: %s" % [box, got, w.hud.message_label.text])
		w.hp = w._effective_max_hp()
		w.ai_users.state.set_alignment("player", -20000)
		for item_name: String in ([scroll, insight] if box == 261718 else [scroll]):
			w.item_use_cooldowns = {}
			var held_now: int = int(w.inventory.get(item_name, 0))
			await w._activate_inventory_input(item_name)
			for frame: int in 3: await process_frame
			ck(int(w.inventory.get(item_name, 0)) == held_now - 1, "%s from the box is used: %s" % [item_name, w.hud.message_label.text])
		ck(w.ai_users.state.alignment("player") == 0, "the scroll from box %d raises the alignment: %d" % [box, w.ai_users.state.alignment("player")])
		if box == 261718: ck(w.active_item_buffs.values().any(func(buff: Variant) -> bool: return buff is Dictionary and int(buff.get("source_item_class_id", 0)) == 111242), "그랑카인의 심안 from the box runs its buff")
	# 4b. The same for 숙련 옵션 변경 티켓 #184652 (back 2026-12-23): the load
	# makes a held plain stack the tickets the mastery screen counts.
	var plain: Dictionary = {}
	for record: Variant in w.catalog_db.get("아이템", []):
		if record is Dictionary and str(record.get("sourceId", "")) == "cash523:184652": plain = record; break
	if ck(not plain.is_empty(), "the old record cash523:184652 stays registered"):
		var tickets: int = int(w.weapon_mastery.balance(1814))
		w.inventory[str(plain.name)] = 3
		ck(w._save_game(true) == OK, "an old save holding cash523:184652 ×3 commits")
		w.inventory.erase(str(plain.name))
		w._load_game(true)
		w.field_population.set_process(false); w.player.set_physics_process(false)
		ck(not w.inventory.has(str(plain.name)) and int(w.weapon_mastery.balance(1814)) == tickets + 3, "the mastery screen counts the 3 held tickets: %d -> %d" % [tickets, int(w.weapon_mastery.balance(1814))])
	# 4c. And 기사단의 증표 #215394 and 그랑카인의 신탁서 #352344: the load makes a
	# held plain stack the original stack the crafts and the bag use take.
	for id: int in [215394, 352344, 262498, 111242]:
		var plain_row: Dictionary = {}
		for record: Variant in w.catalog_db.get("아이템", []):
			if record is Dictionary and str(record.get("sourceId", "")) == "cash523:%d" % id: plain_row = record; break
		var native_row: Dictionary = CASH.native_record(w, id)
		if not ck(not plain_row.is_empty() and not native_row.is_empty(), "the old record cash523:%d stays registered" % id): continue
		var amount: int = 700 if id == 215394 else 3
		var units: int = int(w.inventory.get(str(native_row.name), 0))
		w.inventory[str(plain_row.name)] = amount
		ck(w._save_game(true) == OK, "an old save holding cash523:%d ×%d commits" % [id, amount])
		w.inventory.erase(str(plain_row.name))
		w._load_game(true)
		w.field_population.set_process(false); w.player.set_physics_process(false)
		ck(not w.inventory.has(str(plain_row.name)) and int(w.inventory.get(str(native_row.name), 0)) == units + amount, "the %d held become %s: %d" % [amount, native_row.name, int(w.inventory.get(str(native_row.name), 0))])
	w.queue_free()
	await process_frame
	finish()
