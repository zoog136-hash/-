extends "res://tests/urakan_camouflage_main_test.gd"
## 뱅가드 (55454 -> 99011, 99001, 99321, 99871), 위크 엘리멘탈 (95292 -> 95302,
## 95312, 95322, 95332) and 플라잉 소드 (96412 -> BuffClass 80172) on actual Main:
## every expected number is read from the original rows.
const SHOUT: String = "뱅가드"
const LOOK: String = "위크 엘리멘탈"
const FLYING: String = "플라잉 소드"
const RIPOSTE: String = "리포스트"
const EXPOSED: int = 80951
const AWAKE: int = 81011
const SLOWED: int = 81881
const CELL: float = 48.0

func marker() -> String: return "VANGUARD_WEAK_FLYING"

func spell(id: int, type: String) -> int: return value(id, type, "SpellBonus")

func cases() -> void:
	world.ai_users.set_enabled(false)
	ground = POSITIONS.combat(world, [Vector2(230, 0), Vector2(-230, 0), Vector2(0, 230), Vector2(0, -230)])
	if not check(ground.is_finite(), "open ground outside the villages"): return
	original_domains()
	shout_record()
	shout_areas()
	shout_choice()
	shout_chances()
	shout_misses()
	shout_silence()
	shout_refusals()
	shout_awake()
	shout_riposte()
	shout_auto()
	shout_users()
	weak_rows()
	weak_cast()
	weak_auto()
	flying()
	await saved()
	await ends()

# ------------------------------------------------------------------- 뱅가드

func pack(reaches: Array) -> Array:
	return range(reaches.size()).map(func(index: int) -> TwilightMonster: return spawn(Vector2(float(reaches[index]), 0).rotated(float(index) * 0.7)))

func shout(foes: Array) -> Array:
	world.mp = 5000
	return lost(foes, func() -> void: check(cast(SHOUT), "뱅가드 starts"))

func exposed(foe: TwilightMonster) -> bool: return foe.is_silenced() and skills.status.has_source_debuff(foe, EXPOSED)
func slowed(foe: TwilightMonster) -> bool: return skills.status.has_source_debuff(foe, SLOWED)

func shout_record() -> void:
	arrange("기사", [SHOUT], "양손검")
	var row: Dictionary = SOURCE.row("SpellClass", 55454)
	var record: Dictionary = catalog.resolve(catalog.record_for(SHOUT))
	check(int(record.mp) == int(row.MPCost) and record.get("items", {}).values() == [int(row.SpellMaterialItemAmount)] and is_equal_approx(float(record.cooldown), float(row.CastDelay) / 1000.0) and int(record.minimum_level) == 80, "its MP, material, reuse and level: %s %s %s" % [record.mp, record.items, record.cooldown])
	check(record.get("approx_weapon_types", []).is_empty(), "no weapon row, no weapon condition")
	for key: String in ["reference_self_buff", "debuff", "status", "slow"]: check(not record.has(key), "no invented %s" % key)
	for stat: String in ["attackSpeed", "stunHit"]: check(not record.stats.has(stat), "no invented %s" % stat)
	var text: String = str(record.desc)
	check(text.contains("5칸 내 적 3명") and text.contains("65% 확률로 4초간 기술 사용 불가") and text.contains("30% 확률로 10초간 이동 속도 60% 감소"), "the text names what it does: %s" % text)

