extends RefCounted
## 지배 부적 소지 효과 (TWILIGHT 근사, 사용자 지시 2026-11-16).
## Original rows on a 지배 부적: IgnoreNoTeleport (IsPossession, BonusApplicationType
## 11 = Land, target = that floor's Land) and PossessItemSpellClassID 107943
## "지배자의 응시". The item's own original description (DescData, e.g. #122424)
## states the rest: "N층 지배 부적 소지 시 오만의 탑 N층에서 텔레포트 가능 · 오만의 탑
## 지배 부적 효과 적용 — 근거리/원거리 대미지 +3, 근거리/원거리 명중 +3, 마법 명중 +3,
## SP +3, 경험치 획득량 증가 +20%, 지배석 상자 드랍 확률 증가 +25%, 스킬: 지배자의 응시".
## Applied while the player stands in a Land one of the carried 지배 부적 names:
##  - teleport (순간이동) is allowed there despite NoTeleport;
##  - the listed numbers go through the existing item-buff sums (_active_item_buff_total).
## Other carried items' plain numeric rows: carried_totals() below.
## Not applied: the 지배석 상자 drop rate (no per-box drop multiplier consumer) and
## the 지배자의 응시 object finder (no finder consumer).
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const ENABLED := true
## Keys of world._active_item_buff_total from the item description.
const BONUS := {"melee_damage":3, "ranged_damage":3, "melee_accuracy":3, "ranged_accuracy":3, "magic_accuracy":3, "sp":3, "xp":20}

var world: Node = null
var _lands: Dictionary = {}
## ItemClass ID -> the Lands its original definition's IsPossession
## IgnoreNoTeleport rows name (usually none). lands() ran item_definition()
## (a full original description, ~264 KB) for every carried physical once a
## second; with more distinct items than the definition LRU holds it rebuilt
## all of them each second. Kept per definition-cache generation, for every
## World of this process (the next character entered asks for the same items).
static var _class_lands: Dictionary = {}
static var _class_lands_generation: int = -1
var _checked_ms: int = -100000
var _land_ms: int = -100000
var _land: int = -1

func configure(owner: Node) -> void:
	world = owner

## Lands where a carried item ignores NoTeleport (refreshed at most once a second).
func lands() -> Dictionary:
	var now: int = Time.get_ticks_msec()
	if now - _checked_ms < 1000: return _lands
	_checked_ms = now
	_lands = {}
	if not ENABLED or world == null: return _lands
	var generation: int = ROWS.cache_generation()
	if generation != _class_lands_generation:
		_class_lands.clear()
		_class_lands_generation = generation
	for value: Variant in world.item_instances.values():
		if not value is Dictionary or not (value as Dictionary).get("record") is Dictionary: continue
		var record: Dictionary = value.record
		if record.get("source_m_native_item") != true: continue
		# An item whose class names no such Land adds nothing whatever its
		# record; only those that do take the exact per-record check below.
		if not _class_has_lands(int(record.get("source_item_class_id", -1))): continue
		for row: Dictionary in D.item_definition(record).get("item_bonus", []):
			if str(row.get("bonus_type",{}).get("Name","")) != "IgnoreNoTeleport" or row.get("IsPossession") != true: continue
			var bonus: Dictionary = row.get("bonus",{})
			if int(bonus.get("BonusApplicationTypeID",0)) == 11 and int(bonus.get("Value",0)) == 1: _lands[int(bonus.get("BonusApplicationTargetID",0))] = true
	return _lands

func _class_has_lands(class_id: int) -> bool:
	if not _class_lands.has(class_id):
		var found: bool = false
		# The whole definition only of an item with a possession row: reading
		# it for every item of the bag was most of the first stats of a load.
		var held: bool = ROWS.related("ItemBonus", "ItemClassID", class_id).any(func(row: Dictionary) -> bool: return row.get("IsPossession") == true)
		for row: Dictionary in D.definition_id(str(class_id)).get("item_bonus", []) if held else []:
			if str(row.get("bonus_type",{}).get("Name","")) != "IgnoreNoTeleport" or row.get("IsPossession") != true: continue
			var bonus: Dictionary = row.get("bonus",{})
			if int(bonus.get("BonusApplicationTypeID",0)) == 11 and int(bonus.get("Value",0)) == 1: found = true
		_class_lands[class_id] = found
	return bool(_class_lands[class_id])

