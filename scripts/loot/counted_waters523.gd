extends RefCounted
## 축복의 성수 as a counted stack. The symbol (문양) service used to need one
## physical entry per piece, each with a copy of the whole original item row:
## 9,999 waters were a 12.9 MB save that held a frame for seconds. The bag and
## the warehouse already save the count under the item's name, and the service
## charges from that count (growth_runtime "recharge_stack"), so the ten waters
## it accepts are now kept as the count alone.
##
## One form per name and container: only the count, or the count with one entry
## for every piece. Entries stay when any of them is locked or is not exactly
## the registered item (several original waters share a label, e.g. #117304 and
## the dated #196513), or when pieces seem to be missing from the count; then new pieces of that name get entries as well.
##
## fold() turns the entries of an older save into the count when it is loaded,
## in memory: the next save writes it. The count itself never changes. The file
## is copied once before the first change; without that copy nothing changes.
##
## A count can only be used with the original ItemClass row (symbol_source523
## plain_recharge). Without the installed original definitions nothing is
## counted: entries stay, and a new piece gets one, as before.
##
## A save can hold a larger count beside a few entries (an older app adds
## entries to a count; or fold() was held back). Those entries are used first,
## then the count; the missing entries are never made up for it.
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const TOUCH = preload("res://scripts/loot/ownership_mark.gd")
const LABEL := "축복의 성수"
const IDS: Array[int] = [117284,117294,117304,118143,163724,163734,163744,197491,197501,197511]
const BACKUP := ".pre-counted-waters523-"
## The most entries one change may add (the supplier's own limit for a grant).
const MOST_ENTRIES := 10000

## Tests only: id -> original ItemClass row, instead of the installed ones.
static var test_row: Callable = Callable()

## A water whose count can be used: its original row is installed and is the
## one its record holds.
static func counted(record: Dictionary) -> bool:
	if record.get("type") != "문양 재료" or record.get("source") != "lineagem_patch523": return false
	var id: int = int(record.get("source_item_class_id",0))
	if not id in IDS: return false
	var row: Dictionary = test_row.call(id) if test_row.is_valid() else SOURCE.row("ItemClass",id)
	return row.get("TestItem") == false and _same(row,FIELDS.full(record).get("source_original_item"))

## The registered water of exactly this name, or {}.
static func registered(world: Object, name: String) -> Dictionary:
	if not name.begins_with(LABEL) or world == null or not world.has_method("_catalog_item_from_source_id"): return {}
	for id: int in IDS:
		var row: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % id)
		if row.get("name") == name and counted(row): return FIELDS.full(row)
	return {}

static func entries(instances: Dictionary, name: String) -> Array[String]:
	var found: Array[String] = []
	for uid: Variant in instances:
		var entry: Variant = instances[uid]
		if entry is Dictionary and entry.get("name") == name: found.append(str(uid))
	return found

## Values read from a save have float numbers where the registered row has int.
static func _same(left: Variant, right: Variant) -> bool:
	if typeof(left) in [TYPE_INT,TYPE_FLOAT] and typeof(right) in [TYPE_INT,TYPE_FLOAT]: return float(left) == float(right)
	if typeof(left) != typeof(right): return false
	if left is Dictionary:
		if left.size() != right.size(): return false
		for key: Variant in left:
			if not right.has(key) or not _same(left[key],right[key]): return false
		return true
	if left is Array:
		if left.size() != right.size(): return false
		for index: int in left.size():
			if not _same(left[index],right[index]): return false
		return true
	return left == right

## One piece that says nothing the count does not: the registered item, and no
## other field (receipt, enhancement, quantity).
static func plain(entry: Variant, record: Dictionary) -> bool:
	if record.is_empty() or not entry is Dictionary or entry.size() != 3 or not entry.get("record") is Dictionary: return false
	return entry.get("name") == record.name and _same(entry.get("level"),0) and _same(FIELDS.full(entry.record),record)

static func _foldable(world: Object, instances: Dictionary, uids: Array[String], record: Dictionary) -> bool:
	if record.is_empty() or world._item_locked(str(record.name)): return false
	for uid: String in uids:
		if not plain(instances[uid],record) or world._item_locked(str(record.name),uid): return false
	return true

## A new piece of `record` needs an entry only where its name has entries.
static func needs_entry(record: Dictionary, instances: Dictionary) -> bool:
	return not counted(record) or not entries(instances,str(record.name)).is_empty()

## Entries for up to `gained` new pieces of `name` that have none, where others
## have one. Returns how many were added; `instances` is edited.
static func complete(world: Object, name: String, count: int, instances: Dictionary, held: int, gained: int) -> int:
	var added: int = mini(count - held,gained)
	if held < 1 or added < 1 or added > MOST_ENTRIES: return 0
	var record: Dictionary = registered(world,name)
	if record.is_empty(): return 0
	for index: int in added:
		var uid: String = Crypto.new().generate_random_bytes(16).hex_encode()
		while instances.has(uid): uid = Crypto.new().generate_random_bytes(16).hex_encode()
		instances[uid] = {"name":name,"level":0,"record":record.duplicate(true)}
	return added

## The warehouse moved `quantity` of the count: as many entries go with it, the
## chosen one first, and a locked one never. False when only locked ones are
## left. (The transfer itself moves entries of equipment only; older builds
## left them behind, so the bag showed more pieces than it held.)
static func carry(world: Object, name: String, quantity: int, chosen: String, counts: Dictionary, source: Dictionary, target: Dictionary) -> Variant:
	var moved: Array = []
	if not name.begins_with(LABEL): return moved
	var uids: Array[String] = entries(source,name)
	var most: int = mini(quantity,uids.size() - int(counts.get(name,0)))
	if most < 1: return moved
	if chosen in uids:
		uids.erase(chosen)
		uids.push_front(chosen)
	for uid: String in uids:
		if moved.size() == most: break
		if world._item_locked(name,uid) or target.has(uid): continue
		target[uid] = source[uid]
		source.erase(uid)
		moved.append(uid)
	return moved if moved.size() == most else null