func shout_areas() -> void:
	var strike: Dictionary = SOURCE.row("SpellClass", 99011)
	var near: Dictionary = SOURCE.row("SpellClass", 99871)
	arrange("기사", [SHOUT], "양손검")
	var edge: float = float(strike.TargetAreaRadius) * CELL
	var inner: float = float(near.TargetAreaRadius) * CELL
	var least: int = spell(99011, "SpellDamageBase") + spell(99011, "SpellDamageDiceNumber")
	var hits: Dictionary = {}
	for i: int in 12:
		arrange("기사", [SHOUT], "양손검")
		var foes: Array = pack([edge - 4.0, edge + 6.0])
		var mp: int = world.mp
		var harm: Array = shout(foes)
		check(harm[1] == 0 and not foes[1].is_silenced() and not slowed(foes[0]), "nothing beyond %d cells, no slow beyond %d" % [int(strike.TargetAreaRadius), int(near.TargetAreaRadius)])
		check(harm[0] == 0 or harm[0] >= least, "base and dice on the weapon hit: %d" % harm[0])
		check(world.mp < mp and float(world.skill_cooldowns.get(SHOUT, 0.0)) > 0.0, "it costs MP and has its reuse time")
		hits[harm[0] > 0] = true
	check(hits.has(true), "the edge of %d cells is struck" % int(strike.TargetAreaRadius))
	# Everyone within three cells can be slowed, only three are struck.
	arrange("기사", [SHOUT], "양손검")
	world.rng.seed = 523
	var slows: Array = [0, 0, 0, 0, 0, 0]
	var most: int = 0
	for i: int in 40:
		skills.status.clear()
		for child: Node in world.monsters_root.get_children(): child.free()
		var foes: Array = pack([40, 60, 80, 100, 120, inner - 4.0])
		var harm: Array = shout(foes)
		most = maxi(most, harm.filter(func(amount: int) -> bool: return amount > 0).size())
		check(harm.slice(3) == [0, 0, 0], "the three nearest are struck: %s" % [harm])
		for index: int in foes.size(): slows[index] += int(slowed(foes[index]))
	check(most == int(strike.TargetLimitCount), "at most %d are struck: %d" % [int(strike.TargetLimitCount), most])
	check(slows.min() > 0, "99871 has no target limit: %s" % [slows])

func shout_choice() -> void:
	check(spell(99011, "PreferSelectedTarget") == 1, "the row prefers the chosen target")
	arrange("기사", [SHOUT], "양손검")
	var struck: Array = [0, 0, 0, 0]
	for i: int in 12:
		skills.status.clear()
		for child: Node in world.monsters_root.get_children(): child.free()
		var foes: Array = pack([50, 70, 90, 200])
		world.selected_monster = foes[3]
		var harm: Array = shout(foes)
		for index: int in 4: struck[index] += int(harm[index] > 0)
	check(struck[3] > 0 and struck[2] == 0 and struck[0] > 0, "the chosen one takes the third's place: %s" % [struck])
	world.selected_monster = null

## The parts alone, without the cost: `count` times on one target.
func bursts(foe: TwilightMonster, count: int) -> Dictionary:
	var skill: Dictionary = catalog.resolve(catalog.record_for(SHOUT))
	var seen: Dictionary = {"hit":0, "exposed":0, "slowed":0, "missed and exposed":0}
	for i: int in count:
		skills.status.clear()
		foe.silence_remaining = 0.0
		var before: int = foe.hp
		skills.approx_pc_area_after_buff(skill)
		var hit: bool = foe.hp < before
		seen.hit += int(hit)
		seen.exposed += int(exposed(foe))
		seen.slowed += int(slowed(foe))
		seen["missed and exposed"] += int(not hit and exposed(foe))
	return seen

func rate_near(seen: int, count: int, chance: float, label: String) -> void:
	check(absf(seen - count * chance) < 5.0 * sqrt(count * chance), "%s about %.1f%%: %d of %d" % [label, chance * 100.0, seen, count])

