extends RefCounted
## AUTO schedule re-entry of a 오만의 탑 / 신념의 탑 floor. User decision
## 2026-12-23: the towers are entered through their village and "그외층은
## 주문서로", so a schedule that left a floor for town spends one of that
## floor's 이동 주문서 to come back; without one it stops in town and says so.
## An owned 이동 부적 of the floor serves first and stays in the bag, as when it
## is used by hand. The scroll is used up by the return itself (the schedule
## stands in an ordinary town, not at the tower village), and the arrival is the
## recorded hunting spot, not the scroll's own landing cell.
const EFFECTS = preload("res://scripts/loot/source523_item_effects.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const RAID = preload("res://scripts/clan523/clan523_raid.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
## Land.ID of every tower floor reached by scroll (오만 2~10층, 정상, 신념
## 2~4층). The first floors (22792, 47914) are reached through the village
## portal, so a schedule returns to them without a scroll, as before.
const FLOORS: Array[int] = [22802,22812,22822,22832,22842,22852,22862,22872,22882,22901,48274,48774,49324]

## True when this recorded spot is on a tower floor the player is not on now.
static func applies(world: Node, record: Dictionary) -> bool:
	return record.get("kind") == "source" and int(record.get("land_id",-1)) in FLOORS and world.has_method("orim_current_land") \
		and int(world.orim_current_land().get("land_id",-1)) != int(record.land_id)

## Bag names the schedule's town stop must not store or sell: this floor's own
## scrolls and amulet, which bring it back.
static func held(world: Node, record: Dictionary) -> Array[String]:
	var names: Array[String] = []
	if not applies(world,record): return names
	for name_value: Variant in world.inventory:
		var item: Dictionary = world._find_catalog_item_record(str(name_value))
		if not item.is_empty() and EFFECTS.claims(item) == "teleport_location" and int(EFFECTS.location_teleport(item).get("land_id",-1)) == int(record.land_id): names.append(str(name_value))
	return names

## What to tell the player when AUTO starts here with a schedule but without
## the way back ("" = nothing).
static func warning(world: Node) -> String:
	if not world.has_method("orim_current_land"): return ""
	var land_id: int = int(world.orim_current_land().get("land_id",-1))
	if not land_id in FLOORS or not floor_item(world,land_id).is_empty(): return ""
	return "%s 이동 주문서가 없습니다 · 스케줄이 마을에 다녀오면 그곳에서 멈춥니다" % floor_name(land_id)

## The bag's item for this floor: {"name", "record", "reusable"} or {}.
static func floor_item(world: Node, land_id: int) -> Dictionary:
	var found: Dictionary = {}
	for name_value: Variant in world.inventory:
		var item_name: String = str(name_value)
		if int(world.inventory[name_value]) < 1 or world._item_locked(item_name): continue
		var item: Dictionary = world._find_catalog_item_record(item_name)
		if item.is_empty() or EFFECTS.claims(item) != "teleport_location": continue
		var contract: Dictionary = EFFECTS.location_teleport(item)
		if int(contract.get("land_id",-1)) != land_id or int(contract.get("min_level",0)) > int(world.level): continue
		if bool(contract.get("reusable",false)): return {"name":item_name,"record":item,"reusable":true}
		if found.is_empty() and not _debit(world,item_name,item).is_empty(): found = {"name":item_name,"record":item,"reusable":false}
	return found

## The bag after one scroll is spent, or {}: a physical stack through its own
## receipt, a plain name-keyed stack by its count.
static func _debit(world: Node, item_name: String, item: Dictionary) -> Dictionary:
	for entry: Variant in world.item_instances.values():
		if not entry is Dictionary or entry.get("name") != item_name: continue
		for stack: Dictionary in RAID.key_stacks(world,int(item.get("source_item_class_id",0))):
			var owned: Dictionary = stack.owned
			if str(owned.record.get("name","")) != item_name: continue
			var staged: Dictionary = STACK.stage_debit(world,[{"physical_id":str(stack.uid),"quantity":1,"expected_quantity":owned.remaining,
				"expected_remaining":int(owned.remaining)-1,"source_native_stack_receipt":owned.receipt.duplicate(true)}])
			if staged.get("ok",false): return staged.overrides
		return {}
	return {"inventory":preload("res://scripts/loot/patch523_item_use.gd").debit(world,item_name)}

static func floor_name(land_id: int) -> String:
	return EFFECTS._land_label(str(SOURCE.row("Land",land_id).get("Name","")))

static func reenter(world: Node, record: Dictionary) -> Dictionary:
	var land_id: int = int(record.land_id)
	var item: Dictionary = floor_item(world,land_id)
	if item.is_empty(): return {"ok":false,"reason":"%s 이동 주문서가 없어 마을에서 멈춥니다" % floor_name(land_id)}
	if item.reusable: return world.auto_schedule_reenter(record)
	if world.death_recovery.blocked() or int(world.hp) <= 0 or world.player.is_stunned() or world.player.is_feared() or world.player.is_held() or world.patch523_npc_spells.blocks("CannotTeleport") or STACK.busy:
		return {"ok":false,"reason":"이동 불가 상태에서는 사냥터로 돌아갈 수 없습니다"}
	var changes: Dictionary = _debit(world,item.name,item.record)
	if changes.is_empty(): return {"ok":false,"reason":"%s 사용 준비 실패 · 주문서 보존" % str(item.name)}
	var cell: Array = record.get("cell",[])
	var r: int = int(world.AUTO_SCHEDULE_REENTRY_RADIUS)
	var bounds: Array = [maxi(0,int(cell[0])-r),maxi(0,int(cell[1])-r),mini(65535,int(cell[0])+r),mini(65535,int(cell[1])+r)]
	# The debit is saved by the arrival's own checkpoint; a refused move keeps it.
	var moved: Dictionary = world.item523_teleport_land(land_id,bounds,changes)
	if not moved.get("ok",false):
		if moved.get("uncertain",false): world.patch523_owner_state_problem = "원본 물리 소비 저장 실패·결과 미확정 · 다시 불러오기 전 저장·재사용 중지"
		return {"ok":false,"reason":"%s에 다시 들어가지 못했습니다 · %s · 주문서는 그대로 있습니다." % [floor_name(land_id),str(moved.get("reason",""))]}
	world.inventory = changes.inventory
	if changes.has("item_instances"): world.item_instances = changes.item_instances
	if changes.has("consumable_state"): world.consumable_service.import_state(changes.consumable_state)
	if world.get("hud") != null and world.hud.has_method("refresh_inventory"): world.hud.refresh_inventory(world.inventory)
	return {"ok":true,"saved":bool(moved.get("saved",false)),"item":str(item.name)}
