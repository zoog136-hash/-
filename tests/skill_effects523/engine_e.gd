extends RefCounted
## Engine E: skill card / relic stages, areas and target limits, reference
## actives on their original rows, cast group changes and skill hit bonuses.
const JOB := "기사"
const DECK := 41
const CELL := 48.0
var t

func run(test) -> void:
	t = test
	stages()
	areas()
	child_areas()
	reference_rows()
	heals()
	chances()
	multi_shot()
	cast_groups()
	hit_rows()
	area_cost()

## The skill card of `spell` stands at `level` (0 clears every card).
func card(spell: int, level: int) -> void:
	t.world.skill_cards523.state.cards.clear()
	if level > 0:
		for row: Dictionary in t.SOURCE.related("BuffCard", "SpellClassID", spell):
			if int(row.BuffCardDeckID) == DECK: t.world.skill_cards523.state.cards[str(int(row.ID))] = {"level":level, "exp":0}
	t.world.skill_cards523.revision += 1

func spell(name: String) -> int: return int(t.catalog.source523.profiles[t.record(name).id].row.ID)

## The value of one bonus type at a stage: the row of the highest MinSpellLevel
## at or below it.
func row_value(owner: int, type: String, stage: int = 0, table: String = "SpellBonus", key: String = "SpellClassID", level: int = -1) -> float:
	var best: int = -1
	var value: float = 0.0
	for link: Dictionary in t.SOURCE.related(table, key, owner):
		var bonus: Dictionary = t.SOURCE.row("Bonus", int(link.BonusID))
		if str(t.SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name) != type or int(link.MinSpellLevel) > stage or int(link.MinSpellLevel) <= best: continue
		if level >= 0 and int(link.get("CharacterLevel", 0)) != level: continue
		best = int(link.MinSpellLevel)
		value = float(bonus.Value)
	return value

func suit(job: String, names: Array, weapon: String, level: int = 90) -> void:
	t.current_job = job
	t.arrange(names, weapon, level)

func near(a: float, b: float) -> bool: return absf(a - b) < 0.001