func shout_chances() -> void:
	arrange("기사", [SHOUT], "양손검")
	var foe: TwilightMonster = spawn(Vector2(60, 0))
	foe.silence_resistance = 0
	world.rng.seed = 523
	var base: float = spell(99011, "SpellHitProbabilityBase") / 1000000.0
	var seen: Dictionary = bursts(foe, 600)
	evidence["600 bursts"] = seen
	rate_near(seen.exposed, 600, base, "무방비")
	rate_near(seen.slowed, 600, spell(99871, "SpellHitProbabilityBase") / 1000000.0, "슬로우")
	# SpellHitProbabilityByLevel: Multiplier %p for each level, within Min and Max.
	var own_level: int = foe.monster_level
	for part: Dictionary in catalog.resolve(catalog.record_for(SHOUT)).approx_pc_area_after_buff.parts:
		for node: Dictionary in part.nodes:
			if str(node.effect) != "debuff": continue
			var row: int = 99871 if float(node.modifiers.get("source_move_decrease_pct", 0.0)) > 0.0 else 99011
			var rolled: Dictionary = node.merged({"status_chance":node.hit_chance})
			for difference: int in [-20, -5, 0, 5, 30]:
				foe.monster_level = world.level - difference
				var expected: float = clampf(spell(row, "SpellHitProbabilityBase") / 1000000.0 + spell(row, "SpellHitProbabilityMultiplier") / 100.0 * difference, maxf(0.0, spell(row, "SpellHitProbabilityMin") / 1000000.0), spell(row, "SpellHitProbabilityMax") / 1000000.0)
				var rate: float = skills.status.chance(rolled, foe, world) if node.has("status") or node.has("resistance") else skills.status.row_chance(node, float(node.hit_chance), foe, world)
				check(spell(row, "SpellHitProbabilityByLevel") == 1 and is_equal_approx(rate, expected), "%d at %+d levels: %s of %s" % [row, difference, rate, expected])
	foe.monster_level = own_level
	# SpellHitProbabilityMin holds against a high resistance, immunity does not give way.
	foe.silence_resistance = 90
	seen = bursts(foe, 400)
	rate_near(seen.exposed, 400, spell(99011, "SpellHitProbabilityMin") / 1000000.0, "무방비 at 90% resistance: the row's minimum")
	foe.status_immunities = ["silence"]
	check(bursts(foe, 60).exposed == 0, "an immune target is never 무방비")
	foe.status_immunities = []
	# Lengths of the rows.
	foe.silence_resistance = 0
	var skill: Dictionary = catalog.resolve(catalog.record_for(SHOUT))
	for i: int in 200:
		skills.approx_pc_area_after_buff(skill)
		if exposed(foe) and slowed(foe): break
		skills.status.clear()
		foe.silence_remaining = 0.0
	check(is_equal_approx(foe.silence_remaining, float(spell(99011, "SpellDebuffMaxDuration"))), "무방비 lasts %d s: %s" % [spell(99011, "SpellDebuffMaxDuration"), foe.silence_remaining])
	check(is_equal_approx(skills.status.modifier(foe, "source_move_decrease_pct"), value(SLOWED, "MoveSpeedDecrease") / 10000.0), "슬로우 by the row's %d" % value(SLOWED, "MoveSpeedDecrease"))
	skills.status.tick(float(spell(99871, "SpellDebuffMaxDuration")) - 0.1)
	check(slowed(foe) and not skills.status.has_source_debuff(foe, EXPOSED), "after 9.9 s only the slow is left")
	skills.status.tick(0.2)
	check(not slowed(foe) and skills.status.modifier(foe, "source_move_decrease_pct") == 0.0, "and it ends after %d s" % spell(99871, "SpellDebuffMaxDuration"))

func shout_misses() -> void:
	arrange("기사", [SHOUT], "양손검")
	var foe: TwilightMonster = spawn(Vector2(60, 0))
	foe.silence_resistance = 0
	skills.status.set_modifiers(foe, "test", 100.0, {"source_melee_evasion":10000.0})
	check(skills.hit_chance({"attack_type":"melee"}, foe) < 0.1, "a target that is hard to hit")
	world.rng.seed = 523
	var skill: Dictionary = catalog.resolve(catalog.record_for(SHOUT))
	var seen: Array = [0, 0]
	for i: int in 300:
		foe.silence_remaining = 0.0
		var before: int = foe.hp
		skills.approx_pc_area_after_buff(skill)
		seen[0] += int(foe.hp < before)
		seen[1] += int(foe.hp == before and foe.is_silenced())
	evidence["evading target, hits and 무방비 without a hit"] = seen
	check(spell(99011, "IgnoreAttackResult") == 1 and seen[0] < 45 and seen[1] > 130, "a missed hit does no damage and still decides 무방비: %s" % [seen])

