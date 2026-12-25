extends RefCounted
## Target debuffs and control statuses of every class on their original 523
## rows: what they are, how often they land, what they change on the target and
## how they end. The numbers are read from the rows named by ID.
const JOB := "기사"
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const AI_USER = preload("res://scripts/ai_users/ai_user_actor.gd")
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
	# The 속성 계열 the skill belongs to (another suite may have chosen one).
	var group: int = int(SOURCE.row("SpellClass", int(t.resolved(names[0]).get("source523", {}).get("spell_id", 0))).get("SpellGroupID", 0)) if not names.is_empty() else 0
	var conversion = t.world.spell_group_conversion
	if conversion.settings.any(func(line: Dictionary) -> bool: return int(line.SpellGroupID) == group): conversion.restore({"schema":1, "source_snapshot":"patch523", "classes":{job:{"group":group, "count":0}}})
	if job == "암흑기사": # 다크 스턴 34842 needs a shield
		t.world.equipped_items["offhand"] = {"name":"검증 방패", "slot":"offhand", "type":"방패"}
		t.world._invalidate_equipment_static()
	for school: String in ["water", "earth", "wind", "fire"] if job == "요정" and not names.is_empty() else []:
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
	follow_ups_wait_for_the_landing()
	auto_and_follow_ups()
	only_these_follow_ups_wait()
	elemental_stun_on_its_copy()
	base_level_rows()
	movement_and_sight()
	sight_meets_the_dark_resistance()
	blind_users_do_not_strike()
	success_chances()
	levels_in_the_chance()
	levels_without_a_resistance()
	levels_against_users()
	resistances()
	sleep_and_one_magic_hit()
	kill_resets()
	fear_and_domination()
	domination_spares_users()
	drain_and_extension()
	punisher_on_the_target()
	run_out_and_healing()
	runs_out_once()
	reductions_and_elements()
	kept_and_auto()
	original_debuffs_add_up()
	one_slow_at_a_time()
	dark_mirror_leaves_no_fear()
	parrying_slow()
	tier_patches_keep_the_original()
	every_status_ends()
	every_class_frees_its_targets()
	bosses_keep_their_rules()
	bosses_are_not_chained()
	# Nothing of the many targets that struck back stays on the character.
	t.world.player.clear_status_effects()
	t.world.patch523_npc_spells.player_buffs.clear()
	t.world.rng.randomize()
	t.arrange([], "한손검")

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

## The parts of a chain, first to last.
static func parts(chain: Dictionary) -> Array:
	var result: Array = []
	while not chain.is_empty():
		result.append(chain)
		chain = chain.get("next", {})
	return result

const SPIRIT_MAGIC := ["플레임 소드", "폴루트 워터", "어스 그랩", "스트라이커 게일"]

## 해석: the 0/0 follow-up of a rolled status runs only on a target it landed on.
func follow_ups_wait_for_the_landing() -> void:
	for master: bool in [false, true]:
		for name: String in SPIRIT_MAGIC:
			as_class("요정", [name] + SPIRIT_MAGIC + (["엘리멘탈 마스터"] if master else []), "활")
			var label: String = name + (" (엘리멘탈 마스터)" if master else "")
			var chain: Array = parts(t.resolved(name).approx_child)
			var buffs: Array = chain.map(func(part: Dictionary) -> int: return int(part.buff_id))
			var target := monster()
			target.monster_level = int(t.world.level)
			t.world.rng.seed = 523
			var main: int = 0
			var stray: int = 0
			var short: int = 0
			for i: int in 200:
				t.skills.status.clear()
				target.hold_remaining = 0.0
				cast_full(name, target)
				var on: Array = buffs.map(func(id: int) -> bool: return t.skills.status.has_source_debuff(target, id))
				main += int(on[0])
				if on[0]: short += int(on.has(false))
				else: stray += int(on.has(true) or target.is_held())
			var base: float = spell(int(chain[0].spell_id), "SpellHitProbabilityBase") / 1000000.0
			t.check(chain.size() == 4 and absf(main - 200.0 * base) <= 4.0 * sqrt(200.0 * base * (1.0 - base)), "%s lands %d of 200, original %s" % [label, main, base])
			t.check(stray == 0 and short == 0, "%s: a miss brings no other spirit magic (%d did), a landing all three (%d did not)" % [label, stray, short])
			# Still on from an earlier cast: a cast that misses renews nothing.
			t.check(cast_until(name, target, func() -> bool: return t.skills.status.has_source_debuff(target, buffs[1])), "%s lands again" % label)
			for source: String in t.skills.status.debuffs[target.get_instance_id()].sources.keys():
				if int(t.skills.status.debuffs[target.get_instance_id()].sources[source].buff_id) != buffs[0]: t.skills.status.remove_modifiers(target, source)
			target.monster_level = 250 # the level step leaves no chance (Min is 0 without the row)
			for i: int in 20: cast_full(name, target)
			t.check(t.skills.status.has_source_debuff(target, buffs[0]) and buffs.slice(1).all(func(id: int) -> bool: return not t.skills.status.has_source_debuff(target, id)), "%s: held already, a miss brings nothing" % label)
			target.monster_level = int(t.world.level)
			t.check(cast_until(name, target, func() -> bool: return t.skills.status.has_source_debuff(target, buffs[1])), "%s: held already, landing once more brings them back" % label)

func auto_and_follow_ups() -> void:
	as_class("요정", ["어스 그랩"] + SPIRIT_MAGIC, "활")
	var immune := monster()
	immune.status_immunities = ["hold"]
	var chain: Array = parts(t.resolved("어스 그랩").approx_child)
	for i: int in 60: cast_full("어스 그랩", immune)
	t.check(not immune.is_held() and chain.all(func(part: Dictionary) -> bool: return not t.skills.status.has_source_debuff(immune, int(part.buff_id))), "어스 그랩 on a target immune to holds brings nothing after it")
	t.check(not auto_ready("어스 그랩", immune), "so auto does not cast it there")
	t.check(auto_ready("어스 그랩", monster(Vector2(60, 0))), "auto casts it on another target")
	as_class("요정", ["폴루트 워터"] + SPIRIT_MAGIC, "활")
	immune = monster()
	immune.status_immunities = ["hold"]
	chain = parts(t.resolved("폴루트 워터").approx_child)
	t.check(auto_ready("폴루트 워터", immune), "auto casts 폴루트 워터 on the immune target")
	t.check(cast_until("폴루트 워터", immune, func() -> bool: return t.skills.status.has_source_debuff(immune, int(chain[0].buff_id))), "it lands")
	t.check(not immune.is_held() and chain.filter(func(part: Dictionary) -> bool: return str(part.get("status", "")) != "hold").all(func(part: Dictionary) -> bool: return t.skills.status.has_source_debuff(immune, int(part.buff_id))), "with all but the hold")
	# The levels leave no chance: auto spends nothing there, with or without the
	# other spirit magic learned. One level nearer it casts again.
	for names: Array in [SPIRIT_MAGIC, []]:
		for name: String in SPIRIT_MAGIC:
			as_class("요정", [name] + names, "활")
			var part: Dictionary = t.resolved(name).approx_child
			t.check(float(part.status_chance_bounds[0]) == 0.0 and float(part.status_level_step) > 0.0, "%s: a level step and no Min" % name)
			var far := monster()
			far.monster_level = int(t.world.level) + ceili(float(part.hit_chance) / float(part.status_level_step) - 0.001)
			t.check(not auto_ready(name, far), "auto does not cast %s where it cannot land" % name)
			for i: int in 20: cast_full(name, far)
			t.check(not t.skills.status.debuffs.has(far.get_instance_id()), "%s does not land there" % name)
			far.monster_level -= 1
			t.check(auto_ready(name, far), "auto casts %s one level nearer" % name)

