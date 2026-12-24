extends RefCounted
## Target debuffs and control statuses of every class on their original 523
## rows: what they are, how often they land, what they change on the target and
## how they end. The numbers are read from the rows named by ID.
const JOB := "기사"
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
var t

## A level-0 row value of a BuffClass ("BuffBonus") or SpellClass ("SpellBonus").
func row(table: String, id: int, name: String, target: int = 0) -> float:
	for link: Dictionary in SOURCE.related(table, "BuffClassID" if table == "BuffBonus" else "SpellClassID", id):
		if int(link.get("MinSpellLevel", 0)) != 0: continue
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		if int(bonus.get("BonusApplicationTargetID", 0)) == target and str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).get("Name", "")) == name: return float(bonus.Value)
	return NAN

func buff(id: int, name: String, target: int = 0) -> float: return row("BuffBonus", id, name, target)
func spell(id: int, name: String, target: int = 0) -> float: return row("SpellBonus", id, name, target)

func as_class(job: String, names: Array, weapon: String) -> void:
	t.current_job = job
	t.arrange(names, weapon)
	for school: String in ["water", "earth", "wind", "fire"] if job == "요정" else []:
		t.catalog.schools["요정"] = school
		if not t.catalog.school_locked(t.record(names[0])): break

func monster(offset: Vector2 = Vector2(30, 0)) -> TwilightMonster:
	var actor: TwilightMonster = t.spawn(offset)
	for kind: String in ["stun", "silence", "hold", "fear", "poison", "bleed"]: actor.set(kind + "_resistance", 0)
	return actor

func cast_full(name: String, target: TwilightMonster) -> void:
	t.world.hp = t.world._effective_max_hp()
	t.world.mp = 5000
	t.cast(name, target)

## Casts until `done` holds; false after `limit`.
func cast_until(name: String, target: TwilightMonster, done: Callable, limit: int = 80) -> bool:
	for i: int in limit:
		cast_full(name, target)
		if done.call(): return true
	return false

func modifier(target: TwilightMonster, key: String) -> float: return t.skills.status.modifier(target, key)

## HP a 10000 hit of this kind takes.
func hit(target: TwilightMonster, kind: String, ordinary: bool = true) -> int:
	return t.lost([target], func() -> void: t.world._deal_successful_player_hit(target, 10000, false, kind, true, not ordinary, {}, ordinary))[0]

func near(actual: float, expected: float, label: String, margin: float = 0.004) -> void:
	t.check(absf(actual - expected) <= absf(expected) * margin + 0.0001, "%s: %s, original %s" % [label, actual, expected])

func run(test) -> void:
	t = test
	taken_by_kind()
	chains_keep_every_debuff()
	base_level_rows()
	movement_and_sight()
	success_chances()
	resistances()
	sleep_and_one_magic_hit()
	kill_resets()
	fear_and_domination()
	drain_and_extension()
	punisher_on_the_target()
	run_out_and_healing()
	reductions_and_elements()
	kept_and_auto()

func taken_by_kind() -> void:
	as_class("기사", ["플링"], "한손검")
	var target := monster()
	var before: Array = [hit(target, "melee"), hit(target, "melee", false), hit(target, "ranged"), hit(target, "magic", false)]
	t.check(t.cast("플링", target), "fling is cast")
	var more: float = 1.0 + buff(75671, "AttackedMeleeDamageScale") / 1000000.0
	near(hit(target, "melee") / float(before[0]), more, "플링: normal melee hits take 75671's increase")
	near(hit(target, "melee", false) / float(before[1]), more, "플링: melee skills too")
	near(hit(target, "ranged") / float(before[2]), 1.0, "플링: ranged hits do not")
	near(hit(target, "magic", false) / float(before[3]), 1.0, "플링: magic does not")
	as_class("기사", ["블레이드 스턴"], "양손검")
	target = monster()
	before = [hit(target, "melee"), hit(target, "ranged")]
	t.check(cast_until("블레이드 스턴", target, func() -> bool: return target.stun_remaining > 0), "blade stun lands")
	var reduction: float = 1.0 - buff(55581, "DamageReductionPercent") / 1000000.0
	near(hit(target, "melee") / float(before[0]), (1.0 + buff(55581, "AttackedMeleeDamageScale") / 1000000.0) * reduction, "블레이드 스턴: 55581 increase and reduction decrease on melee")
	near(hit(target, "ranged") / float(before[1]), reduction, "블레이드 스턴: the reduction decrease on every kind")
	as_class("다크엘프", ["아머 브레이크"], "이도류")
	target = monster()
	before = [hit(target, "melee")]
	t.success_rate("아머 브레이크", spell(6223, "SpellHitProbabilityBase") / 1000000.0, 200, func() -> bool:
		t.skills.status.clear()
		cast_full("아머 브레이크", target)
		return modifier(target, "source_melee_taken_pct") > 0)
	t.check(cast_until("아머 브레이크", target, func() -> bool: return modifier(target, "source_melee_taken_pct") > 0), "armor break lands")
	near(hit(target, "melee") / float(before[0]), 1.0 + buff(21643, "AttackedMeleeDamageScaleForArmorBreak") / 1000000.0, "아머 브레이크: normal hits take 21643's increase")
	near(modifier(target, "source_melee_evasion"), buff(21643, "MeleeEvasion"), "아머 브레이크: evasion")
	t.pass_time(15.5)
	t.check(modifier(target, "source_melee_taken_pct") > 0, "아머 브레이크 still on after 15.5 s")
	t.pass_time(1.0)
	t.check(modifier(target, "source_melee_taken_pct") == 0, "아머 브레이크 gone after 16 s")