## `quantity` pieces, of them the `arrived` entries, came to a container (floor,
## warehouse) that may hold the count of the same name: they join it, or the
## new pieces get entries too.
static func settle(world: Object, name: String, counts: Dictionary, instances: Dictionary, arrived: Array, quantity: int) -> void:
	if not name.begins_with(LABEL): return
	var uids: Array[String] = entries(instances,name)
	var count: int = int(counts.get(name,0))
	if uids.is_empty() or uids.size() >= count: return
	var record: Dictionary = registered(world,name)
	if uids.all(func(uid: String) -> bool: return uid in arrived) and _foldable(world,instances,uids,record):
		for uid: String in uids: instances.erase(uid)
	else: complete(world,name,count,instances,uids.size(),quantity - uids.filter(func(uid: String) -> bool: return uid in arrived).size())

## The loaded file, byte for byte, once. A readable older copy is enough; an
## existing file is never written again.
static func backup(path: String, bytes: PackedByteArray) -> bool:
	if path.is_empty() or bytes.is_empty(): return false
	var folder: DirAccess = DirAccess.open(path.get_base_dir())
	if folder == null: return false
	var prefix: String = path.get_file() + BACKUP
	for file_name: String in folder.get_files():
		if file_name.begins_with(prefix) and FileAccess.get_sha256(path.get_base_dir().path_join(file_name)) == file_name.trim_prefix(prefix): return true
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	var sha: String = hash.finish().hex_encode()
	var target: String = path + BACKUP + sha
	if FileAccess.file_exists(target) or folder.get_space_left() < bytes.size() * 2: return false
	var part: String = target + ".part"
	var file: FileAccess = FileAccess.open(part,FileAccess.WRITE)
	if file == null: return false
	var written: bool = file.store_buffer(bytes)
	file.close()
	if written and FileAccess.get_sha256(part) == sha and folder.rename(part.get_file(),target.get_file()) == OK: return true
	folder.remove(part.get_file())
	return false

static func _whole(count: Variant) -> int:
	return int(count) if typeof(count) in [TYPE_INT,TYPE_FLOAT] and float(count) == floorf(float(count)) else -1

## Bag and warehouse together hold a counted piece for every entry of `name`.
## Older builds stored a piece by moving the count alone: its entry stayed in
## the bag beside a smaller count, and the piece itself lay in the warehouse.
static func _covered(world: Object, name: String) -> bool:
	return _whole(world.inventory.get(name,0)) >= 0 and _whole(world.warehouse.stacks.get(name,0)) >= 0 \
		and _whole(world.inventory.get(name,0)) + _whole(world.warehouse.stacks.get(name,0)) >= entries(world.item_instances,name).size() + entries(world.warehouse.instances,name).size()

## The entries of `counts`/`instances` that only repeat the count.
static func _found(world: Object, counts: Dictionary, instances: Dictionary, surplus: Array) -> Array[String]:
	var by_name: Dictionary = {}
	for uid: Variant in instances:
		var entry: Variant = instances[uid]
		if not entry is Dictionary or not str(entry.get("name","")).begins_with(LABEL): continue
		if not by_name.has(entry.name): by_name[entry.name] = [] as Array[String]
		by_name[entry.name].append(str(uid))
	var found: Array[String] = []
	for name: String in by_name:
		var count: int = _whole(counts.get(name,0))
		var more: bool = by_name[name].size() > count
		if count < 1 or (more and not _covered(world,name)) or not _foldable(world,instances,by_name[name],registered(world,name)): continue
		found.append_array(by_name[name])
		if more: surplus.append("%s 수량 %d · 기록 %d" % [name,count,by_name[name].size()])
	return found

## Runs on the loaded world, before its entries are synchronised with the
## counts. Returns {converted, problem, surplus}: `surplus` names each stack
## that had more entries than its count.
## `refs`: item_period_stock523, which rewrites quick slot references (passed
## in: this script is an input of startup bakes, that one is not).
static func fold(world: Object, loaded_path: String, loaded_bytes: PackedByteArray, refs: Script) -> Dictionary:
	var surplus: Array = []
	var bag: Array[String] = _found(world,world.inventory,world.item_instances,surplus)
	var vault: Array[String] = _found(world,world.warehouse.stacks,world.warehouse.instances,surplus)
	if bag.is_empty() and vault.is_empty(): return {"converted":0,"problem":"","surplus":[]}
	if not backup(loaded_path,loaded_bytes): return {"converted":0,"problem":"저장 백업을 만들 수 없음","surplus":[]}
	var instances: Dictionary = world.item_instances.duplicate()
	var stored: Dictionary = world.warehouse.instances.duplicate()
	var moved: Dictionary = {}
	for uid: String in bag:
		moved[uid] = {"name":str(instances[uid].name),"id":""}
		instances.erase(uid)
	for uid: String in vault: stored.erase(uid)
	# A quick slot bound to one piece now names the stack.
	var slots: Variant = refs._slot_refs(world.quickslots,moved,instances)
	var pages: Variant = refs._slot_refs(world.ui_preferences.get("quickslot_pages",{}),moved,instances)
	# Everything above worked on copies; only assignments follow.
	TOUCH.touch(world)
	world.item_instances = instances
	world.warehouse.instances = stored
	world.quickslots = slots
	if world.ui_preferences.has("quickslot_pages"): world.ui_preferences["quickslot_pages"] = pages
	return {"converted":bag.size()+vault.size(),"problem":"","surplus":surplus}