func stages() -> void:
	# Passive stat rows: 마이티 어택 66341 근거리 치명타 15 -> 16/18/20.
	suit("기사", ["마이티 어택"], "양손검")
	var base: float = t.catalog.stat("meleeCrit")
	for stage: int in [1, 2, 3]:
		card(spell("마이티 어택"), stage)
		t.check(near(t.catalog.stat("meleeCrit") - base, [0, 1, 3, 5][stage]), "마이티 어택 stage %d: %s over %s" % [stage, t.catalog.stat("meleeCrit"), base])
	card(0, 0)
	t.check(near(t.catalog.stat("meleeCrit"), base), "마이티 어택 back on its base row")
	# Level bracket rows are replaced in their own bracket (토탈 업, level 80: AC 8 -> 11).
	suit("총사", ["토탈 업"], "라이플")
	base = t.catalog.stat("def")
	card(spell("토탈 업"), 3)
	t.check(near(t.catalog.stat("def") - base, 3.0), "토탈 업 stage 3 replaces the level 80 row: %s -> %s" % [base, t.catalog.stat("def")])
	# A clan book aura outside the binding table (글로잉 오라 3단계 30941).
	suit("군주", [], "한손검")
	for aura: int in [377, 378, 30941]: t.catalog.learned["m523:spell:%d" % aura] = 1
	t.catalog.revision += 1
	base = t.catalog.stat("stunResistance")
	card(30941, 3)
	t.check(near(t.catalog.stat("stunResistance") - base, 3.0), "글로잉 오라 (3단계) stun resistance 10 -> 13: %s -> %s" % [base, t.catalog.stat("stunResistance")])
	# Damage, chance and duration of an active's own rows and of its child spells.
	for entry: Array in [["기사", "데몰리션", "양손검", 98831], ["기사", "블레이드 스턴", "양손검", 37871]]:
		suit(entry[0], [entry[1]], entry[2])
		card(spell(entry[1]), 2)
		t.check(near(t.resolved(entry[1]).approx_child.base, row_value(entry[3], "SpellDamageBase", 2)), "%s damage of stage 2" % entry[1])
	suit("다크엘프", ["쉐도우 슬립"], "크로우")
	card(6163, 3)
	t.check(near(t.resolved("쉐도우 슬립").approx_child.hit_chance, row_value(6163, "SpellHitProbabilityBase", 3) / 1000000.0), "쉐도우 슬립 chance of stage 3")
	# A stage row replaces the base row of a debuff; the stages are never summed.
	suit("다크엘프", ["쉐도우 블라인드"], "크로우")
	card(0, 0)
	t.check(t.resolved("쉐도우 블라인드").approx_child.modifiers.get("source_melee_hit", 0.0) == 0.0, "쉐도우 블라인드 lowers no accuracy before stage 1")
	card(6641, 2)
	t.check(near(t.resolved("쉐도우 블라인드").approx_child.modifiers.get("source_melee_hit", 0.0), row_value(41621, "MeleeHit", 2, "BuffBonus", "BuffClassID")), "쉐도우 블라인드 accuracy of stage 2")
	# A bound skill's child spell (하울 48551 -> 114342).
	suit("광전사", ["하울"], "도끼")
	card(48551, 3)
	t.check(int(t.resolved("하울").power) == int(row_value(114342, "SpellDamageBase", 3)), "하울 damage of stage 3: %s" % t.resolved("하울").power)
	suit("마법사", ["힐 올"], "지팡이")
	card(72, 3)
	t.check(int(t.resolved("힐 올").heal_dice.base) == int(row_value(72, "SpellDamageBase", 3)), "힐 올 base of stage 3")
	# Attack procs: the approximated ones and original_procs523 rows.
	suit("암흑기사", ["다크 임팩트"], "한손검")
	card(spell("다크 임팩트"), 3)
	t.check(near(t.catalog.approx_invoke_list()[0].chance, 0.14), "다크 임팩트 chance of stage 3")
	suit("마검사", ["샌드 스톰"], "양손검")
	card(spell("샌드 스톰"), 1)
	t.check(int(t.catalog.approx_invoke_list()[0].spell.base) == int(row_value(97122, "SpellDamageBase", 1)), "샌드 스톰 damage of stage 1")
	suit("투사", ["체인 플레임"], "체인소드")
	card(0, 0)
	t.catalog.stat("hp") # the catalog checks its signature before options() is read
	t.check(near(t.procs.options()[0].chance, 0.03), "체인 플레임 base chance")
	card(spell("체인 플레임"), 2)
	t.catalog.stat("hp")
	t.check(near(t.procs.options()[0].chance, 0.045), "체인 플레임 chance of stage 2: %s" % t.procs.options()[0].chance)
	suit("사신", ["데스 리퍼"], "사이드")
	card(spell("데스 리퍼"), 3)
	t.world.hp = 100
	t.skills.trigger("on_kill", null)
	t.check(int(t.world.hp) - 100 == int(row_value(65794, "KillNPCFixedDrainHP", 3, "BuffBonus", "BuffClassID")), "데스 리퍼 kill heal of stage 3: %d" % (int(t.world.hp) - 100))
	card(0, 0)

func weak(offset: Vector2) -> TwilightMonster:
	var monster: TwilightMonster = t.spawn(offset)
	monster.magic_resistance = 0
	monster.hp = 90000; monster.max_hp = 90000
	return monster

func hurt(list: Array) -> int: return list.filter(func(m: TwilightMonster) -> bool: return m.hp < m.max_hp).size()

func heal_up(list: Array) -> void:
	for m: TwilightMonster in list: m.hp = m.max_hp

## Presses until the target takes a hit (a spell can miss single victims).
func press(name: String, target: TwilightMonster, count: int = 6) -> void:
	for i: int in count: t.cast(name, target)

