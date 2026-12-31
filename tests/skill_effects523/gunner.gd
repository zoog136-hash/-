extends RefCounted
## 총사 skills on their original 523 rows. The numbers are read from the rows.
const JOB := "총사"
const HELP = preload("res://tests/skill_effects523/engine_b.gd")
const FIRST := 44292 # 데스 샷 #1타
const SECOND := 44302 # 데스 샷 #2타
var t
var rows # engine_b: row values and level rows

func run(test) -> void:
	t = test
	rows = HELP.new()
	rows.t = test
	death_shot_rows()
	death_shot_lands()
	multi_shot_rows()
	multi_shot_switch()
	multi_shot_fires()
	multi_shot_material()
	rapid_shot()
	dash_direction()
	mana_change()

const MULTI := "멀티 샷"
const DETAIL = preload("res://scripts/ui/original_ui/source_main_skill_detail.gd")
const STONE := "정제석"

func multi_key() -> String: return str(t.record(MULTI).id) + ":0"
func multi_on(on: bool = true) -> void: t.skills.toggles[str(t.record(MULTI).id)] = on

## 17314 #OFF -> 105551 #ON -> BuffClass 84301 -> InvokeOption 18981 -> 105741 -> 105541.
func multi_shot_rows() -> void:
	rows.as_class(JOB, [MULTI], "라이플")
	var record: Dictionary = t.record(MULTI)
	var off: int = int(t.catalog.source523.profiles[str(record.id)].row.ID)
	var on: int = int(rows.spell(off, "ToggleOnSpellClassID"))
	for id: int in [off, on]:
		var row: Dictionary = t.SOURCE.row("SpellClass", id)
		t.check(int(row.MPCost) == 0 and int(row.HPCost) == 0 and int(row.CastDelay) == 0 and int(row.SpellMaterialItemAmount) == 0 and row.IsAuto == false, "%d: free, no reuse time, not for AUTO" % id)
	if not t.check(t.PROCS.data().has(str(record.id)) and str(t.resolved(MULTI).mode) == "toggle_proc", "멀티 샷 is switched, not cast"): return
	t.original_rows(str(record.id)) # chance, material, miss, damage and radius
	var option: Dictionary = t.PROCS.data()[str(record.id)].options[0]
	var link: Dictionary = t.SOURCE.row("BuffBonus", int(option.link))
	var invoke: Dictionary = t.SOURCE.row("InvokeOption", int(option.option))
	t.check(int(link.BuffClassID) == int(rows.spell(on, "BuffClassID")) and int(rows.spell(int(invoke.Param1), "NextSpellClassID")) == int(option.waves[0].spell), "the option of its ON buff runs 105541")
	t.check(int(t.SOURCE.row("SpellClass", int(invoke.Param1)).CastRange) == int(option.cells), "within the cells of 105741")
	var weapons: Array = t.SOURCE.related("WeaponTypeForWeaponGroup", "WeaponGroupID", int(invoke.WeaponGroupID)).map(func(row: Dictionary) -> int: return int(row.WeaponTypeID))
	weapons.sort()
	t.check(weapons == option.weapons.map(func(type: Variant) -> int: return int(type)), "with the guns of its WeaponGroup: %s" % [weapons])
	for field: String in ["items", "status", "approx_child"]: t.check(t.resolved(MULTI).get(field, {}).is_empty(), "nothing of the former cast is left: " + field)
	t.check(t.resolved(MULTI).get("proc_items", {}) == option["items"], "it names what one shot takes: %s" % [t.resolved(MULTI).get("proc_items", {})])
	for text: String in ["추정", "근사", "원본 523"]: t.check(not str(t.resolved(MULTI).desc).contains(text), "its text: " + str(t.resolved(MULTI).desc))