## 무방비: no spells and no skills for a monster.
func shout_silence() -> void:
	for type: String in ["CannotCastSpell", "CannotCastSkill", "CannotUseItem", "CannotTeleport"]: check(value(EXPOSED, type) == 1, "80951 %s" % type)
	arrange("기사", [SHOUT], "양손검")
	var mage: TwilightMonster = spawn(Vector2(60, 0))
	mage.attack_type = "magic"
	mage.silence_resistance = 0
	var native: Dictionary = {"native":true, "through_silence":false, "cost":0, "reach":0.0}
	var npc = world.patch523_npc_spells
	check(mage.current_attack_type() == "magic" and npc._usable(mage, native), "a monster that casts")
	for i: int in 30:
		if mage.is_silenced(): break
		cast(SHOUT)
	check(exposed(mage) and mage.current_attack_type() == "melee" and not npc._usable(mage, native), "무방비 it casts neither its magic nor its spells")
	mage._tick_silence(float(spell(99011, "SpellDebuffMaxDuration")) + 0.1)
	check(mage.current_attack_type() == "magic" and npc._usable(mage, native), "and both again afterwards")

func shout_refusals() -> void:
	arrange("기사", [SHOUT], "양손검")
	var foe: TwilightMonster = spawn(Vector2(60, 0))
	check(cast(SHOUT), "it starts")
	var state: Array = [world.mp, foe.hp]
	world.skill_global_cooldown = 0.0
	check(not cast(SHOUT, true) and [world.mp, foe.hp] == state, "refused in its reuse time")
	world.active_skill_buffs.clear()
	world.skill_cooldowns.clear()
	var item: String = catalog.resolve(catalog.record_for(SHOUT)).items.keys()[0]
	var held: Variant = world.inventory.get(item)
	world.inventory.erase(item)
	check(not skills.cast(catalog.record_for(SHOUT), true) and [world.mp, foe.hp] == state and not world.active_skill_buffs.has(SHOUT), "refused without its material")
	world.inventory[item] = held if held != null else 100
	world.mp = 1
	check(not cast(SHOUT) and world.mp == 1 and foe.hp == state[1], "refused without MP")
	world.mp = 5000
	world.player.silence_remaining = 3.0
	check(not cast(SHOUT) and foe.hp == state[1], "refused while silenced")
	world.player.silence_remaining = 0.0
	world.hp = 0
	check(not cast(SHOUT) and foe.hp == state[1], "refused when dead")
	world.hp = world._effective_max_hp()
	foe.global_position = ground + Vector2(3000, 0)
	check(cast(SHOUT) and world.active_skill_buffs.has(SHOUT), "with nobody near a press still awakens the caster")

## 각성: 81011 for eight seconds.
func shout_awake() -> void:
	arrange("기사", [SHOUT], "양손검")
	var attacker: float = world._pvp_stat("pvp_damage_reduction_pct")
	check(cast(SHOUT), "it starts")
	var buff: Dictionary = world.active_skill_buffs[SHOUT]
	check(is_equal_approx(float(buff.remaining), float(spell(99001, "SpellBuffDuration"))), "각성 for %d s: %s" % [spell(99001, "SpellBuffDuration"), buff.remaining])
	check(value(AWAKE, "IgnoreDamageMotionDelay") == 1 and skills.stat("ignoreDamageMotion") == 1.0, "no hit motion")
	world.player.motion.hit_clock = 0.0
	world.player.show_received_damage(50)
	check(world.player.motion.hit_clock == 0.0, "a hit does not flinch the player")
	check(is_equal_approx(world._pvp_stat("pvp_damage_reduction_pct") - attacker, value(AWAKE, "PVPDamageReductionPercent") / 10000.0), "%s%% less damage from users" % (value(AWAKE, "PVPDamageReductionPercent") / 10000.0))
	check(skills.stat("attackSpeed") == 0.0 and skills.stat("stunHit") == 0.0, "no invented attack speed, no stun bonus")
	world._tick_skill_buffs(float(buff.remaining) + 0.1)
	check(not world.active_skill_buffs.has(SHOUT) and skills.stat("ignoreDamageMotion") == 0.0 and is_equal_approx(world._pvp_stat("pvp_damage_reduction_pct"), attacker), "all of it ends together")

