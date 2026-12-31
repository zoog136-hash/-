extends RefCounted
## The caster's own stats and self buffs: original BuffBonus rows, their
## receivers in the fight, what ends or costs a buff, and BuffGroups that do
## not overlap. Every expected number is read from the rows.
const JOB := "기사"
const BUFFS = preload("res://scripts/resources/current523_buff_data.gd")
var t

## The sum of one BuffClass's rows of `type` at `level` (highest bracket).
func value(buff: int, type: String, target: int = -1, level: int = 90) -> float:
	var best: int = -1
	var result: float = 0.0
	for entry: Dictionary in BUFFS.describe(buff).get("bonuses", []):
		if str(entry.type.Name) != type or int(entry.link.get("MinSpellLevel", 0)) != 0: continue
		if target >= 0 and int(entry.bonus.BonusApplicationTargetID) != target: continue
		var bracket: int = int(entry.link.get("CharacterLevel", 0))
		if bracket > level or bracket < best: continue
		result = float(entry.bonus.Value) + (result if bracket == best else 0.0)
		best = bracket
	return result

func near(got: float, want: float, label: String) -> void:
	t.check(want != 0.0 and absf(got - want) < 0.001, "%s: %s, rows say %s" % [label, got, want])

func has(job: String, names: Array, weapon: String, stat: String, want: float, label: String = "", level: int = 90) -> void:
	t.current_job = job
	t.arrange(names, weapon, level)
	near(t.skills.stat(stat), want, "%s %s" % [label if not label.is_empty() else str(names), stat])

func run(test) -> void:
	t = test
	var schools: Dictionary = t.catalog.schools.duplicate()
	var chosen: Dictionary = t.world.spell_group_conversion.state.duplicate(true)
	passive_rows()
	receivers()
	ranges()
	stat_limit()
	groups()
	cast_buffs()
	weapon_change()
	pearls()
	states()
	dark_blade()
	t.catalog.schools = schools
	t.world.spell_group_conversion.state = chosen
	t.current_job = JOB

## A spirit or awakening skill works in its own chosen group only.
func school(skill: String) -> void:
	var conversion = t.world.spell_group_conversion
	var group: int = int(conversion.members[conversion._resolve_source_id(t.record(skill), true)].SpellGroupID)
	var job: String = str(t.record(skill)["class"])
	if not conversion.state.classes.has(job): conversion.state.classes[job] = {"count":0}
	conversion.state.classes[job]["group"] = group
	t.catalog.schools["요정"] = str(conversion.ELEMENTS.get(str(conversion.groups[group].Name), "water"))

func passive_rows() -> void:
	has("마검사", ["플라잉 소드"], "마검", "stunAccuracy", value(80172, "HitSpecialResistance") / 10000.0)
	has("마검사", ["플라잉 소드"], "마검", "finalBlowChance", value(80172, "FinalBlowProbability") / 10000.0)
	has("마검사", ["플라잉 소드"], "마검", "finalBlowScale", value(80172, "FinalBlowAdditionalScale") / 10000.0)
	has("다크엘프", ["루시퍼"], "이도류", "reductionIgnorePct", value(54533, "IgnoreDamageReductionPercent") / 10000.0)
	school("스톰 샷")
	has("요정", ["피어스 애로우"], "활", "rangedReductionIgnore", value(58673, "PierceRangeDamageReduction"))
	has("사신", ["데스 노트"], "사이드", "regenHpAbsolute", value(67143, "AbsoluteRegenHP"))
	has("뇌신", ["웨폰 마스터리"], "창", "attackSpeed", value(70481, "AttackSpeedByWeaponType", 4) / 10000.0)
	t.arrange(["웨폰 마스터리"], "한손검")
	t.check(t.skills.stat("attackSpeed") == 0.0, "웨폰 마스터리 speeds the spear only")
	# The passive an active skill brings, on while it is learned.
	has("신성검사", ["세인트 이뮨"], "한손검", "holdResistance", value(93644, "SpecialResistance", 7) / 10000.0)
	has("암흑기사", ["보이드 필드"], "한손검", "receivedPveReductionPct", value(91308, "PVEDamageReductionPercent") / 10000.0)
	has("사신", ["고스트 바디"], "사이드", "dg", value(78733, "MeleeEvasion"))
	has("사신", ["고스트 바디"], "사이드", "dg", value(78733, "MeleeEvasion", -1, 75), "고스트 바디 Lv75", 75)
	t.current_job = "요정"
	t.arrange(["버닝 웨폰"], "한손검")
	t.check(t.skills.stat("meleeHit") == 0.0, "버닝 웨폰's passive needs its spirit school")
	school("버닝 웨폰")
	has("요정", ["버닝 웨폰"], "한손검", "meleeHit", value(94542, "MeleeHit"))
	t.arrange(["버닝 웨폰"], "활")
	t.check(t.skills.stat("meleeHit") == 0.0, "버닝 웨폰's passive needs a melee weapon")
	has("광전사", ["헤라클레스"], "도끼", "str", value(89372, "Strength"))

func receivers() -> void:
	var world: Node = t.world
	school("스톰 샷")
	# Critical damage, reduction ignore, attack range, stat limit.
	t.current_job = "요정"
	t.arrange([], "활")
	var plain: int = world._player_critical_damage(100, "ranged")
	t.arrange(["스톰 샷", "스톰 샷(스피릿)"], "활")
	near(world._player_critical_damage(100, "ranged") - plain, value(53001, "CriticalRangeDamage"), "ranged critical damage")
	t.arrange(["피어스 애로우"], "활")
	near(world._damage_reduction_ignore("ranged"), value(58673, "PierceRangeDamageReduction"), "ranged reduction ignore")
	var foe: TwilightMonster = t.spawn(Vector2(world.tile_size, 0))
	t.arrange(["스톰 샷"], "활")
	foe = t.spawn(Vector2(world.tile_size, 0))
	near(world._source_elemental_flat_damage(foe), value(33, "ElementalDamage", 3), "wind damage")
	t.current_job = "암흑기사"
	t.arrange(["다크 나이트", "다크 나이트(어벤져)"], "양손검")
	near(world._damage_reduction_ignore_percent("melee"), value(67551, "IgnoreDamageReductionPercent") / 10000.0, "percent reduction ignore")
	# Damage that depends on the target.
	t.current_job = "기사"
	t.arrange(["마이티 어택"], "한손검")
	foe = t.spawn(Vector2(world.tile_size, 0))
	var calm: int = t.lost([foe], func() -> void: world._deal_successful_player_hit(foe, 100, false, "melee", true, false, {}, true))[0]
	foe.apply_stun(5.0)
	var stunned: int = t.lost([foe], func() -> void: world._deal_successful_player_hit(foe, 100, false, "melee", true, false, {}, true))[0]
	near(stunned - calm, value(68551, "MeleeDamageOnTargetStunned"), "melee damage on a stunned target")
	# A melee skill's hit too, a magic one's not.
	for kind: String in ["melee", "magic"]:
		foe = t.spawn(Vector2(world.tile_size, 0))
		var spell: Dictionary = {"id":"", "name":"", "attack_type":kind}
		calm = t.lost([foe], func() -> void: t.skills.deal_damage(spell, foe, Vector2.INF, false, {"amount":100, "critical":false}))[0]
		foe.apply_stun(5.0)
		stunned = t.lost([foe], func() -> void: t.skills.deal_damage(spell, foe, Vector2.INF, false, {"amount":100, "critical":false}))[0]
		t.check(stunned - calm == (int(value(68551, "MeleeDamageOnTargetStunned")) if kind == "melee" else 0), "%s skill on a stunned target: +%d" % [kind, stunned - calm])
	t.current_job = "사신"
	t.arrange(["사이드 마스터리"], "사이드")
	for cells: int in [2, 3]:
		foe = t.spawn(Vector2(world.tile_size * cells, 0))
		if world._weapon_cell_distance(foe) == cells: near(t.skills.target_melee_damage(foe, true), value(65864, "ScytheDamageBonusByDistance", cells), "scythe damage at %d cells" % cells)
	t.check(t.skills.target_melee_damage(foe, false) == 0, "scythe distance counts for the ordinary attack only")
	t.current_job = "신성검사"
	t.arrange(["세인트 홀리"], "한손검")
	foe = t.spawn(Vector2(world.tile_size, 0))
	foe.set_meta("undead", true)
	near(t.skills.hit_stat("undeadDamageMax"), value(58061, "UndeadAdditionalMaxDamage"), "undead damage")
	# Final blow, counters, recovery cycle, weaker potion debuff.
	t.current_job = "마검사"
	t.arrange(["플라잉 소드"], "마검")
	t.success_rate("final blow", value(80172, "FinalBlowProbability") / 1000000.0, 4000, func() -> bool: return bool(world._original_final_blow(100).triggered))
	t.current_job = "다크엘프"
	t.arrange(["언케니 닷지", "언케니 닷지(데스티니)"], "이도류")
	t.success_rate("counter avoided", value(55691, "CounterBarrierEvadePercent") / 1000000.0, 2000, func() -> bool: return t.skills.counter_avoided(1))
	t.arrange(["루시퍼"], "이도류")
	near(t.skills.counter_damage_left(), 1.0 - float(t.SOURCE.row("InvokeOption", 10471).Param1) / 1000000.0, "counter damage left")
	t.current_job = "투사"
	t.arrange(["보일링 블러드"], "체인소드")
	world._refresh_equipment_effects()
	world.hp = 100
	world.source_item_regen_elapsed = 0.0
	preload("res://scripts/loot/patch523_passive_items.gd").tick(world, 30.0)
	near(world.hp - 100, value(67541, "AbsoluteRegenHP"), "HP of one recovery cycle")
	t.current_job = "기사"
	t.arrange(["리커버리 아머"], "한손검")
	near(t.skills.hit_stat("potionDecreaseResistPct"), value(52981, "HPPotionDecreaseResist") / 10000.0, "potion decrease resist")
	t.current_job = "암흑기사"
	t.arrange(["보이드 필드", "보이드 필드(어벤져)"], "한손검")
	foe = t.spawn(Vector2(world.tile_size, 0))
	t.success_rate("void evasion", value(90914, "VoidFieldEvasion", 1) / 1000000.0, 2000, func() -> bool: return t.skills.incoming_damage(foe, "melee", 100) == 0)