func multi_shot_switch() -> void:
	rows.as_class(JOB, [MULTI], "라이플")
	var world: Node = t.world
	var slots: Array = world.quickslots.duplicate(true)
	var record: Dictionary = t.record(MULTI)
	t.check(world._quickslot_toggle_state(record) == 0, "멀티 샷 starts OFF")
	t.check(record.get("switch523") == false and int(record.get("switch_buff523", 0)) == rows.spell(rows.spell(17314, "ToggleOnSpellClassID"), "BuffClassID"), "one switch path with 세라핌: %s" % record.get("switch_buff523"))
	t.check(DETAIL.proc_rows(record, t.resolved(MULTI), t.skills, "") == [["상태", "OFF"], ["전환", "퀵슬롯에 등록해 켜고 끄기"], ["재료", STONE + " 5개"]], "its detail: %s" % [DETAIL.proc_rows(record, t.resolved(MULTI), t.skills, "")])
	# A slot of an older save that still holds the attack on AUTO.
	world.quickslots[0] = {"kind":"skill", "id":MULTI, "skill_id":str(record.id), "auto":true}
	world._sanitize_quickslots_for_current_job()
	t.check(str(world.quickslots[0].get("skill_id", "")) == str(record.id) and world.effective_quickslots()[0].auto == false, "an older slot stays and shows OFF: %s" % world.quickslots[0])
	var target: TwilightMonster = rows.monster()
	world.inventory[STONE] = 100
	t.check(not rows.auto_ready(MULTI, target) and world._quickslot_toggle_state(record) == 0, "AUTO neither casts nor switches it")
	t.check(world._quickslot_registration_error("skill_auto", MULTI).is_empty(), "it can be pulled")
	for on: bool in [true, false]:
		world.skill_global_cooldown = 0
		var before: Array = [world.mp, world.hp, int(world.inventory[STONE])]
		world._on_quickslot_edit_requested("auto_on" if on else "auto_off", 0, -1)
		t.check(t.procs.is_on(str(record.id)) == on and world.effective_quickslots()[0].auto == on and world.hud.message_label.text == MULTI + (" ON" if on else " OFF"), "the pull switches it: " + world.hud.message_label.text)
		t.check([world.mp, world.hp, int(world.inventory[STONE])] == before, "for free")
		var icon: Dictionary = t.catalog.passive_buff_rows().get("passive:" + str(record.id), {})
		t.check(int(icon.get("source_buff_class", {}).get("ID", 0)) == (int(record.switch_buff523) if on else 0), "the effect icon only while ON (84291 is hidden): %s" % icon.get("source_buff_class", {}).get("ID"))
	for on: bool in [true, false]:
		world.skill_global_cooldown = 0
		world._cast_job_skill(MULTI, true)
		t.check(t.procs.is_on(str(record.id)) == on, "a tap too")
	world.quickslots = slots

func multi_shot_fires() -> void:
	for weapon: String in ["라이플", "핸드캐넌", "단검"]:
		rows.as_class(JOB, [MULTI], weapon)
		var target: TwilightMonster = rows.monster()
		var near_it: TwilightMonster = rows.monster(Vector2(30 + 47 * 3, 0))
		var outside: TwilightMonster = rows.monster(Vector2(30 + 50 * 3, 0))
		t.world.inventory[STONE] = 1000000
		t.check(not t.until(multi_key(), target, 100, "ranged"), "OFF it never fires: " + weapon)
		multi_on()
		if weapon == "단검":
			t.check(not t.until(multi_key(), target, 200, "melee"), "nor without a gun")
			continue
		var seen: Array = [t.fired(multi_key()), int(t.world.inventory[STONE])]
		t.rate(multi_key(), target, t.original("BuffBonus", 306451) / 1000000.0, 2000, "ranged")
		t.check(seen[1] - int(t.world.inventory[STONE]) == (t.fired(multi_key()) - int(seen[0])) * int(t.SOURCE.row("InvokeOption", 18981).MaterialAmount), "each takes its %s once" % STONE)
		t.check(near_it.hp < near_it.max_hp and outside.hp == outside.max_hp, "three cells around the target, no farther: %s" % weapon)
		t.check(t.until(multi_key(), target, 400, "ranged", false), "a miss brings it too (Param5)")
		# 80 + 20d6 on the weapon attack, for each enemy.
		var total: int = 0
		var least: int = 1 << 30
		for i: int in 200:
			near_it.hp = near_it.max_hp
			t.until(multi_key(), target, 400, "ranged")
			var hurt: int = near_it.max_hp - near_it.hp
			total += hurt
			least = mini(least, hurt)
		var spell: int = 105541
		var low: float = rows.spell(spell, "SpellDamageBase") + rows.spell(spell, "SpellDamageDiceNumber")
		var average: float = low + rows.spell(spell, "SpellDamageDiceNumber") * (rows.spell(spell, "SpellDamageDiceSpotCount") - 1.0) / 2.0
		t.evidence["멀티 샷 " + weapon] = [total / 200.0, least]
		t.check(least >= low and total / 200.0 > average * 0.95, "%s: %.1f each time, at least %d" % [weapon, total / 200.0, least])

