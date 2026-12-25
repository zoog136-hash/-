extends RefCounted
## Original weight penalty of HP/MP regeneration: ConstantData 332
## WeightPenaltyLevel1 and UITextData_Korean 11272 "무게 게이지가 50%를 넘어
## HP,MP가 회복되지 않습니다". RegenHP / RegenMP stop from half the capacity on,
## whatever gives them (item, enchant rank, set, collection, card, growth,
## monster book, combination, the running food, potion and scroll buffs - for
## these no original text names the limit, it is inferred from the same rows
## (world._tick_item_buffs)); AbsoluteRegenHP / AbsoluteRegenMP and
## HPMPRegenOverWeight do not. HPRegenOverWeightProbability (헤라클레스) and
## MPRegenOverWeightProbability keep their percent. The user's own 30-second +5
## (docs/TWILIGHT_UNIQUE_HP_MP_RULES.md) and the star enchant's HPRestoration /
## MPRestoration are other rules and go on.
const SUBSLOT = preload("res://scripts/cards/native_doll_subslot.gd")
const RANK_WEIGHT = preload("res://scripts/ai_users/rank_weight523.gd")

## True while the carried weight stops RegenHP / RegenMP: the same limit as
## patch523_passive_items.tick, which pays the items' own rows.
static func stopped(world: Node) -> bool:
	if int(world.equipment_effects.get("source_item_passives", {}).get("HPMPRegenOverWeight", 0)) > 0: return false
	return world._inventory_total_weight() * 2 >= world._carrying_capacity() and not RANK_WEIGHT.keeps_recovery(world)

## What one recovery pays of `total`, of which `always` has no weight limit.
static func paid(world: Node, total: int, always: int, mana: bool) -> int:
	if total <= always or not stopped(world): return total
	var kept: float = clampf(float(world.original_skills.stat("mpRegenOverWeightPct" if mana else "hpRegenOverWeightPct")), 0.0, 100.0) if world.get("original_skills") != null else 0.0
	return always + int(floor(float(total - always) * kept / 100.0 + 0.0001))

## {"hp","mp"} of the worn cards' AbsoluteRegen rows, which their record holds
## in one number with RegenHP / RegenMP.
static func card_absolute(world: Node) -> Dictionary:
	var out: Dictionary = {"hp":0, "mp":0}
	for category: String in ["변신", "마법인형", "성물"]:
		var value: Variant = world.equipped_catalog.get(category, {})
		if not value is Dictionary or (value as Dictionary).is_empty(): continue
		for row: Dictionary in world._verified_catalog_record(category, value).get("source_bonuses", []): _add(out, row.get("bonus_type", {}), row.get("bonus", {}))
	for relic: bool in [false, true]:
		var identity: String = world.option_awakening.active_subslot_identity(relic)
		if identity.is_empty(): continue
		for row: Dictionary in SUBSLOT.subslot_row(identity).get("effects", []): _add(out, row.get("type", {}), row.get("bonus", {}))
	return out

static func _add(out: Dictionary, type: Dictionary, bonus: Dictionary) -> void:
	var key: String = {"AbsoluteRegenHP":"hp", "AbsoluteRegenMP":"mp"}.get(str(type.get("Name", "")), "")
	if not key.is_empty(): out[key] += maxi(0, int(bonus.get("Value", 0)))