## Every record and stage of the 13 classes: whose follow-ups wait, by the mark.
func only_these_follow_ups_wait() -> void:
	var leads: Dictionary = {}
	var walk := func(walk: Callable, value: Variant) -> void:
		if value is Array:
			for item: Variant in value: walk.call(walk, item)
		elif value is Dictionary:
			if value.has("landing") and value.has("next"): leads[int(value.landing)] = true
			if value.has("after_landing"): t.check(value.effect not in ["self_buff", "heal_pct", "cleanse"], "what the caster puts on oneself does not wait: %s" % value.spell_id)
			for key: Variant in value: walk.call(walk, value[key])
	for job: String in CLASS_WEAPONS:
		var names: Array = t.catalog.records.filter(func(record: Dictionary) -> bool: return job in record.get("classes", [])).map(func(record: Dictionary) -> String: return str(record.name))
		for all: bool in [false, true]:
			as_class(job, names if all else [], CLASS_WEAPONS[job])
			for name: String in names:
				var record: Dictionary = t.resolved(name)
				walk.call(walk, record)
				var stages: Dictionary = record.get("stages523", {})
				for next: int in stages.get("combo", []) + stages.get("success", [0]).slice(0, 1) + stages.get("fail", [0]).slice(0, 1):
					if next > 0: t.skills._open_stage(record, next, [])
					walk.call(walk, t.skills.stages)
					t.skills.stages.clear()
	var found: Array = leads.keys()
	found.sort()
	t.check(found == [91, 337, 343, 45132, 77641, 77651, 77661, 77671], "only these wait: %s" % [found])

## 엘리멘탈 스턴 45192 picks its effect by a condition node; 45302, the same stun
## for 매직 미러, states it. Cost, reuse and range are 45192's own.
func elemental_stun_on_its_copy() -> void:
	as_class("요정", ["엘리멘탈 스턴"], "활")
	var stun: Dictionary = t.resolved("엘리멘탈 스턴")
	var own: Dictionary = SOURCE.row("SpellClass", 45192)
	if not t.check(stun.has("status_level_step") and stun.has("source_damage_dice"), "엘리멘탈 스턴 has the level step and the damage of 45302"): return
	t.check(near_all([stun.status_chance, stun.status_level_step] + stun.status_chance_bounds + stun.duration_bounds,
		[spell(45302, "SpellHitProbabilityBase") / 1000000.0, spell(45302, "SpellHitProbabilityMultiplier") / 100.0, spell(45302, "SpellHitProbabilityMin") / 1000000.0, spell(45302, "SpellHitProbabilityMax") / 1000000.0, spell(45302, "SpellDebuffMinDuration"), spell(45302, "SpellDebuffMaxDuration")]), "엘리멘탈 스턴: chance, level step, bounds and seconds of 45302")
	t.check(int(stun.power) == int(spell(45302, "SpellDamageBase")) and int(stun.source_damage_dice.number) == int(spell(45302, "SpellDamageDiceNumber")) and int(stun.source_damage_dice.sides) == int(spell(45302, "SpellDamageDiceSpotCount")) and stun.attack_type == "magic", "its damage")
	t.check(float(stun.cooldown) == float(own.CastDelay) / 1000.0 and int(stun.mp) == int(own.MPCost) and int(stun.items["명예 코인"]) == int(own.SpellMaterialItemAmount) and float(stun.range) == (float(own.CastRange) + spell(45192, "SpellRangeByWeapon", 3)) * 32.0, "reuse, MP, coins and range of 45192: %s" % [[stun.cooldown, stun.mp, stun.items, stun.range]])
	t.check(not str(stun.desc).contains("추정") and not str(stun.desc).contains("{") and str(stun.desc).contains("60%"), "its text: %s" % stun.desc)
	var target := monster()
	var accuracy: float = t.skills.stat("stunAccuracy") / 100.0
	for gap: int in [20, 1, 0, -5, -30]:
		target.monster_level = int(t.world.level) - gap
		var expected: float = clampf(stun.status_chance + 0.05 * gap + accuracy, stun.status_chance_bounds[0], stun.status_chance_bounds[1])
		near(t.skills.status.chance(stun, target, t.world), expected, "엘리멘탈 스턴 %+d levels" % gap)
	target.monster_level = int(t.world.level)
	target.magic_resistance = 150 # no magic hit roll before the row's own chance
	t.world.rng.seed = 523
	var seen: Array = [0, 0, 0] # no damage, damage alone, both
	var lasted: Array = []
	for i: int in 400:
		t.skills.status.clear()
		target.stun_remaining = 0.0
		target.hp = target.max_hp
		cast_full("엘리멘탈 스턴", target)
		if target.is_stunned(): lasted.append(target.stun_remaining)
		seen[0 if target.hp == target.max_hp else 2 if target.is_stunned() else 1] += 1
	t.evidence["엘리멘탈 스턴"] = seen + [lasted.min(), lasted.max()]
	t.check(seen[0] == 0 and absf(seen[2] - 400.0 * (stun.status_chance + accuracy)) < 40.0, "the damage always lands, the stun by its chance: %s" % [seen])
	t.check(lasted.min() >= stun.duration_bounds[0] and lasted.max() <= stun.duration_bounds[1] and lasted.max() > 4.5, "2 to 6 s: %s to %s" % [lasted.min(), lasted.max()])
	var immune := monster()
	immune.status_immunities = ["stun"]
	immune.is_boss = true
	var hurt: int = 0
	for i: int in 40:
		immune.hp = immune.max_hp
		cast_full("엘리멘탈 스턴", immune)
		hurt += int(immune.hp < immune.max_hp)
		if immune.is_stunned(): t.check(false, "an immune boss is not stunned")
	t.check(hurt == 40, "a target immune to stuns takes the damage: %d of 40" % hurt)
	# AUTO spends its coins for the stun, never for the damage alone.
	t.check(not auto_ready("엘리멘탈 스턴", immune), "auto does not cast it on a target immune to stuns")
	t.skills.status.clear()
	target.stun_remaining = 0.0
	t.check(auto_ready("엘리멘탈 스턴", target), "auto casts it on a target it can stun")
	target.apply_stun(3.0)
	t.check(not auto_ready("엘리멘탈 스턴", target), "nor on a target already stunned")

## Whether AUTO would cast it now: nothing but the target keeps it.
func auto_ready(name: String, target: TwilightMonster) -> bool:
	t.world.skill_cooldowns.clear()
	t.world.skill_global_cooldown = 0
	t.world.mp = t.world._effective_max_mp()
	return t.skills.auto_wants(t.record(name), target)

static func near_all(actual: Array, expected: Array) -> bool:
	return actual.size() == expected.size() and range(actual.size()).all(func(i: int) -> bool: return is_equal_approx(float(actual[i]), float(expected[i])))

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

## Of `count` casts, how many leave `done`, with every debuff taken off between.
func landings(name: String, target: TwilightMonster, count: int, done: Callable) -> int:
	var landed: int = 0
	for i: int in count:
		t.skills.status.clear()
		cast_full(name, target)
		landed += int(done.call())
	return landed