func multi_shot_material() -> void:
	rows.as_class(JOB, [MULTI], "라이플")
	var target: TwilightMonster = rows.monster()
	var world: Node = t.world
	multi_on()
	world.inventory[STONE] = 4
	world.hud.message_label.text = ""
	var before: int = t.fired(multi_key())
	for i: int in 200: t.attack(target, "ranged", true)
	t.check(t.fired(multi_key()) == before and int(world.inventory[STONE]) == 4 and t.procs.is_on(str(t.record(MULTI).id)), "4 are too few: no shot, nothing taken, still ON")
	t.check(world.hud.message_label.text.begins_with(MULTI + " · " + STONE), "it says why: " + world.hud.message_label.text)
	world.hud.message_label.text = ""
	for i: int in 300: t.attack(target, "ranged", true)
	t.check(world.hud.message_label.text.is_empty(), "once, not at each attack")
	world.inventory[STONE] = 5
	t.check(t.until(multi_key(), target, 400, "ranged") and int(world.inventory.get(STONE, 0)) == 0, "5 bring it back without another press")
	t.pays_from_a_stack(multi_key(), target, STONE, 5, "ranged")

## 44262 #메인 names its shots by MultipleSpellGroup 11 only.
func death_shot_rows() -> void:
	rows.as_class(JOB, ["데스샷"], "라이플")
	var skill: Dictionary = t.resolved("데스샷")
	for name: String in ["SpellDamageBase", "SpellDamageDiceNumber", "SpellDamageDiceSpotCount", "SpellPhysicalDamageAdditionHit", "SpellWeaponBasedDamage", "SpellAttackType"]:
		t.check(rows.spell(FIRST, name) > 0 and rows.spell(FIRST, name) == rows.spell(SECOND, name), "both shots have the same " + name)
	var dice: Dictionary = skill.get("source_damage_dice", {})
	t.check([int(skill.power), int(dice.get("number", 0)), int(dice.get("sides", 0))] == ["SpellDamageBase", "SpellDamageDiceNumber", "SpellDamageDiceSpotCount"].map(func(name: String) -> int: return int(rows.spell(FIRST, name))), "each shot does its row's damage: %s %s" % [skill.power, dice])
	t.check(int(dice.get("damage_spell_id", 0)) == FIRST and bool(skill.get("source523_weapon_based", false)) and int(skill.hits) == 2 and str(skill.attack_type) == "ranged", "two ranged weapon shots of 44292")
	rows.near(float(skill.status_chance), rows.spell(SECOND, "SpellHitProbabilityBase") / 1000000.0, "stun base chance")
	t.check(skill.get("duration_bounds", []) == [rows.spell(SECOND, "SpellDebuffMinDuration"), rows.spell(SECOND, "SpellDebuffMaxDuration")], "stun time %s" % [skill.get("duration_bounds", [])])
	t.check(int(skill.get("source_debuff", {}).get("buff_id", 0)) == int(rows.spell(SECOND, "BuffClassID")), "its own BuffClass")
	t.check(t.catalog.source523.material_text(skill) == "총알 2개 · 명예 코인 10개", "its materials: " + t.catalog.source523.material_text(skill))
	t.check(t.catalog.source523.detail_text(skill, false).contains("기절 지속: %.1f~%.1f초" % skill.duration_bounds), "the detail names the stun: " + t.catalog.source523.detail_text(skill, false).strip_edges())
	var target: TwilightMonster = rows.monster()
	for difference: int in [-30, -5, 0, 3, 30]: rows.near(rows.chance_at(skill, target, 80, 80 - difference), rows.by_level(SECOND, difference), "데스 샷 at %+d levels" % difference)
	target.stun_resistance = 50
	rows.near(rows.chance_at(skill, target, 80, 80), rows.by_level(SECOND, 0) * 0.5, "the stun resistance takes its share")
	target.stun_resistance = 0
	target.is_boss = true
	rows.near(rows.chance_at(skill, target, 80, 80), rows.by_level(SECOND, 0) * float(t.skills.status.rules.boss_chance_factor), "the boss factor stays")
	target.status_immunities.append("stun")
	t.check(not t.skills.status.can_affect(skill, target), "an immune boss stays immune")
	# Its cost, reuse and range were the original's already.
	var main: Dictionary = t.SOURCE.row("SpellClass", 44262)
	t.check(int(skill.mp) == int(main.MPCost) and int(skill["items"]["명예 코인"]) == int(main.SpellMaterialItemAmount) and float(skill.cooldown) == float(main.CastDelay) / 1000.0 and float(skill.range) == float(main.CastRange) * 32.0, "cost, reuse and range of 44262")

