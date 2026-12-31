extends RefCounted
## 썬더 그랩, 브레스 스턴 and 아수라 on the effect spells their condition nodes
## run: 122872, 64961 (임팩트), 123682 and 123542, every number read from them;
## the critical parry of 패링 (InvokeOption 15378 -> 87898 -> 87308 -> 87298).
const JOB := "투사"
const GRAB := "썬더 그랩"
const IMPACT := "썬더 그랩(임팩트)"
const BREATH := "브레스 스턴"
const ASURA := "아수라"
const ASURA_HOLD := 76188
const PARRY := "패링"
const CRITICAL := {"melee":[15378, 15488], "ranged":[15428, 15478]}
var t
var b: RefCounted

func run(test) -> void:
	t = test
	b = preload("res://tests/skill_effects523/engine_b.gd").new()
	b.t = t
	grab()
	breath()
	asura_and_monsters()
	asura_and_users()
	critical_parry()
	critical_parry_on_a_boss()
	heart_seeker()
	all_awakenings()
	runaway()
	runaway_by_asura()
	chain_grab()
	chain_pull()
	dragon_books()
	parry_rows()

func learn(names: Array) -> void: t.arrange(names, "체인소드")

## A monster of the caster's own level, with this resistance against `kind`.
func foe(kind: String = "", resistance: int = 0, below: int = 0) -> TwilightMonster:
	var actor: TwilightMonster = b.monster()
	actor.monster_level = int(t.world.level) - below
	if not kind.is_empty(): actor.set(kind + "_resistance", resistance)
	return actor

## The control rows of `spell` in the resolved skill, and its chance by level,
## resistance and boss.
func control(name: String, spell: int, kind: String, axis: int) -> Dictionary:
	var skill: Dictionary = t.resolved(name)
	var base: float = b.spell(spell, "SpellHitProbabilityBase") / 1000000.0
	var top: float = b.spell(spell, "SpellHitProbabilityMax") / 1000000.0
	var low: float = b.spell(spell, "SpellHitProbabilityMin")
	low = 0.0 if is_nan(low) else low / 1000000.0
	var step: float = b.spell(spell, "SpellHitProbabilityMultiplier") / 100.0
	b.near(float(skill.status_chance), base, name + " chance")
	b.near(float(skill.get("status_level_step", 0.0)), step, name + " by level")
	t.check(skill.get("duration_bounds", []) == [b.spell(spell, "SpellDebuffMinDuration"), b.spell(spell, "SpellDebuffMaxDuration")], "%s lasts %s" % [name, skill.get("duration_bounds")])
	b.near(float(skill.range), float(b.SOURCE.row("SpellClass", spell).CastRange) * 32.0, name + " range")
	t.check(str(skill.status) == kind and int(b.spell(spell, "SpecialResistanceTypeID")) == axis, "%s: %s meets its own resistance" % [name, kind])
	var ignored: float = b.spell(spell, "IgnoreSpecialResistance", axis)
	ignored = 0.0 if is_nan(ignored) else ignored / 10000.0
	var odds := func(target: TwilightMonster) -> float: return t.skills.status.chance(skill, target, t.world)
	b.near(odds.call(foe()), base, name + " at the same level")
	b.near(odds.call(foe("", 0, -4)), base - 4.0 * step, name + " four levels above")
	b.near(odds.call(foe("", 0, -60)), low, name + " far above")
	b.near(odds.call(foe("", 0, 60)), top, name + " far below")
	b.near(odds.call(foe(kind, 50)), base * (1.0 - (50.0 - ignored) / 100.0), name + " against resistance 50")
	var boss: TwilightMonster = foe()
	boss.is_boss = true
	b.near(odds.call(boss), base * float(t.skills.status.rules.boss_chance_factor), name + " on a boss")
	boss.status_immunities = [kind]
	t.check(not t.skills.status.can_affect(skill, boss), name + ": an immune boss stays immune")
	t.check(skill.has("stages523") == not is_nan(b.spell(spell, "SuccessChangeSpellClassID")) and str(skill.desc).contains("다시 누르면") == skill.has("stages523") and not str(skill.desc).contains("추정") and str(skill.desc).contains("%d%% 확률" % roundi(base * 100.0)), "%s says what it does: %s" % [name, skill.desc])
	return skill

func binds(name: String, target: TwilightMonster, base: float, timer: String) -> void:
	t.world.rng.seed = 523
	t.success_rate(name + " at the same level", base, 400, func() -> bool:
		target.set(timer, 0.0)
		b.cast_full(name, target)
		return float(target.get(timer)) > 0.0)

## 122872 and 64961 state no damage: the hold alone, as before (the record's
## own power 40 was never dealt).
func grab() -> void:
	learn([GRAB])
	control(GRAB, 122872, "hold", 7)
	var target: TwilightMonster = foe()
	var whole: int = target.hp
	binds(GRAB, target, b.spell(122872, "SpellHitProbabilityBase") / 1000000.0, "hold_remaining")
	t.check(target.hp == whole and is_nan(b.spell(122872, "SpellDamageBase")), "썬더 그랩 does no damage")
	auto_where_it_can_hold(GRAB, 122872)
	learn([GRAB, IMPACT])
	control(GRAB, 64961, "hold", 7)
	auto_where_it_can_hold(GRAB, 64961)
	target = foe("", 0, 60)
	whole = target.hp
	t.check(b.cast_until(GRAB, target, func() -> bool: return target.is_held()), "썬더 그랩(임팩트) holds")
	t.check(target.hp == whole and is_nan(b.spell(64961, "SpellDamageBase")), "and does no damage")
	t.check(int(t.skills.stages[str(t.record(GRAB).id)].skill.stage_spell523) == 64911, "and opens its chain grab")
	t.skills.stages.clear()
	taken(target, 52962, GRAB)
	b.live(target, 7.0)
	t.check(not target.is_held() and t.skills.received_damage(1000, target, "melee") == 1000, "the hold and its damage rows end together")
	for child: Node in t.world.monsters_root.get_children(): child.free()
	# At a target it strikes from where the caster stands.
	target = t.spawn(Vector2(150, 0))
	t.world.player.global_position = t.ground
	t.check(b.cast_until(GRAB, target, func() -> bool: return target.is_held()) and t.world.player.global_position == t.ground, "held from afar, nobody moves")
	target.free()
	# Without one: "'체인소드 마스터리' 습득 시 ... '체인 액션' 이동" (RequiredBuffClassID 63583).
	t.world.selected_monster = null
	t.check(not t.cast(GRAB) and t.world.player.global_position == t.ground, "without a target and the mastery it is not used")
	learn([GRAB, IMPACT, "체인소드 마스터리"])
	var moved: float = 0.0
	for way: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		t.world.player.global_position = t.ground
		t.world.player.motion.direction = way
		if t.cast(GRAB): moved = t.ground.distance_to(t.world.player.global_position); break
	b.near(moved, float(b.SOURCE.row("SpellClass", int(b.spell(29152, "NoTargetTransformSpellClassID"))).CastRange) * 32.0, "without a target it still dashes forward")

