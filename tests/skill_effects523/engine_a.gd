extends RefCounted
## The cast route on actual Main: replacements (SpellTransformID), follow-up
## spells, stages, areas, conditions of use. Expected values come from the
## original rows.
const JOB := "기사"
const WIND: int = 6 # SpellGroup Elemental_Wind, the group of 스트라이커 게일
var t

func run(test) -> void:
	t = test
	knight()
	berserker()
	elf()
	thunder()
	holy_knight()
	dark_knight()
	others()

func use(job: String, names: Array, weapon: String) -> void:
	t.current_job = job
	t.arrange(names, weapon)

## `count` paid presses, so a debuff with a chance is all but certain to land.
func repeat(name: String, target, count: int) -> void:
	var accepted: int = 0
	t.world.spell_group_conversion.restore({"schema":1, "source_snapshot":"patch523", "classes":{"요정":{"group":WIND, "count":0}}})
	for i: int in count:
		t.world.mp = 5000
		if t.cast(name, target): accepted += 1
	t.check(accepted == count, "%s is cast every time: %d of %d (%s)" % [name, accepted, count, t.skills.ready(t.record(name), true)])

func spell(id: int, name: String) -> int: return t.read_value(id, name)
func row(id: int) -> Dictionary: return t.SOURCE.row("SpellClass", id)
func near(a: Variant, b: float) -> bool: return a != null and absf(float(a) - b) < 0.001

## The result of one cast is exactly the replacing spell's own row.
func replaced(name: String, to: int) -> Dictionary:
	var skill: Dictionary = t.resolved(name)
	var r: Dictionary = row(to)
	t.check(int(skill.get("approx_transform", {}).get("to_spell", 0)) == to, "%s casts %d (%s)" % [name, to, skill.get("approx_transform")])
	t.check(int(skill.mp) == int(r.MPCost) and near(skill.cooldown, float(r.CastDelay) / 1000.0), "%s takes the cost and reuse delay of %d: %s MP, %s s" % [name, to, skill.mp, skill.cooldown])
	if int(r.TargettingTypeID) == 2 and int(r.CastRange) > 0: t.check(near(skill.range, maxf(32.0, float(r.CastRange) * 32.0)), "%s range %s of %d" % [name, skill.range, to])
	return skill

func status_row(skill: Dictionary, id: int) -> void:
	t.check(near(skill.get("status_chance"), spell(id, "SpellHitProbabilityBase") / 1000000.0) and skill.get("duration_bounds") == [float(spell(id, "SpellDebuffMinDuration")), float(spell(id, "SpellDebuffMaxDuration"))], "%d chance and duration: %s %s" % [id, skill.get("status_chance"), skill.get("duration_bounds")])
	t.check(int(skill.power) == spell(id, "SpellDamageBase") and int(skill.source_damage_dice.number) == spell(id, "SpellDamageDiceNumber") and int(skill.source_damage_dice.sides) == spell(id, "SpellDamageDiceSpotCount"), "%d damage row" % id)
	t.check(int(skill.source523_effect_row.ID) == id, "%d original sprite row" % id)

