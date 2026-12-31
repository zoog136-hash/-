extends RefCounted
class_name TwilightSkillRules

# Data-driven rules for local/offline skill execution. "activation" is the
# source of truth: a buff type alone never makes a skill passive.
const BUFF_EFFECTS: Array[String] = ["atkBuff", "defBuff", "hpBuff", "speedBuff"]
const TARGET_EFFECTS: Array[String] = ["damage", "turnUndead", "charge", "stun", "silence", "poison", "bleed", "hold", "fear"]
const SUPPORTED_EFFECTS: Array[String] = [
	"damage", "turnUndead", "charge", "stun", "silence", "poison", "bleed", "hold", "fear",
	"heal", "atkBuff", "defBuff", "hpBuff", "speedBuff", "teleport", "invisibility"
]

static func effect_kind(skill: Dictionary) -> String:
	return str(skill.get("effect", "utility"))

static func is_passive(skill: Dictionary) -> bool:
	return str(skill.get("activation", "active")).strip_edges().to_lower() == "passive"

## Shown as a passive: also 카운터 리벤지, always on, whose slot is only pressed
## for the strike an evasion opens (skill_service._keep_always_on).
static func shown_passive(skill: Dictionary) -> bool:
	return is_passive(skill) or bool(skill.get("reference_always_on", false))

static func has_target(effect: String) -> bool:
	return TARGET_EFFECTS.has(effect)

static func is_buff(effect: String) -> bool:
	return BUFF_EFFECTS.has(effect)

static func is_supported(effect: String) -> bool:
	return SUPPORTED_EFFECTS.has(effect)

static func cooldown_seconds(skill: Dictionary) -> float:
	if skill.has("cooldown"):
		return maxf(0.0, float(skill.get("cooldown", 0.0)))
	match effect_kind(skill):
		"stun", "silence", "fear", "hold":
			return 8.0
		"poison", "bleed":
			return 5.0
		"teleport", "invisibility":
			return 10.0
		"heal":
			return 3.0
		"atkBuff", "defBuff", "hpBuff", "speedBuff":
			return 3.0
		"charge":
			return 7.0
		"turnUndead":
			return 5.0
		"damage":
			return 1.0
	return 0.0

static func global_cooldown_seconds(skill: Dictionary) -> float:
	return maxf(0.0, float(skill.get("global_cooldown", 0.25)))

static func range_pixels(skill: Dictionary) -> float:
	return maxf(80.0, float(skill.get("range", 120.0)))

## Cast by hand only (coordinator decision 2026-12-25): each use or second takes
## materials, and the original rows have IsAuto false. 도펠겡어 킹 67191 and its
## ON 88912, 4 흑마법 결정체 a second; 매직 미러 41641, 12 명예 코인 a cast;
## 마나 드레인 348, HP and a 마력의 돌 for a 20 % chance (2026-12-30).
const HAND_ONLY: Dictionary = {"lmref_c2b46040b8bfe1f1":"도펠겡어 킹", "lmref_8a6f583a9b442edd":"매직 미러", "lmref_ce6d154d862b4a64":"마나 드레인"}

static func hand_only(skill: Dictionary) -> bool: return HAND_ONLY.has(str(skill.get("id", "")))

static func can_auto_cast(skill: Dictionary) -> bool:
	if hand_only(skill): return false
	if bool(skill.get("runtime_blocked",false)): return false
	if is_passive(skill):
		return false
	if skill.get("reference_approx523", false):
		return skill.get("mode", "") in ["attack", "status", "heal", "buff", "counter", "detect", "convert", "summon"] \
			and not skill.get("reference_dash_only", false)
	if bool(skill.get("local_design",false)):
		if skill.has("estimated523"): return skill.get("mode", "") in ["attack","status","heal","buff","detect"]
		# Locally designed current skills (e.g. 파이어 볼, 콘 오브 콜드, 콜 라이트닝,
		# 프로즌 클라우드, 선 버스트, 그레이터 힐) cast through the same auto
		# combat/heal passes as the original ones: user 2026-12-11 "액티브스킬을
		# 내려서 자동사용". Teleport/detect/stealth stay manual (original
		# SpellClass.IsAuto false).
		return skill.get("mode", "") in ["local_heal","local_buff","summon","attack","status","heal"]
	if skill.get("origin", "") in ["LINEAGEM_20250617","LINEAGEM_CURRENT_LOCAL_20261029"]: return skill.get("mode", "") in ["attack", "status", "turn_undead", "heal", "buff", "counter", "cleanse", "convert", "summon"]
	return effect_kind(skill) in ["damage", "turnUndead", "charge", "heal", "stun", "silence", "poison", "bleed", "hold", "fear"]

static func heal_threshold(skill: Dictionary) -> float:
	return clampf(float(skill.get("auto_hp_threshold", 0.65)), 0.05, 0.95)

static func passive_trigger(skill: Dictionary) -> String:
	# Empty / always means an unconditional stat passive. Future data can specify
	# on_hit, on_damaged or on_kill and a proc_effect.
	return str(skill.get("trigger", "always")).strip_edges().to_lower()

static func passive_proc_chance(skill: Dictionary) -> float:
	return clampf(float(skill.get("proc_chance", 1.0)), 0.0, 1.0)