## The cells a row states, with its own weapon; every other weapon keeps its own.
func ranges() -> void:
	var world: Node = t.world
	var weapons: Dictionary = {1:"한손검", 2:"도끼", 3:"활", 4:"창", 5:"지팡이", 6:"단검", 7:"양손검", 8:"이도류", 9:"크로우", 11:"체인소드", 84:"사이드", 102:"마검"}
	var plain: Dictionary = {}
	t.current_job = "기사"
	t.arrange([], "한손검")
	for id: int in weapons:
		hold(weapons[id])
		plain[id] = world._current_attack_range_cells()
	for case: Array in [["기사", ["소드 마스터리"], 55561], ["다크엘프", ["어쌔신"], 68501], ["요정", ["소울 오브 프레임"], 246], ["요정", ["소울 오브 프레임", "피닉스"], 95102],
		["투사", ["체인소드 마스터리"], 97282], ["투사", ["체인소드 마스터리", "체인소드 마스터리 (임팩트)"], 97022],
		["마검사", ["룬 마스터리"], 79622], ["마검사", ["룬 마스터리", "룬 마스터리(에이스)"], 79632], ["마검사", ["룬 마스터리", "룬 마스터리(에이스)", "룬 마스터리(레전드)"], 79642],
		["신성검사", ["세인트 블로우", "세인트 블로우(디바인)"], 93414], ["신성검사", ["세인트 블로우", "세인트 블로우(디바인)", "인카네이션"], 93424],
		["암흑기사", ["다크 블레이드", "다크 블레이드(어벤져)"], 54752], ["암흑기사", ["다크 블레이드", "다크 블레이드(어벤져)", "디멘션 블레이드"], 91244], ["뇌신", ["우라칸"], 84823]]:
		t.current_job = case[0]
		if case[0] == "요정": school("버닝 웨폰")
		t.arrange(case[1], "창" if case[1] == ["우라칸"] else "한손검")
		if case[1] == ["우라칸"]: t.check(t.cast("우라칸") and world.active_skill_buffs.has("우라칸"), "우라칸 is on")
		var stated: int = 0
		for id: int in weapons:
			hold(weapons[id])
			var cells: int = int(value(case[2], "ChangeWeaponAttackRange", id))
			stated += int(cells > 0)
			var got: int = world._current_attack_range_cells()
			t.check(got == (cells if cells > 0 else plain[id]), "%s with %s: %d cells, row %d, weapon %d" % [case[1][-1], weapons[id], got, cells, plain[id]])
		t.check(stated > 0, "%d states a range" % case[2])

## The original stat page without its scene: values, buttons, stage, decide.
class StatPage extends "res://scripts/ui/original_ui/source_main_stat_window.gd":
	func _stage() -> Dictionary: return {"ok":true}
	func _message(_text: String) -> void: pass

func stat_limit() -> void:
	var world: Node = t.world
	t.current_job = "광전사"
	t.arrange(["오버 파워"], "도끼")
	var base: int = world.BONUS_STAT_CAP.BASE_LIMIT + world.bonus_stat_cap_extension
	var more: int = int(value(61581, "AllowMaxStatAmount", 1))
	near(world.base_stat_limit("STR") - base, more, "오버 파워 STR limit")
	var raised: int = world.consumable_service.elixir_extension
	world.consumable_service.elixir_extension = 0
	var plain: int = world.base_stat_limit("STR")
	world.consumable_service.elixir_extension = 10
	near(world.base_stat_limit("STR") - plain, 3, "the elixir extension comes on top of 오버 파워")
	world.consumable_service.elixir_extension = raised
	t.check(world.base_stat_limit("STR") == world.consumable_service.stat_cap("STR") + more, "an 엘릭서 counts without the skill")
	var before: Array = [world.str_stat, world.dex_stat, world.stat_points]
	world.str_stat = base
	world.dex_stat = base
	world.stat_points = more + 5
	world._update_hud()
	var page := StatPage.new()
	page._hud = weakref(world.hud)
	t.check(page._row_spec("STR", page._values())["Panel_StatInfo/Btn_Up"].visible and not page._row_spec("DEX", page._values())["Panel_StatInfo/Btn_Up"].visible, "the stat page opens STR above %d, DEX not" % base)
	t.check(page._step("DEX", 1).get("code") == "cap" and page._step("STR", 1).get("ok", false), "a STR point can be staged, a DEX point cannot")
	page._decide()
	t.check(world.str_stat == base + 1 and world.dex_stat == base, "스탯 결정 spends it: STR %d DEX %d" % [world.str_stat, world.dex_stat])
	page._step("STR", 1, true)
	page._decide()
	t.check(world.str_stat == base + more and page._step("STR", 1).get("code") == "cap", "and stops at the row's limit: %d" % world.str_stat)
	world._on_stat_increase_requested("DEX")
	t.check(world.dex_stat == base and int(world._character_stats_snapshot().base_stat_allocation_caps.str) == base + more, "the other window reads the same limit")
	t.arrange([], "도끼")
	t.check(world.base_stat_limit("STR") == base, "no limit without the skill")
	world.str_stat = before[0]
	world.dex_stat = before[1]
	world.stat_points = before[2]

func hold(weapon: String) -> void:
	t.held = weapon
	t.world.equipped_items = {"weapon":t.weapon()}
	t.world._invalidate_equipment_static()

