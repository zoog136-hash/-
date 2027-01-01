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
	self_costs()
	auto_reach()
	hand_stages()
	always_on()
	kept_casts()
	bosses()
	debuffs_end()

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
	# One stun roll per cast, the replacing one: 70 % of what hits, and the 3 % of
	# the passive 55334 (BuffClass 63674 HitSpecialResistance).
	var hits: float = t.skills.hit_chance(t.resolved("쇼크 스턴"), far)
	far.stun_resistance = 0
	t.check(near(t.skills.stat("stunAccuracy"), 3.0), "55334: stun hit +3 %")
	t.success_rate("쇼크 스턴(베테랑)", hits * 0.73, 400, func() -> bool:
		far.stun_remaining = 0.0
		t.skills.status.clear()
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
	stage_statuses()
	phantom_blade()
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
	# 60 casts, and on until both were seen: with the learned 스턴 적중 in the
	# chance a failure of 55434 is rarer.
	for i: int in 600:
		if i >= 60 and seen.has("struck") and seen.has(spell(from, "FailChangeSpellClassID")): break
		var target = t.spawn(Vector2(40, 0))
		t.skills.stages.clear()
		# arrange() leaves more MP than the maximum, which any refresh takes back.
		t.world.mp = t.world._effective_max_mp()
		t.check(t.cast(name, target), "%s is cast" % name)
		var stunned: bool = target.is_stunned()
		var stage: Dictionary = t.skills.stage_skill(t.record(name))
		if not stage.is_empty():
			var to: int = int(stage.stage_spell523)
			if stunned or to == spell(from, "FailChangeSpellClassID"): seen[to] = true
			t.check(to == spell(from, "SuccessChangeSpellClassID" if stunned else "FailChangeSpellClassID"), "%d after %s" % [to, "a stun" if stunned else "a failure"])
			if to == spell(from, "SuccessChangeSpellClassID") and not seen.has("struck"):
				t.world.skill_global_cooldown = 0
				var hp: int = target.hp
				t.check(int(stage.power) == spell(to, "SpellDamageBase") and int(stage.mp) == int(row(to).MPCost), "%d own damage and cost" % to)
				t.check(t.cast(name, target, true) and t.skills.stage_skill(t.record(name)).is_empty(), "%d is used once" % to)
				if target.hp < hp: seen["struck"] = true # it rolls to hit like any strike
		target.free()
	t.check(seen.has("struck"), "the success follow-up strikes")
	t.check(seen.has(spell(from, "SuccessChangeSpellClassID")) and seen.has(spell(from, "FailChangeSpellClassID")), "both follow-ups open: %s" % [seen.keys()])
	t.pass_time(3.2)
	t.check(t.skills.stages.is_empty(), "and close after their own delay")

## A stage carries its own spell's status or none: the success strikes of 쇼크
## 스턴 (55264, 55644, 55664) have no BuffClass, chance or time row, so the stun
## of the spell before them does not come along. The failures stun by their own.
func stage_statuses() -> void:
	var tiers: Array = ["쇼크 스턴", "그랜드 마스터: 스턴"]
	for entry: Array in [["", 55444], ["쇼크 스턴(베테랑)", 55424], ["쇼크 스턴(마스터)", 55434]]:
		if not entry[0].is_empty(): tiers.append(entry[0])
		use("기사", tiers, "양손검")
		var skill: Dictionary = replaced("쇼크 스턴", entry[1])
		var to: Dictionary = {}
		for way: String in ["Success", "Fail"]:
			t.skills.stages.clear()
			t.skills._open_stage(skill, spell(entry[1], way + "ChangeSpellClassID"), [])
			to[way] = t.skills.stages["%s" % t.record("쇼크 스턴").id].skill
		status_row(to.Fail, int(to.Fail.stage_spell523))
		t.check(to.Success.mode == "attack" and not to.Success.has("status") and not to.Success.has("status_chance") and not to.Success.has("source_debuff"), "%d has no status: %s" % [to.Success.stage_spell523, to.Success.get("status", "")])
		var target = t.spawn(Vector2(40, 0))
		var struck: int = 0
		var stunned: int = 0
		for i: int in 60:
			target.hp = target.max_hp
			t.skills.impact(to.Success, target)
			struck += int(target.hp < target.max_hp)
			stunned += int(target.is_stunned())
		t.check(struck > 40 and stunned == 0, "%d strikes %d of 60 and stuns %d" % [to.Success.stage_spell523, struck, stunned])
	t.skills.stages.clear()

## A result stage with SpellClass.IsAuto false is left to the hand: AUTO waits
## for the skill itself and casts that, stage open or not. The others go on.
func hand_stages() -> void:
	for entry: Array in [["기사", ["쇼크 스턴", "그랜드 마스터: 스턴"], "양손검", false], ["기사", ["쇼크 스턴", "그랜드 마스터: 스턴"], "양손검", true], ["기사", ["블레이드 스턴", "그랜드 마스터: 스턴"], "양손검", false], ["사신", ["사이드 그랩", "사이드 그랩(레퀴엠)"], "사이드", true]]:
		use(entry[0], entry[1], entry[2])
		var name: String = entry[1][0]
		var own: Dictionary = t.record(name)
		var target = t.spawn(Vector2(40, 0))
		t.world.selected_monster = target
		t.world.skill_cooldowns.clear()
		t.world.skill_global_cooldown = 0
		var skill: Dictionary = t.resolved(name)
		var to: int = int(skill.stages523["success" if entry[3] else "fail"][0])
		var by_hand: bool = not bool(row(to).IsAuto)
		var open: Callable = func() -> void:
			t.skills.stages.clear()
			for i: int in 60:
				if t.skills.stages.is_empty(): t.skills._open_change(skill, entry[3])
			t.skills.stages[str(own.id)].warm = 0.0
		open.call()
		for item: String in t.skills.stage_skill(own).get("items", {}): t.world.inventory[item] = 100
		for item: String in skill.get("items", {}): t.world.inventory[item] = 100
		t.world.skill_cooldowns[name] = 5.0
		var bag: Dictionary = t.world.inventory.duplicate()
		var mp: int = t.world.mp
		var auto: bool = t.skills.auto_wants(own, target) and t.skills.cast(own, false)
		t.check(auto != by_hand and (auto or t.world.mp == mp and t.world.inventory == bag), "%d (IsAuto %s) by AUTO: %s" % [to, not by_hand, auto])
		if not by_hand: continue
		t.check(int(t.skills.stage_skill(own).get("stage_spell523", 0)) == to and t.skills.ready(own) and t.skills.cast(own, true), "%d is cast by hand" % to)
		t.check(mp - t.world.mp == t.world.STAT_EFFECTS523.skill_mp(t.world, {"mp":int(row(to).MPCost)}), "%d by hand costs its own MP: %d" % [to, mp - t.world.mp])
		# The skill itself is back while the stage is still open.
		t.settle()
		t.world.skill_cooldowns.clear()
		t.world.skill_global_cooldown = 0
		target.stun_remaining = 0.0
		target.hold_remaining = 0.0
		open.call()
		mp = t.world.mp
		t.check(t.skills.auto_wants(own, target) and t.skills.cast(own, false) and int(t.world.pending_attack.get("original_skill", {}).get("stage_spell523", 0)) == 0 and float(t.world.skill_cooldowns.get(name, 0)) > 0.0, "AUTO goes on with %s: %d MP" % [name, mp - t.world.mp])
	use("기사", ["데몰리션"], "양손검")
	t.skills._open_combo(t.resolved("데몰리션"))
	use("마검사", ["트리니티"], "룬소드")
	t.skills._open_combo(t.resolved("트리니티"))
	for stage: Dictionary in t.skills.stages.values(): t.check(not stage.by_hand, "a combo stage goes on by AUTO")
	t.check(t.skills.stages.size() > 0, "the combo opens")

## 팬텀 블레이드(베테랑) 55744 after a success: a buff on oneself, no target.
func phantom_blade() -> void:
	use("기사", ["팬텀 블레이드", "팬텀 블레이드(베테랑)", "그랜드 마스터: 스턴"], "양손검")
	replaced("팬텀 블레이드", 55734)
	var skill: Dictionary = t.resolved("팬텀 블레이드")
	t.skills._open_change(skill, true)
	var stage: Dictionary = t.skills.stage_skill(t.record("팬텀 블레이드"))
	t.check(int(stage.get("stage_spell523", 0)) == spell(55734, "SuccessChangeSpellClassID") and stage.get("mode") == "buff", "55744 opens: %s" % [stage.get("mode")])
	if stage.is_empty(): return
	var base: float = t.skills.stat("receivedReductionPct")
	t.world.skill_cooldowns["팬텀 블레이드"] = 5.0
	t.world.hp = 1000
	var mp: int = t.world.mp
	t.check(t.cast("팬텀 블레이드", null, true) and t.world.hp == 1000 - int(row(55744).HPCost) and mp - t.world.mp == t.world.STAT_EFFECTS523.skill_mp(t.world, {"mp":int(row(55744).MPCost)}), "pays HP %d, MP %d" % [1000 - t.world.hp, mp - t.world.mp])
	t.check(near(t.skills.stat("receivedReductionPct") - base, 15.0) and near(t.reuse("팬텀 블레이드"), 5.0) and t.skills.stage_skill(t.record("팬텀 블레이드")).is_empty(), "15 %% less damage once, the base reuse runs on: %s" % t.skills.stat("receivedReductionPct"))
	for i: int in spell(55744, "SpellBuffDuration") * 10 + 1: t.world._tick_skill_buffs(0.1)
	t.check(near(t.skills.stat("receivedReductionPct"), base), "gone after %d s" % spell(55744, "SpellBuffDuration"))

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
	# 토마호크: the count is on 115262, not on the joining row 114392.
	use("광전사", ["토마호크"], "도끼")
	var crowd: Array = []
	for i: int in 10: crowd.append(t.spawn(Vector2.from_angle(TAU * i / 10.0) * 45.0))
	for i: int in 5:
		var struck: Array = t.lost(crowd, func() -> void: t.check(t.cast("토마호크"), "토마호크 is cast")).filter(func(value: int) -> bool: return value > 0)
		t.check(struck.size() == spell(115262, "SampleTargetMaxCount"), "토마호크 strikes %d of ten: %s" % [spell(115262, "SampleTargetMaxCount"), struck])
		if i == 0: t.evidence["토마호크"] = struck
	golden_plate()
	golden_charge()
	use("광전사", ["가이아", "버닝 하트"], "도끼")
	replaced("가이아", 115122)
	t.check(bool(t.resolved("가이아").cast_while_disabled), "가이아 is usable while disabled")

## 골든 플레이트 held 0.5 s (ChargeBonus 192): four cells, five targets, the
## damage x1.5 and 15 points more of the stun resistance passed.
func golden_charge() -> void:
	const NAME := "골든 플레이트"
	use("광전사", [NAME], "도끼")
	var extras: RefCounted = t.skills.class_extras
	var id: String = str(t.record(NAME).id)
	var step: Dictionary = t.SOURCE.related("ChargeBonus", "ChargeID", spell(73102, "ChargeID"))[0]
	var effects: Dictionary = {}
	for row: Dictionary in t.SOURCE.related("ChargeEffectBonus", "ChargeBonusID", int(step.ID)):
		var bonus: Dictionary = t.SOURCE.row("Bonus", int(row.BonusID))
		if int(row.ChargeTriggerType) == 11: effects[str(t.SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name)] = int(bonus.Value)
	t.check(extras.charge_seconds(id) == float(step.Time) / 1000.0 and extras.charge_seconds(str(t.record("하울").id)) == 0.0, "held for %s s; another skill has no charge" % extras.charge_seconds(id))
	var press := func(held: float) -> void:
		extras.held_seconds = held
		t.world.mp = 5000 # MP 50 a cast
		t.check(t.cast(NAME), "골든 플레이트 is cast: %s" % t.world.hud.message_label.text)
	var crowd: Array = []
	for i: int in 8: crowd.append(t.spawn(Vector2.from_angle(TAU * i / 8.0) * 48.0))
	var struck: Array = []
	var dealt: Array = [0.0, 0.0]
	for charged: int in 2:
		for i: int in 60:
			t.skills.status.clear()
			for actor in crowd: actor.hp = actor.max_hp
			var lost: Array = t.lost(crowd, press.bind(0.5 if charged == 1 else 0.45)).filter(func(value: int) -> bool: return value > 0)
			if i == 0: struck.append(lost.size())
			for value: int in lost: dealt[charged] += value / float(lost.size()) / 60.0
	t.evidence["골든 플레이트: struck, damage without and with the charge"] = [struck, dealt]
	t.check(struck == [4, 4 + int(effects.SampleTargetMaxCount)], "four, and one more charged: %s" % [struck])
	t.check(absf(dealt[1] / dealt[0] - effects.DamageScale / 1000000.0) < 0.05, "the damage x1.5: %s" % [dealt])
	for actor in crowd: actor.free()
	var far = t.spawn(Vector2(float(effects.SpellTargetAreaRadius) * 48.0 - 12.0, 0))
	t.check(t.lost([far], press.bind(0.0)) == [0] and t.lost([far], press.bind(0.6))[0] > 0, "the fourth cell is reached with the charge only")
	var plain: Dictionary = t.resolved(NAME)
	var skill: Dictionary = plain.duplicate(true)
	extras._charge_plate(skill)
	t.check(is_equal_approx(float(skill.approx_child.next.resist_ignore) - float(plain.approx_child.next.resist_ignore), effects.IgnoreSpecialResistance / 10000.0) and not plain.approx_child.has("scale523"), "15 points of resistance passed, and the record is as it was")
	extras.held_seconds = 0.0
	t.check(not plain.has("charge_picture523") and int(skill.charge_picture523.Value) == int(effects.SpellEffectSpriteID), "the charge's own picture %d is asked for first" % int(effects.SpellEffectSpriteID))
	# Trigger 1: the resistances of whoever holds it charged, 3 s at most.
	var world = t.world
	var before: Array = [world._stun_resistance_stat(), world._fear_resistance_stat()]
	extras.hold_charge(str(t.record("하울").id))
	t.check([world._stun_resistance_stat(), world._fear_resistance_stat()] == before, "another skill gives no resistance")
	extras.hold_charge(id)
	t.check(t.reuse(NAME) > 0.0 and [world._stun_resistance_stat(), world._fear_resistance_stat()] == before, "none during the reuse")
	world.skill_cooldowns.clear()
	world.mp = 5000
	t.check([world._stun_resistance_stat() - before[0], world._fear_resistance_stat() - before[1]] == [10, 10], "stun and fear resistance +10 while it is held charged")
	extras._guard_ends -= int(step.FinalStepMaxStepTime)
	t.check([world._stun_resistance_stat(), world._fear_resistance_stat()] == before and extras.guard.is_empty(), "for %d ms at most" % int(step.FinalStepMaxStepTime))
	extras.hold_charge(id)
	extras.hold_charge("")
	t.check([world._stun_resistance_stat(), world._fear_resistance_stat()] == before, "and not once it is let go")

## 골든 플레이트 73112: one buff for each learned 타이탄. Each stands in for the
## passive of its own BuffGroup (71722 / 61451 in 1543), so nothing is doubled.
func golden_plate() -> void:
	var titans: Array = ["골든 플레이트", "타이탄 : 락", "타이탄 : 블릿", "타이탄 : 매직"]
	for learned: Array in [titans, titans + ["타이탄(라이징)"]]:
		use("광전사", learned, "도끼")
		var rising: bool = learned.size() > titans.size()
		var expected: Dictionary = {"dg":t.original("BuffBonus", link(71702, "MeleeEvasion")), "er":t.original("BuffBonus", link(71712, "RangeEvasion")), "mr":t.original("BuffBonus", link(71722, "MagicResist"))}
		if rising: expected["receivedMeleeReductionPct"] = t.original("BuffBonus", link(71802, "MeleeDamageReductionPercent")) / 10000.0
		var before: Dictionary = totals(expected)
		t.check(before == expected, "the passives alone, one of each BuffGroup: %s" % [before])
		var target = t.spawn(Vector2(40, 0))
		for press: int in 2:
			t.check(t.cast("골든 플레이트", target), "골든 플레이트 is cast")
			var held: Array = golden_buffs().map(func(key: String) -> int: return int(t.world.active_skill_buffs[key].source_buff_class_id))
			held.sort()
			t.check(held == ([71752, 71762, 71772, 71802] if rising else [71702, 71712, 71722]), "one buff of each BuffGroup, the highest priority: %s" % [held])
			t.check(totals(expected) == expected, "each once: %s, passives alone %s" % [totals(expected), before])
		for i: int in 65: t.world._tick_skill_buffs(0.1)
		t.check(golden_buffs().size() == held_count(rising), "still on at 6.5 s: %s" % [golden_buffs()])
		for i: int in 6: t.world._tick_skill_buffs(0.1)
		t.check(golden_buffs().is_empty() and totals(expected) == before, "all gone after %d s: %s" % [spell(73732, "SpellBuffDuration"), totals(expected)])
	# The part a buff adds beyond its passive is counted.
	use("광전사", ["골든 플레이트"], "도끼")
	t.skills.approx_cast_child(str(t.record("골든 플레이트").id), {"effect":"self_buff", "buff_id":71722, "buff_group":[1543, 10], "duration":7.0, "stats":{"mr":20.0}}, null)
	t.check(near(t.skills.stat("mr"), 20.0), "without the passive the whole buff counts: %s" % t.skills.stat("mr"))

func held_count(rising: bool) -> int: return 4 if rising else 3
func golden_buffs() -> Array: return t.world.active_skill_buffs.keys().filter(func(key: String) -> bool: return key.begins_with("골든 플레이트 (발동"))
func totals(keys: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key: String in keys: result[key] = t.skills.stat(key)
	return result
func link(buff: int, name: String) -> int:
	for entry: Dictionary in t.catalog.source523.SOURCE_BUFFS.describe(buff).bonuses:
		if entry.type.Name == name: return int(entry.link.ID)
	return 0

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

	# 엘리멘탈 큐어 with the master casts 121572: its 121562 releases stun, hold
	# and fear groups. 2512 has one raid poison among fears: no poison cure.
	use("요정", ["엘리멘탈 큐어", "엘리멘탈 마스터"], "활")
	var released: Array = replaced("엘리멘탈 큐어", 121572).statuses
	t.check(["stun", "hold", "fear"].all(func(kind: String) -> bool: return released.has(kind)) and not released.has("poison"), "121562 releases %s" % [released])
	var player = t.world.player
	player.stun_remaining = 5.0
	player.apply_poison(30.0, 1)
	t.check(t.cast("엘리멘탈 큐어") and not player.is_stunned() and player.is_poisoned(), "a stun ends, a poison stays")
	player.stun_remaining = 0.0
	player.clear_poison()
	t.check(t.catalog.source523.group_statuses([4, 17, 1342, 1862, 2512]) == ["stun", "hold", "fear"], "what the release groups stand for")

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
	t.skills._open_change(t.resolved("플래시"), true)
	# 107783 opens the second dash (flash_sonic_leap_main_test), never the first again.
	t.check(int(t.skills.stages.values()[0].skill.stage_spell523) == 107793, "the condition node 107783 never repeats the first stage")
	t.skills.stages.clear()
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
	var conversion = t.world.spell_group_conversion
	conversion.restore({"schema":1, "source_snapshot":"patch523", "classes":{"투사":{"group":int(conversion.members[conversion._resolve_source_id(t.record("각성(발라카스)"), true)].SpellGroupID), "count":0}}})
	for tier: Array in [[["각성(발라카스)"], 5911], [["각성(발라카스)", "아우라키아"], 10151]]:
		use("투사", tier[0], "체인소드")
		var own: Array = t.catalog.approx_invoke_list().filter(func(invoke: Dictionary) -> bool: return str(invoke.skill_id) == str(t.record("각성(발라카스)").id))
		t.check(own.size() == 1 and int(own[0].option_id) == tier[1], "%s: InvokeOption %s" % [tier[0], own.map(func(invoke: Dictionary) -> int: return int(invoke.option_id))])
		if tier[1] == 10151: t.check(own[0].spell.status == "poison" and int(own[0].spell.next.spell_id) == 87908, "its burn 65051 and 87908 after it")
	use("사신", ["파이널 데스"], "사이드")
	var final: Dictionary = t.resolved("파이널 데스")
	t.check(int(final.mp) == int(row(62804).MPCost) and near(final.cooldown, 25.0) and near(final.reference_execute_below, 0.25), "파이널 데스 casts 62804: %s MP %s s %s" % [final.mp, final.cooldown, final.get("reference_execute_below")])
	use("사신", ["사이드 그랩", "사이드 그랩(레퀴엠)"], "사이드")
	t.check(near(replaced("사이드 그랩", 62694).status_chance, 0.7), "one 70 % hold")

## AUTO reaches as far as the learned or armed form does, not the base record,
## and no farther. Distances in map cells sideways, like the weapon's.
func auto_reach() -> void:
	for entry: Array in [["요정", ["플레임 소드"], "활", 10], ["요정", ["플레임 소드"], "단검", 6], ["요정", ["엘리멘탈 스턴"], "활", 10], ["다크엘프", ["아머 브레이크", "아머 브레이크 (데스티니)"], "이도류", 5], ["다크엘프", ["아머 브레이크"], "이도류", 3]]:
		var got: Array = []
		for cells: int in [entry[3], entry[3] + 1]:
			use(entry[0], entry[1], entry[2])
			t.world.skill_cooldowns.clear()
			t.world.skill_global_cooldown = 0
			for item: String in t.resolved(entry[1][0]).get("items", {}): t.world.inventory[item] = 1000
			t.world.inventory["화살"] = 1000
			var group: int = int(row(int(t.resolved(entry[1][0]).source523.spell_id)).SpellGroupID)
			if entry[0] == "요정" and t.world.spell_group_conversion.settings.any(func(line: Dictionary) -> bool: return int(line.SpellGroupID) == group): t.world.spell_group_conversion.restore({"schema":1, "source_snapshot":"patch523", "classes":{"요정":{"group":group, "count":0}}})
			var here: Vector2i = t.world._world_to_cell(t.ground)
			t.world.selected_monster = t.spawn(t.world._cell_to_world(here + Vector2i(1, -1) * cells) - t.ground)
			var id: String = str(t.record(entry[1][0]).id)
			var kept: Variant = t.world.quickslots[0]
			t.world.quickslots[0] = {"kind":"skill", "id":id, "skill_id":id, "auto":true}
			got.append(t.world._run_auto_combat_quickslots())
			t.world.quickslots[0] = kept
		t.check(not t.world.spell_group_conversion.save_blocked, "the test's 속성 계열 can be saved")
		t.check(got == [true, false], "AUTO %s, %s: within %s cells %s (%s)" % [entry[1][-1], entry[2], entry[3], got, t.world.hud.message_label.text])

## 이뮨 투 함 and what stands in for it, on oneself: MP, HP and material of the
## SpellCost row of TargetKind 1, and the same leaves the bag.
func self_costs() -> void:
	var seen: Array = []
	for upgrades: Array in [[], ["이뮨 투 함(에이션트)"], ["매직 마스터", "매직 마스터(에이션트)"], ["매직 마스터", "매직 마스터(에이션트)", "이뮨 투 함(에이션트)"]]:
		use("마법사", ["이뮨 투 함"] + upgrades, "지팡이")
		var skill: Dictionary = t.resolved("이뮨 투 함")
		var id: int = int(skill.get("approx_transform", {}).get("to_spell", 333))
		seen.append(id)
		var rows: Array = t.SOURCE.related("SpellCost", "SpellClassID", id).filter(func(cost: Dictionary) -> bool: return int(cost.TargetKindID) == 1)
		t.check(rows.size() == 1, "%d has one row for oneself" % id)
		var items: Dictionary = {}
		for n: int in [1, 2, 3]:
			if int(rows[0]["SpellMaterialItemAmount%d" % n]) > 0: items[str(t.catalog.source523.bindings.material_inventory_keys[str(int(rows[0]["SpellMaterialTypeID%d" % n]))].inventory_key)] = int(rows[0]["SpellMaterialItemAmount%d" % n])
		t.check(int(skill.mp) == int(rows[0].MPCost) and int(skill.hp) == int(rows[0].HPCost) and skill.items == items, "%d costs MP %s, %s: %s MP, %s" % [id, rows[0].MPCost, items, skill.mp, skill.items])
		t.world.inventory.erase("명예 코인")
		t.world.inventory["마력의 돌"] = 50
		var mp: int = t.world.mp
		t.check(t.skills.cast(t.record("이뮨 투 함"), true) and int(t.world.inventory["마력의 돌"]) == 50 - int(items.get("마력의 돌", 0)) and mp - t.world.mp == t.world.STAT_EFFECTS523.skill_mp(t.world, {"mp":int(rows[0].MPCost)}), "%d is cast without coins: %s left, %d MP" % [id, t.world.inventory["마력의 돌"], mp - t.world.mp])
	t.check(seen == [333, 77541, 101591, 77551], "every form of the skill: %s" % [seen])

## A stat that is on while learned (ActiveSpellPassiveSpellClassID) counts
## once: the cast adds nothing to it.
func always_on() -> void:
	for entry: Array in [["신성검사", "세인트 이뮨", "한손검", "holdResistance", link(93644, "SpecialResistance"), 0.0001], ["광전사", "헤라클레스", "도끼", "str", link(89372, "Strength"), 1.0]]:
		use(entry[0], [], entry[2])
		var before: float = t.skills.stat(entry[3])
		var value: float = t.original("BuffBonus", entry[4]) * float(entry[5])
		use(entry[0], [entry[1]], entry[2])
		t.check(value > 0.0 and near(t.skills.stat(entry[3]) - before, value), "%s while learned: %s of %s" % [entry[1], t.skills.stat(entry[3]) - before, value])
		# 헤라클레스 is a switch: ON, without a buff of its own.
		var switched: bool = str(t.resolved(entry[1]).get("mode", "")) == "toggle_proc"
		t.check(t.cast(entry[1]) and t.world.active_skill_buffs.has(entry[1]) != switched and bool(t.skills.toggles.get(str(t.record(entry[1]).id), false)) == switched and near(t.skills.stat(entry[3]) - before, value), "and the same during its buff or while ON: %s" % [t.skills.stat(entry[3]) - before])
	# No cast of any class repeats a stat of its always-on part.
	for item: Dictionary in t.catalog.records:
		for part: Dictionary in (item.get("source_active_passive523", {}) if str(item.get("activation", "")) == "active" else {}).get("rows", []):
			if int(part.level) == 0 and part.weapons.is_empty() and not part.has("requires"): t.check(not item.get("stats", {}).has(part.stat), "%s keeps %s in its passive part only" % [item.name, part.stat])

## A level or a weapon change resolves the skills again without reading their
## original chains again, and what was kept is what the rows give.
func kept_casts() -> void:
	var source = t.catalog.source523
	for entry: Array in [["기사", "양손검"], ["신성검사", "한손검"], ["뇌신", "창"], ["마법사", "지팡이"]]:
		use(entry[0], [], entry[1])
		for item: Dictionary in t.catalog.records:
			if str(item.get("class", "")) == entry[0]: t.catalog.learned[str(item.id)] = 1
		t.catalog.revision += 1
		var ids: Array = t.catalog.learned.keys()
		var first: Array = ids.map(func(id: String) -> Dictionary: return t.catalog.resolve(t.catalog.by_id[id]))
		var kept: Dictionary = source._cast_memo.duplicate()
		t.world.level = 85
		for id: String in ids: t.catalog.resolve(t.catalog.by_id[id])
		t.world.level = 90
		var again: Array = ids.map(func(id: String) -> Dictionary: return t.catalog.resolve(t.catalog.by_id[id]))
		t.check(not kept.is_empty() and source._cast_memo.size() == kept.size() and kept.keys().all(func(key: String) -> bool: return is_same(kept[key], source._cast_memo[key])), "%s: %d kept casts serve a new level" % [entry[0], kept.size()])
		t.check(first == again, "%s: and give the same skills" % entry[0])
		source._cast_memo.clear()
		t.catalog.revision += 1
		t.check(first == ids.map(func(id: String) -> Dictionary: return t.catalog.resolve(t.catalog.by_id[id])), "%s: as the rows do when read again" % entry[0])
		var swap: Dictionary = t.catalog.spell_swaps()
		for from: int in swap:
			var chain: Dictionary = source.follow_chain(from, source.ACTIVE_CHAIN_DEPTH, swap)
			chain["spoiled"] = true
			if chain.has("next"): chain.next["spoiled"] = true
			t.check(source.follow_chain(from, source.ACTIVE_CHAIN_DEPTH, swap) == source.approx_child_spell(from, source.ACTIVE_CHAIN_DEPTH, swap) and source.follow_chain(from, source.ACTIVE_CHAIN_DEPTH, {}) == source.approx_child_spell(from, source.ACTIVE_CHAIN_DEPTH), "%d is kept apart with and without its replacements" % from)
			var described: Array = source.SOURCE_SPELLS.describe(int(swap[from])).bonuses.map(func(entry: Dictionary) -> Dictionary: return {"link":entry.link, "bonus":entry.bonus, "type":entry.type, "unit":entry.unit})
			t.check(not described.is_empty() and source.spell_rows(int(swap[from])) == described, "%d: the short reader gives the described rows" % int(swap[from]))

## Time for skills and for the target's own timers.
func elapse(target, seconds: float) -> void:
	for i: int in int(ceilf(seconds * 10.0)):
		t.skills.tick(0.1)
		target._tick_stun(0.1); target._tick_silence(0.1); target._tick_hold(0.1); target._tick_fear(0.1); target._tick_slow(0.1)
		target._tick_poison(0.1); target._tick_bleed(0.1)
		for key: String in t.world.skill_cooldowns.keys():
			t.world.skill_cooldowns[key] = float(t.world.skill_cooldowns[key]) - 0.1
			if t.world.skill_cooldowns[key] <= 0.0: t.world.skill_cooldowns.erase(key)

## 쇼크 스턴 with every tier and its follow-ups, pressed as often as it can be:
## a boss keeps its factors and an immune one is never stunned.
func bosses() -> void:
	use("기사", ["쇼크 스턴", "쇼크 스턴(베테랑)", "쇼크 스턴(마스터)", "그랜드 마스터: 스턴"], "양손검")
	for kind: String in ["일반", "보스", "면역 보스"]:
		var target = t.spawn(Vector2(40, 0))
		target.is_boss = kind != "일반"
		if kind == "면역 보스": target.status_immunities = ["stun"]
		var stunned: int = 0
		var casts: int = 0
		var follow_ups: int = 0
		var longest: int = 0
		var run: int = 0
		t.world.skill_cooldowns.clear()
		t.skills.stages.clear()
		for i: int in 3000: # 300 s
			t.world.skill_global_cooldown = 0
			for item: Variant in t.skills.stage_skill(t.record("쇼크 스턴")).get("items", {}): t.world.inventory[str(item)] = 100
			if t.skills.ready(t.record("쇼크 스턴")):
				t.world.mp = 5000
				var stage: bool = not t.skills.stage_skill(t.record("쇼크 스턴")).is_empty()
				t.world.selected_monster = target
				t.world.pending_attack.clear()
				t.world.player.cancel_attack()
				if t.skills.cast(t.record("쇼크 스턴"), true):
					t.settle(0.3)
					casts += 1
					if stage: follow_ups += 1
			run = run + 1 if target.is_stunned() else 0
			stunned += 1 if target.is_stunned() else 0
			longest = maxi(longest, run)
			target.hp = target.max_hp
			elapse(target, 0.1)
		t.evidence["쇼크 스턴 300초 " + kind] = {"casts":casts, "follow_ups":follow_ups, "stunned_s":stunned / 10.0, "longest_s":longest / 10.0}
		t.check(casts > 30 and follow_ups > 5, "%s: %d casts, %d follow-ups" % [kind, casts, follow_ups])
		if kind == "보스": t.check(stunned > 0 and stunned < 600, "a boss is stunned well under a fifth of the time: %.1f of 300 s" % (stunned / 10.0))
		if kind == "면역 보스": t.check(stunned == 0, "an immune boss never: %d" % stunned)
		elapse(target, 9.0)
		clean(target, "쇼크 스턴 " + kind)
		target.free()

func clean(target, label: String) -> void:
	var left: Dictionary = {}
	for key: String in ["stun", "silence", "hold", "fear", "slow", "poison", "bleed"]:
		if float(target.get(key + "_remaining")) > 0.0: left[key] = target.get(key + "_remaining")
	var entry: Dictionary = t.skills.status.debuffs.get(target.get_instance_id(), {})
	if not entry.is_empty(): left["values"] = entry.values
	t.check(left.is_empty() and is_equal_approx(target.move_speed, target.base_move_speed), "%s: everything ends: %s" % [label, left])

## Every status and numeric debuff of every class's replaced and follow-up
## chains, applied for certain and at its longest: all of it runs out.
func debuffs_end() -> void:
	var seen: Dictionary = {}
	for job: String in ["기사", "광전사", "요정", "군주", "마법사", "투사", "암흑기사", "총사", "다크엘프", "신성검사", "사신", "뇌신", "마검사"]:
		t.world.job_class = job
		t.catalog.learned.clear()
		for item: Dictionary in t.catalog.records:
			if str(item.get("class", "")) == job: t.catalog.learned[str(item.id)] = 1
		t.catalog.revision += 1
		var target = t.spawn(Vector2(40, 0))
		var longest: float = 0.0
		var landed: int = 0
		for item: Dictionary in t.catalog.records:
			if str(item.get("class", "")) != job: continue
			var skill: Dictionary = t.catalog.resolve(item)
			for part: String in ["approx_child", "approx_tail523", "source_next523"]:
				var node: Dictionary = skill.get(part, {})
				while not node.is_empty():
					if str(node.get("effect", "")) == "debuff":
						var sure: Dictionary = node.duplicate(true)
						sure.erase("next")
						sure.erase("on_expire")
						sure["hit_chance"] = 1.0
						sure["duration"] = [node.duration[1], node.duration[1]]
						longest = maxf(longest, float(node.duration[1]))
						for key: String in ["stun_resistance", "hold_resistance", "silence_resistance", "fear_resistance", "poison_resistance"]: target.set(key, 0)
						t.skills.approx_cast_child(str(item.id), sure, target)
						landed += 1
						seen[str(node.get("status", "")) if not str(node.get("status", "")).is_empty() else "수치"] = true
					node = node.get("next", {})
		if landed == 0: continue
		t.check(not t.skills.status.debuffs.get(target.get_instance_id(), {}).is_empty() or target.is_stunned() or target.is_held() or target.is_silenced(), "%s: %d debuffs are on" % [job, landed])
		elapse(target, longest + 0.5)
		clean(target, "%s, %d debuffs of up to %.0f s" % [job, landed, longest])
		target.free()
	t.evidence["풀림 확인"] = seen.keys()
	t.check(seen.has("stun") and seen.has("hold") and seen.has("silence") and seen.has("수치"), "every kind was seen: %s" % [seen.keys()])
