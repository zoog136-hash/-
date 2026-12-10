extends "res://tests/skill_card_deck_main_test.gd"
## Original UI49 and 523 tables. "seed" and "legacy" use the same isolated
## profile in consecutive processes. Default exercises both actual box owners.
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const TRIM = preload("res://scripts/loot/save_provenance_trim.gd")
const NATIVE_BOX := 177172
const CASH_BOX := 273931
const PACK_KEY := "스킬 카드 뽑기팩 (기사) · 원본#176972"
const PACK_NAME := "스킬 카드 뽑기팩 (기사)"

func issue(id: int, bless: int = 1) -> Dictionary:
	var result: Dictionary = SUPPLY.stage(w,[{"item_class_id":id,"amount":1,"bless_raw":bless,"enchant":0}],{"kind":"isolated_fixture"})
	if not check(result.get("ok",false), "issue the original fixture item #%d" % id): return {}
	w.inventory = result.overrides.inventory
	w.item_instances = result.overrides.item_instances
	return DROPS.definition_id(str(id)).get("native_record",{})

func bag_pack_rows() -> Array[int]:
	var rows: Array[int] = []
	if not await open_bag():
		check(false,"open the original bag")
		return rows
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	for item: Dictionary in view._slots.entries().get("current_display_rows",[]):
		var key: String = str(item.get("reference","")).get_slice("@@@",0)
		if key == PACK_KEY or key == PACK_NAME: rows.append(int(item.amount))
	rows.sort()
	return rows

func check_merged() -> void:
	var counts: Array[int] = await bag_pack_rows()
	check(counts == [2] and int(w.inventory.get(PACK_KEY,0)) == 2 and not w.inventory.has(PACK_NAME), "original bag displays one two-unit stack (%s)" % str(counts))
	evidence["bag"] = counts
	var current: Dictionary = STACK.proof(w,reference(PACK_KEY).get_slice("@@@",1))
	var journal: Dictionary = w.consumable_service.export_state().get(STACK.MERGES,{})
	var receipt: Dictionary = current.get("receipt",{})
	# User decision 2026-12-05 (a9dfd3b71, native_stack_compact.gd): a stack is
	# its item ID, bless and remaining count only; bag stacking writes one flat
	# first-grant receipt of the merged count and no merge journal.
	evidence["receipt"] = receipt
	check(int(current.get("remaining",0)) == 2 and int(receipt.get("item_class_id",0)) == KNIGHT_PACK and int(receipt.get("bless_raw",0)) == 1
		and int(receipt.get("granted_quantity",0)) == 2 and receipt.get("origin") == {"kind":TRIM.GRANT_KIND} and journal.is_empty(),
		"both grants merge into one flat two-unit receipt of the exact pack without source information")

func open_both_boxes() -> void:
	var native: Dictionary = issue(NATIVE_BOX)
	var cash: Dictionary = CASH.box_record(w,CASH_BOX)
	if not check(not native.is_empty() and cash.get("sourceId") == "cash523:273931", "two exact original box identities"): return
	for box: int in [NATIVE_BOX,CASH_BOX]:
		var reward: Dictionary = CASH.roll_bag(CASH.definition(box),CASH.current_class(w),RandomNumberGenerator.new())
		check(reward.get("ok",false) and reward.rewards.size() == 1 and reward.rewards[0].item_class_id == KNIGHT_PACK, "original box #%d awards the same knight pack" % box)
	w.inventory[cash.name] = 1
	w._update_hud()
	var native_used: Dictionary = await use_from_bag(native.name)
	var native_rows: Array[int] = await bag_pack_rows()
	check(native_used.get("used") == 1 and native_rows == [1], "native box adds one pack")
	var cash_used: Dictionary = await use_from_bag(cash.name)
	check(cash_used.get("used") == 1,"cash box also opens once through the bag")
	await check_merged()

func legacy_seed() -> void:
	var cash: Dictionary = CASH.box_record(w,KNIGHT_PACK)
	if not check(cash.get("name") == PACK_NAME and cash.get("sourceId") == "cash523:176972", "historical cash key is exact"): return
	if (issue(KNIGHT_PACK)).is_empty(): return
	w.inventory[cash.name] = 1
	w._update_hud()
	check(await bag_pack_rows() == [1,1],"legacy bag stores separate cash and physical rows")
	check(w._save_game(true) == OK,"write the historical stock shape for a cold launch")

