extends "res://tests/original_proc_main_base.gd"
## 뇌신 passives on their original rows (user decision 2026-12-22). Before: 썬더
## 마크 20% for 10 s, 라이트닝 스트라이크 10% × 25, 오버 차지 20% when hit, 썬더 플릭
## 20% × 48 × 2 with a stun.
const MARK = "lm_06640b26b09a5bc8"
const BOLT = "lm_eb050c341381a33f"
const OVER = "lmref_40559321458d15ec"
const FLICK = "lmref_60123ce76d64b94a"
var held: String = "창"

func job() -> String: return "뇌신"
func marker() -> String: return "ORIGINAL_PROC_THUNDER"
func weapon() -> Dictionary: return {"name":"검증 무기", "slot":"weapon", "type":held, "small_damage":10, "large_damage":40, "str":50}
func skill_ids() -> Array: return [BOLT, FLICK]

func cases() -> void:
	thunder_mark()
	flash_mark()
	lightning_strike()
	over_charge()
	thunder_flick()

func thunder_mark() -> void:
	for mystic: bool in [false, true]:
		prepare(["썬더 마크"] + (["썬더 마크(미스틱)"] if mystic else []))
		var target: TwilightMonster = spawn(Vector2(40, 0))
		target.armor_class = -100
		target.stun_resistance = 0
		var chance: float = 0.045 if mystic else 0.025
		check(is_equal_approx(float(bonus_of(214981 if mystic else 214801).Value) / 1000000.0, chance), "chance row")
		var seen: int = 0
		for i: int in 6000:
			attack(target)
			if skills.marks.has(target.get_instance_id()):
				seen += 1
				skills.marks.clear()
		evidence["mark mystic" if mystic else "mark"] = seen
		check(absf(seen - 6000 * chance) < 5.0 * sqrt(6000 * chance), "%.1f%%: %d of 6000" % [chance * 100, seen])
		skills.status.clear()
		var skill: Dictionary = catalog.resolve(catalog.record_for("썬더 마크"))
		for step: Array in [[1, 5.0, -3.0], [2, 10.0, -6.0]]:
			check(skills.apply_thunder_mark(skill, target) and skills.status.modifier(target, "ac") == step[1] and skills.status.modifier(target, "dg") == step[2], "mark %d: AC %s, DG %s" % [step[0], skills.status.modifier(target, "ac"), skills.status.modifier(target, "dg")])
		skills.tick(15.9)
		check(skills.status.modifier(target, "dg") == -6.0, "16 seconds")
		skills.tick(0.2)
		check(skills.status.modifier(target, "dg") == 0.0 and skills.marks.is_empty(), "and then gone")
		# The third mark shocks; no new mark while it lasts.
		var shocked: bool = false
		for attempt: int in 60:
			if skills.apply_thunder_mark(skill, target) and target.stun_remaining > 0.0:
				shocked = true
				break
		if not check(shocked, "three marks stun"): return
		check(target.stun_remaining >= 2.0 and target.stun_remaining <= (3.0 if mystic else 2.0), "for its seconds: %.2f" % target.stun_remaining)
		check([skills.status.modifier(target, "ac"), skills.status.modifier(target, "dg"), skills.status.modifier(target, "status_resistance_6")] == [10.0, -9.0, -10.0], "with the third row's penalty")
		check(skills.marks.is_empty() and not skills.apply_thunder_mark(skill, target), "and no mark meanwhile")
		skills.status.tick(3.1)
		check(skills.apply_thunder_mark(skill, target), "marks again after it")
	check([read_value(71021, "SpellDebuffMinDuration"), read_value(69561, "SpellDebuffMinDuration"), read_value(69561, "SpellDebuffMaxDuration"), read_value(70621, "SpellDebuffMinDuration"), read_value(70621, "SpellDebuffMaxDuration")] == [16, 2, 2, 2, 3], "the rows' seconds")

## 플래시 69391 / 69791 cast 70431, a certain mark, on the target of the dash;
## the row needs 썬더 마크 (RequiredSpellClassID).
func flash_mark() -> void:
	# Out of the village: no skill is cast in a safe zone.
	# (A random walk did not always get out.)
	var place: Vector2 = preload("res://tests/active_source_test_positions.gd").combat(world, [Vector2(130, 0)], 25)
	if check(place.is_finite(), "a place outside the towns"): world.player.global_position = place
	check(not world._skill_zone_blocked(), "skills are allowed there")
	# Every dash starts there: four in a row could end in the village again.
	var home: Vector2 = world.player.global_position
	for with_mark: bool in [false, true]:
		world.player.global_position = home
		prepare(["플래시"] + (["썬더 마크"] if with_mark else []))
		var flash: Dictionary = catalog.record_for("플래시")
		var target: TwilightMonster = spawn(Vector2(40, 0))
		for spot: int in 16:
			target.global_position = world.player.global_position + Vector2.from_angle(spot * TAU / 16.0) * 130.0
			if world._has_line_of_sight_world(world.player.global_position, target.global_position): break
		for item: String in catalog.resolve(flash).get("items", {}): world.inventory[item] = 1000
		world.selected_monster = target
		world.mp = 1000
		for press: int in 2:
			world.skill_cooldowns.clear()
			world.skill_global_cooldown = 0.0
			world.player.global_position = home
			target.global_position = home + home.direction_to(target.global_position) * 130.0
			if not check(skills.cast(flash), "플래시 is cast: %s" % world.hud.message_label.text): return
			for i: int in 60:
				skills.tick(0.05)
				if not skills.spell_move.busy(): break
			skills.tick(0.0)
			check(int(skills.marks.get(target.get_instance_id(), {}).get("count", 0)) == ((press + 1) if with_mark else 0), "플래시 %d, 썬더 마크 learned %s: %s" % [press + 1, with_mark, skills.marks])
	for row: Array in [[69391, 70431], [69791, 70431]]:
		check(SOURCE.related("SpellBonus", "SpellClassID", row[0]).any(func(link: Dictionary) -> bool: return int(SOURCE.row("Bonus", int(link.BonusID)).get("Value", 0)) == row[1] or int(SOURCE.row("Bonus", int(link.BonusID)).get("BonusApplicationTargetID", 0)) == row[1]), "row %d casts %d" % row)

