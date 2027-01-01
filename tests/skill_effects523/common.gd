extends RefCounted
## Common spells and 기사 타운트 on their original rows: where an area lies, what
## a heal adds for SP, how far 텔레포트 and 타운트 reach. Expectations come from
## the rows.
const JOB := "요정"
## [name, Land, X, Y]
const PLACES: Array = [["오만의 탑 2층", 22802, 32730, 32803, 32730, 32803], ["기르타스 레이드", 47242, 32860, 32844, 32881, 32864],
	["켄트 내성", 22803, 32719, 32781, 32754, 32813], ["기란 마을", 4, 33436, 32808, 33446, 32818]]
const ENTRY: Array = ["NoTeleport", "NoTeleportCome", "TurnOffAutoForTeleport", "LandPlayerSocketTimeoutSecond", "ObjectLazyLoad", "IdleTime", "UsableCallClan", "LandCondition", "CompetitionDungeonLand", "BlockLoginEnter", "InnerCastle", "NoBookmark", "NpcBuff", "NoPurplePushOnDie", "MinLevel", "CloseTime", "NoDropItem", "NoLoseExperience", "Underground", "NoSpell", "RemoveBuffOnLeave", "NoHellVirtuePoint", "NoHellKillCount", "AlwaysWakeNpc"]
var t

func run(suite) -> void:
	t = suite
	areas()
	cone()
	elements()
	ammo_attacks()
	heals()
	detection()
	taunt()
	turn_undead()
	mana_drain()
	remove_curse()
	teleport()
	let_go()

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
	for entry: Array in [["요정", "콜 라이트닝", 58, "physical"], ["요정", "파이어 볼", 51, "fire"], ["요정", "콘 오브 콜드", 59, "water"], ["신성검사", "저지먼트", 41541, "physical"], ["요정", "버닝 웨폰", 88, "fire"]]:
		job(entry[0], [entry[1]], "한손검")
		t.check(str(t.resolved(entry[1]).element) == entry[3], "%s is %s: %s" % [entry[1], entry[3], t.resolved(entry[1]).element])

## A skill whose row names only what it shoots (AmmoClassID, no damage row) is
## an attack of the worn weapon: it had a made-up power of 62 to 92.
func ammo_attacks() -> void:
	var skills: Object = t.skills
	for entry: Array in [["신성검사", "저지먼트", "한손검"], ["마검사", "소닉 블레이드", "한손검"], ["다크엘프", "쉐도우 스텝", "이도류"], ["요정", "버닝 웨폰", "한손검"], ["사신", "제노사이드", "사이드"]]:
		job(entry[0], [entry[1]], entry[2])
		var skill: Dictionary = t.resolved(entry[1])
		t.check(bool(skill.get("source523_weapon_attack", false)) and skill.attack_type == "melee", "%s is a weapon attack" % entry[1])
		var foe = t.spawn(Vector2(40, 0))
		var sums: Array = [0.0, 0.0]
		for i: int in 600:
			sums[0] += float(skills._roll_skill_damage(skill, foe).amount)
			sums[1] += float(t.world._normal_hit_damage_roll(foe, "melee", {}, -1).damage)
		t.evidence["weapon attack " + entry[1]] = [sums[0] / 600.0, sums[1] / 600.0]
		t.check(absf(sums[0] / sums[1] - 1.0) < 0.12, "%s hits as the weapon: %s" % [entry[1], t.evidence["weapon attack " + entry[1]]])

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

	teleport_refusals()
	teleport_places()

const SCROLL := 313 # 순간이동 주문서
const SCROLL_USE = preload("res://scripts/loot/source523_item_effects.gd")

## What the skill's press and the scroll's use say here and now: [moved or
## would move, MP paid, reuse left].
func skill_moves() -> Array:
	var world = t.world
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0
	world.mp = world._effective_max_mp()
	var mp: int = world.mp
	var from: Vector2 = world.player.global_position
	world.hud.message_label.text = ""
	var cast: bool = t.skills.cast(t.record("텔레포트"), true)
	return [cast and world.player.global_position != from, mp - world.mp, world.skill_cooldowns.size()]

func scroll_moves() -> bool:
	return SCROLL_USE.prepare(t.world, t.CASH.native_record(t.world, SCROLL), "teleport").get("ok", false)

## One rule with the scroll: held, stunned, feared or under CannotTeleport it
## goes nowhere and costs nothing.
func teleport_refusals() -> void:
	job("요정", ["텔레포트"], "활")
	var world = t.world
	var from: Vector2 = world.player.global_position
	var free: Array = skill_moves()
	t.check(free[0] and free[1] > 0 and scroll_moves(), "both move from an open field: %s" % [free])
	var states: Dictionary = {
		"CannotTeleport": func(on: bool) -> void:
			if on: world.patch523_npc_spells.player_buffs[-80] = {"values":{"CannotTeleport":1}}
			else: world.patch523_npc_spells.player_buffs.erase(-80),
		"hold": func(on: bool) -> void: world.player.hold_remaining = 5.0 if on else 0.0,
		"stun": func(on: bool) -> void: world.player.stun_remaining = 5.0 if on else 0.0,
		"fear": func(on: bool) -> void: world.player.fear_remaining = 5.0 if on else 0.0}
	for name: String in states:
		world.player.global_position = from
		states[name].call(true)
		var told: Array = skill_moves()
		t.check(told == [false, 0, 0] and not str(world.hud.message_label.text).is_empty() and not scroll_moves(), "%s stops both, nothing paid: %s, %s" % [name, told, world.hud.message_label.text])
		states[name].call(false)
		t.check(world.consumable_service.teleport_refusal().is_empty(), "%s is over" % name)
	world.player.global_position = from

