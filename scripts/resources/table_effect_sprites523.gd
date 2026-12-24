extends RefCounted
## Every original 523 effect sprite a table row names outside the fields the
## cook tool already lists (tools/cook/cook_actors.gd effect_sprites): lasting
## status pictures, special sprites, teleport, sprite groups and the effect
## Bonus types. The cook tool bakes them, because a phone shows an effect only
## from the cooked pack; the table test reads the same list.
## Selection of a picture only: nothing here starts, times or applies an effect.
const SOURCE = preload("res://scripts/resources/current523_source_bank.gd")
## StatusEffectAttr value kinds that are sprites: 8 = the state's own picture
## (쇼크 스턴 15873, 슬리핑 15868), 48 = the aura on the body (슬로우 18953).
## 193 and 232 hold one sprite each (26098, 26327).
const STATUS_SPRITE_KINDS: Array[int] = [8, 48, 193, 232]
## Kinds that name a SpriteGroup instead: every picture of the group lies on the
## body at once (버서커 광폭화, 버닝 하트, 하울, 우라칸, 저지먼트(디바인)).
const STATUS_GROUP_KINDS: Array[int] = [213, 261]
const STATUS_BONUSES: Array[String] = ["StatusEffectID", "SpellTriggerStatusEffectID", "RunSpriteStatusEffectID"]
## Modes and rows this offline game does not have.
const ABSENT_NAMES: Array[String] = ["이벤트", "미사용", "테스트", "TEST", "디펜스", "BattleRoyale", "LuckyDefence"]
## An aura drawn for a walking and a standing body has actions 0 and 3.
const BODY_ACTIONS: Array[int] = [0, 3]

static func _int(value: Variant) -> int:
	if value is int or value is float: return int(value)
	return int(value) if value is String and value.is_valid_int() else 0

static func absent_name(name: String) -> bool:
	for word: String in ABSENT_NAMES:
		if name.containsn(word): return true
	return false

## StatusEffectID -> [[kind, sprite], ...] of its sprite attributes. A row for
## one gender (GenderID above 0) is not part of the shared picture.
static func status_sprites() -> Dictionary:
	var out: Dictionary = {}
	var groups: Dictionary = sprite_groups()
	for row: Dictionary in SOURCE.table_rows("StatusEffectAttr"):
		var kind: int = _int(row.get("StatusEffectAttrType"))
		var value: int = _int(row.get("Value"))
		if _int(row.get("GenderID")) != 0 or value <= 0: continue
		var sprites: Array = [value] if kind in STATUS_SPRITE_KINDS else groups.get(value, []) if kind in STATUS_GROUP_KINDS else []
		if sprites.is_empty(): continue
		var id: int = _int(row.get("StatusEffectID"))
		if not out.has(id): out[id] = []
		for sprite: Variant in sprites: out[id].append([kind, _int(sprite)])
	return out

## SpriteGroupID -> its sprites, in table order.
static func sprite_groups() -> Dictionary:
	var groups: Dictionary = {}
	for row: Dictionary in SOURCE.table_rows("SpriteGroupData"):
		var id: int = _int(row.get("SpriteGroupID"))
		if not groups.has(id): groups[id] = []
		groups[id].append(row.get("SpriteID"))
	return groups

