extends RefCounted
## The data half of class_extras523.gd, for player_skills523. It names no game
## class: whatever this file reaches becomes an input of the native item
## template bake (native_item_templates_narrow_key_test).
const PATH := "res://data/skills/class_extras523.json"
static var _data: Dictionary = {}

static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary and parsed.get("schema") == 1 else {"skills":{}, "taunts":{}}
	return _data

static func entry(id: String) -> Dictionary: return data().skills.get(id, {})

## 플링: the weapon hit of the spell's own AmmoClassID, before its child spells.
static func with_weapon_hit(id: String, child: Dictionary) -> Dictionary:
	var hit: Dictionary = entry(id).get("weapon_hit", {})
	if hit.is_empty(): return child
	return {"spell_id":int(hit.spell), "name":str(child.get("name", "")), "effect":"weapon_hit", "kind":str(hit.attack_type), "next":child}

static func described(id: String, summary: String) -> String:
	var own: Dictionary = entry(id)
	if own.has("weapon_hit"): summary += " · 무기 피해 1회"
	if own.has("self_regen"): summary += " · 자신의 HP %d 회복" % (int(own.self_regen.hp) * int(own.self_regen.seconds))
	if own.has("charge"): summary += " · 퀵슬롯을 %.1f초 이상 눌렀다 떼면 뇌제강림 발동" % float(own.charge.step)
	return summary
