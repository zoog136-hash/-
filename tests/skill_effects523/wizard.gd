extends RefCounted
## 마법사 skills on their original 523 rows. The numbers are read from the rows.
const JOB := "마법사"
const HELP = preload("res://tests/skill_effects523/engine_b.gd")
const FEAR := 67054 # 디스인티그레이트(에이션트) (공포 효과)
var t
var rows # engine_b: row values and level rows

func run(test) -> void:
	t = test
	rows = HELP.new()
	rows.t = test
	disintegrate_rows()
	disintegrate_fear()
	chosen_debuff()
	guardian()
	texts()
	magic_master()

## 37901 puts the node row 37921 in the place of 63; its fear is 67054.
func disintegrate_rows() -> void:
	rows.as_class(JOB, ["디스인트그레이트"], "지팡이")
	t.check(not t.resolved("디스인트그레이트").has("status"), "no fear without the higher tier")
	rows.as_class(JOB, ["디스인트그레이트", "디스인트그레이트(에이션트)"], "지팡이")
	var skill: Dictionary = t.resolved("디스인트그레이트")
	t.check(str(skill.status) == "fear" and int(skill.power) == 300 and not skill.has("source_damage_dice"), "the fear, with the damage it had")
	rows.near(float(skill.status_chance), rows.spell(FEAR, "SpellHitProbabilityBase") / 1000000.0, "fear base chance")
	t.check(skill.get("duration_bounds", []) == [rows.spell(FEAR, "SpellDebuffMinDuration"), rows.spell(FEAR, "SpellDebuffMaxDuration")], "fear time %s" % [skill.get("duration_bounds", [])])
	t.check(int(skill.get("source_debuff", {}).get("buff_id", 0)) == int(rows.spell(FEAR, "BuffClassID")), "its own BuffClass")
	t.check(t.catalog.source523.detail_text(skill, false).contains("공포 지속: %.1f~%.1f초" % skill.duration_bounds), "the detail names the fear: " + t.catalog.source523.detail_text(skill, false).strip_edges())
	# The values kept for a game without the pack are the same rows.
	for file: String in ["relations.json", "balance.json"]:
		var data: Dictionary = t.catalog.read_json(file)
		var patch: Dictionary = data.skills["lm_19a961b42a074ce1"].patch.value if file == "balance.json" else t.catalog.relations["lm_19a961b42a074ce1"].patch
		t.check(is_equal_approx(float(patch.status_chance), rows.spell(FEAR, "SpellHitProbabilityBase") / 1000000.0) and patch.get("duration_bounds", []) == skill.get("duration_bounds", []) and float(patch.duration) == rows.spell(FEAR, "SpellDebuffMaxDuration"), file + " states the same fear")
	var target: TwilightMonster = rows.monster()
	for difference: int in [-15, -4, 0, 4, 10, 30]: rows.near(rows.chance_at(skill, target, 80, 80 - difference), rows.by_level(FEAR, difference), "fear at %+d levels" % difference)
	target.fear_resistance = 50
	rows.near(rows.chance_at(skill, target, 80, 80), rows.by_level(FEAR, 0) * 0.5, "the fear resistance takes its share")
	target.status_immunities.append("fear")
	t.check(not t.skills.status.can_affect(skill, target), "an immune boss stays immune")

func disintegrate_fear() -> void:
	rows.as_class(JOB, ["디스인트그레이트", "디스인트그레이트(에이션트)"], "지팡이")
	t.world.level = 80
	var target: TwilightMonster = rows.monster()
	target.monster_level = 80
	var skill: Dictionary = t.resolved("디스인트그레이트")
	t.success_rate("디스인트그레이트 fear", rows.by_level(FEAR, 0), 1000, func() -> bool:
		t.skills.status.clear()
		return t.skills.status.apply(skill, target, t.world))
	t.skills.status.clear()
	target.fear_remaining = 0.0
	var plain: int = rows.hit(target, "magic", false)
	if not t.check(rows.cast_until("디스인트그레이트", target, func() -> bool: return target.is_feared(), 200), "a cast frightens the target"): return
	var buff_id: int = int(rows.spell(FEAR, "BuffClassID"))
	t.check(target.fear_remaining >= rows.spell(FEAR, "SpellDebuffMinDuration") - 0.001 and target.fear_remaining <= rows.spell(FEAR, "SpellDebuffMaxDuration") + 0.001, "for 2 to 3 s: %.2f" % target.fear_remaining)
	rows.near(target.source_523_speed_factor(), 1.0 - rows.buff(buff_id, "MoveSpeedDecrease") / 1000000.0, "it moves at half speed")
	rows.near(rows.hit(target, "magic", false), plain * (1.0 + rows.buff(buff_id, "AttackedMagicDamageScale") / 1000000.0), "and takes half more magic damage", 0.01)
	rows.live(target, 3.2)
	t.check(rows.free_of_status(target) and rows.hit(target, "magic", false) == plain, "all of it ends with the fear")

