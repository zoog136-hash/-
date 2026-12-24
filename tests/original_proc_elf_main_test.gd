extends "res://tests/original_proc_main_base.gd"
## 요정 passives and toggles on their original rows (user decision 2026-12-22).
## Before: 사이클론 25% × 46 and 버닝 드라이브 22% × 36 × 2 for free, 스트라이크 블로우
## 17% × 33 with any weapon, 엘리멘탈 실드(스피릿) 19% × 29 and DG/ER 5.
const CYCLONE = "lmref_8d35ed15be816721"
const BURNING = "lmref_208ee185093e84c2"
const BLOW = "lmref_45b30c7bd4f08eb0"
const SHIELD = "lmref_dfa5e5ffe6ab60eb"
const ORB = "정령옥"
var held: String = "한손검"

func job() -> String: return "요정"
func marker() -> String: return "ORIGINAL_PROC_ELF"
func weapon() -> Dictionary: return {"name":"검증 무기", "slot":"weapon", "type":held}
func skill_ids() -> Array: return [CYCLONE, BURNING, BLOW]

func cases() -> void:
	for kind: String in ["한손검", "활"]: cyclone(kind)
	burning_drive()
	orb_stack()
	strike_blow()
	tenth_arrow()
	elemental_shield()

func arrange(names: Array, weapon_type: String, school: String = "") -> void:
	held = weapon_type
	if not school.is_empty(): catalog.schools["요정"] = school
	prepare(names)
	world.inventory[ORB] = 100000

func cyclone(kind: String) -> void:
	var bow: bool = kind == "활"
	var key: String = CYCLONE + (":1" if bow else ":0")
	var attack_kind: String = "ranged" if bow else "melee"
	arrange(["사이클론"], kind)
	var target: TwilightMonster = spawn(Vector2(40, 0))
	check(not until(key, target, 300, attack_kind), "off does nothing")
	skills.toggles[CYCLONE] = true
	rate(key, target, 0.053 if bow else 0.1, 4000, attack_kind)
	arrange(["사이클론"], kind)
	skills.toggles[CYCLONE] = true
	target = spawn(Vector2(40, 0))
	var near: TwilightMonster = spawn(Vector2(40, 130))
	var far: TwilightMonster = spawn(Vector2(40, 160))
	if not check(until(key, target, 2000, attack_kind, false), "a missed attack starts it too"): return
	check(target.hp < target.max_hp and near.hp < near.max_hp and far.hp == far.max_hp, "3 cells around the target")
	check(int(world.inventory[ORB]) == 99996, "four 정령옥 per proc: %d" % world.inventory[ORB])
	check(float(world.skill_cooldowns.get("에너지 볼트", 0)) == 3.0, "the listed spells wait 3 seconds: %s" % world.skill_cooldowns)
	check(lost([target], procs.tick.bind(0.28)) == [0] and lost([target, near], procs.tick.bind(0.04)).min() > 0, "a second hit at 0.3 s")
	check(lost([target], procs.tick.bind(3.0)) == [0], "and no third")
	catalog.learned[str(catalog.record_for("피닉스").id)] = 1
	world._invalidate_equipment_static()
	check(until(key, target, 2000, attack_kind), "with 피닉스")
	check(lost([target], procs.tick.bind(0.31))[0] > 0 and lost([target], procs.tick.bind(0.3))[0] > 0 and lost([target], procs.tick.bind(3.0)) == [0], "three hits")
	world.inventory[ORB] = 3
	check(not until(key, target, 400, attack_kind), "no material, no proc")

func burning_drive() -> void:
	arrange(["버닝 드라이브"], "한손검", "fire")
	skills.toggles[BURNING] = true
	var target: TwilightMonster = spawn(Vector2(40, 0))
	rate(BURNING + ":0", target, 0.1)
	arrange(["버닝 드라이브"], "한손검", "fire")
	skills.toggles[BURNING] = true
	target = spawn(Vector2(40, 0))
	var front: Array = [target]
	for index: int in 13: front.append(spawn(Vector2.from_angle(-0.7 + index * 0.115) * 120.0))
	var side: TwilightMonster = spawn(Vector2(0, 80))
	var deep: TwilightMonster = spawn(Vector2(180, 0))
	if not check(until(BURNING + ":0", target, 2000, "melee", false), "버닝 드라이브 fires, on a miss too"): return
	check(front.all(func(actor: TwilightMonster) -> bool: return actor.hp < actor.max_hp) and side.hp == side.max_hp and deep.hp == deep.max_hp, "everything in the 90 degree sector of 3 cells")
	check(int(world.inventory[ORB]) == 99998, "two 정령옥 per proc")
	var second: Array = lost(front + [side, deep], procs.tick.bind(0.31))
	var struck: int = second.filter(func(value: int) -> bool: return value > 0).size()
	check(struck >= 6 and struck <= 10 and second[14] == 0, "6 to 10 at 0.3 s: %d" % struck)
	evidence["burning"] = [second.max(), struck]
	arrange(["버닝 드라이브"], "활", "fire")
	skills.toggles[BURNING] = true
	attack(spawn(Vector2(40, 0)), "ranged")
	check(procs.options().is_empty(), "not with a bow")