## No Min row: the chance is 0 from `base / step` levels above on. AUTO spends
## nothing there; a cast by hand is still taken.
func auto_where_it_can_hold(name: String, spell: int) -> void:
	var gap: int = ceili(b.spell(spell, "SpellHitProbabilityBase") / 10000.0 / b.spell(spell, "SpellHitProbabilityMultiplier"))
	var skill: Dictionary = t.resolved(name)
	for item: String in skill.items: t.world.inventory[item] = 1000
	for above: int in [0, gap - 1, gap, gap + 4]:
		b.free_reuse()
		var target: TwilightMonster = foe("", 0, -above)
		t.check((t.skills.status.chance(skill, target, t.world) > 0.0) == (above < gap), "%s %d levels above: the chance" % [name, above])
		t.check(t.skills.auto_wants(t.record(name), target) == (above < gap), "AUTO casts %s (%d) %d levels above: %s" % [name, spell, above, above < gap])
	t.check(t.cast(name, foe("", 0, -gap)), "%s by hand on a target it cannot hold" % name)

## AttackedMelee / DarkDamageScale and CannotTeleport of `buff` on the target.
func taken(target: TwilightMonster, buff: int, name: String) -> void:
	for kind: Array in [["melee", "AttackedMeleeDamageScale"], ["dark", "AttackedDarkDamageScale"]]:
		b.near(t.skills.received_damage(1000, target, kind[0]), 1000.0 * (1.0 + b.buff(buff, kind[1]) / 1000000.0), "%s: %s damage taken" % [name, kind[0]])
	t.check(t.skills.received_damage(1000, target, "ranged") == 1000, name + ": no more from arrows")
	t.check(b.buff(buff, "CannotTeleport") == 1.0 and target.source_equipment_modifier("source_cannot_teleport") > 0.0, name + ": no teleport")

func breath() -> void:
	learn([BREATH])
	var skill: Dictionary = control(BREATH, 123682, "stun", 6)
	var dice: Dictionary = skill.get("source_damage_dice", {})
	t.check([int(skill.power), int(dice.get("number", 0)), int(dice.get("sides", 0)), bool(skill.get("source523_weapon_based", false)), str(skill.attack_type)]
		== [int(b.spell(123682, "SpellDamageBase")), int(b.spell(123682, "SpellDamageDiceNumber")), int(b.spell(123682, "SpellDamageDiceSpotCount")), b.spell(123682, "SpellWeaponBasedDamage") == 1.0, "melee"], "브레스 스턴: a weapon hit with its base and dice")
	var target: TwilightMonster = foe()
	var least: int = 1 << 30
	for i: int in 100:
		var before: int = target.hp
		target.stun_remaining = 0.0
		t.skills.status.clear()
		b.cast_full(BREATH, target)
		if target.hp < before: least = mini(least, before - target.hp)
	t.evidence["브레스 스턴 least hit"] = least
	t.check(least >= int(skill.power) + int(dice.get("number", 0)) and least < 1 << 30, "a hit is more than %d: %d" % [int(skill.power), least])
	binds(BREATH, target, b.spell(123682, "SpellHitProbabilityBase") / 1000000.0, "stun_remaining")
	t.check(b.cast_until(BREATH, target, func() -> bool: return target.stun_remaining > 0.0), "브레스 스턴 stuns")
	taken(target, 61891, BREATH)
	t.check(b.buff(61891, "CannotUseItem") == 1.0 and target.source_equipment_modifier("source_cannot_use_item") > 0.0 and str(skill.desc).contains("아이템 사용 불가"), "브레스 스턴: no items, and its text says so")
	b.free_reuse()
	t.world.inventory["명예 코인"] = 1000
	t.check(not t.skills.auto_wants(t.record(BREATH), target), "AUTO spends no 명예 코인 on a stunned target")
	b.live(target, 7.0)
	t.check(not target.is_stunned() and t.skills.received_damage(1000, target, "melee") == 1000, "the stun ends")
	t.check(t.skills.auto_wants(t.record(BREATH), target), "then AUTO casts it again")
	target.status_immunities = ["stun"]
	t.check(not t.skills.auto_wants(t.record(BREATH), target), "nor on an immune one, though it would do damage")
	target = foe()
	t.skills.status.set_modifiers(target, "test", 1000.0, {"source_melee_evasion":10000.0})
	var seen: Array = [0, 0]
	for i: int in 200:
		var before: int = target.hp
		target.stun_remaining = 0.0
		b.cast_full(BREATH, target)
		seen[0] += int(target.hp < before)
		seen[1] += int(target.hp == before and target.is_stunned())
	t.evidence["브레스 스턴 against evasion, hits and stuns without one"] = seen
	t.check(b.spell(123682, "IgnoreAttackResult") == 1.0 and seen[0] < 40 and seen[1] > 110, "a missed hit still decides the stun: %s" % [seen])
	learn([BREATH, GRAB, IMPACT])
	var both: TwilightMonster = foe("", 0, 60)
	t.check(b.cast_until(GRAB, both, func() -> bool: return both.is_held()) and b.cast_until(BREATH, both, func() -> bool: return both.stun_remaining > 0.0), "held and stunned")
	b.near(t.skills.received_damage(1000, both, "melee"), 1000.0 * (1.0 + (b.buff(52962, "AttackedMeleeDamageScale") + b.buff(61891, "AttackedMeleeDamageScale")) / 1000000.0), "their BuffGroups differ: both raise the melee damage")

