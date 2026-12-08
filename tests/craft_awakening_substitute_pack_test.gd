extends SceneTree
## 사용자 보고 2026-12-07 (Android) "제작 여전히 대체 재료 우선 선택 안됨 (각성서
## 조각 등)". With the private 523 pack, through actual Main and the original
## 제작 window (select_recipe -> material cells -> 제 작), the player holds ONLY
## the alternative of the 각성서 family recipes and the cell shows it, the
## button is enabled and the craft spends it:
##   영웅 각성서 (각인) <- 희귀 각성서 (각인) x6 (an awakening supply entity),
##     also 2회 (count > 1) and from a plain name-only bag count;
##   전설 각성서 (각인) <- 영웅 각성서 (각인) x5;
##   각성서 조각 x10 <- the last of its ~120 alternative skill books (a receipted
##     native stack), also 3회.
## The rule under test (patch523_rules.quote): any held candidate wins, base
## first; with none held the base material stays shown.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const ITEMS=preload("res://scripts/loot/patch523_item_inventory.gd")
const ORIGIN={"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}
const HERO="patch523:38344"
const LEGEND="patch523:38354"
const FRAGMENT10="patch523:38074"
var checks: int=0
var failures: Array[String]=[]
var pack_checked: bool=false
var stats: Dictionary={}
var w: Node

func _initialize() -> void:_run.call_deferred()

func ck(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("CRAFT_AWAKENING_SUBSTITUTE_FAIL ",label)
	return ok

func frames(count: int=2) -> void:
	for _i: int in count:await process_frame

func _run() -> void:
	if not SOURCE.not_installed() and "--no-main" not in OS.get_cmdline_user_args():
		root.size=Vector2i(2048,919)
		w=load("res://Main.tscn").instantiate()
		root.add_child(w);current_scene=w
		w.set_process(false);w.save_timer=-100000
		ck(QA.enter_game(w),"Main class selection")
		await frames(4)
		for _i: int in range(900):
			if w.patch523_equipment.recipes.size()>100:break
			await process_frame
		w.field_population.set_process(false);w.player.set_physics_process(false)
		await _pack()
		if is_instance_valid(w):w.queue_free()
		await frames()
	print("CRAFT_AWAKENING_SUBSTITUTE_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"pack_checked":pack_checked,"pack":stats}, not SOURCE.not_installed() and "--no-main" not in OS.get_cmdline_user_args(), "awakening substitute crafts on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _id(material: Dictionary) -> int:
	return int(str(material.get("source_id","0")))

## The single alternative slot of `recipe_id` and its candidate holding `item`.
func _slot(recipe_id: String, item: int) -> Dictionary:
	for slot: Dictionary in w.patch523_equipment.recipes[recipe_id].material_slots:
		var candidates: Array=slot.candidates
		if candidates.size()<2:continue
		for index: int in range(candidates.size()):
			if _id(candidates[index])==item:return {"key":str(int(slot.slot_index)),"row":int(candidates[index].row_id),"base":_id(candidates[0]),"index":index,"quantity":int(candidates[index].quantity)}
	return {}

func _hold(grants: Array) -> bool:
	var staged: Dictionary=ITEMS.stage(w,grants,ORIGIN)
	if not ck(staged.get("ok",false),"the held inputs are issued: "+str(staged.get("error",""))):return false
	w.inventory=staged.overrides.inventory;w.item_instances=staged.overrides.item_instances
	return true

func _count_of(item: int) -> int:
	var record: Dictionary=w._catalog_item_from_source_id("m523:item:%d" % item)
	return int(w.inventory.get(str(record.get("name","")),0))

## The real window: the recipe detail shows the held alternative, 제 작 is
## enabled, and the craft (count times) spends it and adds the result.
func _window_craft(window: RefCounted, recipe_id: String, item: int, count: int, label: String) -> void:
	var slot: Dictionary=_slot(recipe_id,item)
	if not ck(not slot.is_empty() and int(slot.index)>0,label+": the held item is an alternative (not the base) of the recipe"):return
	if not ck(window.select_recipe(recipe_id).get("ok",false) and window.selected()==recipe_id,label+": the recipe detail is shown"):return
	if count>1:window._change_count(count)
	var quote: Dictionary=w._craft_quote(recipe_id,count)
	var rows: Array[Dictionary]=window._material_rows(w,quote)
	var shown: Array=rows.filter(func(r: Dictionary)->bool:return r.get("slot")==slot.key)
	ck(shown.size()==1 and bool(shown[0].get("picked",false)) and str(shown[0].source_id)==str(item) and int(shown[0].available)>=int(shown[0].required),
		"%s: the material cell shows the held alternative #%d (shown %s)" % [label,item,str(shown[0].source_id) if shown.size()==1 else "none"])
	ck(window.last_result.get("quote_ok",false) and window.count()==count,label+": the window's 제 작 button is enabled ("+str(quote.get("reason",""))+")")
	var held: int=_count_of(item)
	var result_id: int=int(w.patch523_equipment.recipes[recipe_id].result.source_id)
	var produced: int=_count_of(result_id)
	var log_size: int=w.crafting_log.size()
	window._craft_confirmed(0,recipe_id,count)
	await frames()
	if ck(w.crafting_log.size()==log_size+1,label+": the craft from the window is committed"):
		ck(_count_of(item)==held-int(slot.quantity)*count,"%s: the alternative is spent (%d -> %d)" % [label,held,_count_of(item)])
		ck(_count_of(result_id)>produced,label+": the result is added")
	var controller: Variant=w.hud.get("original_main_ui_controller")
	if is_instance_valid(controller) and controller.has_method("close_feature_window"):controller.close_feature_window("craft_result")
	await frames()

func _pack() -> void:
	pack_checked=true
	w.gold=2000000000
	w.level=85
	var recipes: Dictionary=w.patch523_equipment.recipes
	if not ck(recipes.has(HERO) and recipes.has(LEGEND) and recipes.has(FRAGMENT10),"the 각성서 family recipes are compiled (%d recipes)" % recipes.size()):return
	var books: Array=recipes[FRAGMENT10].material_slots[0].candidates
	stats["fragment_alternatives"]=books.size()
	# Rules: every alternative of the 각성서 조각 recipes, held alone, is registered.
	var base_inventory: Dictionary=w.inventory
	var base_instances: Dictionary=w.item_instances
	var fragment_ok: int=0
	var fragment_tried: int=0
	for recipe_id: String in ["patch523:38064",FRAGMENT10]:
		if not recipes.has(recipe_id):continue
		var candidates: Array=recipes[recipe_id].material_slots[0].candidates
		for index: int in range(1,candidates.size(),7):
			w.inventory=base_inventory;w.item_instances=base_instances
			if not _hold([{"item_class_id":_id(candidates[index]),"amount":int(candidates[index].quantity),"bless_raw":1,"enchant":0}]):continue
			fragment_tried+=1
			w.patch523_material_choices.erase(recipe_id)
			var quote: Dictionary=w._craft_quote(recipe_id,1)
			if ck(quote.get("ok",false) and int(quote.get("material_choices",{}).get("0",quote.get("material_choices",{}).get(str(int(recipes[recipe_id].material_slots[0].slot_index)),-1)))==int(candidates[index].row_id),
				"%s: held %s alone is registered" % [recipe_id,str(candidates[index].item)]):fragment_ok+=1
	w.inventory=base_inventory;w.item_instances=base_instances
	stats["fragment_books_tried"]=fragment_tried
	ck(fragment_tried>=20 and fragment_ok==fragment_tried,"각성서 조각: every sampled held skill book is registered (%d/%d)" % [fragment_ok,fragment_tried])
	# The real 제작 window.
	var hud: Node=w.hud
	var controller: Variant=hud.get("original_main_ui_controller")
	for _wait: int in range(120):
		if is_instance_valid(controller):break
		await frames(1)
		controller=hud.get("original_main_ui_controller")
	if not ck(is_instance_valid(controller),"the private original UI is bound"):return
	if not ck(hud._open_original_production(),"the original 제작 window opens"):return
	var window: RefCounted=controller.production_window()
	# 1. 희귀 각성서 (각인) x12 only -> 영웅 각성서 (각인) x2 (count 2).
	if _hold([{"item_class_id":75184,"amount":12,"bless_raw":1,"enchant":0}]):
		await _window_craft(window,HERO,75184,2,"영웅 각성서 2회 from 희귀 각성서")
	# 2. 영웅 각성서 (각인) x5 only (the crafted ones plus issued) -> 전설.
	var hero_held: int=_count_of(75194)
	if hero_held<5:_hold([{"item_class_id":75194,"amount":5-hero_held,"bless_raw":1,"enchant":0}])
	await _window_craft(window,LEGEND,75194,1,"전설 각성서 from 영웅 각성서")
	# 4. A plain name-only bag count of 희귀 각성서 (an old save's balance).
	var rare: Dictionary=w._catalog_item_from_source_id("m523:item:75184")
	var rare_key: String=str(rare.get("name",""))
	if ck(not rare_key.is_empty() and int(w.catalog_item_variant_count.get(rare_key,0))==1,"희귀 각성서 has one bag key"):
		var plain_only: bool=true
		for uid: String in w.item_instances:
			if str(w.item_instances[uid].get("name",""))==rare_key:plain_only=false
		if ck(plain_only,"no 희귀 각성서 entity is left after the crafts"):
			w.inventory[rare_key]=int(w.inventory.get(rare_key,0))+6
			w.mark_ownership_changed()
			await _window_craft(window,HERO,75184,1,"영웅 각성서 from a plain 희귀 각성서 count")
	# 5. Nothing held: the base 각성서 조각 stays shown (not 선택 필요).
	window.select_recipe(HERO)
	var empty_rows: Array[Dictionary]=window._material_rows(w,w._craft_quote(HERO,1))
	var hero_slot: Dictionary=_slot(HERO,75184)
	var base_rows: Array=empty_rows.filter(func(r: Dictionary)->bool:return r.get("slot")==hero_slot.key)
	ck(_count_of(75184)==0 and base_rows.size()==1 and str(base_rows[0].source_id)==str(hero_slot.base),"with no candidate held the base material is shown")
	# 6. The last skill book alternative (receipted stack) x3 -> 각성서 조각 x10, 3회.
	var last: Dictionary=books[-1]
	if _hold([{"item_class_id":_id(last),"amount":3,"bless_raw":1,"enchant":0}]):
		await _window_craft(window,FRAGMENT10,_id(last),3,"각성서 조각 3회 from "+str(last.item))
	hud._close_workspace()
	await frames()
