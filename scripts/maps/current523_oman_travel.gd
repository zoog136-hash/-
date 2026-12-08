extends RefCounted
## The original floor picker indexes the ten destinations declared by the
## fantasy talisman. Fixed-destination scrolls and talismans use their own
## existing item rules when picked here.
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const ITEMS = preload("res://scripts/loot/patch523_monster_drops.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const EFFECTS = preload("res://scripts/loot/source523_item_effects.gd")
const COMPETITION = preload("res://scripts/dungeons/competition_dungeon523.gd")
const INDEXED_ITEM: int = 200742
const ENTRANCE: int = 182
const PREFIX := "m523oman:"
const LOBBY := "m523oman:entrance"
const ITEM_CATEGORIES := ["ScrollTeleportDungeon","ScrollTeleport","TeleportAmulet"]
static var _generation: int = -1
static var _floors: Array[Dictionary] = []

static func floors() -> Array[Dictionary]:
	if DEF.not_installed(): return []
	var generation: int = DEF.cache_generation()
	if _generation == generation: return _floors
	var picking: Dictionary = {}
	for view: Dictionary in DEF.rows("UIOmanTower"):
		var label: String = str(DEF.row("DescData_Korean",int(view.DescID)).get("Description","")).strip_edges()
		var floor_index: String = label.trim_suffix("층")
		if label.ends_with("층") and floor_index.is_valid_int():
			picking[int(view.BonusApplicationTargetID)] = {"floor":int(floor_index),"label":label}
	var result: Array[Dictionary] = []
	for item_bonus: Dictionary in ITEMS.definition_id(str(INDEXED_ITEM)).get("item_bonus",[]):
		if item_bonus.get("bonus_type",{}).get("Name") != "IndexedTeleportToTerritory" or item_bonus.get("unit",{}).get("Name") != "TerritoriesID": continue
		var bonus: Dictionary = item_bonus.bonus
		var selection: Dictionary = picking.get(int(bonus.BonusApplicationTargetID),{})
		var arrival: Dictionary = DEF.row("Territories",int(bonus.Value))
		if int(bonus.BonusApplicationTypeID) != 112 or selection.is_empty() or arrival.is_empty(): continue
		var land_id: int = int(arrival.LandID)
		var links: Array[Dictionary] = DEF.related("UIMapQuickTeleportOman","LandID",land_id)
		if not links.any(func(link: Dictionary) -> bool: return int(link.ItemClassID) == INDEXED_ITEM): continue
		result.append(selection.merged({"map_id":PREFIX+str(land_id),"land_id":land_id}))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.floor) < int(b.floor))
	_floors = result
	_generation = DEF.cache_generation()
	return _floors

static func entrance() -> Dictionary:
	var entry: Dictionary = COMPETITION.entry(ENTRANCE)
	if entry.is_empty() or entry.arrival.is_empty(): return {}
	return {"map_id":LOBBY,"label":str(entry.name)+" 입구","land_id":int(entry.arrival.land_id)}

static func owned_travel_item(world: Node, land_id: int) -> String:
	var instances: Dictionary = world.item_instances
	var physical: Dictionary = {}
	var slots: Array = instances.keys()
	slots.sort()
	var scroll: String = ""
	for uid: String in slots:
		var entry: Dictionary = instances[uid]
		var name: String = str(entry.get("name",""))
		var record: Dictionary = entry.get("record",{})
		if record.get("source_m_native_item") != true: continue
		physical[name] = true
		if int(world.inventory.get(name,0)) < 1 or world._item_locked(name) or world._item_locked(name,uid): continue
		var route: Dictionary = _item_route(record,land_id)
		if route.is_empty(): continue
		var reference: String = name+"@@@"+uid
		if route.get("reusable",false): return reference
		if scroll.is_empty(): scroll = reference
	var names: Array = world.inventory.keys()
	names.sort()
	for name: String in names:
		if physical.has(name) or int(world.inventory[name]) < 1 or world._item_locked(name): continue
		var route: Dictionary = _item_route(world._find_catalog_item_record(name),land_id)
		if route.is_empty(): continue
		if route.get("reusable",false): return name
		if scroll.is_empty(): scroll = name
	return scroll

static func _item_route(record: Dictionary, land_id: int) -> Dictionary:
	if record.get("source_m_native_item") != true or FIELDS.field(record,"source_category_name","") not in ITEM_CATEGORIES: return {}
	var route: Dictionary = EFFECTS.location_teleport(record)
	return route if int(route.get("land_id",-1)) == land_id else {}
