extends RefCounted
## 사용자 결정 2026-12-05 ("영수증 단순화 진행해"): an owned original stack is
## managed by its item ID, bless and remaining count only.
##
## Before, every physical stack kept a growing history: the use ledger
## (consumable_state.source_native_stack_uses) held a receipt copy for every
## stack ever used, the merge journal held every absorbed stack's receipt, and
## the partition journal held the parent and child receipts of every split.
## No game rule reads that history; it only proved that a used-up or absorbed
## physical ID never reappears (duplication audit), at the cost of copying and
## re-checking every row on every save.
##
## Now a stack's receipt is always a first-grant receipt of what it holds:
##   {schema 1, physical ID, item_class_id, bless_raw, granted = remaining}
## with used 0 and no transfer count, so it needs no ledger row and no
## journal. Loading converts an older save (flat body, account shared state
## and every character, bag, warehouse and floor) and drops the merge and
## partition journals and every ledger row of a stack that is gone. Bag
## stacking (native_stack_merge.gd) and splits (warehouse / floor / token)
## write the same flat receipts. A partly used stack keeps its one ledger row
## until the next load, where it is flattened as well.
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const RECEIPT := "source_native_stack_receipt"
const QUANTITY := "source_native_stack_quantity"
const USED := "source_native_stack_used_quantity"
const TRANSFERRED := "source_native_stack_transferred_quantity"
const USES := "source_native_stack_uses"
const PARTITIONS := "source_native_stack_partitions"
const MERGES := "source_native_stack_merges"
const AMMO_EQUIPPED := "source_native_ammo_equipped"
const GRANT_KIND := "owned_quantity_grant"

static func _int(value: Variant, minimum: int = 0) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) and float(value)==floorf(float(value)) and float(value)>=minimum and float(value)<=9007199254740991.0

## The receipt a stack of `quantity` units of (item, bless) under `uid` holds.
static func flat_receipt(uid: String, item_class_id: int, bless_raw: int, quantity: int) -> Dictionary:
	return {"schema":1,"issued_physical_id":uid,"item_class_id":item_class_id,"bless_raw":bless_raw,
		"granted_quantity":quantity,NATIVE_FIELDS.MARK:true,"source_item_class_id":item_class_id,"origin":{"kind":GRANT_KIND}}

## True when the entry already holds exactly what it would be flattened to.
static func is_flat(uid: String, entry: Dictionary) -> bool:
	var receipt: Variant = entry.get(RECEIPT)
	if not receipt is Dictionary: return true
	return receipt.get("schema") in [1,1.0] and receipt.get("issued_physical_id")==uid and not entry.has(TRANSFERRED) \
		and _int(entry.get(USED)) and int(entry.get(USED))==0 and _int(receipt.get("granted_quantity"),1) \
		and _int(entry.get(QUANTITY),1) and int(receipt.granted_quantity)==int(entry.get(QUANTITY)) \
		and receipt.get("origin") is Dictionary and receipt.origin.size()==1 and receipt.origin.get("kind")==GRANT_KIND

## `entry` with a flat receipt of its remaining count; the entry itself when
## it is not a receipted stack, is already flat or is malformed (left for the
## ownership check to report).
static func flat_entry(uid: String, entry: Dictionary) -> Dictionary:
	if is_flat(uid, entry): return entry
	var receipt: Dictionary = entry[RECEIPT]
	var remaining: Variant = entry.get(QUANTITY)
	if not _int(remaining,1) or not _int(receipt.get("item_class_id"),1) or not _int(receipt.get("bless_raw")): return entry
	var copy: Dictionary = entry.duplicate(false)
	copy[RECEIPT] = flat_receipt(uid,int(receipt.item_class_id),int(receipt.bless_raw),int(remaining))
	copy[USED] = 0
	copy.erase(TRANSFERRED)
	return copy