func current_land() -> int:
	var now: int = Time.get_ticks_msec()
	if now - _land_ms < 500: return _land
	_land_ms = now
	_land = -1
	if world != null and world.has_method("orim_current_land") and world.has_method("current523_aden_source_active") and world.current523_aden_source_active():
		_land = int(world.orim_current_land().get("land_id", -1))
	return _land

func active() -> bool:
	if not ENABLED: return false
	var held: Dictionary = lands()
	return not held.is_empty() and held.has(current_land())

func ignores_no_teleport() -> bool:
	return active()

func buff_value(key: String) -> int:
	var carried: int = int(carried_totals().get(key, 0))
	if not BONUS.has(key) or not active(): return carried
	return int(BONUS[key]) + carried

## 소지 효과 (ItemBonus.IsPossession, TWILIGHT 근사, 2026-12-08): the original
## rows of carried items whose effect is a plain number the game already reads
## through _active_item_buff_total (or _pvp_stat for PvP rows, AI users only):
## 서클릿 6종, 발록의 가호, 사전예약 마도구 (PVE 대미지 리덕션), 현충일 훈장,
## 이벨빈의 모루, 혈맹 기부 성배 3종, 정상/불멸/파멸의 가호 (PvP; 불멸/파멸 are
## added by protection523 when it counts the carried one, never by both).
## [field, unit]; Percentage is divided by its UIUnit Denominator (10000) and a
## fraction of a point is not applied. SpecialResistance only for its Stun target.
## Rules not in the tables (approximations): an item counts while it is in the
## bag (not the warehouse), once per ItemClass however many copies are carried
## (CanOverlapPossession is recorded, not applied), and different items add up.
## Not applied: IgnoreNoTeleport (above), PossessionBuffCardID, Alignment*,
## ActivateNagvasArtifact, RepeatedGiveReward.
const CARRY := {"PVEDamageReduction":["pve_damage_reduction","Value"],"DamageReduction":["damage_reduction","Value"],
	"HPPlus":["hp_flat","Value"],"MeleeDamage":["melee_damage","Value"],"RangeDamage":["ranged_damage","Value"],
	"MagicDamage":["magic_damage","Value"],"SpellPower":["sp","Value"],"MeleeHit":["melee_accuracy","Value"],
	"RangeHit":["ranged_accuracy","Value"],"MagicHit":["magic_accuracy","Value"],
	"ExperienceAdditionPercent":["xp","Percentage"],"SpecialResistance":["stun_resistance","Percentage"],
	"PVPDamageReduction":["pvp_damage_reduction","Value"],"PVPDamageReductionPercent":["pvp_damage_reduction_pct","Percentage"]}
## ItemClass ID -> {field: value} of its carry rows ({} for most items).
static var _carry_class: Dictionary = {}
static var _carry_class_generation: int = -1
var _carry_totals: Dictionary = {}
var _carry_ms: int = -100000
## uid -> [locked record, its ItemClass ID or 0]; bag key -> plain_key_id().
var _held_ids: Dictionary = {}
var _name_ids: Dictionary = {}
## ItemClass IDs whose carry rows are counted now (diagnostics/tests).
var carried_classes: Array = []

## {field: total} of the carried items' rows (refreshed at most once a second).
func carried_totals() -> Dictionary:
	var now: int = Time.get_ticks_msec()
	if now - _carry_ms < 1000: return _carry_totals
	_carry_ms = now
	refresh_carried()
	return _carry_totals