## [source, sprite] pairs in table order, each once.
static func pairs() -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	var push := func(source: String, value: Variant) -> void:
		var sprite: int = _int(value)
		var key: String = "%s:%d" % [source, sprite]
		if sprite <= 0 or seen.has(key): return
		seen[key] = true
		out.append([source, sprite])
	var kinds: Dictionary = {}
	for row: Dictionary in SOURCE.table_rows("BonusType"): kinds[_int(row.get("ID"))] = str(row.get("Name", ""))
	var absent_only: Dictionary = {} # Bonus ID -> true while only absent buffs use it
	var buffs: Dictionary = {}
	for row: Dictionary in SOURCE.table_rows("BuffClass"): buffs[_int(row.get("ID"))] = str(row.get("Name", ""))
	for row: Dictionary in SOURCE.table_rows("BuffBonus"):
		var bonus: int = _int(row.get("BonusID"))
		var absent: bool = absent_name(str(buffs.get(_int(row.get("BuffClassID")), "")))
		absent_only[bonus] = absent and bool(absent_only.get(bonus, true))
	var statuses: Dictionary = {}
	for row: Dictionary in SOURCE.table_rows("Bonus"):
		var name: String = str(kinds.get(_int(row.get("BonusTypeID")), ""))
		if bool(absent_only.get(_int(row.get("ID")), false)): continue
		if name in STATUS_BONUSES: statuses[_int(row.get("Value"))] = true
		elif name.ends_with("SpriteID") and name.contains("Effect") or name in ["AmmoExplosionSpriteID", "AmmoExplosionSpriteIDByTargetBuff", "AmmoExplosionSpriteIDByCasterBuff", "AmmoEffectSpriteIDForSpell", "PeriodicBuffSpriteID", "ChangeMissSpriteID", "VoidFieldSpriteID", "MovePenetrateSpriteID"]:
			push.call("bonus:" + name, row.get("Value"))
	for row: Dictionary in SOURCE.table_rows("BuffCardAwakenEffect"): statuses[_int(row.get("StatusEffectID"))] = true
	for row: Dictionary in SOURCE.table_rows("SpellMark"):
		for field: String in ["RangeStatusEffectID", "PivotStatusEffectID", "TargetStatusEffectID"]: statuses[_int(row.get(field))] = true
	var pictures: Dictionary = status_sprites()
	for id: int in pictures:
		if not statuses.has(id): continue
		for picture: Array in pictures[id]: push.call("status:%d" % picture[0], picture[1])
	for row: Dictionary in SOURCE.table_rows("SpecialSprite"):
		if not absent_name(str(row.get("Name", ""))): push.call("special:" + str(row.get("Name", "")), row.get("SpriteID"))
	for row: Dictionary in SOURCE.table_rows("TeleportEffect"):
		push.call("teleport", row.get("LeaveEffectSpriteID"))
		push.call("teleport", row.get("EnterEffectSpriteID"))
	# Every group by itself too: the client plays some by name, without a row
	# that points at them (광전사 레이지 58 / 68, 사신 패러독스 103 to 133).
	var groups: Dictionary = sprite_groups()
	for row: Dictionary in SOURCE.table_rows("SpriteGroup"):
		if absent_name(str(row.get("Name", ""))) or str(row.get("Name", "")).ends_with("CollapseCell"): continue
		for sprite: Variant in groups.get(_int(row.get("ID")), []): push.call("group", sprite)
	# A card's skill awakening going off, by deck and grade (value kinds 32, 42).
	for row: Dictionary in SOURCE.table_rows("BuffCardSkillAwakenValue"):
		if _int(row.get("BuffCardSkillAwakenValueTypeID")) in [32, 42]: push.call("skill_awaken", row.get("Value"))
	# An elemental weapon's hit (InvokeOption type 34) keeps its sprite in Param3.
	for row: Dictionary in SOURCE.table_rows("InvokeOption"):
		if _int(row.get("InvokeOptionTypeID")) == 34: push.call("element_weapon", row.get("Param3"))
	for entry: Array in [["SpellClass", ["CasterEffectSpriteGroupID", "AdditionalEffectSpriteGroupID"]], ["InvokeOption", ["TargetEffectSpriteGroupID", "AttackerEffectSpriteGroupID"]]]:
		for row: Dictionary in SOURCE.table_rows(entry[0]):
			if row.get("TestSpell") == true: continue
			for field: String in entry[1]:
				for sprite: Variant in groups.get(_int(row.get(field)), []): push.call("group", sprite)
	for row: Dictionary in SOURCE.table_rows("SpellClass"):
		if row.get("TestSpell") == false: push.call("hostile", row.get("HostileEffectSpriteID"))
	for entry: Array in [["GameClassSpellGroup", "EffectSpriteID"], ["TotemResonance", "EffectSpriteID"], ["SpellMoveEffect", "EffectSpriteID"], ["BuffChainingEffect", "EffectSpriteId"], ["VoidField", "EffectDefenceSpriteID"], ["SpellReduceCoolTimeEffect", "SpriteID"], ["ContractDamageLink", "TargetSpriteID"], ["ChallengeExtraRewardSection", "EffectSpriteID"]]:
		for row: Dictionary in SOURCE.table_rows(entry[0]): push.call("table:" + str(entry[0]), row.get(entry[1]))
	return out