func death_shot_lands() -> void:
	rows.as_class(JOB, ["데스샷"], "라이플")
	t.world.level = 80
	var target: TwilightMonster = rows.monster()
	target.monster_level = 80
	# AC and evasion that stop an ordinary shot.
	target.armor_class = -200
	t.check(t.skills.physical_hit_chance(t.world._ranged_accuracy_stat(), target, "ranged") < 0.5, "an ordinary shot mostly misses this target")
	rows.near(t.skills.hit_chance(t.resolved("데스샷"), target), 0.95, "its +4000 accuracy passes the AC and the evasion")
	# Each shot has its own hit roll (0.95 at best), only the second one stuns.
	var low: int = int(rows.spell(FIRST, "SpellDamageBase") + rows.spell(FIRST, "SpellDamageDiceNumber"))
	var total: int = 0
	var none: int = 0
	var stunned: int = 0
	var longest: float = 0.0
	target.monster_level = 110
	for i: int in 400:
		t.skills.status.clear()
		target.stun_remaining = 0.0
		var lost: int = t.lost([target], func() -> void: rows.cast_full("데스샷", target))[0]
		total += lost
		if lost == 0: none += 1
		elif not t.check(lost >= low, "a shot does at least its row's damage: %d" % lost): break
		if target.stun_remaining > 0.0: stunned += 1
		longest = maxf(longest, target.stun_remaining)
	var average: float = low + rows.spell(FIRST, "SpellDamageDiceNumber") * (rows.spell(FIRST, "SpellDamageDiceSpotCount") - 1.0) / 2.0
	t.check(none < 10 and total / 400.0 > 2.0 * average * 0.9, "both shots land: %.1f a cast, %d without any" % [total / 400.0, none])
	var chance: float = rows.by_level(SECOND, -30) * 0.95
	t.check(absf(stunned - 400 * chance) <= 4.0 * sqrt(400 * chance * (1.0 - chance)), "one stun roll a cast: %d of 400 at %.2f" % [stunned, chance])
	t.check(longest > 5.0 and longest <= rows.spell(SECOND, "SpellDebuffMaxDuration") + 0.001, "up to 7 s: %.2f" % longest)
	target.monster_level = 80
	t.check(rows.cast_until("데스샷", target, func() -> bool: return target.is_stunned()), "it stuns")
	rows.live(target, 7.2)
	t.check(rows.free_of_status(target), "and it ends by itself")

