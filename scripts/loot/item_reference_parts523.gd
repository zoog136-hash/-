extends RefCounted
## The large parts of an item's original references (buffs with their bonuses,
## card pools), read a few rows at a time before the item itself is read
## (current523_item_data.describe), which then takes them instead of reading
## them in one go: a card ticket or a skill book took 20-35 ms on a PC in one
## frame. Only the drop prewarm uses this. The readers and their results are
## the ones describe() uses; a part that is not read ahead is read there.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const BONUSES = preload("res://scripts/resources/current523_bonus_data.gd")
const BUFFS = preload("res://scripts/resources/current523_buff_data.gd")
const POOLS = preload("res://scripts/resources/current523_market_gotcha_data.gd")

static func forget() -> void:
	BUFFS.forget_ahead()
	POOLS.forget_ahead()

## What to read ahead for an item with these bonuses, one entry per part.
static func of(effects: Array[Dictionary]) -> Array:
	var parts: Array = []
	for effect: Dictionary in effects: _bonus_parts(parts,effect.definition,false)
	return parts

## Reads parts for at most about `budget_usec`, at least one unit; true once
## none is left.
static func step(parts: Array, budget_usec: int) -> bool:
	var started: int = Time.get_ticks_usec()
	while not parts.is_empty():
		var part: Array = parts[-1]
		match part[0]:
			"spell":
				parts.pop_back()
				for link: Dictionary in SOURCE.related("SpellBonus","SpellClassID",part[1]): parts.append(["bonus",link.get("BonusID")])
			"bonus":
				parts.pop_back()
				if _positive(part[1]): _bonus_parts(parts,BONUSES.describe(int(part[1])),true)
			"buff":
				if not BUFFS.describe_step(part[1],budget_usec): return false
				parts.pop_back()
			"pools":
				var ids: Array[int] = part[1]
				if part[2] >= ids.size(): parts.pop_back()
				elif not POOLS.pool_step(ids[part[2]],ids,budget_usec): return false
				else: part[2] += 1
		if Time.get_ticks_usec() - started >= budget_usec: return parts.is_empty()
	return true

## A spell's own bonuses lead to buffs only (current523_spell_data.describe).
static func _bonus_parts(parts: Array, detail: Dictionary, of_spell: bool) -> void:
	var value: Variant = detail.get("rawValue")
	if not _positive(value): return
	var unit: String = str(detail.unit.get("Name",""))
	if unit == "BuffClassID" and (of_spell or detail.type.get("Name") != "MarketPurchaseID"): parts.append(["buff",int(value)])
	elif of_spell: return
	elif detail.type.get("Name") == "MarketPurchaseID": parts.append(["pools",POOLS.pool_ids(int(value)),0])
	elif unit == "SpellClassID": parts.append(["spell",int(value)])
	elif unit == "BuffCardID":
		var spell: Variant = SOURCE.row("BuffCard",int(value)).get("SpellClassID")
		if _positive(spell): parts.append(["spell",int(spell)])

static func _positive(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) and float(value)==floorf(float(value)) and value>0 and value<=9007199254740991.0