func knight() -> void:
	use("기사", ["쇼크 스턴"], "양손검")
	t.check(not t.resolved("쇼크 스턴").has("approx_transform"), "no replacement without an owner")
	use("기사", ["쇼크 스턴", "쇼크 스턴(베테랑)"], "양손검")
	status_row(replaced("쇼크 스턴", 55344), 55344)
	var far = t.spawn(Vector2(90, 0))
	t.check(t.cast("쇼크 스턴", far), "three cells away is in the range of 55344")
	# One stun roll per cast, the replacing one: 70 % of what hits.
	var hits: float = t.skills.hit_chance(t.resolved("쇼크 스턴"), far)
	t.success_rate("쇼크 스턴(베테랑)", hits * 0.7, 400, func() -> bool:
		far.stun_remaining = 0.0
		far.hp = far.max_hp
		t.skills.impact(t.resolved("쇼크 스턴"), far)
		return far.is_stunned())
	use("기사", ["쇼크 스턴", "그랜드 마스터: 스턴"], "양손검")
	replaced("쇼크 스턴", 55444)
	use("기사", ["쇼크 스턴", "쇼크 스턴(베테랑)", "그랜드 마스터: 스턴"], "양손검")
	status_row(replaced("쇼크 스턴", 55424), 55424)
	use("기사", ["쇼크 스턴", "쇼크 스턴(베테랑)", "쇼크 스턴(마스터)", "그랜드 마스터: 스턴"], "양손검")
	status_row(replaced("쇼크 스턴", 55434), 55434)
	stages("쇼크 스턴", 55434)
	use("기사", ["클리어", "클리어(베테랑)"], "양손검")
	var clear: Dictionary = replaced("클리어", 56284)
	t.check(near(clear.heal_percent, spell(66702, "HPRestorationPercent") / 1000000.0) and clear.statuses.has("stun") and clear.statuses.has("hold") and clear.statuses.has("fear"), "클리어(베테랑) heal and releases: %s %s" % [clear.heal_percent, clear.statuses])
	t.world.hp = 1
	t.world.player.stun_remaining = 20.0
	t.world.player.fear_remaining = 20.0
	t.world.player.silence_remaining = 20.0
	t.check(t.cast("클리어"), "클리어 is cast while stunned")
	t.check(not t.world.player.is_stunned() and not t.world.player.is_feared() and t.world.hp >= int(t.world._effective_max_hp() * 0.69), "and releases and heals: %d" % t.world.hp)
	t.world.player.silence_remaining = 0.0
	# 데몰리션: every enemy in the 90 degree sector, then the second strike.
	use("기사", ["데몰리션"], "양손검")
	var ahead: Array = [t.spawn(Vector2(40, 0)), t.spawn(Vector2(60, 20)), t.spawn(Vector2(-50, 0))]
	var lost: Array = t.lost(ahead, func() -> void: t.check(t.cast("데몰리션", ahead[0]), "데몰리션 is cast"))
	t.check(lost[0] > 0 and lost[1] > 0 and lost[2] == 0, "98831 strikes its sector: %s" % [lost])
	var reuse: float = t.reuse("데몰리션")
	t.pass_time(0.6)
	t.world.skill_global_cooldown = 0
	lost = t.lost(ahead, func() -> void: t.check(t.cast("데몰리션", ahead[0], true), "98821 follows while the first is on reuse"))
	t.check(lost[0] > 0 and lost[1] > 0 and near(t.reuse("데몰리션"), reuse), "100831 strikes once more: %s" % [lost])
	t.world.skill_global_cooldown = 0
	t.check(not t.cast("데몰리션", ahead[0], true), "and only once")
	use("기사", ["데몰리션", "블로우 어택"], "양손검")
	t.check(t.resolved("데몰리션").get("stages523", {}).get("combo") == [100721, 100731], "블로우 어택 has three strikes")
	# 블레이드 스턴 99741 leaves out the monster the cast was aimed at.
	use("기사", ["블레이드 스턴"], "양손검")
	var blade: Array = [t.spawn(Vector2(40, 0)), t.spawn(Vector2(60, 0)), t.spawn(Vector2(50, 20)), t.spawn(Vector2(50, -20))]
	var before: int = int(t.skills.event_counts.get("lmref_e4a1c71950a0e431", 0))
	lost = t.lost(blade, func() -> void: t.cast("블레이드 스턴", blade[0]))
	t.check(lost[0] > 0 and lost.slice(1).filter(func(hp: int) -> bool: return hp > 0).size() == int(row(99741).TargetLimitCount) and int(t.skills.event_counts.get("lmref_e4a1c71950a0e431", 0)) - before == 3, "one hit on the target, one on %d others: %s" % [int(row(99741).TargetLimitCount), lost])