func areas() -> void:
	suit("마법사", ["파이어 볼", "콘 오브 콜드", "파이어스톰", "미티어 스트라이크"], "지팡이")
	var fire: Dictionary = t.resolved("파이어 볼")
	t.check(fire.shape == "target_circle" and fire.get("aimed_area523", false) and int(fire.targets) == 999, "파이어 볼 51 is an area around its target with no target limit")
	t.check(int(t.resolved("미티어 스트라이크").targets) == 999 and t.resolved("미티어 스트라이크").shape == "target_circle", "미티어 스트라이크 62 likewise")
	t.check(int(t.resolved("파이어스톰").targets) == 999 and t.resolved("파이어스톰").shape == "self_circle", "파이어스톰 47 stays around the caster, no target limit")
	var target: TwilightMonster = weak(Vector2(5.5 * 32.0, 0))
	var group: Array = []
	for i: int in 12: group.append(weak(Vector2(5.5 * 32.0 + (i % 4) * 12.0, (i / 4) * 12.0)))
	var behind: TwilightMonster = weak(Vector2(-60, 0))
	press("파이어 볼", target)
	t.check(target.hp < target.max_hp and hurt(group) == 12, "파이어 볼 strikes its target and all twelve around it: %d" % hurt(group))
	t.check(behind.hp == behind.max_hp, "and nothing beside the caster")
	var far: TwilightMonster = weak(Vector2(7.5 * 32.0, 0))
	var mp: int = t.world.mp
	t.check(not t.cast("파이어 볼", far) and t.world.mp == mp, "out of its 6 cells it is refused and pays nothing")
	heal_up([target, behind] + group)
	press("콘 오브 콜드", target)
	t.check(target.hp < target.max_hp and hurt(group) == 0 and t.resolved("콘 오브 콜드").shape == "single", "콘 오브 콜드 59 strikes its one target")
	t.check(t.resolved("콘 오브 콜드").element == "water", "콘 오브 콜드 element row")
	t.world._clear_monsters()
	suit("사신", ["헬 사이드"], "사이드")
	t.check(int(t.resolved("헬 사이드").targets) == 999, "헬 사이드 62974 names no limit")
	suit("광전사", ["토마호크"], "도끼")
	var axe: Dictionary = t.resolved("토마호크")
	t.check(axe.shape == "self_circle" and int(axe.targets) == int(row_value(115262, "SampleTargetMaxCount")) and near(axe.radius, 7 * CELL), "토마호크: 7 cells around the caster, 4 targets: %s %s" % [axe.shape, axe.targets])

func child_areas() -> void:
	suit("기사", ["데몰리션"], "양손검")
	var front: Array = [weak(Vector2(60, 0)), weak(Vector2(100, 30)), weak(Vector2(120, -40))]
	var side: TwilightMonster = weak(Vector2(0, 90))
	var away: TwilightMonster = weak(Vector2(190, 0))
	t.cast("데몰리션", front[0])
	t.check(hurt(front) == 3 and side.hp == side.max_hp and away.hp == away.max_hp, "데몰리션 98831: everyone within 3 cells and 90 degrees: %d" % hurt(front))
	t.world._clear_monsters()
	suit("군주", ["카이저"], "한손검")
	var main: TwilightMonster = weak(Vector2(100, 0))
	var others: Array = []
	for i: int in 5: others.append(weak(Vector2(120 + i * 8, 20)))
	var child: Dictionary = t.resolved("카이저").approx_child
	while not child.has("pc_area"): child = child.next
	t.check(child.pc_area.get("skip_target", false) and int(child.pc_area.limit) == 3, "카이저 87478 IncludeTargettingTarget false, limit 3")
	t.skills.approx_pc_area(t.record("카이저").id, child, main)
	t.check(main.hp == main.max_hp and hurt(others) == 3, "its area strikes three others and not the target again: %d" % hurt(others))
	t.world._clear_monsters()
	suit("마검사", ["샌드 스톰"], "양손검")
	var ring: Array = [weak(Vector2(40, 0)), weak(Vector2(-90, 0)), weak(Vector2(0, 130))]
	var outside: TwilightMonster = weak(Vector2(200, 0))
	t.skills.approx_pc_area(t.record("샌드 스톰").id, t.catalog.approx_invoke_list()[0].spell, ring[0])
	t.check(hurt(ring) == 3 and outside.hp == outside.max_hp, "샌드 스톰 97122 strikes everyone within 3 cells of the caster: %d" % hurt(ring))
	t.world._clear_monsters()