func refresh_carried() -> void:
	_carry_totals = {}
	carried_classes = []
	if not ENABLED or world == null or ROWS.not_installed(): return
	var generation: int = ROWS.cache_generation()
	if generation != _carry_class_generation:
		_carry_class.clear()
		_carry_class_generation = generation
	var ids: Dictionary = {}
	var held: Dictionary = {}
	for uid: Variant in world.item_instances:
		var value: Variant = world.item_instances[uid]
		if not value is Dictionary: continue
		var record: Variant = value.get("record")
		if not record is Dictionary: continue
		# A locked record (save_provenance_trim) cannot change: the same object
		# is the same item, without reading it once a second.
		var kept: Variant = _held_ids.get(uid)
		if not (kept is Array and is_same(kept[0], record)):
			kept = [record, int(record.get("source_item_class_id", 0)) if record.get("source_m_native_item") == true else 0]
		if (record as Dictionary).is_read_only(): held[uid] = kept
		if kept[1] > 0: ids[kept[1]] = true
	_held_ids = held
	if _name_ids.size() > world.inventory.size() + 256: _name_ids.clear()
	for key: Variant in world.inventory:
		var amount: Variant = world.inventory[key]
		if not (amount is int or amount is float) or int(amount) < 1: continue
		if not _name_ids.has(key): _name_ids[key] = plain_key_id(str(key))
		var id: int = _name_ids[key]
		if id > 0: ids[id] = true
	var sorted: Array = ids.keys()
	sorted.sort()
	for id: int in sorted:
		var effects: Dictionary = class_carry(id)
		if effects.is_empty(): continue
		carried_classes.append(id)
		if _protection_counts(id) or _grail_counts(id): continue
		for field: String in effects: _carry_totals[field] = int(_carry_totals.get(field, 0)) + int(effects[field])

## True when protection523.effects() already gives this carried 가호's rows.
func _protection_counts(id: int) -> bool:
	var owner: Variant = world.get("protection523")
	if owner == null or owner.save_blocked or not owner.source.get("definitions",{}).has(str(id)): return false
	return not owner.owned_key(id, world.inventory).is_empty()

## True when unconfirmed523's grail owner already gives this 성배's rows, once
## for every copy (CanOverlapPossession).
func _grail_counts(id: int) -> bool:
	var owner: Variant = world.get("unconfirmed523")
	return owner != null and owner.has_method("counts_grail") and owner.counts_grail(id)

## The ItemClass ID of an original stack's plain bag key ("이름 · 원본#ID"), else 0.
static func plain_key_id(key: String) -> int:
	const MARK: String = " · 원본#"
	var at: int = key.rfind(MARK)
	if at < 0: return 0
	var digits: String = key.substr(at + MARK.length())
	return int(digits) if digits.is_valid_int() and not digits.begins_with("-") and not digits.begins_with("+") else 0

func class_carry(id: int) -> Dictionary:
	if not _carry_class.has(id): _carry_class[id] = carry_rows(id)
	return _carry_class[id]

## {field: value} from one ItemClass's verified IsPossession rows.
static func carry_rows(id: int) -> Dictionary:
	var out: Dictionary = {}
	for row: Dictionary in ROWS.related("ItemBonus", "ItemClassID", id):
		if row.get("IsPossession") != true or not ROWS.declared_exclusion("ItemBonus", row).is_empty(): continue
		var bonus: Dictionary = ROWS.row("Bonus", int(row.get("BonusID", -1)))
		if bonus.is_empty() or not ROWS.declared_exclusion("Bonus", bonus).is_empty() or not (bonus.get("Value") is int or bonus.get("Value") is float) or int(bonus.Value) <= 0: continue
		var kind: Dictionary = ROWS.row("BonusType", int(bonus.get("BonusTypeID", -1)))
		var spec: Array = CARRY.get(str(kind.get("Name", "")), [])
		if spec.is_empty(): continue
		var unit: Dictionary = ROWS.row("Unit", int(kind.get("UnitID", -1)))
		if str(unit.get("Name", "")) != spec[1]: continue
		var application: int = int(bonus.get("BonusApplicationTypeID", -1)); var target: int = int(bonus.get("BonusApplicationTargetID", -1))
		if kind.Name == "SpecialResistance":
			if str(ROWS.row("BonusApplicationType", application).get("Name", "")) != "SpecialResistanceType" or str(ROWS.row("SpecialResistanceType", target).get("Name", "")) != "Stun": continue
		elif application != 0 or target != 0: continue
		var value: int = int(bonus.Value)
		if spec[1] == "Percentage":
			var display: Array[Dictionary] = ROWS.related("UIUnit", "UnitID", int(unit.get("ID", -1)))
			if display.size() != 1 or int(display[0].get("Denominator", 0)) <= 0 or value % int(display[0].Denominator) != 0: continue
			value /= int(display[0].Denominator)
		out[spec[0]] = int(out.get(spec[0], 0)) + value
	return out