## Success / fail follow-ups of the replaced spell.
func stages(name: String, from: int) -> void:
	var seen: Dictionary = {}
	for i: int in 60:
		var target = t.spawn(Vector2(40, 0))
		t.skills.stages.clear()
		t.cast(name, target)
		var stunned: bool = target.is_stunned()
		var stage: Dictionary = t.skills.stage_skill(t.record(name))
		if not stage.is_empty():
			var to: int = int(stage.stage_spell523)
			if stunned or to == spell(from, "FailChangeSpellClassID"): seen[to] = true
			t.check(to == spell(from, "SuccessChangeSpellClassID" if stunned else "FailChangeSpellClassID"), "%d after %s" % [to, "a stun" if stunned else "a failure"])
			if to == spell(from, "SuccessChangeSpellClassID") and not seen.has("struck"):
				seen["struck"] = true
				t.world.skill_global_cooldown = 0
				var hp: int = target.hp
				t.check(int(stage.power) == spell(to, "SpellDamageBase") and int(stage.mp) == int(row(to).MPCost), "%d own damage and cost" % to)
				t.check(t.cast(name, target, true) and target.hp < hp and t.skills.stage_skill(t.record(name)).is_empty(), "%d strikes once" % to)
		target.free()
	t.check(seen.has(spell(from, "SuccessChangeSpellClassID")) and seen.has(spell(from, "FailChangeSpellClassID")), "both follow-ups open: %s" % [seen.keys()])
	t.pass_time(3.2)
	t.check(t.skills.stages.is_empty(), "and close after their own delay")

func berserker() -> void:
	use("광전사", ["차지"], "도끼")
	var target = t.spawn(Vector2(150, 0))
	var from: Vector2 = t.world.player.global_position
	var hp: int = target.hp
	t.check(t.cast("차지", target) and hp - target.hp >= spell(49061, "SpellDamageBase") and t.world.player.global_position.distance_to(target.global_position) < 40.0, "차지 49061 hits on arrival: %d" % [hp - target.hp])
	target.free()
	t.world.player.global_position = from
	t.check(t.cast("차지") and t.world.player.global_position.distance_to(from) > 64.0, "차지 needs no target: %.0f px" % t.world.player.global_position.distance_to(from))
	use("광전사", ["차지", "차지(라이징)"], "도끼")
	var rising: Dictionary = replaced("차지", 60504)
	var stun: Dictionary = rising.approx_child.next
	t.check(near(stun.hit_chance, spell(64941, "SpellHitProbabilityBase") / 1000000.0) and stun.duration == [2.0, 6.0], "64941 stun: %s" % [stun])
	t.check(int(rising.no_target523) == 114532, "its own cast without a target")
	t.world.player.fear_remaining = 5.0
	target = t.spawn(Vector2(150, 0))
	hp = target.hp
	t.check(t.cast("차지", target) and target.hp < hp, "usable in the listed fears")
	target.free()
	t.world.player.fear_remaining = 0.0
	t.world.player.stun_remaining = 5.0
	t.check(not t.skills.ready(t.record("차지")), "not while stunned")
	t.world.player.stun_remaining = 0.0
	t.cast("차지")
	t.check(near(t.reuse("차지"), float(row(114532).CastDelay) / 1000.0 * t.world._skill_cooldown_factor()), "114532 reuse without a target: %s" % t.reuse("차지"))
	use("광전사", ["타이탄 스턴"], "양손검")
	t.check(not t.catalog.enabled(t.record("타이탄 스턴")), "52591 needs an axe or a spear")
	for weapon: String in ["도끼", "창"]:
		use("광전사", ["타이탄 스턴", "토마호크"], weapon)
		t.check(t.catalog.enabled(t.record("타이탄 스턴")) and t.catalog.enabled(t.record("토마호크")), "usable with " + weapon)
	use("광전사", ["타이탄 스턴", "버닝 하트"], "도끼")
	t.check(int(t.resolved("타이탄 스턴").approx_child.effect_spell) == 114792, "the bundle runs 114792 in the place of 52591")
	use("광전사", ["가이아", "버닝 하트"], "도끼")
	replaced("가이아", 115122)
	t.check(bool(t.resolved("가이아").cast_while_disabled), "가이아 is usable while disabled")