## 버서커스 (54513) is a staff buff: another weapon has none of it, the staff
## in hand again has all of it.
func weapon_change() -> void:
	var world: Node = t.world
	var read := func() -> Array: return [world._current_attack_range_cells(), world._melee_accuracy_stat(), world._melee_damage_stat()]
	t.current_job = "마법사"
	t.arrange(["버서커스"], "지팡이")
	var plain: Dictionary = {}
	for weapon: String in ["지팡이", "한손검", "활"]:
		hold(weapon)
		plain[weapon] = read.call()
	hold("지팡이")
	t.cast("버서커스")
	var staff: Array = read.call()
	var share: int = int(world._effective_attribute("INT") * 0.15)
	t.check(staff[0] == int(value(54513, "AttackRange")) and staff[1] - plain["지팡이"][1] == int(value(54513, "MeleeHit")) and staff[2] - plain["지팡이"][2] == int(value(54513, "MeleeDamage")) + share, "버서커스 with a staff: %s from %s, INT share %d" % [staff, plain["지팡이"], share])
	for weapon: String in ["한손검", "활"]:
		hold(weapon)
		t.check(read.call() == plain[weapon] and world.active_skill_buffs.has("버서커스"), "버서커스 gives %s nothing: %s, %s without it" % [weapon, read.call(), plain[weapon]])
	hold("지팡이")
	t.check(read.call() == staff, "and the staff its numbers again: %s, %s at the cast" % [read.call(), staff])
	# A save from before the original rows, opened with either weapon in hand.
	for weapon: String in ["한손검", "지팡이"]:
		hold(weapon)
		var state: Dictionary = t.skills.export_state()
		world.active_skill_buffs = {"버서커스":{"remaining":1000.0, "skill_id":str(t.record("버서커스").id), "skill_stats":{"attackRangeCells":1.0, "def":-5.0, "meleeDamage":9.0, "meleeHit":6.0}, "speed":1.0}}
		t.skills.import_state(state)
		t.skills.tick(0.03)
		t.check(read.call() == (staff if weapon == "지팡이" else plain[weapon]), "an old 버서커스 opened with %s: %s" % [weapon, read.call()])
		hold("지팡이")
		t.skills.tick(0.03)
		t.check(read.call() == staff, "and with the staff in hand: %s, %s at the cast" % [read.call(), staff])
	world.active_skill_buffs = {}

## 스피드 마스터 and the pearls share BuffGroup 33 without overlap: one of them
## runs. It and pearl 165493 (accuracy) have priority 2 and replace each other;
## pearl 165503 (damage) has 3, so the skill is refused under it and costs nothing.
func pearls() -> void:
	var world: Node = t.world
	var drops: GDScript = load("res://scripts/loot/patch523_monster_drops.gd")
	var fields: GDScript = load("res://scripts/loot/current523_native_fields.gd")
	var once: float = 1.0 + value(51994, "MoveSpeedBonus") / 1000000.0
	for case: Array in [[165493, "melee_accuracy", "MeleeHit"], [165503, "melee_damage", "MeleeDamage"]]:
		t.current_job = "총사"
		t.arrange(["스피드 마스터"], "라이플")
		world.active_item_buffs = {}
		var spec: Dictionary = fields.full(drops.variant_item(drops.definition_id(str(case[0])).get("native_record", {}), 1)).get("source_use_spec", {})
		if not t.check(not spec.get("typed_effects", {}).is_empty(), "pearl %d" % case[0]): continue
		var source: Dictionary = spec.source_buff_class
		var priority: int = int(source.BuffGroupPriority)
		var bare: float = world._effective_move_speed_multiplier()
		var other: int = world._active_item_buff_total(case[1])
		t.cast("스피드 마스터")
		near(world.player.skill_speed_multiplier, once, "스피드 마스터 alone")
		t.check(t.STACK.speed_buff_problem(world, spec).is_empty(), "pearl %d (priority %d) can be drunk under 스피드 마스터" % [case[0], priority])
		var drunk: Dictionary = {"진주":spec.typed_effects.merged({"remaining":300.0, "duration":300.0, "source_buff_class":source.duplicate(true), "source_buff_group":spec.source_buff_group.duplicate(true)})}
		world.active_item_buffs = drunk
		world.settle_buff_groups()
		t.check(not world.active_skill_buffs.has("스피드 마스터"), "and takes its place")
		near(world._effective_move_speed_multiplier() / bare * world.player.skill_speed_multiplier, once, "one move speed with pearl %d" % case[0])
		near(world._active_item_buff_total(case[1]) - other, value(int(source.ID), case[2]), "pearl %d gives its %s" % [case[0], case[1]])
		near(world._active_item_buff_percent("attack_speed"), value(int(source.ID), "AttackSpeedBonus") / 10000.0, "and its attack speed")
		t.check(not t.skills.auto_wants(t.record("스피드 마스터")), "AUTO leaves the pearl")
		var mp: int = world.mp
		t.cast("스피드 마스터")
		if priority <= 2: t.check(world.active_skill_buffs.has("스피드 마스터") and world.active_item_buffs.is_empty(), "스피드 마스터 replaces pearl %d" % case[0])
		else: t.check(not world.active_skill_buffs.has("스피드 마스터") and world.active_item_buffs.has("진주") and world.mp == mp, "스피드 마스터 is refused under pearl %d, unpaid" % case[0])
		near(world._effective_move_speed_multiplier() / bare * world.player.skill_speed_multiplier, once, "still one move speed")
		world.active_item_buffs = {}
		world._refresh_speed_modifiers()

func groups() -> void:
	var titans: Array = ["타이탄 : 락", "타이탄 : 블릿", "타이탄 : 매직", "타이탄(라이징)"]
	t.current_job = "광전사"
	t.arrange(titans, "도끼")
	near(t.skills.stat("dg"), value(61681, "MeleeEvasion"), "타이탄(라이징) takes the place of 타이탄: 락")
	near(t.skills.stat("mr"), value(61721, "MagicResist"), "타이탄(라이징) takes the place of 타이탄: 매직")
	t.arrange(["타이탄 : 락", "타이탄(라이징)"], "도끼")
	near(t.skills.stat("dg"), value(61681, "MeleeEvasion"), "one 타이탄 is enough for its own part")
	t.check(t.skills.stat("mr") == 0.0 and t.catalog.relations.get(str(t.record("타이탄(라이징)").id), {}).get("requires_skill", []).is_empty(), "the other parts wait, the skill can be learned")
	t.arrange(["기간틱", "기간틱(라이징)", "버닝 하트"], "도끼")
	near(t.skills.stat("hpPct") * 100.0, value(89772, "HPPlusPercent"), "버닝 하트 replaces 기간틱(라이징)'s HP")
	var hard: int = t.world._melee_damage_stat()
	t.world.max_hp += 5000
	t.check(t.world._melee_damage_stat() == hard, "MeleeDamageIncreaseByMaxHP has no formula in the tables: no damage made up")
	t.world.max_hp -= 5000
	t.current_job = "투사"
	school("각성(안타라스)")
	for tier: Array in [[[], 61821], [["드래곤 마스터리 (임팩트)"], 69071], [["드래곤 마스터리 (임팩트)", "아우라키아"], 67571]]:
		t.arrange(["각성(안타라스)"] + tier[0], "체인소드")
		near(t.skills.stat("damageReduction"), value(tier[1], "DamageReduction"), "각성(안타라스) with %s" % str(tier[0]))
	near(t.world._damage_reduction_ignore_percent("melee"), value(67651, "IgnoreDamageReductionPercent") / 10000.0, "아우라키아 reduction ignore")
	near(t.skills.stat("silenceResistance"), 100.0 * value(67651, "ImmuneSpecialResistance", 41), "아우라키아 silence immunity")
	school("스톰 샷")
	# 피어스 애로우 with 피닉스: 95092 replaces 58673 in group 5872.
	t.current_job = "요정"
	t.arrange(["피어스 애로우", "피닉스"], "활")
	near(t.skills.stat("rangedReductionIgnore"), value(95092, "PierceRangeDamageReduction"), "피닉스 replaces 피어스 애로우")
	near(t.skills.stat("counterIgnore871"), value(95092, "IgnoreCounterBarrierProbability", 871) / 10000.0, "and its counter ignore")
	# 브레이브 멘탈 / 마스터: one BuffGroup, one roll.
	t.current_job = "군주"
	t.arrange(["브레이브 멘탈", "브레이브 멘탈(마스터)"], "한손검")
	var attack: Dictionary = t.skills.attack_context("melee", false, true)
	t.success_rate("브레이브 멘탈(마스터) alone", value(64371, "InvokeOption", 7051) / 1000000.0 if value(64371, "InvokeOption", 7051) > 0.0 else 0.35, 3000, func() -> bool: return t.skills.outgoing_damage(100, attack) > 100 or t.skills.after_reduction_multiplier(attack) > 1.0)
	t.check(t.catalog.superseded.has(str(t.record("브레이브 멘탈").id)), "the base roll is out")
	# 슈퍼 소닉: one of its two BuffClasses at a time (RemoveBuffGroup).
	t.current_job = "마검사"
	t.arrange(["소닉 블레이드", "슈퍼 소닉"], "마검")
	var list: Array = t.catalog.approx_invoke_list().filter(func(invoke: Dictionary) -> bool: return str(invoke.kind) == "spell")
	t.check(list.size() == 2 and list.filter(func(invoke: Dictionary) -> bool: return invoke.has("items")).size() == 1 and list.filter(func(invoke: Dictionary) -> bool: return invoke.switch == false).size() == 1, "슈퍼 소닉 has one ON and one OFF invoke: %s" % str(list.map(func(x: Dictionary) -> int: return int(x.option_id))))
	var item: String = str(list.filter(func(invoke: Dictionary) -> bool: return invoke.has("items"))[0].get("items", {}).keys()[0])
	for case: Array in [[100000, true], [0, true], [0, false]]:
		var held: int = case[0]
		t.world.inventory[item] = held
		t.skills.toggles[str(t.record("슈퍼 소닉").id)] = case[1]
		var target: TwilightMonster = t.spawn(Vector2(t.world.tile_size, 0))
		var before: int = int(t.skills.event_counts.get("approx_spell:" + str(t.record("슈퍼 소닉").id), 0))
		for i: int in 2000:
			t.world.skill_cooldowns.clear() # 96602, 96612 CastDelay 10 ms
			t.skills.approx_attack_spells(target, attack)
		var seen: int = int(t.skills.event_counts.get("approx_spell:" + str(t.record("슈퍼 소닉").id), 0)) - before
		var strikes: bool = held > 0 or not case[1]
		t.check(absf(seen - 360.0) < 90.0 if strikes else seen == 0, "슈퍼 소닉 %s with %d crystals: %d" % ["ON" if case[1] else "OFF", held, seen])
		if held > 0: t.check((held - int(t.world.inventory[item])) == seen * int(t.SOURCE.row("InvokeOption", 16982).MaterialAmount), "each ON hit pays its crystals")

