extends "res://tests/original_proc_main_base.gd"
## 신성검사 세인트 스톰 on its original rows (user decision 2026-12-22). Before:
## 23% × 43 on landed hits, free.
const STORM = "lmref_cbe6dc16cbba5463"
const STONE = "신성석"

func job() -> String: return "신성검사"
func marker() -> String: return "ORIGINAL_PROC_SAINT"
func weapon() -> Dictionary: return {"name":"검증 검", "slot":"weapon", "type":"한손검"}
func skill_ids() -> Array: return [STORM]

func cases() -> void:
	prepare(["세인트 스톰"])
	world.inventory[STONE] = 100000
	var target: TwilightMonster = spawn(Vector2(40, 0))
	check(not until(STORM + ":0", target, 400), "off does nothing")
	skills.toggles[STORM] = true
	rate(STORM + ":0", target, 0.06)
	prepare(["세인트 스톰"])
	skills.toggles[STORM] = true
	world.inventory[STONE] = 8
	target = spawn(Vector2(40, 0))
	var near: TwilightMonster = spawn(Vector2(-140, 0))
	var far: TwilightMonster = spawn(Vector2(-150, 0))
	if not check(until(STORM + ":0", target, 2000, "melee", false), "a missed attack starts it too"): return
	check(near.max_hp - near.hp >= 59 and far.hp == far.max_hp, "3 cells around the caster, 42 + 17d6: %d" % (near.max_hp - near.hp))
	check(int(world.inventory[STONE]) == 4 and float(world.skill_cooldowns.get("에너지 볼트", 0)) == 5.0, "four 신성석, and 에너지 볼트 waits 5 s")
	check(until(STORM + ":0", target) and int(world.inventory[STONE]) == 0 and not until(STORM + ":0", target, 400), "no material, no proc")
	# Without the skill a miss draws no random number.
	prepare([])
	target = spawn(Vector2(40, 0))
	attack(target)
	var state: int = world.rng.state
	attack(target, "melee", false, false)
	check(world.rng.state == state, "nothing is rolled on a miss without it")
	prepare(["세인트 스톰"])
	skills.toggles[STORM] = true
	pays_from_a_stack(STORM + ":0", spawn(Vector2(40, 0)), STONE, 4)
