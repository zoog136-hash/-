extends RefCounted
## MR lowers the damage of a monster's magic (user decision 2026-12-25):
##   damage x 100 / (100 + min(MR, 160))
## 100 is ConstantData 53461 MRDamageDecreaseConstantValue and 160 is 52353
## MREfficiencyDrop. TWILIGHT reading, no original row states the formula: the
## curve follows two 리니지M measurements (inven 5056/4322, news 183568), and the
## full stop at 160 follows from the name only, which says the efficiency drops.
## Without the original rows nothing is reduced. This is the only place that
## computes it; MR's part in the hit chance is physical_resolution.gd.
const ORIGINAL = preload("res://scripts/combat/original_block_final_blow.gd")
const DECREASE_ID: int = 53461
const EFFICIENCY_ID: int = 52353
static var _decrease: float = 0.0
static var _limit: float = 0.0

## The part of the damage that is left. A negative MR counts as 0.
static func share(mr: int, decrease: float, limit: float) -> float:
	return decrease / (decrease + clampf(float(mr), 0.0, limit)) if decrease > 0.0 else 1.0

static func taken(damage: int, mr: int) -> int:
	if damage <= 0: return damage
	if _decrease <= 0.0:
		var decrease: Dictionary = ORIGINAL.constant(DECREASE_ID)
		var limit: Dictionary = ORIGINAL.constant(EFFICIENCY_ID)
		if not decrease.ok or not limit.ok: return damage
		_limit = float(limit.value)
		_decrease = float(decrease.value)
	return maxi(1, roundi(float(damage) * share(mr, _decrease, _limit)))
