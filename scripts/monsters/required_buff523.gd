extends RefCounted
## NpcAttribute type 421: the BuffClass a character needs to hurt the monster. In
## play only on 에이션트 가디언 of 잊혀진 섬 (53571 and its second form 53064), whose
## BuffClass 55261 죽음의 기운 says "에이션트 가디언 타격 가능". 골렘 추적자 카르엔
## (EarthObjectClass 4013) stands on that island and gives it for nothing
## (EarthObjectBuffCost 122) for 7,200 s; it only runs there (ValidLand 44544).
## Without it the boss loses no HP and AUTO passes it by. AI users count as having
## it (user decision 2026-12-31).
## A buff no town NPC gives is not asked for: 기르타스 and 진 기르타스 (64852, 64862)
## name 62142 용자의 증명, which nothing in this game hands out, and the paid raid
## could not be won. The same for 파푸리온's 에바의 삼지창 (61063).
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const NEEDED_TYPE: int = 421
const DURATION_TYPE: int = 34
const BUFF_UNIT: int = 16
const HINT_MSEC: int = 3000
static var _needed: Dictionary = {}
static var _generation: int = -1
static var _hinted_at: int = -HINT_MSEC

## The BuffClass an attacker of this NpcClass needs, 0 for none.
static func needed(npc_id: int) -> int:
	if npc_id < 1: return 0
	if _generation != SOURCE.cache_generation():
		_needed.clear()
		_generation = SOURCE.cache_generation()
	if _needed.has(npc_id): return _needed[npc_id]
	var buff: int = 0
	for row: Dictionary in SOURCE.related("NpcAttribute", "NpcClassID", npc_id):
		if int(row.get("NpcAttributeTypeID", 0)) == NEEDED_TYPE and _is_given(int(row.get("Value", 0))): buff = int(row.Value)
	if not SOURCE.not_installed(): _needed[npc_id] = buff
	return buff

## Whether some town NPC gives this buff (given_by).
static func _is_given(buff: int) -> bool:
	return SOURCE.related("EarthObjectUnit", "Value", buff).any(func(row: Dictionary) -> bool: return int(row.get("UnitID", 0)) == BUFF_UNIT)

static func held(world: Object, buff: int) -> bool:
	var buffs: Variant = world.get("active_item_buffs") if is_instance_valid(world) else null
	if not buffs is Dictionary: return true
	for value: Variant in buffs.values():
		if value is Dictionary and value.get("source_buff_class") is Dictionary and int(value.source_buff_class.get("ID", 0)) == buff and float(value.get("remaining", 0.0)) > 0.0: return true
	return false

## Tells where the buff comes from, not on every hit.
static func hint(world: Object, buff: int) -> void:
	var now: int = Time.get_ticks_msec()
	if now - _hinted_at < HINT_MSEC or world.get("hud") == null: return
	_hinted_at = now
	world.hud.show_message("%s 버프가 있어야 피해를 줄 수 있습니다. 골렘 추적자 카르엔에게 받으세요." % _title(buff))

static func _title(buff: int) -> String:
	return str(SOURCE.row("DescData_Korean", int(SOURCE.row("BuffClass", buff).get("DescID", 0))).get("Description", "")).strip_edges()

## The buff this town NPC gives, or 0: its own BuffClass unit, one some monster
## asks for.
static func given_by(npc: Dictionary) -> int:
	for row: Dictionary in SOURCE.related("EarthObjectUnit", "EarthObjectClassID", int(npc.get("source523_earth_object_class_id", -1))):
		var buff: int = int(row.get("Value", 0))
		if int(row.get("UnitID", 0)) == BUFF_UNIT and not SOURCE.related("NpcAttribute", "Value", buff).filter(func(need: Dictionary) -> bool: return int(need.get("NpcAttributeTypeID", 0)) == NEEDED_TYPE).is_empty(): return buff
	return 0

## The player takes the buff from the NPC next to them; again at full time.
static func take(world: Node, npc: Dictionary, buff: int) -> bool:
	var seconds: float = 0.0
	for row: Dictionary in SOURCE.related("EarthObjectAttribute", "EarthObjectClassID", int(npc.source523_earth_object_class_id)):
		if int(row.get("EarthObjectAttributeTypeID", 0)) == DURATION_TYPE: seconds = float(row.Value)
	var source: Dictionary = SOURCE.row("BuffClass", buff)
	var lands: Array = []
	for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", buff):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", 0)))
		if SOURCE.row("BonusType", int(bonus.get("BonusTypeID", 0))).get("Name") == "ValidLand": lands.append(int(bonus.Value))
	var title: String = _title(buff)
	if seconds <= 0.0 or source.is_empty() or title.is_empty() or world.hp <= 0: return false
	var value: Dictionary = {"remaining":seconds, "duration":seconds, "source_buff_class":source.duplicate(true), "source_buff_group":SOURCE.row("BuffGroup", int(source.get("BuffGroupID", 0))).duplicate(true), "source_snapshot":"patch523"}
	if not lands.is_empty(): value["source_valid_land_ids"] = lands
	world.active_item_buffs[title] = value
	world.hud.show_message("%s · %s" % [title, world._format_seconds_short(seconds)])
	world.hud.append_log("%s에게 %s 버프를 받았습니다" % [str(npc.get("name", "카르엔")), title])
	world._update_hud("required_buff523.take")
	world._request_play_save()
	return true
