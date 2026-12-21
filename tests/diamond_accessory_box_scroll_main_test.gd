extends SceneTree
## User decision 2026-12-20 (relayed by the coordinator): the diamond
## (currency 4) Equipment-tab accessory selection boxes give 빛나는 장비 강화
## 주문서 #320802 ×8 with the accessory, as the original does. Original 523
## pack, actual Main. For each box (인장 선택 상자 #195264, 스냅퍼 반지 선택
## 상자 #313544, 빛나는 팔찌 선택 상자 #264431, 룸티스 귀걸이 선택 상자
## #346903) and every option it offers: use the box through the bag's use path (world
## _on_inventory_item_activated_core),
## choose the option in the box's 선택 보상 owner, then use the inner box (e.g.
## 수호의 인장 상자 #30701, 스냅퍼의 용사 반지 상자 #2471, 룸티스의 푸른빛
## 귀걸이 상자 #2361). Its original fixed rows are the accessory ×1 and #320802
## ×8; both must land in the bag, #320802 as its original 523 stack, and
## the granted scrolls survive a save and reload.
## Without the pack: SKIPPED (not a pass for the phone scene).
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const CASH = preload("res://scripts/shop/source523_cash_packages.gd")
const REMOVED = preload("res://scripts/shop/cash_box_removed523.gd")
const SCROLL_ID: int = 320802
const SCROLL_AMOUNT: int = 8
const BOXES: Array[int] = [195264, 313544, 264431, 346903]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var w: Node

func _initialize() -> void: _run.call_deferred()

func ck(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("DIAMOND_ACCESSORY_SCROLL_FAIL ", label)
	return ok

func finish(skipped: bool = false) -> void:
	var result: Dictionary = {"checks":checks, "failures":failures.slice(0, 40), "evidence":evidence}
	if skipped:
		result["skipped"] = true
		result["skip_reason"] = "needs the original 523 pack (--source523-pack=<root>)"
	print("DIAMOND_ACCESSORY_SCROLL_RESULT ", JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)

func frames(n: int = 4) -> void:
	for i: int in n: await process_frame

## The bag amount of an original item's own 523 record (as the box gives it).
func amount(item_id: int) -> int:
	var given: Dictionary = CASH.resolve(w, item_id)
	return int(w.inventory.get(str(given.get("name", "")), 0)) if not given.is_empty() else 0

func _run() -> void:
	ck(not REMOVED.item(SCROLL_ID), "#320802 is not on the 2026-12-08 box removal list")
	if SOURCE.not_installed():
		print("DIAMOND_ACCESSORY_SCROLL SKIPPED: run with --source523-pack=<root>")
		finish(true)
		return
	w = load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer = -100000
	if not ck(QA.enter_game(w), "actual Main entry (new game)"):
		finish(); return
	w.field_population.set_process(false); w.player.set_physics_process(false); w.player.auto_enabled = false
	w._clear_monsters()
	w.level = 90
	var scroll: Dictionary = CASH.resolve(w, SCROLL_ID)
	evidence["scroll"] = {"kind":scroll.get("kind"), "name":scroll.get("name"), "sourceId":scroll.get("record", {}).get("sourceId")}
	ck(scroll.get("kind") == "native" and bool(scroll.get("record", {}).get("source_m_native_item", false)), "the box row #320802 resolves to its original 523 stack: " + str(evidence.scroll))
	for box: int in BOXES:
		var spec: Dictionary = CASH.definition(box)
		if not ck(spec.get("kind") == "select" and spec.get("removed_entries", []).is_empty(), "box %d is a selection box with no removed row" % box): continue
		var box_record: Dictionary = CASH.resolve(w, box)
		var box_name: String = str(box_record.get("name", ""))
		var options: Array = CASH.options(spec, CASH.current_class(w))
		if not ck(box_record.get("kind") == "box" and not options.is_empty(), "box %d is held as a box with options" % box): continue
		var opened: Array = []
		for option: Dictionary in options:
			var inner: int = int(option.item_class_id)
			var inner_spec: Dictionary = CASH.definition(inner)
			# The inner box's original fixed rows: the accessory ×1 and #320802 ×8.
			var accessory: int = 0
			var scroll_rows: int = 0
			for entry: Dictionary in inner_spec.get("entries", []):
				if int(entry.item_class_id) == SCROLL_ID: scroll_rows += int(entry.amount)
				else: accessory = int(entry.item_class_id)
			var row: Dictionary = {"inner":inner, "label":CASH.label(inner), "accessory_label":CASH.label(accessory), "inner_kind":inner_spec.get("kind"), "accessory":accessory, "scroll_rows":scroll_rows, "removed":inner_spec.get("removed_entries", []).map(func(e: Dictionary) -> int: return int(e.item_class_id))}
			opened.append(row)
			if not ck(inner_spec.get("entries", []).size() == 2 and accessory > 0 and scroll_rows == SCROLL_AMOUNT, "inner box %d of %d gives the accessory and #320802 ×8: %s" % [inner, box, str(row)]): continue
			w.inventory[box_name] = 1
			var held_scroll: int = amount(SCROLL_ID)
			var held_accessory: int = amount(accessory)
			var inner_name: String = str(CASH.resolve(w, inner).get("name", ""))
			var held_inner: int = int(w.inventory.get(inner_name, 0))
			# The bag's own use path (a tap on the held box).
			w._on_inventory_item_activated_core(box_name)
			await frames()
			var owner: Node = w.get_node_or_null("Source523CashSelect")
			if not ck(owner != null and owner.has_method("claim_entity"), "box %d opens its 선택 보상 owner" % box): continue
			ck(owner.claim_entity(int(option.entity_id)), "choosing inner box %d in box %d" % [inner, box])
			await frames()
			row["select_message"] = str(w.hud.message_label.text)
			if not ck(int(w.inventory.get(box_name, 0)) == 0 and int(w.inventory.get(inner_name, 0)) == held_inner + 1, "box %d gives one inner box %d: %s" % [box, inner, str(row)]): continue
			w._on_inventory_item_activated_core(inner_name)
			await frames()
			row["inner_message"] = str(w.hud.message_label.text)
			row["scroll_delta"] = amount(SCROLL_ID) - held_scroll
			row["accessory_delta"] = amount(accessory) - held_accessory
			ck(int(w.inventory.get(inner_name, 0)) == held_inner, "inner box %d is used" % inner)
			ck(row.scroll_delta == SCROLL_AMOUNT and row.accessory_delta == 1, "inner box %d lands the accessory ×1 and #320802 ×8 in the bag: %s" % [inner, str(row)])
			ck(not w.inventory.has("cash523:%d" % SCROLL_ID), "no bare cash523 key")
		evidence[str(box)] = {"name":box_name, "options":opened}
	# The granted scrolls are saved and reloaded as the same original stack.
	var granted: int = amount(SCROLL_ID)
	evidence["scroll_before_reload"] = granted
	ck(w._save_game(true) == OK, "a save with the granted scrolls commits")
	w._load_game(true)
	w.field_population.set_process(false); w.player.set_physics_process(false)
	evidence["scroll_after_reload"] = amount(SCROLL_ID)
	ck(granted > 0 and amount(SCROLL_ID) == granted, "the granted #320802 stack survives a reload: %d" % granted)
	w.queue_free()
	await process_frame
	finish()