## 81191 raises the options of 리포스트 for seven seconds.
func shout_riposte() -> void:
	arrange("기사", [SHOUT, RIPOSTE], "양손검")
	var foe: TwilightMonster = spawn(Vector2(60, 0))
	var record: Dictionary = catalog.record_for(RIPOSTE)
	var own: float = float(record.proc_chance)
	var added: float = 0.0
	for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", 81191):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		if int(SOURCE.row("InvokeOption", int(bonus.BonusApplicationTargetID)).get("Param1", 0)) == 17481: added = float(bonus.Value) / 1000000.0
	var ripostes := func(count: int) -> int:
		var before: int = int(skills.local_runtime.proc_events.get(str(record.id), 0))
		for i: int in count:
			world.mp = 5000
			skills.local_runtime.cooldowns.clear()
			skills.local_runtime.incoming(foe, "melee", 100)
		return int(skills.local_runtime.proc_events.get(str(record.id), 0)) - before
	world.rng.seed = 523
	rate_near(ripostes.call(1000), 1000, own, "리포스트 alone")
	check(cast(SHOUT) and added > 0.0, "뱅가드 with 리포스트")
	rate_near(ripostes.call(1000), 1000, own + added, "리포스트 raised by %.0f%%p" % (added * 100.0))
	world._tick_skill_buffs(float(spell(99321, "SpellBuffDuration")) + 0.05)
	check(world.active_skill_buffs.has(SHOUT), "각성 outlasts it")
	rate_near(ripostes.call(1000), 1000, own, "리포스트 after %d s" % spell(99321, "SpellBuffDuration"))

func shout_auto() -> void:
	arrange("기사", [SHOUT], "양손검")
	var item: Dictionary = catalog.resolve(catalog.record_for(SHOUT)).items
	for name: String in item: world.inventory[name] = int(item[name]) * 5
	world.skill_global_cooldown = 0.0
	skills.clear_auto_area_targets()
	check(not skills.auto_wants(catalog.record_for(SHOUT)), "AUTO keeps it while nobody is near")
	var foe: TwilightMonster = spawn(Vector2(world.tile_size, 0))
	skills.clear_auto_area_targets()
	check(skills.auto_wants(catalog.record_for(SHOUT), foe), "and uses it beside an enemy")
	cast(SHOUT)
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0.0
	check(not skills.auto_wants(catalog.record_for(SHOUT), foe), "not while 각성 runs")

func shout_users() -> void:
	arrange("기사", [SHOUT], "양손검")
	world.ai_users.set_enabled(true)
	var user = world.ai_users.spawn_one()
	for i: int in 12:
		if user != null and world.ai_users.excluded_from_nearest(user): break
		user = world.ai_users.spawn_one()
	if not check(user != null and world.ai_users.excluded_from_nearest(user), "a user who is no enemy"): return
	for actor: Node in world.monsters_root.get_children(): actor.set_physics_process(false)
	user.max_hp = 1000000
	user.hp = user.max_hp
	user.silence_resistance = 0
	user.global_position = ground + Vector2(60, 0)
	var skill: Dictionary = catalog.resolve(catalog.record_for(SHOUT))
	for i: int in 20: skills.approx_pc_area_after_buff(skill)
	check(user.hp == user.max_hp and not user.is_silenced() and not slowed(user) and world.ai_users.excluded_from_nearest(user), "is left alone: the row names enemy users")
	world.ai_users.on_player_hits_ai(user)
	if check(not world.ai_users.excluded_from_nearest(user), "a user who is one"):
		for i: int in 40:
			if exposed(user): break
			user.hp = user.max_hp
			skills.approx_pc_area_after_buff(skill)
		check(exposed(user) and user.hp < user.max_hp, "is struck and 무방비")
		user.hp = user.max_hp / 10
		user.potions = 3
		user.potion_cooldown = 0.0
		var weak: int = user.hp
		check(not user.drink_potion() and user.hp == weak and user.potions == 3, "it drinks no potion (CannotUseItem)")
		user.potions = 0
		user._think()
		check(not user.retreating, "and goes home by no teleport (CannotTeleport)")
		user.attack_type = "magic"
		user.configured_attack_range = 300.0
		check(user.current_attack_type() == "melee" and user.current_attack_range() <= user.MELEE_CELL, "its magic is silenced: %s %s" % [user.current_attack_type(), user.current_attack_range()])
		user.foe = world.player
		user.foe_kind = "player"
		user.motion.cancel_attack()
		user.attack_cooldown = 0.0
		user._act(0.05)
		check(user.motion.active and user._strike_kind == "melee", "it strikes by hand")
		user.motion.cancel_attack()
		skills.status.tick(float(spell(99011, "SpellDebuffMaxDuration")) + 0.1)
		user._tick_silence(float(spell(99011, "SpellDebuffMaxDuration")) + 0.1)
		user.potions = 3
		check(user.current_attack_type() == "magic" and user.current_attack_range() == 300.0 and user.drink_potion(), "magic, reach and potion are back after it")
	world.ai_users.actors.clear()
	for actor: Node in world.monsters_root.get_children(): actor.free()
	world.ai_users.state.purple.clear()
	world.ai_users.set_enabled(false)

