extends RefCounted
## Conversion of expedition diamonds already owned (user approval 2026-12-23,
## after the kept-substitute grants of #2123): a bag or warehouse stack that an
## older build's expedition withdrawal issued as a "탐험 보상" record,
## "<ItemClass.Name> (탐험 <id>:<bless>:0)" for 113892 / 113902, becomes the
## kept 523 item (549 / 124342) in the amount held now, through the shared
## supplier with the key's bless. Only that exact name converts: expedition
## storage (paid at withdrawal since #2123), items with a quest reward receipt
## ("[원본 보상] …"), and every other item stay as they are; the expedition's
## issued[key] is kept.
##
## Detection is exact lookups, no scan: the six possible names (two ids ×
## bless 1/2/3, enchant 0: expedition loot of these ids has no enchant) are
## looked up in the bag and in the warehouse at every load (12 dictionary
## lookups). No hit: return at once, nothing copied, written or recorded.
## A hit converts with the rules below; a locked, no-room or refused stack is
## left as it is and is looked up again at the next load.
##
## Runs inside the load-time legacy item migration (legacy_item_migration523
## run), in memory: the load's own stack-fold save or the next ordinary save
## writes the items and the marker together (one account file: bag, shared
## warehouse, every character). A failed save or a quit before it leaves the
## file, its items and its marker as they were, and the next load converts
## again, once. The marker ("kept_diamond523" in that migration's marker) is
## a record only: {schema, converted, placeholders, backup_first,
## backup_latest, last_skip}.
##
## Backups, only when something converts: the loaded file byte for byte. The
## first conversion's is <save>.pre-kept-diamond523-first-<sha256> and is
## kept forever; a later conversion keeps one more,
## <save>.pre-kept-diamond523-latest-<sha256>, replacing only the previous
## file of that exact "-latest-" suffix this code wrote. A retried load of the
## same file reuses the file of the same SHA.
const ITEMS = preload("res://scripts/loot/patch523_item_inventory.gd")
const STAGE_VIEW = preload("res://scripts/loot/patch523_stage_view.gd")
const BOX_SLOTS = preload("res://scripts/loot/box_reward_slots.gd")
const KEY: String = "kept_diamond523"
const SCHEMA: int = 2
const BACKUP_FIRST: String = ".pre-kept-diamond523-first-"
const BACKUP_LATEST: String = ".pre-kept-diamond523-latest-"
const LIST_LIMIT: int = 64
const WAREHOUSE_STACK_LIMIT: int = preload("res://scripts/warehouse/local_warehouse.gd").MAX_STORED
## The original ItemClass.Name of each id (patch 523 tables), the base of
## expedition local_runtime.inventory_name(key); the pack test checks them.
const NAMES: Dictionary = {
	113892: "[은총][충전-아인하사드] 드래곤의 다이아몬드",
	113902: "[은총][충전-아인하사드] 드래곤의 고급 다이아몬드",
}
const BLESSES: Array[int] = [1, 2, 3]

## [[name, key], ...]: the six names an expedition withdrawal of these ids made.
static func candidates() -> Array:
	var out: Array = []
	for id: int in NAMES:
		for bless: int in BLESSES:
			var key: String = "%d:%d:0" % [id, bless]
			out.append([str(NAMES[id]) + " (탐험 " + key + ")", key])
	return out

static func _count_placeholders(instances: Dictionary) -> int:
	var count: int = 0
	for value: Variant in instances.values():
		if value is Dictionary and (value as Dictionary).get("quest_reward_receipt") is Dictionary and int(value.quest_reward_receipt.get("item_class_id", 0)) in NAMES: count += 1
	return count

## Stages one stack: the old name removed from `counts`, the kept item added
## through the supplier. {ok, inventory, item_instances, gold, name, amount}
## or {ok:false, reason}.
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

## The loaded file, byte for byte, under `suffix`<sha256>. `replace`: the
## previous file of that suffix (named in the marker) is removed afterwards.
static func backup(path: String, bytes: PackedByteArray, suffix: String, replace: String = "") -> Dictionary:
	if path.is_empty() or bytes.is_empty(): return {"ok":false, "error":"저장 백업 원본 없음"}
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256); ctx.update(bytes)
	var sha: String = ctx.finish().hex_encode()
	var target: String = path + suffix + sha
	if not FileAccess.file_exists(target):
		var dir := DirAccess.open(path.get_base_dir())
		if dir == null or dir.get_space_left() < bytes.size() * 2: return {"ok":false, "error":"저장 백업 공간 부족"}
		var file := FileAccess.open(target, FileAccess.WRITE)
		if file == null: return {"ok":false, "error":"저장 백업 생성 실패"}
		file.store_buffer(bytes); file.close()
	if FileAccess.get_sha256(target) != sha: return {"ok":false, "error":"저장 백업 검증 실패"}
	# Only a file this code named under its own "-latest-" suffix is replaced.
	if not replace.is_empty() and replace != target.get_file() and replace.begins_with(path.get_file() + BACKUP_LATEST):
		var old: String = path.get_base_dir().path_join(replace)
		if FileAccess.file_exists(old): DirAccess.remove_absolute(old)
	return {"ok":true, "path":target}