func strike(others: Array) -> Array:
	b.free_reuse()
	t.world.active_skill_buffs.clear()
	return t.lost(others, func() -> void: t.check(t.cast(ASURA) and t.world.active_skill_buffs.has(ASURA), "아수라 is cast"))

func drain_of(target: TwilightMonster) -> int:
	return clampi(int(target.max_hp * b.buff(ASURA_HOLD, "PoisonDamageByMaxHP") / 1000000.0), int(b.buff(ASURA_HOLD, "MinPoisonDamage")), int(b.buff(ASURA_HOLD, "MaxPoisonDamage")))

## 123542 on monsters, as every area for enemy users: four of them, its damage,
## the hold and each second of it a share of their HP for the caster.
func asura_and_monsters() -> void:
	learn([ASURA])
	for item: String in t.resolved(ASURA).items: t.world.inventory[item] = 1000
	t.check(not t.skills.auto_wants(t.record(ASURA)), "AUTO waits for an enemy within its reach")
	var far: TwilightMonster = b.monster(Vector2(200, 0))
	t.check(not t.skills.auto_wants(t.record(ASURA), far), "and within the weapon's, as for every area strike")
	far.free()
	var least: int = int(b.spell(123542, "SpellDamageBase") + b.spell(123542, "SpellDamageDiceNumber"))
	var most: int = int(b.spell(123542, "SpellDamageBase") + b.spell(123542, "SpellDamageDiceNumber") * b.spell(123542, "SpellDamageDiceSpotCount"))
	var near: Array = [foe(), foe(), foe(), foe(), foe()]
	b.free_reuse()
	for item: String in t.resolved(ASURA).items: t.world.inventory[item] = 1000
	t.check(t.skills.auto_wants(t.record(ASURA), near[0]), "and casts it beside one")
	t.world.rng.seed = 523
	var hits: Array = []
	var held: int = 0
	for i: int in 60:
		t.skills.status.clear()
		for one: TwilightMonster in near: one.hold_remaining = 0.0
		var seen: Array = strike(near).filter(func(lost: int) -> bool: return lost > 0)
		if seen.size() > 4: hits.append(-1)
		hits.append_array(seen)
		held += near.filter(func(one: TwilightMonster) -> bool: return one.is_held()).size()
	if not t.check(hits.size() > 200, "아수라 strikes monsters: %d hits" % hits.size()): return
	t.evidence["아수라 on monsters: hits, held"] = [hits.size(), held, hits.reduce(func(sum: int, lost: int) -> int: return sum + lost, 0) / hits.size()]
	var above: int = hits.filter(func(lost: int) -> bool: return lost > most).size() # criticals
	t.check(hits.min() >= least and above < hits.size() / 5, "%d~%d on at most four monsters: %d~%d, %d hits, %d above" % [least, most, hits.min(), hits.max(), hits.size(), above])
	t.check(absf(held - hits.size() * b.spell(123542, "SpellHitProbabilityBase") / 1000000.0) < 5.0 * sqrt(hits.size() * 0.09) + 1.0, "held at 90 %%: %d of %d" % [held, hits.size()])
	t.check(t.world.active_skill_buffs[ASURA].skill_stats == {"stunResistance":20.0, "fearResistance":20.0}, "the caster's own buff is 97302: %s" % [t.world.active_skill_buffs[ASURA].skill_stats])
	t.check(str(t.resolved(ASURA).desc).contains("적 4명") and not str(t.resolved(ASURA).desc).contains("추정"), "says whom it holds: %s" % t.resolved(ASURA).desc)
	for one: TwilightMonster in near: one.free()
	for size: int in [1000, 20000, 1000000]:
		var one: TwilightMonster = foe()
		one.max_hp = size
		one.hp = size
		for i: int in 40:
			if one.is_held(): break
			one.hp = size
			strike([one])
		var seconds: float = one.hold_remaining
		one.hp = size
		t.world.hp = 1
		t.skills.tick(1.0)
		t.check(size - one.hp == drain_of(one) and t.world.hp == mini(t.world._effective_max_hp(), 1 + drain_of(one)), "%d HP: %d a second to the caster, %d" % [size, drain_of(one), size - one.hp])
		one.hp = size
		b.live(one, 6.0)
		t.check((one.dead or not one.is_held()) and t.skills._drains.is_empty() and size - maxi(one.hp, 0) <= drain_of(one) * int(seconds), "%d HP: nothing after the hold" % size)
		if is_instance_valid(one): one.free()
	var boss: TwilightMonster = foe()
	boss.is_boss = true
	var node: Dictionary = t.resolved(ASURA).approx_pc_area_after_buff.parts[0].nodes[-1]
	b.near(t.skills.status.chance(node.merged({"status_chance":node.hit_chance}), boss, t.world), b.spell(123542, "SpellHitProbabilityBase") / 1000000.0 * float(t.skills.status.rules.boss_chance_factor), "아수라 on a boss")
	boss.status_immunities = ["hold"]
	for i: int in 20: strike([boss])
	var whole: int = boss.hp
	t.skills.tick(1.0)
	t.check(not boss.is_held() and boss.hp == whole, "an immune boss is neither held nor drained")
	boss.free()

func user(offset: Vector2) -> TwilightMonster:
	var actor: TwilightMonster = b.monster(offset)
	actor.monster_level = int(t.world.level)
	actor.set_meta("is_player_combatant", true)
	return actor

