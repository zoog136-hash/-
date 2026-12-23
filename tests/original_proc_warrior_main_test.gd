extends "res://tests/original_proc_main_base.gd"
## 투사 passives and toggles on their original rows (user decision 2026-12-22):
## chance, power and effects together. Before: 체인 플레임 23% × 49, 팬텀 체인 25% ×
## 37 × 2, 각성(파푸리온) 18% heal 44, 체인소드 마스터리 18% × 42, 할파스 17% × 54.
const FLAME = "lmref_ec268d4ee2d85006"
const PHANTOM = "lmref_bdc88fea2b571fee"
const PAPURION = "lmref_a4cf4d1fce276db3"
const MASTERY = "lmref_46b80fa03690e18a"
const HALPAS = "lmref_42430b8b7121347d"
const AURAKIA = "lmref_816e9fd2e2e8a4e8"
const BLOOD = "혈정석"

func job() -> String: return "투사"
func marker() -> String: return "ORIGINAL_PROC_WARRIOR"
func weapon() -> Dictionary: return {"name":"검증 체인소드", "slot":"weapon", "type":"체인소드", "attackRangeCells":2}
func skill_ids() -> Array: return [FLAME, PHANTOM, PAPURION, MASTERY, HALPAS, AURAKIA]

func cases() -> void:
	chain_flame()
	phantom_chain()
	blood_stack()
	papurion()
	mastery()
	halpas()
	dragon_strike()
	cached_list()

func chain_flame() -> void:
	prepare(["체인 플레임"])
	var target: TwilightMonster = spawn(Vector2(40, 0))
	var near: TwilightMonster = spawn(Vector2(-60, 0))
	var middle: TwilightMonster = spawn(Vector2(-120, 0))
	var far: TwilightMonster = spawn(Vector2(-200, 0))
	world.inventory[BLOOD] = 50
	rate(FLAME + ":0", target, 0.03)
	check([near.hp, middle.hp, far.hp] == [near.max_hp, middle.max_hp, far.max_hp] and int(world.inventory[BLOOD]) == 50, "off: the struck target only, free")
	skills.toggles[FLAME] = true
	var off: int = fired(FLAME + ":0")
	if not check(until(FLAME + ":1", target), "on: the area proc"): return
	check(fired(FLAME + ":0") == off, "on replaces off")
	check(near.hp < near.max_hp and middle.hp < middle.max_hp and far.hp == far.max_hp, "waves of 2 and 3 cells")
	check(near.max_hp - near.hp > middle.max_hp - middle.hp, "the first wave reaches 2 cells only")
	check(int(world.inventory[BLOOD]) == 49, "one 혈정석 per proc: %d" % world.inventory[BLOOD])
	# Nothing paid, nothing fired: no material, out of 3 cells, or an AI user.
	world.inventory[BLOOD] = 0
	check(not until(FLAME + ":1", target, 600), "no material, no proc")
	check(world.hud.message_label.text.contains("체인 플레임") and world.hud.message_label.text.contains(BLOOD), "and the screen says so: " + world.hud.message_label.text)
	world.inventory[BLOOD] = 50
	target.global_position = world.player.global_position + Vector2(48 * 4, 0)
	check(not until(FLAME + ":1", target, 600), "not from 4 cells away")
	target.global_position = world.player.global_position + Vector2(40, 0)
	target.set_meta("is_player_combatant", true)
	check(not until(FLAME + ":1", target, 600) and int(world.inventory[BLOOD]) == 50, "monsters only")
	target.remove_meta("is_player_combatant")
	# Skill hits do not start it; the check spell's 0.5 s passes in between.
	var before: int = fired(FLAME + ":1")
	for i: int in 600: skills.trigger("on_hit", target, catalog.record_for("체인 플레임"))
	check(fired(FLAME + ":1") == before, "normal attacks only")
	check(until(FLAME + ":1", target) and is_equal_approx(float(world.skill_cooldowns["proc523:" + FLAME + ":1"]), 0.5), "0.5 s reuse")
	before = fired(FLAME + ":1")
	for i: int in 300: attack(target, "melee", true)
	check(fired(FLAME + ":1") == before, "not again within it")
	catalog.learned[str(catalog.record_for("체인 플레임(임팩트)").id)] = 1
	world._invalidate_equipment_static()
	attack(target)
	var options: Array = procs.options().filter(func(option: Dictionary) -> bool: return bool(option.toggle))
	check(options.size() == 1 and int(options[0].waves[0].base) == 100 and int(options[0].waves[1].base) == 170, "임팩트 replaces both waves")