## 쉐도우 블라인드 is no control of the host, but its spell 6641 meets the dark
## resistance (SpecialResistanceTypeID 5): immunity, resistance and the boss
## factors hold for it. 아이스 런처 104561 meets ice the same way.
func sight_meets_the_dark_resistance() -> void:
	as_class("다크엘프", ["쉐도우 블라인드"], "이도류")
	var rules: Dictionary = t.skills.status.rules
	var target := monster()
	var blind := func() -> bool: return target.source_option_cannot_see()
	var base: float = spell(6641, "SpellHitProbabilityBase") / 1000000.0
	t.check(spell(6641, "SpecialResistanceTypeID") == 5.0, "6641 meets the dark resistance")
	t.world.rng.seed = 523
	near(landings("쉐도우 블라인드", target, 400, blind) / 400.0, base, "쉐도우 블라인드 lands", 0.15)
	target.dark_resistance = 50
	near(landings("쉐도우 블라인드", target, 400, blind) / 400.0, base * 0.5, "half as often at dark resistance 50", 0.2)
	target.dark_resistance = 0
	target.is_boss = true
	near(landings("쉐도우 블라인드", target, 600, blind) / 600.0, base * float(rules.boss_chance_factor), "a boss: the boss chance factor", 0.2)
	t.check(cast_until("쉐도우 블라인드", target, blind, 400), "it lands on a boss")
	var held: float = float(t.skills.status.debuffs[target.get_instance_id()].remaining)
	var factor: float = float(rules.boss_duration_factor)
	t.check(held >= spell(6641, "SpellDebuffMinDuration") * factor - 0.001 and held <= spell(6641, "SpellDebuffMaxDuration") * factor + 0.001, "a boss is blind %.2f s, the boss duration factor" % held)
	live(target, held + 0.2)
	t.check(not target.source_option_cannot_see() and target.source_523_speed_factor() == 1.0, "and sees again")
	target.dark_resistance = 100
	t.check(landings("쉐도우 블라인드", target, 100, blind) == 0, "never at dark resistance 100")
	target.dark_resistance = 0
	target.status_immunities = ["dark"]
	t.check(landings("쉐도우 블라인드", target, 200, blind) == 0 and target.source_523_speed_factor() == 1.0, "a boss immune to dark never")
	free_reuse()
	t.check(not t.skills.auto_wants(t.record("쉐도우 블라인드"), target), "AUTO does not cast it on an immune target")
	target.status_immunities = []
	t.check(t.skills.auto_wants(t.record("쉐도우 블라인드"), target), "but on the others")
	var ice: Array = debuff_nodes(t.catalog.resolve(t.catalog.by_id["mapspell523_17824"])).filter(func(node: Dictionary) -> bool: return int(node.get("buff_id", 0)) == 83891)
	if not t.check(not ice.is_empty() and ice.all(func(node: Dictionary) -> bool: return str(node.get("resistance", "")) == "ice"), "아이스 런처 83891 meets ice"): return
	target = monster()
	t.skills.approx_cast_child("mapspell523_17824", ice[0], target)
	t.check(t.skills.status.has_source_debuff(target, 83891), "아이스 런처 83891 lands")
	target = monster()
	target.status_immunities = ["ice"]
	for i: int in 20: t.skills.approx_cast_child("mapspell523_17824", ice[0], target)
	t.check(not t.skills.status.has_source_debuff(target, 83891), "not on a target immune to ice")

func ai_user(offset: Vector2) -> AI_USER:
	var user: AI_USER = t.world.ai_users.spawn_one()
	if not t.check(user != null, "an AI user"): return null
	user.max_hp = 1000000
	user.hp = user.max_hp
	user.foe = null
	user.foe_kind = ""
	user.global_position = t.world.player.global_position + offset
	return user

func leave(user: AI_USER) -> void:
	t.world.ai_users.actors.erase(user.user_id)
	user.queue_free()

## CannotSee on an AI user: it drops its foe and starts no attack until it ends.
func blind_users_do_not_strike() -> void:
	as_class("다크엘프", ["쉐도우 블라인드"], "이도류")
	var user: AI_USER = ai_user(Vector2(30, 0))
	if user == null: return
	var state = t.world.ai_users.state
	var strikes := func(seconds: float) -> int:
		var begun: int = 0
		var last: int = user.motion.sequence
		for i: int in int(roundf(seconds * 10.0)):
			t.world.hp = t.world._effective_max_hp()
			user.global_position = t.world.player.global_position + Vector2(30, 0)
			user._physics_process(0.1)
			if user.motion.sequence != last: begun += 1
			last = user.motion.sequence
		return begun
	t.world.ai_users.on_player_hits_ai(user)
	t.check(strikes.call(4.0) > 0, "an AI user fights the player back")
	t.check(cast_until("쉐도우 블라인드", user, func() -> bool: return user.source_option_cannot_see()), "쉐도우 블라인드 on it")
	t.world.ai_users.on_player_hits_ai(user)
	t.check(strikes.call(3.5) == 0 and user.source_option_cannot_see() and user.foe == null, "blind, it has no foe and starts no attack")
	t.pass_time(6.0)
	t.world.ai_users.on_player_hits_ai(user)
	t.check(strikes.call(4.0) > 0, "and it fights again afterwards")
	leave(user)
	state.purple.clear()

func success_chances() -> void:
	for entry: Array in [["광전사", "파워 그립", 48611], ["기사", "쇼크 스턴", 82], ["뇌신", "썬더 스턴", 69571], ["신성검사", "세인트 스턴", 41521],
			["암흑기사", "다크 스턴", 34842], ["마검사", "룬 스턴", 95102], ["마법사", "사일런스", 71], ["마법사", "슬로우", 47432], ["마법사", "블랙 핸드", 345],
			["사신", "데스 핸드", 63534], ["암흑기사", "다크 핸드", 65638], ["군주", "엑스칼리버", 6631], ["다크엘프", "쉐도우 스턴", 43312],
			["마검사", "댄싱 블레이드", 95192], ["마법사", "셰이프 체인지", 47422], ["사신", "데스 브레이커", 62674]]:
		as_class(entry[0], [entry[1]], "한손검")
		near(float(control_row(entry[1]).status_chance), spell(entry[2], "SpellHitProbabilityBase") / 1000000.0, "%s base chance" % entry[1])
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

## Base + Multiplier %p for each level above the target, within Min and Max, of
## a row marked SpellHitProbabilityByLevel.
func by_level(id: int, difference: int, base_bonus: float = 0.0) -> float:
	var low: float = spell(id, "SpellHitProbabilityMin")
	return clampf(spell(id, "SpellHitProbabilityBase") / 1000000.0 + base_bonus + spell(id, "SpellHitProbabilityMultiplier") / 100.0 * difference, 0.0 if is_nan(low) else low / 1000000.0, spell(id, "SpellHitProbabilityMax") / 1000000.0)

func chance_at(skill: Dictionary, target: TwilightMonster, level: int, target_level: int) -> float:
	t.world.level = level
	target.monster_level = target_level
	return t.skills.status.chance(skill, target, t.world)

func levels_in_the_chance() -> void:
	as_class("기사", ["쇼크 스턴"], "양손검")
	var target := monster()
	var shock: Dictionary = t.resolved("쇼크 스턴")
	near(chance_at(shock, target, 80, 75), 0.80, "쇼크 스턴 80 against 75")
	near(chance_at(shock, target, 75, 80), 0.30, "쇼크 스턴 75 against 80")
	near(chance_at(shock, target, 90, 70), spell(82, "SpellHitProbabilityMax") / 1000000.0, "쇼크 스턴 stops at its 99 %")
	t.check(chance_at(shock, target, 70, 90) == 0.0, "and at 0 without a Min row")
	for difference: int in [-10, -3, 0, 3, 10]: near(chance_at(shock, target, 80, 80 - difference), by_level(82, difference), "쇼크 스턴 82 at %+d levels" % difference)
	# Level 1 rows are flags and stones without a level of their own.
	near(chance_at(shock, target, 90, 1), by_level(82, 0), "no step against level 1")
	target.stun_resistance = 20
	near(chance_at(shock, target, 80, 78), (0.55 + 0.10) * 0.8, "the resistance takes its share of base and step")
	# The original Max holds before the resistance: more levels do not undo it.
	target.stun_resistance = 50
	near(chance_at(shock, target, 90, 50), by_level(82, 40) * 0.5, "쇼크 스턴 at +40 levels against a resistance of 50")
	target.stun_resistance = 0
	target.is_boss = true
	near(chance_at(shock, target, 80, 75), by_level(82, 5) * float(t.skills.status.rules.boss_chance_factor), "the boss factor stays")
	target.status_immunities.append("stun")
	t.check(not t.skills.status.can_affect(shock, target) and not t.skills.status.apply(shock, target, t.world), "an immune boss stays immune at +5 levels")
	target = monster()
	t.world.level = 80
	target.monster_level = 75
	t.success_rate("쇼크 스턴 +5", 0.80, 600, func() -> bool: return t.skills.status.apply(shock, target, t.world))
	higher_targets_and_resistance()
	# SpellHitProbabilityMin holds against a much higher target.
	as_class("다크엘프", ["쉐도우 스턴"], "이도류")
	near(chance_at(t.resolved("쉐도우 스턴"), monster(), 70, 90), spell(43312, "SpellHitProbabilityMin") / 1000000.0, "쉐도우 스턴 minimum at -20 levels")
	for entry: Array in [["슬로우", 47432], ["사일런스", 71], ["셰이프 체인지", 47422]]:
		as_class("마법사", [entry[0]], "지팡이")
		target = monster()
		var skill: Dictionary = control_row(entry[0])
		t.check(is_nan(spell(entry[1], "SpellHitProbabilityByLevel")) and not skill.has("status_level_step") and chance_at(skill, target, 80, 95) == chance_at(skill, target, 80, 60), "%s %d has no level row" % entry)