func cast_buffs() -> void:
	for case: Array in [
		["다크엘프","언케니 닷지","이도류",[["dg",21623,"MeleeEvasion",1.0]]],
		["다크엘프","쉐도우 아머","이도류",[["def",21563,"ArmorClass",1.0],["mr",21563,"MagicResist",1.0]]],
		["마법사","블레스 웨폰","한손검",[["meleeDamage",19,"MeleeDamage",1.0],["meleeHit",19,"MeleeHit",1.0]]],
		["마법사","디크리즈 웨이트","지팡이",[["weight",21,"CarryPlus",0.01]]],
		["신성검사","세인트 이뮨","한손검",[["receivedReductionPct",57931,"DamageReductionPercent",0.0001]]],
		["광전사","파워 블러드","도끼",[["attackDrainHp",61551,"AttackDrainHP",1.0]]],
		["마법사","에이션트 레벨레이션","지팡이",[["magicShieldPierce",52991,"PierceMagicShieldPercent",1.0],["magicCrit",52991,"MagicCritical",1.0]]],
		["마법사","버서커스","지팡이",[["meleeHit",54513,"MeleeHit",1.0],["def",54513,"ArmorClassBonus",1.0],["weaponRangeAll",54513,"AttackRange",1.0]]],
		["군주","어쏘리티","한손검",[["damageReduction",83211,"DamageReduction",1.0],["pvpDamageReduction",83211,"PVPDamageReduction",1.0]]]]:
		t.current_job = case[0]
		t.arrange([case[1]], case[2])
		if not t.check(t.cast(case[1]) and t.world.active_skill_buffs.has(case[1]), case[1] + " is cast"): continue
		var stats: Dictionary = t.world.active_skill_buffs[case[1]].skill_stats
		for row: Array in case[3]: near(float(stats.get(row[0], 0)), value(row[1], row[2]) * float(row[3]), "%s %s" % [case[1], row[0]])
		if case[1] == "에이션트 레벨레이션": near(t.world.card_collections.magic_resistance_after_pierce(100), 100.0 - value(52991, "PierceMagicShieldPercent"), "and the target's MR counts that much less")
	t.check(not t.world.active_skill_buffs["어쏘리티"].skill_stats.has("stunHit"), "어쏘리티 has no number of its own left")
	# User decision 2026-12-25: 10 MP a second stays (the row: 5 MP a recovery round).
	t.current_job = "마법사"
	t.arrange(["메디테이션"], "지팡이")
	t.check(t.cast("메디테이션") and not t.world.active_skill_buffs["메디테이션"].skill_stats.has("regenMp"), "메디테이션 is cast")
	near(t.skills.stat("mpRegen"), 10.0, "메디테이션 MP a second")
	t.current_job = "투사"
	t.arrange(["드래곤 마스터리", "드래곤 마스터리 (임팩트)"], "체인소드")
	near(t.skills.stat("stunAccuracy"), value(69031, "HitSpecialResistance") / 10000.0, "드래곤 마스터리 (임팩트) 스턴 적중")
	t.check(t.skills.stat("stunHit") == 0.0, "and no number of its own")
	t.current_job = "군주"
	t.arrange(["어쏘리티"], "한손검")
	t.check(t.cast("어쏘리티"), "어쏘리티 again")
	var combat = preload("res://scripts/crafting/patch523_equipment_combat.gd")
	var rival = t.spawn(Vector2(300, 0))
	t.check(combat.status_caster_level(t.world, 80, rival) == 80, "no level more against a monster")
	rival.set_meta("is_player_combatant", true)
	var raised: int = combat.status_caster_level(t.world, 80, rival)
	t.check(raised == 80 + int(value(83211, "PVPSpellByLevelAdditionLevel")) and raised == 81, "one spell level more against a player: %d" % raised)
	rival.free()
	# 어쏘리티's aura: a foe 300 px away, every five seconds.
	var foe: TwilightMonster = t.spawn(Vector2(300, 0))
	t.pass_time(5.2)
	near(-t.skills.status.modifier(foe, "ac"), value(67888, "ArmorClassBonus"), "어쏘리티 aura AC")
	near(t.skills.status.modifier(foe, "mr"), value(67888, "MagicResist"), "어쏘리티 aura MR")
	# Out of combat five seconds: the 83281 speed on top of the buff's own.
	var fast: float = 1.0 + (value(83211, "MoveSpeedBonus") + value(83281, "MoveSpeedBonus")) / 1000000.0
	t.skills.combat_elapsed = 0.0
	t.pass_time(1.0)
	near(t.world._active_skill_speed_multiplier(), 1.0 + value(83211, "MoveSpeedBonus") / 1000000.0, "speed in a fight")
	t.pass_time(5.0)
	near(t.world.player.skill_speed_multiplier, fast, "speed five seconds after it")
	t.current_job = "총사"
	t.arrange(["스피드 마스터"], "라이플")
	t.cast("스피드 마스터")
	near(t.world.player.skill_speed_multiplier, 1.0 + value(51994, "MoveSpeedBonus") / 1000000.0, "스피드 마스터 moves the player at once")