# ------------------------------------------------------------ 위크 엘리멘탈

const CHANNELS: Dictionary = {1:["fire", "불"], 2:["water", "물"], 3:["wind", "바람"], 4:["earth", "땅"]}

func chosen_row(element: int) -> int:
	for link: Dictionary in SOURCE.related("SpellBonus", "SpellClassID", 95292):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		if str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name) == "SelectedSpellClassID" and int(bonus.BonusApplicationTypeID) == 3 and int(bonus.BonusApplicationTargetID) == element: return int(bonus.Value)
	return 0

func weak_rows() -> void:
	check([chosen_row(1), chosen_row(2), chosen_row(3), chosen_row(4)] == [95302, 95312, 95332, 95322], "one spell for each element")
	var weak = load("res://scripts/skills/weak_elemental523.gd")
	for element: int in CHANNELS: check(int(weak.row_of(element).get("ID", 0)) == chosen_row(element), "%s shows %d" % [CHANNELS[element][1], chosen_row(element)])

## One cast at `foe`; the row its picture is taken from, 0 without a picture.
func look(foe: TwilightMonster) -> int:
	world.selected_monster = foe
	world.hud.message_label.text = "-"
	skills._explosion_key = ""
	if not cast(LOOK): return -1
	var skill: Dictionary = world.pending_attack.get("original_skill", {})
	world.pending_attack.clear()
	world.player.cancel_attack()
	if not check(not skill.is_empty(), "the look is on its way"): return -1
	skills.impact(skill, foe, foe.life_id)
	return int(skills._explosion_key.get_slice("|", 1)) if not skills._explosion_key.is_empty() else 0

func weak_cast() -> void:
	arrange("마검사", [LOOK], "마검")
	var row: Dictionary = SOURCE.row("SpellClass", 95292)
	var record: Dictionary = catalog.resolve(catalog.record_for(LOOK))
	check(int(record.mp) == int(row.MPCost) and is_equal_approx(float(record.cooldown), float(row.CastDelay) / 1000.0) and is_equal_approx(float(record.range), float(row.CastRange) * 32.0), "its MP, reuse and range: %s %s %s" % [record.mp, record.cooldown, record.range])
	var foe: TwilightMonster = spawn(Vector2(60, 0))
	foe.monster_name = "시험체"
	for element: int in CHANNELS:
		foe.element_resistance = {"fire":10.0, "water":10.0, "wind":10.0, "earth":10.0}
		foe.element_resistance[CHANNELS[element][0]] = -20.0
		var hp: int = foe.hp
		var mp: int = world.mp
		check(look(foe) == chosen_row(element), "weak to %s: %s" % [CHANNELS[element][0], skills._explosion_key])
		check(world.hud.message_label.text == "시험체 · 취약 속성: %s" % CHANNELS[element][1], "it says so: %s" % world.hud.message_label.text)
		check(mp - world.mp > 0 and foe.hp == hp, "it costs MP and does no damage")
	for key: String in ["mr", "magic_taken", "taken"]: check(skills.status.modifier(foe, key) == 0.0, "and leaves no %s on the target" % key)
	check(not skills.status.debuffs.has(foe.get_instance_id()), "no debuff at all")
	# The resistances as they are now: a debuff of one element is its weakness.
	foe.element_resistance = {"fire":0.0, "water":0.0, "wind":0.0, "earth":0.0}
	skills.status.set_modifiers(foe, "test", 5.0, {"source_resist_earth":-15.0})
	check(look(foe) == chosen_row(4), "a lowered resistance counts")
	skills.status.clear()
	foe.element_resistance = {"fire":20.0, "water":-5.0, "wind":-5.0, "earth":0.0}
	check(look(foe) == chosen_row(2) and world.hud.message_label.text == "시험체 · 취약 속성: 물, 바람", "equal weaknesses are both named: %s" % world.hud.message_label.text)
	foe.element_resistance = {"fire":30.0, "water":30.0, "wind":30.0, "earth":30.0}
	check(look(foe) == 0 and world.hud.message_label.text == "시험체 · 취약 속성: 없음", "four equal ones are none, without a picture: %s" % world.hud.message_label.text)
	# Refusals and a target gone before the look arrives.
	world.selected_monster = null
	foe.global_position = ground + Vector2(2000, 0)
	var before: int = world.mp
	check(look(foe) == -1 and world.mp == before, "out of reach: refused without a cost")
	foe.global_position = ground + Vector2(60, 0)
	world.mp = 1
	check(look(foe) == -1 and world.mp == 1, "refused without MP")
	world.mp = 5000
	world.selected_monster = foe
	check(cast(LOOK), "a look at one that dies")
	var skill: Dictionary = world.pending_attack.get("original_skill", {})
	world.pending_attack.clear()
	world.hud.message_label.text = "-"
	foe.dead = true
	skills.impact(skill, foe, foe.life_id)
	check(world.hud.message_label.text == "-", "tells nothing")