## Against a much higher target the base and levels stop at 0 before the
## resistance: more resistance never makes a stun likelier, hit bonuses included.
func higher_targets_and_resistance() -> void:
	as_class("기사", ["쇼크 스턴"], "양손검")
	var first_tier: Dictionary = t.resolved("쇼크 스턴") # 82 has no Min row
	as_class("기사", t.catalog.records.filter(func(r: Dictionary) -> bool: return "기사" in r.get("classes", [])).map(func(r: Dictionary) -> String: return str(r.name)), "양손검")
	var target := monster()
	t.world.level = 75
	var accuracy: float = t.skills.stat("stunAccuracy") / 100.0
	t.check(accuracy > 0.0, "the learned skills give a stun hit bonus: %s" % accuracy)
	for shock: Dictionary in [first_tier, t.resolved("쇼크 스턴")]:
		var ignored: float = float(shock.get("resist_ignore", 0))
		for difference: int in [-20, -17, -12, 0, 40]:
			var last: float = 1.0
			for resistance: int in [0, 30, 60, 90]:
				target.stun_resistance = resistance
				var now: float = chance_at(shock, target, 75, 75 - difference)
				var met: float = clampf(float(shock.status_chance) + float(shock.status_level_step) * difference, 0.0, float(shock.status_chance_bounds[1]))
				near(now, clampf(met * (1.0 - maxf(0.0, resistance - ignored) / 100.0) + accuracy, float(shock.status_chance_bounds[0]), float(shock.status_chance_bounds[1])), "쇼크 스턴 at %+d levels, resistance %d" % [difference, resistance])
				t.check(now <= last, "no likelier than with less resistance")
				last = now

## The success rolls that meet no status resistance.
func levels_without_a_resistance() -> void:
	as_class("다크엘프", ["아머 브레이크"], "이도류")
	var target := monster()
	var armor: Dictionary = t.resolved("아머 브레이크")
	var roll := func(difference: int) -> float:
		t.world.level = 90
		target.monster_level = 90 - difference
		return t.skills.status.row_chance(armor, float(armor.reference_hit_chance), target, t.world)
	for difference: int in [-10, 0, 5, 10, 20]: near(roll.call(difference), by_level(6223, difference), "아머 브레이크 6223 at %+d levels" % difference)
	near(roll.call(10), 0.75, "아머 브레이크 stops at 75 %")
	target.monster_level = 80
	t.success_rate("아머 브레이크 +10", 0.75, 300, func() -> bool:
		t.skills.status.clear()
		cast_full("아머 브레이크", target)
		return modifier(target, "source_melee_taken_pct") > 0)
	# A tier that takes its place brings its own rows.
	as_class("다크엘프", ["아머 브레이크", "아머 브레이크 (데스티니)"], "이도류")
	near(float(t.resolved("아머 브레이크").status_level_step), spell(64133, "SpellHitProbabilityMultiplier") / 100.0, "아머 브레이크 (데스티니) 64133 step")
	var source = t.catalog.source523
	t.check(source.level_rows(7).is_empty() and source.level_rows(63164).is_empty(), "캔슬레이션 and 63164 have no level step")
	for id: int in [107823, 77361, 78041, 119732, 121412]: near(float(source.level_rows(id).status_level_step), spell(id, "SpellHitProbabilityMultiplier") / 100.0, "%d step" % id)

## 선각자의 지침서 (PVPSpellByLevelAdditionLevel): against AI users only.
func levels_against_users() -> void:
	as_class("기사", ["쇼크 스턴"], "양손검")
	var user: AI_USER = ai_user(Vector2(30, 0))
	if user == null: return
	user.stun_resistance = 0
	t.check(user.monster_level == int(t.world.ai_users.state.member(user.user_id).level), "an AI user has its own level: %d" % user.monster_level)
	var target := monster()
	var shock: Dictionary = t.resolved("쇼크 스턴")
	var items: Dictionary = t.world.consumable_service.original_item_uses
	t.world.consumable_service.original_item_uses = {}
	near(chance_at(shock, user, 80, 80), by_level(82, 0), "쇼크 스턴 on a user")
	t.world.consumable_service.original_item_uses = {"insight":3}
	near(chance_at(shock, user, 80, 80), by_level(82, 3), "+3 levels from 선각자의 지침서 3부")
	near(chance_at(shock, target, 80, 80), by_level(82, 0), "and none against a monster")
	t.world.consumable_service.original_item_uses = items
	leave(user)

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
	t.check(cast_until("팬텀 블레이드", target, func() -> bool: return target.taunt_remaining > 0), "팬텀 블레이드 63584 forces its target")
	t.check(not target.is_stunned() and target.is_silenced(), "ForceFixTarget is no stun although the rows say Stunned")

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

## The strike of a dominated monster is no attack of the player: an AI user next
## to it is not its side, keeps its HP and the player stays clean.
func domination_spares_users() -> void:
	as_class("군주", ["카이저"], "한손검")
	var target := monster()
	target.attack_power = 500
	t.check(cast_until("카이저", target, func() -> bool: return target.is_feared()), "카이저 lands")
	var user: AI_USER = ai_user(Vector2(70, 0))
	if user == null: return
	var state = t.world.ai_users.state
	state.purple.clear()
	# Any user may be picked: a chaotic one, or one of a clan hostile to the player.
	state.set_alignment(user.user_id, 0)
	state.state.roster[user.user_id].clan = ""
	var before: Array = [state.alignment("player"), int(state.state.player.pk)]
	t.check(state.innocent("player", user.user_id), "the user beside it is innocent")
	user.hp = 1
	for i: int in 3: t.skills._tick_dominated(1.0)
	t.check(not user.dead and user.hp == 1 and user.foe == null, "the dominated monster leaves the AI user alone")
	t.check(not state.is_purple("player") and [state.alignment("player"), int(state.state.player.pk)] == before, "no purple name, alignment or PK")
	user.hp = user.max_hp
	t.skills.dominated.clear()
	target.take_damage(1 << 30) # 87478 would reach the monster beside the user
	t.check(cast_until("카이저", user, func() -> bool: return user.is_feared()), "카이저 fears an AI user")
	t.check(t.skills.dominated.all(func(entry: Dictionary) -> bool: return entry.target.get_ref() != user), "which strikes nobody in the player's name")
	leave(user)
	state.purple.clear()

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
	t.world.rng.seed = 5 # it has a magic hit roll of its own, about 5 % miss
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
	t.check(cast_until("데스 브레이커", target, func() -> bool: return target.taunt_remaining > 0), "데스 브레이커 65784 forces its target")
	t.check(not target.is_stunned() and target.taunt_reach == int(buff(65784, "LimitMaxAttackRange")) and target.taunt_remaining >= 2.0 and target.taunt_remaining <= 6.0, "within one cell for 2-6 s, no stun")
	target.hp = target.max_hp - 4000
	t.skills.expire_spells = t.skills.expire_spells.slice(-1)
	var lost_now: int = t.lost([target], func() -> void:
		t.pass_time(6.2))[0]
	t.check(lost_now == int(4000 * spell(63644, "SpellDamagePercentByHP") / 1000000.0), "데스 브레이커 63644 runs when it is over: %d" % lost_now)
	target.taunt_remaining = 0.0
	t.check(cast_until("데스 브레이커", target, func() -> bool: return target.taunt_remaining > 0), "데스 브레이커 again")
	var before: int = target.hp
	t.check(t.skills.reference_npc_healing(target, 1000) == 0 and before - target.hp == 300, "a heal turns into its 30%% beyond 100%% as damage: %d" % (before - target.hp))

## Put on again before it ran out, it still ends once (63644 runs one time).
func runs_out_once() -> void:
	as_class("사신", ["데스 브레이커"], "사이드")
	t.skills.expire_spells.clear()
	var target := monster()
	for i: int in 2:
		t.check(cast_until("데스 브레이커", target, func() -> bool: return target.taunt_remaining > 1.9), "데스 브레이커 lands %d" % i)
		target.taunt_remaining = 0.0 # the second one is seen by its own forced target
	t.check(t.skills.expire_spells.size() == 1, "one spell waits: %d" % t.skills.expire_spells.size())
	target.hp = target.max_hp - 4000
	var lost_now: int = t.lost([target], func() -> void: t.pass_time(6.2))[0]
	t.check(lost_now == int(4000 * spell(63644, "SpellDamagePercentByHP") / 1000000.0), "and strikes once: %d" % lost_now)

