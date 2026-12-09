extends RefCounted
## TJ coupons held from before their removal (사용자 결정 2026-12-08 "쿠폰 자체를
## 삭제해", docs/TJ_COUPON_REMOVAL.md). New grants and use are refused through
## removed_items523 (tj_coupon group); coupons already in a bag are deleted
## once here, after the loaded character is in place.
##
## Each one leaves through the bag's own permanent deletion
## (inventory_item_delete.gd quote/commit): one durable save per unit carries
## the debit with its use-ledger or held-reward receipt and clears its quick
## slot, lock, order and automation references, so every ownership proof
## stays valid. Before the first deletion the save file is copied once to
## <save>.pre-tj-coupon-items-<sha>; without that copy nothing is deleted.
## A unit the bag cannot delete now (dead, a card action running, an
## unreadable receipt) stays and is retried on the next load. Once no coupon
## is held this only reads the bag's item names.
const REMOVED = preload("res://scripts/loot/removed_items523.gd")
const DELETE = preload("res://scripts/loot/inventory_item_delete.gd")
const RETIRED = preload("res://scripts/loot/retired_enhancement_items523.gd")
const BACKUP_SUFFIX := ".pre-tj-coupon-items-"

## Bag names that are TJ coupons: by their catalog record, or, once the
## removed items have no catalog record, by the original ID the held name
## carries (" · 원본#<id>" / " · 상점#<id>").
static func held_names(world: Node) -> Array[String]:
	var names: Array[String] = []
	for name: Variant in world.inventory:
		if not name is String: continue
		var id: int = class_id(world.call("_find_catalog_item_record", name))
		if id == 0: id = RETIRED._reference_item_id(name.trim_suffix(" · 축복").trim_suffix(" · 저주"))
		if REMOVED.tj_coupon(id): names.append(name)
	names.sort()
	return names

static func class_id(record: Variant) -> int:
	if not record is Dictionary or not (record.get("source_m_native_item", false) == true or record.get("source") == "lineagem_patch523"): return 0
	var value: Variant = record.get("source_item_class_id", 0)
	return int(value) if (value is int or value is float) else 0

## {deleted: units removed, kept: [reference, reason] left for a later load,
## backup: path or ""}.
static func run(world: Node) -> Dictionary:
	var result: Dictionary = {"deleted": 0, "kept": [], "backup": ""}
	var names: Array[String] = held_names(world)
	if names.is_empty(): return result
	result.backup = _backup(world)
	if result.backup.is_empty():
		for name: String in names: result.kept.append([name, "save backup failed"])
		return result
	for name: String in names:
		# The coupon goes whatever its lock: the lock only guarded a usable item.
		var locks: Variant = world.ui_preferences.get("item_locks", {})
		if locks is Dictionary:
			for key: Variant in locks.keys():
				if key is String and (key == name or key.begins_with(name + "@@@")): locks.erase(key)
		var references: Array[String] = []
		for uid: Variant in world.item_instances:
			var entry: Variant = world.item_instances[uid]
			if entry is Dictionary and entry.get("name") == name: references.append(name + "@@@" + str(uid))
		references.append(name)
		for reference: String in references:
			if not world.inventory.has(name): break
			var parsed: Dictionary = world.call("_parse_enhancement_target", reference)
			if not str(parsed.get("id", "")).is_empty() and not world.item_instances.has(str(parsed.id)): continue
			var quote: Dictionary = DELETE.quote(world, reference)
			if not quote.get("ok", false):
				if reference == name: result.kept.append([reference, str(quote.get("message", ""))])
				continue
			# The quote's own ID (0 when the record is gone) must not contradict the name.
			if int(quote.item_class_id) != 0 and not REMOVED.tj_coupon(int(quote.item_class_id)): continue
			var done: Dictionary = DELETE.commit(world, quote, int(quote.maximum))
			if done.get("ok", false): result.deleted += int(quote.maximum)
			else: result.kept.append([reference, str(done.get("message", ""))])
	return result

## One copy of the save as it was before any coupon left, named by its hash.
static func _backup(world: Node) -> String:
	var target: String = world.call("save_path")
	if not FileAccess.file_exists(target): return target # nothing on disk to preserve yet
	var fingerprint: String = FileAccess.get_sha256(target)
	var backup: String = target + BACKUP_SUFFIX + fingerprint
	if not FileAccess.file_exists(backup) and DirAccess.copy_absolute(target, backup) != OK: return ""
	return backup if FileAccess.get_sha256(backup) == fingerprint else ""