func phantom_chain() -> void:
	for with_halpas: bool in [false, true]:
		prepare(["팬텀 체인"] + (["할파스"] if with_halpas else []))
		var target: TwilightMonster = spawn(Vector2(40, 0))
		var others: Array = []
		for index: int in 20: others.append(spawn(Vector2.from_angle(index * TAU / 20.0) * 90.0))
		var far: TwilightMonster = spawn(Vector2(170, 0))
		world.inventory[BLOOD] = 3000
		check(not until(PHANTOM + ":0", target, 300), "off does nothing")
		skills.toggles[PHANTOM] = true
		var due: Array = [0.1, 0.3, 0.6] if with_halpas else [0.15, 0.4]
		if not check(until(PHANTOM + ":0", target), "팬텀 체인 fires"): return
		check(int(world.inventory[BLOOD]) == 2997, "three 혈정석 per proc")
		check(others.filter(func(actor: TwilightMonster) -> bool: return actor.hp < actor.max_hp).size() == 16, "17 targets, the struck one among them")
		var clock: float = 0.0
		for at: float in due:
			var early: Array = lost(others, skills.original_procs.tick.bind(at - clock - 0.02))
			check(early.max() == 0, "nothing before %.2f s" % at)
			var hits: Array = lost(others + [target], skills.original_procs.tick.bind(0.03))
			check(hits.filter(func(value: int) -> bool: return value > 0).size() == 17, "a wave of 17 at %.2f s: %s" % [at, hits])
			clock = at + 0.01
		check(lost(others, skills.original_procs.tick.bind(5.0)).max() == 0 and far.hp == far.max_hp, "%d waves, 3 cells" % (due.size() + 1))
		# The waves left stop when it is turned off.
		check(until(PHANTOM + ":0", target), "again")
		skills.toggles[PHANTOM] = false
		check(lost(others, skills.original_procs.tick.bind(1.0)).max() == 0, "turned off: no more waves")

func blood_stack() -> void:
	prepare(["팬텀 체인"])
	skills.toggles[PHANTOM] = true
	pays_from_a_stack(PHANTOM + ":0", spawn(Vector2(40, 0)), BLOOD, 3)

func papurion() -> void:
	var seen: Array = []
	for step: Array in [[["각성(파푸리온)"], 0.03, 150, 10, 100, 0], [["각성(파푸리온)", "드래곤 마스터리 (임팩트)"], 0.05, 300, 17, 150, 5], [["각성(파푸리온)", "드래곤 마스터리 (임팩트)", "아우라키아"], 0.07, 600, 25, 250, 7]]:
		prepare(step[0])
		# 각성 is one of the spell groups the character switches between.
		world.spell_group_conversion.restore({"schema":1, "source_snapshot":"patch523", "classes":{"투사":{"group":418, "count":0}}})
		var target: TwilightMonster = spawn(Vector2(40, 0))
		check([skills.stat("mr"), skills.stat("hp"), skills.received_reduction_percent("magic", false)] == [float(step[3]), float(step[4]), float(step[5])], "one tier's MR, HP and magic reduction: %s" % [[skills.stat("mr"), skills.stat("hp"), skills.received_reduction_percent("magic", false)]])
		rate(PAPURION + ":heal", target, step[1])
		world.hp = 1
		if not check(until(PAPURION + ":heal", target), "the heal"): return
		seen.append(int(world.hp) - 1)
		check(is_equal_approx(float(world.skill_cooldowns["proc523:" + PAPURION + ":heal"]), 5.0), "5 s reuse")
		check(int(world.hp) - 1 == mini(int(step[2]), world._effective_max_hp() - 1), "heals %d: %d" % [step[2], int(world.hp) - 1])
	evidence["papurion"] = seen
	# The killing hit still heals.
	var victim: TwilightMonster = spawn(Vector2(40, 0))
	victim.dead = true
	var before: int = fired(PAPURION + ":heal")
	for i: int in 400:
		world.skill_cooldowns.clear()
		skills.trigger("on_hit", victim, {}, skills.attack_context("melee", false, true))
	check(fired(PAPURION + ":heal") > before, "also when the hit killed the target")