## Rows whose skills reach them through another skill's tier: put on by the
## original spell itself.
func reductions_and_elements() -> void:
	as_class("뇌신", ["썬더 스턴"], "창")
	var user: Variant = t.world.ai_users.spawn_one()
	if t.check(user != null, "an AI user to hit"):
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
	var shown: Dictionary = t.resolved("트루 타겟")
	t.check(shown.duration_bounds[0] == shown.duration_bounds[1] and t.catalog.source523.duration_text(shown) == "%.1f초" % shown.duration_bounds[0] and t.catalog.source523.detail_text(shown, false).contains("상태 지속: %.1f초" % shown.duration_bounds[0]), "one length is shown as one number: " + t.catalog.source523.duration_text(shown))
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

## The monster's own physics step and the skill clock together.
func live(target: TwilightMonster, seconds: float) -> void:
	for i: int in int(ceilf(seconds * 10.0)):
		target._physics_step(0.1)
		t.skills.tick(0.1)

func held_buff(target: TwilightMonster, source: String) -> int:
	return int(t.skills.status.debuffs.get(target.get_instance_id(), {}).get("sources", {}).get(source, {}).get("buff_id", -1))

## 스태틱 필드 70671 and an equipment debuff are original debuffs too.
func original_debuffs_add_up() -> void:
	var ground = t.skills.progression.static_field
	var debuff: Dictionary = ground.spec(ground.EFFECT).debuff
	# 라그나로크 as it is cast; 썬더 스턴(미스틱) by its own stun row 70201.
	as_class("뇌신", ["스태틱 필드", "라그나로크"], "창")
	var mystic: Dictionary = t.catalog.source523.original_status_child(70201)
	for name: String in ["라그나로크", "썬더 스턴(미스틱)"]:
		var target := monster()
		var before: int = hit(target, "melee")
		var put_on := func() -> bool:
			var had: float = modifier(target, "source_melee_taken_pct")
			if name == "라그나로크": return cast_until(name, target, func() -> bool: return modifier(target, "source_melee_taken_pct") > had)
			return t.skills.status.set_source_debuff(target, "status:mystic", 5.0, mystic.modifiers, mystic.source_debuff)
		t.check(put_on.call(), "%s lands" % name)
		var own: float = modifier(target, "source_melee_taken_pct")
		var others: float = hit(target, "melee") / float(before) / (1.0 + own / 100.0)
		for i: int in 4: ground.weaken(target, debuff)
		near(modifier(target, "source_melee_taken_pct"), own + float(debuff.percent[2]), "%s %s%% + 스태틱 필드 3 stacks" % [name, own])
		near(hit(target, "melee") / float(before), (1.0 + (own + float(debuff.percent[2])) / 100.0) * others, "and a normal hit takes both")
		# The other order changes nothing.
		t.skills.status.clear()
		for i: int in 3: ground.weaken(target, debuff)
		t.check(put_on.call(), "%s lands on 스태틱 필드" % name)
		near(modifier(target, "source_melee_taken_pct"), own + float(debuff.percent[2]), "스태틱 필드 3 stacks + %s" % name)
	near(float(mystic.modifiers.source_melee_taken_pct), buff(70301, "AttackedMeleeDamageScale") / 10000.0, "70301")
	as_class("암흑기사", ["다크 스턴"], "한손검")
	var target := monster()
	var stun: Dictionary = t.resolved("다크 스턴")
	# 오시리스의 한손검 37394, a weapon proc debuff (55404).
	var equipment: Dictionary = preload("res://scripts/crafting/current523_equipment_spell_profiles.gd").profile(37394)
	if t.check(not equipment.is_empty() and float(stun.debuff.get("mr", 0)) < 0.0, "an equipment MR debuff and 다크 스턴's"):
		t.check(t.skills.status.set_native_equipment_modifiers(target, equipment, 10.0, equipment.modifiers, {}), "the equipment debuff is on")
		near(modifier(target, "mr"), float(equipment.modifiers.mr), "equipment MR")
		t.check(cast_until("다크 스턴", target, func() -> bool: return target.stun_remaining > 0), "다크 스턴 lands")
		near(modifier(target, "mr"), float(equipment.modifiers.mr) + float(stun.debuff.mr), "equipment + 다크 스턴 MR")
		t.skills.status.set_native_equipment_modifiers(target, equipment, 10.0, equipment.modifiers, {})
		near(modifier(target, "mr"), float(equipment.modifiers.mr) + float(stun.debuff.mr), "the same buff again is refreshed, not added")
	# A self-made debuff keeps the latest value.
	t.skills.status.clear()
	t.skills.status.set_modifiers(target, "own a", 5.0, {"ac":8})
	t.skills.status.set_modifiers(target, "own b", 5.0, {"ac":3})
	t.check(modifier(target, "ac") == 3, "self-made debuffs: the latest value")

func one_slow_at_a_time() -> void:
	as_class("마법사", ["슬로우"], "지팡이")
	var target := monster()
	var speed := func() -> float: return target.move_speed * target.source_523_speed_factor() / target.base_move_speed
	t.check(cast_until("슬로우", target, func() -> bool: return target.slow_remaining > 0), "슬로우 lands")
	var slow: float = buff(60842, "MoveSpeedDecrease") / 1000000.0
	var blind: float = buff(41621, "MoveSpeedDecrease") / 1000000.0
	near(speed.call(), 1.0 - slow, "슬로우 60842 alone")
	var shadow: Dictionary = t.catalog.source523.original_status_child(6641) # 쉐도우 블라인드
	t.check(int(shadow.source_debuff.group) == 511 and t.skills.status.set_source_debuff(target, "test", 5.0, shadow.modifiers, shadow.source_debuff), "41621 of the same BuffGroup 511")
	t.check(target.slow_remaining == 0.0, "ends the slow it replaces")
	near(speed.call(), 1.0 - blind, "41621 alone")
	t.pass_time(5.1)
	near(speed.call(), 1.0, "the full speed comes back")
	# Different groups: the stronger one alone.
	t.skills.status.set_source_debuff(target, "test", 5.0, {"source_move_decrease_pct":60.0}, {"buff_id":1, "group":1, "priority":0, "overlap":false})
	target.apply_slow(9.0, 0.8)
	near(speed.call(), 0.4, "a 60 % and a 20 % decrease: 60 %")
	target.apply_slow(9.0, 0.3)
	near(speed.call(), 0.3, "a 60 % and a 70 % decrease: 70 %")

## Magic or physical hits the active counter answers, until `count` of them.
func countered(target: TwilightMonster, kind: String, count: int, each: Callable) -> int:
	var seen: int = 0
	for i: int in count * 40:
		if seen >= count: break
		target.hp = target.max_hp
		if not t.skills.counter(target, kind, 100): continue
		seen += 1
		each.call()
	return seen

## 다크 미러 54422 / 67878 hold ReflectStunWithShield and ReflectFearWithShield
## alone: no row puts a new fear on the attacker, least of all for the 300 s of
## the buff. The counter's own chance and damage stay.
func dark_mirror_leaves_no_fear() -> void:
	for entry: Array in [[["다크 미러"], 34872, 54422, 0.2], [["다크 미러", "다크 미러(어벤져)"], 65618, 67878, 0.3]]:
		as_class("암흑기사", entry[0], "한손검")
		t.check(is_nan(spell(entry[1], "SpellDebuffMaxDuration")) and is_nan(spell(entry[1], "SpellHitProbabilityBase")) and buff(entry[2], "ReflectFearWithShield") > 0, "%d reflects, it has no debuff of its own" % entry[1])
		var skill: Dictionary = t.resolved("다크 미러")
		t.check(not skill.has("status") and not skill.has("status_chance") and not skill.has("counter_status"), "다크 미러 %d leaves no status" % entry[1])
		cast_full("다크 미러", null)
		near(float(t.world.active_skill_buffs.get("다크 미러", {}).get("remaining", 0)), spell(entry[1], "SpellBuffDuration"), "다크 미러 %d itself" % entry[1])
		var target := monster()
		t.success_rate("다크 미러 %d counters" % entry[1], entry[3], 1000, func() -> bool:
			target.hp = target.max_hp
			return t.skills.counter(target, "magic", 100))
		var hurt: Array = [0]
		var held: Array = [0]
		var seen: int = countered(target, "magic", 60, func() -> void:
			hurt[0] += int(target.max_hp - target.hp == maxi(1, int(t.world._effective_attack() * float(skill.counter_multiplier))))
			held[0] += int(not free_of_status(target)))
		t.check(seen == 60 and hurt[0] == 60 and held[0] == 0, "다크 미러 %d: %d counters, %d with its damage, %d with a status" % [entry[1], seen, hurt[0], held[0]])