## 123542: four enemy users within six cells, the chosen one first.
func asura_and_users() -> void:
	learn([ASURA])
	var row: Dictionary = b.SOURCE.row("SpellClass", 123542)
	var reach: float = float(row.TargetAreaRadius) * 48.0
	var close: Array = [40.0, 60.0, 80.0, 100.0, 120.0].map(func(at: float) -> TwilightMonster: return user(Vector2(at, 0)))
	var out: TwilightMonster = user(Vector2(-reach - 8.0, 0))
	var hits: Array = [0, 0, 0, 0, 0, 0]
	var held: int = 0
	t.world.rng.seed = 523
	for i: int in 60:
		t.skills.status.clear()
		for one: TwilightMonster in close: one.hold_remaining = 0.0
		t.world.selected_monster = close[4]
		b.free_reuse()
		t.world.active_skill_buffs.clear()
		t.world.inventory["명예 코인"] = 1000
		var before: Array = (close + [out]).map(func(one: TwilightMonster) -> int: return one.hp)
		t.skills.cast(t.record(ASURA), true)
		for index: int in 6: hits[index] += int((close + [out])[index].hp < before[index])
		held += close.filter(func(one: TwilightMonster) -> bool: return one.is_held()).size()
	t.evidence["아수라 on five users and one outside"] = [hits, held]
	t.check(hits[3] == 0 and hits[5] == 0 and [0, 1, 2, 4].all(func(index: int) -> bool: return hits[index] > 0), "%d users, the chosen one among them, none beyond %d cells: %s" % [int(row.TargetLimitCount), int(row.TargetAreaRadius), hits])
	var node: Dictionary = t.resolved(ASURA).approx_pc_area_after_buff.parts[0].nodes[-1]
	b.near(float(node.hit_chance), b.spell(123542, "SpellHitProbabilityBase") / 1000000.0, "아수라 chance")
	b.near(float(node.resist_ignore), b.spell(123542, "IgnoreSpecialResistance", 7) / 10000.0, "아수라 resistance ignored")
	t.check(node.duration == [b.spell(123542, "SpellDebuffMinDuration"), b.spell(123542, "SpellDebuffMaxDuration")] and node.status_chance_bounds == [0.1, 0.99], "아수라 %s seconds, %s" % [node.duration, node.status_chance_bounds])
	# A real enemy user, and one who is no enemy.
	learn([ASURA])
	var ai = b.ai_user(Vector2(40, 0))
	if ai == null: return
	ai.monster_level = int(t.world.level) - 20
	for i: int in 20:
		b.free_reuse(); t.world.active_skill_buffs.clear(); t.world.inventory["명예 코인"] = 1000
		if t.world.ai_users.excluded_from_nearest(ai): t.skills.cast(t.record(ASURA), true)
	if t.world.ai_users.excluded_from_nearest(ai): t.check(ai.hp == ai.max_hp and not ai.is_held(), "a user who is no enemy is left alone")
	t.world.ai_users.on_player_hits_ai(ai)
	t.check(not t.world.ai_users.excluded_from_nearest(ai), "an enemy user")
	for i: int in 40:
		if ai.is_held(): break
		b.free_reuse(); t.world.active_skill_buffs.clear(); t.world.inventory["명예 코인"] = 1000
		t.skills.cast(t.record(ASURA), true)
	if t.check(ai.is_held() and ai.source_equipment_modifier("source_cannot_teleport") > 0.0, "is held and does not teleport"):
		ai.damage_reduction = 0
		ai.pvp_reduction = 0
		t.world.active_skill_buffs.clear()
		var seconds: float = ai.hold_remaining
		var before: int = ai.hp
		t.world.hp = 1
		t.skills.tick(1.0)
		var drained: int = before - ai.hp
		t.check(drained == int(b.buff(ASURA_HOLD, "MaxPoisonDamage")), "3%% of 1,000,000 a second is at most %d: %d" % [int(b.buff(ASURA_HOLD, "MaxPoisonDamage")), drained])
		t.check(t.world.hp == mini(t.world._effective_max_hp(), 1 + drained), "the caster takes all of it: %d" % t.world.hp)
		for i: int in 100: ai._tick_hold(0.1); t.skills.tick(0.1)
		var after: int = ai.hp
		t.check(not ai.is_held() and t.skills._drains.is_empty() and before - after <= drained * int(seconds), "it ends with the hold after %.1f s: %d" % [seconds, before - after])
	b.leave(ai)
	t.world.ai_users.state.purple.clear()

## Parries of `kind` until `count` of them, criticals told from the others by
## the option's own count: [parries, criticals].
func parries(target: TwilightMonster, kind: String, count: int, each: Callable) -> Array:
	var seen: Array = [0, 0]
	var key: String = "invoke:%d" % CRITICAL[kind][0]
	for i: int in count * 20:
		if seen[0] >= count: break
		target.hp = target.max_hp
		var before: int = int(t.skills.event_counts.get(key, 0))
		if not t.skills.counter(target, kind, 100): continue
		var critical: bool = int(t.skills.event_counts.get(key, 0)) > before
		seen[0] += 1
		seen[1] += int(critical)
		each.call(critical)
	return seen

func slowed(target: TwilightMonster) -> bool: return target.source_523_speed_factor() < 1.0

func parrying() -> void:
	learn([PARRY])
	b.cast_full(PARRY, null)

