extends RefCounted
## 보유 칭호 (ItemBonus `ItemPossessionAppellationID`) — TWILIGHT 근사, 지시 2026-11-16.
## The original row names an Appellation (호칭); its RewardID is a BuffClass
## (the same join protection523_source reads). The table has no rule for how
## several held titles combine, so (근거 약함, conservative) only ONE title is
## active: the held one with the highest Appellation.Priority (then the highest ID).
## Its BuffBonus rows that have an existing receiver go through
## world._active_item_buff_total; the rest are listed in `unmapped`.
## PvP rows stay PvP-only (user decision 2026-12-07/2026-12-10): world._pvp_stat
## reads pvp_damage_reduction and pvp_reduction_ignore against AI users only,
## never against monsters.
## docs/items523_remaining_missing_rules.md 18.2.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const ENABLED := true
## BonusType -> [buff key, divisor] (Percentage is 1/10000 of a percent). A row
## with a target is "Name:ApplicationTypeID:TargetID" (2:6 = Stun; the title of
## #218264 also has 2:7 Hold, which has no receiver here).
const RECEIVERS := {
	"ExperienceAdditionPercent":["xp",10000], "PVEDamageReduction":["pve_damage_reduction",1], "PVPDamageReduction":["pvp_damage_reduction",1],
	"PVEDamageReductionPercent":["pve_damage_reduction_pct",10000], "DamageReductionPercent":["pve_damage_reduction_pct",10000], "PVPPierceDamageReductionPercent":["pvp_damage_pct",10000],
	"DamageReduction":["damage_reduction",1], "MeleeHit":["melee_accuracy",1], "RangeHit":["ranged_accuracy",1], "MagicHit":["magic_accuracy",1],
	"ArmorClass":["def",1], "MagicResist":["mr",1], "AttackSpeedBonus":["attack_speed",10000], "MoveSpeedBonus":["move_speed",10000],
	"HPPlus":["hp_flat",1], "RangeEvasion":["ranged_evasion",1], "EinasadSavingPercent":["ain_saving_pct",10000],
	"PiercePVPDamageReduction":["pvp_reduction_ignore",1], "SpecialResistance:2:6":["stun_resistance",10000]}

var world: Node = null
var _checked_ms: int = -100000
var _active: Dictionary = {}
var _cache: Dictionary = {}
var _appellation_memo: Dictionary = {}
## Item definitions read by active() so far (the regression test reads it).
var definition_reads: int = 0

func configure(owner: Node) -> void:
	world = owner

static func appellation_of(record: Dictionary) -> int:
	if record.get("source_m_native_item") != true: return 0
	for row: Dictionary in D.item_definition(record).get("item_bonus", []):
		if str(row.get("bonus_type",{}).get("Name","")) != "ItemPossessionAppellationID": continue
		var bonus: Dictionary = row.get("bonus",{})
		if int(bonus.get("BonusApplicationTypeID",0)) == 0 and typeof(bonus.get("Value")) in [TYPE_INT,TYPE_FLOAT] and int(bonus.Value) > 0: return int(bonus.Value)
	return 0

## {id, name, buff_id, values{key:int}, unmapped[]} for one Appellation.
func title(id: int) -> Dictionary:
	if _cache.has(id): return _cache[id]
	var row: Dictionary = SOURCE.row("Appellation", id)
	var out: Dictionary = {}
	if not row.is_empty() and row.get("IsTest") != true:
		var name_value: String = str(row.get("Name",""))
		var title_row: Dictionary = SOURCE.row("AppellationTitle", int(row.get("TitleID",0)))
		if not title_row.is_empty(): name_value = str(SOURCE.row("DescData_Korean", int(title_row.get("DescID",0))).get("Description", name_value))
		out = {"id":id, "name":name_value, "priority":int(row.get("Priority",0)), "buff_id":int(row.get("RewardID",0)), "values":{}, "general_reduction_pct":0, "unmapped":[]}
		for link: Dictionary in SOURCE.related("BuffBonus","BuffClassID",int(row.get("RewardID",0))):
			var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID",0)))
			var kind: String = str(SOURCE.row("BonusType", int(bonus.get("BonusTypeID",0))).get("Name",""))
			if int(bonus.get("BonusApplicationTypeID",0)) != 0: kind += ":%d:%d" % [int(bonus.BonusApplicationTypeID), int(bonus.get("BonusApplicationTargetID",0))]
			if not RECEIVERS.has(kind): out.unmapped.append(kind); continue
			var key: String = str(RECEIVERS[kind][0])
			var amount: int = int(float(bonus.get("Value",0)) / float(RECEIVERS[kind][1]))
			out.values[key] = int(out.values.get(key,0)) + amount
			if kind == "DamageReductionPercent": out.general_reduction_pct = int(out.general_reduction_pct) + amount
	_cache[id] = out
	return out

## The one active held title (refreshed at most once a second).
func active() -> Dictionary:
	var now: int = Time.get_ticks_msec()
	if now - _checked_ms < 1000: return _active
	_checked_ms = now
	_active = {}
	if not ENABLED or world == null: return _active
	# appellation_of() reads each item's full original definition; the item
	# definition cache holds 64, so a large bag rebuilt every definition once a
	# second (Twm diag 2026-11-29, 300-item bag: ~160 definition builds/s).
	# Keep each instance's answer while its record contents and the
	# definition cache generation are the same. A bag transaction that stages
	# a deep copy of item_instances leaves new record objects with the same
	# contents: compare them by value (523 phone:
	# hud.titles_badge 0.7-1 s after each 거래소 purchase, 360-item bag).
	# The signature still catches a record changed in place.
	var generation: int = SOURCE.cache_generation()
	var next_memo: Dictionary = {}
	for key: Variant in world.item_instances:
		var value: Variant = world.item_instances[key]
		if not value is Dictionary or not (value as Dictionary).get("record") is Dictionary: continue
		var record: Dictionary = value.record
		var kept: Variant = _appellation_memo.get(key)
		var id: int = 0
		var signature: int = 0
		var reused: bool = false
		if kept is Array and kept[1] == generation:
			var previous: Dictionary = kept[0]
			# The usual second: nothing about this item changed.
			if is_same(previous, record) and record.is_read_only() and kept[2] <= 0:
				next_memo[key] = kept
				continue
			# A locked record (save_provenance_trim.lock_records) cannot change in
			# place, so the same or an equal locked record needs no hash.
			if previous.is_read_only() and (is_same(previous, record) or previous == record):
				reused = true
				signature = int(kept[3])
			else:
				signature = hash(record)
				reused = kept[3] == signature and (is_same(previous, record) or previous == record)
			if reused: id = int(kept[2])
		if not reused:
			if signature == 0: signature = hash(record)
			id = appellation_of(record)
			definition_reads += 1
		next_memo[key] = [record, generation, id, signature]
		if id <= 0 or int(world.inventory.get(str(value.get("name","")),0)) <= 0: continue
		var candidate: Dictionary = title(id)
		if candidate.is_empty(): continue
		if _active.is_empty() or int(candidate.priority) > int(_active.priority) or (int(candidate.priority) == int(_active.priority) and id > int(_active.id)): _active = candidate
	_appellation_memo = next_memo
	return _active

func buff_value(key: String) -> int:
	# The part of pve_damage_reduction_pct that also counts against AI users.
	if key == "damage_reduction_pct": return int(active().get("general_reduction_pct",0))
	return int(active().get("values",{}).get(key,0))

func display_name() -> String:
	return str(active().get("name",""))