## 매직 마스터(에이션트) 47402: the passive of the chosen SpellGroup casts its
## debuff at the original odds of a normal attack; no choice, no debuff.
func chosen_debuff() -> void:
	const BASE := ["매직 마스터", "매직 마스터(에이션트)"]
	var groups = t.world.spell_group_conversion
	var kept: Dictionary = groups.state.duplicate(true)
	var bonus: Callable = func(spell: int, kind: String) -> int: return int(t.catalog.source523.spell_rows(spell).filter(func(row: Dictionary) -> bool: return str(row.type.Name) == kind)[0].bonus.Value)
	var children: Array = t.catalog.source523.spell_rows(groups.MAGIC_MASTER).filter(func(row: Dictionary) -> bool: return str(row.type.Name) == "ChildPassiveSpellClassID").map(func(row: Dictionary) -> int: return int(row.bonus.Value))
	t.check(children.size() == 4, "four debuffs to choose from: %s" % [children])
	var shown: Dictionary = {}
	for child: int in children:
		var group: int = int(t.SOURCE.row("SpellClass", child).SpellGroupID)
		var needed: String = str(t.catalog.source523.record_for_spell(bonus.call(child, "SpellLearnCheckByID")))
		var needed_name: String = str(t.catalog.by_id[needed].name)
		var name: String = str(t.SOURCE.row("SpellClass", child).Name).get_slice("_", 1)
		rows.as_class(JOB, BASE + [needed_name], "지팡이")
		groups.state.classes.erase(JOB)
		t.catalog.revision += 1
		t.catalog.stat_signature = ""
		t.check(t.skills.invokes.of("spell").is_empty(), "%s: nothing before the choice" % name)
		groups.state.classes[JOB] = {"group":group, "count":1}
		t.catalog.revision += 1
		t.catalog.stat_signature = ""
		var found: Array = t.skills.invokes.of("spell")
		if not t.check(found.size() == 1, "%s: one option after it, %d" % [name, found.size()]): continue
		var option: Dictionary = t.catalog.source523.buff_data(bonus.call(child, "BuffClassID")).bonuses.filter(func(entry: Dictionary) -> bool: return str(entry.type.Name) == "InvokeOption")[0].bonus
		var cast_spell: int = int(t.SOURCE.row("InvokeOption", int(option.BonusApplicationTargetID)).Param1)
		rows.near(float(found[0].chance), float(option.Value) / 1000000.0, "%s: the original chance" % name)
		t.check(int(found[0].cast_spell) == cast_spell and is_equal_approx(float(found[0].reuse), float(t.SOURCE.row("SpellClass", cast_spell).CastDelay) / 1000.0), "%s: %d every %s s" % [name, cast_spell, found[0].reuse])
		var target: TwilightMonster = rows.monster()
		target.monster_level = t.world.level
		var hits: int = 0
		var total: int = 3000
		var longest: float = 0.0
		var shortest: float = INF
		var changed: Dictionary = {}
		for i: int in total:
			t.skills.status.clear()
			t.attack(target, "magic")
			var entry: Dictionary = t.skills.status.debuffs.get(target.get_instance_id(), {})
			if entry.is_empty() or entry.sources.is_empty(): continue
			hits += 1
			for key: String in entry.sources:
				longest = maxf(longest, float(entry.sources[key].remaining))
				shortest = minf(shortest, float(entry.sources[key].remaining))
				changed = entry.sources[key]
		var odds: float = float(option.Value) / 1000000.0 * rows.by_level(cast_spell, 0)
		t.check(absf(hits - odds * total) <= 5.0 * sqrt(total * odds * (1.0 - odds)), "%s: %d of %d hits, original %.3f" % [name, hits, total, odds])
		t.check(hits > 0 and shortest >= rows.spell(cast_spell, "SpellDebuffMinDuration") - 0.05 and longest <= rows.spell(cast_spell, "SpellDebuffMaxDuration") + 0.05, "%s: %.1f to %.1f s" % [name, shortest, longest])
		shown[name] = {"hits":hits, "of":total, "changed":str(changed).left(400)}
		# Without its own debuff skill, or below 에이션트, the choice does nothing.
		for lost: Array in [BASE, ["매직 마스터", needed_name]]:
			rows.as_class(JOB, lost, "지팡이")
			t.check(t.skills.invokes.of("spell").is_empty(), "%s: nothing with only %s" % [name, lost])
	t.evidence["매직 마스터(에이션트)"] = shown
	groups.state = kept
	t.catalog.revision += 1
	t.catalog.stat_signature = ""
	t.skills.status.clear()