## The evasion itself (20 %) and the 0.8 of its answer have no original row and
## stay. 10 % of the evasions run 87898: a weapon hit and 200, then 87308 stuns
## for 1 to 2 s, then 87298 slows for 3 s. Another evasion leaves nothing.
func critical_parry() -> void:
	parrying()
	t.check(str(t.resolved(PARRY).desc).contains("%d%% 확률" % roundi(float(b.SOURCE.row("InvokeOption", 15378).Param1) / 10000.0)), "패링 says so: %s" % t.resolved(PARRY).desc)
	for kind: String in CRITICAL:
		for option: int in CRITICAL[kind]: t.check(int(b.SOURCE.row("InvokeOption", option).Param1) == 100000 and int(b.SOURCE.row("InvokeOption", option).Param2) == 87898, "%d runs 87898 at 10 %%" % option)
	var nodes: Array = t.catalog.source523.invoke_rows.nodes(87898)
	t.check(nodes.map(func(node: Dictionary) -> int: return int(node.spell_id)) == [87898, 87308, 87298], "damage, stun, slow in their order")
	var target: TwilightMonster = foe()
	target.defense_value = 0
	t.world.rng.seed = 523
	t.success_rate("패링 evasion", 0.2, 1000, func() -> bool: return t.skills.counter(target, "melee", 100))
	var answer: int = maxi(1, int(t.world._effective_attack() * float(t.resolved(PARRY).counter_multiplier)))
	for kind: String in CRITICAL:
		var stuns: Array = []
		var wrong: Array = [0, 0]
		var least: Array = [1 << 30]
		var slows: Array = [0]
		var seen: Array = parries(target, kind, 1200, func(critical: bool) -> void:
			var hurt: int = target.max_hp - target.hp
			if critical:
				least[0] = mini(least[0], hurt - answer)
				stuns.append(target.stun_remaining)
				slows[0] += int(slowed(target))
				b.live(target, 3.3)
				wrong[1] += int(not b.free_of_status(target))
			else: wrong[0] += int(hurt != answer or not b.free_of_status(target)))
		t.evidence["패링 critical " + kind] = [seen, least, slows]
		t.check(seen[0] == 1200 and absf(seen[1] - 120.0) < 42.0, "%s: 10 %% of the evasions are critical: %s" % [kind, seen])
		t.check(wrong[0] == 0, "%s: an ordinary evasion answers with its own damage alone" % kind)
		t.check(least[0] > int(b.spell(87898, "SpellDamageBase")), "%s: a weapon hit on top of 200: %d" % [kind, least[0]])
		t.check(stuns.min() >= b.spell(87308, "SpellDebuffMinDuration") and stuns.max() <= b.spell(87308, "SpellDebuffMaxDuration") and stuns.max() - stuns.min() > 0.5, "%s: 87308 stuns every time, %.2f to %.2f s" % [kind, stuns.min(), stuns.max()])
		t.check(absf(slows[0] - seen[1] * b.by_level(87298, 0)) < 5.0 * sqrt(seen[1] * 0.16) + 1.0, "%s: 87298 slows at its 80 %%: %d of %d" % [kind, slows[0], seen[1]])
		t.check(wrong[1] == 0, "%s: all of it is over after 3.3 s" % kind)
	var slow: Dictionary = nodes[-1]
	for difference: int in [-30, -15, -10, -5, 0, 10]: b.near(t.skills.status.row_chance(slow, float(slow.hit_chance), foe("", 0, difference), t.world), b.by_level(87298, difference), "87298 at %+d levels" % difference)
	b.near(float(slow.modifiers.source_move_decrease_pct), b.buff(76598, "MoveSpeedDecrease") / 10000.0, "87298 halves the speed")
	t.check(slow.duration == [3.0, 3.0], "87298 for 3 s: %s" % [slow.duration])
	var none: Callable = func(_critical: bool) -> void: pass
	target.dead = true
	t.check(parries(target, "melee", 20, none) == [0, 0], "nothing of a dead attacker")
	target.dead = false
	t.world.active_skill_buffs.clear()
	t.check(parries(target, "melee", 20, none) == [0, 0], "nor without the buff")
	# An enemy user meets the same rows.
	parrying()
	var ai = b.ai_user(Vector2(40, 0))
	if ai == null: return
	ai.monster_level = int(t.world.level)
	ai.potions = 1000
	var stunned: Array = [0]
	var drank: Array = [0, 0]
	var met: Array = parries(ai, "melee", 200, func(critical: bool) -> void:
		if not critical: return
		stunned[0] += int(ai.is_stunned() and ai.source_equipment_modifier("source_cannot_teleport") > 0.0)
		ai.potion_cooldown = 0.0
		drank[0] += int(ai.drink_potion())
		t.skills.status.clear()
		ai.stun_remaining = 0.0
		drank[1] += int(ai.drink_potion()))
	t.check(met[1] > 5 and stunned[0] == met[1], "an AI user is stunned too, and cannot teleport: %s" % [met])
	t.check(drank == [0, met[1]], "76228: no potion while it is stunned, one after: %s" % [drank])
	b.leave(ai)

func critical_parry_on_a_boss() -> void:
	parrying()
	var rules: Dictionary = t.skills.status.rules
	var boss: TwilightMonster = foe()
	boss.is_boss = true
	var stuns: Array = []
	var seen: Array = parries(boss, "melee", 2000, func(critical: bool) -> void:
		if critical and boss.stun_remaining > 0.0: stuns.append(boss.stun_remaining)
		boss.stun_remaining = 0.0)
	t.evidence["패링 critical on a boss"] = [seen, stuns.size()]
	t.check(absf(stuns.size() - seen[1] * float(rules.boss_chance_factor)) < 5.0 * sqrt(seen[1] * 0.23) + 1.0, "a boss is stunned at %d %%: %d of %d" % [roundi(float(rules.boss_chance_factor) * 100.0), stuns.size(), seen[1]])
	t.check(not stuns.is_empty() and stuns.max() <= 2.0 * float(rules.boss_duration_factor) + 0.001, "and for %.2f s at most" % (2.0 * float(rules.boss_duration_factor)))
	var immune: TwilightMonster = foe()
	immune.status_immunities = ["stun"]
	var held: Array = [0, 0]
	seen = parries(immune, "melee", 600, func(critical: bool) -> void:
		held[0] += int(immune.is_stunned())
		held[1] += int(critical and slowed(immune)))
	t.check(held[0] == 0 and seen[1] > 20 and held[1] > 0, "an immune one never, it is only slowed: %s of %s" % [held, seen])

## 하트 시커 86758 (AmmoClassID, no damage row): one hit of the worn chain sword.
func heart_seeker() -> void:
	learn(["하트 시커"])
	var target: TwilightMonster = t.spawn(Vector2(100, 0))
	var plain: float = 0.0
	var dealt: float = 0.0
	var landed: int = 0
	var rounds: int = 400
	for i: int in rounds:
		target.hp = target.max_hp
		target.global_position = t.ground + Vector2(100, 0)
		plain += int(t.world._normal_hit_damage_roll(target, "melee", {}, -1).damage)
		t.cast("하트 시커", target)
		if target.hp < target.max_hp: landed += 1
		dealt += target.max_hp - target.hp
	t.evidence["heart seeker"] = [snappedf(plain / rounds, 0.1), snappedf(dealt / maxi(1, landed), 0.1), landed]
	t.check(landed > rounds * 0.5 and absf(dealt / maxi(1, landed) - plain / rounds) < 0.12 * plain / rounds, "하트 시커 deals one weapon hit: %s" % [t.evidence["heart seeker"]])
	target.free()

