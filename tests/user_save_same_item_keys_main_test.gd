extends SceneTree
## The user's real save (OTA 523.1319, exported 2026-12-08 07:23Z) held the
## same item under two bag keys 14 times ("드래곤의 다이아몬드" 858 beside
## "드래곤의 다이아몬드 · 원본#549" 71 - the 875/71 split the player saw -,
## 축복의 가루 8 + 원본#3732, 퓨어 엘릭서 12 + 원본#4141, 갑옷 마법 주문서 (각인)
## 6 + 원본#6411, 마법서/사신의 서 shop books beside their 원본# keys, ...), a
## "[화폐] 마법인형 제작 코인" 150 beside the wallet's 1000, keys left at 0
## and quickslots on the bare keys. Those bag keys (a subset; not the whole
## save) are written into the save file exactly as that build left them and
## loaded by actual Main with the original 523 pack:
## - every non-equipment pair becomes one 523 key holding the sum;
## - equipment keeps one entry per piece (강철 부츠/장갑 (각인));
## - the coin key joins its wallet; zero keys are gone;
## - quickslots follow the item; held "[원본 보상]" rewards stay held;
## - 이계의 파편 3 is offered to 또 다른 균열 as a partial registration (3).
## Without the pack: SKIPPED (not a pass for the phone scene).
const QA=preload("res://tests/qa_class_selection.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const MIG=preload("res://scripts/loot/legacy_item_migration523.gd")
const BAG: Dictionary={
	"드래곤의 다이아몬드":858,"드래곤의 다이아몬드 · 원본#549":71,
	"축복의 가루":8,"축복의 가루 · 원본#3732":128452,
	"퓨어 엘릭서":12,"퓨어 엘릭서 · 원본#4141":50,
	"갑옷 마법 주문서 (각인)":6,"갑옷 마법 주문서 (각인) · 원본#6411":3,
	"마법서 (라이트)(각인)":2,"마법서 (라이트)(각인) · 원본#177192":2,
	"마법서 (에너지 볼트)(각인)":4,"마법서 (에너지 볼트)(각인) · 원본#177212":1,
	"마법서 (텔레포트)(각인)":6,"마법서 (텔레포트)(각인) · 원본#177222":1,
	"사신의 서 (데스 크리티컬) (각인)":3,"사신의 서 (데스 크리티컬) (각인) · 원본#187814":2,
	"사신의 서 (헬 사이드) (각인)":1,"사신의 서 (헬 사이드) (각인) · 원본#187004":1,
	"강철 부츠 (각인)":1,"강철 부츠 (각인) · 원본#4521":1,
	"[화폐] 마법인형 제작 코인":150,"마법인형 제작 코인":1000,
	"마력의 돌 (각인)":0,"물의 피혁":0,"사신의 서 (데스 스턴) (각인)":0,
	"[원본 보상] [물약-가속] 용기의 물약 (각인)":1,"용기의 물약 (각인) · 원본#335":51,
	"이계의 파편":3}
## bare key -> the 523 key it must join and the expected total.
const MERGED: Dictionary={
	"드래곤의 다이아몬드":["드래곤의 다이아몬드 · 원본#549",929],
	"축복의 가루":["축복의 가루 · 원본#3732",128460],
	"퓨어 엘릭서":["퓨어 엘릭서 · 원본#4141",62],
	"갑옷 마법 주문서 (각인)":["갑옷 마법 주문서 (각인) · 원본#6411",9],
	"마법서 (라이트)(각인)":["마법서 (라이트)(각인) · 원본#177192",4],
	"마법서 (에너지 볼트)(각인)":["마법서 (에너지 볼트)(각인) · 원본#177212",5],
	"마법서 (텔레포트)(각인)":["마법서 (텔레포트)(각인) · 원본#177222",7],
	"사신의 서 (데스 크리티컬) (각인)":["사신의 서 (데스 크리티컬) (각인) · 원본#187814",5],
	"사신의 서 (헬 사이드) (각인)":["사신의 서 (헬 사이드) (각인) · 원본#187004",2],
	"이계의 파편":["이계의 파편 · 원본#182244",3]}
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func _initialize() -> void:_run.call_deferred()

func ck(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("USER_SAVE_SAME_ITEM_FAIL ",label)
	return ok

func finish(skipped: bool=false) -> void:
	print("USER_SAVE_SAME_ITEM_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence,"skipped":skipped}))
	quit(0 if failures.is_empty() else 1)

func _run() -> void:
	if SOURCE.not_installed():
		print("USER_SAVE_SAME_ITEM SKIPPED: run with --source523-pack=<root>")
		finish(true)
		return
	var w: Node=load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer=-100000
	if not ck(QA.enter_game(w),"actual Main entry"):
		finish();return
	w.field_population.set_process(false); w.player.set_physics_process(false); w.player.auto_enabled=false
	# Keep the actual installed identity beside the merge result: a declared
	# different ItemClass must not be merged just because its label is equal.
	var armor: String="갑옷 마법 주문서 (각인)"
	var armor_record: Dictionary=w._find_catalog_item_record(armor)
	var armor_fields: Dictionary={}
	for field: String in ["name","source","sourceId","source_item_class_id","source_snapshot","source_m_native_item","slot","source_bless_raw","bless_state"]:
		if armor_record.has(field):armor_fields[field]=armor_record[field]
	var armor_original: Dictionary=SOURCE.row("ItemClass",int(armor_record.get("source_item_class_id",0)))
	var armor_index: Dictionary=MIG.name_index(w)
	evidence["armor_identity"]={"bare":armor_fields,"original_id":armor_original.get("ID",0),"original_name":armor_original.get("Name",""),"native_name":w._catalog_item_from_source_id("m523:item:6411").get("name",""),"same_name_ids":armor_index.get(MIG.normalize(armor),[]),"is_legacy":MIG.is_legacy(w,armor),"native_twin_id":MIG.native_twin_id(w,armor),"resolution":MIG.resolve(w,armor_index,armor)}
	if w.death_recovery.blocked(): w.death_recovery.resurrect()
	for id: String in ["30364"]:
		w.item_book523.state.registered.erase(id)
		if w.item_book523.state.get("partial") is Dictionary:w.item_book523.state.partial.erase(id)
	w.inventory={}; w.item_instances={}
	w.legacy_item_marker={"schema":MIG.SCHEMA,"migrated_count":0,"unmatched_count":0,"migrated":[],"unmatched":[],"deleted":[],"backup":""}
	if not ck(w._save_game(true)==OK,"a clean save to edit"):
		finish();return
	var path: String=w.save_path()
	var data: Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not ck(data is Dictionary,"readable save"):
		finish();return
	data["inventory"]=BAG.duplicate()
	data["item_instances"]={}
	var slots: Array=data.get("quickslots",[]) if data.get("quickslots") is Array else []
	if slots.size()>=3:
		slots[0]={"kind":"item","id":"드래곤의 다이아몬드"}
		slots[1]={"kind":"item","id":"드래곤의 다이아몬드 · 원본#549"}
		slots[2]={"kind":"item","id":"[화폐] 마법인형 제작 코인"}
	data["quickslots"]=slots
	var file:=FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	w.inventory={}; w.item_instances={}
	w._load_game(true)
	w._refresh_inventory_hud(true)
	var after: Dictionary={}
	for key: Variant in w.inventory:
		if BAG.has(str(key)) or str(key).contains("원본#") or str(key)=="마법인형 제작 코인":after[str(key)]=int(w.inventory[key])
	evidence["after"]=after
	for bare: String in MERGED:
		var target: String=str(MERGED[bare][0])
		ck(not w.inventory.has(bare) and int(w.inventory.get(target,0))==int(MERGED[bare][1]),"%s joins %s: %d (%s)" % [bare,target,int(w.inventory.get(target,0)),str(w.inventory.get(bare,"gone"))])
	ck(w.inventory.has("강철 부츠 (각인)") or w.item_instances.values().any(func(e: Variant) -> bool: return e is Dictionary and str(e.get("name","")).begins_with("강철 부츠 (각인)")),"equipment keeps its pieces")
	ck(not w.inventory.has("[화폐] 마법인형 제작 코인") and int(w.inventory.get("마법인형 제작 코인",0))==1150,"the coin key joins its wallet: %s" % str(w.inventory.get("마법인형 제작 코인",0)))
	for zero: String in ["마력의 돌 (각인)","물의 피혁","사신의 서 (데스 스턴) (각인)"]:
		ck(not w.inventory.has(zero),"the empty key %s is gone" % zero)
	ck(int(w.inventory.get("[원본 보상] [물약-가속] 용기의 물약 (각인)",0))==1,"a held quest reward stays held")
	if w.quickslots.size()>=3:
		evidence["quickslots"]=[w.quickslots[0],w.quickslots[1],w.quickslots[2]]
		ck(str(w.quickslots[0].get("id",""))=="드래곤의 다이아몬드 · 원본#549","the bare-key quickslot follows the item: "+str(w.quickslots[0]))
		ck(str(w.quickslots[2].get("id",""))=="마법인형 제작 코인","the coin quickslot follows the wallet: "+str(w.quickslots[2]))
	ck(w.patch523_owner_state_problem.is_empty(),"bag ownership validates: "+str(w.patch523_owner_state_problem))
	ck(w._save_game(true)==OK,"the tidied bag saves")
	# 이계의 파편 3: a partial registration of 또 다른 균열 is offered.
	w.item_book523._bag_valid=false
	var quote: Dictionary=w.item_book523.quote("30364","83224")
	evidence["shard_quote"]=str(quote.get("message",""))
	ck(quote.get("ok",false) and int(quote.get("count",0))==3,"또 다른 균열 offers the 3 held: "+str(quote.get("message","")))
	w.queue_free()
	await process_frame
	finish()
