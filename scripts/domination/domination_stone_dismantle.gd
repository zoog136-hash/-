extends RefCounted
## A live inventory transaction, separate from the startup model producers.
## Read the world-owned stone contract and every lock again at checkout.
const RETIRED=preload("res://scripts/loot/retired_enhancement_items523.gd")
const Supply=preload("res://scripts/loot/patch523_item_inventory.gd")

## NC 2025-06-18, 지배석 section 4. 523 ItemClass 323853 is the
## engraved material itself, not an event box. Blessing 1 is normal.
const FRAGMENT_ID := 323853
const FRAGMENTS := {3:1, 4:40, 5:400}
const DISMANTLE_MAX := 6

static func fragments_for(info: Dictionary) -> int:
	# The 45 [디펜스] event variants share groups and grades with the
	# normal stones. Only accept the canonical, joinable 523 rows.
	if not str(info.get("name","")).begins_with("[지배석]") or int(info.get("merge_price",0))<=0:return 0
	return int(FRAGMENTS.get(int(info.get("grade",0)),0))

static func quote(runtime: Object, ids: Array) -> Dictionary:
	if runtime==null or runtime.save_blocked:return _fail("지배석 저장을 확인해 주세요")
	if ids.is_empty() or ids.size()>DISMANTLE_MAX:return _fail("지배석을 1~6개 등록하세요")
	var world: Object=runtime._w()
	if world==null or not runtime.available():return _fail("원본 지배석 표가 없습니다")
	var seen: Dictionary={}
	var required: Dictionary={}
	var amount: int=0
	for id: Variant in ids:
		if not id is String or id.is_empty() or seen.has(id) or not world.item_instances.has(id):return _fail("분해 재료를 다시 확인하세요")
		seen[id]=true
		if world._is_instance_equipped(id):return _fail("장착 중인 지배석은 분해할 수 없습니다")
		var name: String=str(world.item_instances[id].get("name",""))
		if world._item_locked(name,id) or world._item_locked(name):return _fail("잠긴 지배석은 분해할 수 없습니다")
		var record: Dictionary=runtime._record_of(id)
		var count: int=fragments_for(runtime.stone_info(record))
		if count==0 or name.is_empty() or record.get("name")!=name or RETIRED.record(record):return _fail("분해할 수 없는 지배석입니다")
		required[name]=int(required.get(name,0))+1
		if int(world.inventory.get(name,0))<required[name]:return _fail("가방의 지배석 수량이 부족합니다")
		amount+=count
	return {"ok":true,"amount":amount,"required":required}

static func commit(runtime: Object, ids: Array) -> Dictionary:
	var checked: Dictionary=quote(runtime,ids)
	if not checked.ok:return checked
	var world: Object=runtime._w()
	var grant: Dictionary={"item_class_id":FRAGMENT_ID,"amount":checked.amount,"bless_raw":1,"enchant":0}
	# The supplier stages the exact native stack and its receipt on detached
	# dictionaries. Debit only selected physical IDs on that same candidate.
	var issued: Dictionary=Supply.stage(world,[grant],{"kind":"domination_stone_dismantle523"})
	if not issued.ok:return issued
	var candidate: Dictionary=issued.overrides
	for id: String in ids:candidate.item_instances.erase(id)
	for name: String in checked.required:
		var left: int=int(candidate.inventory[name])-int(checked.required[name])
		if left==0:candidate.inventory.erase(name)
		else:candidate.inventory[name]=left
	if world._save_game(true,candidate)!=OK:return _fail("분해 결과 저장 실패 · 지배석 보존")
	world.inventory=candidate.inventory
	world.item_instances=candidate.item_instances
	Supply.note_committed_acquisitions(world,issued.acquired_classes)
	world.hud.refresh_inventory(world.inventory)
	world.publish_bag_change_hud("domination_stone_dismantle.commit")
	return {"ok":true,"amount":checked.amount,"item_class_id":FRAGMENT_ID}

static func _fail(message: String) -> Dictionary:
	return {"ok":false,"error":message}
