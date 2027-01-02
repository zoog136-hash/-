extends RefCounted
## How much of a monster's 다이아 and 퓨어 엘릭서 comes out (user decision
## 2027-01-02: "확률 절반으로 낮추고 양도 30%수준으로"). Every number is in
## data/config/hunt_drop_rates523.json. Only world._roll_drop asks: boxes,
## quests, shops and crafting give what they gave. Each has its own random
## stream, so no other drop and not the world's own stream changes.
const PATH := "res://data/config/hunt_drop_rates523.json"
static var _rules: Dictionary = {}

static func rules() -> Dictionary:
	if _rules.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary: _rules = parsed
	return _rules

## The 다이아 of one kill that pays adena, 0 for none. `chance` and `units`: a
## boss of the world and master dungeons (monster.drop_factors).
static func diamonds(rng: RandomNumberGenerator, chance: float = 1.0, units: int = 1) -> int:
	var amount: int = rng.randi_range(1, 10)
	if rng.randf() >= minf(1.0, float(rules().get("diamond_chance", 1.0)) * chance): return 0
	return maxi(1, roundi(float(amount * units) * float(rules().get("diamond_quantity_share", 1.0))))

## The rolled drops without those a share of which is kept back. Nothing comes
## in their place.
static func kept(entries: Array[Dictionary], rng: RandomNumberGenerator, chance: float = 1.0) -> Array[Dictionary]:
	var shares: Dictionary = rules().get("kept_share", {})
	return entries.filter(func(entry: Dictionary) -> bool:
		var proof: Variant = entry.get("source_m_drop_proof")
		var share: Variant = shares.get(str(int(proof.get("source_item_class_id", 0)))) if proof is Dictionary else null
		return share == null or rng.randf() < minf(1.0, float(share) * chance))