func reference_rows() -> void:
	suit("마법사", ["콜 라이트닝"], "지팡이")
	t.check(t.resolved("콜 라이트닝").element == "physical", "콜 라이트닝 58 has no element")
	suit("사신", ["제노사이드"], "사이드")
	var genocide: Dictionary = t.resolved("제노사이드")
	t.check(genocide.get("source523_weapon_attack", false) and near(genocide.range, t.world._current_attack_range_cells() * t.world.tile_size), "제노사이드 62624 is the weapon's attack at the weapon's range: %s" % genocide.range)
	suit("마검사", ["소닉 블레이드"], "양손검")
	t.check(not t.resolved("소닉 블레이드").has("reference_debuff"), "소닉 블레이드 leaves no invented debuff")
	suit("다크엘프", ["나이트메어"], "크로우")
	t.check(t.resolved("나이트메어").get("source523_weapon_attack", false), "나이트메어 101811 is a weapon attack per hit")
	suit("뇌신", ["썬더 플릭"], "창")
	t.check(t.resolved("썬더 플릭").get("source523_weapon_attack", false) and int(t.resolved("썬더 플릭").get("source_addition_hit", 0)) == 200, "썬더 플릭 107273 is a weapon attack with +200 accuracy")
	suit("마법사", ["디크리즈 웨이트", "메디테이션"], "지팡이")
	t.check(near(t.resolved("디크리즈 웨이트").stats.weight, row_value(21, "CarryPlus", 0, "BuffBonus", "BuffClassID") / 100.0), "디크리즈 웨이트 carries 180")
	t.check(t.cast("메디테이션") or true, "")
	t.world.mp = 10
	t.pass_time(10.0)
	t.check(t.world.mp == 10, "메디테이션 gives no MP between the recovery ticks: %d" % t.world.mp)
	t.world.source_item_regen_elapsed = 0.0
	t.world.inventory.clear() # under half of the weight limit
	var tick = preload("res://scripts/loot/patch523_passive_items.gd")
	t.world.active_skill_buffs.erase("메디테이션")
	tick.tick(t.world, 30.0)
	var plain: int = t.world.mp - 10
	t.cast("메디테이션")
	t.world.inventory.clear()
	t.world.mp = 10
	t.world.source_item_regen_elapsed = 0.0
	tick.tick(t.world, 30.0)
	t.check(t.world.mp - 10 - plain == int(row_value(253, "RegenMP", 0, "BuffBonus", "BuffClassID")), "메디테이션 adds RegenMP 5 per tick: %d over %d" % [t.world.mp - 10, plain])
	suit("요정", ["스트라이커 게일"], "활")
	t.check(near(t.resolved("스트라이커 게일").range, 10 * 32.0), "스트라이커 게일 reaches 10 cells with a bow: %s" % t.resolved("스트라이커 게일").range)
	suit("요정", ["스트라이커 게일"], "한손검")
	t.check(near(t.resolved("스트라이커 게일").range, 6 * 32.0), "and 6 without one")

func heals() -> void:
	suit("마법사", ["그레이터 힐", "힐 올", "풀 힐"], "지팡이")
	for entry: Array in [["그레이터 힐", 66], ["힐 올", 72], ["풀 힐", 47412]]:
		var dice: Dictionary = t.resolved(entry[0]).heal_dice
		var scale: float = 0.0
		for link: Dictionary in t.SOURCE.related("SpellBonus", "SpellClassID", entry[1]):
			var bonus: Dictionary = t.SOURCE.row("Bonus", int(link.BonusID))
			if str(t.SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name) == "HealIncreaseBySP": scale = float(bonus.Value) / 1000000.0
		t.check(near(dice.sp_scale, scale) and scale > 0.0 and int(dice.sp_class_id) == 3, "%s heals SP x %.1f" % [entry[0], scale])
	var undead: TwilightMonster = weak(Vector2(100, 0))
	undead.undead = true
	t.check(undead.is_undead(), "an undead target")
	t.world.mp = 1000
	t.world.hp = t.world._effective_max_hp()
	var struck: bool = false
	for i: int in 8:
		t.world.mp = 1000
		if t.cast("그레이터 힐", undead) and undead.hp < undead.max_hp: struck = true; break
	t.check(struck, "그레이터 힐 damages a selected undead even at full HP")
	t.check(t.world.mp <= 1000 - 30 + 5, "at the 571 row's MP 30: %d" % (1000 - t.world.mp))
	undead.hp = undead.max_hp
	t.world.hp = 10
	t.skills.cast(t.record("그레이터 힐"), false)
	t.world._clear_monsters()

func chances() -> void:
	suit("마법사", ["마나 드레인", "턴 언데드"], "지팡이")
	var victim: TwilightMonster = weak(Vector2(60, 0))
	t.success_rate("마나 드레인", row_value(348, "SpellHitProbabilityBase") / 1000000.0, 200, func() -> bool:
		victim.mp = 100
		t.world.mp = 100
		t.world.hp = t.world._effective_max_hp()
		t.cast("마나 드레인", victim)
		if victim.mp != 100 and victim.mp != 50: t.check(false, "마나 드레인 takes half of the target's MP: %d" % victim.mp)
		return victim.mp == 50)
	t.check(t.skills.status.modifier(victim, "mr") == 0.0, "마나 드레인 lowers no magic resistance")
	victim.undead = true
	t.check(near(t.skills.turn_undead_chance(t.resolved("턴 언데드"), victim), 0.3), "턴 언데드 81 base chance 30%%: %s" % t.skills.turn_undead_chance(t.resolved("턴 언데드"), victim))
	var skill: Dictionary = t.resolved("턴 언데드")
	var marked: int = 0
	for i: int in 200:
		t.skills.status.clear()
		t.skills._turn_undead_side_effect(skill, victim)
		if t.skills.status.modifier(victim, "source_melee_hit") == 8.0 and t.skills.status.modifier(victim, "ac") == 10.0: marked += 1
	t.check(absi(marked - 100) < 32, "half of the failures leave 버서커스: %d of 200" % marked)
	t.world._clear_monsters()