func spend_pack_stock() -> void:
	var old_cards: int = held_total()
	# Fail the actual atomic writer before approving a transaction.
	if not check(w._save_game(true) == OK,"save owned packs before the failure check"): return
	var old_file: String = FileAccess.get_sha256(w.save_path())
	var old_shop: Dictionary = w.source_shop.export_state()
	var temp: String = w.save_path() + ".tmp"
	if not check(DirAccess.make_dir_absolute(temp) == OK,"isolate a save write failure"): return
	var blocked: Dictionary = await use_from_bag(PACK_KEY)
	DirAccess.remove_absolute(temp)
	check(blocked.get("used") == 0 and FileAccess.get_sha256(w.save_path()) == old_file and held_total() == old_cards
		and int(w.inventory.get(PACK_KEY,0)) == 2 and w.source_shop.export_state() == old_shop, "failed save preserves both packs, skill cards and the draw stream")
	w._load_game(true)
	await frames(6)
	for remaining: int in [1,0]:
		var drawn: Dictionary = await draw_from_bag(PACK_KEY,false)
		check(drawn.get("results",[]).size() == 10 and int(w.inventory.get(PACK_KEY,0)) == remaining, "one use gives the same ten-card pool; %d packs left" % remaining)
		await close_popups()
	check(held_total() == old_cards + 20, "repeat use accounts for both outputs")
	w._load_game(true)
	await frames(6)
	check(not w.inventory.has(PACK_KEY) and held_total() == old_cards + 20, "the two debits and the awarded cards survive reload")

func preserve_locked_stock() -> void:
	var old_pack: Dictionary = CASH.box_record(w,KNIGHT_PACK)
	if not check(old_pack.get("name") == PACK_NAME and not (issue(KNIGHT_PACK)).is_empty(), "keep a second exact legacy pack for a locked-stock case"): return
	w.inventory[old_pack.name] = 1
	w._set_item_locked(old_pack.name,true)
	if not check(w._save_game(true) == OK,"persist the locked legacy pack"): return
	w._load_game(true)
	await frames(6)
	var counts: Array[int] = await bag_pack_rows()
	check(counts == [1,1] and w._item_locked(PACK_NAME) and not w._item_locked(PACK_KEY), "reload preserves the locked legacy pack separately")
	var original: Dictionary = SOURCE.row("ItemClass",KNIGHT_PACK)
	var differently_bound: Dictionary = SOURCE.row("ItemClass",354052)
	check(original.get("IsDroppable") == true and differently_bound.get("IsDroppable") == false
		and CASH.label(354052) == CASH.label(KNIGHT_PACK), "the equally named non-droppable original remains a different item")

func run() -> void:
	var phase: String = OS.get_environment("TWILIGHT_SKILL_PACK_STOCK_PHASE")
	if SOURCE.not_installed() or OS.get_environment("TWILIGHT_SOURCE_UI").is_empty():
		check(phase.is_empty(),"the requested private phase needs original tables and UI")
	else:
		root.size = Vector2i(1280,720)
		w = load("res://Main.tscn").instantiate()
		root.add_child(w)
		hud = w.hud
		w.set_process(false)
		w.field_population.set_process(false)
		w.save_timer = -100000
		if check(QA.enter_game(w,"기사"),"actual Main starts the isolated character"):
			await frames(4)
			w.player.set_physics_process(false)
			check(CASH.shared_draw_pack(w,KNIGHT_PACK).get("sourceId") == "m523:item:176972","original owners agree on the exact pack and its pool")
			check(CASH.shared_draw_pack(w,180493).is_empty(),"a dated variant is not accepted as a permanent shared pack")
			match phase:
				"seed": await legacy_seed()
				"legacy":
					await check_merged()
					await spend_pack_stock()
				_:
					await open_both_boxes()
					await spend_pack_stock()
					await preserve_locked_stock()
		w.queue_free()
		await frames()
	print("SKILL_DRAW_PACK_STOCK_RESULT ",JSON.stringify(PRESENCE.skipped({"phase":phase,"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed() and not OS.get_environment("TWILIGHT_SOURCE_UI").is_empty(), "skill draw pack stock with original tables and UI")))
	quit(0 if failures.is_empty() else 1)
