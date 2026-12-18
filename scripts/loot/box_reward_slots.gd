extends RefCounted
## The writer validates the original physical debits and grants. Never fold a
## live receipt into a new one before that check. For capacity, project the
## same fold as the bag after the debit (including the last consumed box).
const Merge = preload("res://scripts/loot/native_stack_merge.gd")
const Stack = preload("res://scripts/loot/current523_native_stack.gd")

static func fits(world: Node, staged: Dictionary) -> bool:
	var bag: Variant = world.hud.get("lineage_inventory_ui")
	if not is_instance_valid(bag): return false
	var locks: Dictionary = world.ui_preferences.get("item_locks", {})
	var rows: Dictionary = staged.item_instances
	var names: Dictionary = {}
	for uid: String in rows:
		if world.item_instances.has(uid): continue
		var entry: Dictionary = rows[uid]
		if entry.has(Merge.RECEIPT):
			names[str(entry.name)] = true
	if not names.is_empty() and not _portion(rows, world.item_instances, names, locks, bag._slot_capacity()): return false
	if bag.purchase_fits_slots(staged.inventory, rows, locks): return true
	if names.is_empty(): return false
	var plan := Merge.plan(rows, {}, locks, {}, names)
	return plan.changed and bag.purchase_fits_slots(staged.inventory, plan.item_instances, plan.item_locks)

# The normal merge consumes whole receipts only. Issue new quantities in
# pieces that fit matching partial stacks, then at most one cap per receipt.
# Splits operate solely on this transaction's detached, flat grants.
static func _portion(rows: Dictionary, previous: Dictionary, names: Dictionary, locks: Dictionary, limit: int) -> bool:
	var rooms: Dictionary = {}
	for uid: String in rows.keys():
		var entry: Dictionary = rows[uid]
		if not names.has(entry.get("name")) or not entry.has(Merge.RECEIPT) or entry.get("level") != 0: continue
		var fresh := not previous.has(uid)
		if not fresh and locks.get(str(entry.name) + "@@@" + uid, false): continue
		var owned: Dictionary = Stack.proof_entry(entry, uid)
		if owned.is_empty():
			if fresh: return false
			continue
		var cap := Merge.max_stack(owned.receipt)
		var amount := int(owned.remaining)
		if not fresh and amount >= cap: continue
		if Merge.equipment(owned.record) or owned.record.get("slot") not in Merge.STACK_SLOTS: continue
		var key := [entry.name, int(owned.receipt.item_class_id), int(owned.receipt.bless_raw), Merge.merge_identity(entry, owned)]
		if not rooms.has(key): rooms[key] = []
		var available: Array = rooms[key]
		if not fresh:
			available.append(cap - amount)
			continue
		if not Merge.COMPACT.is_flat(uid, entry): return false
		while amount > 0:
			var room := cap if available.is_empty() else int(available.pop_front())
			var part := mini(room, amount)
			amount -= part
			if part < room: available.push_front(room - part)
			if amount == 0: break
			@warning_ignore("integer_division")
			if (amount - 1) / cap >= limit: return false
			var child := Merge._new_id(func(id: String) -> bool: return rows.has(id) or previous.has(id))
			var pair := Merge.COMPACT.split(rows[uid], uid, child, amount)
			rows[uid] = pair[0]
			rows[child] = pair[1]
			uid = child
	return true