func weak_auto() -> void:
	arrange("마검사", [LOOK, "룬 스턴"], "마검")
	var foe: TwilightMonster = spawn(Vector2(60, 0))
	world.selected_monster = foe
	world.skill_global_cooldown = 0.0
	check(skills.ready(catalog.record_for(LOOK)) and not skills.auto_wants(catalog.record_for(LOOK), foe), "AUTO never spends MP on it")
	for item: String in catalog.resolve(catalog.record_for("룬 스턴")).get("items", {}): world.inventory[item] = 100
	check(skills.auto_wants(catalog.record_for("룬 스턴"), foe), "but on 룬 스턴 it does")

# -------------------------------------------------------------- 플라잉 소드

func flying() -> void:
	const BUFF: int = 80172
	var seen: Array = []
	for names: Array in [["룬 스턴"], ["룬 스턴", FLYING]]:
		arrange("마검사", names, "마검")
		var foe: TwilightMonster = spawn(Vector2(60, 0))
		foe.stun_resistance = 0
		world.rng.seed = 523
		var blows: int = 0
		var high: int = 0
		for i: int in 4000:
			var blow: Dictionary = world._original_final_blow(1000)
			if blow.triggered: blows += 1; high = int(blow.damage)
		seen.append({"stun":skills.status.chance(catalog.resolve(catalog.record_for("룬 스턴")), foe, world), "shown":world._stun_accuracy_stat(), "blows":blows, "damage":high,
			"cast":skills.stat("castSpeed"), "move":world._passive_skill_speed_multiplier() if world.has_method("_passive_skill_speed_multiplier") else catalog.speed()})
	evidence["플라잉 소드"] = seen
	var stun: float = value(BUFF, "HitSpecialResistance") / 1000000.0
	check(is_equal_approx(seen[1].stun - seen[0].stun, stun), "stun chance +%s once: %s" % [stun, seen[1].stun - seen[0].stun])
	check(seen[1].shown - seen[0].shown == roundi(stun * 100.0), "and in the stat window: %s" % [seen[1].shown - seen[0].shown])
	check(seen[0].blows == 0, "no final blow without it")
	rate_near(seen[1].blows, 4000, value(BUFF, "FinalBlowProbability") / 1000000.0, "final blow")
	check(seen[1].damage == 1000 + roundi(value(BUFF, "FinalBlowAdditionalScale") / 1000.0), "a final blow of 1000 is %d" % seen[1].damage)
	check(is_equal_approx(seen[1].cast - seen[0].cast, value(BUFF, "CastSpeedBonus") / 10000.0), "cast speed")
	check(is_equal_approx(seen[1].move / seen[0].move - 1.0, value(BUFF, "MoveSpeedBonus") / 1000000.0), "move speed: %s" % [seen[1].move])