## 패링: the slow of a counter is 87298's (3 s, 100 % within 30 and 80 %, 4 %p a
## level, half the speed), not one as long as the 32 s buff.
func parrying_slow() -> void:
	as_class("투사", ["패링"], "체인소드")
	var skill: Dictionary = t.resolved("패링")
	var slow: Dictionary = skill.get("counter_status", {})
	if not t.check(not slow.is_empty() and not skill.has("status"), "패링 keeps the slow apart from its buff"): return
	near(float(skill.counter_chance), 0.2, "패링 counter chance")
	near(float(slow.slow), 1.0 - buff(76598, "MoveSpeedDecrease") / 1000000.0, "패링 87298 slow")
	t.check(slow.duration_bounds == [spell(87298, "SpellDebuffMinDuration"), spell(87298, "SpellDebuffMaxDuration")], "패링 87298 length: %s" % [slow.duration_bounds])
	# What the data file holds without the pack is the same row.
	var held: Dictionary = t.record("패링").counter_status
	for key: String in ["status", "status_chance", "status_chance_base", "status_level_step", "status_chance_bounds", "slow", "duration"]: t.check(JSON.stringify(held.get(key)) == JSON.stringify(slow.get(key)), "패링 data %s: %s, rows %s" % [key, held.get(key), slow.get(key)])
	var target := monster()
	for difference: int in [-30, -15, -10, -5, 0, 10]: near(chance_at(slow, target, 80, 80 - difference), by_level(87298, difference), "패링 87298 at %+d levels" % difference)
	near(chance_at(slow, target, 80, 80), 0.8, "패링 stops at 80 %")
	near(chance_at(slow, target, 60, 90), 0.3, "패링 at least 30 %")
	t.world.level = 80
	target.monster_level = 90
	cast_full("패링", null)
	near(float(t.world.active_skill_buffs["패링"].remaining), 32.0, "패링 itself")
	var speed: float = target.move_speed
	t.success_rate("패링 slow at -10 levels", by_level(87298, -10), 200, func() -> bool:
		live(target, 3.2) # the last one is over
		if target.slow_remaining > 0.0: return false
		countered(target, "melee", 1, func() -> void: pass)
		return target.slow_remaining > 0.0)
	var longest_slow: Array = [0.0]
	countered(target, "melee", 40, func() -> void: longest_slow[0] = maxf(longest_slow[0], target.slow_remaining))
	near(longest_slow[0], spell(87298, "SpellDebuffMaxDuration"), "패링 slow seconds")
	near(target.move_speed / speed, 1.0 - buff(76598, "MoveSpeedDecrease") / 1000000.0, "패링 87298 movement")
	t.check(not target.is_stunned(), "no stun: 87308 belongs to the critical parry")
	live(target, 3.2)
	t.check(target.slow_remaining == 0.0 and is_equal_approx(target.move_speed, speed), "and it ends after 3 s")
	target.is_boss = true
	target.monster_level = 80
	countered(target, "ranged", 40, func() -> void: longest_slow[0] = target.slow_remaining if target.slow_remaining > 0.0 else longest_slow[0])
	near(longest_slow[0], 3.0 * float(t.skills.status.rules.boss_duration_factor), "패링 slow on a boss")
	counters_keep_their_length_to_themselves()

## No counter lends its buff's length to a status, alone or with every tier.
func counters_keep_their_length_to_themselves() -> void:
	var seen: Dictionary = {}
	# The counters of the data file too: source_invokes523 runs some of them as buffs.
	var profiles: Dictionary = t.catalog.read_json("reference_profiles523.json").skills
	for job: String in CLASS_WEAPONS:
		var own: Array = t.catalog.records.filter(func(r: Dictionary) -> bool: return job in r.get("classes", []))
		var names: Array = own.map(func(r: Dictionary) -> String: return str(r.name))
		for learned: Array in [[], names]:
			as_class(job, learned, CLASS_WEAPONS[job])
			for r: Dictionary in own:
				var skill: Dictionary = t.catalog.resolve(r)
				if not [skill, profiles.get(str(r.id), {}).get("runtime", {})].any(func(from: Dictionary) -> bool: return str(from.get("mode", "")) == "counter" or bool(from.get("reference_passive_counter", false))): continue
				seen[str(r.name)] = true
				t.check(not skill.has("status") and not skill.has("reference_debuff") and not bool(skill.get("reference_taunt", false)), "%s holds no status on the counter itself" % r.name)
				if skill.has("counter_status"): t.check(float(skill.counter_status.duration) < float(skill.duration), "%s: its own seconds" % r.name)
	t.check(seen.size() >= 10, "every counter is looked at: %s" % [seen.keys()])

## A learned tier runs the debuff rows of its own replacing spell, without the
## self-made numbers of its public patch.
func tier_patches_keep_the_original() -> void:
	as_class("신성검사", ["저지먼트", "저지먼트(디바인)"], "한손검")
	var target := monster()
	var before: Array = [hit(target, "melee"), hit(target, "melee", false)]
	var judgement: Dictionary = t.resolved("저지먼트")
	t.check(bool(judgement.get("reference_upgrade523", false)) and not judgement.has("reference_debuff") and int(judgement.source_kill_debuff.buff_id) == 93244, "저지먼트(디바인) runs on 118024's own debuff alone")
	t.check(cast_until("저지먼트", target, func() -> bool: return modifier(target, "source_melee_taken_pct") > 0), "저지먼트 lands")
	t.check(modifier(target, "taken") == 0.0, "no self-made increase on the target")
	var more: float = 1.0 + modifier(target, "source_melee_taken_pct") / 100.0
	near(more, 1.1, "저지먼트's original increase")
	near(hit(target, "melee") / float(before[0]), more, "a normal hit takes it once")
	near(hit(target, "melee", false) / float(before[1]), more, "a melee skill takes it once")
	as_class("군주", ["트루 타겟", "트루 타겟 (마스터)"], "한손검")
	target = monster()
	t.check(bool(t.resolved("트루 타겟").get("reference_upgrade523", false)), "트루 타겟 (마스터) is on")
	t.cast("트루 타겟", target)
	t.check(modifier(target, "reduction") == buff(53782, "DamageReduction"), "트루 타겟 (마스터) 33182: %s" % modifier(target, "reduction"))
	t.check(modifier(target, "source_melee_evasion") == buff(53782, "MeleeEvasion") and modifier(target, "ac") == 0 and modifier(target, "taken") == 0, "53782's evasion, no self-made AC or increase")
	near(modifier(target, "source_stun_resistance"), buff(53782, "SpecialResistance", 6) / 10000.0, "53782 stun resistance")
	near(modifier(target, "source_fear_resistance"), buff(53782, "SpecialResistance", 8) / 10000.0, "53782 fear resistance")
	t.pass_time(29.0)
	t.check(modifier(target, "reduction") != 0, "and still 30 s")
	as_class("다크엘프", ["아머 브레이크", "아머 브레이크 (데스티니)"], "이도류")
	target = monster()
	t.check(cast_until("아머 브레이크", target, func() -> bool: return modifier(target, "source_melee_taken_pct") > 0), "아머 브레이크 (데스티니) lands")
	near(modifier(target, "source_melee_taken_pct"), buff(67033, "AttackedMeleeDamageScaleForArmorBreak") / 10000.0, "아머 브레이크 (데스티니) 64133: 67033's increase")
	t.check(modifier(target, "taken") == 0.0 and modifier(target, "source_melee_evasion") == buff(67033, "MeleeEvasion") and modifier(target, "dg") == 0.0, "one increase, 67033's evasion")
	as_class("마검사", ["룬 스턴", "룬 스턴(에이스)"], "한손검")
	var stun: Dictionary = t.resolved("룬 스턴")
	t.check(is_equal_approx(stun.status_chance, spell(95132, "SpellHitProbabilityBase") / 1000000.0) and stun.duration_bounds == [spell(95132, "SpellDebuffMinDuration"), spell(95132, "SpellDebuffMaxDuration")], "룬 스턴(에이스) 95132: %s" % [stun.duration_bounds])

