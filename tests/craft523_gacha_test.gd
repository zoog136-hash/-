extends SceneTree
## 비법서 제작 (original GachaCraft, TWILIGHT 근사 — scripts/crafting/patch523_gacha_craft.gd).
## Synthetic: the pure draw (group → item → bound) over a fixed table, the
## distribution over many rolls, amount/enchant/bless carried to the grant spec.
## With the original definition ZIP: every original weight set sums to
## 10,000,000, every usable book has a draw table for every class, the
## distribution of many draws matches the original group weights, and the
## real Main quotes, executes (book + material + 아데나 consumed, the drawn
## item granted with its ItemAmount/ItemEnchant/bless), saves and reloads.
const RETIRED = preload("res://scripts/loot/retired_enhancement_items523.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const GACHA = preload("res://scripts/crafting/patch523_gacha_craft.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("CRAFT523_GACHA_FAIL: ",label)
	return condition

func _initialize() -> void: call_deferred("run")

func synthetic() -> void:
	var rows: Array = [
		{"ID":1,"ItemClassID":11,"ItemAmount":1,"ItemEnchant":0,"ItemBlessCodeID":1,"Probability":7,"BoundItemProbability":0},
		{"ID":2,"ItemClassID":12,"ItemAmount":300,"ItemEnchant":0,"ItemBlessCodeID":2,"Probability":3,"BoundItemProbability":0},
		{"ID":3,"ItemClassID":13,"ItemAmount":1,"ItemEnchant":5,"ItemBlessCodeID":0,"Probability":1,"BoundItemProbability":0}]
	var drawn: Dictionary = {"ok":true,"entries":[{"group_id":1,"row":rows[0],"weight":700},{"group_id":1,"row":rows[1],"weight":200},{"group_id":2,"row":rows[2],"weight":100}],"total":1000}
	check(GACHA.pick(drawn,0,0).item_class_id == 11 and GACHA.pick(drawn,699,0).item_class_id == 11, "roll below the first weight picks the first row")
	var second: Dictionary = GACHA.pick(drawn,700,0)
	check(second.item_class_id == 12 and second.amount == 300 and second.bless_raw == 2, "ItemAmount / bless carried to the grant")
	var third: Dictionary = GACHA.pick(drawn,999,0)
	check(third.item_class_id == 13 and third.enchant == 5 and third.bless_raw == 1, "ItemEnchant carried; bless 0 given as normal (근사)")
	var counts: Dictionary = {}
	var rng := RandomNumberGenerator.new(); rng.seed = 523
	for i: int in 100000:
		var id: int = int(GACHA.pick(drawn,rng.randi_range(0,999),0).item_class_id)
		counts[id] = int(counts.get(id,0))+1
	check(absf(float(counts[11])/100000.0-0.7) < 0.01 and absf(float(counts[12])/100000.0-0.2) < 0.01 and absf(float(counts[13])/100000.0-0.1) < 0.01, "synthetic distribution follows the weights "+str(counts))

func original_tables() -> void:
	var callers: Array = GACHA.callers()
	evidence["callers"] = callers.size()
	check(callers == [754, 98094, 122804, 138263, 142922, 145734, 155812, 160443],
		"exactly the eight original books with retained requirements are offered")
	# Admitted before label retirement. Both sides use exact ItemClass IDs.
	var removed: Dictionary = {137734:137714,155213:26,207454:3732,225028:3732,241892:3732}
	for id: int in removed:
		check((RETIRED.item(id) or RETIRED.item(removed[id])) and GACHA.spec(id).is_empty(),
			"a retired book or its mandatory material disables only its own original formula")
	var classes: Array = [1,2,3,4,5,7,8,34,52,81,94,111,142]
	var problems: Array = []; var fallback: Dictionary = {}
	for id: int in callers:
		var item: Dictionary = GACHA.spec(id)
		var total: int = 0
		for group: Dictionary in SOURCE.related("GachaCraftGroupProbability","GachaCraftID",int(item.gacha_id)): total += int(group.GroupSelectProbability)
		if total != GACHA.SCALE: problems.append("%d group sum %d" % [id,total])
		for class_id: int in classes:
			var drawn: Dictionary = GACHA.table(int(item.gacha_id),class_id)
			if not drawn.get("ok",false): problems.append("%d class %d: %s" % [id,class_id,str(drawn.get("reason",""))]); continue
			if drawn.notes.get("class_fallback",false): fallback[str(id)] = int(fallback.get(str(id),0))+1
	evidence["class_fallback"] = fallback
	check(problems.is_empty(), "every book has a full original draw table for every class: "+str(problems.slice(0,5)))
	# Distribution of many draws of the first book (knight) vs original group weights.
	var first: Dictionary = GACHA.spec(int(callers[0]))
	var drawn: Dictionary = GACHA.table(int(first.gacha_id),1)
	# Expected: the original group weights over the groups that keep a
	# drawable row for this class (a group of only test rows is left out, 근사).
	var expected: Dictionary = {}; var kept_total: float = 0.0
	for entry: Dictionary in drawn.entries:
		if not expected.has(int(entry.group_id)): expected[int(entry.group_id)] = float(entry.group_weight); kept_total += float(entry.group_weight)
	for group: int in expected: expected[group] = expected[group]/kept_total
	evidence["groups_without_drawable_rows"] = SOURCE.related("GachaCraftGroupProbability","GachaCraftID",int(first.gacha_id)).size()-expected.size()
	var seen: Dictionary = {}
	var rng := RandomNumberGenerator.new(); rng.seed = 20261116
	var draws: int = 200000
	for i: int in draws:
		var roll: int = (((rng.randi() & 0x3FFFFFFF) << 32) | rng.randi()) % int(drawn.total)
		var picked: Dictionary = GACHA.pick(drawn,roll,rng.randi_range(0,GACHA.SCALE-1))
		seen[int(picked.group_id)] = int(seen.get(int(picked.group_id),0))+1
	var report: Dictionary = {}; var ok: bool = true
	for group: int in expected:
		var observed: float = float(seen.get(group,0))/float(draws)
		var sigma: float = sqrt(maxf(expected[group]*(1.0-expected[group])/float(draws),1e-12))
		report[str(group)] = [expected[group],observed]
		if absf(observed-expected[group]) > 5.0*sigma + 0.0005: ok = false
	evidence["distribution"] = {"book":int(callers[0]),"draws":draws,"groups":report}
	check(ok, "group distribution over %d draws matches the original weights %s" % [draws,str(report)])

func owned_total(world: Node, id: int) -> int:
	return int(GACHA.stacks_of(world,id).total)

func actual_main(archive: String = "") -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	for frame: int in 10: await process_frame
	if not archive.is_empty():
		OS.set_environment("TWILIGHT_PATCH523_CONTENT",archive)
		SOURCE.reset()
		world.skill_awakening = world.SKILL_AWAKENING.new()
		world.skill_awakening.configure(world)
		original_tables()
		var ids := {}
		for caller: int in GACHA.callers():
			var rule := GACHA.spec(caller)
			ids[caller] = true
			ids[int(rule.material_id)] = true
			for outcome: Dictionary in GACHA.table(int(rule.gacha_id),GACHA.class_of(world)).entries:
				var output := int(outcome.row.ItemClassID)
				ids[output] = true
				for bound: Dictionary in SOURCE.related("GachaCraftBoundItem","ItemClassID",output):
					ids[int(bound.BoundItemClassID)] = true
		for id: int in ids:
			var item: Dictionary = world.source_item_definition(id).get("native_record",{})
			if not item.is_empty(): world.catalog_db["아이템"].append(item)
		world._index_catalog_item_sources()
	# A book whose material is a physical stack and one paid in 아데나.
	var samples: Array = []
	for id: int in GACHA.callers():
		var item: Dictionary = GACHA.spec(id)
		if (int(item.material_id) == 26 and samples.filter(func(s: int) -> bool: return int(GACHA.spec(s).material_id) == 26).is_empty()) or (int(item.material_id) != 26 and SUPPLY.coin_wallet(int(item.material_id)).is_empty() and samples.filter(func(s: int) -> bool: return int(GACHA.spec(s).material_id) != 26).is_empty()):
			samples.append(id)
	evidence["main_samples"] = samples
	check(samples.size() == 2, "a stack-material book and an 아데나-material book exist")
	var runs: Array = []
	for id: int in samples:
		var item: Dictionary = GACHA.spec(id)
		var grants: Array = [{"item_class_id":id,"amount":6,"bless_raw":1,"enchant":0}]
		if int(item.material_id) != 26: grants.append({"item_class_id":int(item.material_id),"amount":int(item.material_amount)*6,"bless_raw":1,"enchant":0})
		var given: bool = SUPPLY.commit(world,grants,{"kind":"test_craft523_gacha"})
		if not check(given, "book %d and its material granted through the shared supplier" % id): continue
		world.gold = 100000000
		var quote: Dictionary = world.patch523_gacha_craft_quote(id)
		check(quote.get("ok",false), "quote %d: %s" % [id,str(quote.get("reason",""))])
		var owned: Array = world.patch523_gacha_craft_owned()
		check(owned.any(func(e: Dictionary) -> bool: return int(e.item_class_id) == id), "owned book listed for the window")
		var books_before: int = owned_total(world,id)
		var material_before: int = owned_total(world,int(item.material_id))
		var gold_before: int = int(world.gold)
		var results: Array = []
		for attempt: int in 5:
			var result: Dictionary = world.patch523_gacha_craft_execute(id)
			if not check(result.get("ok",false), "execute %d #%d: %s" % [id,attempt,str(result.get("reason",""))]): break
			results.append(result.output)
		check(owned_total(world,id) == books_before-results.size(), "one book consumed per craft")
		if int(item.material_id) != 26: check(owned_total(world,int(item.material_id)) == material_before-int(item.material_amount)*results.size(), "material consumed per craft")
		var per: int = int(item.cost) + (int(item.material_amount) if int(item.material_id) == 26 else 0)
		check(int(world.gold) == gold_before-per*results.size(), "아데나 consumed per craft (%d each)" % per)
		# The drawn items are owned (stack or physical) with their amount.
		for output: Dictionary in results:
			var found: int = owned_total(world,int(output.item_class_id))
			var physical: int = 0
			for entry: Variant in world.item_instances.values():
				if entry is Dictionary and entry.get("record",{}).get("source_item_class_id") == int(output.item_class_id) and not entry.has(STACK.RECEIPT): physical += 1
			var wallet: String = SUPPLY.coin_wallet(int(output.item_class_id))
			check(found >= int(output.amount) or physical >= int(output.amount) or (not wallet.is_empty() and int(world.inventory.get(wallet,0)) >= int(output.amount)) or int(output.item_class_id) == 26, "drawn %s ×%d is owned" % [str(output.name),int(output.amount)])
		# Save and reload keep the result.
		world._save_game(true)
		var inventory_before: Dictionary = {"__gold":int(world.gold)}; var instances_before: int = world.item_instances.size()
		world.inventory = {}; world.item_instances = {}
		world._load_game(true)
		check(int(world.gold) == int(inventory_before.get("__gold",world.gold)) and world.item_instances.size() == instances_before and owned_total(world,id) == books_before-results.size(), "%d: reload keeps book count and drawn items" % id)
		runs.append({"book":id,"name":item.name,"crafted":results.map(func(o: Dictionary) -> String: return "%s ×%d%s" % [o.name,int(o.amount)," 귀속" if o.bound else ""])})
	# Forced draw: an entry with ItemAmount > 1 gives that amount.
	var big: Dictionary = {}
	for id: int in GACHA.callers():
		var drawn: Dictionary = GACHA.table(int(GACHA.spec(id).gacha_id),GACHA.class_of(world))
		var threshold: int = 0
		for entry: Dictionary in drawn.entries:
			if int(entry.row.ItemAmount) > 1 and big.is_empty(): big = {"book":id,"roll":threshold,"amount":int(entry.row.ItemAmount),"item":int(entry.row.ItemClassID)}
			threshold += int(entry.weight)
	if check(not big.is_empty(), "an original row with ItemAmount > 1"):
		var granted: bool = SUPPLY.commit(world,[{"item_class_id":int(big.book),"amount":1,"bless_raw":1,"enchant":0}] + ([] if int(GACHA.spec(int(big.book)).material_id) == 26 else [{"item_class_id":int(GACHA.spec(int(big.book)).material_id),"amount":int(GACHA.spec(int(big.book)).material_amount),"bless_raw":1,"enchant":0}]),{"kind":"test_craft523_gacha"})
		check(granted, "forced-draw book and material granted")
		world.gold = 100000000
		var forced: Dictionary = GACHA.execute(world,int(big.book),int(big.roll),GACHA.SCALE-1)
		check(forced.get("ok",false) and int(forced.output.amount) == int(big.amount) and int(forced.output.item_class_id) == int(big.item), "forced draw grants ItemAmount %d: %s" % [int(big.amount),str(forced.get("reason",forced.get("output","")))])
		evidence["forced_amount"] = forced.get("output",{})
	evidence["main_runs"] = runs
	await bag_books(world)
	world.queue_free()
	await process_frame

func bag_books(world: Node) -> void:
	var callers := GACHA.callers()
	# The same eight books original_tables() pins: the 13 of the older count
	# included five books removed by the 523 item removal (사용자 결정
	# 2026-12-08, docs/ITEMS523_REMOVAL.md · #1463), checked there one by one.
	check(callers == [754, 98094, 122804, 138263, 142922, 145734, 155812, 160443] and not callers.has(241972) and not callers.has(125883),"test-labelled book and a book requiring a test-only material stay excluded: "+str(callers))
	var grants := []
	for id: int in callers:
		grants.append({"item_class_id":id,"amount":1,"bless_raw":1,"enchant":0})
	for grant: Dictionary in grants:
		var received := SUPPLY.commit(world,[grant],{"kind":"qa_gacha_bag"})
		check(received,"grant book #"+str(grant.item_class_id)+": "+str(world.hud.message_label.text))
	# The original route: using a ScrollGachaCraft 비법서 from the bag opens the
	# original 비법서 제작 window (UI/ComposeScene.csb, Compose_Popup_HelpBox
	# "희귀 제작 비법서 … 와 신비한 구슬을 소모하여 …") on that bag stack. A UI
	# pack built before the window was connected lacks its members: the use is
	# refused with the book kept (no TWILIGHT panel), and the rest is partial.
	var ctl: Variant = world.hud.get("original_main_ui_controller")
	var original_ui: bool = world.hud.requires_original_inventory_ui()
	var window_ready: bool = original_ui and is_instance_valid(ctl) and ctl.feature_window_available("gacha_craft")
	evidence["gacha_window"] = "original" if window_ready else ("members_missing" if original_ui else "no_original_ui")
	for id: int in callers:
		var books := GACHA.stacks_of(world,id)
		if not check(not books.stacks.is_empty(),"owned book #"+str(id)): continue
		var chosen: Dictionary = books.stacks.back()
		var uid: String = chosen.uid
		var remaining := int(chosen.owned.remaining)
		var gold_before: int = world.gold
		world.hud.inventory_item_activated.emit(str(chosen.owned.record.name)+"@@@"+uid)
		await process_frame
		if window_ready:
			var window: RefCounted = ctl.feature_window("gacha_craft")
			if not check(window != null and window.is_open(),"bag opens book #"+str(id)): continue
			check(int(window.book_id) == id and str(window.book_uid) == uid,"the original window pins this receipt #"+str(id))
			check(int(STACK.proof(world,uid).remaining) == remaining and world.gold == gold_before,"opening spends nothing")
			window.close()
		elif not original_ui:
			var panel: Control = world.hud.workspace.find_child("Patch523GachaCraft",true,false)
			if not check(is_instance_valid(panel) and panel.is_visible_in_tree(),"bag opens book #"+str(id)): continue
			var screen: Control = panel.get_parent()
			check(screen.gacha_ids == [id] and screen.bag_book_uid == uid and screen.gacha_books.disabled,"confirmed screen pins this receipt #"+str(id))
			check(int(STACK.proof(world,uid).remaining) == remaining and world.gold == gold_before,"opening spends nothing")
			world.hud._close_workspace()
		else:
			check(world.hud.workspace.find_child("Patch523GachaCraft",true,false) == null and int(STACK.proof(world,uid).remaining) == remaining and world.gold == gold_before,
				"without the window members the use is refused and keeps book #%d" % id)
		await process_frame
	evidence["bag_opened"] = callers.size()
	var id: int = 754
	var spec := GACHA.spec(id)
	var cap := int(SOURCE.row("ItemClass",id).MaxStackAmount)
	# Leave two receipts with the same name. A stale or locked selection must never spend the other.
	var supply := [{"item_class_id":id,"amount":cap,"bless_raw":1,"enchant":0},{"item_class_id":int(spec.material_id),"amount":int(spec.material_amount)*3,"bless_raw":1,"enchant":0}]
	if not check(SUPPLY.commit(world,supply,{"kind":"qa_gacha_second_book"}),"second book and enough material"): return
	var found := GACHA.stacks_of(world,id)
	if not check(found.stacks.size() >= 2,"at least two same-name receipts"): return
	var uid: String = found.stacks.back().uid
	var other: String = found.stacks.front().uid
	var other_count := int(STACK.proof(world,other).remaining)
	var chosen: Dictionary = STACK.proof(world,uid)
	var label: String = chosen.record.name
	world.gold = 100000000
	var before: int = world.gold
	world.hud.inventory_item_activated.emit(label+"@@@"+uid)
	await process_frame
	if window_ready:
		await original_window_craft(world,ctl,id,uid,other,other_count,chosen,label,before)
	elif not original_ui:
		var panel: Control = world.hud.workspace.find_child("Patch523GachaCraft",true,false)
		if not check(is_instance_valid(panel),"chosen original inventory input opens live book confirmation"): return
		var screen: Control = panel.get_parent()
		screen.gacha_action.pressed.emit()
		var dialog: Control = world.hud.get_node_or_null("Root/TwilightConfirmation")
		if not check(is_instance_valid(dialog),"craft press opens a quote"): return
		world._set_item_locked(label+"@@@"+uid,true)
		dialog.confirm_button.pressed.emit()
		check(world.gold == before and int(STACK.proof(world,uid).remaining) == int(chosen.remaining) and int(STACK.proof(world,other).remaining) == other_count,"lock between quote and confirmation preserves both receipts")
		world._set_item_locked(label+"@@@"+uid,false)
		await process_frame
		screen._refresh_gacha()
		screen.gacha_action.pressed.emit()
		dialog = world.hud.get_node_or_null("Root/TwilightConfirmation")
		if not check(is_instance_valid(dialog),"renewed quote after unlock"): return
		dialog.confirm_button.pressed.emit()
		check(int(STACK.proof(world,uid).get("remaining",0)) == int(chosen.remaining)-1 and int(STACK.proof(world,other).remaining) == other_count and world.gold == before-int(spec.cost),"live confirmation spends the selected UID, material and original price")
	else:
		return
	var after: int = world.gold
	check(not world.patch523_gacha_craft_execute(id,uid,int(chosen.remaining)).ok and world.gold == after,"stale confirmation cannot spend a second time")
	world._load_game(true)
	check(world.gold == after and int(STACK.proof(world,other).remaining) == other_count,"exact debit survives reload")

## The original window's own buttons on the chosen receipt: register the
## material (the five cells and their GroupSelectProbability), 변경 for
## ChangeCost, a lock refused at 제 작, then 제 작 and the result screen.
func original_window_craft(world: Node, ctl: Variant, id: int, uid: String, other: String, other_count: int, chosen: Dictionary, label: String, before: int) -> void:
	var spec := GACHA.spec(id)
	var window: RefCounted = ctl.feature_window("gacha_craft")
	if not check(window != null and window.is_open() and str(window.book_uid) == uid,"chosen original inventory input opens live book confirmation"): return
	check(not window.registered and window.listed.is_empty(),"the list waits for the material (help 3.)")
	check(int(window.pictures) == 2 and window._material_owned() > 0,"the 재료 list shows the material: %d pictures" % int(window.pictures))
	window._register_material()
	# Five original groups (every GachaCraft has five); a group whose rows are
	# all TestItem / dummy for this class (#754 group 41: five [럭키백] TestItem
	# rows per class) has nothing drawable offline (table(), TWILIGHT 근사) and
	# its cell stays empty.
	var groups: Array = SOURCE.related("GachaCraftGroupProbability","GachaCraftID",int(spec.gacha_id))
	var drawn: Dictionary = GACHA.table(int(spec.gacha_id),GACHA.class_of(world))
	var drawable: Array = []
	for entry: Dictionary in drawn.get("entries",[]):
		if not drawable.has(int(entry.group_id)): drawable.append(int(entry.group_id))
	var shown_percent: Array = []
	var expected_percent: Array = []
	# The draw is over the listed groups alone, so their shares fill 100%.
	var draw_total: int = GACHA.candidate_roll_total(window.listed)
	var percent_sum: float = 0.0
	for index: int in window.listed.size(): shown_percent.append(GACHA.group_percent_text(int(window.listed[index].group_weight),draw_total))
	for group: Dictionary in groups:
		if drawable.has(int(group.GachaCraftGroupID)): expected_percent.append(GACHA.group_percent_text(int(group.GroupSelectProbability),draw_total))
	evidence["cells"] = window.listed.map(func(c: Dictionary) -> String: return "%s %s" % [c.name, GACHA.group_percent_text(int(c.group_weight),draw_total)])
	for text: String in shown_percent: percent_sum += text.to_float()
	check(absf(percent_sum-100.0) < 0.001,"the shown shares are those of the draw and add up to 100%: "+str(percent_sum))
	evidence["groups_without_drawable_rows_in_window"] = groups.size() - drawable.size()
	check(window.registered and groups.size() == 5 and not drawable.is_empty() and window.listed.size() == drawable.size() and shown_percent == expected_percent,"one cell per original group with a drawable row, with its share of the draw: "+str(shown_percent))
	var cell: Dictionary = _locate_text(window,"Compose_Slot_0/Label_Probability")
	check(str(cell.get("text","")) == str(shown_percent[0]) if not shown_percent.is_empty() else false,"Compose_Slot_0 Label_Probability shows it: "+str(cell))
	var help: Dictionary = window._toggle_help()
	check(help.get("help",false) and window.help_is_open(),"? opens the window's own help (Compose_Popup_HelpBox)")
	check(window._help_box._scene.global_position == window._parent.get_ref().to_global(Vector2(600.0,-337.5)) if window.help_is_open() and window._parent.get_ref() is Node2D else window.help_is_open(),"the help stands on the design centre")
	window._toggle_help()
	check(not window.help_is_open(),"a second ? closes the help")
	var gold_change: int = world.gold
	var first: Array = window.listed.duplicate(true)
	window._change()
	check(world.gold == gold_change-int(spec.change_cost) and window.listed.size() == first.size() and int(spec.change_cost) == int(SOURCE.row("GachaCraft",int(spec.gacha_id)).ChangeCost),"변경 pays GachaCraft.ChangeCost %d and redraws the list" % int(spec.change_cost))
	evidence["changed"] = first != window.listed
	before = world.gold
	world._set_item_locked(label+"@@@"+uid,true)
	window._produce()
	check(world.gold == before and int(STACK.proof(world,uid).remaining) == int(chosen.remaining) and int(STACK.proof(world,other).remaining) == other_count,"lock between quote and confirmation preserves both receipts")
	world._set_item_locked(label+"@@@"+uid,false)
	await process_frame
	var shown: Array = window.listed.duplicate(true)
	var done: Dictionary = window._produce()
	check(done.get("ok",false),"renewed quote after unlock: "+str(done.get("reason","")))
	check(int(STACK.proof(world,uid).get("remaining",0)) == int(chosen.remaining)-1 and int(STACK.proof(world,other).remaining) == other_count and world.gold == before-int(spec.cost),"live confirmation spends the selected UID, material and original price")
	if done.get("ok",false):
		check(int(done.slot) >= 0 and int(done.slot) < shown.size() and int(done.output.row_id) == int(shown[int(done.slot)].row_id),"the crafted item is the picked listed cell")
		var result: RefCounted = window.result_window
		check(result != null and result.is_open(),"the original result screen (Compose_Fullscreen) opens: "+str(window.result_problem))
		if result != null and result.is_open():
			var label_item: Dictionary = _locate_text(result,"Panel_Success/Label_Item")
			check(str(label_item.get("text","")).contains(str(done.output.name)),"Label_Item names the crafted item: "+str(label_item))
			evidence["result_pictures"] = int(result.pictures)
			evidence["result_glass"] = result.glass
			result._close_requested()
	window.close()

## The bound text of an open original window node (sprite_scene binding).
func _locate_text(window: RefCounted, suffix: String) -> Dictionary:
	var located: Dictionary = window._locate(window._scene,window._out,suffix)
	if not located.get("ok",false): return {"missing":suffix}
	var node: Variant = located.player.source_nodes.get(located.offset)
	var text: String = ""
	if node is Node and node.has_meta("source_text"): text = str(node.get_meta("source_text").original_options.get("text",""))
	return {"text":text}

func run() -> void:
	synthetic()
	var archive := OS.get_environment("TWILIGHT_GACHA_DEFINITIONS")
	if not archive.is_empty():
		await actual_main(archive)
	elif not SOURCE.not_installed():
		original_tables()
		await actual_main()
	# The installed UI pack predates the 비법서 제작 window: the bag use is
	# refused with the book kept; the window part needs a rebuilt UI pack.
	if evidence.get("gacha_window","") == "members_missing":
		print("VALIDATION_SCOPE original 비법서 제작 window (UI/ComposeScene.csb) absent from the installed UI pack: bag use refused, book kept")
	print("CRAFT523_GACHA_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not archive.is_empty() or not SOURCE.not_installed(), "original gacha tables and craft on actual Main")))
	quit(0 if failures.is_empty() and checks >= 4 else 1)