func elf() -> void:
	use("요정", ["스트라이커 게일"], "활")
	var target = t.spawn(Vector2(40, 0))
	repeat("스트라이커 게일", target, 30)
	t.check(target.hold_remaining <= 0.0 and t.skills.status.modifier(target, "source_ranged_evasion") == -100.0 and t.skills.status.modifier(target, "taken") == 0.0, "only the learned spirit spell's debuff")
	t.check(near(t.resolved("스트라이커 게일").range, (float(row(91).CastRange) + 4.0) * 32.0), "bow range +4 cells: %s" % t.resolved("스트라이커 게일").range)
	use("요정", ["스트라이커 게일"], "단검")
	t.check(near(t.resolved("스트라이커 게일").range, float(row(91).CastRange) * 32.0), "without a bow: %s" % t.resolved("스트라이커 게일").range)
	use("요정", ["스트라이커 게일", "폴루트 워터"], "활")
	target = t.spawn(Vector2(40, 0))
	repeat("스트라이커 게일", target, 30)
	t.check(t.skills.status.modifier(target, "source_ranged_evasion") == -100.0 and t.skills.status.modifier(target, "source_potion_heal_decrease_raw") == 800000.0 and target.hold_remaining <= 0.0, "both learned debuffs stay together")
	use("요정", ["스트라이커 게일", "엘리멘탈 마스터"], "활")
	t.check(near(t.resolved("스트라이커 게일").approx_child.hit_chance, spell(77671, "SpellHitProbabilityBase") / 1000000.0), "엘리멘탈 마스터 77671: %s" % t.resolved("스트라이커 게일").approx_child.hit_chance)

func thunder() -> void:
	use("뇌신", ["썬더 스턴", "썬더 스턴(미스틱)"], "창")
	status_row(replaced("썬더 스턴", 70201), 70201)
	use("뇌신", ["플래시"], "창")
	var target = t.spawn(Vector2(120, 0))
	var hp: int = target.hp
	t.check(t.cast("플래시", target), "플래시 is cast")
	t.pass_time(1.5)
	t.check(hp - target.hp >= spell(69401, "SpellDamageBase"), "69401 lands on arrival: %d" % [hp - target.hp])
	use("뇌신", ["플래시", "플래시(미스틱)"], "창")
	target = t.spawn(Vector2(120, 0))
	hp = target.hp
	replaced("플래시", 69781)
	t.check(t.cast("플래시", target) and hp - target.hp >= spell(69801, "SpellDamageBase"), "69801 with the mystic move: %d" % [hp - target.hp])

func holy_knight() -> void:
	use("신성검사", ["세인트 이뮨", "세인트 이뮨(디바인)"], "한손검")
	var immune: Dictionary = replaced("세인트 이뮨", 61214)
	t.check(near(immune.duration, spell(61214, "SpellBuffDuration")) and near(immune.stats.receivedReductionPct, 50.0) and not immune.stats.has("receivedMultiplier"), "72 s, the level 90 row alone: %s" % [immune.stats])
	t.check(t.cast("세인트 이뮨") and near(t.world.active_skill_buffs["세인트 이뮨"].remaining, 72.0), "and the buff it gives")
	use("신성검사", ["세인트 스턴", "세인트 스턴(디바인)"], "한손검")
	status_row(replaced("세인트 스턴", 41791), 41791)
	use("신성검사", ["세인트 그레이스", "세라핌"], "한손검")
	replaced("세인트 그레이스", 118194)
	t.world.hp = 1
	t.check(t.cast("세인트 그레이스") and t.world.hp >= int(t.world._effective_max_hp() * 0.49), "118204 heals half: %d" % t.world.hp)
	use("신성검사", ["세인트 퍼니셔"], "한손검")
	var target = t.spawn(Vector2(100, 0))
	var hp: int = target.hp
	t.check(t.cast("세인트 퍼니셔", target) and hp - target.hp >= spell(79532, "SpellDamageBase"), "79532 strikes the target: %d" % [hp - target.hp])
	use("신성검사", ["세인트 체이서"], "한손검")
	target = t.spawn(Vector2(120, 0))
	hp = target.hp
	t.check(t.cast("세인트 체이서", target) and hp - target.hp >= spell(79352, "SpellDamageBase"), "79352 after the move: %d" % [hp - target.hp])

