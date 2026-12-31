extends "res://tests/craft_collection_register_main_test.gd"
## 사용자 결정 2026-12-31 "낚시 관련된건 빼고": nothing in the game offers fishing
## any more, and nothing owned is taken away. Actual Main with an old save (a
## worn 낚싯대, a half-registered 물에 젖은 collection, saved in 기란 낚시터): the
## rod is in the bag, the character opens in Giran, the records are kept; the
## recipes, shop goods, NPCs, map destinations, slot and stat lines are gone.
const REMOVED=preload("res://scripts/content523/angling_removed523.gd")
const WRITER=preload("res://scripts/skills/save_file_writer.gd")
const AREAS=preload("res://scripts/maps/current523_map_areas.gd")
const TELEPORT=preload("res://scripts/maps/current523_map_teleport.gd")
const ROWS=preload("res://scripts/ui/original_ui/source_item_option_rows.gd")
const ROD: int=303021
const EMBLEMS: Array[String]=["patch523:209931","patch523:209941","patch523:209951","patch523:210321","patch523:210331","patch523:210341",
	"patch523:210351","patch523:210361","patch523:210371","patch523:210381","patch523:210391","patch523:210401"]
const KNIGHT_HELMET: int=215724

func result_marker() -> String:return "ANGLING_REMOVED_MAIN_RESULT"
func pack_part() -> String:return "fishing taken out of actual Main"

func exact(_archive: String) -> void:
	controller=h.original_main_ui_controller
	_stat_lines()
	_recipes_and_shop()
	_places()
	await _collections()
	await _old_save()
	await _slot()
	await _emblems()

func _lands() -> Array:return SOURCE.rows("Land").filter(func(row: Dictionary) -> bool:return str(row.Name).contains("낚시터")).map(func(row: Dictionary) -> int:return int(row.ID))

func _stat_lines() -> void:
	var angling: Array=SOURCE.rows("BonusType").filter(func(row: Dictionary) -> bool:return str(row.Name).begins_with("Fishing"))
	ck(angling.size()==9 and angling.all(func(row: Dictionary) -> bool:return ROWS.line_of({"BonusTypeID":int(row.ID),"Value":3}).is_empty()),"no fishing stat has a line")
	ck(not ROWS.line_of({"BonusTypeID":41,"Value":3}).is_empty(),"other stats keep their line")

func _recipes_and_shop() -> void:
	var all: Dictionary=w.patch523_equipment.materialized_data().recipes
	ck(REMOVED.RECIPE_IDS.all(func(id: String) -> bool:return all.has(id) and not w.crafting.recipes.has(id)),"the fishing recipes are not offered")
	ck(w.patch523_equipment.recipes.size()==all.size()-REMOVED.RECIPE_IDS.size() and w.crafting.recipes.has(NECKLACE_RECIPE),"every other recipe stays: %d of %d" % [w.patch523_equipment.recipes.size(),all.size()])
	# A recipe that makes or needs an item only fishing uses would be a dead end.
	var left: Array=w.crafting.recipes.keys().filter(func(id: Variant) -> bool:
		return str(id).begins_with("patch523:") and _angling_item(int(w.crafting.recipes[id].result.get("source_item_class_id",0))) and not str(id) in EMBLEMS)
	ck(left.is_empty(),"no remaining recipe but the 엠블럼 makes a fishing item: "+str(left))
	ck(EMBLEMS.all(func(id: String) -> bool:return w.crafting.recipes.has(id)),"the 12 엠블럼 recipes stay")
	var runtime: Object=w.source_shop
	var goods: Array=SOURCE.rows("MerchantGoods").filter(func(row: Dictionary) -> bool:return int(row.MerchantsID) in REMOVED.MERCHANT_IDS)
	ck(goods.size()==4 and goods.all(func(row: Dictionary) -> bool:return not runtime.merchant_class_problem(row.merged({"DialogActionTypeID":1}),SOURCE.row("ItemClass",int(row.ItemClassID))).is_empty() and not runtime.quote_merchant(int(row.ID)).get("ok",false)),"마르코 sells nothing: %d" % goods.size())