func chains_keep_every_debuff() -> void:
	as_class("요정", ["스트라이커 게일", "폴루트 워터", "어스 그랩", "플레임 소드"], "활")
	var target := monster()
	var before: Array = [hit(target, "melee"), hit(target, "ranged"), hit(target, "magic", false)]
	t.check(cast_until("스트라이커 게일", target, func() -> bool: return modifier(target, "source_ranged_evasion") != 0), "striker gale lands")
	near(modifier(target, "source_ranged_evasion"), buff(35, "RangeEvasion"), "스트라이커 게일 35 stays beside its chain")
	near(modifier(target, "source_hp_heal_decrease_raw"), buff(249, "HPHealDecreasePercent"), "폴루트 워터 249 is on too")
	for kind: String in ["melee", "ranged", "magic"]:
		var name: String = {"melee":"AttackedMeleeDamageScale", "ranged":"AttackedRangeDamageScale", "magic":"AttackedMagicDamageScale"}[kind]
		near(hit(target, kind, kind != "magic") / float(before[["melee", "ranged", "magic"].find(kind)]), 1.0 + buff(59622, name) / 1000000.0, "플레임 소드 59622 %s" % name)
	near(target.source_523_speed_factor(), 1.0 - buff(249, "MoveSpeedDecrease") / 1000000.0, "249 slows the monster")
	t.pass_time(16.5)
	near(target.source_523_speed_factor(), 1.0, "and its speed comes back")
	# One BuffGroup, two spells: the later one replaces the earlier.
	as_class("기사", ["쇼크 스턴", "블레이드 스턴"], "양손검")
	target = monster()
	t.check(cast_until("블레이드 스턴", target, func() -> bool: return target.stun_remaining > 0), "blade stun lands again")
	t.check(cast_until("쇼크 스턴", target, func() -> bool: return modifier(target, "source_reduction_pct") == 0), "쇼크 스턴 82011 replaces 55581 of the same BuffGroup 4")

func base_level_rows() -> void:
	as_class("요정", ["트리플 애로우", "트리플 애로우(스피릿)"], "활")
	var spec: Dictionary = t.record("트리플 애로우(스피릿)").source_approx523
	near(float(spec.invokes[0].spell.modifiers.source_attack_speed_pct), buff(73331, "AttackSpeedBonus") / 10000.0, "트리플 애로우(스피릿): the base row alone")

