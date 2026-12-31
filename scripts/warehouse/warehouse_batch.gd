extends RefCounted
## 모두 맡기기 / 모두 찾기: every listed row in one candidate and one save.
##
## Moving rows one by one wrote the whole save once per move: ~10,000 units
## froze the game for seconds, and closing it midway left half of the rows moved.
## Here the bag and the warehouse change together or not at all. Whole physical
## entries travel untouched (same ID, receipt, enhancement). When a withdrawal
## reaches the weight limit inside a stack, the part that still fits is split
## off in a second save, as the single transfer does.
## The rules of each row are the single transfer's own (world._warehouse_refusal).
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const AWAKENING = preload("res://scripts/cards/source_awakening_items.gd")
const VAULT = preload("res://scripts/warehouse/local_warehouse.gd")
const OVERWEIGHT := "소지 무게 한도를 초과합니다"
const QUEST_PREFIX := "[원본 보상] "

var world: Node
var deposit: bool
var inventory: Dictionary
var instances: Dictionary
var store: RefCounted
var ids_by_name: Dictionary = {}
var units: int = 0
var moves: Array[Dictionary] = []
var native: bool = false
var split: Dictionary = {}
var reason: String = ""
var locked: int = 0

## Moves rows of `listing` from `start` on. `next` is the first row not handled
## here: a quest-held or awakening row keeps its own single transfer. A refused
## row ends the batch (`stopped_at`) after the rows before it were saved.
static func move(world_node: Node, listing: Array, start: int, direction: String) -> Dictionary:
	var result: Dictionary = {"next":start,"moved":0,"stopped_at":""}
	if not world_node.has_method("_warehouse_refusal"): return result
	if world_node.death_recovery.blocked(): result.stopped_at = str(listing[start].get("name","")); return result
	if world_node.autosave_pending():
		result.stopped_at = str(listing[start].get("name",""))
		world_node.hud.show_message("저장 처리 중 · 창고 이동은 실행하지 않았습니다. 완료 후 다시 눌러 주세요.")
		return result
	var batch = new()
	batch._begin(world_node, direction == "deposit")
	while result.next < listing.size():
		var row: Dictionary = listing[result.next]
		if batch._locked(row):
			# A locked item stays where it is; it must not hold back the rest.
			batch.locked += 1
			result.next += 1
			continue
		if batch._own_transfer(row): break
		if not batch._stage(row):
			result.stopped_at = str(row.get("name",""))
			break
		result.next += 1
	var saved: String = batch._commit()
	if not saved.is_empty():
		batch.reason = saved
		result.next = start
		result.stopped_at = str(listing[start].get("name",""))
	else:
		result.moved = batch.moves.size()
	if not result.stopped_at.is_empty() and not batch.reason.is_empty(): world_node.hud.show_message(batch.reason)
	return result

## The whole of `listing` asked again before anything moves (the cart): the
## first row that would be refused and why, or {}. Nothing is changed: the rows
## are staged on copies, one after the other, so weight and stock add up.
static func refusal(world_node: Node, listing: Array, direction: String) -> Dictionary:
	if listing.is_empty(): return {}
	if world_node.death_recovery.blocked(): return {"row":listing[0],"reason":"지금은 창고를 이용할 수 없습니다"}
	if world_node.autosave_pending(): return {"row":listing[0],"reason":"저장 처리 중입니다. 잠시 후 다시 눌러 주세요"}
	var batch = new()
	batch._begin(world_node, direction == "deposit")
	for row: Dictionary in listing:
		var problem: String = batch._row_problem(row)
		if not problem.is_empty(): return {"row":row,"reason":problem}
	return {}

