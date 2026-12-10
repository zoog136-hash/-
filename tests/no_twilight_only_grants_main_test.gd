extends SceneTree
## Coordinator 2026-12-08 (user principle "원본대로, 자체 데이터 경로 없음"):
## no grant path may put a TWILIGHT-only bare item (legacy_item_migration523
## .is_legacy) or a bare-name key of a 523 item into the bag. Original 523
## pack, actual Main, a fresh profile, each changed path exercised:
## 1. the new character's starter bag holds only 523 keys;
## 2. NPC merchants (source523_shop_runtime): every sellable row quotes a 523
##    key or the 523 supplier, never a bare Inven name row that is exactly the
##    sold ItemClass; buying 장검 (각인) #929 lands "장검 (각인) · 원본#929";
## 3. cash boxes (source523_cash_packages): no box entry resolves to a bare
##    Inven name row that is exactly a 523 item with a supplier route; opening
##    a box entry 기사단의 투구 (각인) #215724 lands "… · 원본#215724";
## 4. monster drops (loot_drop.roll_detailed): the pre-November tables and the
##    base508 membership roll grant nothing, even when forced on;
## 5. local TWILIGHT crafting (local_crafting) refuses every recipe;
## 6. the retired L1J vendor path (World._buy_reviewed_shop_item, its HUD
##    signal and the addon) is gone, so nothing can grant through it. (Skill books/reagents: the original-only session's own PR.)
## Without the pack: SKIPPED (not a pass for the phone scene).
const QA=preload("res://tests/qa_class_selection.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const MIG=preload("res://scripts/loot/legacy_item_migration523.gd")
const EXACT=preload("res://scripts/loot/exact523_grant_key.gd")
const CASH=preload("res://scripts/shop/source523_cash_packages.gd")
const LOOT=preload("res://scripts/loot_drop.gd")
const LOCAL_CRAFT=preload("res://scripts/crafting/local_crafting.gd")
const SUFFIX: String=" · 원본#"
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func _initialize() -> void:_run.call_deferred()

func ck(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("NO_TWILIGHT_ONLY_GRANTS_FAIL ",label)
	return ok

func finish(skipped: bool=false) -> void:
	print("NO_TWILIGHT_ONLY_GRANTS_RESULT ",JSON.stringify({"checks":checks,"failures":failures.slice(0,40),"failure_count":failures.size(),"evidence":evidence,"skipped":skipped}))
	quit(0 if failures.is_empty() else 1)

## A bare (non-523) bag key the policy forbids: a pre-November legacy key, a
## bare key of a 523 item (exact523_grant_key), or an Inven name row whose
## sourceId is the 523 ItemClass of the same name.
func forbidden(w: Node,key: String) -> String:
	if key.contains(SUFFIX):return ""
	if MIG.is_legacy(w,key):return "legacy"
	if EXACT.item_class_id(w,key)>0:return "bare_523"
	if inven_twin(w,key)>0:return "bare_inven_twin"
	return ""

## The 523 ItemClass a bare Inven name row is exactly (sourceId and name), or 0.
func inven_twin(w: Node,key: String) -> int:
	if key.contains(SUFFIX):return 0
	var row: Dictionary=w._find_catalog_item_record(key)
	var id: String=str(row.get("sourceId",""))
	if row.get("source")!="inven" or not id.is_valid_int():return 0
	var native: String=str(w._catalog_item_from_source_id("m523:item:"+id).get("name",""))
	if native.contains(SUFFIX) and MIG.normalize(native.substr(0,native.rfind(SUFFIX)))==MIG.normalize(key):return int(id)
	return 0

func new_keys(w: Node,before: Dictionary) -> Array:
	var out: Array=[]
	for key: String in w.inventory:
		if int(w.inventory[key])>int(before.get(key,0)):out.append(key)
	return out

func _run() -> void:
	if SOURCE.not_installed():
		print("NO_TWILIGHT_ONLY_GRANTS SKIPPED: run with --source523-pack=<root>")
		finish(true)
		return
	var w: Node=load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer=-100000
	if not ck(QA.enter_game(w),"actual Main entry (new game)"):
		finish();return
	w.field_population.set_process(false); w.player.set_physics_process(false); w.player.auto_enabled=false
	# 1. Starter bag.
	var starter: Array=[]
	for key: String in w.inventory:
		if not forbidden(w,key).is_empty():starter.append([key,forbidden(w,key)])
	evidence["starter_keys"]=w.inventory.keys()
	ck(not w.inventory.is_empty() and starter.is_empty(),"starter bag holds only 523 keys: "+str(starter))
	# 2. NPC merchants.
	w.level=99; w.gold=2000000000
	var shop: Object=w.source_shop
	var sellable: int=0; var bad_quotes: Array=[]; var ammo: Array=[]; var sword_offer: int=-1; var supply_rows: Array=[]
	for row: Dictionary in shop.catalog.rows("MerchantGoods"):
		if int(row.get("DialogActionTypeID",0))!=1:continue
		var q: Dictionary=shop.quote_merchant(int(row.ID),1)
		if not q.get("ok",false):continue
		sellable+=1
		var name: String=str(q.get("name",""))
		if q.goods[0].get("native_supply",false):
			supply_rows.append(int(row.ID))
			if int(row.ItemClassID)==929 and int(row.get("ItemBlessCodeID",1))==1 and sword_offer<0:sword_offer=int(row.ID)
			continue
		var why: String=forbidden(w,name)
		if not why.is_empty():bad_quotes.append([int(row.ID),int(row.ItemClassID),name,why])
		elif not name.contains(SUFFIX) and str(w._find_catalog_item_record(name).get("source",""))=="twilight-shop523-ammo" and not ammo.has(name):ammo.append(name)
	evidence["merchant"]={"sellable":sellable,"native_supply_rows":supply_rows,"bad":bad_quotes.size(),"bad_rows":bad_quotes.slice(0,12),"ammo_bare_keys":ammo}
	ck(sellable>100,"NPC merchant rows are sellable: %d" % sellable)
	ck(bad_quotes.is_empty(),"no merchant row sells a legacy / bare 523 key: %d %s" % [bad_quotes.size(),str(bad_quotes.slice(0,6))])
	if ck(sword_offer>0,"a merchant sells 장검 (각인) #929 through the 523 supplier"):
		var before: Dictionary=w.inventory.duplicate(true)
		var bought: Dictionary=shop.buy_merchant(sword_offer,1,1)
		var added: Array=new_keys(w,before)
		evidence["sword_purchase"]={"ok":bought.get("ok",false),"reason":str(bought.get("reason","")),"added":added}
		ck(bought.get("ok",false) and added==["장검 (각인) · 원본#929"],"the purchase lands only the 523 key: "+str(evidence.sword_purchase))
		ck(not w.inventory.has("장검 (각인)"),"no bare 장검 (각인) key")
		var physical: bool=false
		for id: Variant in w.item_instances:
			var entry: Variant=w.item_instances[id]
			if entry is Dictionary and entry.get("name")=="장검 (각인) · 원본#929" and int(entry.get("level",-1))==0:physical=true
		ck(physical,"the sword is a +0 physical 523 instance")
	# 3. Cash boxes.
	var seen: Dictionary={}; var stack: Array=[]; var cash_bad: Array=[]; var entries: int=0; var box_for_helm: String=""
	for key: String in shop._bindings:
		if key.begins_with("4:") and CASH.is_package(int(key.substr(2))):stack.append(int(key.substr(2)))
	while not stack.is_empty():
		var id: int=stack.pop_back()
		if seen.has(id):continue
		seen[id]=true
		var spec: Dictionary=CASH.definition(id)
		for e: Dictionary in spec.get("entries",[]):
			var eid: int=int(e.item_class_id)
			stack.append(eid)
			if spec.get("kind")=="gotcha":continue
			entries+=1
			if eid==215724 and box_for_helm.is_empty() and shop._bindings.has("4:%d" % id):box_for_helm=str(shop._bindings["4:%d" % id].get("name",""))
			var t: Dictionary=CASH.resolve(w,eid)
			if t.get("kind")!="item":continue
			# The readings this change owns: an Inven row that is exactly the
			# entry's ItemClass with a 523 supplier route, or a bare 523 key.
			if inven_twin(w,str(t.name))==eid and (not CASH.native_equipment(w,eid).is_empty() or not CASH.native_record(w,eid).is_empty()):cash_bad.append([eid,str(t.name)])
			elif EXACT.item_class_id(w,str(t.name))>0:cash_bad.append([eid,str(t.name)])
	evidence["cash"]={"entries":entries,"bad":cash_bad.size(),"bad_rows":cash_bad.slice(0,12),"helm_box":box_for_helm}
	ck(entries>1000,"cash box entries walked: %d" % entries)
	ck(cash_bad.is_empty(),"no box entry with a 523 supplier route resolves to a bare key: %d %s" % [cash_bad.size(),str(cash_bad.slice(0,6))])
	if ck(not box_for_helm.is_empty(),"a box holds 기사단의 투구 (각인) #215724"):
		w.inventory[box_for_helm]=int(w.inventory.get(box_for_helm,0))+1
		var before: Dictionary=w.inventory.duplicate(true)
		var opened: Dictionary=CASH.open(w,box_for_helm,[{"item_class_id":215724,"amount":1}])
		var added: Array=new_keys(w,before)
		evidence["helm_box_open"]={"ok":opened.get("ok",false),"reason":str(opened.get("reason","")),"added":added}
		ck(opened.get("ok",false) and added==["기사단의 투구 (각인) · 원본#215724"],"the box lands only the 523 key: "+str(evidence.helm_box_open))
		ck(not w.inventory.has("기사단의 투구 (각인)"),"no bare 기사단의 투구 (각인) key")
	# 4. Monster drops without a 523 identity.
	var catalog: Dictionary=w.loot_catalog.duplicate()
	catalog["legacy_drops_allowed"]=true
	var rng:=RandomNumberGenerator.new(); rng.seed=5230
	var legacy_drops: Array=[]
	var base508: Dictionary={"kind":"base508_npc_drop_identity","source_npc_id":45000,"source_sprite_id":1,"pack_root":""}
	for kill: int in 400:
		for identity: Dictionary in [{},base508]:
			for entry: Dictionary in LOOT.roll_detailed(["HP 물약"],kill%2==0,catalog,rng,"고블린",identity):legacy_drops.append(str(entry.get("item_name","")))
	evidence["legacy_drops"]=legacy_drops.slice(0,10)
	ck(legacy_drops.is_empty(),"no pre-November / base508 drop roll grants anything: "+str(legacy_drops.slice(0,6)))
	# 5. Local TWILIGHT crafting.
	var inv: Dictionary={"HP 물약":10,"강력 HP 물약":3}
	var crafted: Array=[]
	for id: String in ["hp_mid","hp_blessed"]:
		if LOCAL_CRAFT.quote(id,1,inv,100000,w.loot_catalog,{},0,9999).get("ok",false):crafted.append(id)
	var forged: Dictionary=LOCAL_CRAFT.execute({"ok":true,"output":"강력 HP 물약","output_count":1,"gold":120,"materials":{"HP 물약":3},"batch":1},inv,1000)
	ck(crafted.is_empty() and not forged.get("ok",false) and inv=={"HP 물약":10,"강력 HP 물약":3},"local crafting grants nothing: %s %s" % [str(crafted),str(inv)])
	# 6. Retired L1J vendor.
	var bag: Dictionary=w.inventory.duplicate(true); var gold: int=w.gold
	ck(not w.has_method("_buy_reviewed_shop_item") and not w.hud.has_signal("reviewed_shop_buy_requested") and not FileAccess.file_exists("res://addons/twilight_l1j/twilight_reviewed_shops.gd"),"the retired L1J vendor path is removed (nothing can grant through it)")
	ck(w.inventory==bag and w.gold==gold,"the bag and adena are untouched")
	# The whole bag after every exercised path.
	var final_bad: Array=[]
	for key: String in w.inventory:
		if not forbidden(w,key).is_empty() and key!=box_for_helm:final_bad.append([key,forbidden(w,key)])
	evidence["final_bag_bad"]=final_bad
	ck(final_bad.is_empty(),"no forbidden key in the bag after all paths: "+str(final_bad))
	w.queue_free()
	await process_frame
	finish()