func _angling_item(id: int) -> bool:
	var name: String=str(SOURCE.row("ItemClass",id).get("Name",""))
	return name.contains("낚시") or name.contains("낚싯대")

func _places() -> void:
	var lands: Array=_lands()
	ck(lands.size()>=REMOVED.LAND_IDS.size() and REMOVED.LAND_IDS.all(func(id: int) -> bool:return id in lands),"both fishing lands are original ones: "+str(lands))
	ck(not TELEPORT.destinations().is_empty() and TELEPORT.destinations().all(func(row: Dictionary) -> bool:return int(row.get("land_id",0)) not in lands and not str(row.get("name","")).contains("낚시")),"the map does not travel there")
	var shown: int=0
	for world_row: Dictionary in SOURCE.rows("UIMapWorld"):
		for area: Dictionary in AREAS.areas(int(world_row.ID)):
			shown+=1
			if int(area.land_id) in lands or str(area.name).contains("낚시"):ck(false,"the map still lists "+str(area.name))
	ck(shown>50,"the map lists the other areas: %d" % shown)
	var play: RefCounted=w._aden_play_controller()
	var field: RefCounted=load("res://scripts/maps/current523_source_field.gd").new()
	var opened: bool=field.configure_verified_catalog(play._cached_catalog,str(play._cached_catalog.catalog_identity().manifest_sha256),REMOVED.LAND_IDS[0])
	ck(not opened and str(field.problem).contains("제외"),"기란 낚시터 does not open: "+str(field.problem))
	var npcs: Array=w.field_map.data.get("npc_spawn",[])
	ck(npcs.size()>20 and npcs.all(func(npc: Dictionary) -> bool:return int(npc.get("source523_earth_object_class_id",0)) not in REMOVED.NPC_CLASS_IDS),"마르코 and 폴 are not in Giran: %d NPCs" % npcs.size())

func _collections() -> void:
	if not ck(w.item_book523.prepare(),"the collections open"):return
	var source: RefCounted=w.item_book523.source
	for id: int in REMOVED.COLLECTION_IDS:
		var cid: String=str(id)
		ck(source.order.has(cid) and not source.active_order.has(cid) and source.registration(cid).is_empty(),"collection %s is kept but not listed" % cid)
		for card: Dictionary in source.collection(cid).cards:
			for option: Dictionary in card.items:
				if not str(SOURCE.row("ItemClass",int(option.item_class_id)).Name).contains("물에 젖은"):ck(false,"%s takes more than fishing equipment" % cid)
	h.open_item_book();await frames()
	book=controller.feature_window("item_book")
	ck(book._shown.all(func(row: Dictionary) -> bool:return int(row.id) not in REMOVED.COLLECTION_IDS),"the collection window does not show them")
	h._close_workspace();await frames()

## A save of an earlier version: the rod worn and the character in 기란 낚시터.
func _old_save() -> void:
	if not ck(grant(ROD,1,"평범한 낚싯대") and grant(304021,1,"물에 젖은 갑옷") and grant(KNIGHT_HELMET,1,"기사단의 투구"),"fishing items are owned"):return
	var rod: String=_uid_of(ROD)
	var name: String=str(w.item_instances[rod].name)
	var count: int=int(w.inventory[name])
	var gold: int=int(w.gold)
	if not ck(w._save_game(true)==OK,"saved"):return
	var saved: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(w.save_path()))
	var record: Dictionary=(saved.item_instances[rod].get("record",{}) as Dictionary).duplicate(true)
	record["instance_id"]=rod
	saved.equipped_items["fishing_rod"]=record
	saved["character_source_cursor"]={"native_land_id":REMOVED.LAND_IDS[0],"source_position":[32700.5,32800.5]}
	var card: String=str(w.item_book523.source.collection(str(REMOVED.COLLECTION_IDS[0])).cards[0].id)
	if not ck(WRITER.write(w.save_path(),saved)==OK,"the old save is written"):return
	w._load_game(true)
	await frames()
	for pass_label: String in ["loaded","saved again"]:
		ck(not w.source_save_blocked and not w.equipped_items.has("fishing_rod") and w.item_instances.has(rod) and int(w.inventory.get(name,0))==count,pass_label+": the worn rod is in the bag")
		ck(not w._is_instance_equipped(rod) and int(w.gold)==gold and _uid_of(304021)!="" and _uid_of(KNIGHT_HELMET)!="",pass_label+": everything else owned is kept")
		ck(int(w.character_source_cursor.get("native_land_id",-1))==4,pass_label+": the character is in Giran, not in 낚시터: "+str(w.character_source_cursor))
		if pass_label=="loaded":
			ck(w._save_game(true)==OK,"the moved character saves")
			w._load_game(true)
			await frames()
	ck(not card.is_empty() and not w.item_book523.quote(str(REMOVED.COLLECTION_IDS[0]),card,{"item_class_id":304021,"uid":_uid_of(304021)}).get("ok",false),"물에 젖은 equipment is kept and not taken by a hidden collection")