func _row_problem(row: Dictionary) -> String:
	if _locked(row): return "잠긴 아이템은 이동할 수 없습니다"
	var item: String = str(row.get("name",""))
	var id: String = str(row.get("instance_id",""))
	var wanted: int = int(row.get("count",1))
	if wanted < 1 or int(_counts().get(item,0)) < wanted: return "수량이 부족합니다"
	if item.begins_with(QUEST_PREFIX):
		# One row can stand for several rewards: its own owner counts them.
		var held: Script = preload("res://scripts/quests/quest_held_trade523.gd")
		var quote: Dictionary = held.quote(world,item,id,1,true)
		return "" if deposit and quote.get("ok",false) else str(quote.get("reason",held.NO_TRADE))
	var entry: Dictionary = _source().get(id,{})
	if not id.is_empty() and entry.get("name") != item: return "더 이상 가지고 있지 않습니다" if deposit else "더 이상 창고에 없습니다"
	var kept: int = int(STACK.proof_entry(entry,id).get("remaining",0)) if entry.has(STACK.RECEIPT) else wanted
	if kept < wanted: return "수량이 부족합니다"
	reason = ""
	var fit: int = _fitting(item,wanted)
	if fit < wanted: return VAULT.overweight(fit) if reason == OVERWEIGHT else reason
	if not _own_transfer(row):
		reason = ""
		return "" if _stage(row) else (reason if not reason.is_empty() else "이동할 수 없습니다")
	var refused: String = world._warehouse_refusal(item,"deposit" if deposit else "withdraw",id)
	if not refused.is_empty(): return refused
	if deposit and world._is_instance_equipped(id): return "장착을 해제한 뒤 보관하세요"
	if entry.has(STACK.RECEIPT):
		if entry.has(STACK.TOKEN_RANK) or deposit and not STACK.warehouse_storable(STACK.proof_entry(entry,id)): return "원본 보관 제한·장착 조건 미충족"
	elif deposit and not AWAKENING.storage_allowed(item,world._warehouse_row_record(item,"deposit",id),_same_name(item)): return "창고 보관이 불가능한 원본 아이템입니다"
	_count(item,wanted)
	return ""

func _begin(world_node: Node, is_deposit: bool) -> void:
	world = world_node
	deposit = is_deposit
	world._sync_item_instances()
	# New tables that share every entry: a move never edits an entry in place.
	inventory = world.inventory.duplicate()
	instances = world.item_instances.duplicate()
	store = world.LOCAL_WAREHOUSE.new()
	store.stacks = world.warehouse.stacks.duplicate()
	store.instances = world.warehouse.instances.duplicate()
	units = world._inventory_weight_units()
	var source: Dictionary = _source()
	for id: String in source:
		var key: String = str(source[id].get("name",""))
		if not ids_by_name.has(key): ids_by_name[key] = []
		ids_by_name[key].append(id)

func _source() -> Dictionary: return instances if deposit else store.instances
func _target() -> Dictionary: return store.instances if deposit else instances
func _counts() -> Dictionary: return inventory if deposit else store.stacks

func _same_name(item: String) -> Dictionary:
	var source: Dictionary = _source()
	var found: Dictionary = {}
	for id: String in ids_by_name.get(item,[]):
		if source.has(id): found[id] = source[id]
	return found

func _receipts(same: Dictionary) -> bool:
	for id: String in same:
		if same[id].has(STACK.RECEIPT): return true
	return false

func _own_transfer(row: Dictionary) -> bool:
	var item: String = str(row.get("name",""))
	if item.begins_with(QUEST_PREFIX): return true
	var same: Dictionary = _same_name(item)
	var id: String = str(row.get("instance_id",""))
	# A part of a physical stack is split off by its own transfer.
	if same.has(id) and same[id].has(STACK.RECEIPT) and int(row.get("count",1)) < int(STACK.proof_entry(same[id],id).get("remaining",0)): return true
	return not _receipts(same) and AWAKENING.has_physical_item(item, same)

func _locked(row: Dictionary) -> bool:
	var item: String = str(row.get("name",""))
	return world._item_locked(item) or world._item_locked(item,str(row.get("instance_id","")))

func _refuse(text: String) -> bool:
	reason = text
	return false

## How many of `wanted` the destination takes.
func _fitting(item: String, wanted: int) -> int:
	var fit: int = wanted
	if deposit:
		fit = mini(fit, store.MAX_STORED-int(store.stacks.get(item,0)))
		if fit < wanted: reason = "기존 창고 저장 수량 한도 초과"
	else:
		var each: int = world.carried_weight.unit(item,world.item_weight_index)
		var room: int = world._carrying_capacity()*world.carried_weight.scale-units
		@warning_ignore("integer_division")
		if room < 0: fit = 0
		elif each > 0: fit = mini(fit, room/each)
		if fit < wanted: reason = OVERWEIGHT
		var countable: int = store.MAX_STORED-int(inventory.get(item,0))
		if countable < fit:
			fit = countable
			reason = "소지 수량 한도 초과"
		if item == world.titles.source.powder_record.get("name",""):
			var most: int = int(world.titles.source.powder_record.source_item_row.MaxStackAmount)-int(inventory.get(item,0))
			if most < fit:
				fit = maxi(0,most)
				reason = "상급 축복의 가루 최대 소지 수량을 초과합니다."
	return maxi(0,fit)