func movement_and_sight() -> void:
	as_class("다크엘프", ["쉐도우 블라인드"], "이도류")
	var target := monster()
	t.check(cast_until("쉐도우 블라인드", target, func() -> bool: return target.source_option_cannot_see()), "쉐도우 블라인드 takes the sight (CannotSee)")
	near(target.source_523_speed_factor(), 1.0 - buff(41621, "MoveSpeedDecrease") / 1000000.0, "쉐도우 블라인드 slows")
	t.check(modifier(target, "source_melee_hit") == 0, "no hit decrease without a card step")
	t.pass_time(6.5)
	t.check(not target.source_option_cannot_see() and target.source_523_speed_factor() == 1.0, "both end after 4-6 s")
	as_class("마법사", ["슬로우"], "지팡이")
	target = monster()
	var speed: float = target.move_speed
	t.check(cast_until("슬로우", target, func() -> bool: return target.slow_remaining > 0), "slow lands")
	near(target.move_speed / speed, 1.0 - buff(60842, "MoveSpeedDecrease") / 1000000.0, "슬로우 60842 movement")
	near(modifier(target, "source_attack_speed_pct"), buff(60842, "AttackSpeedBonus") / 10000.0, "슬로우 60842 attack speed")
	t.check(target.slow_remaining >= 5.0 and target.slow_remaining <= 7.0, "슬로우 5-7 s")

func success_chances() -> void:
	for entry: Array in [["광전사", "파워 그립", 48611], ["기사", "쇼크 스턴", 82], ["뇌신", "썬더 스턴", 69571], ["신성검사", "세인트 스턴", 41521],
			["암흑기사", "다크 스턴", 34842], ["마검사", "룬 스턴", 95102], ["마법사", "사일런스", 71], ["마법사", "슬로우", 47432], ["마법사", "블랙 핸드", 345],
			["사신", "데스 핸드", 63534], ["암흑기사", "다크 핸드", 65638], ["군주", "엑스칼리버", 6631], ["다크엘프", "쉐도우 스턴", 43312],
			["마검사", "댄싱 블레이드", 95192], ["마법사", "셰이프 체인지", 47422], ["사신", "데스 브레이커", 62674]]:
		as_class(entry[0], [entry[1]], "한손검")
		near(float(t.resolved(entry[1]).status_chance), spell(entry[2], "SpellHitProbabilityBase") / 1000000.0, "%s base chance" % entry[1])
	as_class("기사", ["쇼크 스턴"], "양손검")
	var target := monster()
	var shock: Dictionary = t.resolved("쇼크 스턴")
	t.success_rate("쇼크 스턴", spell(82, "SpellHitProbabilityBase") / 1000000.0, 600, func() -> bool: return t.skills.status.apply(shock, target, t.world))
	for entry: Array in [["위크니스", 372, "source_melee_damage"], ["디지즈", 331, "ac"]]:
		as_class("마법사", [entry[0]], "지팡이")
		target = monster()
		t.success_rate(entry[0], spell(entry[1], "SpellHitProbabilityBase") / 1000000.0, 400, func() -> bool:
			t.skills.status.clear()
			cast_full(entry[0], target)
			return modifier(target, entry[2]) != 0)
	as_class("마법사", ["셰이프 체인지"], "지팡이")
	target = monster()
	t.check(cast_until("셰이프 체인지", target, func() -> bool: return target.poison_remaining > 0), "셰이프 체인지 lands")
	t.check(target.poison_tick_damage == int(buff(60872, "PoisonDamageDiceNumber")) and target.bleed_remaining == 0 and modifier(target, "source_melee_damage") == 0, "its 150 poison, no made-up debuff")

func resistances() -> void:
	as_class("기사", ["쇼크 스턴", "그랜드 마스터: 스턴"], "양손검")
	var target := monster()
	var shock: Dictionary = t.resolved("쇼크 스턴")
	near(t.skills.status.chance(shock, target, t.world), float(shock.status_chance) + buff(63604, "HitSpecialResistance", 6) / 1000000.0, "그랜드 마스터: 스턴 63604 raises the real stun chance")
	as_class("군주", ["엑스칼리버"], "한손검")
	target = monster()
	target.stun_resistance = 20
	var excalibur: Dictionary = t.resolved("엑스칼리버")
	near(t.skills.status.chance(excalibur, target, t.world), float(excalibur.status_chance) * (1.0 - (20.0 - spell(6631, "IgnoreSpecialResistance", 6) / 10000.0) / 100.0), "엑스칼리버 ignores 3 of the stun resistance")
	near(float(excalibur.debuff.source_ranged_evasion), buff(41601, "RangeEvasion"), "엑스칼리버 41601 evasion")
	# SpellHitProbabilityMin holds against a high resistance.
	as_class("다크엘프", ["쉐도우 스턴"], "이도류")
	target = monster()
	target.stun_resistance = 99
	near(t.skills.status.chance(t.resolved("쉐도우 스턴"), target, t.world), spell(43312, "SpellHitProbabilityMin") / 1000000.0, "쉐도우 스턴 minimum")
	target.is_boss = true
	near(t.skills.status.chance(t.resolved("쉐도우 스턴"), target, t.world), spell(43312, "SpellHitProbabilityMin") / 1000000.0 * float(t.skills.status.rules.get("boss_chance_factor", .35)), "the boss factor stays")
	as_class("기사", ["팬텀 블레이드"], "양손검")
	target = monster()
	t.check(cast_until("팬텀 블레이드", target, func() -> bool: return target.stun_remaining > 0), "팬텀 블레이드 63584 (Stunned) stuns")

