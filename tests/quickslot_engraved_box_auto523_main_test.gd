extends "res://tests/quickslot_engraved_box523_main_test.gd"
## User 2026-12-07 (523.1290, Android) "각인장비상자 퀵슬롯 여전히 안됨".
## 523.1290 opened the engraved boxes from a quick slot tap, but the phone's
## quick slot AUTO (the short vertical pull on a filled slot) refused every
## plain name stack of them with 자동사용을 지원하지 않는 항목입니다, and AUTO
## slots kept in an existing save never opened anything. The phone's bag holds
## these boxes as plain name balances (old saves and drops of a name several
## original ItemClasses share); only physical "· 원본#" units were AUTO-able.
## Through the real phone controls and an actual save round trip:
##  1. existing save: plain balances and the old {"kind","id","auto":true}
##     slot are written, the game is reloaded, and the AUTO poll opens them;
##  2. new slot: bag detail -> 퀵슬롯 -> bottom slot, then the vertical pull
##     on that slot turns AUTO on (no refusal) and the AUTO poll opens it.
## Without the original pack (CI) these are TWILIGHT rows with no original
## bag rule: AUTO must stay refused there, unchanged.
## Everything this test writes under user:// is put back at the end.
const PLAIN_BOXES := ["각인 장비 상자", "각인 장비 상자(기사)", "빛나는 각인 장비 상자", "상급 각인 장비 상자(기사)", "최상급 각인 장비 상자"]
const REFUSAL := "자동사용을 지원하지 않는 항목입니다"
const OLD_SAVE_BOXES := 2
const MIGRATION = preload("res://scripts/loot/legacy_item_migration523.gd")

## The 523 box a plain name is: the registered original item of exactly that
## name, the smallest ItemClass when several share it (legacy_item_migration523,
## user decision 2026-11-13). Since the legacy catalog was deleted (3f83d4ac,
## items come from the 523 pack only) the live game makes no plain-name box:
## a drop or grant is this item, and only a pre-November save holds the plain
## balance, which its load folds into this item.
func original_box(plain: String) -> String:
	var ids: Array = MIGRATION.name_index(w).get(MIGRATION.normalize(plain), [])
	if ids.is_empty(): return ""
	return str(w._catalog_item_from_source_id("m523:item:%d" % int(ids[0])).get("name", ""))

func plain_stack(name: String, amount: int) -> void:
	# The bag shape of an existing save: a name balance, no physical unit.
	for uid: String in w.item_instances.keys():
		if str(w.item_instances[uid].get("name", "")) == name: w.item_instances.erase(uid)
	w.inventory[name] = amount
	w.mark_ownership_changed()

## The AUTO poll the game runs every 0.2s (world _process), driven directly
## because the test keeps world processing off. Stops once the box opened.
func auto_polls(name: String, before: int) -> int:
	for i: int in 30:
		w.auto_item_clock = 0.0
		w._run_auto_item_quickslots(1.0)
		await frames(3)
		if w.background_save_pending(): w._finish_background_save(true)
		if int(w.inventory.get(name, 0)) < before: break
	var left: int = int(w.inventory.get(name, 0))
	await close_windows()
	return left

## The phone gesture: a short downward pull on the filled quick slot.
func pull_down(at: Vector2) -> void:
	touch(at, true)
	await process_frame
	for step: int in range(1, 6):
		var event := InputEventScreenDrag.new()
		event.index = 0; event.position = at + Vector2(0, 8.0 * step); event.relative = Vector2(0, 8.0)
		root.push_input(event, true)
		await process_frame
	touch(at + Vector2(0, 40), false)
	await frames(4)

func old_save_phase(names: Array) -> void:
	await clear_slot()
	for name: String in PLAIN_BOXES: plain_stack(name, 3)
	for i: int in names.size():
		w.quickslots[i] = {"kind":"item", "id":names[i], "auto":true}
	w.ui_preferences.edited_quickslots[w.job_class] = true
	# A save from before the 523 item model has no migration marker.
	w.legacy_item_marker = {}
	check(w._save_game(true) == OK, "existing save written with plain box balances and AUTO slots")
	# Change the live state so only the reload can restore it.
	for name: String in PLAIN_BOXES: w.inventory.erase(name)
	for i: int in names.size(): w.quickslots[i] = {}
	w._load_game(true)
	await frames(6)
	w._clear_monsters(); w._clear_drops()
	# The load's legacy migration (legacy_item_migration523, user 2026-12-08:
	# a bare name balance that is exactly one 523 ItemClass is that item)
	# folds the plain balance into its 523 item "<name> · 원본#<id>" and
	# renames the quick slot reference with it.
	var loaded: Array = []
	for i: int in names.size():
		var name: String = names[i]
		var entry: Variant = w.quickslots[i]
		var id: String = str((entry as Dictionary).get("id", "")) if entry is Dictionary else ""
		var same_item: bool = id == name or id == original_box(name)
		var kept: bool = same_item and bool((entry as Dictionary).get("auto", false))
		check(kept, "reload keeps the old AUTO slot of %s (%s)" % [name, str(entry)])
		check(same_item and int(w.inventory.get(id, 0)) == 3 and (id == name or not w.inventory.has(name)), "reload restores the balance of %s as %s" % [name, id])
		loaded.append(id if same_item else name)
	for i: int in names.size():
		var name: String = loaded[i]
		# One AUTO slot at a time so each open is attributed to its box.
		for j: int in names.size(): if j != i and w.quickslots[j] is Dictionary and not (w.quickslots[j] as Dictionary).is_empty(): w.quickslots[j]["auto"] = false
		w.quickslots[i]["auto"] = true
		var left: int = await auto_polls(name, 3)
		evidence["old_save_" + name] = left
		check(left < 3, "old-save AUTO slot opens %s (left %d)" % [name, left])
	await clear_slot()

