extends RefCounted
## Original 523 PvP ranking rows: PVPRank (rank bands) -> BuffClass ->
## BuffBonus -> Bonus, and the ConstantData refresh interval and list size.
## Read once from the installed definitions; {} without them.
const ROWS := preload("res://scripts/resources/current523_definition_rows.gd")
const REFRESH_SECONDS_ID := 53683 # PVPPointRankRefreshTime
const RANK_COUNT_ID := 53693 # PVPPointRankCount
## BonusType -> the key an existing receiver reads. A type without one stays
## in the band's `unapplied` list: shown as original text, never applied. A
## percent is kept in whole percent, the unit of every critical rate here.
const RECEIVERS := {"PVPDamageReduction":"pvp_damage_reduction","FreeExpRestorationBonus":"free_exp_restoration","PVPWeaponCritical":"pvp_weapon_critical"}
const RETRY_MS := 5000
static var _read: Dictionary = {}
static var _generation: int = -1
static var _checked_ms: int = -RETRY_MS

## {"refresh_seconds","count","bands":[{"min","max","buff_id","row","name",
## "values":{key:int},"lines":[text],"unapplied":[text]}]} or {}.
static func tables() -> Dictionary:
	if not _read.is_empty() and _generation == ROWS.cache_generation(): return _read
	var now: int = Time.get_ticks_msec()
	if _read.is_empty() and now - _checked_ms < RETRY_MS: return {}
	_checked_ms = now
	_read = {}
	if ROWS.not_installed(): return {}
	var interval: String = str(ROWS.row("ConstantData", REFRESH_SECONDS_ID).get("Value",""))
	var count: String = str(ROWS.row("ConstantData", RANK_COUNT_ID).get("Value",""))
	if not interval.is_valid_int() or not count.is_valid_int() or int(interval) <= 0 or int(count) <= 0: return {}
	var bands: Array = []
	for rank: Dictionary in ROWS.rows("PVPRank"):
		var band: Dictionary = _band(rank)
		if band.is_empty(): return {}
		bands.append(band)
	if bands.is_empty(): return {}
	bands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.min) < int(b.min))
	_generation = ROWS.cache_generation()
	_read = {"refresh_seconds":int(interval),"count":int(count),"bands":bands}
	return _read

static func _band(rank: Dictionary) -> Dictionary:
	var buff_id: int = int(rank.get("BuffClassID",0))
	var row: Dictionary = ROWS.row("BuffClass", buff_id)
	if row.is_empty(): return {}
	var band: Dictionary = {"min":int(rank.get("RankMin",0)),"max":int(rank.get("RankMax",0)),"buff_id":buff_id,"row":row,
		"name":_desc(int(row.get("DescID",0))),"values":{},"lines":[],"unapplied":[]}
	for link: Dictionary in ROWS.related("BuffBonus", "BuffClassID", buff_id):
		var bonus: Dictionary = ROWS.row("Bonus", int(link.get("BonusID",0)))
		var type: Dictionary = ROWS.row("BonusType", int(bonus.get("BonusTypeID",0)))
		if type.is_empty(): return {}
		var text: String = _line(type, int(bonus.get("Value",0)))
		band.lines.append(text)
		var kind: String = str(type.get("Name",""))
		var plain: bool = int(bonus.get("BonusApplicationTypeID",0)) == 0 and int(link.get("CharacterLevel",0)) == 0 and int(link.get("CharacterClass",0)) == 0
		if plain and RECEIVERS.has(kind): band.values[RECEIVERS[kind]] = int(band.values.get(RECEIVERS[kind],0)) + int(bonus.get("Value",0)) / maxi(1, _denominator(type))
		else: band.unapplied.append(text)
	return band

## "<BonusType name> <prefix><value><unit>"; UIUnit.Denominator marks a percent.
static func _line(type: Dictionary, value: int) -> String:
	var denominator: int = _denominator(type)
	var number: String = str(value) if denominator <= 0 else String.num(float(value) / float(denominator), 2).trim_suffix(".0") + "%"
	return "%s %s%s" % [_desc(int(type.get("DescID",0))), _desc(int(type.get("ValuePrefixDescID",0))), number]

static func _denominator(type: Dictionary) -> int:
	return int(ROWS.row("UIUnit", int(type.get("UnitID",0))).get("Denominator",0))

static func _desc(id: int) -> String:
	if id <= 0: return ""
	var found: Array[Dictionary] = ROWS.related("DescData_Korean", "ID", id)
	return str(found[-1].get("Description","")).strip_edges() if not found.is_empty() else ""

static func band_of(source: Dictionary, rank: int) -> Dictionary:
	for band: Dictionary in source.get("bands", []):
		if rank >= int(band.min) and rank <= int(band.max): return band
	return {}