func sleep_and_one_magic_hit() -> void:
	as_class("다크엘프", ["쉐도우 슬립"], "이도류")
	var target := monster()
	t.check(cast_until("쉐도우 슬립", target, func() -> bool: return target.is_stunned()), "쉐도우 슬립 lands")
	target.take_damage(1, false, "poison")
	t.check(target.is_stunned(), "poison does not wake it")
	target.apply_hold(5.0)
	hit(target, "melee")
	t.check(not target.is_stunned() and target.is_held(), "a hit wakes it and leaves the other control")
	target.apply_stun(3.0)
	hit(target, "melee")
	t.check(target.is_stunned(), "a real stun is not broken by a hit")
	as_class("요정", ["이레이즈 매직"], "활")
	target = monster()
	t.check(cast_until("이레이즈 매직", target, func() -> bool: return modifier(target, "mr") != 0), "이레이즈 매직 lands")
	near(modifier(target, "mr"), buff(31, "MagicResist"), "이레이즈 매직 31")
	hit(target, "melee")
	t.check(modifier(target, "mr") != 0, "a melee hit keeps it")
	hit(target, "magic", false)
	t.check(modifier(target, "mr") == 0, "one magic hit ends it")

func kill_resets() -> void:
	for entry: Array in [["기사", "플링", "한손검", 4.0], ["군주", "프라임 소드", "한손검", 2.0], ["신성검사", "저지먼트", "한손검", 1.0],
			["사신", "데스 레이븐", "사이드", 4.0], ["다크엘프", "쉐도우 스텝", "이도류", 2.0], ["투사", "하트 시커", "체인소드", 1.0], ["요정", "버닝 웨폰", "한손검", 1.0]]:
		var name: String = entry[1]
		as_class(entry[0], [name], entry[2])
		var held: Array = [monster(), monster(Vector2(0, 30)), monster(Vector2(-30, 0))]
		for actor: TwilightMonster in held: # each marked by its own cast
			for i: int in 20:
				cast_full(name, actor)
				if t.skills.status.debuffs.get(actor.get_instance_id(), {}).get("sources", {}).values().any(func(source: Dictionary) -> bool: return source.has("on_kill")): break
		if not t.check(t.reuse(name) > 0.0, "%s starts its reuse" % name): continue
		held[0].take_damage(held[0].hp, false, "melee")
		t.skills.status.tick(0.01)
		t.check(t.reuse(name) == 0.0, "%s: the reuse ends when a hit target dies (%s left)" % [name, t.reuse(name)])
		t.world.skill_cooldowns[name] = 9.0
		held[1].take_damage(held[1].hp, false, "poison")
		t.skills.status.tick(0.01)
		t.check(t.reuse(name) == 9.0, "%s: not again within %s s" % [name, entry[3]])
		t.world.skill_cooldowns = {name:9.0}
		var other := monster(Vector2(0, -48))
		other.take_damage(other.hp, false, "melee")
		t.skills.status.tick(0.01)
		t.check(t.reuse(name) == 9.0, "%s: the death of an unmarked monster changes nothing" % name)
		held[2].take_damage(held[2].hp, false, "poison")
		t.skills.status.tick(0.01)
		t.check(t.reuse(name) == 0.0, "%s: any cause of death counts" % name)
	as_class("군주", ["프라임 소드"], "한손검")
	var weak := monster()
	weak.hp = 1
	t.cast("프라임 소드", weak)
	t.check(weak.dead and t.reuse("프라임 소드") == 0.0, "a target the hit itself kills resets it too")

