extends SceneTree
## User report (523.1854): "세트 아이템 옵션도 없다". The original bag item
## detail (UI/ToolTip/ToolTip_HudType_Right.csb) has a 세트효과 page:
## ToolTip_Button/SetBuff_On opens ItemInfo/ListView_SetBuff and
## ToolTip_Button/BasicInfo (기본정보) returns. The bag detail excluded all
## three, so a set item showed no set information anywhere in the original UI.
## Actual Main with the 523 pack at 2000x897: 커츠 세트 (ItemSet 21: 커츠의
## 갑옷/투구/부츠/장갑 #527/#557/#577/#776, ItemSetBonus CompletionDegree 2
## and 4: AC 5, DamageReduction 1, Constitution 1, HPPlus 50 each) issued and
## worn through the normal equip path, one more 커츠의 갑옷 in the bag; its bag
## detail shows 세트효과, a real touch opens the set page with the ItemSet name,
## the worn count and the ItemSetBonus lines, and 기본정보 goes back.
## With the game pack's equipment523 rules (TWILIGHT_EQUIPMENT523_PACK) the
## worn set's ItemSetBonus stats are also checked on the actual stat sums.
## Without the pack nothing meaningful runs (skipped marker).
const MARK := "SET_EFFECT_TOOLTIP_RESULT"
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const INV2 = preload("res://scripts/loot/patch523_item_inventory.gd")
const NamedTree = preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const KURTZ := [527, 557, 577, 776]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SET_EFFECT_TOOLTIP_FAIL: ", label)
	return ok

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i: int in range(n): await process_frame

