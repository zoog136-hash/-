extends RefCounted
## Common spells and 기사 타운트 on their original rows: where an area lies, what
## a heal adds for SP, how far 텔레포트 and 타운트 reach. Expectations come from
## the rows.
const JOB := "요정"
var t

func run(suite) -> void:
	t = suite
	areas()
	cone()
	elements()
	heals()
	detection()
	teleport()
	taunt()
	turn_undead()
	mana_drain()
	remove_curse()

func row(id: int) -> Dictionary: return t.SOURCE.row("SpellClass", id)

func job(name: String, skills: Array, weapon: String) -> void:
	t.current_job = name
	t.arrange(skills, weapon)

## TargettingType 2 with a radius: around the target, not around the caster.
func areas() -> void:
	for entry: Array in [["요정", "파이어 볼", 51], ["요정", "프로즌 클라우드", 1133], ["마법사", "미티어 스트라이크", 62]]:
		job(entry[0], [entry[1]], "지팡이" if entry[0] == "마법사" else "활")
		var skill: Dictionary = t.resolved(entry[1])
		var source: Dictionary = row(entry[2])
		t.check(int(source.TargettingTypeID) == 2 and float(skill.radius) == int(source.TargetAreaRadius) * 48.0 and float(skill.range) == int(source.CastRange) * 32.0 and skill.shape == "target_circle", "%s: %s cells around its target, cast from %s" % [entry[1], source.TargetAreaRadius, source.CastRange])
		var far: float = float(skill.range) - 8.0
		var target = t.spawn(Vector2(far, 0))
		var beside = t.spawn(Vector2(far + 40.0, 0))
		var behind = t.spawn(Vector2(-60, 0))
		var out = t.spawn(Vector2(far + float(skill.radius) + 40.0, 0))
		var lost: Array = [0, 0, 0, 0]
		for i: int in 10:
			var once: Array = t.lost([target, beside, behind, out], func() -> void: t.cast(entry[1], target))
			for k: int in 4: lost[k] += once[k]
		var near: bool = behind.global_position.distance_to(target.global_position) <= float(skill.radius)
		t.check(lost[0] > 0 and lost[1] > 0 and (lost[2] > 0) == near and lost[3] == 0, "%s hits its target and the one beside it, not those out of its circle: %s" % [entry[1], lost])
		for actor in [target, beside, behind, out]: actor.free()
		t.world.mp = 3000
		t.check(not t.cast(entry[1]) and t.world.mp == 3000, entry[1] + " without a target costs nothing")

func cone() -> void:
	job("요정", ["콘 오브 콜드"], "활")
	t.check(int(row(59).TargettingTypeID) == 2 and int(row(59).TargetAreaRadius) == 0, "59 names one target and no radius")
	var crowd: Array = []
	for i: int in 6: crowd.append(t.spawn(Vector2(60 + i * 10, 0)))
	var struck: Array = [0, 0]
	for i: int in 10:
		var lost: Array = t.lost(crowd, func() -> void: t.cast("콘 오브 콜드", crowd[3]))
		struck[0] += int(lost[3] > 0)
		struck[1] += lost.filter(func(value: int) -> bool: return value > 0).size()
	t.check(struck[0] >= 5 and struck[1] == struck[0], "콘 오브 콜드 hits its target alone: %s" % [struck])

func elements() -> void:
	for entry: Array in [["요정", "콜 라이트닝", 58, "physical"], ["요정", "파이어 볼", 51, "fire"], ["요정", "콘 오브 콜드", 59, "water"]]:
		job(entry[0], [entry[1]], "한손검")
		t.check(str(t.resolved(entry[1]).element) == entry[3], "%s is %s: %s" % [entry[1], entry[3], t.resolved(entry[1]).element])