func fear_and_domination() -> void:
	as_class("군주", ["카이저"], "한손검")
	var target := monster()
	var beside := monster(Vector2(96, 0))
	target.attack_power = 77
	t.check(cast_until("카이저", target, func() -> bool: return target.is_feared()), "카이저 fears (SpellDebuffCastFear)")
	t.check(not target.is_held(), "and does not hold")
	t.skills.dominated = t.skills.dominated.filter(func(entry: Dictionary) -> bool: return entry.target.get_ref() == target)
	var bitten: Array = t.lost([beside], func() -> void: t.skills._tick_dominated(1.0))
	t.check(bitten[0] == 77, "the dominated monster strikes its own side: %s" % [bitten])
	as_class("사신", ["데스 핸드"], "사이드")
	target = monster()
	t.check(cast_until("데스 핸드", target, func() -> bool: return target.is_feared()), "데스 핸드 lands")
	near(target._fear_velocity().length() / target.move_speed, 1.0 - buff(66284, "MoveSpeedDecrease") / 1000000.0, "데스 핸드 66284: half speed in fear, once")
	near(modifier(target, "source_melee_taken_pct"), buff(66284, "AttackedMeleeDamageScale") / 10000.0, "데스 핸드 melee increase")
	t.check(target.fear_remaining >= 2.0 and target.fear_remaining <= 4.0, "데스 핸드 2-4 s")

func drain_and_extension() -> void:
	as_class("마법사", ["뱀파이어릭 터치"], "지팡이")
	var target := monster()
	t.world.hp = 1
	var taken: int = t.lost([target], func() -> void: t.cast("뱀파이어릭 터치", target))[0]
	t.check(taken > 0 and t.world.hp == mini(t.world._effective_max_hp(), 1 + int(taken * spell(371, "SpellDrainHP") / 1000000.0)), "뱀파이어릭 터치 drains half of %d: %d" % [taken, t.world.hp - 1])
	as_class("신성검사", ["세인트 스턴", "세인트 컨퓨즈"], "한손검")
	target = monster()
	t.check(cast_until("세인트 스턴", target, func() -> bool: return target.stun_remaining > 0), "saint stun lands")
	target.hold_remaining = 3.0
	var stun: float = target.stun_remaining
	t.check(t.cast("세인트 컨퓨즈", target), "confuse is cast")
	near(target.stun_remaining - stun, spell(41531, "IncreaseDebuffDuration", 57971), "세인트 컨퓨즈 lengthens the listed stun 57971")
	t.check(target.hold_remaining == 3.0 and modifier(target, "ac") == 0, "nothing else changes")

func punisher_on_the_target() -> void:
	as_class("신성검사", ["세인트 퍼니셔"], "한손검")
	var target := monster()
	t.world.player.poison_remaining = 9.0
	var taken: int = t.lost([target], func() -> void: t.check(t.cast("세인트 퍼니셔", target), "punisher is cast"))[0]
	t.check(taken >= int(spell(79532, "SpellDamageBase")), "퍼니셔 hits the target: %d" % taken)
	t.check(t.world.player.poison_remaining > 0.0, "and does not cleanse the caster")
	t.world.player.poison_remaining = 0.0
	t.check(cast_until("세인트 퍼니셔", target, func() -> bool: return target.stun_remaining > 0), "퍼니셔 stuns")
	# SpellBuffGroup: only the counter-type self buffs of the enemy end.
	var extensions = t.world.patch523_npc_spells.extensions
	var key: int = target.get_instance_id()
	var entry := func(group: int) -> Dictionary: return {"actor":weakref(target), "life":target.life_id, "generation":t.world.combat_generation, "source":{"ID":group, "BuffGroupID":group, "IsGood":true}, "id":group, "remaining":60.0}
	extensions.actor_buffs[key] = [entry.call(82), entry.call(1794), entry.call(27)]
	t.cast("세인트 퍼니셔", target)
	t.check(extensions.actor_buffs.get(key, []).map(func(held: Dictionary) -> int: return int(held.source.BuffGroupID)).filter(func(group: int) -> bool: return group == 27).size() == 1 and not extensions.actor_buffs[key].any(func(held: Dictionary) -> bool: return int(held.id) in [82, 1794]), "groups 82 and 1794 end, 27 stays")
	extensions.actor_buffs.erase(key)