func mastery() -> void:
	prepare(["체인소드 마스터리"])
	var target: TwilightMonster = spawn(Vector2(40, 0))
	check(world._current_attack_range_cells() == 3, "3 cells with a chain sword: %d" % world._current_attack_range_cells())
	# x3 of the attack itself, after the target's reduction of 40.
	skills.status.set_modifiers(target, "fixture", 600, {"reduction":40})
	var amounts: Dictionary = {}
	for i: int in 4000:
		var before: int = target.hp
		world._deal_successful_player_hit(target, 100, false, "melee", true, false, {}, true)
		amounts[before - target.hp] = int(amounts.get(before - target.hp, 0)) + 1
	evidence["mastery"] = amounts
	check(amounts.keys().size() == 2 and amounts.has(60) and amounts.has(180) and absi(int(amounts.get(180, 0)) - 400) < 100, "10%% deal three times the reduced hit: %s" % amounts)
	catalog.learned[str(catalog.record_for("체인소드 마스터리 (임팩트)").id)] = 1
	world._invalidate_equipment_static()
	check(world._current_attack_range_cells() == 4 and catalog.stat("meleeHit") == 9.0, "임팩트: 4 cells, hit 9")
	world.equipped_items = {"weapon":{"name":"검증 검", "slot":"weapon", "type":"한손검"}}
	world._invalidate_equipment_static()
	check(catalog.stat("referenceReach") == 0.0 and skills.after_reduction_multiplier(skills.attack_context("melee", false, true)) == 1.0, "a chain sword only")

func halpas() -> void:
	prepare(["할파스"])
	check(catalog.stat("attackSpeed") == 0.0 and catalog.stat("stunResistance") == 0.0, "no made-up stats")
	var target: TwilightMonster = spawn(Vector2(40, 0))
	target.armor_class = -80
	var before: int = target.hp
	var hits: int = 0
	var fires: int = fired(HALPAS + ":0")
	while fired(HALPAS + ":0") == fires and hits < 2000:
		attack(target)
		hits += 1
	check(skills.status.modifier(target, "ac") == 8.0, "멜팅 가드: 10%% of AC -80: %s" % skills.status.modifier(target, "ac"))
	check(before - target.hp <= hits * 10, "no extra damage")
	skills.status.tick(6.0)
	for i: int in 400: attack(target)
	check(fired(HALPAS + ":0") == fires + 1, "neither stacked nor renewed")
	skills.status.tick(5.9)
	check(skills.status.modifier(target, "ac") == 8.0, "12 seconds")
	skills.status.tick(0.2)
	check(skills.status.modifier(target, "ac") == 0.0, "and then ends")

func dragon_strike() -> void:
	prepare(["아우라키아"])
	var target: TwilightMonster = spawn(Vector2(40, 0))
	check(not until(AURAKIA + ":strike", target, 600), "needs 할파스")
	prepare(["아우라키아", "할파스"])
	target = spawn(Vector2(40, 0))
	var other: TwilightMonster = spawn(Vector2(-40, 0))
	rate(AURAKIA + ":strike", target, 0.05)
	check(other.hp == other.max_hp, "the struck target only")
	target.set_meta("is_player_combatant", true)
	attack(target)
	check(procs.options().filter(func(option: Dictionary) -> bool: return option.get("against", "") == "player").size() == 1 and until(AURAKIA + ":strike", target), "an AI user gets the player row")
	check(str(catalog.resolve(catalog.record_for("아우라키아")).trigger) == "on_damaged" and not PROCS.replaces(AURAKIA), "its defence part is unchanged")

func cached_list() -> void:
	prepare(["체인 플레임", "팬텀 체인", "할파스"])
	var target: TwilightMonster = spawn(Vector2(40, 0))
	attack(target)
	var before: int = procs.rebuilds
	for i: int in 200: attack(target)
	check(procs.rebuilds == before, "the list is not rebuilt per hit")
	catalog.learned.erase(str(catalog.record_for("할파스").id))
	attack(target)
	check(procs.rebuilds == before + 1, "it is when the learned skills change")