func pull_phase(plain_names: Array) -> void:
	for plain: String in plain_names:
		var name: String = original_box(plain)
		if not check(not name.is_empty(), "%s is a registered 523 box" % plain): continue
		# A new box arrives as the 523 item with its physical receipt.
		plain_stack(name, 0); w.inventory.erase(name)
		w._grant_playtest_catalog_variant("m523:item:%d" % MIGRATION._id_suffix(name), 3)
		w._update_hud(); hud.refresh_inventory(w.inventory)
		await frames(3)
		var ref: String = ""
		for entry: Dictionary in bag._inventory_entries():
			if str(entry.get("reference", "")).get_slice("@@@", 0) == name: ref = str(entry.reference); break
		if not check(int(w.inventory.get(name, 0)) == 3 and not ref.is_empty(), "%s: three granted units in the bag" % name): continue
		var reason: String = await via_detail(ref)
		if not check(reason.is_empty(), "%s registers from the bag detail: %s" % [name, reason]): continue
		await close_bag()
		hud.message_label.text = ""
		var quick: Control = quick_control()
		if not check(is_instance_valid(quick) and quick.is_visible_in_tree(), "%s: quick slot shown" % name): continue
		await pull_down(center(quick))
		var entry: Dictionary = w.quickslots[slot_index()]
		var message: String = str(hud.message_label.text)
		evidence["pull_" + name] = [entry.get("auto", false), message]
		if not check(bool(entry.get("auto", false)) and message != REFUSAL, "pull turns AUTO on for %s (%s)" % [name, message]): continue
		var left: int = await auto_polls(name, 3)
		evidence["pull_left_" + name] = left
		if check(left < 3, "AUTO slot opens %s (left %d)" % [name, left]): await next_box(name, left)
		await clear_slot()

## ConstantData 41143 DelayByAutoLuckyBag: one second between two AUTO boxes.
func next_box(name: String, left: int) -> void:
	check(is_equal_approx(w.auto_box_delay(), 1.0) and is_equal_approx(w._auto_box_wait, 1.0), "%s: the original second starts with the opened box" % name)
	for step: Array in [[0.2, left], [0.2, left], [0.2, left], [0.2, left], [0.3, left - 1]]:
		w.auto_item_clock = 0.0
		w._run_auto_item_quickslots(step[0])
		await frames(3)
		if w.background_save_pending(): w._finish_background_save(true)
		check(int(w.inventory.get(name, 0)) == step[1], "%s: %d left, %.1f s to wait: %d" % [name, step[1], w._auto_box_wait, int(w.inventory.get(name, 0))])
	await close_windows()

func no_pack_phase() -> void:
	# TWILIGHT rows: no original bag rule, so AUTO stays refused as before.
	await clear_slot()
	var name: String = ""
	for candidate: String in PLAIN_BOXES:
		if not w._find_catalog_item_record(candidate).is_empty(): name = candidate; break
	evidence["no_pack_row"] = name
	if name.is_empty(): return
	plain_stack(name, 3)
	w.quickslots[0] = {"kind":"item", "id":name, "auto":false}
	w._on_quickslot_edit_requested("auto_on", 0, -1)
	evidence["no_pack_auto"] = w.quickslots[0].get("auto", false)
	await clear_slot()

func run() -> void:
	snapshot_user("user://")
	root.size = Vector2i(2408, 1080)
	evidence["screen"] = [root.size.x, root.size.y, VISIBLE]
	w = load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer = -100000
	if check(QA.enter_game(w, "기사"), "actual Main map entry"):
		hud = w.hud; bag = hud.lineage_inventory_ui
		w.field_population.set_process(false); w.player.set_physics_process(false)
		w._clear_monsters(); w._clear_drops()
		w.level = 85
		w.con_stat = 100000
		await frames(20)
		native = hud.has_method("requires_original_inventory_ui") and hud.requires_original_inventory_ui() and is_instance_valid(hud.get("original_main_ui_controller"))
		evidence["original_pack"] = native
		if native:
			var old: Array = PLAIN_BOXES.slice(0, OLD_SAVE_BOXES)
			await old_save_phase(old)
			await pull_phase(PLAIN_BOXES.slice(OLD_SAVE_BOXES))
		else:
			await no_pack_phase()
		await close_bag()
		await clear_slot()
	if is_instance_valid(w): w.queue_free()
	await frames(4)
	restore_user("user://")
	print("QUICKSLOT_ENGRAVED_BOX_AUTO_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, native, "old-save and pull phases on the original quick bar")))
	quit(0 if failures.is_empty() else 1)