func orb_stack() -> void:
	arrange(["사이클론"], "한손검")
	skills.toggles[CYCLONE] = true
	pays_from_a_stack(CYCLONE + ":0", spawn(Vector2(40, 0)), ORB, 4)

func strike_blow() -> void:
	arrange(["스트라이크 블로우"], "한손검")
	var target: TwilightMonster = spawn(Vector2(40, 0))
	var other: TwilightMonster = spawn(Vector2(-40, 0))
	rate(BLOW + ":0", target, 0.05)
	check(other.hp == other.max_hp, "the struck target only")
	world.hp = 100
	world.mp = 0
	check(until(BLOW + ":0", target, 2000, "melee", false), "also on a miss")
	check(int(world.hp) == 150 and int(world.mp) == mini(30, world._effective_max_mp()), "HP 50 and MP 30: %d, %d" % [world.hp, world.mp])
	# 피닉스: 45 points of the target's percent reduction are ignored.
	var amounts: Array = []
	for with_phoenix: bool in [false, true]:
		if with_phoenix: catalog.learned[str(catalog.record_for("피닉스").id)] = 1
		world._invalidate_equipment_static()
		skills.status.set_modifiers(target, "fixture", 600, {"source_melee_reduction_pct":60})
		attack(target)
		var option: Dictionary = procs.options()[0]
		var total: int = 0
		for i: int in 200:
			world.rng.seed = 9000 + i
			total += lost([target], procs._run.bind(option, target))[0]
		amounts.append(total)
		skills.status.remove_modifiers(target, "fixture")
	evidence["blow"] = amounts
	check(absf(float(amounts[1]) / float(amounts[0]) - 85.0 / 40.0) < 0.02, "60%% reduction becomes 15%% with 피닉스: %s" % [amounts])
	check(skills.hit_percent_ignore == 0.0, "for that hit only")

func tenth_arrow() -> void:
	arrange(["스트라이크 블로우"], "활")
	var target: TwilightMonster = spawn(Vector2(40, 0))
	check(not until(BLOW + ":1", target, 300, "ranged"), "a bow's normal attacks do not start it")
	for round: int in 2:
		for cast: int in 10:
			var before: int = fired(BLOW + ":1")
			skills.original_procs.on_cast({"execution_spell_id":120712 if cast % 2 == 0 else 77761}, target)
			# Its other two arrows land as flights of the same cast.
			for arrow: int in [2, 3]: skills.original_procs.on_cast({"execution_spell_id":120712, skills.COMBAT_LOG_HIT:[arrow, 3]}, target)
			check(fired(BLOW + ":1") - before == (1 if cast == 9 else 0), "the tenth 트리플 애로우 cast: %d" % cast)

func elemental_shield() -> void:
	for setup: Array in [["한손검", {"melee":0.3, "ranged":0.3, "magic":0.15}], ["활", {"melee":0.18, "ranged":0.18, "magic":0.06}], ["지팡이", {}]]:
		arrange(["엘리멘탈 실드(스피릿)", "엘리멘탈 실드"], setup[0])
		var attacker: TwilightMonster = spawn(Vector2(40, 0))
		check(catalog.stat("dg") == 0.0 and catalog.stat("er") == 0.0, "no made-up DG and ER")
		for kind: String in ["melee", "ranged", "magic"]:
			var chance: float = float(setup[1].get(kind, 0))
			var before: int = attacker.hp
			var blocked: int = 0
			for i: int in 3000: blocked += int(skills.counter(attacker, kind, 100))
			evidence["shield %s %s" % [setup[0], kind]] = blocked
			check(absf(blocked - 3000 * chance) <= 5.0 * sqrt(3000 * chance), "%s %s: %d of 3000" % [setup[0], kind, blocked])
			check(before - attacker.hp == blocked * int(world._effective_attack() * 3.0), "returned three times")
	arrange(["엘리멘탈 실드(스피릿)"], "한손검")
	check(not catalog.enabled(catalog.record_for("엘리멘탈 실드(스피릿)")), "needs 엘리멘탈 실드")
	var rows: Array = [[73781, 1], [55501, 0]]
	for row: Array in rows:
		var table: Dictionary = catalog.record_for("엘리멘탈 실드(스피릿)").counter_chances[0 if row[1] == 1 else 1]
		for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", row[0]):
			if int(link.get("MinSpellLevel", 0)) != 0: continue
			var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
			var option: Dictionary = SOURCE.row("InvokeOption", int(bonus.BonusApplicationTargetID))
			var kind: String = {1:"melee", 2:"ranged", 3:"magic"}.get(int(option.get("AttackTypeID", 0)), "")
			if not kind.is_empty(): check(is_equal_approx(float(bonus.Value) / 1000000.0, float(table[kind])) and int(option.Param1) == 3000000 and int(option.Param2) == 1000000, "row %d: %s" % [link.ID, kind])