func _touch(point: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.position = point
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame

func _run() -> void:
	var pack: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--source523-pack="): pack = true
	if pack: await _main()
	print(MARK, " ", JSON.stringify(PRESENCE.skipped({"checks": checks, "failures": failures, "evidence": evidence}, pack and evidence.has("tooltip"), "original bag detail 세트효과 on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _main() -> void:
	root.size = Vector2i(2000, 897)
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000
	if not check(QA.enter_game(world), "actual Main map entry"):
		world.queue_free()
		return
	await _frames(30)
	var hud: Node = world.hud
	var ctl: Variant = hud.get("original_main_ui_controller")
	if not is_instance_valid(ctl) or not ctl.has_method("try_open_item_tooltip") or not ctl.has_method("inventory_is_open"):
		evidence["main"] = "original UI pack not installed: skipped"
		world.queue_free()
		await _frames(3)
		return
	var grants: Array = []
	for id: int in KURTZ: grants.append({"item_class_id": id, "amount": 1, "bless_raw": 1, "enchant": 0})
	grants.append({"item_class_id": 527, "amount": 1, "bless_raw": 1, "enchant": 0})
	var before: Dictionary = {}
	for key: String in ["def", "hpFlat", "damage_reduction", "conFlat"]: before[key] = float(world._equipped_numeric_sum(key))
	if not check(INV2.commit(world, grants, {"kind": "twilight_debug_catalog", "initial_level_origin": "twilight_debug_default_zero"}), "issue 커츠 세트 #527/#557/#577/#776 and a second #527"):
		world.queue_free()
		return
	await _frames(5)
	var worn: Dictionary = {}
	var spare: String = ""
	for id: String in world.item_instances.keys():
		var physical: Variant = world.item_instances[id]
		if not physical is Dictionary: continue
		var source: int = int(physical.get("record", {}).get("source_item_class_id", 0))
		if not source in KURTZ: continue
		if worn.has(source):
			spare = str(physical.name) + "@@@" + id
			continue
		world._equip_or_acquire_item(physical.record, false, id)
		if world._is_instance_equipped(id): worn[source] = id
	world._invalidate_equipment_static()
	world._update_hud()
	await _frames(5)
	check(worn.size() == 4 and not spare.is_empty(), "the four 커츠 pieces are worn, one 커츠의 갑옷 stays in the bag: %s" % str(worn.keys()))
	# Stats: only with the game pack's equipment523 rules installed.
	var service: Variant = world.get("equipment523")
	if service != null and not service.store.pack.is_empty():
		var gained: Dictionary = {}
		for key: String in before: gained[key] = float(world._equipped_numeric_sum(key)) - float(before[key])
		evidence["stat_gain"] = gained
		# Items: AC 7+3+3+2; set (2 and 4 reached): AC 5+5, DR 1+1, CON 1+1, HP 50+50.
		check(is_equal_approx(gained.def, 25.0) and is_equal_approx(gained.hpFlat, 100.0) and is_equal_approx(gained.damage_reduction, 2.0) and is_equal_approx(gained.conFlat, 2.0), "the worn 커츠 세트 applies its ItemSetBonus stats: %s" % str(gained))
	else:
		evidence["stat_gain"] = "equipment523 rules not installed: stat part not run"
	hud.toggle_inventory()
	await _frames(20)
	if not check(ctl.inventory_is_open(), "the original bag is open"):
		world.queue_free()
		return
	var bag: Variant = hud.lineage_inventory_ui
	check(bag.open_item_info(spare), "the bag detail opens for 커츠의 갑옷")
	await _frames(10)
	var tooltip: RefCounted = ctl.item_tooltip()
	var result: Dictionary = tooltip.last_result if tooltip != null else {}
	evidence["tooltip"] = {"member": result.get("member", ""), "set_rows": result.get("set_rows", []).map(func(r: Array) -> String: return str(r[0]))}
	if not check(tooltip != null and ctl.item_tooltip_is_open() and str(result.get("member", "")).ends_with("ToolTip_HudType_Right.csb"), "the bag detail popup is the original ToolTip_HudType_Right: %s" % str(result.get("member", ""))):
		world.queue_free()
		return
	var on: Vector2 = _button(tooltip, "ToolTip_Button/SetBuff_On/Button")
	if not check(on.is_finite(), "a set item's detail shows the original 세트효과 button (SetBuff_On)"):
		world.queue_free()
		return
	await _touch(on)
	await _frames(10)
	tooltip = ctl.item_tooltip()
	result = tooltip.last_result
	var texts: Array = _texts(tooltip, "ListView_SetBuff/Panel_set/Text_Desc")
	evidence["set_page"] = texts
	check(ctl.item_tooltip_is_open() and result.get("set_view", false), "a touch on 세트효과 opens the set page")
	check(_shown(tooltip, "ItemInfo/ListView_SetBuff") and not _shown(tooltip, "ItemInfo/ListView_BasicInfo"), "the set page shows ListView_SetBuff instead of ListView_BasicInfo")
	check(texts.size() == 9 and str(texts[0]).begins_with("커츠 세트") and str(texts[0]).contains("4/4"), "the set page names 커츠 세트 with 4 of 4 worn: %s" % str(texts))
	var hidden: Array = _hidden_rows(tooltip, "ListView_SetBuff/Panel_set/Text_Desc")
	check(hidden.is_empty(), "every set line is drawn, not only the set name: hidden rows %s" % str(hidden))
	var lines: String = "\n".join(texts)
	for wanted: String in ["2세트: 물리 방어력(AC) -5", "4세트: 물리 방어력(AC) -5", "2세트: 대미지 리덕션 +1", "4세트: CON +1", "4세트: Max HP +50"]:
		check(lines.contains(wanted), "the set page lists the ItemSetBonus line %s: %s" % [wanted, str(texts)])
	var basic: Vector2 = _button(tooltip, "ToolTip_Button/BasicInfo/Button")
	if check(basic.is_finite(), "the set page shows the original 기본정보 button"):
		await _touch(basic)
		await _frames(10)
		tooltip = ctl.item_tooltip()
		check(ctl.item_tooltip_is_open() and not tooltip.last_result.get("set_view", true) and _shown(tooltip, "ItemInfo/ListView_BasicInfo"), "기본정보 returns to the basic information")
	# An item in no set keeps the detail without the set page.
	ctl.close_item_tooltip()
	world.queue_free()
	await _frames(3)

func _button(tooltip: RefCounted, suffix: String) -> Vector2:
	var located: Dictionary = NamedTree.locate(tooltip._scene, tooltip._out, suffix)
	if not located.get("ok", false): return Vector2.INF
	var node: Variant = located.player.source_nodes.get(located.offset)
	if not is_instance_valid(node) or not (node as CanvasItem).is_visible_in_tree(): return Vector2.INF
	var button: Variant = node.get_meta("source_button") if node.has_meta("source_button") else null
	var area: Variant = button.get("_input_area") if is_instance_valid(button) else null
	if not area is Control: return Vector2.INF
	return (area as Control).get_global_transform_with_canvas() * ((area as Control).size * 0.5)

func _shown(tooltip: RefCounted, suffix: String) -> bool:
	var located: Dictionary = NamedTree.locate(tooltip._scene, tooltip._out, suffix)
	if not located.get("ok", false): return false
	var node: Variant = located.player.source_nodes.get(located.offset)
	return node is CanvasItem and is_instance_valid(node) and (node as CanvasItem).is_visible_in_tree()

func _texts(tooltip: RefCounted, suffix: String) -> Array:
	var out: Array = []
	for part: Variant in tooltip._row_parts:
		var located: Dictionary = NamedTree.locate(part[0], part[1], suffix)
		if not located.get("ok", false): continue
		var owner: Node = located.player.source_nodes.get(located.offset)
		var label: Variant = owner.get_meta("source_text") if is_instance_valid(owner) and owner.has_meta("source_text") else null
		if label is Node and (label as Node).get("source_lines") != null: out.append("\n".join(label.source_lines))
	return out

## Indexes of the rows whose own label is not visible on screen.
func _hidden_rows(tooltip: RefCounted, suffix: String) -> Array:
	var out: Array = []
	for index: int in tooltip._row_parts.size():
		var part: Array = tooltip._row_parts[index]
		var located: Dictionary = NamedTree.locate(part[0], part[1], suffix)
		var owner: Variant = located.player.source_nodes.get(located.offset) if located.get("ok", false) else null
		if not owner is CanvasItem or not (owner as CanvasItem).is_visible_in_tree(): out.append(index)
	return out
