extends RefCounted
## One weapon-block and final-blow model for every source (titles, card
## collections, cards), read from the original 523 ConstantData at runtime
## (2026-12-10 audit: titles and collections used two different local models,
## 50%/2.0x and 100%/1.5x, neither from the original).
##
## Chances and additions stay the original BonusTypes WeaponBlock,
## FinalBlowProbability, FinalBlowAdditionalDmg, FinalBlowAdditionalScale and
## FinalBlowResistance of each source. Without a valid original constant row
## the effect does nothing: there is no local fallback number.
##
## Unit reading (to confirm with the original pack, see
## tests/original_block_final_blow_test.gd): ConstantData 52843 divides a
## blocked weapon hit (damage / Value); ConstantData 53021 is the final-blow
## base scale in 1/10000 (10000 = x1.0).
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const WEAPON_BLOCK_DIVIDER_ID: int = 52843
const FINAL_BLOW_BASE_SCALE_ID: int = 53021
const SCALE_DENOMINATOR: float = 10000.0

## {ok, value, name, type} for one original ConstantData row; ok=false when the
## original is not installed or the row has no positive numeric Value.
static func constant(id: int) -> Dictionary:
	if SOURCE.not_installed(): return {"ok":false,"id":id,"problem":"원본 미설치"}
	var row: Dictionary = SOURCE.row("ConstantData", id)
	var value: String = str(row.get("Value", "")).strip_edges()
	if row.is_empty() or not value.is_valid_float() or not is_finite(float(value)) or float(value) <= 0.0:
		return {"ok":false,"id":id,"problem":"원본 상수 없음: ConstantData#%d" % id}
	return {"ok":true,"id":id,"value":float(value),"name":str(row.get("Name","")),"type":row.get("Type")}

## The weapon-hit damage left after a successful block; unchanged without the
## original divider.
static func blocked_damage(damage: int) -> int:
	var divider: Dictionary = constant(WEAPON_BLOCK_DIVIDER_ID)
	return divided(damage, float(divider.value)) if divider.ok else damage

## Pure arithmetic of a blocked hit for a given divider (< 1: no effect).
static func divided(damage: int, divider: float) -> int:
	if divider < 1.0: return damage
	return maxi(0, int(floor(float(damage) / divider)))

## Pure arithmetic of a triggered final blow for a given base scale.
static func final_blow_damage(amount: int, scale: float, flat: int, amplification_pct: float) -> int:
	var base: float = float(amount) * scale + float(maxi(0, flat))
	return maxi(1, int(round(base * (1.0 + clampf(amplification_pct, 0.0, 300.0) / 100.0))))

## The original final-blow base multiplier; 0.0 (no final blow) without it.
static func final_blow_base_scale() -> float:
	var scale: Dictionary = constant(FINAL_BLOW_BASE_SCALE_ID)
	return float(scale.value) / SCALE_DENOMINATOR if scale.ok else 0.0

static func available() -> bool:
	return final_blow_base_scale() > 0.0

## Rolls one weapon block against a melee/ranged hit. chance_pct is the summed
## original WeaponBlock of every source. {damage, blocked}.
static func weapon_block(damage: int, kind: String, chance_pct: float, rng: RandomNumberGenerator) -> Dictionary:
	var chance: float = clampf(chance_pct, 0.0, 100.0)
	if kind not in ["melee","ranged"] or chance <= 0.0 or not constant(WEAPON_BLOCK_DIVIDER_ID).ok: return {"damage":damage,"blocked":false}
	if rng.randf() >= chance / 100.0: return {"damage":damage,"blocked":false}
	return {"damage":blocked_damage(damage),"blocked":true}

## Rolls one final blow. chance_pct, flat and amplification_pct are the summed
## original FinalBlowProbability, FinalBlowAdditionalDmg and
## FinalBlowAdditionalScale of every source. {damage, triggered}.
static func final_blow(amount: int, chance_pct: float, flat: int, amplification_pct: float, rng: RandomNumberGenerator) -> Dictionary:
	var scale: float = final_blow_base_scale()
	var chance: float = clampf(chance_pct, 0.0, 100.0)
	if amount <= 0 or scale <= 0.0 or chance <= 0.0 or rng.randf() >= chance / 100.0: return {"damage":amount,"triggered":false}
	return {"damage":final_blow_damage(amount, scale, flat, amplification_pct),"triggered":true}