func _count(item: String, amount: int) -> void:
	var from: Dictionary = _counts()
	var to: Dictionary = store.stacks if deposit else inventory
	from[item] = int(from[item])-amount
	if int(from[item]) == 0: from.erase(item)
	to[item] = int(to.get(item,0))+amount
	units += (-amount if deposit else amount)*world.carried_weight.unit(item,world.item_weight_index)

func _stage(row: Dictionary) -> bool:
	var item: String = str(row.get("name",""))
	var id: String = str(row.get("instance_id",""))
	var refusal: String = world._warehouse_refusal(item,"deposit" if deposit else "withdraw",id)
	if not refusal.is_empty(): return _refuse(refusal)
	var same: Dictionary = _same_name(item)
	var owns_receipts: bool = _receipts(same)
	if not id.is_empty():
		if not same.has(id) or _target().has(id) or int(_counts().get(item,0)) < 1 or (deposit and world._is_instance_equipped(id)):
			return _refuse("장착 중인 장비 또는 존재하지 않는 장비는 보관할 수 없습니다" if deposit else "창고 장비 개체 데이터가 일치하지 않습니다")
		if owns_receipts: return _stage_native(item,id,same[id])
		if world._warehouse_row_record(item,"deposit" if deposit else "withdraw",id).is_empty(): return _refuse("창고 아이템 또는 수량이 유효하지 않습니다")
		if deposit and not AWAKENING.storage_allowed(item,world._warehouse_row_record(item,"deposit",id),same):
			return _refuse("창고 보관이 불가능한 원본 아이템입니다")
		if _fitting(item,1) < 1: return false
		_take(item,id,1)
		return true
	var wanted: int = int(row.get("count",1))
	var available: int = int(_counts().get(item,0))
	if owns_receipts: available = STACK.warehouse_legacy_quantity(world,item,available,_source(),same.keys(),deposit)
	# A stack drunk from since the list was drawn (AUTO potions) stores what is left.
	if deposit and available > 0: wanted = mini(wanted,available)
	if wanted < 1 or available < wanted: return _refuse("창고 아이템 또는 수량이 유효하지 않습니다")
	var record: Dictionary = world._warehouse_row_record(item,"deposit" if deposit else "withdraw",id)
	if record.is_empty() and not item in world.inventory_automation.maintenance.WALLET_ONLY: return _refuse("창고 아이템 또는 수량이 유효하지 않습니다")
	if deposit and not owns_receipts and not AWAKENING.storage_allowed(item,record,same):
		return _refuse("창고 보관이 불가능한 원본 아이템입니다")
	var amount: int = _fitting(item,wanted)
	if amount < 1: return false
	if world._needs_physical_item(record):
		# Older saves keep some gear by name only; the warehouse owner decides
		# which units those are.
		var moved: Dictionary
		if deposit: moved = store.store(item,amount,"",inventory,instances,world.equipped_items,true)
		else: moved = store.retrieve(item,amount,"",inventory,instances,true,units,world._carrying_capacity()*world.carried_weight.scale,world.carried_weight.unit(item,world.item_weight_index))
		if not moved.get("ok",false): return _refuse(str(moved.get("reason","창고 이용에 실패했습니다")))
		units += (-amount if deposit else amount)*world.carried_weight.unit(item,world.item_weight_index)
	else:
		_count(item,amount)
	moves.append({"name":item,"quantity":amount,"id":""})
	return amount == wanted

func _take(item: String, id: String, amount: int) -> void:
	_target()[id] = _source()[id]
	_source().erase(id)
	_count(item,amount)
	moves.append({"name":item,"quantity":amount,"id":id})

func _stage_native(item: String, id: String, entry: Dictionary) -> bool:
	if STACK.busy or world.quest_service.save_blocked or not str(world.patch523_owner_state_problem).is_empty():
		return _refuse("원본 창고 거래 저장 보호 중")
	var owned: Dictionary = STACK.proof_entry(entry,id)
	if owned.is_empty() or entry.has(STACK.TOKEN_RANK) or owned.record.get("name") != item \
			or int(_counts().get(item,0)) < int(owned.remaining): return _refuse("이동할 실제 원본 묶음 개체를 선택하세요")
	if deposit and not STACK.warehouse_storable(owned): return _refuse("원본 보관 제한·장착 조건 미충족")
	var whole: int = int(owned.remaining)
	var amount: int = _fitting(item,whole)
	if amount < 1: return false
	if amount == whole:
		native = true
		_take(item,id,whole)
		return true
	split = {"name":item,"id":id,"quantity":amount}
	return false