func dark_knight() -> void:
	use("암흑기사", ["다크 스턴", "다크 스턴(어벤져)"], "한손검")
	t.check(not t.catalog.enabled(t.record("다크 스턴")), "다크 스턴 needs a shield or a guarder")
	t.world.equipped_items["offhand"] = {"name":"검증 방패", "slot":"offhand", "type":"방패"}
	t.catalog.revision += 1
	t.check(t.catalog.enabled(t.record("다크 스턴")), "and is usable with one")
	var skill: Dictionary = replaced("다크 스턴", 35372)
	status_row(skill, 35372)
	t.check(near(skill.debuff.get("reduction"), -20.0) and near(skill.debuff.get("mr"), -40.0), "35372 debuff: %s" % [skill.debuff])
	# Two tiers of one BuffGroup: the higher priority replaces.
	use("암흑기사", ["카운터 리벤지", "카운터 리벤지(어벤져)", "카운터 리벤지(다크로드)"], "한손검")
	t.check(int(t.catalog.spell_swaps().get(34862, 0)) == 56964, "카운터 리벤지(다크로드) over 어벤져: %s" % t.catalog.spell_swaps())
	use("암흑기사", ["다크 소울", "다크 소울(어벤져)"], "한손검")
	var stack: Dictionary = t.skills.stackable.spec_for(t.record("다크 소울"))
	t.check(int(stack.max_stack) == spell(89112, "StackableSpellMaxStack") and near(stack.radius, float(row(89112).TargetAreaRadius) * 48.0) and int(stack.effect.base) == spell(89102, "SpellDamageBase") and int(stack.effect.targets) == spell(89102, "SampleTargetMaxCount"), "다크 소울(어벤져) stacks as 89112: %s" % [stack.effect])
	use("암흑기사", ["다크 디멘션"], "한손검")
	var from: Vector2 = t.world.player.global_position
	t.check(t.cast("다크 디멘션") and t.world.player.global_position.distance_to(from) > 64.0, "다크 디멘션 moves without a target")