## ActivateAllMasterSpellGroup of 아우라키아 (BuffClass 67651): the four awakenings
## at once; without it only the chosen dragon's.
func all_awakenings() -> void:
	const FOUR: Array = ["각성(안타라스)", "각성(파푸리온)", "각성(린드비오르)", "각성(발라카스)"]
	var conversion = t.world.spell_group_conversion
	var kept: Dictionary = conversion.state.duplicate(true)
	var enabled := func() -> Array: return FOUR.filter(func(name: String) -> bool: return t.catalog.enabled(t.record(name)))
	for chosen: String in ["", FOUR[1]]:
		var group: int = int(conversion.members[conversion._resolve_source_id(t.record(chosen), true)].SpellGroupID) if not chosen.is_empty() else 0
		conversion.state.classes.erase(JOB)
		if group > 0: conversion.state.classes[JOB] = {"group":group, "count":0}
		learn(FOUR)
		t.check(enabled.call() == ([] if chosen.is_empty() else [chosen]), "only the chosen one: %s" % [enabled.call()])
		learn(FOUR + ["아우라키아"])
		t.check(enabled.call() == FOUR, "아우라키아 uses all four: %s" % [enabled.call()])
	conversion.state = kept
	t.catalog.revision += 1

## 폭주: 87058 by the grade of the chain sword (warrior_runaway523.json, 추정),
## for its 6 s 포우 슬레이어 87088/87108/123412 and 드래곤 스턴 one cell farther.
func runaway() -> void:
	const POUR := "포우 슬레이어"
	const IMPACTS := "포우 슬레이어(임팩트)"
	var world = t.world
	var run: RefCounted = t.skills.runaway
	var hit: Dictionary = {"attack_type":"melee", "by_spell":false, "main_target":true}
	for case: Array in [[[POUR], 87058, 122992, 87088], [[POUR, IMPACTS], 87058, 64163, 87108], [[POUR, IMPACTS, "할파스"], 122972, 123142, 123412]]:
		learn(case[0] + ["드래곤 스턴"])
		grade("영웅")
		var record: Dictionary = t.record(POUR)
		var enemy = foe()
		var calm: Dictionary = t.skills.progression.repeat_skill(record)
		var reach: int = world._current_attack_range_cells()
		var ignored: float = world._damage_reduction_ignore_percent("melee")
		t.check(int(calm.get("source_transformed_effect_id", 122992)) == case[2], "%s runs %d" % [case[0][-1], case[2]])
		var far: float = t.skills.auto_range(t.record("드래곤 스턴"))
		world.skill_cooldowns[POUR] = 2.0
		var buff: String = run.NAME
		for i: int in 5000:
			enemy.hp = enemy.max_hp
			t.skills.approx_attack_spells(enemy, hit)
			if world.active_skill_buffs.has(buff): break
		var held: Dictionary = world.active_skill_buffs.get(buff, {})
		t.check(int(held.get("source_buff_class_id", 0)) == int(b.spell(case[1], "BuffClassID")) and float(held.get("remaining", 0)) == b.spell(case[1], "SpellBuffDuration"), "%s: %d for 6 s: %s" % [case[0][-1], case[1], held])
		var icon: Dictionary = preload("res://scripts/ui/source523_skill_buff_images.gd").describe_buff(held, "OnIconID", t.catalog.source523, record)
		t.check(icon.get("texture") is Texture2D and int(b.SOURCE.row("BuffClass", int(held.get("source_buff_class_id", 0))).OnIconID) > 0, "with its own icon: %s" % icon.get("status"))
		t.check(not world.skill_cooldowns.has(POUR) and is_equal_approx(float(world.skill_cooldowns.get("invoke_spell:87058", 0)), 5.5), "its reuse is over, and 폭주 waits 5.5 s")
		var wild: Dictionary = t.skills.progression.repeat_skill(record)
		t.check(int(wild.source_transformed_effect_id) == case[3] and is_equal_approx(float(wild.cooldown), float(b.SOURCE.row("SpellClass", case[3]).CastDelay) / 1000.0), "now %d, every %s s" % [case[3], wild.cooldown])
		t.evidence["폭주 " + str(case[0][-1])] = [[calm.cooldown, calm.source523_cast_buff.additional, calm.hits], [wild.cooldown, wild.source523_cast_buff.additional, wild.hits]]
		t.check(int(wild.source523_cast_buff.additional) > int(calm.source523_cast_buff.additional), "with more damage: %s" % [t.evidence["폭주 " + str(case[0][-1])]])
		t.check(world._current_attack_range_cells() == reach + 2 and world._damage_reduction_ignore_percent("melee") == ignored + 5.0, "영웅: two cells farther and 5 %% ignored: %d, %s" % [world._current_attack_range_cells(), world._damage_reduction_ignore_percent("melee")])
		t.check(t.skills.auto_range(t.record("드래곤 스턴")) == far + 32.0, "드래곤 스턴 one cell farther")
		# A load within the 6 s: the buff comes back alone, its swaps from its BuffClass.
		run._read_buff = 0
		run._swaps.clear()
		run._reach.clear()
		t.check(run.effect(case[2]) == case[3] and run.farther(t.resolved("드래곤 스턴")) == 32.0, "the same after a load")
		# Another chain sword, then another weapon, within the 6 s.
		grade("신화")
		t.check(world._current_attack_range_cells() == reach + 3, "a 신화 one: three cells")
		t.held = "한손검"
		t.catalog.revision += 1
		world.equipped_items["weapon"] = t.weapon()
		t.check(world._damage_reduction_ignore_percent("melee") == ignored and run.effect(case[2]) == case[2] and run.farther(t.resolved("드래곤 스턴")) == 0.0, "nothing with a sword")
		t.held = "체인소드"
		grade("영웅")
		world._tick_skill_buffs(6.1)
		t.check(not run.active() and world._current_attack_range_cells() == reach and int(t.skills.progression.repeat_skill(record).get("source_transformed_effect_id", 122992)) == case[2], "after 6 s all is as before")
	# How often, by grade; a spell's hit and another weapon never start it.
	learn([POUR])
	for name: String in ["일반", "영웅", "유일"]:
		grade(name)
		t.skills.invokes.begin("hit", "")
		var option: Array = t.skills.invokes.peek("spell").filter(func(invoke: Dictionary) -> bool: return int(invoke.option_id) == 15348)
		t.check(option.size() == 1 and is_equal_approx(float(option[0].chance), float(run.rules()[name].chance)) and not bool(option[0].by_spell), "%s: %s" % [name, option.map(func(invoke: Dictionary) -> float: return invoke.chance)])
	var started: int = 0
	var enemy = foe()
	t.skills.event_counts.erase("runaway523")
	for i: int in 4000:
		world.skill_cooldowns.erase("invoke_spell:87058")
		t.skills.approx_attack_spells(enemy, hit)
	started = int(t.skills.event_counts.get("runaway523", 0))
	t.evidence["폭주 starts in 4000 attacks, 유일"] = started
	t.check(absf(started - 140.0) < 47.0, "3.5 %%: %d of 4000" % started)
	for id: int in [1587478, 1587488, 1587498, 1587508, 1587518, 1587528, 2341378]:
		var row: Dictionary = b.SOURCE.row("Bonus", id)
		var owner: Array = run.rules().values().filter(func(entry: Dictionary) -> bool: return int(entry.bonus[0]) == id)
		t.check(int(row.BonusApplicationTargetID) == 15348 and is_equal_approx(float(owner[0].chance), float(row.Value) / 1000000.0) and int(owner[0].range_cells) == int(b.SOURCE.row("Bonus", int(owner[0].bonus[1])).Value) and is_equal_approx(float(owner[0].reduction_ignore_percent), float(b.SOURCE.row("Bonus", int(owner[0].bonus[2])).Value) / 10000.0), "the original values of %d" % id)
	world.active_skill_buffs.clear()