## The entry's own part of a withdrawal the bag can only partly carry.
func _commit_split() -> String:
	var item: String = split.name
	var state: Dictionary = {"inventory":world.inventory.duplicate(),"item_instances":world.item_instances.duplicate()}
	var stored: Dictionary = {"stacks":world.warehouse.stacks.duplicate(),"instances":world.warehouse.instances.duplicate()}
	var from: Dictionary = state.item_instances if deposit else stored.instances
	var parts: Dictionary = STACK.prepare_partition(world,from[split.id],split.id,int(split.quantity),world.consumable_service.export_state())
	if not parts.get("ok",false): return str(parts.get("message",parts.get("reason","")))
	from[split.id] = parts.parent
	(stored.instances if deposit else state.item_instances)[parts.child_id] = parts.child
	var less: Dictionary = state.inventory if deposit else stored.stacks
	var more: Dictionary = stored.stacks if deposit else state.inventory
	less[item] = int(less[item])-int(split.quantity)
	more[item] = int(more.get(item,0))+int(split.quantity)
	state["warehouse"] = stored
	state["consumable_state"] = parts.consumable_state
	if _save_native(state,"partition_warehouse",split.id) != OK: return _refusal
	_adopt(state)
	world.consumable_service.import_state(parts.consumable_state)
	moves.append({"name":item,"quantity":split.quantity,"id":parts.child_id})
	return ""

## The seal of the physical stack owner (current523_native_stack.gd): any
## number of whole receipts may change sides in one "warehouse_transfer".
## Why the last native save was refused; never empty after a failure.
var _refusal: String = ""

func _save_native(payload: Dictionary, kind: String, parent: String) -> Error:
	_refusal = "창고 저장 대기 중 · 소지품·창고 보존"
	if STACK.busy: return ERR_BUSY
	STACK.busy = true
	STACK._candidate_kind = kind
	STACK._partition_parent = parent
	STACK._candidate = payload.duplicate(true)
	var saved: Error = world._save_game(true,payload)
	STACK._candidate = {}
	STACK._candidate_kind = ""
	STACK._partition_parent = ""
	STACK.busy = false
	if saved != OK: _refusal = STACK.refused_save(world,"원본 창고 저장 실패·결과 미확정 · 정상 저장 불러오기 전 재이동 중지")
	else: world.deferred_save.cancel()
	return saved

func _settle_waters() -> void:
	var waters: Script = world.COUNTED_WATERS
	var came: Dictionary = {}
	for move: Dictionary in moves:
		if not str(move.name).begins_with(waters.LABEL): continue
		var sum: Array = came.get_or_add(move.name,[[],0])
		sum[0].append(str(move.id))
		sum[1] += int(move.quantity)
	for item: String in came: waters.settle(world,item,store.stacks if deposit else inventory,_target(),came[item][0],came[item][1])

func _adopt(payload: Dictionary) -> void:
	world.inventory = payload.inventory
	world.item_instances = payload.item_instances
	world.warehouse.stacks = payload.warehouse.stacks
	world.warehouse.instances = payload.warehouse.instances

## One save, then the live state. "" when it is done.
func _commit() -> String:
	if not moves.is_empty():
		_settle_waters()
		var payload: Dictionary = {"inventory":inventory,"item_instances":instances,"warehouse":{"stacks":store.stacks,"instances":store.instances}}
		var saved: Error = _save_native(payload,"warehouse_transfer","") if native else world._save_game(true,payload)
		if saved != OK: return _refusal if native else "창고 저장 실패 · 소지품·창고 보존"
		_adopt(payload)
	if not split.is_empty():
		var refused: String = _commit_split()
		if not refused.is_empty(): reason = refused
	if moves.is_empty():
		if locked > 0 and reason.is_empty(): world.hud.show_message("잠긴 아이템은 이동할 수 없습니다")
		return ""
	if deposit: STACK.fold_warehouse(world)
	else:
		for moved: Dictionary in moves: world.hud.note_bag_return(moved.name,moved.quantity,moved.id)
	world.publish_bag_change_hud("warehouse_batch._commit")
	world.hud.refresh_service()
	var text: String = "창고 %s 완료 · %d개 항목" % ["맡기기" if deposit else "찾기",moves.size()]
	if locked > 0: text += " · 잠긴 아이템 %d개 제외" % locked
	world.hud.append_log(text)
	world.hud.show_message(text)
	return ""