## [class, skill, weapon, status timer] of every control a skill puts on.
const CONTROLS: Array = [["기사", "쇼크 스턴", "양손검", "stun"], ["마검사", "댄싱 블레이드", "룬소드", "hold"], ["사신", "데스 핸드", "사이드", "fear"],
	["마법사", "사일런스", "지팡이", "silence"], ["다크엘프", "쉐도우 슬립", "이도류", "sleep"], ["마법사", "슬로우", "지팡이", "slow"], ["마법사", "셰이프 체인지", "지팡이", "poison"],
	["군주", "카이저", "한손검", "fear"]]

## The resolved record, or the child spell of it that carries the control.
func control_row(name: String) -> Dictionary:
	var skill: Dictionary = t.resolved(name)
	if skill.has("status"): return skill
	var child: Dictionary = skill.approx_child
	while not child.has("status"): child = child.next
	return child.merged({"status_chance":child.hit_chance, "duration_bounds":child.duration})

func free_of_status(target: TwilightMonster) -> bool:
	return not target.is_stunned() and not target.is_held() and not target.is_feared() and not target.is_silenced() and target.slow_remaining <= 0.0 and target.poison_remaining <= 0.0 \
		and target.move_speed == target.base_move_speed and target.source_523_speed_factor() == 1.0 and not target.source_option_cannot_see() and not t.skills.status.debuffs.has(target.get_instance_id())

## Each control ends by the monster's own clock, on a boss after 35 % of the
## time, and an immune monster never gets it.
func every_status_ends() -> void:
	var factor: float = float(t.skills.status.rules.boss_duration_factor)
	for boss: bool in [false, true]:
		for entry: Array in CONTROLS:
			as_class(entry[0], [entry[1]], entry[2])
			var target := monster()
			target.is_boss = boss
			var skill: Dictionary = control_row(entry[1])
			var timer: String = entry[3] + "_remaining"
			var label: String = ("boss " if boss else "") + entry[1]
			if not t.check(cast_until(entry[1], target, func() -> bool: return float(target.get(timer)) > 0.0, 400), "%s puts %s on" % [label, entry[3]]): continue
			var held: float = float(target.get(timer))
			var bounds: Array = skill.duration_bounds
			var scale: float = factor if boss else 1.0
			t.check(held <= float(bounds[1]) * scale + 0.001 and held >= float(bounds[0]) * scale - 0.001, "%s lasts %.2f s of %s x %s" % [label, held, bounds, scale])
			if held > 0.4:
				live(target, held - 0.3)
				t.check(float(target.get(timer)) > 0.0, "%s is still on shortly before" % label)
			live(target, 0.7)
			t.check(float(target.get(timer)) == 0.0, "%s ends by itself: %s left" % [label, target.get(timer)])
			live(target, 0.3)
			t.check(free_of_status(target), "%s leaves nothing behind" % label)
	for entry: Array in CONTROLS:
		as_class(entry[0], [entry[1]], entry[2])
		var target := monster()
		target.is_boss = true
		target.status_immunities = ["stun" if entry[3] == "sleep" else entry[3]]
		for i: int in 40: cast_full(entry[1], target)
		t.check(float(target.get(entry[3] + "_remaining")) == 0.0, "%s: an immune boss stays free" % entry[1])

func bosses_keep_their_rules() -> void:
	var chance_factor: float = float(t.skills.status.rules.boss_chance_factor)
	var time_factor: float = float(t.skills.status.rules.boss_duration_factor)
	for entry: Array in CONTROLS:
		as_class(entry[0], [entry[1]], entry[2])
		var target := monster()
		var skill: Dictionary = control_row(entry[1])
		var plain: float = t.skills.status.chance(skill, target, t.world)
		target.is_boss = true
		near(t.skills.status.chance(skill, target, t.world), plain * chance_factor, "%s boss chance" % entry[1])
	as_class("신성검사", ["세인트 스턴", "세인트 컨퓨즈"], "한손검")
	var target := monster()
	target.is_boss = true
	t.check(cast_until("세인트 스턴", target, func() -> bool: return target.stun_remaining > 0, 400), "세인트 스턴 on a boss")
	var stun: float = target.stun_remaining
	t.world.rng.seed = 5 # it has a magic hit roll of its own, about 5 % miss
	t.check(t.cast("세인트 컨퓨즈", target), "세인트 컨퓨즈 on the boss")
	near(target.stun_remaining - stun, spell(41531, "IncreaseDebuffDuration", 57971) * time_factor, "세인트 컨퓨즈 on a boss: the boss factor on its 2 s")
	live(target, target.stun_remaining + 0.2)
	t.check(not target.is_stunned(), "and it ends")

const CLASS_WEAPONS: Dictionary = {"기사":"양손검", "광전사":"도끼", "요정":"활", "군주":"한손검", "마법사":"지팡이", "투사":"체인소드", "암흑기사":"한손검",
	"총사":"라이플", "다크엘프":"이도류", "신성검사":"한손검", "사신":"사이드", "뇌신":"창", "마검사":"룬소드"}
const WEAPON_NAMES: Dictionary = {1:"한손검", 2:"도끼", 3:"활", 4:"창", 5:"지팡이", 6:"단검", 7:"양손검", 8:"이도류", 9:"크로우", 11:"체인소드", 34:"라이플", 54:"핸드캐논", 74:"바주카", 84:"사이드", 102:"룬소드"}
## The bullets 매지컬 샷 fires.
const GUNNER_CONTROLS: Array[String] = ["마법탄: 그랩", "마법탄: 호러", "마법탄: 스턴"]
const MAGIC_SHOT := "매지컬 샷"

func weapon_for(job: String, name: String) -> String:
	var types: Array = t.record(name).get("approx_weapon_types", [])
	for type: Variant in types:
		if WEAPON_NAMES.get(int(type), "") == CLASS_WEAPONS[job]: return CLASS_WEAPONS[job]
	return WEAPON_NAMES.get(int(types[0]), CLASS_WEAPONS[job]) if not types.is_empty() else CLASS_WEAPONS[job]

## Every debuff node a cast of this record can put on a target.
func debuff_nodes(skill: Dictionary) -> Array:
	var nodes: Array = [skill] if skill.has("status") or skill.has("source_debuff") or skill.has("reference_debuff") else []
	if skill.has("source_kill_debuff"): nodes.append(skill.source_kill_debuff)
	for key: String in ["approx_child", "approx_tail523"]:
		var child: Dictionary = skill.get(key, {})
		while not child.is_empty():
			if str(child.get("effect", "")) == "debuff": nodes.append(child)
			child = child.get("next", {})
	return nodes

func longest(nodes: Array) -> float:
	var seconds: float = 0.0
	for node: Dictionary in nodes:
		var bounds: Variant = node.get("duration_bounds", node.get("duration", 0.0))
		seconds = maxf(seconds, float(bounds[1]) if bounds is Array else float(bounds))
		if node.has("on_expire") and node.on_expire.has("child"): seconds += longest([node.on_expire.child])
	return seconds

func marked(target: TwilightMonster) -> bool: return target.taunt_remaining > 0.0 or target.bleed_remaining > 0.0 or not free_of_status(target)

func free_reuse() -> void:
	t.world.skill_cooldowns.clear()
	t.world.skill_global_cooldown = 0
	t.world.mp = 5000
	t.world.pending_attack.clear()
	t.world.player.cancel_attack()

