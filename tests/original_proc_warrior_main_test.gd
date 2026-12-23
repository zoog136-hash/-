extends "res://tests/original_proc_main_base.gd"
## 투사 passives and toggles on their original rows (user decision 2026-12-22):
## chance, power and effects together. Before: 각성(파푸리온) 18% heal 44, 체인소드
## 마스터리 18% for a separate hit of 42.
const PAPURION = "lmref_a4cf4d1fce276db3"
const MASTERY = "lmref_46b80fa03690e18a"
const AURAKIA = "lmref_816e9fd2e2e8a4e8"

func job() -> String: return "투사"
func marker() -> String: return "ORIGINAL_PROC_WARRIOR"
func weapon() -> Dictionary: return {"name":"검증 체인소드", "slot":"weapon", "type":"체인소드", "attackRangeCells":2}
func skill_ids() -> Array: return [PAPURION, MASTERY, AURAKIA]

func cases() -> void:
	papurion()
	mastery()
	dragon_strike()
	cached_list()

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
	prepare(["체인소드 마스터리", "아우라키아", "할파스"])
	var target: TwilightMonster = spawn(Vector2(40, 0))
	attack(target)
	var before: int = procs.rebuilds
	for i: int in 200: attack(target)
	check(procs.rebuilds == before, "the list is not rebuilt per hit")
	catalog.learned.erase(str(catalog.record_for("할파스").id))
	attack(target)
	check(procs.rebuilds == before + 1, "it is when the learned skills change")