## A dragon's book of another awakening says which one it needs and which is held.
func dragon_books() -> void:
	const BOOK := preload("res://scripts/loot/patch523_skill_book.gd")
	learn([])
	var groups: Object = t.world.spell_group_conversion
	var spell: int = 0
	for id: int in groups.members:
		if int(groups.members[id].SpellGroupID) == 418 and t.SOURCE.related("SpellLearnLimit", "SpellClassID", id).any(func(row: Dictionary) -> bool: return int(row.ClassID) == t.world.BASE508.source_class_id("투사") and row.IsTutorialSpell == false): spell = id; break
	if not t.check(spell > 0, "a 파푸리온 spell of the 투사"): return
	var spec: Dictionary = {"spell_class_id":spell, "source_spell_group_mastery_required":true, "source_spell_class":t.SOURCE.row("SpellClass", spell), "source_learn_limits":t.SOURCE.related("SpellLearnLimit", "SpellClassID", spell)}
	var kept: Dictionary = groups.state.duplicate(true)
	groups.state.classes["투사"] = {"group":428, "count":0}
	var said: String = BOOK.player_refusal(t.world, spec)
	groups.state = kept
	t.evidence["dragon book"] = said
	t.check(said.contains("파푸리온의 용언 · 현재 안타라스") and said.contains("각성"), "the refusal names the dragons: " + said)

func grade(name: String) -> void:
	t.world.equipped_items["weapon"] = t.weapon().merged({"grade":name})
	t.catalog.revision += 1

## 아수라 starts it at once, resets 포우 슬레이어, and holds stun and fear off by 20 %.
func runaway_by_asura() -> void:
	learn(["포우 슬레이어", ASURA])
	grade("전설")
	var enemy = foe()
	var behind = t.spawn(Vector2(-300, 0))
	behind.aggro_remaining = 9.0
	t.world.skill_cooldowns["포우 슬레이어"] = 2.0
	var before: Array = [t.skills.stat("stunResistance"), t.skills.stat("fearResistance"), t.skills.stat("atk")]
	t.check(t.cast(ASURA, enemy, true) and t.skills.runaway.active() and not t.world.skill_cooldowns.has("포우 슬레이어"), "아수라 87888: 폭주 at once")
	t.check(behind.aggro_remaining == 0.0, "whoever was after the caster lets go")
	t.check([t.skills.stat("stunResistance"), t.skills.stat("fearResistance"), t.skills.stat("atk")] == [before[0] + 20.0, before[1] + 20.0, before[2]], "97302: stun and fear resistance 20 %")
	t.check(float(t.world.active_skill_buffs[ASURA].remaining) == b.spell(123762, "SpellBuffDuration"), "for 6 s")
	t.world.active_skill_buffs.clear()

## 체인 그랩: 66753 after 브레스 스턴, 64911 / 124072 after 썬더 그랩(임팩트): the
## next press within 3 s draws the target one cell before the caster.
func chain_grab() -> void:
	for case: Array in [[[BREATH], BREATH, 123682], [[GRAB, IMPACT], GRAB, 64961]]:
		learn(case[0])
		var name: String = case[1]
		var id: String = str(t.record(name).id)
		var target: TwilightMonster = foe("", 0, 60) # held or stunned nearly always
		var opened: Array = [0, 0, 0, 0]
		for kind: String in ["", "immune"]:
			if kind == "immune": target.status_immunities = ["stun", "hold"]
			for i: int in 300:
				t.skills.status.clear()
				target.stun_remaining = 0.0
				target.hold_remaining = 0.0
				t.skills.stages.clear()
				b.cast_full(name, target)
				var landed: bool = target.is_stunned() or target.is_held()
				opened[0 if landed else 2] += 1
				if t.skills.stages.has(id):
					opened[1 if landed else 3] += 1
					var next: int = int(t.skills.stages[id].skill.stage_spell523)
					if next != int(b.spell(case[2], ("Success" if landed else "Fail") + "ChangeSpellClassID")): t.check(false, "%s opens %d" % [name, next]); return
		t.evidence["체인 그랩 after " + name] = opened
		t.check(opened[0] > 200 and opened[1] == opened[0] and absf(opened[3] / float(opened[2]) - b.spell(case[2], "FailChangeSpellProbability") / 1000000.0) < 0.1, "always after a success, 40 %% after a failure: %s" % [opened])
		target.free()
		target = foe("", 0, 60)
		target.global_position = t.ground + Vector2(200, 0)
		t.world.player.global_position = t.ground
		t.skills.stages.clear()
		t.check(b.cast_until(name, target, func() -> bool: return t.skills.stages.has(id)), name + " opens it from afar")
		var row: Dictionary = b.SOURCE.row("SpellClass", int(t.skills.stages[id].skill.stage_spell523))
		t.check(is_equal_approx(float(t.skills.stages[id].left), float(row.CastDelay) / 1000.0) and bool(t.skills.stages[id].by_hand) and t.skills.stage_skill(t.record(name), true).is_empty(), "for 3 s, and AUTO leaves it alone")
		t.world.selected_monster = null
		target.global_position = t.ground + Vector2(900, 0)
		t.check(not t.cast(name) and t.world.player.global_position == t.ground and t.skills.stages.has(id), "not without a target, and nobody dashes")
		t.world.inventory["명예 코인"] = 200
		t.world.hp = 1000
		t.world.skill_global_cooldown = 0.0
		target.global_position = t.ground + Vector2(200, 0)
		t.check(t.cast(name, target, true), "pressed again")
		t.check(target.global_position.distance_to(t.world.player.global_position) < 40.0 and t.world.hp == 1000 - int(row.HPCost) and 200 - int(t.world.inventory["명예 코인"]) == int(row.SpellMaterialItemAmount) and not t.skills.stages.has(id), "it stands before the caster for %d HP and %d 명예 코인: %.0f px" % [row.HPCost, row.SpellMaterialItemAmount, target.global_position.distance_to(t.world.player.global_position)])
		# A field boss is not drawn: the press says so and takes nothing.
		target.global_position = t.ground + Vector2(60, 0)
		target.field_boss_presentation = true
		t.skills.stages.clear()
		if t.check(b.cast_until(name, target, func() -> bool: return t.skills.stages.has(id)), name + " opens it on a boss"):
			t.world.inventory["명예 코인"] = 200
			t.world.hp = 1000
			t.world.skill_global_cooldown = 0.0
			target.global_position = t.ground + Vector2(200, 0)
			t.check(not t.cast(name, target, true) and target.global_position == t.ground + Vector2(200, 0) and t.world.hp == 1000 and int(t.world.inventory["명예 코인"]) == 200, "a field boss stays, free of charge: " + t.world.hud.message_label.text)
			t.check(t.world.hud.message_label.text == "보스는 끌어올 수 없습니다", "and says why")
		target.free()
	learn([GRAB])
	var plain: TwilightMonster = foe()
	for i: int in 30: b.cast_full(GRAB, plain)
	t.check(t.skills.stages.is_empty(), "썬더 그랩 alone has none")