func states() -> void:
	var world: Node = t.world
	t.current_job = "마법사"
	var barrier: Dictionary = t.SOURCE.row("BuffClass", 351)
	t.arrange(["앱솔루트 배리어"], "지팡이")
	var foe: TwilightMonster = t.spawn(Vector2(world.tile_size, 0))
	t.check(t.cast("앱솔루트 배리어") and t.skills.incoming_damage(foe, "melee", 500) == 0, "앱솔루트 배리어 takes no damage")
	near(world.player.skill_speed_multiplier, 1.0 + value(351, "MoveSpeedBonus") / 1000000.0, "its speed")
	world.hp = 500
	world._on_player_poison_tick(150)
	t.check(world.hp == 500, "no poison damage under it")
	t.check(t.skills.auto_paused() and not t.skills.auto_wants(t.record("앱솔루트 배리어")), "the automatic system waits (CannotUseAutoSystem)")
	t.check(bool(barrier.IsEraseOnAttack) and world._break_on_attack_buffs().has("앱솔루트 배리어"), "an attack ends it")
	t.skills.break_attack_buffs()
	t.check(world.active_skill_buffs.is_empty() and is_equal_approx(world.player.skill_speed_multiplier, 1.0), "with its speed")
	t.cast("앱솔루트 배리어")
	world.hp = 100
	world._source_hp_potion_committed(10)
	t.check(int(barrier.IsEraseOnItemUse) == 1 and world.active_skill_buffs.is_empty(), "a potion ends it")
	# AUTO potions wait for the barrier too, and drink again after it.
	t.cast("앱솔루트 배리어")
	var slots: Array = world.quickslots.duplicate(true)
	world.inventory["체력 회복제"] = 100
	world.quickslots[0] = {"kind":"item", "id":"체력 회복제", "label":"체력 회복제", "auto":true}
	for paused: bool in [true, false]:
		if not paused: t.skills.dispel_active_buff("앱솔루트 배리어")
		world.hp = 50
		for i: int in 5:
			world.item_use_cooldowns.clear()
			world.auto_item_clock = 0.0
			world._run_auto_item_quickslots(0.3)
		t.check((world.hp == 50 and int(world.inventory["체력 회복제"]) == 100 and world.active_skill_buffs.has("앱솔루트 배리어")) if paused else world.hp > 50, "AUTO potion %s the barrier: HP %d" % ["under" if paused else "after", world.hp])
	world.quickslots = slots
	# 인비지블리티: MP each second, gone when hit.
	var hidden: Dictionary = t.SOURCE.row("BuffClass", 252)
	t.arrange(["인비지블리티"], "지팡이")
	t.cast("인비지블리티")
	world.mp = 200
	t.pass_time(3.05)
	near(200 - world.mp, 3 * maxi(int(hidden.MinMPCost), ceili(world._effective_max_mp() * float(hidden.MPCostPercent) / 1000000.0)), "인비지블리티 MP of three seconds")
	foe = t.spawn(Vector2(world.tile_size, 0))
	t.skills.incoming_damage(foe, "melee", 500)
	t.check(int(hidden.IsEraseOnAttacked) == 1 and not world.active_skill_buffs.has("인비지블리티"), "a hit ends it")
	# 카므플라주: no MP left ends the buff, its speed and its look together.
	var camouflage: Dictionary = t.SOURCE.row("BuffClass", 79032)
	t.current_job = "마검사"
	t.arrange(["카므플라주"], "마검")
	t.cast("카므플라주", t.spawn(Vector2(world.tile_size, 0)))
	near(world.player.skill_speed_multiplier, 1.0 + value(79032, "FixedMoveSpeedBonus") / 1000000.0, "카므플라주 speed")
	world.mp = 5000
	t.pass_time(1.05)
	near(5000 - world.mp, maxi(int(camouflage.MinMPCost), ceili(world._effective_max_mp() * float(camouflage.MPCostPercent) / 1000000.0)), "카므플라주 MP of a second")
	world.mp = 1
	t.pass_time(1.05)
	t.check(world.mp == 0 and not world.active_skill_buffs.has("카므플라주") and is_equal_approx(world.player.skill_speed_multiplier, 1.0) and is_equal_approx(world.player.modulate.a, 1.0), "without MP it ends, at %s times the speed" % world.player.skill_speed_multiplier)
	# A refused payment gives the buff its attack took off back, speed included.
	t.arrange(["카므플라주"], "마검")
	t.cast("카므플라주", t.spawn(Vector2(world.tile_size, 0)))
	var kept: Dictionary = world._break_on_attack_buffs()
	foe = t.spawn(Vector2(world.tile_size, 0))
	t.check(kept.has("카므플라주") and world._queue_player_attack(foe, "melee", func() -> void: pass, 0.5) and is_equal_approx(world.player.skill_speed_multiplier, 1.0), "an attack ends 카므플라주 with its speed")
	world._withdraw_player_attack(int(world.pending_attack.get("id", -1)), kept)
	near(world.player.skill_speed_multiplier, 1.0 + value(79032, "FixedMoveSpeedBonus") / 1000000.0, "and a withdrawn attack gives both back")
	# 썬더 아머 and its tiers: the defence is the counter of their own InvokeOption
	# rows (source_invokes523), no made-up defence number beside it.
	t.current_job = "뇌신"
	for names: Array in [["썬더 아머"], ["썬더 아머", "썬더 아머(미스틱)"], ["썬더 아머", "썬더 아머(미스틱)", "썬더 아머(아케인)"]]:
		t.arrange(names, "창")
		foe = t.spawn(Vector2(world.tile_size, 0))
		t.cast("썬더 아머")
		var worn: Dictionary = world.active_skill_buffs["썬더 아머"].skill_stats
		t.check(["physicalResistance", "dg", "er", "pveDamageReduction"].all(func(key: String) -> bool: return not worn.has(key)), "%s has its rows only: %s" % [names[-1], worn])
		t.check(names.size() == 1 or float(worn.get("slowResistPct", 0)) > 0.0, "%s resists slowing" % names[-1])
		t.skills.invokes.of("counter")
		var counter: Dictionary = t.skills.invokes.best_counter(foe, "melee")
		var buff: int = t.skills.invokes.reader.caster_buffs(t.skills.invokes.current_spell(str(t.record("썬더 아머").id)))[0]
		near(float(counter.chance), value(buff, "InvokeOption", int(counter.option_id)) / 1000000.0, "%s melee chance" % names[-1])
		t.success_rate("%s evades" % names[-1], float(counter.chance), 1000, func() -> bool:
			world.hp = world._effective_max_hp()
			t.skills.incoming_damage(foe, "melee", 10)
			return t.skills.last_evaded)
	# 임페리얼 배리어: the invulnerable child is not lost with its follow-up.
	t.current_job = "군주"
	t.arrange(["임페리얼 배리어"], "한손검")
	foe = t.spawn(Vector2(world.tile_size, 0))
	world.patch523_npc_spells.tick(0.0) # a new map generation clears them once, before anything is on
	world.patch523_npc_spells.player_buffs[-523] = {"id":-523, "remaining":9.0, "values":{"CannotTeleport":1}, "kind":""}
	t.check(t.cast("임페리얼 배리어") and t.skills.incoming_damage(foe, "melee", 500) == 0, "임페리얼 배리어 takes no damage")
	# 87928 -> 76588: for 4 s nothing the player does ends it.
	var spells = world.patch523_npc_spells
	t.check(spells.blocks("CannotAttack") and spells.blocks("CannotCastSkill") and spells.blocks("CannotUseItem") and spells.blocks("CannotLoot"), "its hands are held")
	world.selected_monster = foe
	t.check(not world._queue_player_attack(foe, "melee", Callable(), 0.3) and world.active_skill_buffs.has("임페리얼 배리어"), "an attack is refused and the barrier stays")
	# A skill pressed meanwhile says why nothing happens; AUTO's look at it is silent.
	var other: Dictionary = t.record("에너지 볼트")
	world.hud.message_label.text = ""
	t.check(not t.skills.ready(other, false, true, true) and world.hud.message_label.text.is_empty(), "AUTO passes on in silence: " + world.hud.message_label.text)
	# The automatic passes themselves, over the 4 s: a strike and a buff in the slots.
	var kept_slots: Array = world.quickslots.duplicate(true)
	for i: int in world.quickslots.size(): world.quickslots[i] = {}
	for pair: Array in [[0, "에너지 볼트"], [1, "실드"]]: world.quickslots[pair[0]] = {"kind":"skill", "id":pair[1], "skill_id":str(t.record(pair[1]).id), "auto":true}
	for i: int in 40:
		world._run_auto_combat_quickslots()
		world._run_auto_buff_quickslots(0.1)
		world._run_auto_area_quickslots()
	t.check(world.hud.message_label.text.is_empty() and not world.active_skill_buffs.has("실드") and world.active_skill_buffs.has("임페리얼 배리어"), "AUTO waits without a word: " + world.hud.message_label.text)
	world.quickslots = kept_slots
	t.check(not t.skills.cast(other, true) and world.hud.message_label.text == "마법을 사용할 수 없는 상태입니다.", "the press says why: '%s'" % world.hud.message_label.text)
	spells.tick(3.9)
	t.check(spells.blocks("CannotAttack"), "still held at 3.9 s")
	spells.tick(0.15)
	t.check(t.read_value(87928, "SpellBuffDuration") == 4.0 and not spells.blocks("CannotAttack") and t.skills.incoming_damage(foe, "melee", 500) == 0, "after 4 s it can act again, still in the barrier")
	t.check(spells.blocks("CannotTeleport") and spells.player_buffs.keys() == [-523] and is_equal_approx(float(spells.player_buffs[-523].remaining), 4.95), "a monster's debuff beside it keeps its own time: %s" % [spells.player_buffs])
	spells.player_buffs.clear()
	# 홀딩 포지션: 22 standing, 12 after a move, 22 again after ten seconds.
	t.current_job = "총사"
	t.arrange(["홀딩 포지션"], "라이플")
	t.cast("홀딩 포지션")
	t.pass_time(0.3)
	near(t.skills.stat("rangedHit"), value(52574, "RangeHit"), "홀딩 포지션 standing")
	world.player.global_position += Vector2(world.tile_size, 0)
	t.pass_time(0.2)
	near(t.skills.stat("rangedHit"), value(53564, "RangeHit"), "홀딩 포지션 after a move")
	t.pass_time(value(53564, "HoldPositionSecond") + 0.3)
	near(t.skills.stat("rangedHit"), value(52574, "RangeHit"), "홀딩 포지션 after standing again")
	# 클리어: the PvP reduction of its buff, after the heal.
	t.current_job = "기사"
	t.arrange(["클리어"], "한손검")
	world.hp = 100
	var before: float = world._pvp_stat("pvp_damage_reduction")
	t.cast("클리어")
	near(world._pvp_stat("pvp_damage_reduction") - before, value(68641, "PVPDamageReduction"), "클리어 PvP reduction")
	# 세인트 그레이스: damage taken comes back, up to its maximum.
	t.current_job = "신성검사"
	t.arrange(["세인트 그레이스"], "한손검")
	world.hp = 100
	t.cast("세인트 그레이스")
	world.hp = 100
	t.skills.heal_from_damage(50)
	near(world.hp - 100, 50 * value(58161, "SubstitueHealForPercent") / 1000000.0, "세인트 그레이스 heals from damage")
	t.skills.heal_from_damage(5000)
	near(world.hp - 100, minf(value(58161, "SubstitueHealForMaxDamage"), world._effective_max_hp() - 100), "up to its maximum")