func only_debuffs(skill: Dictionary) -> bool:
	if skill.has("approx_child"):
		var child: Dictionary = skill.approx_child
		while not child.is_empty():
			if str(child.get("effect", "")) != "debuff": return false
			child = child.get("next", {})
		return not skill.has("source_kill_debuff")
	return bool(skill.get("reference_debuff_only", false)) and skill.has("source_debuff") or (str(skill.mode) == "status" and not t.skills._has_status_damage(skill))

## The names of the class's own actives that leave something on a target.
func debuff_skills(job: String) -> Array:
	var names: Array = []
	for record: Dictionary in t.catalog.records:
		if job not in record.get("classes", []) or str(record.get("activation", "")) != "active" or str(record.name).contains("(맵 스킬)"): continue
		if not debuff_nodes(t.catalog.resolve(record)).is_empty() or str(record.name) in GUNNER_CONTROLS: names.append(str(record.name))
	return names

## Every debuff and control of the 13 classes, alone and with every tier
## learned, on a monster, a boss and an AI user: it ends by the target's own
## step within its longest row, and leaves nothing.
func every_class_frees_its_targets() -> void:
	var seen: Dictionary = {}
	var never: Array = []
	var waited: Array = []
	for job: String in CLASS_WEAPONS:
		as_class(job, [], CLASS_WEAPONS[job])
		var everything: Array = t.catalog.records.filter(func(record: Dictionary) -> bool: return job in record.get("classes", [])).map(func(record: Dictionary) -> String: return str(record.name))
		for full: bool in [false, true]:
			for name: String in debuff_skills(job):
				for kind: String in ["monster", "boss", "user"]:
					as_class(job, ([name] + everything) if full else ([name, MAGIC_SHOT] if name in GUNNER_CONTROLS else [name]), weapon_for(job, name))
					t.world.active_skill_buffs.clear()
					var target: TwilightMonster = monster() if kind != "user" else t.world.ai_users.spawn_one()
					if target == null: continue
					target.max_hp = 2000000000
					target.hp = target.max_hp
					target.is_boss = kind == "boss"
					var step := func(seconds: float) -> void:
						for i: int in int(roundf(seconds * 10.0)):
							t.world.hp = t.world._effective_max_hp()
							target.attack_cooldown = 9.0 # it may not kill the character of the suites after this one
							if kind == "user": target._physics_process(0.1)
							else: target._physics_step(0.1)
							t.skills.tick(0.1)
					var label: String = "%s %s%s on a %s" % [job, name, " (all learned)" if full else "", kind]
					var limit: float = longest(debuff_nodes(t.resolved(name)))
					# 매지컬 샷 picks its bullet by itself: the longest of the three rows.
					# With every tier learned a hit may also leave a proc's mark (썬더 마크 16 s).
					if full: limit = maxf(limit, 16.0)
					if name in GUNNER_CONTROLS: limit = [104681, 104691, 104701].map(func(id: int) -> float: return spell(id, "SpellDebuffMaxDuration")).max()
					var landed: bool = false
					for i: int in 60:
						target.global_position = t.world.player.global_position + Vector2(30, 0)
						t.skills.stages.clear()
						cast_full(MAGIC_SHOT if name in GUNNER_CONTROLS else name, target)
						landed = marked(target)
						if landed: break
						step.call(0.1)
					if not landed:
						never.append(label)
						if kind == "user": target.queue_free()
						continue
					seen[job] = int(seen.get(job, 0)) + 1
					# AUTO: a skill without a hit of its own waits while its debuff is on.
					var waits: bool = kind == "monster" and name not in GUNNER_CONTROLS and only_debuffs(t.resolved(name)) and not t.skills.is_area_cast(t.resolved(name))
					if waits:
						var own: Array = debuff_nodes(t.resolved(name)).filter(func(node: Dictionary) -> bool: return t.skills._child_allowed(node) and (node.has("buff_id") or node.has("source_debuff")))
						for i: int in 200:
							if own.all(func(node: Dictionary) -> bool: return t.skills.status.has_source_debuff(target, int(node.get("buff_id", node.get("source_debuff", {}).get("buff_id", 0))))): break
							cast_full(name, target)
						free_reuse()
						t.check(not t.skills.auto_wants(t.record(name), target), "%s: AUTO waits while it is on" % label)
						waited.append(name)
					var held: float = 0.0
					while marked(target) and held < 70.0:
						step.call(0.5)
						held += 0.5
					t.check(not marked(target) and (limit <= 0.0 or held <= limit + 1.5), "%s: free after %.1f s of %.1f" % [label, held, limit])
					if waits:
						free_reuse()
						t.check(t.skills.auto_wants(t.record(name), target), "%s: AUTO casts it again afterwards" % label)
					if kind == "user":
						t.world.ai_users.actors.clear()
						target.queue_free()
	t.evidence["debuffs that ended"] = seen
	t.evidence["never landed in 60"] = never
	t.evidence["AUTO waited"] = waited

## Two minutes of every control of the class (stun, sleep, hold, fear and the
## sight 쉐도우 블라인드 takes) on a boss as soon as its reuse ends: the boss is
## free most of the time.
func bosses_are_not_chained() -> void:
	for job: String in CLASS_WEAPONS:
		as_class(job, [], CLASS_WEAPONS[job])
		var learned: Array = t.catalog.records.filter(func(record: Dictionary) -> bool: return job in record.get("classes", [])).map(func(record: Dictionary) -> String: return str(record.name))
		as_class(job, learned, CLASS_WEAPONS[job])
		var used: Array = debuff_skills(job).filter(func(name: String) -> bool: return weapon_for(job, name) == CLASS_WEAPONS[job] and (name in GUNNER_CONTROLS or debuff_nodes(t.resolved(name)).any(func(node: Dictionary) -> bool: return str(node.get("status", "")) in ["stun", "hold", "fear"] or node.get("modifiers", {}).has("source_cannot_see"))))
		if job == "총사": used = [MAGIC_SHOT]
		var entry: Array = [job, used, CLASS_WEAPONS[job]]
		as_class(job, learned, CLASS_WEAPONS[job])
		t.world.skill_cooldowns.clear()
		t.world.skill_global_cooldown = 0
		var target := monster()
		target.is_boss = true
		t.world.rng.seed = 523
		var bound: int = 0
		var longest: int = 0
		var run_length: int = 0
		var blind: int = 0
		for step: int in 1200:
			for name: String in entry[1]:
				if t.reuse(name) > 0.0 or t.world.skill_global_cooldown > 0.0: continue
				t.world.hp = t.world._effective_max_hp()
				t.world.mp = 5000
				target.global_position = t.world.player.global_position + Vector2(30, 0)
				t.cast(name, target, true)
			live(target, 0.1)
			for name: Variant in t.world.skill_cooldowns.keys(): t.world.skill_cooldowns[name] = maxf(0.0, float(t.world.skill_cooldowns[name]) - 0.1)
			t.world.skill_global_cooldown = maxf(0.0, t.world.skill_global_cooldown - 0.1)
			if target.source_option_cannot_see(): blind += 1
			if target.is_stunned() or target.is_held() or target.is_feared() or target.source_option_cannot_see():
				bound += 1
				run_length += 1
				longest = maxi(longest, run_length)
			else: run_length = 0
		t.evidence["boss bound " + entry[0]] = [bound / 10.0, longest / 10.0, blind / 10.0]
		var immune := monster()
		immune.is_boss = true
		immune.status_immunities = ["stun", "hold", "fear", "silence", "poison", "slow", "dark"]
		for i: int in 30:
			for name: String in entry[1]: cast_full(name, immune)
		t.check(not immune.is_stunned() and not immune.is_held() and not immune.is_feared() and not immune.is_silenced() and not immune.source_option_cannot_see() and immune.source_523_speed_factor() == 1.0 and immune.taunt_remaining == 0.0 and immune.poison_remaining == 0.0, "%s: an immune boss is never bound" % entry[0])
		t.check(bound < 400, "%s: a boss is bound %.1f of 120 s, at most %.1f s at once" % [entry[0], bound / 10.0, longest / 10.0])
		live(target, 12.0)
		t.check(not target.is_stunned() and not target.is_held() and not target.is_feared() and not target.source_option_cannot_see(), "%s: free afterwards" % entry[0])
