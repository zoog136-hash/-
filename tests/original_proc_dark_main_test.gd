extends "res://tests/original_proc_main_base.gd"
## 암흑기사 다크 웨이브, 다크 소울 on their original rows (user decision
## 2026-12-22). Before: 25% × 44 only while ON and free, 15 HP / 8 MP per kill.
const WAVE = "lmref_cb65a259671abeb2"
const SOUL = "lm_82baa209008667a5"
const CRYSTAL = "흑마법 결정체"

func job() -> String: return "암흑기사"
func marker() -> String: return "ORIGINAL_PROC_DARK"
func weapon() -> Dictionary: return {"name":"검증 검", "slot":"weapon", "type":"양손검"}
func skill_ids() -> Array: return [WAVE]

func cases() -> void:
	dark_wave()
	prepare(["다크 웨이브"])
	skills.toggles[WAVE] = true
	pays_from_a_stack(WAVE + ":2", spawn(Vector2(40, 0)), CRYSTAL, 1)
	dark_soul()

func dark_wave() -> void:
	prepare(["다크 웨이브"])
	var target: TwilightMonster = spawn(Vector2(60, 0))
	var front: TwilightMonster = spawn(Vector2(80, 20))
	var wide: TwilightMonster = spawn(Vector2(50, 60))
	var far: TwilightMonster = spawn(Vector2(120, 0))
	world.inventory[CRYSTAL] = 1000
	rate(WAVE + ":0", target, 0.07)
	check(front.hp == front.max_hp and int(world.inventory[CRYSTAL]) == 1000, "off: the struck target only, free")
	world.hp = 100
	check(until(WAVE + ":0", target) and int(world.hp) == 350, "HP 250 once: %d" % world.hp)
	skills.toggles[WAVE] = true
	world.hp = 100
	if not check(until(WAVE + ":2", target), "on: the sector"): return
	check(front.hp < front.max_hp and wide.hp == wide.max_hp and far.hp == far.max_hp, "60 degrees, 2 cells")
	check(int(world.inventory[CRYSTAL]) == 999 and int(world.hp) == 350, "one 흑마법 결정체, HP 250 once")
	# The struck target is hit from beyond the sector too.
	target.global_position = world.player.global_position + Vector2(200, 0)
	var single: int = lost([target], procs._run.bind(procs.options()[2], target))[0]
	check(single > 350, "a distant struck target: %d" % single)
	world.inventory[CRYSTAL] = 0
	check(not until(WAVE + ":2", target, 400), "no material, no proc")
	target.set_meta("is_player_combatant", true)
	check(until(WAVE + ":3", target), "an AI user: the single row, free")
	var before: int = fired(WAVE + ":3")
	for i: int in 300: skills.trigger("on_hit", target, catalog.record_for("다크 웨이브"))
	check(fired(WAVE + ":3") == before, "normal attacks only")

func dark_soul() -> void:
	for with_avenger: bool in [false, true]:
		prepare(["다크 소울"] + (["다크 소울(어벤져)"] if with_avenger else []))
		var victim: TwilightMonster = spawn(Vector2(60, 0))
		world.hp = 100
		world.mp = 0
		skills.trigger("on_kill", victim)
		check([int(world.hp), int(world.mp)] == ([110, 2] if with_avenger else [105, 1]), "a monster kill: %d HP, %d MP" % [int(world.hp) - 100, world.mp])
		world.hp = 1
		world.mp = 0
		var maximum: Array = [world._effective_max_hp(), world._effective_max_mp()]
		procs.on_player_kill(victim)
		var share: Array = [0.6, 0.15] if with_avenger else [0.5, 0.1]
		check([int(world.hp), int(world.mp)] == [1 + int(maximum[0] * share[0]), int(maximum[1] * share[1])], "an AI user's kill: %s of %s" % [[world.hp, world.mp], maximum])
	for link: Array in [[66232, 5], [66242, 1], [66212, 50], [66222, 10], [123204, 10], [123214, 2], [123184, 60], [123194, 15]]:
		check(int(bonus_of(link[0]).get("Value", 0)) == link[1], "kill row %d: %s" % [link[0], bonus_of(link[0]).get("Value")])