## A value of one spell's own rows.
func spell(id: int, type: String) -> int: return t.read_value(id, type)

const BLADE := "다크 블레이드"
const AVENGER := "다크 블레이드(어벤져)"
const DIMENSION := "디멘션 블레이드"

func blade_on() -> bool: return t.skills.progression.is_on(t.record(BLADE))

## Pulls the slot down (ON) or up (OFF).
func pull(on: bool) -> void:
	t.world.skill_global_cooldown = 0
	t.world.quickslots[0] = {"kind":"skill", "id":BLADE, "skill_id":str(t.record(BLADE).id)}
	t.world._sync_quickslot_toggle(t.world.quickslots[0], on)

## The offset of a spot `cells` map cells away: the map is tilted, so a cell is
## 50 px along the screen's width and about 24 px along a map axis.
func at(cells: int, along: Vector2i = WIDE) -> Vector2:
	var cell: Vector2i = t.world._world_to_cell(t.world.player.global_position)
	return t.world._cell_to_world(cell + along * cells) - t.world._cell_to_world(cell)
const WIDE := Vector2i(1, 1)
const AXIS := Vector2i(1, 0)

## One automatic attack at `target`; true when it was the blade.
func swing(target: TwilightMonster, keep_delay: bool = false) -> bool:
	var world: Node = t.world
	if not keep_delay: world.skill_global_cooldown = 0
	world.auto_attack_timer = 0.0
	world.pending_attack.clear()
	world.player.cancel_attack()
	world.selected_monster = target
	world._attack(true)
	var shot: bool = world.pending_attack.has("original_skill")
	t.settle()
	return shot