## HealIncreaseBySP counts for the class the row names.
func heals() -> void:
	for entry: Array in [["그레이터 힐", 66], ["힐 올", 72]]:
		var scale: float = t.read_value(entry[1], "HealIncreaseBySP") / 1000000.0
		t.check(scale > 1.0, "%s: %.0f %% of the SP" % [entry[0], scale * 100.0])
		for mage: bool in [true, false]:
			if not mage and entry[0] == "힐 올": continue # a 마법사 spell
			job("마법사" if mage else "요정", [entry[0]], "지팡이" if mage else "활")
			var dice: Dictionary = t.resolved(entry[0]).heal_dice
			var sp: int = int(t.world._spell_power_stat())
			var healed: Array = []
			for i: int in 100:
				t.world.hp = 1
				t.world.mp = 3000
				t.world.max_hp = 100000
				t.cast(entry[0])
				healed.append(t.world.hp - 1)
			var added: int = int(sp * scale) if mage else 0
			var least: int = int(dice.base) + int(dice.number) + added
			var most: int = int(dice.base) + int(dice.number) * int(dice.sides) + added
			var mean: float = healed.reduce(func(a, b): return a + b, 0.0) / healed.size()
			t.check(sp > 0 and healed.min() >= least and healed.max() <= most and absf(mean - (least + most) / 2.0) < (most - least) * 0.12, "%s with SP %d heals %d to %d: %.1f, %d to %d" % [entry[0], sp, least, most, mean, healed.min(), healed.max()])

## 디텍션 358 keeps nobody from hiding again; that is 카운터 디텍션 804.
func detection() -> void:
	job("요정", ["디텍션"], "활")
	t.skills.estimated_nodes.cloak_lock = 0.0
	t.check(t.cast("디텍션") and t.skills.estimated_nodes.cloak_lock == 0.0, "디텍션 locks no cloak: %s" % t.skills.estimated_nodes.cloak_lock)
	t.check(str(t.world.hud.message_label.text).begins_with("디텍션"), "and says its own name: " + str(t.world.hud.message_label.text))

func teleport() -> void:
	job("요정", ["텔레포트"], "활")
	var from: Vector2 = t.world.player.global_position
	var far: int = 0
	for i: int in 6:
		t.world.player.global_position = from
		var there: Vector2 = t.world.consumable_service._random_destination()
		far += int(there.is_finite() and there.distance_to(from) > 600.0)
	t.world.player.global_position = from
	t.check(far >= 4, "an 순간이동 scroll lands farther than 600 px: %d of 6" % far)

## 99231: ten cells.
func taunt() -> void:
	job("기사", ["타운트"], "한손검")
	var cells: int = int(row(99231).TargetAreaRadius)
	t.check(cells == 10 and str(t.resolved("타운트").runtime_desc).contains("반경%dpx" % (cells * 48)), "타운트 says its %d cells: %s" % [cells, t.resolved("타운트").runtime_desc])
	var inside = t.spawn(Vector2(cells * 48 - 40, 0))
	var outside = t.spawn(Vector2(cells * 48 + 40, 0))
	for actor in [inside, outside]: actor.aggro_remaining = 0.0
	t.check(t.cast("타운트"), "타운트 is switched on")
	t.pass_time(9.0)
	t.check(inside.aggro_remaining > 0.0 and outside.aggro_remaining == 0.0, "it draws one at %d px, none at %d px: %.1f, %.1f" % [cells * 48 - 40, cells * 48 + 40, inside.aggro_remaining, outside.aggro_remaining])

## 81 and 65813: how often they kill, and 31521 on half of those that stay.
func turn_undead() -> void:
	for ancient: bool in [false, true]:
		var spell: int = 65813 if ancient else 81
		job("마법사", ["턴 언데드", "턴 언데드(에이션트)"] if ancient else ["턴 언데드"], "지팡이")
		var skill: Dictionary = t.resolved("턴 언데드")
		var odds: float = t.read_value(spell, "SpellHitProbabilityBase") / 1000000.0
		var side: float = t.read_value(spell, "SideEffectProbability") / 1000000.0
		var target = t.spawn(Vector2(60, 0))
		target.undead = true
		for level: int in [1, 120]:
			target.monster_level = level
			t.check(is_equal_approx(t.skills.turn_undead_chance(skill, target), odds), "%d: %.2f at any level: %.2f" % [spell, odds, t.skills.turn_undead_chance(skill, target)])
		var killed: int = 0
		var angry: int = 0
		for i: int in 600:
			t.skills.status.clear()
			target.dead = false
			target.hp = target.max_hp
			t.skills.resolve_turn_undead(skill, target)
			if target.dead or target.hp <= 0: killed += 1
			elif t.skills.status.has_source_debuff(target, 31521): angry += 1
			t.check(not (target.hp < target.max_hp and target.hp > 0), "it kills or does nothing") if target.hp < target.max_hp and target.hp > 0 else null
			if not is_instance_valid(target) or target.is_queued_for_deletion():
				target = t.spawn(Vector2(60, 0))
				target.undead = true
		t.check(absf(killed - 600 * odds) < 5.0 * sqrt(600 * odds * (1.0 - odds)), "%d kills %d of 600, %.0f %%" % [spell, killed, odds * 100.0])
		t.check(absf(angry - (600 - killed) * side) < 5.0 * sqrt((600 - killed) * 0.25), "%d leaves 31521 on half the others: %d of %d" % [spell, angry, 600 - killed])
		t.check(str(skill.note523).contains("%d%%" % roundi(odds * 100.0)) and str(preload("res://scripts/ui/original_ui/source_main_skill_detail.gd").description(t.record("턴 언데드"), skill)).contains(str(skill.note523)), "its detail says so: " + str(skill.note523))
	var held = t.spawn(Vector2(60, 0))
	held.undead = true
	var skill: Dictionary = t.resolved("턴 언데드")
	for i: int in 40: t.skills._turn_failed(skill, held)
	var once: Array = ["source_melee_hit", "source_melee_damage", "ac"].map(func(key: String) -> float: return t.skills.status.modifier(held, key))
	for i: int in 20: t.skills._turn_failed(skill, held)
	t.check(once == [8.0, 2.0, 10.0] and once == ["source_melee_hit", "source_melee_damage", "ac"].map(func(key: String) -> float: return t.skills.status.modifier(held, key)), "31521 does not add up when it fails again: %s" % [once])
	t.check(bool(row(81).IsAuto) and t.skills.auto_wants(t.record("턴 언데드"), held), "AUTO goes on with it (IsAuto)")
	held.is_boss = true
	t.check(t.skills.turn_undead_chance(skill, held) == 0.0, "no boss")