## 체인소드 마스터리(임팩트) ON 97092: every 4 s an attack draws the monsters 3 to
## 6 cells away.
func chain_pull() -> void:
	const NAME := "체인소드 마스터리 (임팩트)"
	learn(["체인소드 마스터리", NAME])
	t.world.player.global_position = t.ground
	var record: Dictionary = t.record(NAME)
	var id: String = str(record.id)
	t.check(t.world._current_attack_range_cells() == 4 and t.skills.stat("meleeHit") > 0.0 and record.has("switch523") and not t.skills.original_procs.is_on(id), "the mastery counts, the pull starts OFF")
	var struck = t.spawn(Vector2(40, 0))
	var crowd: Array = []
	for i: int in 6: crowd.append(t.spawn(Vector2.from_angle(TAU * i / 6.0) * (180.0 + 15.0 * i)))
	var inside = t.spawn(Vector2(0, 100))
	var beyond = t.spawn(Vector2(0, 320))
	var boss = t.spawn(Vector2(-160, 10))
	boss.is_boss = true
	var field_boss = t.spawn(Vector2(-160, -10))
	field_boss.field_boss_presentation = true
	var rooted = t.spawn(Vector2(-160, 30))
	rooted.source_host_stationary = true
	var places: Array = crowd.map(func(actor) -> Vector2: return actor.global_position)
	t.attack(struck)
	t.check(crowd.map(func(actor) -> Vector2: return actor.global_position) == places, "OFF nothing moves")
	t.check(t.skills.cast(record, true) and t.skills.original_procs.is_on(id), "switched ON: %s" % t.world.hud.message_label.text)
	var stays: Array = [inside, beyond, boss, field_boss, rooted]
	var kept: Array = stays.map(func(actor) -> Vector2: return actor.global_position)
	# SiegeTargetKind NoOne: nobody is drawn in a siege.
	var siege: Object = t.world.ai_users.siege
	siege.run = {"test":true}
	t.skills.original_procs._pull_in(t.skills.original_procs.options().filter(func(option: Dictionary) -> bool: return option.has("pull"))[0].pull)
	siege.run = {}
	t.check(crowd.map(func(actor) -> Vector2: return actor.global_position) == places, "nothing moves in a siege")
	for i: int in 40:
		t.attack(struck)
		if float(t.world.skill_cooldowns.get("proc523:" + id + ":0", 0)) > 0.0: break
	var pulled: Array = crowd.filter(func(actor) -> bool: return actor.global_position.distance_to(t.ground) < 40.0)
	t.evidence["체인소드 마스터리(임팩트) pulls"] = pulled.size()
	t.check(pulled.size() == 4 and pulled.all(func(actor) -> bool: return actor.hp == actor.max_hp - 1), "the four nearest, for one point: %d" % pulled.size())
	t.check(stays.map(func(actor) -> Vector2: return actor.global_position) == kept, "not one within 3 cells, beyond 6, a boss, a field boss, or one that cannot move")
	t.check(is_equal_approx(float(t.world.skill_cooldowns["proc523:" + id + ":0"]), float(b.SOURCE.row("SpellClass", 123962).CastDelay) / 1000.0), "again after 4 s")
	t.skills.toggles.clear()

## 패링: BuffClass 76308 while it is learned, 75868 while it is on.
func parry_rows() -> void:
	learn([PARRY])
	var read := func() -> Array: return ["stunResistance", "holdResistance", "fearResistance", "ignoreDamageMotion", "slowResistPct"].map(func(key: String) -> float: return t.skills.stat(key))
	t.check(read.call() == [b.buff(76308, "SpecialResistance", 6) / 10000.0, 0.0, 0.0, 0.0, 0.0], "learned: %s" % [read.call()])
	t.check(t.cast(PARRY), "패링 is on")
	t.check(read.call() == [(b.buff(76308, "SpecialResistance", 6) + b.buff(75868, "SpecialResistance", 6)) / 10000.0, b.buff(75868, "SpecialResistance", 7) / 10000.0, b.buff(75868, "SpecialResistance", 8) / 10000.0, b.buff(75868, "IgnoreDamageMotionDelay"), b.buff(75868, "IgnorePercentOfMoveSpeedDecrease") / 10000.0], "on: %s" % [read.call()])
	t.world.active_skill_buffs.clear()
