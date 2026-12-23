extends RefCounted
## One-time conversion of expedition diamonds already owned (user approval
## 2026-12-23, after the kept-substitute grants of #2123): a bag or warehouse
## stack "<Name> (탐험 113892:<b>:<e>)" / "(탐험 113902:<b>:<e>)" that an
## expedition withdrawal issued as a "탐험 보상" record (catalog sourceId
## m523:expedition:<key>) becomes the kept 523 item (549 / 124342) in the
## amount held now, through the shared supplier with the key's bless and
## enchant. Only this exact identity converts: expedition storage (paid at
## withdrawal since #2123), quest "[원본 보상]" placeholders and every other
## item stay as they are; issued[key] is kept.
##
## Runs inside the load-time legacy item migration (legacy_item_migration523
## run), in memory only: the next ordinary save writes the converted items
## and the marker together, so a failed save or a kill before it leaves the
## file as it was and the next load converts again, once. The marker is the
## "kept_diamond523" entry of that migration's save marker: {schema,
## converted, pending, placeholders, backup}. Without pending entries a later
## load returns at once; pending stacks (locked, no room, refused) are checked
## again by name only. The loaded save file is kept byte for byte as
## <save>.pre-kept-diamond523-<sha256> before the first change, only when
## something converts.
const ITEMS = preload("res://scripts/loot/patch523_item_inventory.gd")
const STAGE_VIEW = preload("res://scripts/loot/patch523_stage_view.gd")
const BOX_SLOTS = preload("res://scripts/loot/box_reward_slots.gd")
const KEY: String = "kept_diamond523"
const SCHEMA: int = 1
const BACKUP_SUFFIX: String = ".pre-kept-diamond523-"
const LIST_LIMIT: int = 64
## Inventory / warehouse names worth parsing: the expedition suffix of the
## two TestItem ids (113892, 113902) only.
const PREFILTER: Array[String] = ["(탐험 1138", "(탐험 1139"]
const KEPT_IDS: Array[int] = [113892, 113902]

static func done(marker: Variant) -> bool:
	if not marker is Dictionary: return false
	var state: Variant = (marker as Dictionary).get(KEY)
	return state is Dictionary and typeof(state.get("schema")) in [TYPE_INT, TYPE_FLOAT] and int(state.schema) >= SCHEMA and (state.get("pending", []) as Array).is_empty()

## The expedition key of `name` ("113892:1:0"), or "" when the name is not an
## expedition stack of a kept TestItem.
static func expedition_key(name: String) -> String:
	var at: int = name.rfind(" (탐험 ")
	if at < 0 or not name.ends_with(")"): return ""
	var key: String = name.substr(at + 5, name.length() - at - 6)
	var parts: PackedStringArray = key.split(":")
	if parts.size() != 3: return ""
	for part: String in parts:
		if not part.is_valid_int() or str(int(part)) != part or int(part) < 0: return ""
	return key if int(parts[0]) in KEPT_IDS else ""

static func _candidate(name: String) -> bool:
	for prefix: String in PREFILTER:
		if name.contains(prefix): return true
	return false

## The issued expedition record proves the identity: the expedition state
## issued this name for the key (its catalog row is sourceId
## m523:expedition:<key>), or the registered catalog row says so.
static func _issued(world: Node, name: String, key: String) -> bool:
	var expedition: Variant = world.get("expedition_local")
	if expedition != null and expedition.get("state") is Dictionary and str(expedition.state.get("issued", {}).get(key, "")) == name: return true
	var row: Dictionary = world._catalog_item_from_source_id("m523:expedition:" + key)
	return not row.is_empty() and str(row.get("name", "")) == name and int(row.get("source_item_class_id", 0)) == int(key.get_slice(":", 0))

static func _count_placeholders(instances: Dictionary) -> int:
	var count: int = 0
	for value: Variant in instances.values():
		if value is Dictionary and (value as Dictionary).get("quest_reward_receipt") is Dictionary and int(value.quest_reward_receipt.get("item_class_id", 0)) in KEPT_IDS: count += 1
	return count

## Stages one stack: the old name removed from `counts`, the kept item added
## through the supplier. {ok, inventory, item_instances, gold, name} or {ok:false, reason}.
static func _stage(world: Node, counts: Dictionary, instances: Dictionary, gold: int, name: String, key: String) -> Dictionary:
	var amount: Variant = counts.get(name, 0)
	if typeof(amount) not in [TYPE_INT, TYPE_FLOAT] or float(amount) != floorf(float(amount)) or int(amount) < 1: return {"ok":false, "reason":"수량 확인 실패"}
	var parts: PackedStringArray = key.split(":")
	var base: Dictionary = counts.duplicate(true)
	base.erase(name)
	var view: Node = STAGE_VIEW.make(world, base, instances, gold)
	var staged: Dictionary = ITEMS.stage(view, [{"item_class_id":ITEMS.kept_id(int(parts[0])), "amount":int(amount), "bless_raw":int(parts[1]), "enchant":int(parts[2])}], {"kind":"kept_diamond_conversion523", "key":key})
	view.free()
	if not staged.get("ok", false): return {"ok":false, "reason":str(staged.get("error", "지급 준비 실패"))}
	var received: String = ""
	for item_name: String in staged.get("acquired_classes", {}): received = item_name
	if received.is_empty():
		for item_name: Variant in staged.overrides.inventory:
			if int(staged.overrides.inventory[item_name]) != int(base.get(item_name, 0)): received = str(item_name)
	return {"ok":true, "inventory":staged.overrides.inventory, "item_instances":staged.overrides.item_instances, "gold":int(staged.overrides.gold), "name":received, "amount":int(amount)}