## 서먼 가디언 38021: an hour; at 15 % HP (BuffClass 55711) it turns into 가디언
## 실드 104091: stun, hold and fear end, a shield of 5 s, not again within 15 s.
func guardian() -> void:
	const NAME := "서먼 가디언"
	var world: Node = t.world
	var summons = t.skills.summons
	rows.as_class(JOB, [NAME], "지팡이")
	t.check(is_equal_approx(float(t.resolved(NAME).duration), rows.spell(38021, "SpellBuffDuration")), "it stays %s s" % t.resolved(NAME).duration)
	var maximum: int = world._effective_max_hp()
	for turn: int in 2:
		world.active_skill_buffs.clear()
		world.hp = maximum
		var reuse: float = float(world.skill_cooldowns.get("guardian_shield:104091", 0.0))
		world.mp = 5000
		t.check(t.cast(NAME, null, turn == 1) and summons.active(), "the guardian comes: %s" % world.hud.message_label.text)
		world.skill_cooldowns["guardian_shield:104091"] = reuse
		world.player.apply_stun(5.0)
		world.player.apply_hold(5.0)
		world.hp = int(maximum * 0.2)
		summons.tick(0.05)
		t.check(summons.active() and world.player.is_stunned(), "20 % HP: still a guardian")
		world.hp = int(maximum * 0.14)
		summons.tick(0.05)
		var shield: Dictionary = t.skills.shields.get(str(t.record(NAME).id), {})
		if turn == 0:
			t.check(not summons.active() and is_equal_approx(float(shield.get("remaining", 0)), rows.spell(77931, "SpellBuffDuration")) and not world.player.is_stunned() and not world.player.is_held(), "14 %% HP: a shield of %s s, the caster is free" % shield.get("remaining"))
			t.check(is_equal_approx(float(world.skill_cooldowns["guardian_shield:104091"]), float(t.SOURCE.row("SpellClass", 104091).CastDelay) / 1000.0), "again after 15 s")
			t.skills.shields.clear()
			world.skill_cooldowns.erase(NAME)
			world.skill_global_cooldown = 0.0
		else: t.check(summons.active() and shield.is_empty(), "within 15 s the next one stays a guardian")
		world.player.clear_status_effects()
	summons.clear()
	world.active_skill_buffs.clear()
	world.hp = maximum

## Lines of the original texts and rows that were not read: 풀 힐 "회복 마법량 감소
## 효과 무시", 인비지블리티 후유증 5 s, 앱솔루트 배리어 "쿨타임 감소 능력치의 영향을
## 받지 않는다", 카운터 디텍션 15 cells, 매직 마스터(에이션트) MP cost limit.
func texts() -> void:
	var world: Node = t.world
	var foes = world.patch523_npc_spells
	rows.as_class(JOB, ["풀 힐", "그레이터 힐"], "지팡이")
	var healed: Dictionary = {}
	for name: String in ["풀 힐", "그레이터 힐"]:
		for held: bool in [false, true]:
			if held: foes.player_buffs[-523] = {"values":{"HPHealDecreasePercent":900000}, "remaining":99.0}
			var sum: int = 0
			for i: int in 60:
				world.hp = 1
				world.mp = 5000
				t.check(t.cast(name) or healed.size() > 9, name + " is cast")
				sum += world.hp - 1
			healed[[name, held]] = sum / 60.0
			foes.player_buffs.erase(-523)
	t.evidence["heals without and under a 90 % decrease"] = healed.values()
	t.check(rows.spell(47412, "IgnoreHPHealDecreasePercent") == 1.0 and healed[["풀 힐", true]] > healed[["풀 힐", false]] * 0.8, "풀 힐 heals whole: %s" % [healed])
	t.check(healed[["그레이터 힐", true]] < healed[["그레이터 힐", false]] * 0.3, "그레이터 힐 does not")
	# 후유증, however it ends; not after a death, not on a load.
	const HIDE := "인비지블리티"
	var after: float = rows.spell(103271, "SpellBuffDuration")
	for way: String in ["again", "hit", "time"]:
		rows.as_class(JOB, [HIDE], "지팡이")
		t.check(t.cast(HIDE), "hidden")
		t.pass_time(0.1)
		world.skill_cooldowns.clear()
		world.skill_global_cooldown = 0.0
		match way:
			"again": t.skills.cast(t.record(HIDE), true)
			"hit": t.skills.dispel_active_buff(HIDE)
			"time": world._tick_skill_buffs(9999.0)
		t.pass_time(0.1)
		t.check(not world.active_skill_buffs.has(HIDE) and after == 5.0 and is_equal_approx(t.reuse(HIDE), after) and not t.cast(HIDE, null, true), "%s: not again for %s s, %s" % [way, after, t.reuse(HIDE)])
	# A fixed reuse beside one that is not.
	rows.as_class(JOB, ["앱솔루트 배리어", "이뮨 투 함"], "지팡이")
	var swift: Array = []
	for haste: float in [0.0, 30.0]:
		world.active_skill_buffs["검증"] = {"remaining":99.0, "skill_id":"", "skill_stats":{"castSpeed":haste}}
		t.skills.hit_stats_dirty = true
		swift.append([world._skill_cooldown_factor(), t.skills.cooldown_seconds(t.resolved("앱솔루트 배리어")), t.skills.cooldown_seconds(t.resolved("이뮨 투 함"))])
	world.active_skill_buffs.erase("검증")
	t.skills.hit_stats_dirty = true
	t.check(swift[1][0] < swift[0][0] and swift[0][1] == 12.5 and swift[1][1] == 12.5 and swift[1][2] < swift[0][2], "앱솔루트 배리어 12.5 s whatever the haste: %s" % [swift])
	t.check(float(t.resolved("카운터 디텍션").radius) == rows.SOURCE.row("SpellClass", 37051).TargetAreaRadius * 48.0 and float(t.resolved("디텍션").radius) == 720.0, "카운터 디텍션 reaches 15 cells: %s" % t.resolved("카운터 디텍션").radius)
	t.evidence["카운터 디텍션 reuse, MP"] = [t.resolved("카운터 디텍션").cooldown, t.resolved("카운터 디텍션").mp]
	# INT 45 takes 30 % off, INT 60 with 에이션트 40 %.
	var EFFECTS = preload("res://scripts/progression/stat_effects523.gd")
	rows.as_class(JOB, ["매직 마스터"], "지팡이")
	t.check(t.skills.more_mp_percent() == 0, "매직 마스터 alone keeps the limit")
	rows.as_class(JOB, ["매직 마스터", "매직 마스터(에이션트)"], "지팡이")
	t.check(t.skills.more_mp_percent() == 10 and [EFFECTS.int_mp_percent(45), EFFECTS.int_mp_percent(60), EFFECTS.int_mp_percent(45, 10), EFFECTS.int_mp_percent(60, 10), EFFECTS.int_mp_percent(99, 10)] == [30, 30, 30, 40, 40], "에이션트: 40 %% at most, by INT: %d" % t.skills.more_mp_percent())