## 다크 블레이드 34822 (ON) / 88762 (OFF) and what its two upgrades change.
func dark_blade() -> void:
	var world: Node = t.world
	var skills = t.skills
	t.current_job = "암흑기사"
	var kept_ground: Vector2 = t.ground
	var room: Vector2 = preload("res://tests/active_source_test_positions.gd").combat(world, [Vector2(world.tile_size, 0), Vector2(world.tile_size * 3, 0), at(9), at(9, AXIS)])
	t.check(room.is_finite() and absf(at(8).x) > 256.0, "open ground 9 cells wide, 8 cells are %s px" % at(8))
	t.ground = room
	var on_row: Dictionary = t.SOURCE.row("SpellClass", 34822)
	var off: int = spell(34822, "AttackChangeSpellToggleOff")
	var off_row: Dictionary = t.SOURCE.row("SpellClass", off)
	t.check(off == 88762 and int(on_row.CastRange) == 8 and int(off_row.CastRange) == 8, "the rows: OFF %d, %s and %s cells" % [off, on_row.CastRange, off_row.CastRange])
	var cost: int = world.STAT_EFFECTS523.skill_mp(world, {"mp":int(off_row.MPCost)})
	# OFF: a press is one blade, whatever melee weapon; no buff and no longer reach.
	for weapon: String in ["한손검", "도끼", "단검", "양손검", "창"]:
		t.arrange([BLADE], weapon)
		var reach: int = world._current_attack_range_cells()
		t.arrange([], weapon)
		t.check(reach == world._current_attack_range_cells() and reach < 8, "%s: %d cells with the skill OFF as without it" % [weapon, reach])
		t.arrange([BLADE], weapon)
		var far: TwilightMonster = t.spawn(at(7))
		# Above the maximum, any stat update in between would count as spent MP.
		world.mp = world._effective_max_mp()
		var mp: int = world.mp
		var hits: int = skills.event_counts.get(str(t.record(BLADE).id), 0)
		var landed: bool = false
		for i: int in 40:
			landed = t.cast(BLADE, far) and int(skills.event_counts.get(str(t.record(BLADE).id), 0)) > hits
			if i == 0: t.check(mp - world.mp == cost and absf(t.reuse(BLADE) - float(off_row.CastDelay) / 1000.0 * world._skill_cooldown_factor()) < 0.9, "%s OFF: %d MP, %.2f s" % [weapon, mp - world.mp, t.reuse(BLADE)])
			if landed: break
		t.check(landed and not blade_on() and world.active_skill_buffs.is_empty() and world._current_attack_range_cells() == reach, "%s OFF: hits at 7 cells, no switch, no buff, reach still %d" % [weapon, reach])
	t.arrange([BLADE], "한손검")
	var foe: TwilightMonster = t.spawn(Vector2(world.tile_size * 3, 0))
	t.check(t.cast(BLADE, foe) and not t.cast(BLADE, foe, true), "a second press waits for the reuse delay")
	t.check(not skills.auto_wants(t.record(BLADE), foe), "AUTO does not press it")
	# A shooting weapon has no blade.
	t.arrange([BLADE], "한손검")
	pull(true)
	hold("활")
	foe = t.spawn(Vector2(world.tile_size * 3, 0))
	var bow: int = world._current_attack_range_cells()
	t.check(skills.progression.plan_range_override() == 0 and not skills.progression.try_repeat(foe), "ON with a bow: its own %d cells, no blade" % bow)
	pull(false)
	t.check(not t.cast(BLADE, foe), "OFF with a bow: refused")
	# ON: every attack is the blade from 8 cells, 3 MP each, no reuse delay.
	t.arrange([BLADE], "한손검")
	foe = t.spawn(Vector2(world.tile_size * 3, 0))
	t.check(t.cast(BLADE, foe) and t.reuse(BLADE) > 1.0, "one OFF shot first")
	var left: float = t.reuse(BLADE)
	var before: int = world.mp
	pull(true)
	t.check(blade_on() and world.mp == before and world.pending_attack.is_empty(), "the pull switches it ON during the reuse delay, free and without a shot")
	t.check(world._current_attack_range_cells() == int(on_row.CastRange), "ON: attacks start at %d cells" % world._current_attack_range_cells())
	foe.global_position = world.player.global_position + at(7)
	world.player.camera.reset_smoothing() # a far target has to be on the screen
	world.player.camera.force_update_scroll()
	world.mp = 200
	before = world.mp
	var shots: int = 0
	for i: int in 10: shots += int(swing(foe))
	t.check(shots == 10 and before - world.mp == 10 * world.STAT_EFFECTS523.skill_mp(world, {"mp":int(on_row.MPCost)}), "ON: 10 attacks are %d blades for %d MP" % [shots, before - world.mp])
	# A shot costs MP alone, so it draws the bars, not the whole character.
	world.hud_publish_counts.full = 0
	world.skill_global_cooldown = 0
	world.pending_attack.clear()
	world.player.cancel_attack()
	t.check(skills.progression.try_repeat(foe) and int(world.hud_publish_counts.get("full", 0)) == 0, "a shot publishes no full HUD")
	t.settle()
	t.check(is_equal_approx(t.reuse(BLADE), left), "the shots leave the OFF reuse delay alone")
	t.check(absf(skills.progression.last_repeat_interval - world._normal_attack_interval()) < 0.001, "at the weapon's attack speed")
	# Without MP or silenced the plain attack is back with its own reach.
	world.mp = 0
	t.check(world._current_attack_range_cells() == 1 and not swing(foe), "no MP: 1 cell again")
	world.mp = 1000
	world.player.silence_remaining = 1.0
	t.check(world._current_attack_range_cells() == 1, "silenced: 1 cell again")
	world.player.silence_remaining = 0.0
	# Another skill's global delay holds the attack no more than a plain one,
	# and an attack that could not be the blade does not strike from its reach.
	for spot: Vector2 in [Vector2(world.tile_size, 0), at(7)]:
		foe.global_position = world.player.global_position + spot
		world.skill_global_cooldown = 0.3
		t.check(swing(foe, true) and is_equal_approx(world.skill_global_cooldown, 0.3), "a blade during another skill's global delay")
	t.check(skills.progression.waits_for_shot(foe), "no melee hit at 7 cells")
	foe.global_position = world.player.global_position + Vector2(world.tile_size, 0)
	t.check(not skills.progression.waits_for_shot(foe), "but one beside it")
	world.skill_global_cooldown = 0
	t.check(t.cast(BLADE, foe, true) and not blade_on(), "a press while ON switches it OFF")
	# The damage: the weapon attack times the row's scale.
	for case: Array in [[[BLADE], 1112], [[BLADE, AVENGER], 11898], [[BLADE, AVENGER, DIMENSION], 11898]]:
		t.arrange(case[0], "한손검")
		foe = t.spawn(Vector2(world.tile_size, 0))
		var scale: float = float(t.SOURCE.row("InvokeOption", case[1]).Param1) / 1000000.0
		var plain: int = t.lost([foe], func() -> void: skills.deal_damage({"id":"", "name":"", "attack_type":"melee"}, foe, Vector2.INF, false, {"amount":1000, "critical":false}))[0]
		for kind: String in ["on", "off"]:
			var got: int = t.lost([foe], func() -> void: skills.deal_damage(t.resolved(BLADE).attack_change523[kind], foe, Vector2.INF, false, {"amount":1000, "critical":false}))[0]
			t.check(absf(got - plain * scale) <= 1.0, "%s %s: %d of %d, scale %.1f" % [case[0][-1], kind, got, plain, scale])
	# The upgrades' reach is on four weapons with the switch OFF, ON is 8.
	for case: Array in [[[BLADE, AVENGER], 54752, 36192, 89122], [[BLADE, AVENGER, DIMENSION], 91244, 116494, 116504]]:
		for weapon: String in ["한손검", "도끼", "단검", "양손검", "창"]:
			t.arrange([], weapon)
			var base: int = world._current_attack_range_cells()
			t.arrange(case[0], weapon)
			var row: int = int(value(case[1], "ChangeWeaponAttackRange", t.catalog.source_weapon_type_id()))
			t.check((row > 0) == (weapon != "창"), "%s states %s: %d" % [case[0][-1], weapon, row])
			var want: int = row if row > 0 else base
			var first: int = world._current_attack_range_cells()
			pull(true)
			var during: int = world._current_attack_range_cells()
			pull(false)
			t.check([first, during, world._current_attack_range_cells()] == [want, 8, want], "%s %s: %s cells before, ON and after" % [case[0][-1], weapon, [first, during, world._current_attack_range_cells()]])
		var change: Dictionary = t.resolved(BLADE).attack_change523
		t.check(int(change.on.execution_spell_id) == case[2] and int(change.off.execution_spell_id) == case[3], "%s: spells %d, %d" % [case[0][-1], change.on.execution_spell_id, change.off.execution_spell_id])
	blade_reach()
	blade_pace()
	blade_picture()
	blade_hold()
	blade_kill()
	blade_save()
	t.ground = kept_ground
	# 트리플 애로우 keeps its 10 cells.
	t.current_job = "요정"
	t.arrange(["트리플 애로우"], "활")
	t.cast("트리플 애로우")
	t.check(world._current_attack_range_cells() == 10, "트리플 애로우 ON: %d cells" % world._current_attack_range_cells())

## CastRange 8 is eight map cells in every direction, OFF as ON.
func blade_reach() -> void:
	var world: Node = t.world
	for along: Vector2i in [WIDE, AXIS]:
		for cells: int in [7, 8, 9]:
			t.arrange([BLADE], "한손검")
			var foe: TwilightMonster = t.spawn(at(cells, along))
			world.player.camera.reset_smoothing()
			world.player.camera.force_update_scroll()
			t.check(world._weapon_cell_distance(foe) == cells, "%d cells along %s: %d px" % [cells, along, at(cells, along).length()])
			var got: Array = [t.cast(BLADE, foe), t.cast(BLADE)]
			pull(true)
			got.append(world._target_in_current_weapon_range(foe) and swing(foe))
			t.check(got == [cells <= 8, cells <= 8, cells <= 8], "OFF selected, OFF nearest, ON at %d cells along %s: %s" % [cells, along, got])
			foe.free()