static func backup(path: String, bytes: PackedByteArray) -> Dictionary:
	if path.is_empty() or bytes.is_empty(): return {"ok":false, "error":"저장 백업 원본 없음"}
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256); ctx.update(bytes)
	var sha: String = ctx.finish().hex_encode()
	var target: String = path + BACKUP_SUFFIX + sha
	if not FileAccess.file_exists(target):
		var dir := DirAccess.open(path.get_base_dir())
		if dir == null or dir.get_space_left() < bytes.size() * 2: return {"ok":false, "error":"저장 백업 공간 부족"}
		var file := FileAccess.open(target, FileAccess.WRITE)
		if file == null: return {"ok":false, "error":"저장 백업 생성 실패"}
		file.store_buffer(bytes); file.close()
	if FileAccess.get_sha256(target) != sha: return {"ok":false, "error":"저장 백업 검증 실패"}
	return {"ok":true, "path":target}

## Runs on the loaded world. Returns {ok, changed, marker} with `marker` the
## migration marker carrying the KEY entry.
static func run(world: Node, marker: Variant, loaded_path: String, loaded_bytes: PackedByteArray) -> Dictionary:
	var result_marker: Dictionary = (marker as Dictionary).duplicate(true) if marker is Dictionary else {}
	if done(result_marker): return {"ok":true, "changed":false, "marker":marker}
	var previous: Variant = result_marker.get(KEY)
	var first: bool = not previous is Dictionary
	var state: Dictionary = {"schema":SCHEMA, "converted":[], "pending":[], "placeholders":0, "backup":""} if first else (previous as Dictionary).duplicate(true)
	# The names to look at: every prefiltered name on the first pass, then
	# only the pending ones.
	var wanted: Dictionary = {}
	if not first:
		for entry: Variant in state.get("pending", []):
			if entry is Dictionary: wanted[str(entry.get("where", "")) + "|" + str(entry.get("name", ""))] = true
	var inventory: Dictionary = world.inventory.duplicate(true)
	var instances: Dictionary = world.item_instances.duplicate(true)
	var gold: int = int(world.gold)
	var stacks: Dictionary = world.warehouse.stacks.duplicate(true)
	var stored: Dictionary = world.warehouse.instances.duplicate(true)
	var converted: Array = []
	var pending: Array = []
	var renamed: Dictionary = {}
	for where: String in ["bag", "warehouse"]:
		var counts: Dictionary = inventory if where == "bag" else stacks
		var names: Array = []
		for raw: Variant in counts.keys():
			var name: String = str(raw)
			if not _candidate(name): continue
			if not first and not wanted.has(where + "|" + name): continue
			names.append(name)
		names.sort()
		for name: String in names:
			var key: String = expedition_key(name)
			if key.is_empty(): continue
			if not _issued(world, name, key):
				pending.append({"where":where, "name":name, "reason":"identity_unverified"})
				continue
			if world._item_locked(name):
				pending.append({"where":where, "name":name, "reason":"locked"})
				continue
			# The staged owner so far (each conversion builds on the previous one).
			var current: Dictionary = inventory if where == "bag" else stacks
			var staged: Dictionary = _stage(world, current, instances if where == "bag" else stored, gold if where == "bag" else 0, name, key)
			if not staged.get("ok", false):
				pending.append({"where":where, "name":name, "reason":str(staged.reason)})
				continue
			if where == "bag" and not BOX_SLOTS.fits(world, {"inventory":staged.inventory, "item_instances":staged.item_instances}):
				pending.append({"where":where, "name":name, "reason":"no_room"})
				continue
			if where == "warehouse" and int(staged.inventory.get(staged.name, 0)) > 1000000:
				pending.append({"where":where, "name":name, "reason":"warehouse_stack_limit"})
				continue
			if where == "bag":
				inventory = staged.inventory; instances = staged.item_instances; gold = int(staged.gold)
				renamed[name] = staged.name
			else:
				stacks = staged.inventory; stored = staged.item_instances
			converted.append({"where":where, "from":name, "to":staged.name, "amount":int(staged.amount)})
	if first: state["placeholders"] = _count_placeholders(world.item_instances) + _count_placeholders(world.warehouse.instances)
	state["pending"] = pending
	if converted.is_empty():
		result_marker[KEY] = state
		return {"ok":true, "changed":false, "marker":result_marker}
	var saved: Dictionary = backup(loaded_path, loaded_bytes)
	if not saved.ok: return {"ok":false, "error":saved.error, "marker":marker}
	var history: Array = state.get("converted", [])
	for row: Dictionary in converted:
		if history.size() < LIST_LIMIT: history.append(row)
	state["converted"] = history
	state["backup"] = str(saved.path).get_file()
	result_marker[KEY] = state
	world.inventory = inventory
	world.item_instances = instances
	world.gold = gold
	world.warehouse.stacks = stacks
	world.warehouse.instances = stored
	# Quick slots and other name references follow the bag stack.
	var LEGACY: Script = load("res://scripts/loot/legacy_item_migration523.gd")
	var slots: Array = world.quickslots.duplicate(true)
	for index: int in slots.size():
		var entry: Variant = slots[index]
		if entry is Dictionary and str(entry.get("kind", "")) == "item" and renamed.has(str(entry.get("id", ""))): entry["id"] = renamed[str(entry.id)]
	world.quickslots = slots
	var preferences: Dictionary = world.ui_preferences
	for pref: String in ["quickslot_pages", "hud_potion_item"]:
		if preferences.has(pref): preferences[pref] = LEGACY.call("_rename_refs", preferences[pref], renamed)
	if world.get("inventory_automation") != null and world.inventory_automation.get("state") is Dictionary:
		world.inventory_automation.state = LEGACY.call("_rename_refs", world.inventory_automation.state, renamed)
	return {"ok":true, "changed":true, "marker":result_marker, "converted":converted}
