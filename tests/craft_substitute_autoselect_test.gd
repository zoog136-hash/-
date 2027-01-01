extends SceneTree
## 사용자 보고 2026-12-06 (Android) "제작은 보유중인 대체재료가 바로 등록되게
## 해주고 지연도좀 있어".
## 1. An owned alternative material (대체 재료) is chosen automatically by the
##    existing quote (no manual 대체 tap), also while a non-material rule
##    (level, limits, 1회씩, result owner) blocks the craft; a payable manual
##    choice still wins, an unpayable one yields to a held row (2026-12-08). Synthetic source rows here; with the private 523 pack the real
##    recipes with alternatives are checked through actual Main and the
##    original 제작 window.
## 2. Lag budget: one 제작 build scans the receipted stacks once, the recipe
##    source contracts are remembered per recipe content, a committed bag copy
##    does not rebuild every held item's definition (item_appellation523), and
##    a bag refresh of the open window re-quotes only the mounted rows.
## 3. Craft action budget (2026-12-07, 1.3-2.6 s a craft on PC): the staged
##    bag shares the locked item records (the craft save reuses their trimmed
##    form instead of re-trimming a deep copy of the bag), one window build
##    reads the bag's physical names once, a craft rebuilds only the rows whose
##    제작 가능 mark changed (not the whole window), and reopening 제작 with
##    the same bag reuses the recipe order.
const RULES = preload("res://scripts/crafting/patch523_rules.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QM = preload("res://scripts/crafting/quest_material_inputs.gd")
const STOCK = preload("res://scripts/loot/current523_native_stack.gd")
const APPELLATION = preload("res://scripts/titles/item_appellation523.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const ITEMS = preload("res://scripts/loot/patch523_item_inventory.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var pack_checked: bool = false
var pack_stats: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("CRAFT_SUBSTITUTE_AUTOSELECT_FAIL: ", label)
	return ok

func _initialize() -> void:
	_run.call_deferred()

## A fake owner for the scan budget: counts the per-stack lock reads.
class ScanWorld extends Node:
	var item_instances: Dictionary = {}
	var inventory: Dictionary = {}
	var hp: int = 10
	var ui_preferences: Dictionary = {}
	var patch523_owner_state_problem: String = ""
	var lock_reads: int = 0
	func _item_locked(_label: String, _uid: String = "") -> bool:
		lock_reads += 1
		return false
	func _is_instance_equipped(_uid: String) -> bool:
		return false

func _class(id: int) -> Dictionary:
	return {"ID":id,"TestItem":false}

func _inputs(craft: int, rows: Array) -> Array:
	var result: Array = [{"ID":craft*100+1,"ItemCraftID":craft,"SlotIndex":0,"ItemClassID":26,"Amount":5,"Enchant":0,"ItemBlessCodeID":1}]
	for row: Array in rows:
		result.append({"ID":row[0],"ItemCraftID":craft,"SlotIndex":row[1],"ItemClassID":row[2],"Amount":row[3],"Enchant":row[4],"ItemBlessCodeID":row[5]})
	return result

func _output(craft: int) -> Dictionary:
	return {"ItemCraftID":craft,"ItemCraftOutputTypeID":1,"ItemClassID":102,"Amount":1,"Enchant":7,"ItemBlessCodeID":1,"Probability":1000000}

func _view(craft: int) -> Dictionary:
	return {"ItemCraftID":craft,"ItemClassID":102,"Amount":1,"Enchant":7,"ItemBlessCodeID":1,"ServerLimitSetID":0,"IsCoalitionItem":false,"NoRepeat":false,"IsBelowLevelLimit":false,"LevelLimitValue":0,"CraftTimeTypeID":1,"EffectiveFrom":1,"EffectiveTo":3,"PopupText":0,"AlwaysSuccess":1}

## Synthetic source rows (explicit fixture, not a source-game rule or price):
## slot 1 accepts the primary +8 blessed row 10 or the alternative +7 normal row 20.
func _synthetic() -> void:
	var rules = RULES.new()
	var old: Dictionary = {"name":"fixture_old", "source":"lineagem_patch523", "source_m_native_item":true, "source_snapshot":"patch523", "sourceId":"m523:item:101", "source_item_class_id":101, "source_display_name":"fixture_old", "source_test_item":false, "source_class_ids":[0], "source_equip_slot_ids":[1], "slot":"earring", "weight":3}
	var fresh: Dictionary = {"name":"fixture_new", "source":"lineagem_patch523", "source_m_native_item":true, "source_snapshot":"patch523", "sourceId":"m523:item:102", "source_item_class_id":102, "source_display_name":"fixture_new", "source_test_item":false, "source_class_ids":[0], "source_equip_slot_ids":[1], "slot":"earring", "weight":3}
	var primary: Dictionary = {"item":"fixture_old","quantity":1,"source_id":"101","level":8,"bless_code":2,"physical":true,"row_id":10,"slot_index":1}
	var alternative: Dictionary = {"item":"fixture_old","quantity":1,"source_id":"101","level":7,"bless_code":1,"physical":true,"row_id":20,"slot_index":1}
	rules.data = {"items":{"26":{"item_class":_class(26)},"101":{"catalog_record":old,"item_class":_class(101)},"102":{"catalog_record":fresh,"item_class":_class(102)}},
		"raw_recipes":{"inputs":{"17":_inputs(17,[[10,1,101,1,8,2]]),"18":_inputs(18,[[10,1,101,1,8,2],[20,1,101,1,7,1]])},
			"outputs":{"17":[_output(17)],"18":[_output(18)]},"views":{"17":[_view(17)],"18":[_view(18)]},"restrictions":{"17":[],"18":[]}}}
	rules.recipes = {
		"patch523:17":{"id":"patch523:17","source_craft_id":17,"adena":5,"popup_text_id":0,"materials":[primary.duplicate()],
			"result":{"item":"fixture_new","quantity":1,"source_id":"102","level":7,"bless_code":1,"physical":true}},
		"patch523:18":{"id":"patch523:18","source_craft_id":18,"adena":5,"popup_text_id":0,"materials":[],"requires_material_selection":true,
			"material_slots":[{"slot_index":1,"candidates":[primary,alternative]}],
			"result":{"item":"fixture_new","quantity":1,"source_id":"102","level":7,"bless_code":1,"physical":true}}}
	var held_alternative: Dictionary = {"7":{"name":"fixture_old","record":old,"sourceId":"m523:item:101","level":7,"bless_state":"normal","element":"","element_level":0}}
	var held_primary: Dictionary = {"8":{"name":"fixture_old","record":old,"sourceId":"m523:item:101","level":8,"bless_state":"blessed","element":"","element_level":0}}
	var inventory: Dictionary = {"fixture_old":1}
	var items: Dictionary = {"fixture_old":old,"fixture_new":fresh}
	var auto: Dictionary = {"auto_materials":true}
	var ready: Dictionary = rules.quote("patch523:18",1,inventory,100,items,held_alternative,{},3,100,{},{},auto)
	check(ready.get("ok",false) and ready.get("material_choices",{})=={"1":20},"only the alternative is held: it is chosen without a manual choice "+str(ready.get("reason","")))
	var own_primary: Dictionary = rules.quote("patch523:18",1,inventory,100,items,held_primary,{},3,100,{},{},auto)
	check(own_primary.get("ok",false) and own_primary.get("material_choices",{})=={"1":10},"only the primary is held: the primary is chosen")
	# The result owner is missing: a non-material rule blocks the craft. The
	# material cells still show the held alternative (before: no choice at all,
	# the cell read 선택 필요 / the absent primary).
	var blocked: Dictionary = rules.quote("patch523:18",1,inventory,100,{"fixture_old":old},held_alternative,{},3,100,{},{},auto)
	check(not blocked.get("ok",false) and not blocked.get("material_unavailable",false),"a non-material rule still blocks the craft")
	check(blocked.get("material_choices",{})=={"1":20},"a non-material block still displays the held alternative: "+str(blocked.get("material_choices","none")))
	var manual: Dictionary = rules.quote("patch523:18",1,inventory,100,items,held_alternative,{},3,100,{},{"1":10},auto)
	# 사용자 보고 2026-12-08 (phone, 각성서 조각 "기술서 (쇼크 스턴) 0/1"):
	# an unpayable ⇄ choice (stale, or ⇄ stepped onto a row the bag cannot
	# cover) pinned the cell at 0/1 while another accepted row was held.
	check(manual.get("ok",false) and manual.get("material_choices",{})=={"1":20},"an unpayable manual 대체 choice yields to the held alternative: "+str(manual.get("material_choices","none"))+" "+str(manual.get("reason","")))
	var unpaid_both: Dictionary = rules.quote("patch523:18",1,{},100,items,{},{},3,100,{},{"1":20},auto)
	check(not unpaid_both.get("ok",false) and unpaid_both.get("material_choices",{}).get("1")==20,"with nothing held the manual choice stays displayed")
	var manual_ok: Dictionary = rules.quote("patch523:18",1,inventory,100,items,held_alternative,{},3,100,{},{"1":20},auto)
	check(manual_ok.get("ok",false) and manual_ok.get("material_choices",{})=={"1":20},"a manual choice of the held alternative crafts")
	var fixed: Dictionary = rules.quote("patch523:17",1,inventory,100,{"fixture_old":old},held_primary,{},3,100,{},{},auto)
	check(not fixed.get("ok",false) and not fixed.has("material_choices"),"a recipe without alternatives keeps its early answer")
	# The recipe source contracts are remembered per recipe content.
	check(rules._contract_memo.has("patch523:18") and rules._contract_memo.has("patch523:17"),"source contracts are remembered per recipe")
	rules.recipes["patch523:17"]["adena"]=6
	check(not rules.material_selection("patch523:17").get("ok",false),"an edited recipe entry is checked afresh (fee mismatch)")
	rules.recipes["patch523:17"]["adena"]=5
	check(rules.material_selection("patch523:17").get("ok",false),"restored recipe entry passes again")
	var replaced: Dictionary=rules.data.duplicate(true)
	replaced.raw_recipes.inputs["17"][1]["Amount"]=2
	rules.data=replaced
	check(not rules.material_selection("patch523:17").get("ok",false),"replaced source rows are checked afresh")

func _scan_budget() -> void:
	var world := ScanWorld.new()
	for index: int in range(40):
		world.item_instances[str(1000+index)] = {"name":"stack%d" % index,STOCK.RECEIPT:{"fixture":true},"record":{"source_item_class_id":5000+index,"source_bless_raw":1}}
	var slots: Array[Dictionary] = []
	# A recipe list whose alternatives name every held stack: unscoped, each
	# recipe quote walked (and sorted) the whole bag again.
	for index: int in range(20):
		slots.append({"slot_index":index,"candidates":[{"source_id":str(5000+2*index),"bless_code":1,"level":0,"physical":false},{"source_id":str(5001+2*index),"bless_code":1,"level":0,"physical":false}]})
	var plain: Array = []
	for _recipe: int in range(10): plain.append(QM.automatic_stock(world,slots))
	var unscoped: int = world.lock_reads
	world.lock_reads = 0
	QM.memo_begin()
	var memo: Array = []
	for _recipe: int in range(10): memo.append(QM.automatic_stock(world,slots))
	QM.memo_end()
	check(plain == memo,"the build memo answers exactly like a fresh scan")
	check(unscoped >= 10*40 and world.lock_reads <= 2*40,"one build scans the receipted stacks once (%d -> %d lock reads)" % [unscoped,world.lock_reads])
	check(QM._memo.is_empty() and QM._memo_depth == 0,"the scan memo is released after the build")
	world.free()

func _appellation_budget() -> void:
	var world := ScanWorld.new()
	for index: int in range(30):
		world.item_instances[str(2000+index)] = {"name":"held%d" % index,"record":{"source_m_native_item":true,"source_item_class_id":900000+index}}
		world.inventory["held%d" % index] = 1
	var owner = APPELLATION.new()
	owner.configure(world)
	owner.active()
	var first: int = owner.definition_reads
	owner._checked_ms = -100000
	world.item_instances = world.item_instances.duplicate(true)
	owner.active()
	check(first == 30 and owner.definition_reads == first,"a committed deep copy of the same bag reuses every held title answer (%d reads)" % (owner.definition_reads-first))
	owner._checked_ms = -100000
	world.item_instances["2000"].record["source_item_class_id"] = 123
	owner.active()
	check(owner.definition_reads == first+1,"a changed record is read again")
	world.free()

func _staging_budget() -> void:
	var locked: Dictionary = {"name":"a","sourceId":"1","nested":{"x":1}}
	locked.make_read_only()
	var open: Dictionary = {"name":"b","nested":{"y":2}}
	var physical: Dictionary = {"1":{"name":"a","level":0,"record":locked,"source_native_stack_receipt":{"q":1}},"2":{"name":"b","level":0,"record":open}}
	var staged: Dictionary = RULES.staged_instances(physical)
	check(staged == physical,"the staged bag equals the live bag")
	check(is_same(staged["1"].record,locked),"a locked record is shared with the staged bag (its trimmed save form is reused)")
	check(not is_same(staged["1"],physical["1"]) and not is_same(staged["1"].source_native_stack_receipt,physical["1"].source_native_stack_receipt),"each staged entry and its own fields are copies (in-place debits stay staged)")
	check(not is_same(staged["2"].record,open),"an unlocked record is still copied")
	staged["1"]["source_native_stack_quantity"] = 3
	staged["1"].source_native_stack_receipt.q = 2
	check(not physical["1"].has("source_native_stack_quantity") and int(physical["1"].source_native_stack_receipt.q) == 1,"a staged edit never reaches the live bag")
	# The read-only pass names memo answers like the scan and is released.
	var material: Dictionary = {"item":"b"}
	var plain: Array = [RULES._stack_has_owned_entities(material,physical,"b"),RULES._stack_has_owned_entities({"item":"z"},physical,"z")]
	RULES.names_memo_begin()
	var memo: Array = [RULES._stack_has_owned_entities(material,physical,"b"),RULES._stack_has_owned_entities({"item":"z"},physical,"z")]
	var other: Dictionary = {"9":{"name":"z"}}
	var switched: bool = RULES._stack_has_owned_entities({"item":"z"},other,"z")
	RULES.names_memo_end()
	check(plain == memo and plain == [true,false] and switched,"the window build's physical-name memo answers exactly like a scan, per bag")
	check(RULES._names_depth == 0 and RULES._names_of == null and RULES._suppliable.is_empty(),"the name memo is released after the build")

func _source_contract() -> void:
	var window: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_production_window.gd")
	check(window.contains("STOCK_MEMO.memo_begin()") and window.contains("STOCK_MEMO.memo_end()"),"each 제작 build holds the receipted-stack scan memo")
	check(window.contains("_refresh_keeps_order=true") and window.contains("func _kept_order("),"a bag refresh keeps the shown order instead of re-quoting every recipe")
	check(window.contains("RULES_MEMO.names_memo_begin()") and window.contains("RULES_MEMO.names_memo_end()"),"each 제작 build holds the physical-name memo")
	var rules: String = FileAccess.get_file_as_string("res://scripts/crafting/patch523_rules.gd")
	check(rules.contains("var staged_physical: Dictionary = staged_instances(physical)"),"the craft executor stages the bag sharing locked records")

## --- Private 523 pack: actual Main, real recipes with alternatives ----------

func _frames(count: int = 2) -> void:
	for _i: int in count: await process_frame

func _material_key(material: Dictionary) -> int:
	return int(str(material.get("source_id","0"))) if str(material.get("source_id","")).is_valid_int() else 0

func _seedable(material: Dictionary) -> bool:
	return not bool(material.get("physical",false)) and not bool(material.get("wallet",false)) and _material_key(material) > 0 and _material_key(material) != 26 and int(material.get("level",0)) == 0

func _pack(world: Node) -> void:
	pack_checked = true
	var recipes: Dictionary = world.patch523_equipment.recipes
	var tried: int = 0
	var chosen: int = 0
	var crafted: int = 0
	var blocked: int = 0
	var verified_ok: String = ""
	var base_inventory: Dictionary = world.inventory
	var base_instances: Dictionary = world.item_instances
	world.gold = 2000000000
	world.level = 85
	var ids: Array = recipes.keys()
	ids.sort()
	for id: String in ids:
		if tried >= 30: break
		var recipe: Dictionary = recipes[id]
		var target: Dictionary = {}
		var grants: Array = []
		var seedable: bool = true
		for slot: Dictionary in recipe.get("material_slots",[]):
			var candidates: Array = slot.candidates
			if candidates.size() >= 2 and target.is_empty():
				var alternative: Dictionary = candidates[1]
				if not _seedable(alternative) or _material_key(alternative) == _material_key(candidates[0]): seedable = false; break
				target = {"key":str(int(slot.slot_index)),"row":int(alternative.row_id),"item":_material_key(alternative)}
				grants.append({"item_class_id":_material_key(alternative),"amount":int(alternative.quantity)*2,"bless_raw":int(alternative.bless_code),"enchant":0})
			elif candidates.size() == 1:
				var fixed: Dictionary = candidates[0]
				if bool(fixed.get("wallet",false)) and _material_key(fixed) == 26: continue
				if not _seedable(fixed): seedable = false; break
				grants.append({"item_class_id":_material_key(fixed),"amount":int(fixed.quantity)*2,"bless_raw":int(fixed.bless_code),"enchant":0})
			else:
				seedable = false; break
		if not seedable or target.is_empty(): continue
		world.inventory = base_inventory
		world.item_instances = base_instances
		var staged: Dictionary = ITEMS.stage(world,grants,{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
		if not staged.get("ok",false): continue
		tried += 1
		world.inventory = staged.overrides.inventory
		world.item_instances = staged.overrides.item_instances
		world.patch523_material_choices.erase(id)
		world.patch523_owned_material_choices.erase(id)
		var quote: Dictionary = world._craft_quote(id,1)
		var shown: int = int(quote.get("material_choices",{}).get(target.key,-1))
		if check(shown == int(target.row),"%s: the held alternative #%d is registered automatically (shown row %d, %s)" % [id,int(target.item),shown,str(quote.get("reason",""))]): chosen += 1
		# A non-material rule (1회씩 for random results, the level limit) still
		# shows the held alternative in the material cells.
		var blocked_quotes: Array[Dictionary] = []
		if recipe.has("outcomes"): blocked_quotes.append(world._craft_quote(id,2))
		var saved_level: int = world.level
		world.level = 1
		blocked_quotes.append(world._craft_quote(id,1))
		world.level = saved_level
		for blocked_quote: Dictionary in blocked_quotes:
			if blocked_quote.get("ok",false) or blocked_quote.get("material_unavailable",false): continue
			blocked += 1
			check(int(blocked_quote.get("material_choices",{}).get(target.key,-1)) == int(target.row),"%s: a non-material block (%s) still shows the held alternative" % [id,str(blocked_quote.get("reason",""))])
		if quote.get("ok",false):
			crafted += 1
			check(quote.get("material_rows",[]).any(func(row: Dictionary) -> bool: return str(row.source_id) == str(target.item)),"%s: the craft spends the held alternative" % id)
			check(world.production_recipe_craftable(id,world.production_preview_quote()),"%s: the list marks the recipe 제작 가능" % id)
			if verified_ok.is_empty(): verified_ok = id
	pack_stats = {"recipes_with_alternatives_tried":tried,"alternative_registered":chosen,"craftable_with_alternative":crafted,"non_material_blocks":blocked}
	check(tried >= 10 and chosen == tried,"real recipes with alternatives register the held alternative: "+str(pack_stats))
	check(crafted >= 1,"at least one real recipe crafts from a held alternative alone: "+str(pack_stats))
	check(blocked >= 1,"real non-material blocks were exercised: "+str(pack_stats))
	world.inventory = base_inventory
	world.item_instances = base_instances
	if verified_ok.is_empty(): return
	await _window(world,verified_ok)

func _window(world: Node, recipe_id: String) -> void:
	var hud: Node = world.hud
	var controller: Variant = hud.get("original_main_ui_controller")
	for _wait: int in range(30):
		if is_instance_valid(controller): break
		await _frames(1)
		controller = hud.get("original_main_ui_controller")
	if not check(is_instance_valid(controller),"the private original UI is bound"): return
	# Hold the alternative (and the fixed inputs) again for the window.
	var recipe: Dictionary = world.patch523_equipment.recipes[recipe_id]
	var grants: Array = []
	var key: String = ""
	var row: int = -1
	var item: int = 0
	for slot: Dictionary in recipe.material_slots:
		var candidates: Array = slot.candidates
		if candidates.size() >= 2 and key.is_empty():
			key = str(int(slot.slot_index)); row = int(candidates[1].row_id); item = _material_key(candidates[1])
			grants.append({"item_class_id":item,"amount":int(candidates[1].quantity)*3,"bless_raw":int(candidates[1].bless_code),"enchant":0})
		elif candidates.size() == 1 and not (bool(candidates[0].get("wallet",false)) and _material_key(candidates[0]) == 26):
			grants.append({"item_class_id":_material_key(candidates[0]),"amount":int(candidates[0].quantity)*3,"bless_raw":int(candidates[0].bless_code),"enchant":0})
	var staged: Dictionary = ITEMS.stage(world,grants,{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok",false),"the window's held inputs are issued"): return
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	world.patch523_material_choices.erase(recipe_id)
	var open_started: int = Time.get_ticks_usec()
	if not check(hud._open_original_production(),"the original 제작 window opens"): return
	var open_ms: float = (Time.get_ticks_usec()-open_started)/1000.0
	var window: RefCounted = controller.production_window()
	var focused: Dictionary = window.select_recipe(recipe_id)
	if not check(focused.get("ok",false) and window.selected() == recipe_id,"the real recipe is selected in the window"): return
	var quote: Dictionary = world._craft_quote(recipe_id,1)
	var rows: Array[Dictionary] = window._material_rows(world,quote)
	check(window.last_result.get("quote_ok",false),"the window's 제 작 button is enabled with only the held alternative")
	check(rows.any(func(r: Dictionary) -> bool: return r.get("slot") == key and bool(r.get("picked",false)) and str(r.source_id) == str(item) and int(r.available) >= int(r.required)),
		"the material cell shows the held alternative as registered (not 선택 필요)")
	# Manual 대체 still cycles the choice and the automatic pick returns once cleared.
	window._replace(key)
	var manual: int = int(world.patch523_material_choices.get(recipe_id,{}).get(key,-1))
	check(manual >= 0 and manual != row,"the 대체 button still selects another candidate by hand")
	var manual_rows: Array[Dictionary] = window._material_rows(world,world._craft_quote(recipe_id,1))
	# 2026-12-08 (phone, 각성서 조각 0/1): a hand pick the bag cannot pay no
	# longer pins the cell; the held alternative stays shown and craftable.
	var manual_paid: bool = int(world._craft_quote(recipe_id,1).get("material_choices",{}).get(key,-1)) == manual
	check(manual_rows.any(func(r: Dictionary) -> bool: return r.get("slot") == key and int(r.material.get("row_id",-1)) == (manual if manual_paid else row)),"the shown candidate is the hand pick when the bag pays it, else the held alternative")
	window.refresh()
	check(int(world.patch523_material_choices.get(recipe_id,{}).get(key,-1)) == manual,"a bag refresh keeps the hand-picked candidate while the detail stays shown")
	var other: String = ""
	for listed_id: String in window._item_ids:
		if listed_id != recipe_id: other = listed_id; break
	if check(not other.is_empty(),"another recipe is listed"):
		window._select(other)
		window._select(recipe_id)
		check(not world.patch523_material_choices.has(recipe_id) and int(world._craft_quote(recipe_id,1).get("material_choices",{}).get(key,-1)) == row,
			"opening the recipe detail again registers the held alternative automatically")
	# Budget: a bag refresh re-quotes only the mounted rows.
	var listed: Array = window._item_ids.duplicate()
	var before_checks: int = window.craftable_checks
	var extra: Dictionary = ITEMS.stage(world,[{"item_class_id":item,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	if extra.get("ok",false):
		world.inventory = extra.overrides.inventory
		world.item_instances = extra.overrides.item_instances
	var refresh_started: int = Time.get_ticks_usec()
	var refreshed: Dictionary = window.refresh()
	var refresh_ms: float = (Time.get_ticks_usec()-refresh_started)/1000.0
	var asked: int = window.craftable_checks-before_checks
	check(refreshed.get("ok",false) and window._item_ids == listed,"a bag refresh keeps the shown recipe order")
	check(asked <= window._item_rows.size()+4 and (listed.size() < 40 or asked < listed.size()/4),"a bag refresh quotes only the mounted rows (%d of %d recipes)" % [asked,listed.size()])
	# The bag's marks are kept between presses: drop them, so this order asks.
	window._set_category("")
	window._ready_first = true
	window._toggle_ready_first()
	window._ok_key = []
	before_checks = window.craftable_checks
	window._toggle_ready_first()
	check(window.craftable_checks-before_checks >= listed.size(),"the sort button still orders the whole list by full quotes")
	var sorted_ids: Array = window._item_ids.duplicate()
	var first_lacking: int = sorted_ids.size()
	for index: int in sorted_ids.size():
		if not bool(world._craft_quote(sorted_ids[index],1).get("ok",false)):
			first_lacking = index
			break
	var misplaced: Array = sorted_ids.slice(first_lacking).filter(func(id: String) -> bool: return bool(world._craft_quote(id,1).get("ok",false)))
	check(misplaced.is_empty(),"every craftable recipe stands before the others by its own full quote: %s" % [misplaced.slice(0,5)])
	window._toggle_ready_first()
	before_checks = window.craftable_checks
	window._toggle_ready_first()
	check(window._item_ids == sorted_ids and window.craftable_checks == before_checks,"the same bag gives the same order without asking again")
	# Budget: a real craft from the window keeps its scene and rebuilds only the
	# rows whose mark changed; the committed bag keeps the untouched records.
	window.select_recipe(recipe_id)
	# A live save (autosave) locks the bag's records, as in play.
	check(world._save_game(true) == OK,"the live bag is saved before the craft")
	var before_scene: Node2D = window._scene
	var before_records: Dictionary = {}
	for uid: String in world.item_instances: before_records[uid] = world.item_instances[uid].get("record")
	var log_size: int = world.crafting_log.size()
	var craft_started: int = Time.get_ticks_usec()
	window._craft_confirmed(0,recipe_id,1)
	var craft_ms: float = (Time.get_ticks_usec()-craft_started)/1000.0
	if check(world.crafting_log.size() == log_size+1,"the real craft from the window is committed"):
		var shared: int = 0
		for uid: String in world.item_instances:
			if before_records.has(uid) and is_same(before_records[uid],world.item_instances[uid].get("record")): shared += 1
		check(shared >= before_records.size()-4,"the committed bag shares the untouched locked records (%d of %d)" % [shared,before_records.size()])
		check(is_same(window._scene,before_scene) and window.last_result.get("ok",false),"a craft refreshes the open window in place (rows rebuilt alone, no new scene)")
	if controller.has_method("close_feature_window"): controller.close_feature_window("craft_result")
	await _frames()
	# Reopening with the same bag reuses the order (only mounted rows ask).
	hud._close_workspace()
	await _frames()
	before_checks = window.craftable_checks
	check(hud._open_original_production(),"the 제작 window reopens")
	var reopen_asked: int = window.craftable_checks-before_checks
	check(reopen_asked <= window._item_rows.size()+4,"reopening with the same bag reuses the recipe order (%d quotes)" % reopen_asked)
	pack_stats["craft_ms"] = int(craft_ms)
	pack_stats["reopen_quotes"] = reopen_asked
	pack_stats["window_open_ms"] = int(open_ms)
	pack_stats["bag_refresh_ms"] = int(refresh_ms)
	pack_stats["bag_refresh_quotes"] = asked
	pack_stats["listed_recipes"] = listed.size()
	hud._close_workspace()
	await _frames()

func _run() -> void:
	_synthetic()
	_scan_budget()
	_appellation_budget()
	_staging_budget()
	_source_contract()
	if not SOURCE.not_installed() and "--no-main" not in OS.get_cmdline_user_args():
		root.size = Vector2i(2048,919)
		var world: Node = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		world.set_process(false)
		world.save_timer = -100000
		check(QA.enter_game(world),"Main class selection")
		await _frames(4)
		world.field_population.set_process(false)
		world.player.set_physics_process(false)
		await _pack(world)
		world.queue_free()
		await _frames()
	print("CRAFT_SUBSTITUTE_AUTOSELECT_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"pack_checked":pack_checked,"pack":pack_stats}, not SOURCE.not_installed() and "--no-main" not in OS.get_cmdline_user_args(), "substitute autoselect in the original 제작 window on actual Main")))
	quit(0 if failures.is_empty() else 1)
