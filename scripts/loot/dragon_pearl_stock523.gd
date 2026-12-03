extends RefCounted
## An older flat balance can coexist with current receipts after upgrading
## or withdrawing from the warehouse. Move only ordinary ItemClass 887 stock
## so the usual receipt merger can count and consume every visible unit.
const ID: int = 887
const LEGACY: String = "드래곤의 진주"
const KEY: String = "드래곤의 진주 · 원본#887"
const MIGRATION = preload("res://scripts/loot/legacy_item_migration523.gd")
const STOCK = preload("res://scripts/loot/current523_native_stack.gd")

static func stage(world: Node, watched: Dictionary) -> Dictionary:
	if watched.is_empty() or world._item_locked(KEY) or world.enhancement_levels.has(KEY):return {}
	var bag: Dictionary=world.inventory
	var instances: Dictionary=world.item_instances
	var count: Variant=bag.get(KEY,0)
	if not STOCK.integer(count):return {}
	var peers: Array=watched.get(KEY,[])
	var unreceipted: int=int(count)
	for uid: String in peers:
		var quantity: Variant=instances[uid].get(STOCK.QUANTITY)
		if not STOCK.integer(quantity) or int(quantity)<=0 or int(quantity)>unreceipted:return {}
		unreceipted-=int(quantity)
	var legacy: Variant=bag.get(LEGACY,0)
	var carry_legacy: bool=STOCK.integer(legacy) and int(legacy)>0 and watched.get(LEGACY,[]).is_empty()
	if peers.is_empty() and not carry_legacy:return {}
	if unreceipted==0 and not carry_legacy:return {}
	var record: Dictionary=world._catalog_item_from_source_id("m523:item:887")
	if record.get("name")!=KEY or record.get("source_item_class_id")!=ID or record.get("source_bless_raw")!=1 or STOCK.supply_profile(record).is_empty():return {}
	var original: Dictionary=preload("res://scripts/resources/current523_definition_rows.gd").row("ItemClass",ID)
	var cap: int=int(original.get("MaxStackAmount",0))
	if cap<1 or unreceipted>cap:return {}
	if carry_legacy:
		carry_legacy=int(legacy)<=cap and STOCK.integer(int(count)+int(legacy)) and _ordinary_legacy(world)
	if peers.is_empty() and not carry_legacy:return {}
	for uid: String in peers:
		var owned: Dictionary=STOCK.proof_entry(instances[uid],uid)
		if owned.is_empty() or owned.record.get("source_item_class_id")!=ID or owned.record.get("source_bless_raw")!=1:return {}
	var remaining: int=unreceipted+(int(legacy) if carry_legacy else 0)
	if remaining<=0:return {}
	while remaining>0:
		var amount: int=mini(cap,remaining)
		var grant: Dictionary=STOCK.stage_grant(record,amount,instances,STOCK.LEGACY_PLAIN_ORIGIN,true)
		if not grant.get("ok",false):return {}
		instances=grant.item_instances
		remaining-=amount
	if carry_legacy:
		bag=bag.duplicate()
		bag.erase(LEGACY)
		bag[KEY]=int(count)+int(legacy)
	return {"inventory":bag,"item_instances":instances,"rename":carry_legacy}

static func _ordinary_legacy(world: Node) -> bool:
	if world._item_locked(LEGACY) or world.enhancement_levels.has(LEGACY) or not MIGRATION.is_legacy(world,LEGACY):return false
	for reference: String in world.ui_preferences.get("item_locks",{}):
		if reference.begins_with(LEGACY+"@@@") and world._item_locked(LEGACY,reference.get_slice("@@@",1)):return false
	var historical: Dictionary=world._find_catalog_item_record(LEGACY)
	if not historical.is_empty() and str(historical.get("sourceId","")) not in ["887","m523:item:887"]:return false
	# Use the existing upgrade resolver's exact-name index. Other original
	# same-label rows are test items and are excluded from this live index.
	return MIGRATION.name_index(world).get(LEGACY,[])==[ID]