func lightning_strike() -> void:
	for mystic: bool in [false, true]:
		prepare(["라이트닝 스트라이크", "오버 차지"] + (["라이트닝 스트라이크(미스틱)", "오버 차지(미스틱)"] if mystic else []))
		var key: String = BOLT + (":1" if mystic else ":0")
		var target: TwilightMonster = spawn(Vector2(40, 0))
		rate(key, target, 0.08 if mystic else 0.04)
		check(until(key, target, 2000, "melee", false), "also on a miss")
		var option: Dictionary = procs.options()[0]
		var amounts: Dictionary = {}
		for i: int in 60: amounts[lost([target], procs._run.bind(option, target))[0]] = true
		var expected: int = 440 if mystic else 340
		check(amounts.keys().min() == expected, "large weapon damage 40 and %d: %s" % [expected - 40, amounts.keys()])
		skills.status.set_modifiers(target, "fixture", 600, {"source_melee_reduction_pct":50})
		amounts.clear()
		for i: int in 60: amounts[lost([target], procs._run.bind(option, target))[0]] = true
		check(amounts.keys().min() == expected, "the target's percent reduction is skipped: %s" % [amounts.keys()])
		procs.clear()
		procs._run(option, target)
		check(lost([target], procs.tick.bind(0.6)) == [0], "one strike")
		skills.PUBLIC_COMBAT.temporary_buff(skills, catalog.resolve(catalog.record_for("오버 차지")))
		procs._run(option, target)
		check(lost([target], procs.tick.bind(0.45)) == [0] and (lost([target], procs.tick.bind(0.1))[0] > 0) == mystic, "a second one after 0.5 s only during 오버 차지(미스틱)")

func over_charge() -> void:
	for mystic: bool in [false, true]:
		prepare(["썬더 마크", "오버 차지"] + (["오버 차지(미스틱)"] if mystic else []))
		var target: TwilightMonster = spawn(Vector2(40, 0))
		target.status_immunities.append("stun")
		var skill: Dictionary = catalog.resolve(catalog.record_for("썬더 마크"))
		for i: int in 300: skills.trigger("on_damaged", target)
		check(not world.active_skill_buffs.has("오버 차지"), "being hit does not start it")
		world.skill_cooldowns["썬더 스턴"] = 9.0
		for i: int in 4: skills.apply_thunder_mark(skill, target)
		check(not world.active_skill_buffs.has("오버 차지"), "four marks do not")
		skills.apply_thunder_mark(skill, target)
		var buff: Dictionary = world.active_skill_buffs.get("오버 차지", {})
		if not check(not buff.is_empty(), "the fifth does"): return
		var values: Array = [float(buff.remaining), skills.stat("hpRegen"), skills.stat("attackSpeed"), skills.stat("meleeCrit"), float(buff.skill_stats.speed)]
		check(values == ([7.0, 230.0, 20.0, 20.0, 1.15] if mystic else [5.0, 110.0, 10.0, 10.0, 1.1]), "its values: %s" % [values])
		check(float(world.skill_cooldowns[OVER]) == (10.0 if mystic else 12.0), "marks do not count for %s s" % world.skill_cooldowns[OVER])
		check(world.skill_cooldowns.has("썬더 스턴") == not mystic, "미스틱 readies 썬더 스턴")
		world.active_skill_buffs.clear()
		for i: int in 8: skills.apply_thunder_mark(skill, target)
		check(not world.active_skill_buffs.has("오버 차지"), "none meanwhile")
	check([read_value(70501, "SpellStackCount"), read_value(70501, "StackCoolTime"), read_value(70571, "StackCoolTime"), read_value(72414, "SpellBuffDuration"), read_value(72424, "SpellBuffDuration")] == [5, 12, 10, 5, 7], "the rows' counts and seconds")
	for link: Array in [[214721, 110], [214761, 230], [214771, 20], [214781, 200000], [215361, 150000]]: check(int(bonus_of(link[0]).Value) == link[1], "row %d" % link[0])

func thunder_flick() -> void:
	prepare(["썬더 플릭"])
	var target: TwilightMonster = spawn(Vector2(40, 0))
	rate(FLICK + ":0", target, 0.05)
	check(target.stun_remaining == 0.0, "no stun")
	check(until(FLICK + ":0", target, 2000, "melee", false) and float(world.skill_cooldowns["proc523:" + FLICK + ":0"]) == 1.0, "also on a miss, 1 s reuse")
	check(int(SOURCE.row("InvokeOption", 19083).Param1) == 50 and read_value(107273, "SpellAttackMultiple") == 2, "50, twice, in the rows")
	var amounts: Dictionary = {}
	for i: int in 60: amounts[lost([target], procs._run.bind(procs.options()[0], target))[0]] = true
	check(amounts.keys().min() == 100, "50 twice, no weapon damage: %s" % [amounts.keys()])
	held = "한손검"
	prepare(["썬더 플릭"])
	attack(spawn(Vector2(40, 0)))
	check(procs.options().is_empty(), "a spear only")
	held = "창"