## "로" or "으로" after the last Hangul syllable of `text` (ㄹ takes "로").
static func _ro(text: String) -> String:
	for index: int in range(text.length() - 1, -1, -1):
		var code: int = text.unicode_at(index)
		if code >= 0xAC00 and code <= 0xD7A3:
			var tail: int = (code - 0xAC00) % 28
			return "로" if tail == 0 or tail == 8 else "으로"
	return "(으)로"

## The item name before " · 원본#<id>" (for the player's log line).
static func _label(name: String) -> String:
	var at: int = name.find(" · 원본#")
	return name.substr(0, at) if at > 0 else name

## Runs on the loaded world. Returns {ok, changed, marker}: `marker` is the
## migration marker, returned as it came when nothing converts.
static func run(world: Node, marker: Variant, loaded_path: String, loaded_bytes: PackedByteArray) -> Dictionary:
	var hits: Array = []
	for pair: Array in candidates():
		if world.inventory.has(pair[0]): hits.append(["bag", pair[0], pair[1]])
		if world.warehouse.stacks.has(pair[0]): hits.append(["warehouse", pair[0], pair[1]])
	if hits.is_empty(): return {"ok":true, "changed":false, "marker":marker}
	var result_marker: Dictionary = (marker as Dictionary).duplicate(true) if marker is Dictionary else {}
	var previous: Variant = result_marker.get(KEY)
	var state: Dictionary = (previous as Dictionary).duplicate(true) if previous is Dictionary else {}
	var inventory: Dictionary = world.inventory
	var instances: Dictionary = world.item_instances
	var gold: int = int(world.gold)
	var stacks: Dictionary = world.warehouse.stacks
	var stored: Dictionary = world.warehouse.instances
	var converted: Array = []
	var skipped: Array = []
	var renamed: Dictionary = {}
	for hit: Array in hits:
		var where: String = hit[0]
		var name: String = hit[1]
		var key: String = hit[2]
		if world._item_locked(name):
			skipped.append({"where":where, "name":name, "reason":"locked"})
			continue
		var current: Dictionary = inventory if where == "bag" else stacks
		var staged: Dictionary = _stage(world, current, instances if where == "bag" else stored, gold if where == "bag" else 0, name, key)
		if not staged.get("ok", false):
			skipped.append({"where":where, "name":name, "reason":str(staged.reason)})
			continue
		if where == "bag" and not BOX_SLOTS.fits(world, {"inventory":staged.inventory, "item_instances":staged.item_instances}):
			skipped.append({"where":where, "name":name, "reason":"no_room"})
			continue
		if where == "warehouse" and int(staged.inventory.get(staged.name, 0)) > WAREHOUSE_STACK_LIMIT:
			skipped.append({"where":where, "name":name, "reason":"warehouse_stack_limit"})
			continue
		if where == "bag":
			inventory = staged.inventory; instances = staged.item_instances; gold = int(staged.gold)
			renamed[name] = staged.name
		else:
			stacks = staged.inventory; stored = staged.item_instances
		converted.append({"where":where, "from":name, "to":staged.name, "amount":int(staged.amount)})
	if converted.is_empty():
		# Nothing converted: the marker changes only to name the last reason.
		var reason: Dictionary = skipped.back() if not skipped.is_empty() else {}
		if state.get("last_skip") == reason: return {"ok":true, "changed":false, "marker":marker}
		state["schema"] = SCHEMA; state["last_skip"] = reason
		result_marker[KEY] = state
		return {"ok":true, "changed":false, "marker":result_marker}
	var first: bool = str(state.get("backup_first", "")).is_empty()
	var saved: Dictionary = backup(loaded_path, loaded_bytes, BACKUP_FIRST if first else BACKUP_LATEST, "" if first else str(state.get("backup_latest", "")))
	if not saved.ok: return {"ok":false, "error":saved.error, "marker":marker}
	state["schema"] = SCHEMA
	if first: state["backup_first"] = str(saved.path).get_file()
	else: state["backup_latest"] = str(saved.path).get_file()
	if not state.has("placeholders"): state["placeholders"] = _count_placeholders(world.item_instances) + _count_placeholders(world.warehouse.instances)
	var history: Array = state.get("converted", [])
	for row: Dictionary in converted:
		if history.size() < LIST_LIMIT: history.append(row)
	state["converted"] = history
	state["last_skip"] = skipped.back() if not skipped.is_empty() else {}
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
	# One line for the player, once the HUD is up.
	var amounts: Dictionary = {}
	var units: int = 0
	for row: Dictionary in converted:
		units += int(row.amount)
		amounts[_label(str(row.to))] = true
	var hud: Variant = world.get("hud")
	if hud != null and is_instance_valid(hud) and hud.has_method("append_log"):
		var target: String = "·".join(amounts.keys())
		hud.call_deferred("append_log", "사용할 수 없던 탐험 다이아몬드 %d개를 %s%s 바꿨습니다" % [units, target, _ro(target)])
	return {"ok":true, "changed":true, "marker":result_marker, "converted":converted}