## 348: 20 % for half of the target's MP.
func mana_drain() -> void:
	job("요정", ["마나 드레인"], "활")
	var skill: Dictionary = t.resolved("마나 드레인")
	var odds: float = t.read_value(348, "SpellHitProbabilityBase") / 1000000.0
	var share: float = t.read_value(348, "SpellDrainMP") / 1000000.0
	var target = t.spawn(Vector2(60, 0))
	var taken: Array = []
	for i: int in 200:
		t.world.mp = 0
		t.world.hp = t.world._effective_max_hp()
		target.mp = 101
		if not t.cast("마나 드레인", target): t.check(false, "마나 드레인 is cast"); break
		if target.mp < 101: taken.append([101 - target.mp, t.world.mp])
	t.check(absf(taken.size() - 200 * odds) < 5.0 * sqrt(200 * odds * (1.0 - odds)) and taken.all(func(pair: Array) -> bool: return pair == [int(101 * share), int(101 * share)]), "%.0f %% of the casts take %.0f %%: %d of 200, %s" % [odds * 100.0, share * 100.0, taken.size(), taken.slice(0, 2)])
	t.check(t.skills.status.modifier(target, "mr") == 0.0, "and leave no debuff")
	t.check(not bool(row(348).IsAuto) and not t.skills.auto_wants(t.record("마나 드레인"), target), "by hand only (IsAuto)")

## 77: the effects of BuffGroup 3, not a silence, a bleeding or a slow.
func remove_curse() -> void:
	job("요정", ["리무브 커스"], "활")
	var world = t.world
	var held: RefCounted = world.patch523_npc_spells
	var held_before: Dictionary = held.player_buffs
	for entry: Array in [[28, true], [302, true], [38, false], [249, false]]:
		held.player_buffs = {}
		var source: Dictionary = t.SOURCE.row("BuffClass", entry[0])
		held.player_buffs[int(entry[0])] = {"id":int(entry[0]), "remaining":30.0, "values":{}, "kind":"lapidification"}
		t.check((int(source.BuffGroupID) == 3) == (entry[0] != 249), "%s is%s a curse" % [source.Name, " not" if entry[0] == 249 else ""])
		var cast: bool = t.cast("리무브 커스")
		t.check(cast == entry[1] and held.player_buffs.has(entry[0]) != entry[1], "%s (priority %d) %s" % [source.Name, source.BuffGroupPriority, "goes" if entry[1] else "stays, and nothing is paid"])
	held.player_buffs = held_before
	world.player.apply_poison(30.0, 5)
	world.player.silence_remaining = 0.0
	t.check(t.cast("리무브 커스") and not world.player.is_poisoned(), "커스 포이즌 goes")
	world.player.bleed_remaining = 20.0
	t.check(not t.cast("리무브 커스") and world.player.bleed_remaining > 0.0, "a bleeding is no curse")
	world.player.bleed_remaining = 0.0