func others() -> void:
	use("다크엘프", ["쉐도우 하이딩"], "단검")
	t.check(t.cast("쉐도우 하이딩") and t.world.is_player_concealed(), "쉐도우 하이딩 conceals")
	var mp: int = t.world.mp
	t.check(t.skills.cast(t.record("쉐도우 하이딩"), true) and not t.world.is_player_concealed() and t.world.mp == mp, "a second press ends it, free")
	use("다크엘프", ["쉐도우 대시"], "단검")
	t.check(t.cast("쉐도우 대시"), "쉐도우 대시 needs no target")
	t.check(t.world.active_skill_buffs.has("쉐도우 대시 (발동)") and near(t.world.active_skill_buffs["쉐도우 대시 (발동)"].speed, 1.3), "65488 speed: %s" % [t.world.active_skill_buffs.keys()])
	use("군주", ["엑스칼리버", "엑스칼리버(마스터)"], "양손검")
	status_row(replaced("엑스칼리버", 87248), 87248)
	use("군주", ["카이저"], "양손검")
	var target = t.spawn(Vector2(40, 0))
	t.cast("카이저", target)
	t.check(near(t.world.active_skill_buffs.get("카이저 (발동)", {}).get("skill_stats", {}).get("def"), 100.0), "87578 on oneself once, with no other enemy")
	use("군주", ["임페리얼 배리어"], "양손검")
	t.world.player.stun_remaining = 5.0
	t.check(t.cast("임페리얼 배리어") and not t.world.player.is_stunned() and t.skills.stat("invulnerable") + float(t.world.active_skill_buffs.get("임페리얼 배리어 (발동)", {}).get("skill_stats", {}).get("invulnerable", 0)) > 0.0, "88211 while stunned: %s" % [t.world.active_skill_buffs.keys()])
	t.world.player.stun_remaining = 0.0
	use("마검사", ["룬 스트라이크"], "룬소드")
	target = t.spawn(Vector2(40, 0))
	t.cast("룬 스트라이크", target)
	var hp: int = target.hp
	var near_by: Array = [t.spawn(Vector2(60, 0)), t.spawn(Vector2(50, 20)), t.spawn(Vector2(50, -20))]
	t.pass_time(1.0)
	t.check(target.hp == hp, "95742 waits")
	var sealed: Array = t.lost(near_by + [target], func() -> void: t.pass_time(0.3))
	t.check(sealed[3] > 0 and sealed.filter(func(value: int) -> bool: return value > 0).size() == int(row(95742).TargetLimitCount), "and lands after %d ms on %d: %s" % [spell(95752, "NextSpellDelay"), int(row(95742).TargetLimitCount), sealed])
	use("마법사", ["다크스타"], "지팡이")
	var around: Array = [t.spawn(Vector2(40, 0)), t.spawn(Vector2(60, 20)), t.spawn(Vector2(-50, 0)), t.spawn(Vector2(0, 60)), t.spawn(Vector2(0, -60))]
	var silenced: int = 0
	for i: int in 20:
		for monster in around: monster.silence_remaining = 0.0
		var lost: Array = t.lost(around, func() -> void: t.cast("다크스타"))
		if i == 0: t.check(lost.all(func(value: int) -> bool: return value >= 2 * (spell(47382, "SpellDamageBase") + spell(47382, "SpellDamageDiceNumber")) * 0.8), "two meteors: %s" % [lost])
		silenced = maxi(silenced, around.filter(func(monster) -> bool: return monster.silence_remaining > 0.0).size())
	t.check(silenced > 0 and silenced <= int(row(77631).TargetLimitCount), "77631 on at most 3: %d" % silenced)
	# The tiers of 각성(발라카스) share one BuffGroup: only the learned best runs.
	for tier: Array in [[["각성(발라카스)"], 5911], [["각성(발라카스)", "아우라키아"], 10151]]:
		use("투사", tier[0], "체인소드")
		var own: Array = t.catalog._owned_part(t.record("각성(발라카스)").source_approx523).invokes
		t.check(own.size() == 1 and int(own[0].option_id) == tier[1], "%s: InvokeOption %s" % [tier[0], own.map(func(invoke: Dictionary) -> int: return int(invoke.option_id))])
		if tier[1] == 10151: t.check(own[0].spell.status == "poison" and int(own[0].spell.next.spell_id) == 87908, "its burn 65051 and 87908 after it")
	use("사신", ["파이널 데스"], "사이드")
	var final: Dictionary = t.resolved("파이널 데스")
	t.check(int(final.mp) == int(row(62804).MPCost) and near(final.cooldown, 25.0) and near(final.reference_execute_below, 0.25), "파이널 데스 casts 62804: %s MP %s s %s" % [final.mp, final.cooldown, final.get("reference_execute_below")])
	use("사신", ["사이드 그랩", "사이드 그랩(레퀴엠)"], "사이드")
	t.check(near(replaced("사이드 그랩", 62694).status_chance, 0.7), "one 70 % hold")
