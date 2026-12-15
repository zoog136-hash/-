extends SceneTree
## User decision 2026-12-08 (relayed by the coordinator): the 91 cash box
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
## 4. an already held removed item (also from an emptied box) keeps its
##    catalog record after a reload
##    (save preserved) and is deletable through the bag (#1370 scope).
## Without the pack: SKIPPED (not a pass for the phone scene).
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const CASH = preload("res://scripts/shop/source523_cash_packages.gd")
const REMOVED = preload("res://scripts/shop/cash_box_removed523.gd")
const DELETE = preload("res://scripts/loot/inventory_item_delete.gd")
const RETIRED = preload("res://scripts/loot/retired_enhancement_items523.gd")
const RUNTIME_RETIRED = preload("res://scripts/loot/retired_runtime_items523.gd")
## System wallets and existing owners that stay in the boxes.
const KEPT_WALLETS: Array[int] = [26, 3242, 3631, 246058, 3252, 7641, 7651, 754]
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

## Choose from the definition and live removal policy, independently of the
## roll, catalog registration and grant being tested. Market-kept items use
## the same runtime policy as the game, never the raw removal bitmap.
func opening_candidate(spec: Dictionary, class_id: int) -> Dictionary:
	var id: int = int(spec.item_class_id)
	var result: Dictionary = {"id":id,"kind":spec.kind,"class_id":class_id,
		"runtime_retired":RUNTIME_RETIRED.item(id),"market_exempt":RUNTIME_RETIRED.MARKET.exempt(id),
		"market_kept":RUNTIME_RETIRED.MARKET.kept_now(id),"eligible":[],"retired_rewards":[],"reason":""}
	if result.runtime_retired:
		result.reason = "box is retired by runtime policy"
		return result
	if spec.kind == "select" and int(spec.get("root_class_id",0)) not in [0,class_id]:
		result.reason = "selection root excludes current class"
		return result
	for entry: Dictionary in spec.entries:
		if spec.kind == "bag":
			if int(entry.limit_class) not in [CASH.ALL_CLASSES,class_id]: continue
			if not entry.given and int(entry.probability) <= 0: continue
		elif int(entry.get("class_id",0)) not in [0,class_id]: continue
		var reward_id: int = int(entry.item_class_id)
		if RUNTIME_RETIRED.item(reward_id): result.retired_rewards.append(reward_id)
		else: result.eligible.append(reward_id)
	if spec.kind == "bag" and not result.retired_rewards.is_empty(): result.reason = "eligible reward is retired by runtime policy"
	elif result.eligible.is_empty(): result.reason = "no positive reward for current class"
	return result

func _run() -> void:
	ck(REMOVED.INVEN_ONLY.size() == 12 and REMOVED.NO_OWNER.size() == 77, "the decision lists 12 + 77 items (+2 kept by substitute)")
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
	var class_id: int = CASH.current_class(w)
	var seen: Dictionary = {}; var stack: Array = []; var left: Array = []; var wallets: Dictionary = {}; var wallets_removed: Array = []
	var shrunk_bag: int = 0; var shrunk_select: int = 0; var entries: int = 0
	var opening_candidates: Array = []
	for key: String in shop._bindings:
		if key.begins_with("4:"): stack.append(int(key.substr(2)))
	var listed: Array = stack.duplicate()
	while not stack.is_empty():
		var id: int = stack.pop_back()
		if seen.has(id): continue
		seen[id] = true
		var spec: Dictionary = CASH.definition(id)
		if not spec.get("removed_entries", []).is_empty():
			var candidate: Dictionary = opening_candidate(spec,class_id)
			candidate["name"] = CASH.label(id)
			opening_candidates.append(candidate)
			if str(candidate.reason).is_empty():
				if spec.kind == "bag" and shrunk_bag == 0: shrunk_bag = id
				if spec.kind == "select" and shrunk_select == 0: shrunk_select = id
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
	evidence["opening_candidates"] = opening_candidates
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
	# A held emptied box: kept, refused with the original sentence, deletable.
	var held_box: int = 197541 # 수호석 상자 (특수던전): only 수호석 (removed)
	if ck(emptied.has(held_box), "수호석 상자 (특수던전) is emptied"):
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
	if ck(shrunk_bag > 0, "a runtime-eligible bag box lost removed entries"):
		var spec: Dictionary = CASH.definition(shrunk_bag)
		var rng := RandomNumberGenerator.new(); rng.seed = 5238
		var bad_roll: Array = []; var rolled: int = 0; var roll_failures: Array = []
		for i: int in 300:
			var roll: Dictionary = CASH.roll_bag(spec, class_id, rng)
			if not roll.get("ok", false):
				roll_failures.append({"roll":i,"reason":str(roll.get("reason","missing reason"))})
				continue
			rolled += 1
			for r: Dictionary in roll.rewards:
				if REMOVED.item(int(r.item_class_id)): bad_roll.append(int(r.item_class_id))
		evidence["bag"] = {"id":shrunk_bag, "name":CASH.label(shrunk_bag), "rolled":rolled, "roll_failures":roll_failures, "removed":spec.removed_entries.map(func(e: Dictionary) -> int: return int(e.item_class_id))}
		ck(rolled == 300 and roll_failures.is_empty() and bad_roll.is_empty(), "the eligible bag rolls only kept entries (%d/300 rolls): %s" % [rolled, str(bad_roll.slice(0, 5))])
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
	if ck(shrunk_select > 0, "a runtime-eligible selection box lost removed entries"):
		var spec: Dictionary = CASH.definition(shrunk_select)
		var offered: Array = CASH.options(spec, class_id).map(func(e: Dictionary) -> int: return int(e.item_class_id))
		evidence["select"] = {"id":shrunk_select, "name":CASH.label(shrunk_select), "offered":offered.size()}
		ck(not offered.is_empty() and offered.all(func(id: int) -> bool: return not REMOVED.item(id)), "the eligible selection box offers only kept entries")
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
	# 4. A held removed item: kept through a reload, deletable.
	# 빛나는 장비 강화 주문서: only in boxes the removal emptied or shrank
	# (e.g. the listed 카탈리스트 상자), so its record must still be registered.
	var held_id: int = 320802
	var held: Dictionary = {}
	for record: Variant in w.catalog_db.get("아이템", []):
		if record is Dictionary and str(record.get("sourceId", "")) == "cash523:%d" % held_id: held = record; break
	if ck(not held.is_empty(), "the removed item #%d keeps its catalog record (held stacks load)" % held_id):
		var name: String = str(held.name)
		w.inventory[name] = 3
		ck(w._save_game(true) == OK, "a save holding #%d commits" % held_id)
		w.inventory.erase(name)
		w._load_game(true)
		w.field_population.set_process(false); w.player.set_physics_process(false)
		ck(int(w.inventory.get(name, 0)) == 3, "the held stack survives the reload unchanged")
		var quote: Dictionary = DELETE.quote(w, name)
		evidence["delete_quote"] = quote
		ck(quote.get("ok", false), "the held stack is deletable: %s" % str(quote))
	w.queue_free()
	await process_frame
	finish()