## 매직 마스터 47372: "공격 마법 재사용 대기시간 감소", "일부 스킬 그룹 변경
## (디버프형 : 특수)" while it is on, and no other number of its own.
func magic_master() -> void:
	const MASTER := "매직 마스터"
	var world: Node = t.world
	var named := func(spell: int) -> String: return str(t.catalog.by_id[t.catalog.source523.record_for_spell(spell)].name)
	var strikes: Array = [62, 47, 51, 60, 63].map(func(spell: int) -> Array: return [named.call(spell), spell])
	var weak: String = named.call(372)
	var shown: Dictionary = {}
	for tier: Array in [[MASTER], [MASTER, "매직 마스터(에이션트)"]]:
		rows.as_class(JOB, tier + strikes.map(func(part: Array) -> String: return part[0]) + [weak], "지팡이")
		for on: bool in [false, true]:
			if on: t.check(t.cast(MASTER) and world.active_skill_buffs.has(MASTER), "%s is on" % tier[-1])
			for part: Array in strikes:
				var change: Dictionary = {}
				for row: Dictionary in rows.SOURCE.related("SpellChangeCastGroup", "SpellClassID", part[1]):
					if int(row.CharacterClassID) == 3: change = row
				var wanted: float = float(change.CastDelay if on else rows.SOURCE.row("SpellClass", part[1]).CastDelay) / 1000.0
				t.check(rows.spell(part[1], "RequiredChangeCastGroupSpellClassID") == 47372.0 and is_equal_approx(t.skills.cooldown_seconds(t.resolved(part[0])), wanted), "%s, %s on %s: %s s" % [part[0], tier[-1], on, wanted])
				world.mp = 5000
				t.check(t.cast(part[0], t.spawn(Vector2(96, 0))) and absf(t.reuse(part[0]) - wanted) < 0.001, "and so it waits: %s" % t.reuse(part[0]))
				shown["%s %s" % [part[0], on]] = t.reuse(part[0])
			t.check(t.skills.cast_group_of(t.resolved(weak)) == (3 if on else 1), "위크니스 is 특수 while it is on")
			t.check([t.skills.stat("sp"), t.skills.stat("castSpeed"), t.skills.stat("magicHit")] == [0.0, 0.0, 0.0], "no SP, haste or hit of its own")
			t.check((world._current_attack_kind() == "magic") == on, "the staff strikes with magic while it is on")
		world.active_skill_buffs.clear()
		t.skills.hit_stats_dirty = true
	t.evidence["매직 마스터: reuse off, on"] = shown
