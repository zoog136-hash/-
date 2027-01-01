extends "res://tests/eva_auto_potion523_main_test.gd"

const Binding = preload("res://scripts/quickslots/item_binding.gd")
const Dummy = preload("res://scripts/quests/source_dummy523.gd")
const Retired = preload("res://scripts/loot/retired_enhancement_items523.gd")
const MANA := 2501
const MATERIAL := 254
const SLOT := 7

func run() -> void:
	check_exact_holders()
	if "--runtime" in OS.get_cmdline_user_args():
		var isolated: bool = OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/") and not FileAccess.file_exists(ACCOUNT.DEFAULT_PATH)
		if check(isolated, "isolated save") and check(SOURCE.identity().get("source_sha256") == SOURCE.SOURCE_SHA,"pinned original"):
			root.size = Vector2i(1280,574)
			if await start_main():
				await actual_slots()
	if is_instance_valid(world):
		world.queue_free()
		await process_frame
	ACCOUNT.session.clear()
	print("CATALOG_QUICKSLOT_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures}, "--runtime" in OS.get_cmdline_user_args(), "the quick slot search on actual Main (--runtime)")))
	quit(0 if failures.is_empty() else 1)

func check_exact_holders() -> void:
	var ordinary: Dictionary = {"name":"same","sourceId":"m523:item:101","source_bless_raw":1}
	var different: Dictionary = {"name":"same","sourceId":"m523:item:102","source_bless_raw":1}
	var blessed: Dictionary = {"name":"same","sourceId":"m523:item:101","source_bless_raw":2}
	var entry: Dictionary = Binding.catalog_entry("m523:item:101",ordinary)
	var rows: Dictionary = {"wrong":{"name":"same","record":different},"blessed":{"name":"same","record":blessed}}
	var all_open := func(_name: String, _id: String) -> bool: return false
	var replaced := func(_name: String, id: String) -> bool: return id == "spent"
	check(indexed_reference(entry, rows, false, all_open).is_empty(), "same-name other IDs and blessing are not matches")
	rows.spent = {"name":"same","record":ordinary}
	rows.depleted = {"name":"same","record":ordinary,"source_native_stack_quantity":0}
	rows.acquired = {"name":"same","record":ordinary}
	check(indexed_reference(entry, rows, false, replaced) == "same@@@acquired", "exact available stack outranks locked stock")
	rows.erase("acquired")
	rows.erase("spent")
	var state: Dictionary = JSON.parse_string(JSON.stringify(entry))
	check(indexed_reference(state, rows, true, all_open).is_empty(), "foreign physical stock does not become a name-only use after reload")
	check(indexed_reference(state, {}, true, all_open) == "same", "legacy plain units accepted only with an unambiguous catalog identity")
	check(Binding.catalog_reference(state, ["spent"], rows, false, all_open).is_empty(),
		"previous holder removed by spending is revalidated safely")
	rows = {"legacy":{"name":"same"}}
	check(indexed_reference(state, rows, true, all_open) == "same@@@legacy" and indexed_reference(state, rows, false, all_open).is_empty(),
		"a legacy physical row requires unambiguous catalogue identity")

func indexed_reference(entry: Dictionary, rows: Dictionary, unique_name: bool, locked: Callable) -> String:
	var by_name: Dictionary = Binding.index_catalog_stock(rows)
	return Binding.catalog_reference(entry, by_name.get(entry.id, []), rows, unique_name, locked)

func actual_slots() -> void:
	# Production enables autosave workers on Android, but Godot headless does not.
	world.background_save_enabled = true
	audit_catalogue()
	world.quickslots = []
	world._normalize_quickslots()
	world.ui_preferences.edited_quickslots[world.job_class] = true
	world._update_hud()
	world.level = 90
	world.self_mode_enabled = false
	world.ain_service.auto_recharge = false
	world.set_consumable_auto_settings({"long_mp_enabled":true})
	for fixture: int in [MATERIAL,MANA]:
		if not await register_from_catalog(fixture): return
		var slot: int = hud.quickslot_index(SLOT)
		var key: String = "m523:item:%d" % fixture
		var entry: Dictionary = world.quickslots[slot]
		if not check(entry.get("catalog_source") == key and world._quickslot_item_count(entry) == 0, "selected absent item stays bound by exact ID"):
			return
		var baseline_save: String = FileAccess.get_sha256(world.save_path())
		var counts: Dictionary = world.inventory.duplicate()
		await tap_slot()
		check(world.inventory == counts and FileAccess.get_sha256(world.save_path()) == baseline_save, "empty bound slot cannot spend or grant an item")
		if fixture == MATERIAL:
			if not check(INV.commit(world,[{"item_class_id":MATERIAL,"amount":2,"bless_raw":1,"enchant":0}],{"kind":"qa_quickslot_material"}),"acquire original casting material"): return
			world._update_hud()
			await process_frame
			var held: int = world._quickslot_item_count(entry)
			await pull_down(SLOT)
			await tap_slot()
			check(held == 2 and world._quickslot_item_count(entry) == held and not world.quickslots[slot].get("auto",false),
				"a selected material binds, then stays intact and has no automatic use")
			continue
		if not check(world._save_game(true) == OK, "persist slot with no owned stock"): return
		world._load_game(true)
		await process_frame
		check(world.quickslots[slot].get("catalog_source") == key and world._quickslot_item_count(world.quickslots[slot]) == 0,
			"reloading an empty catalog slot preserves its identity and zero")
		if not acquire_mana(2): return
		world.mp = 1
		await tap_slot()
		check(world._quickslot_item_count(world.quickslots[slot]) == 1 and world.mp > 1, "first physical acquisition uses the same slot without re-registration")
		world.item_use_cooldowns.clear()
		world.mp = 1
		await pull_down(SLOT)
		check(world.quickslots[slot].get("auto",false),"actual downward drag arms the admitted mana item")
		await process_frame
		poll()
		check(world._quickslot_item_count(world.quickslots[slot]) == 0 and world.mp > 1 and world.quickslots[slot].get("auto",false),
			"AUTO consumes once and retains selection at zero")
		if not acquire_mana(1): return
		world.mp = 1
		world.item_use_cooldowns.clear()
		await process_frame
		poll()
		check(world._quickslot_item_count(world.quickslots[slot]) == 0 and world.mp > 1,
			"same item reacquisition falls back to its new exact physical stock automatically")
	await verify_box_modes()
	await verify_cure()
	await verify_growth_binding()
	await verify_jade()

## 드래곤의 용옥 joins the catalogue after its indexes are built (dragon_jade523).
func verify_jade() -> void:
	const JADE := preload("res://scripts/shop/dragon_jade523.gd")
	var key: String = JADE.key()
	if not check(not key.is_empty() and int(world.inventory.get(key, 0)) == 0, "the jade is known and not held"): return
	if not await register_from_catalog(JADE.ITEM): return
	var slot: int = hud.quickslot_index(SLOT)
	check(world._quickslot_item_count(world.quickslots[slot]) == 0, "it is bound at zero")
	world.mark_ownership_changed()
	world.inventory[key] = 2
	world._update_hud()
	await process_frame
	check(world._quickslot_item_count(world.quickslots[slot]) == 2, "bought later, the same slot counts it")
	if not check(world._save_game(true) == OK, "save the jade slot"): return
	world._load_game(true)
	await process_frame
	check(world.quickslots[slot].get("catalog_source") == "m523:item:%d" % JADE.ITEM and world._quickslot_item_count(world.quickslots[slot]) == 2, "and it stays after a reload")

func verify_growth_binding() -> void:
	const ID := 95954
	if not await register_from_catalog(ID, true): return
	var slot: int = hud.quickslot_index(SLOT)
	var growth: Dictionary = world.quickslots[slot]
	var key: String = "catalog-name:m523-growth-item:%d" % ID
	check(growth.get("catalog_source") == key and world._quickslot_item_count(growth) == 0,
		"native and growth catalogue entries for the same original row keep separate ownership")
	if not check(world._save_game(true) == OK, "save the exact growth reward slot at zero"): return
	world._load_game(true)
	await process_frame
	check(world.quickslots[slot].get("catalog_source") == key and world._quickslot_item_count(world.quickslots[slot]) == 0,
		"reload preserves the selected growth reward rather than its native alias")

func audit_catalogue() -> void:
	var admitted: int = 0
	var blocked: int = 0
	var excluded: int = 0
	var growth_rows: int = 0
	var identities: Dictionary = {}
	var samples: Array[Dictionary] = []
	for row: Dictionary in world.catalog_db.get("아이템", []):
		if Retired.record(row) or Retired.retired_reference(str(row.get("name", ""))) or not Dummy.reason(row).is_empty():
			excluded += 1
			continue
		var key: String = world._quickslot_catalog_key(row)
		var current: Dictionary = world._quickslot_catalog_record(key) if not key.is_empty() else {}
		if current.is_empty() or not Binding.catalog_matches(Binding.catalog_entry(key, row), current):
			blocked += 1
			if samples.size() < 8:
				samples.append({"key":key,"row_bless":row.get("source_bless_raw"),"owner_bless":current.get("source_bless_raw"),
					"row_id":row.get("source_item_class_id"),"owner_id":current.get("source_item_class_id"),
					"row_name":row.get("name"),"owner_name":current.get("name")})
		else:
			admitted += 1
			identities[key] = true
			if row.get("source") == "lineagem_patch523_growth": growth_rows += 1
	print("CATALOG_QUICKSLOT_CENSUS ", JSON.stringify({"admitted":admitted,"identities":identities.size(),"growth":growth_rows,"excluded":excluded,"blocked":blocked,"sample_keys":samples}))
	check(admitted > 10000 and blocked == 0 and growth_rows > 0, "each installed active catalogue row resolves to its own save identity")

func verify_box_modes() -> void:
	var candidates: Array[int] = [193581, 371431, 9031, 6161, 154074]
	var box_id: int = 0
	for id: int in candidates:
		var record: Dictionary = world.source_item_definition(id).get("native_record",{})
		if world._quickslot_auto_item_spec(str(record.get("name","")),record).get("kind") == "direct_box":
			box_id = id
			break
	if not check(box_id > 0, "verified original immediately opened box owner"): return
	var slot: int = hud.quickslot_index(SLOT)
	if not check(INV.commit(world,[{"item_class_id":box_id,"amount":2,"bless_raw":1,"enchant":0}],{"kind":"qa_catalog_quickslot_direct_box"}),"issue exact box for AUTO"): return
	var box: String = ref_for(box_id)
	world._on_quickslot_assignment_requested(slot,"item",box)
	await process_frame
	await pull_down(SLOT)
	if not check(await flush_worker(), "prior writer completes before polling box AUTO"): return
	if not check(world._save_game(true, {}, {}, false, true) == OK and world.background_save_pending(), "another write can be in progress with box AUTO armed"): return
	poll()
	check(quantity(box) == 2 and not world._quickslot_direct_refusals.has(box), "queued box waits for the writer without caching a refusal")
	if not check(await flush_worker(), "the same automated box becomes available when the writer finishes"): return
	poll()
	var automatic: bool = world.quickslots[slot].get("auto", false)
	var remaining: int = quantity(box)
	if not check(remaining == 1 and automatic, "downward AUTO opens one verified direct box using its ordinary save and debit"):
		print_auto_context(box, "box", remaining)
	const SELECTION_ID := 187362
	var selection: Dictionary = world.source_item_definition(SELECTION_ID).get("native_record", {})
	check(STACK.profile(selection).get("kind") == "selection", "selected fixture is a real original choice box")
	if not check(INV.commit(world, [{"item_class_id":SELECTION_ID,"amount":1,"bless_raw":1,"enchant":0}], {"kind":"qa_catalog_choice_box"}),
		"issue original selection box"): return
	var choice: String = ref_for(SELECTION_ID)
	world._on_quickslot_assignment_requested(slot, "item", choice)
	await process_frame
	await pull_down(SLOT)
	if not check(await flush_worker(), "prior writer completes before polling choice AUTO"): return
	poll()
	check(quantity(choice) == 1 and not world.quickslots[slot].get("auto",false) and not hud.reward_choice_blocks_pointer(),
		"a choice-required box is not opened or confirmed by AUTO")

func verify_cure() -> void:
	var id: int = 310
	var alternate_id: int = 248218
	var registered: Dictionary = world.source_item_definition(id).get("native_record",{})
	var alternate: Dictionary = world.source_item_definition(alternate_id).get("native_record",{})
	if not check(not registered.is_empty() and not alternate.is_empty() and registered.source_display_name == alternate.source_display_name,
		"two different active original item IDs have the same Korean cure label"): return
	if not await register_from_catalog(id): return
	var slot: int = hud.quickslot_index(SLOT)
	if not check(world._save_game(true) == OK, "save the unowned cure entry before either variant arrives"): return
	world._load_game(true)
	await process_frame
	if not check(INV.commit(world,[{"item_class_id":alternate_id,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"qa_catalog_other_exact_cure"}),
		"acquire the same-label different original ID first"): return
	var wrong_ref: String = ref_for(alternate_id)
	world.player.apply_poison(20.0, 7, 1.0)
	world._update_hud()
	await process_frame
	await tap_slot()
	await pull_down(SLOT)
	await process_frame
	poll()
	var exact_slot_empty: bool = world._quickslot_item_count(world.quickslots[slot]) == 0
	var wrong_stock_preserved: bool = quantity(wrong_ref) == 1 and world.player.is_poisoned()
	check(exact_slot_empty and wrong_stock_preserved and not world.quickslots[slot].get("auto",false),
		"same-label alternate stock cannot fill or execute the saved exact slot")
	world.player.clear_poison()
	if not check(INV.commit(world,[{"item_class_id":id,"amount":2,"bless_raw":1,"enchant":0}],{"kind":"qa_catalog_quickslot_cure"}),"acquire exact poison cure"): return
	var reference: String = ref_for(id)
	world._update_hud()
	await process_frame
	await pull_down(SLOT)
	await process_frame
	poll()
	check(world.quickslots[slot].get("auto",false) and quantity(reference) == 2, "downward cure AUTO waits without poison")
	if not check(await flush_worker(), "prior writer completes before polling cure AUTO"): return
	world.player.apply_poison(20.0,7,1.0)
	var original_save: String = FileAccess.get_sha256(world.save_path())
	var original_revision: int = world.ownership_revision
	var original_slot: Dictionary = world.quickslots[slot].duplicate(true)
	var attempted: Array[int] = []
	world.equipment_collections.test_save_writer = func(_path: String, _payload: Dictionary) -> Error:
		attempted.append(1)
		return ERR_CANT_CREATE
	poll()
	var refusal: Dictionary = world._quickslot_direct_refusals.get(reference, {})
	var refused: bool = attempted.size() == 1 and FileAccess.get_sha256(world.save_path()) == original_save \
		and quantity(reference) == 2 and quantity(wrong_ref) == 1 and world.player.is_poisoned()
	var auto_preserved: bool = world.ownership_revision == original_revision and world.quickslots[slot] == original_slot
	check(refused and auto_preserved, "transient writer rejection preserves exact quantity, disk, poison and AUTO selection")
	var deadline: int = int(refusal.get("retry_at_usec", 0))
	if deadline > Time.get_ticks_usec():
		poll()
	check(attempted.size() == 1 and deadline > 0, "automatic retry does not attempt another write during the delay")
	world.equipment_collections.test_save_writer = Callable()
	# The retry is due at a real time. A timer also counts the work of the frame
	# it starts in, so on a slow machine it ended before that.
	while Time.get_ticks_usec() <= deadline: await process_frame
	poll()
	var remaining: int = quantity(reference)
	if not check(remaining == 1 and quantity(wrong_ref) == 1 and not world.player.is_poisoned() \
			and world.quickslots[slot] == original_slot and not world._quickslot_direct_refusals.has(reference),
		"unchanged AUTO slot recovers and commits exactly one cure once the transient refusal is gone"):
		print_auto_context(reference, "cure", remaining)

func flush_worker() -> bool:
	for attempt: int in range(120):
		world._finish_background_save(false)
		if not world.background_save_pending(): return true
		await process_frame
	return false

func print_auto_context(reference: String, kind: String, remaining: int) -> void:
	var selected: Dictionary = world._parse_enhancement_target(reference)
	var record: Dictionary = world._quickslot_item_record(selected)
	var entry: Dictionary = world.quickslots[hud.quickslot_index(SLOT)]
	print("CATALOG_QUICKSLOT_AUTO ", JSON.stringify({"kind":kind,"source_id":record.get("source_item_class_id"),
		"remaining":remaining,"auto":entry.get("auto",false),"matching_reference":world._quickslot_item_reference(entry) == reference,
		"pending":world.background_save_pending(),"poisoned":world.player.is_poisoned(),"modal":hud.reward_choice_blocks_pointer(),
		"hp":world.hp,"cooldowns":world.item_use_cooldowns,"manual":world._manual_item_input_pending(),
		"action_allowed":world._patch523_item_allowed(),"refusal":world._quickslot_direct_refusals.get(reference, {})}))

func register_from_catalog(id: int, growth: bool = false) -> bool:
	var slot: int = hud.quickslot_index(SLOT)
	var original_key: String = ("m523-growth-item:%d" if growth else "m523:item:%d") % id
	var expected: String = "catalog-name:" + original_key if growth else original_key
	world.quickslots[slot] = {}
	world._publish_player_quickslot_hud()
	await process_frame
	await tap_slot()
	var picker: Control = hud.workspace.find_child("QuickslotItemSearch", true, false)
	if not check(is_instance_valid(picker) and picker.is_visible_in_tree(), "original empty HUD slot opens search"): return false
	var input: LineEdit = picker.find_child("QuickslotSearchQuery", true, false)
	input.text = original_key
	var submit: Button = picker.find_child("QuickslotSearchSubmit", true, false)
	await tap_search_control(submit)
	for row: Button in picker.find_children("QuickslotSearchResult*", "Button", true, false):
		if row.is_visible_in_tree() and str(row.get_meta("catalog_key", "")) == expected:
			await tap_search_control(row)
			break
	return check(world.quickslots[slot].get("catalog_source") == expected, "original HUD and search bind the exact item by touch")

func tap_search_control(control: Control) -> void:
	touch(center(control), true)
	await process_frame
	touch(center(control), false)
	for i: int in range(4):
		await process_frame

func tap_slot(authored: bool = true) -> void:
	var ui: Control = hud.original_quickslot_control(SLOT)
	if not check(is_instance_valid(ui) and ui.is_visible_in_tree(), "quickslot button visible"):
		return
	if authored:
		check(hud.original_quickslot_hit_at(center(ui)).get("source_native",false), "original quickslot has the input")
	var point: Vector2 = center(ui)
	touch(point, true)
	touch(point, false)
	await process_frame

func acquire_mana(amount: int) -> bool:
	var supplied: bool = INV.commit(world,[{"item_class_id":MANA,"amount":amount,"bless_raw":1,"enchant":0}],{"kind":"qa_catalog_quickslot_mana"})
	world._update_hud()
	return check(supplied,"acquire native mana potion after binding")