## ON at 0.26 s a blow (under the 0.3 s global delay): every blow is a blade.
func blade_pace() -> void:
	var world: Node = t.world
	for spot: Vector2 in [Vector2(world.tile_size, 0), at(6)]:
		t.arrange([BLADE], "한손검")
		pull(true)
		var foe: TwilightMonster = t.spawn(spot)
		world.player.camera.reset_smoothing()
		world.player.camera.force_update_scroll()
		world.active_skill_buffs["시험 속도"] = {"remaining":999.0, "skill_id":"", "skill_stats":{"attackSpeed":150.0}, "speed":1.0}
		world._refresh_speed_modifiers()
		world.skill_global_cooldown = 0.0
		world.auto_attack_timer = 0.0
		var interval: float = 0.0
		var blades: int = 0
		var plain: int = 0
		for i: int in 300: # 5 s
			world.skill_global_cooldown = maxf(0.0, world.skill_global_cooldown - 1.0 / 60.0)
			world.auto_attack_timer = maxf(0.0, world.auto_attack_timer - 1.0 / 60.0)
			world.player._physics_process(1.0 / 60.0)
			world.combat_flights._physics_process(1.0 / 60.0)
			if world.auto_attack_timer > 0.0 or not world.pending_attack.is_empty(): continue
			world.selected_monster = foe
			world._attack(true)
			interval = maxf(interval, world.auto_attack_timer)
			if world.pending_attack.has("original_skill"): blades += 1
			elif not world.pending_attack.is_empty(): plain += 1
		world.active_skill_buffs.erase("시험 속도")
		world._refresh_speed_modifiers()
		t.check(interval > 0.2 and interval < 0.3 and plain == 0 and blades >= int(5.0 / (interval + 1.0 / 60.0)), "%s px, %.2f s: %d blades, %d plain in 5 s" % [spot, interval, blades, plain])
		foe.free()

## The blade in flight is the picture of the rows' own AmmoClass.
func blade_picture() -> void:
	for case: Array in [[[BLADE], 123392, 17256], [[BLADE, AVENGER], 126582, 17335], [[BLADE, DIMENSION], 339204, 28661], [[BLADE, AVENGER, DIMENSION], 341494, 28661]]:
		t.arrange(case[0], "한손검")
		var change: Dictionary = t.resolved(BLADE).attack_change523
		for shot: Dictionary in [change.on, change.off]:
			var flight: Dictionary = preload("res://scripts/animation/current523_ammo_flight.gd").source_spell_ammo(shot.source523_effect_row, int(shot.ammo523), t.world.player.original_source_preview)
			t.check([int(shot.ammo523), int(flight.get("flight", 0))] == [case[1], case[2]], "%s, spell %d: item %d flies as %d" % [case[0], shot.execution_spell_id, shot.ammo523, int(flight.get("flight", 0))])

## 어벤져's hold: the rows' chance on the ON blade, not on OFF, never on a
## monster that is immune, and it ends.
func blade_hold() -> void:
	var world: Node = t.world
	t.current_job = "암흑기사"
	t.arrange([BLADE, AVENGER], "한손검")
	var change: Dictionary = t.resolved(BLADE).attack_change523
	var hold_row: Dictionary = change.on.get("approx_tail523", {})
	t.check(not change.off.has("approx_tail523") and is_equal_approx(float(hold_row.get("hit_chance", 0)), spell(116764, "SpellHitProbabilityBase") / 1000000.0) and hold_row.get("duration") == [float(spell(116764, "SpellDebuffMinDuration")), float(spell(116784, "SpellDebuffMaxDuration"))], "the hold rows: %s" % [hold_row])
	var foe: TwilightMonster = t.spawn(Vector2(world.tile_size, 0))
	var sure: Dictionary = change.on.duplicate(true)
	sure.approx_tail523.hit_chance = 1.0
	for i: int in 60:
		if foe.hold_remaining <= 0.0: t.skills.impact(sure, foe)
	t.check(foe.hold_remaining > 1.9 and foe.hold_remaining <= 4.0, "held %.1f s" % foe.hold_remaining)
	foe._tick_hold(4.1)
	t.check(foe.hold_remaining <= 0.0, "and let go")
	foe = t.spawn(Vector2(world.tile_size, 0))
	foe.status_immunities = ["hold"]
	for i: int in 60: t.skills.impact(sure, foe)
	t.check(foe.hold_remaining <= 0.0, "an immune monster is never held")

## AmmoAttackBuffOnDie 91004 (116314: 16 s) -> 116264: SpellCastGroupClear 1584,
## SpellSuccessCooltime 1 s.
func blade_kill() -> void:
	var world: Node = t.world
	t.arrange([BLADE], "한손검")
	var shot: Dictionary = t.resolved(BLADE).attack_change523.off
	var rule: Dictionary = shot.get("source_kill_debuff", {})
	t.check(rule.get("duration") == [16.0, 16.0] and rule.source_debuff.on_kill == {"spell_id":116264, "groups":[spell(116264, "SpellCastGroupClear")], "throttle":1.0} and int(shot.source523.cast_group_effective) == spell(116264, "SpellCastGroupClear"), "the kill rows: %s" % [rule])
	var strike := func(foe: TwilightMonster) -> void:
		for i: int in 60:
			t.skills.impact(shot, foe)
			if foe.dead or not t.skills.status.debuffs.is_empty(): return
	# Killed by anything within the time.
	var foe: TwilightMonster = t.spawn(Vector2(world.tile_size, 0))
	strike.call(foe)
	world.skill_cooldowns[BLADE] = 3.0
	t.pass_time(10.0)
	t.check(t.reuse(BLADE) > 0.0, "a living target resets nothing")
	foe.take_damage(foe.hp, false, "other")
	t.pass_time(0.1)
	t.check(foe.dead and t.reuse(BLADE) == 0.0, "its death within 16 s resets the reuse delay")
	# Not twice within a second.
	foe = t.spawn(Vector2(world.tile_size, 0))
	world.skill_cooldowns[BLADE] = 3.0
	foe.hp = 1
	strike.call(foe)
	t.check(foe.dead and t.reuse(BLADE) == 3.0, "a second kill within 1 s does not")
	world._tick_skill_cooldowns(1.1)
	foe = t.spawn(Vector2(world.tile_size, 0))
	foe.hp = 1
	strike.call(foe)
	t.check(foe.dead and t.reuse(BLADE) == 0.0, "after 1 s it does, on the killing shot itself")
	# Too late, and a target the blade never hit.
	world.skill_cooldowns.clear()
	foe = t.spawn(Vector2(world.tile_size, 0))
	strike.call(foe)
	t.pass_time(16.2)
	world.skill_cooldowns[BLADE] = 3.0
	foe.take_damage(foe.hp, false, "other")
	t.pass_time(0.1)
	t.check(foe.dead and t.reuse(BLADE) == 3.0, "17 s later nothing is left")
	foe = t.spawn(Vector2(world.tile_size, 0))
	foe.take_damage(foe.hp, false, "other")
	t.pass_time(0.1)
	t.check(foe.dead and t.reuse(BLADE) == 3.0, "nor by another monster's death")

## The switch is kept like the other ones; the 24 s buff of an older save goes.
func blade_save() -> void:
	var skills = t.skills
	var world: Node = t.world
	var id: String = str(t.record(BLADE).id)
	for on: bool in [true, false]:
		t.arrange([BLADE], "한손검")
		if on: pull(true)
		var saved: Dictionary = JSON.parse_string(JSON.stringify(skills.export_state()))
		skills.progression.on = {id:not on}
		skills.import_state(saved)
		t.check(blade_on() == on, "saved %s loads the same" % on)
	t.arrange([BLADE, AVENGER], "한손검")
	var old: Dictionary = JSON.parse_string(JSON.stringify(skills.export_state()))
	world.active_skill_buffs[BLADE] = {"remaining":20.0, "skill_id":id, "skill_stats":{"referenceReach":408.0, "meleeDamage":-3.0, "meleeHit":5.0}, "stealth":false, "break_on_damage":false, "break_on_attack":false, "drain_mp_percent":0.0, "speed":1.0, "reference_hit_status":"hold"}
	world.skill_cooldowns[BLADE] = 17.0
	skills.import_state(old)
	t.pass_time(0.1)
	t.check(not world.active_skill_buffs.has(BLADE) and not blade_on() and world._current_attack_range_cells() == 2, "an old save's timed buff is dropped: %s, %d cells" % [world.active_skill_buffs.keys(), world._current_attack_range_cells()])
	world._tick_skill_cooldowns(17.1)
	t.check(t.cast(BLADE, t.spawn(Vector2(world.tile_size, 0)), true), "and its old reuse delay runs out")