func run_out_and_healing() -> void:
	as_class("사신", ["데스 브레이커"], "사이드")
	var target := monster()
	t.check(cast_until("데스 브레이커", target, func() -> bool: return target.stun_remaining > 0), "death breaker stuns")
	target.hp = target.max_hp - 4000
	t.skills.expire_spells = t.skills.expire_spells.slice(-1)
	var lost_now: int = t.lost([target], func() -> void:
		t.pass_time(0.2)
		target.stun_remaining = 0.0
		t.pass_time(0.2))[0]
	t.check(lost_now == int(4000 * spell(63644, "SpellDamagePercentByHP") / 1000000.0), "데스 브레이커 63644 runs when the stun ends: %d" % lost_now)
	var before: int = target.hp
	t.check(t.skills.reference_npc_healing(target, 1000) == 0 and before - target.hp == 300, "a heal turns into its 30%% beyond 100%% as damage: %d" % (before - target.hp))

## Rows whose skills reach them through another skill's tier: put on by the
## original spell itself.
func reductions_and_elements() -> void:
	as_class("뇌신", ["썬더 스턴"], "창")
	var user: Variant = t.world.ai_users.spawn_one()
	if t.check(user != null, "an AI user to hit"):
		user.service = null
		user.damage_reduction = 100
		user.pvp_reduction = 0
		user.max_hp = 1000000
		user.hp = 1000000
		t.check(t.lost([user], func() -> void: user.take_damage(1000))[0] == 900, "its own reduction")
		var stun: Dictionary = t.resolved("썬더 스턴")
		t.skills.status.set_source_debuff(user, "status:test", 5.0, stun.debuff, stun.source_debuff)
		t.check(t.lost([user], func() -> void: user.take_damage(1000))[0] == 1000 - int(100 * (1.0 - buff(70021, "DamageReductionDecreasePercent") / 1000000.0)), "썬더 스턴 70021 lowers that reduction by 10%")
		user.queue_free()
	var target := monster()
	var plain: int = hit(target, "melee")
	var held: Dictionary = t.resolved("썬더 스턴")
	t.skills.status.set_source_debuff(target, "status:test", 5.0, held.debuff, held.source_debuff)
	t.check(hit(target, "melee") == plain, "a target with no reduction takes nothing extra")
	target.element_resistance = {"wind":30.0}
	var child: Dictionary = t.catalog.source523.original_status_child(77671)
	t.check(t.skills.status.set_source_debuff(target, "test", 5.0, child.modifiers, child.source_debuff), "77671 on the target")
	near(target.elemental_resistance_percent("wind"), 30.0 + buff(73291, "ElementalResistance", 3) / 10000.0, "73291 wind resistance")
	t.check(target.elemental_resistance_percent("fire") == 0.0, "no other element")
	# 할파스 97392: AC -10 % makes a monster with armor easier to hit.
	target.armor_class = -200
	t.skills.status.clear()
	var armored: int = t.skills._ac_decrease(target)
	child = t.catalog.source523.original_status_child(124012)
	t.skills.status.set_source_debuff(target, "test", 5.0, child.modifiers, child.source_debuff)
	t.check(armored == 0 and t.skills._ac_decrease(target) == int(200 * buff(97392, "ArmorClassDecreasePercent") / 1000000.0), "할파스 97392 AC decrease")

func kept_and_auto() -> void:
	as_class("뇌신", ["발키리"], "창")
	t.check(int(t.resolved("발키리").stats.get("meleeHit", 0)) == 5 and t.skills.stat("stunAccuracy") == 0, "발키리 keeps its values")
	as_class("군주", ["트루 타겟"], "한손검")
	var target := monster()
	t.check(t.skills.auto_wants(t.record("트루 타겟"), target), "auto casts true target")
	t.cast("트루 타겟", target)
	t.check(modifier(target, "reduction") == buff(11001, "DamageReduction") and modifier(target, "source_ranged_evasion") == buff(11001, "RangeEvasion"), "트루 타겟 11001")
	t.world.skill_cooldowns.clear()
	t.world.skill_global_cooldown = 0
	t.check(not t.skills.auto_wants(t.record("트루 타겟"), target), "auto waits while it is on")
	t.pass_time(29.0)
	t.check(modifier(target, "reduction") != 0, "for 30 s")
	t.pass_time(1.5)
	t.check(modifier(target, "reduction") == 0, "then it ends")
	t.catalog.schools["요정"] = "water"
	t.world.deferred_save.cancel()