# ------------------------------------------------------- saves, death, maps

func saved() -> void:
	arrange("기사", [SHOUT, RIPOSTE], "양손검")
	var foe: TwilightMonster = spawn(Vector2(60, 0))
	check(cast(SHOUT), "it starts")
	var area = load("res://scripts/skills/area_bundle523.gd")
	var raised: float = area.reinforced(world, "17481")
	var state: Dictionary = JSON.parse_string(JSON.stringify(skills.export_state()))
	world.active_skill_buffs = JSON.parse_string(JSON.stringify(world.active_skill_buffs))
	skills.import_state(state)
	check(is_equal_approx(area.reinforced(world, "17481"), raised) and raised > 0.0 and skills.stat("ignoreDamageMotion") == 1.0, "a running 뱅가드 goes on after a load")
	# A save of the older version: the invented numbers are gone, the time stays.
	world.active_skill_buffs = {SHOUT:{"remaining":6.0, "skill_id":str(catalog.record_for(SHOUT).id), "skill_stats":{"attackSpeed":16, "stunHit":8}, "speed":1.0}}
	skills.import_state(state)
	check(is_equal_approx(float(world.active_skill_buffs[SHOUT].remaining), 6.0) and skills.stat("attackSpeed") == 0.0 and skills.stat("ignoreDamageMotion") == 1.0 and area.reinforced(world, "17481") > 0.0, "an older save's running buff keeps its time: %s" % [world.active_skill_buffs[SHOUT]])
	foe.free()
	# Through the real file.
	arrange("기사", [SHOUT], "양손검")
	check(cast(SHOUT) and world._save_game(true) == OK, "saved with it")
	await world._load_game(true)
	await frames(3)
	check(int(catalog.learned.get(str(catalog.record_for(SHOUT).id), 0)) == 1 and world.active_skill_buffs.get(SHOUT, {}).get("skill_stats", {}).get("ignoreDamageMotion", 0) == 1, "loaded with it: %s" % [world.active_skill_buffs.keys()])
	world.ai_users.set_enabled(false)

func ends() -> void:
	arrange("기사", [SHOUT], "양손검")
	# A target that dies takes its debuffs along; its next life starts free.
	var foe: TwilightMonster = spawn(Vector2(60, 0))
	foe.silence_resistance = 0
	for i: int in 40:
		if exposed(foe) and slowed(foe): break
		cast(SHOUT)
	check(exposed(foe) and slowed(foe), "a target with both")
	foe.life_id += 1
	check(skills.status.modifier(foe, "source_move_decrease_pct") == 0.0 and not slowed(foe), "its next life has neither")
	foe.free()
	skills.status.tick(0.1)
	var weak: TwilightMonster = spawn(Vector2(60, 0))
	weak.hp = 1
	for i: int in 40:
		if weak.dead: break
		cast(SHOUT)
	check(weak.dead and not weak.is_silenced(), "the hit that kills leaves no debuff")
	# The awakening is the caster's own: a map change ends the enemies' part of it.
	arrange("기사", [SHOUT], "양손검")
	foe = spawn(Vector2(60, 0))
	foe.silence_resistance = 0
	for i: int in 40:
		if slowed(foe): break
		world.active_skill_buffs.clear()
		cast(SHOUT)
	check(slowed(foe) and world.active_skill_buffs.has(SHOUT), "it runs with a slowed enemy")
	world._clear_combat_actions()
	check(skills.status.debuffs.is_empty() and world.active_skill_buffs.has(SHOUT), "a map change ends the debuffs and keeps the caster's buff")
	# The player dies with it: nothing more of it acts, no error on the way.
	cast(SHOUT)
	world.death_recovery.begin_death("시험")
	check(world.hp <= 0 and skills.status.debuffs.is_empty() and not cast(SHOUT), "no cast in death, no debuff left")
	world._tick_skill_buffs(9.0)
	skills.tick(9.0)
	check(not world.active_skill_buffs.has(SHOUT) and skills.stat("ignoreDamageMotion") == 0.0, "and its time runs out")
	await frames(1)