func _slot() -> void:
	var rod: String=_uid_of(ROD)
	if rod.is_empty():return
	var reference: String=str(w.item_instances[rod].name)+"@@@"+rod
	h.toggle_inventory();await frames()
	h.inventory_item_activated.emit(reference);await frames()
	ck(not w._is_instance_equipped(rod) and w.item_instances.has(rod) and str(h.message_label.text)==REMOVED.NOTICE,"putting the rod on is refused with the reason: "+str(h.message_label.text))
	var before: Dictionary=w.equipped_items.duplicate()
	w.equipment_sets.sets[1]={"slots":{"fishing_rod":rod}}
	var switched: Dictionary=w.switch_equipment_set(1)
	ck(switched.get("ok",false) and int(switched.get("missing",-1))==0,"a SET that named a rod still switches: "+str(switched))
	ck(w.switch_equipment_set(0).get("ok",false) and w.equipped_items.keys()==before.keys(),"and back")
	h._close_workspace()

## A real character holds 낚시 꿈나무 I and 뱃지 II, III from the 업적: both
## next emblems are made, and the 호칭 follows the best one held.
func _emblems() -> void:
	if not ck(grant(306431,1,"엠블럼 낚시 꿈나무 I") and grant(355441,1,"뱃지 II") and grant(355451,1,"뱃지 III") and grant(303031,3,"낚시 주화"),"the rewards of the first 업적 are held"):return
	ck(w._save_game(true)==OK,"saved with the rewards")
	w._load_game(true);await frames()
	_title(1881,"낚시 꿈나무 I")
	if not await _next_emblems():return
	ck(w._save_game(true)==OK,"the emblem is saved")
	w._load_game(true);await frames()
	_title(1931,"낚시 꿈나무 III after load")
	var coins: String=_uid_of(303031)
	ck(coins!="" and int(w.inventory.get(str(w.item_instances[coins].name),0))==3,"the 낚시 주화 are kept")

## II and III made with the 제작 button.
func _next_emblems() -> bool:
	for step: Array in [[EMBLEMS[0],307101,306431,355441,1921],[EMBLEMS[1],307111,307101,355451,1931]]:
		h._close_workspace();await CALM.wait(self)
		h._navigate("crafting");await frames()
		controller._production_window.select_recipe(step[0]);await frames()
		if not await tap(_pressing("_craft_requested"),"제작 of %s" % step[0]):return false
		for _page: int in 3:
			var accept: Control=_pressing("_accept")
			if accept!=null and not await tap(accept,"the craft confirmation"):return false
		await frames()
		if not ck(_uid_of(step[1])!="" and _uid_of(step[2])=="" and _uid_of(step[3])=="","#%d is made from the emblem and the 뱃지 (%s)" % [step[1],str(h.message_label.text)]):return false
		_title(step[4],"#%d" % step[1])
	h._close_workspace();await CALM.wait(self)
	return true

func _title(id: int, label: String) -> void:
	w.item_appellation523._checked_ms=-100000
	var active: Dictionary=w.item_appellation523.active()
	ck(int(active.get("id",0))==id and not str(active.get("name","")).is_empty(),"%s gives its 호칭: %s" % [label,str(active)])