const RAPID := "래피드 샷"
## 17324 runs 104621: SpellAttackMultiple weapon attacks at the scale of
## InvokeOption 661. With 래피드 샷(트루퍼) it runs 104801 and tries 60144.
func rapid_shot() -> void:
	var scale: float = float(t.SOURCE.row("InvokeOption", 661).Param1) / 1000000.0
	for line: Array in [["라이플", [RAPID], 104621], ["핸드캐넌", [RAPID], 104621], ["라이플", [RAPID, "래피드 샷(트루퍼)"], 104801]]:
		rows.as_class(JOB, line[1], line[0])
		var shot: Dictionary = t.resolved(RAPID)
		var hits: int = int(rows.spell(line[2], "SpellAttackMultiple"))
		var cells: int = int(t.SOURCE.row("SpellClass", line[2]).CastRange) + int(line[0] == "라이플")
		t.check(int(shot.hits) == hits and is_equal_approx(float(shot.range), cells * 32.0) and int(shot["items"][STONE]) == 2 and is_equal_approx(float(shot.cooldown), 0.08), "%s: %d shots, %d cells" % [line, hits, cells])
		t.check(str(shot.desc).contains("%d발" % hits) and str(shot.desc).contains("%d칸" % cells), "its text: %s" % shot.desc)
		var enemy = t.spawn(Vector2(96, 0))
		var plain: float = 0.0
		var dealt: float = 0.0
		var bled: int = 0
		var rounds: int = 600
		for i: int in rounds:
			enemy.hp = enemy.max_hp
			enemy.clear_poison()
			t.skills.status.clear()
			t.world.mp = 5000
			t.world.inventory["총알"] = 1000
			plain += int(t.world._normal_hit_damage_roll(enemy, "ranged", {}, 0).damage)
			if not t.cast(RAPID, enemy): t.check(false, "래피드 샷 is cast"); return
			dealt += enemy.max_hp - enemy.hp
			if enemy.is_poisoned(): bled += 1
		var wanted: float = plain * scale * hits
		t.evidence["rapid %d %s" % [line[2], line[0]]] = [snappedf(plain / rounds, 0.1), snappedf(dealt / rounds, 0.1), bled]
		t.check(absf(dealt - wanted) < 0.08 * wanted, "%d weapon attacks x %.1f: %s" % [hits, scale, t.evidence["rapid %d %s" % [line[2], line[0]]]])
		var chance: float = rows.spell(60144, "SpellHitProbabilityBase") / 1000000.0 if line[2] == 104801 else 0.0
		t.check(absf(bled - rounds * chance) <= 5.0 * sqrt(rounds * chance), "bleeding in %d of %d, original %.0f%%" % [bled, rounds, chance * 100.0])

## 대시 17514, TargettingType 34: where the caster looks, whoever is selected.
func dash_direction() -> void:
	t.check(int(t.SOURCE.row("SpellClass", 17514).TargettingTypeID) == 34, "17514 has no target")
	t.check(str(t.record("대시").id) == t.skills.FACING_DASH, "the 대시 of 17514")
	for line: Array in [[["대시"], 105411], [["대시", "대시(트루퍼)"], 60563]]:
		rows.as_class(JOB, line[0], "라이플")
		var world: Node = t.world
		var cells: int = int(rows.spell(line[1], "SpellMoveMultiple"))
		for offset: float in [-200.0, -20.0, 0.0]:
			world.player.global_position = t.ground
			world.player.motion.direction = Vector2.RIGHT
			var enemy = t.spawn(Vector2(offset, 0)) if offset != 0.0 else null
			t.check(t.cast("대시", enemy), "대시 starts")
			var moved: Vector2 = world.player.global_position - t.ground
			t.check(moved.x > 60.0 and moved.x <= cells * 32.0 + 0.5 and absf(moved.y) < 0.5, "%d cells ahead with an enemy at %s: %s" % [cells, offset, moved])
	t.world.player.global_position = t.ground

## 마나 체인지 18304 takes no HP: AUTO does not ask for any (UseLowMpOnly alone).
func mana_change() -> void:
	rows.as_class(JOB, ["마나 체인지"], "라이플")
	var world: Node = t.world
	world.inventory[STONE] = 100
	world.mp = int(world._effective_max_mp() * 0.3)
	for share: float in [1.0, 0.3]:
		world.hp = int(world._effective_max_hp() * share)
		t.check(t.skills.auto_wants(t.record("마나 체인지")), "AUTO wants it at %.0f%% HP" % (share * 100.0))
	world.mp = int(world._effective_max_mp() * 0.9)
	t.check(not t.skills.auto_wants(t.record("마나 체인지")), "not with MP left")