## A split of `quantity` units off the stack `uid` into a new stack `child_id`.
## Returns [parent after, child]; both hold flat receipts.
static func split(parent: Dictionary, uid: String, child_id: String, quantity: int) -> Array:
	var receipt: Dictionary = parent[RECEIPT]
	var item: int = int(receipt.item_class_id); var bless: int = int(receipt.bless_raw)
	var rest: int = int(parent[QUANTITY]) - quantity
	var after: Dictionary = parent.duplicate(true)
	after[QUANTITY] = rest; after[RECEIPT] = flat_receipt(uid,item,bless,rest); after[USED] = 0; after.erase(TRANSFERRED)
	var child: Dictionary = parent.duplicate(true)
	child[QUANTITY] = quantity; child[RECEIPT] = flat_receipt(child_id,item,bless,quantity); child[USED] = 0; child.erase(TRANSFERRED)
	return [after, child]

static func _flatten_entries(values: Variant, flat: Dictionary, live: Dictionary) -> void:
	if not values is Dictionary: return
	for raw: Variant in values.keys():
		var entry: Variant = values[raw]
		if not entry is Dictionary or not entry.has(RECEIPT): continue
		var uid: String = str(raw)
		var next: Dictionary = flat_entry(uid, entry)
		live[uid] = is_flat(uid, next)
		if is_same(next, entry): continue
		values[raw] = next
		flat[uid] = next[RECEIPT]

static func _flatten_floor(values: Variant, flat: Dictionary, live: Dictionary) -> void:
	if not values is Array: return
	for drop: Variant in values:
		if not drop is Dictionary or not drop.get("physical_item") is Dictionary: continue
		var physical: Dictionary = drop.physical_item
		if not physical.get("data") is Dictionary or not physical.data.has(RECEIPT): continue
		var uid: String = str(physical.get("id",""))
		var next: Dictionary = flat_entry(uid, physical.data)
		live[uid] = is_flat(uid, next)
		if is_same(next, physical.data): continue
		physical.data = next
		flat[uid] = next[RECEIPT]

static func _payloads(data: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = [data]
	var account: Variant = data.get("character_account")
	if not account is Dictionary: return result
	if account.get("shared") is Dictionary: result.append(account.shared)
	if account.get("characters") is Array:
		for character: Variant in account.characters:
			if character is Dictionary and character.get("state") is Dictionary: result.append(character.state)
	return result

## A parsed save file, in place. Returns how many stacks were flattened.
static func loaded_save(data: Dictionary) -> int:
	var payloads: Array[Dictionary] = _payloads(data)
	var flat: Dictionary = {}   # uid -> its new flat receipt
	var live: Dictionary = {}   # receipted uid -> whether it is flat now
	for payload: Dictionary in payloads:
		_flatten_entries(payload.get("item_instances"), flat, live)
		if payload.get("warehouse") is Dictionary: _flatten_entries(payload.warehouse.get("instances"), flat, live)
		_flatten_floor(payload.get("ground_drops"), flat, live)
	# A worn ammo selection follows its stack's new receipt. One whose stack is
	# gone (last unit fired by a staged debit) keeps its spent ledger row.
	var keep: Dictionary = {}
	for payload: Dictionary in payloads:
		var state: Variant = payload.get("consumable_state")
		if not state is Dictionary: continue
		var ammo: Variant = state.get(AMMO_EQUIPPED)
		if not ammo is Dictionary or ammo.has("ownership_kind") or not ammo.get("physical_id") is String: continue
		if flat.has(ammo.physical_id):
			var copy: Dictionary = ammo.duplicate(false); copy.receipt = (flat[ammo.physical_id] as Dictionary).duplicate(true)
			state[AMMO_EQUIPPED] = copy
		elif not live.has(ammo.physical_id):
			keep[ammo.physical_id] = true
	for payload: Dictionary in payloads:
		var state: Variant = payload.get("consumable_state")
		if not state is Dictionary: continue
		if state.get(MERGES) is Dictionary and not state[MERGES].is_empty(): state[MERGES] = {}
		if state.get(PARTITIONS) is Dictionary and not state[PARTITIONS].is_empty(): state[PARTITIONS] = {}
		var ledger: Variant = state.get(USES)
		if not ledger is Dictionary or ledger.is_empty(): continue
		var rows: Dictionary = {}
		for uid: Variant in ledger:
			# A stack left unflattened (malformed) keeps its row for the check.
			if keep.has(str(uid)) or live.get(str(uid)) == false: rows[uid] = ledger[uid]
		state[USES] = rows
	return flat.size()