func multi_shot() -> void:
	suit("총사", ["멀티 샷"], "라이플")
	t.original_rows(t.record("멀티 샷").id)
	t.check(str(t.resolved("멀티 샷").mode) == "toggle_proc", "멀티 샷 17314 is an ON/OFF proc")
	var id: String = t.record("멀티 샷").id
	var target: TwilightMonster = weak(Vector2(200, 0))
	var beside: TwilightMonster = weak(Vector2(260, 40))
	t.world.inventory["정제석"] = 100000
	for on: bool in [false, true]:
		t.skills.toggles[id] = on
		heal_up([target, beside])
		var before: int = int(t.skills.event_counts.get("proc523:%s:0" % id, 0))
		for i: int in 300: t.procs.on_attack(target, {"attack_type":"ranged", "by_spell":false, "main_target":true}, {}, true)
		var fired: int = int(t.skills.event_counts.get("proc523:%s:0" % id, 0)) - before
		if on: t.check(absi(fired - 30) < 21 and beside.hp < beside.max_hp, "ON fires at 10%% around the target: %d of 300" % fired)
		else: t.check(fired == 0, "OFF fires nothing")
	t.skills.toggles.erase(id)
	t.world._clear_monsters()

func cast_groups() -> void:
	suit("마법사", ["파이어 볼", "매직 마스터"], "지팡이")
	t.world.active_skill_buffs.erase("매직 마스터")
	t.check(near(t.resolved("파이어 볼").cooldown, float(t.SOURCE.row("SpellClass", 51).CastDelay) / 1000.0), "파이어 볼 without 매직 마스터: its own CastDelay %s" % t.resolved("파이어 볼").cooldown)
	t.cast("매직 마스터")
	t.check(t.world.active_skill_buffs.has("매직 마스터") and near(t.resolved("파이어 볼").cooldown, 0.4), "with 매직 마스터 running: 0.4 s, %s" % t.resolved("파이어 볼").cooldown)
	t.world.active_skill_buffs.erase("매직 마스터")
	t.check(near(t.resolved("파이어 볼").cooldown, 0.5), "and back when it ends")

func hit_rows() -> void:
	suit("마검사", ["룬 버스트"], "양손검")
	var skill: Dictionary = t.resolved("룬 버스트")
	t.check(str(skill.attack_type) == "melee" and int(skill.get("source_addition_hit", 0)) == int(row_value(95542, "SpellPhysicalDamageAdditionHit")) and near(skill.get("source_ignore_dodge", 0.0), 1.0), "룬 버스트 95542: melee, +200 accuracy, passes evasion")
	var victim: TwilightMonster = weak(Vector2(60, 0))
	t.skills.status.set_modifiers(victim, "test", 30.0, {"dg":400})
	var plain: Dictionary = skill.duplicate()
	plain.erase("source_ignore_dodge")
	plain.erase("source_addition_hit")
	t.check(t.skills.hit_chance(skill, victim) > t.skills.hit_chance(plain, victim), "the rows raise its hit chance: %s > %s" % [t.skills.hit_chance(skill, victim), t.skills.hit_chance(plain, victim)])
	t.world._clear_monsters()

## Cost of one area hit with and without the former limit (CPU of this machine).
func area_cost() -> void:
	suit("마법사", ["파이어스톰"], "지팡이")
	for count: int in [8, 20, 40]:
		var crowd: Array = []
		for i: int in count: crowd.append(weak(Vector2(20 + (i % 8) * 12, (i / 8) * 14 - 30)))
		var skill: Dictionary = t.resolved("파이어스톰")
		for limit: int in [8, 999]:
			skill["targets"] = limit
			var started: int = Time.get_ticks_usec()
			for i: int in 10: t.skills.impact(skill, null, -1, Vector2.RIGHT, true)
			t.evidence["area %d monsters limit %d ms" % [count, limit]] = snappedf((Time.get_ticks_usec() - started) / 10000.0, 0.01)
		t.world._clear_monsters()
