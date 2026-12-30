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