## Places: a NoTeleport Land asks neither (user decision 2026-12-03, #1184), and
## both stay on that Land; a village lets the skill go too (2026-12-19).
func teleport_places() -> void:
	var world = t.world
	for place: Array in PLACES:
		world.level = 90
		var entered: Dictionary = world.content523_enter_land(place[1], place.slice(2), ENTRY)
		if not t.check(entered.get("ok", false), "test setup, %s: %s" % [place[0], entered.get("reason", "")]): continue
		world._clear_monsters()
		var land: int = int(world.field_map.data.source_land_id)
		var rules: Array = world._current523_aden_play_controller.area_declarations(world.player.global_position)
		var from: Vector2 = world.player.global_position
		job("요정", ["텔레포트"], "활") # puts the player on the suite's own ground
		world.player.global_position = from
		var scroll: bool = scroll_moves()
		var skill: Array = skill_moves()
		t.evidence["teleport " + str(place[0])] = {"rules":rules, "scroll":scroll, "skill":skill, "safe":world.field_map.is_safe(from), "land":land, "px":from.distance_to(world.player.global_position)}
		t.check(skill[0] == scroll and int(world.field_map.data.source_land_id) == land and world._is_walkable_world(world.player.global_position), "%s: the skill does as the scroll, on the same Land: %s, %s" % [place[0], skill, scroll])
		t.check(skill[0] and rules.has("NoTeleport") == (place[1] in [22802, 47242]), "%s lets both go: %s" % [place[0], rules])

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

## RemoveSelectedBySpell ("적 타겟팅 해제") or a buff's StopActionByTargetting: the cast makes everyone after the
## player let go once, wherever they stand. [class, skills, weapon, the row's spell or buff]
const LETS_GO: Array = [["투사", ["드래곤 포스"], "체인소드", 69173], ["마검사", ["라이프 스트림"], "마검", 97282], ["마검사", ["트리니티"], "마검", 96242],
	["다크엘프", ["쉐도우 대시"], "이도류", 65478], ["총사", ["대시"], "라이플", 105411], ["총사", ["대시", "대시(트루퍼)"], "라이플", 105451], ["총사", ["이머전시 케어"], "라이플", 57972],
	["신성검사", ["세인트 체이서"], "한손검", 118114], ["신성검사", ["세인트 체이서", "세인트 체이서(디바인)"], "한손검", 118124],
	["사신", ["고스트 바디"], "사이드", 63234], ["뇌신", ["플래시"], "창", 69381], ["뇌신", ["플래시", "플래시(미스틱)"], "창", 69781], ["암흑기사", ["다크 디멘션"], "한손검", 57004],
	["암흑기사", ["할루시네이션"], "한손검", 77112], ["마법사", ["앱솔루트 배리어"], "지팡이", 351], ["마법사", ["인비지블리티"], "지팡이", 252],
	["다크엘프", ["쉐도우 하이딩"], "이도류", 21523], ["군주", ["임페리얼 배리어"], "한손검", 55671], ["뇌신", ["플라즈마 다이브"], "창", 70051]]
func let_go() -> void:
	for line: Array in LETS_GO:
		job(line[0], line[1], line[2])
		t.world.hp = int(t.world._effective_max_hp() * 0.3)
		var target = t.spawn(Vector2(96, 0))
		var after = t.spawn(Vector2(-300, 0))
		after.aggro_remaining = 9.0
		var strike: int = after.motion.begin_attack(0.6, Vector2.RIGHT)
		var used: bool = t.cast(line[1][0], target)
		t.check((t.read_value(line[3], "RemoveSelectedBySpell") == 1 or stops(line[3])) and used and after.aggro_remaining == 0.0, "%s (%d) shakes off its pursuers: %s, %s left" % [line[1][-1], line[3], used, after.aggro_remaining])
		t.check(strike >= 0 and after.motion.active, "%s: a strike already begun goes on" % line[1][-1])
		if line[1][0] == "할루시네이션": t.check(t.world._is_player_translucent() and not t.world.is_player_concealed(), "its caster is drawn half transparent, not hidden")
	# 사이드 그랩(레퀴엠) without a target: the dash 93043 has the row.
	job("사신", ["사이드 그랩", "사이드 그랩(레퀴엠)"], "사이드")
	var behind = t.spawn(Vector2(-500, 0)) # out of its 6 cells
	behind.aggro_remaining = 9.0
	var dashed: bool = t.cast("사이드 그랩")
	t.check(t.read_value(93043, "RemoveSelectedBySpell") == 1 and dashed and behind.aggro_remaining == 0.0, "사이드 그랩(레퀴엠) without a target (93043): %s, %s left" % [dashed, behind.aggro_remaining])
	# One without the row keeps them.
	job("기사", ["쇼크 스턴"], "양손검")
	var struck = t.spawn(Vector2(48, 0))
	var chasing = t.spawn(Vector2(-300, 0))
	chasing.aggro_remaining = 9.0
	t.check(t.cast("쇼크 스턴", struck) and chasing.aggro_remaining == 9.0, "쇼크 스턴 leaves them on")

func stops(buff: int) -> bool:
	return t.catalog.source523.buff_data(buff).bonuses.any(func(entry: Dictionary) -> bool: return str(entry.type.Name) == "StopActionByTargetting" and int(entry.bonus.Value) == 1)
