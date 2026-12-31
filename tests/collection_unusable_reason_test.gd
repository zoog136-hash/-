extends SceneTree
## Phone 2026-12-08: 아이템 컬렉션 → 던전 → "또 다른 균열" said
## "등록할 아이템이 없습니다: 이계의 파편 x5000" with the item in the bag and
## no reason. Synthetic bag (no original files): every way a same-named bag
## item is skipped now names itself, and the cheap bag index behind the red
## dot / row "possible" mark skips locked stacks like registration does.
const BOOK=preload("res://scripts/collections/item_book523_runtime.gd")
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
var checks: int=0
var failures: Array[String]=[]

class Host extends Node:
	var inventory: Dictionary={}
	var item_instances: Dictionary={}
	var equipped_items: Dictionary={}
	var locks: Dictionary={}
	func _catalog_item_from_source_id(source_id: String) -> Dictionary:
		if source_id=="m523:item:400":return {"name":"마족의 검 (각인) · 원본#400","source_m_native_item":true,"source_item_class_id":400,"source_bless_raw":1}
		if source_id=="m523:item:500":return {"name":"해적의 갑옷 · 원본#500","source_m_native_item":true,"source_item_class_id":500,"source_bless_raw":1}
		if source_id=="m523:item:100":return {"name":"이계의 파편","source_m_native_item":true,"source_item_class_id":100,"source_bless_raw":1}
		return {}
	func _item_locked(item_name: String, instance_id: String="") -> bool:
		return bool(locks.get(item_name+("@@@"+instance_id if not instance_id.is_empty() else ""),false))

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("COLLECTION_UNUSABLE_REASON_FAIL: ",label)
	return ok

func _initialize() -> void:
	_run.call_deferred()

func _native(id: int, bless: int=1) -> Dictionary:
	return {"name":"이계의 파편","source_m_native_item":true,"source_item_class_id":id,"source_bless_raw":bless}

func _run() -> void:
	var host:=Host.new()
	root.add_child(host)
	var book=BOOK.new()
	book.world=host
	var option: Dictionary={"item_class_id":100,"enchant":0,"bless":1,"amount":5000}
	# Another ItemClass of the same visible name (plain key and stack).
	host.inventory={"이계의 파편 · 원본#200":5000}
	var reasons: Array[String]=book._unusable_reasons(option)
	check(reasons.has("같은 이름의 다른 아이템입니다 (원본#200, 필요 원본#100)"),"a plain count of another ItemClass is named: "+str(reasons))
	host.inventory={}
	host.item_instances={"7":{"name":"이계의 파편 · 원본#300","level":0,"record":_native(300)}}
	reasons=book._unusable_reasons(option)
	check(reasons.has("같은 이름의 다른 아이템입니다 (원본#300, 필요 원본#100)"),"a stack of another ItemClass is named: "+str(reasons))
	# An old record that never became an original item.
	host.item_instances={"8":{"name":"이계의 파편","level":0,"record":{"name":"이계의 파편","source":"inven","sourceId":"182244"}}}
	reasons=book._unusable_reasons(option)
	check(reasons.size()==1 and reasons[0].begins_with("원본 아이템으로 확인되지 않은 옛 아이템"),"an old unproven record is named: "+str(reasons))
	# Locked and other-bless stacks of the wanted ItemClass.
	host.item_instances={"9":{"name":"이계의 파편","level":0,STACK.RECEIPT:{},STACK.QUANTITY:5000,"record":_native(100)}}
	host.locks={"이계의 파편@@@9":true}
	reasons=book._unusable_reasons(option)
	check(reasons==["잠긴 아이템입니다"],"a locked stack is named: "+str(reasons))
	host.locks={}
	host.item_instances={"10":{"name":"이계의 파편 · 축복","level":0,"record":_native(100,2)}}
	reasons=book._unusable_reasons(option)
	check(reasons==["축복 상태가 다릅니다"],"another bless is named: "+str(reasons))
	# Cheap index (red dot, row "possible"): a locked stack is not counted.
	host.item_instances={"9":{"name":"이계의 파편","level":0,STACK.RECEIPT:{},STACK.QUANTITY:5000,"record":_native(100)}}
	host.locks={"이계의 파편@@@9":true}
	book._index_bag()
	check(not book._bag.has(100),"a locked stack is not offered by the cheap bag index: "+str(book._bag))
	host.locks={}
	book._index_bag()
	check(book._bag.has(100) and int(book._bag[100][0].amount)==5000,"an unlocked stack is offered: "+str(book._bag))
	host.inventory={"이계의 파편 · 원본#100":40}
	host.item_instances={}
	host.locks={"이계의 파편 · 원본#100":true}
	book._index_bag()
	check(not book._bag.has(100),"a locked plain count is not offered")
	# The original's 각인 copy is another ItemClass: the refusal says which is
	# needed, and neither the row mark nor the red dot offers the held one.
	host.inventory={}
	host.locks={}
	for wanted: Array in [[400,"마족의 검 · 원본#401",401,"각인된 같은 이름의 아이템이 필요합니다"],[500,"해적의 갑옷 (각인) · 원본#501",501,"각인되지 않은 같은 이름의 아이템이 필요합니다"]]:
		var record: Dictionary=_native(int(wanted[2]))
		record.name=wanted[1]
		host.item_instances={"11":{"name":wanted[1],"level":7,"record":record}}
		reasons=book._unusable_reasons({"item_class_id":wanted[0],"enchant":7,"bless":1,"amount":1})
		check(reasons==[wanted[3]],"the other 각인 state is named: "+str(reasons))
		book._index_bag()
		check(book._cheap_option({"id":"1","items":[{"item_class_id":wanted[0],"enchant":7,"bless":1,"amount":1}]}).is_empty(),"the other 각인 state is not offered")
	host.queue_free()
	print("COLLECTION_UNUSABLE_REASON_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
