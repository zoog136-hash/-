extends "res://tests/urakan_camouflage_main_test.gd"
## 리포스트 (SpellClass 55554 -> BuffClass 81001) and its 응수 (99621 -> 81021 ->
## InvokeOption 17591) on actual Main: every expected number is read from the
## original rows.
const RIPOSTE: String = "리포스트"
const SHOUT: String = "뱅가드"
const MILLION: float = 1000000.0
const KINDS: Dictionary = {1:"melee", 2:"ranged", 3:"magic", 42:"dark"}
var options: Dictionary = {} # AttackType:BySpellAttack -> [option row, chance]
var share: float = 0.0
var flat: int = 0
var answer: Dictionary = {}
var guard

func marker() -> String: return "RIPOSTE_ORIGINAL"
func spell(id: int, type: String) -> int: return value(id, type, "SpellBonus")

func cases() -> void:
	world.ai_users.set_enabled(false)
	ground = POSITIONS.combat(world, [Vector2(150, 0), Vector2(-150, 0)])
	if not check(ground.is_finite(), "open ground outside the villages"): return
	guard = skills.local_runtime.get("riposte")
	if not check(guard != null and catalog.record_for(RIPOSTE).has("riposte523"), "리포스트 runs on its original rows"): return
	rows()
	chances()
	reduction()
	refusals()
	whole_hits()
	answered()
	stacks()
	counters()
	raised()
	dash()
	users()
	await shown()
	await ends()

func rows() -> void:
	var record: Dictionary = catalog.record_for(RIPOSTE)
	var rule: Dictionary = record.riposte523
	var row: Dictionary = SOURCE.row("SpellClass", 55554)
	check(spell(55554, "BuffClassID") == 81001 and spell(55554, "WeaponType") == 7 and record.weapons == ["양손검"], "양손검 alone")
	check(int(row.MPCost) == 0 and int(row.get("CastDelay", 0)) == 0 and int(record.proc_mp) == 0 and float(record.proc_cooldown) == 0.0 and record.proc_items.is_empty(), "no MP, no material, no reuse time")
	for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", 81001):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		var option: Dictionary = SOURCE.row("InvokeOption", int(bonus.BonusApplicationTargetID))
		var type: String = str(SOURCE.row("InvokeOptionType", int(option.InvokeOptionTypeID)).Name)
		var chance: float = float(bonus.Value) / MILLION
		if type == "Defence_SpellMove":
			check(int(rule.dash.option) == int(option.ID) and is_equal_approx(float(rule.dash.chance), chance), "a dash is parried at %s" % chance)
			continue
		check(type == "Defence_SwordParrying" and int(option.Param3) == int(rule.answer.spell), "option %d parries and starts 응수" % int(option.ID))
		options["%d:%s" % [int(option.AttackTypeID), option.BySpellAttack]] = [option, chance]
		if option.BySpellAttack:
			check(chance == 0.0, "a spell is not parried (%d)" % int(option.ID))
			continue
		flat = int(option.Param1)
		share = float(JSON.parse_string(str(SOURCE.related("FormulaEntity", "FormulaID", int(option.Param2))[0].Argument)).mul1) / MILLION
		if KINDS.has(int(option.AttackTypeID)):
			var own: Array = rule.options[KINDS[int(option.AttackTypeID)]]
			check(int(own[0]) == int(option.ID) and is_equal_approx(float(own[1]), chance), "%s at %s" % [KINDS[int(option.AttackTypeID)], chance])
	check(options.size() == 10 and int(rule.reduction_flat) == flat and is_equal_approx(float(rule.reduction_share), share) and share > 0.0, "formula: %d + %s of the melee damage" % [flat, share])
	answer = rule.answer
	var buff: int = spell(int(answer.spell), "BuffClassID")
	check(int(answer.buff) == buff and float(answer.seconds) == float(spell(int(answer.spell), "SpellBuffDuration")) and is_equal_approx(float(answer.reuse), float(SOURCE.row("SpellClass", int(answer.spell)).CastDelay) / 1000.0), "응수 for its seconds, once per CastDelay")
	var steps: Array = SOURCE.related("BuffStack", "BuffClassID", buff)
	check(int(answer.stacks) == steps.size() and SOURCE.row("BuffClass", buff).IsDecreaseStackOnTimeEnd == true and SOURCE.row("BuffClass", buff).IsEraseOnAttack == false, "%d stacks, no end on an attack" % steps.size())
	for step: Dictionary in steps:
		var links: Array = SOURCE.related("BuffStackBonus", "BuffStackID", int(step.ID))
		var bonus: Dictionary = SOURCE.row("Bonus", int(links[0].BonusID))
		check(links.size() == 1 and int(bonus.BonusApplicationTargetID) == int(answer.option) and float(bonus.Value) == MILLION, "each stack holds the same option, always")
	var strong: Dictionary = SOURCE.row("InvokeOption", int(answer.option))
	check(int(strong.AttackTypeID) == 1 and strong.BySpellAttack == false and int(strong.Param1) == int(answer.damage) and int(strong.Param2) == 0 and int(strong.Param3) == int(MILLION) and bool(strong.Param4) and bool(strong.Param5), "a normal melee attack: +%d, past counters, AC and DG" % int(strong.Param1))
	check(float(rule.dash.rigid) == float(spell(int(rule.dash.spell), "SpellDebuffMinDuration")) and spell(int(rule.dash.spell), "NextSpellClassID") == int(rule.dash.knockback.spell) and int(rule.dash.knockback.cells) == spell(int(rule.dash.knockback.spell), "SpellMoveMultiple") and spell(int(rule.dash.knockback.spell), "TargetKnockback") == 1 and int(rule.dash.knockback.range) == int(SOURCE.row("SpellClass", int(rule.dash.knockback.spell)).CastRange), "a dash: rigid %s s and the knockback" % rule.dash.rigid)

func parries() -> int: return int(skills.local_runtime.proc_events.get(guard.ID, 0))

func ready(names: Array = [RIPOSTE], held_weapon: String = "양손검", who: String = "기사") -> TwilightMonster:
	arrange(who, names, held_weapon)
	guard.clear()
	guard.spell_hit = false
	world._update_hud()
	return spawn(Vector2(60, 0))

func rate_of(foe: TwilightMonster, kind: String, count: int = 2000) -> int:
	var before: int = parries()
	for i: int in count: skills.incoming_damage(foe, kind, 100)
	return parries() - before

func near(seen: int, count: int, chance: float, label: String) -> void:
	evidence[label] = [seen, count]
	check(seen == 0 if chance == 0.0 else absf(seen - count * chance) < 5.0 * sqrt(count * chance), "%s: %d of %d at %.0f%%" % [label, seen, count, chance * 100.0])

func chances() -> void:
	var foe: TwilightMonster = ready()
	world.rng.seed = 523
	for type: int in [1, 2, 3]: near(rate_of(foe, KINDS[type]), 2000, options["%d:false" % type][1], KINDS[type])
	foe.attack_element = "dark"
	for kind: String in ["melee", "magic"]: near(rate_of(foe, kind), 2000, options["42:false"][1], "dark " + kind)
	foe.attack_element = "physical"
	guard.spell_hit = true
	for kind: String in ["melee", "ranged", "magic"]: check(rate_of(foe, kind, 600) == 0, "a %s spell is never parried" % kind)
	guard.spell_hit = false
	foe.set_meta("source_stun_spell_id", 1)
	check(rate_of(foe, "melee", 600) == 0, "nor one named by its spell alone")
	foe.remove_meta("source_stun_spell_id")

## Damage left of `amount` with and without a parry.
func reduction() -> void:
	var foe: TwilightMonster = ready()
	var cut: int = flat + int(share * world._melee_damage_stat())
	var evidence_stat: int = world._melee_damage_stat()
	check(cut > 0, "the player's melee damage counts")
	for amount: int in [cut + 700, cut - 1]:
		var seen: Dictionary = {}
		for i: int in 60:
			var before: int = parries()
			var left: int = skills.incoming_damage(foe, "melee", amount)
			seen["parried" if parries() > before else "plain"] = left
		check(seen.get("plain") == amount and seen.get("parried") == maxi(0, amount - cut), "%d: %s, less %d" % [amount, seen, cut])
	# Gear and buffs that raise the melee damage raise the reduction.
	world.active_item_buffs["시험"] = {"remaining":60.0, "melee_damage":100}
	world._publish_timed_buff_hud()
	var more: int = flat + int(share * world._melee_damage_stat())
	var least: int = 10000
	for i: int in 60: least = mini(least, skills.incoming_damage(foe, "melee", 10000))
	check(more == flat + int(share * (evidence_stat + 100)) and least == 10000 - more, "100 more melee damage: %d instead of %d less" % [more, cut])
	world.active_item_buffs.erase("시험")
	evidence["reduction"] = [world._melee_damage_stat(), cut]
	# The attacker loses nothing by the parry itself.
	check(foe.hp == foe.max_hp, "no counter hit of its own")
	world.mp = 0
	check(rate_of(foe, "melee", 300) > 0 and world.mp == 0, "without MP too")

func refusals() -> void:
	for wrong: Array in [[[RIPOSTE], "한손검", "기사", 90, "another weapon"], [[RIPOSTE], "양손검", "투사", 90, "another class"], [[], "양손검", "기사", 90, "not learned"], [[RIPOSTE], "양손검", "기사", 70, "below its level"]]:
		var foe: TwilightMonster = ready(wrong[0], wrong[1], wrong[2])
		world.level = wrong[3]
		check(rate_of(foe, "melee", 600) == 0 and guard.left == 0.0, "nothing: %s" % wrong[4])
		world.level = 90
	var dead: TwilightMonster = ready()
	dead.dead = true
	check(rate_of(dead, "melee", 300) == 0, "a dead attacker is not parried")
	check(guard.incoming(null, "melee", 50) == 50, "nor one that is gone")

## The whole way of a hit: misses and damage over time are no hits.
func whole_hits() -> void:
	var foe: TwilightMonster = ready()
	foe.melee_accuracy = 100000
	world.rng.seed = 523
	var before: int = parries()
	var landed: int = 0
	for i: int in 600:
		world.hp = 1000000
		world._on_player_hit(foe, 3000, "melee")
		if world.hp < 1000000: landed += 1
	check(landed > 400, "most hits land: %d" % landed)
	near(parries() - before, landed, options["1:false"][1], "whole melee hits")
	before = parries()
	for i: int in 200:
		world.hp = 1000000
		world._on_player_hit(foe, 3000, "melee", true, "melee")
	check(parries() == before, "a monster's melee spell")
	foe.melee_accuracy = -100000
	var landed_miss: int = 0
	for i: int in 300:
		world.hp = 1000000
		before = parries()
		world._on_player_hit(foe, 3000, "melee")
		if world.hp == 1000000 and parries() > before: landed_miss += 1
	check(landed_miss == 0, "no parry on a miss: %d" % landed_miss)
	before = parries()
	for i: int in 300:
		world.hp = 1000000
		world._on_player_poison_tick(50)
		world._on_player_bleed_tick(50)
	check(parries() == before, "damage over time is never parried")

func start_answer(foe: TwilightMonster) -> bool:
	guard.clear()
	for i: int in 200:
		if guard.left > 0.0: return true
		skills.incoming_damage(foe, "melee", 100)
	return guard.left > 0.0

func hits(foe: TwilightMonster, count: int, kind: String = "melee") -> int:
	var before: int = foe.damage_hit_count
	for i: int in count: world._resolve_normal_attack(foe, kind)
	return foe.damage_hit_count - before

func answered() -> void:
	var foe: TwilightMonster = ready()
	foe.armor_class = -400
	var usual: float = world._normal_attack_hit_chance(foe, "melee")
	check(usual < 0.5, "a target that evades: %s" % usual)
	check(start_answer(foe), "a parry starts 응수")
	check(is_equal_approx(guard.left, float(answer.seconds)), "for %s s" % answer.seconds)
	var landed: int = hits(foe, 60)
	check(landed == 60 and guard.left > 0.0, "every normal melee attack lands while it runs: %d" % landed)
	evidence["hit chance"] = [usual, landed]
	var harm := func(kind: String, by_spell: bool, ordinary: bool) -> int:
		world.rng.seed = 77
		return lost([foe], func() -> void: world._deal_successful_player_hit(foe, 500, false, kind, true, by_spell, {}, ordinary))[0]
	var with_it: Array = [harm.call("melee", false, true), harm.call("ranged", false, true), harm.call("melee", true, false)]
	guard.clear()
	var without: Array = [harm.call("melee", false, true), harm.call("ranged", false, true), harm.call("melee", true, false)]
	check(with_it[0] - without[0] == int(answer.damage), "+%d on a normal melee attack: %s %s" % [int(answer.damage), with_it, without])
	check(with_it[1] == without[1] and with_it[2] == without[2], "not on a shot, not on a skill")
	check(hits(foe, 200) < 190, "and attacks miss again after it")
	# The kill itself leaves nothing behind.
	start_answer(foe)
	foe.hp = 1
	world._resolve_normal_attack(foe, "melee")
	check(foe.dead and guard.left > 0.0, "the target dies of it, 응수 goes on")
	world._resolve_normal_attack(foe, "melee")

func stacks() -> void:
	var foe: TwilightMonster = ready()
	start_answer(foe)
	var one: float = float(answer.seconds)
	rate_of(foe, "melee", 100)
	check(is_equal_approx(guard.left, one), "a parry within the CastDelay starts no other")
	skills.local_runtime.tick(float(answer.reuse))
	rate_of(foe, "melee", 100)
	check(is_equal_approx(guard.left, one * 2.0), "after it a second stack: %s" % guard.left)
	skills.local_runtime.tick(float(answer.reuse))
	rate_of(foe, "melee", 100)
	check(is_equal_approx(guard.left, one * float(answer.stacks)), "never a third")
	skills.local_runtime.tick(one + 0.1)
	check(guard.sure("melee"), "one stack less runs on")
	skills.local_runtime.tick(one)
	check(guard.left == 0.0 and not guard.sure("melee") and not world._combined_active_buffs().has("응수"), "and both end")

func counters() -> void:
	var foe: TwilightMonster = ready()
	var barriers: Array = SOURCE.rows("InvokeOption").filter(func(row: Dictionary) -> bool: return int(row.InvokeOptionTypeID) == 11)
	var normal: Array = barriers.filter(func(row: Dictionary) -> bool: return int(row.AttackTypeID) == 1 and row.BySpellAttack == false)
	var other: Array = barriers.filter(func(row: Dictionary) -> bool: return int(row.AttackTypeID) == 2 or row.BySpellAttack == true)
	check(not normal.is_empty() and not other.is_empty() and not skills.counter_avoided(int(normal[0].ID)), "a counter answers without 응수")
	start_answer(foe)
	check(skills.counter_avoided(int(normal[0].ID)) and not skills.counter_avoided(int(other[0].ID)), "응수 passes the counters of a normal melee attack only")

## 뱅가드 81191 raises each option by its own row.
func raised() -> void:
	var added: Dictionary = {}
	for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", 81191):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		added[int(SOURCE.row("InvokeOption", int(bonus.BonusApplicationTargetID)).Param1)] = float(bonus.Value) / MILLION
	var foe: TwilightMonster = ready([RIPOSTE, SHOUT])
	check(cast(SHOUT), "뱅가드 starts")
	world.rng.seed = 523
	for type: int in [1, 2, 3, 42]:
		foe.attack_element = "dark" if type == 42 else "physical"
		var row: Array = options["%d:false" % type]
		near(rate_of(foe, "melee" if type == 42 else KINDS[type]), 2000, row[1] + added[int(row[0].ID)], "뱅가드 " + KINDS[type])
	guard.spell_hit = true
	check(rate_of(foe, "magic", 600) == 0, "and still no spell")

func dash() -> void:
	var foe: TwilightMonster = ready()
	var rule: Dictionary = catalog.record_for(RIPOSTE).riposte523.dash
	var before: int = parries()
	var rigid: float = 0.0
	var moved: float = 0.0
	world.rng.seed = 523
	for i: int in 1000:
		foe.stun_remaining = 0.0
		foe.global_position = ground + Vector2(60, 0)
		var was: int = parries()
		skills.local_runtime.incoming(foe, "charge", 100)
		if parries() > was:
			rigid = foe.stun_remaining
			moved = foe.global_position.x - ground.x - 60.0
	near(parries() - before, 1000, float(rule.chance), "dash")
	check(is_equal_approx(rigid, float(rule.rigid)) and guard.left > 0.0, "rigid for %s s, 응수 on" % rigid)
	check(is_equal_approx(moved, float(rule.knockback.cells) * skills.spell_move.cell_length()), "knocked back a cell: %s" % moved)

func users() -> void:
	var stranger: TwilightMonster = ready()
	stranger.free()
	world.ai_users.set_enabled(true)
	var user = world.ai_users.spawn_one()
	if not check(user != null, "an AI user"): return
	for actor: Node in world.monsters_root.get_children(): actor.set_physics_process(false)
	user.max_hp = 100000000
	user.hp = user.max_hp
	user.global_position = ground + Vector2(60, 0)
	for kind: String in ["melee", "ranged", "magic"]:
		var before: int = parries()
		for i: int in 300:
			world.hp = 1000000
			user.player_hit.emit(user, 3000, kind)
		check((parries() > before) == (options["%d:false" % {"melee":1, "ranged":2, "magic":3}[kind]][1] > 0.0), "a user's %s attack: %d" % [kind, parries() - before])
	check(guard.left > 0.0 and hits(user, 40) == 40, "and 응수 strikes the user")
	world.ai_users.actors.clear()
	for actor: Node in world.monsters_root.get_children(): actor.free()
	world.ai_users.state.purple.clear()
	world.ai_users.set_enabled(false)

## Pictures are drawn here alone: thousands of parries in one frame would keep
## every one of them.
func shown() -> void:
	original_domains()
	load("res://scripts/animation/event_pictures523.gd")._option_pictures.clear()
	var foe: TwilightMonster = ready()
	start_answer(foe)
	var row: Dictionary = world._combined_active_buffs().get("응수", {})
	check(row.get("source_buff_class", {}).get("ID") == int(answer.buff) and str(row.get("desc", "")).contains("+%d" % int(answer.damage)) and row.get("remaining") == guard.left, "the buff row names 응수: %s" % [row.keys()])
	check(world.hud._buff_views.has("응수"), "and the HUD shows it")
	for option: int in [int(options["1:false"][0].ID), int(answer.option)]:
		var picture: Dictionary = load("res://scripts/animation/event_pictures523.gd")._option_pictures.get(option, {})
		if option == int(answer.option): world._deal_successful_player_hit(foe, 10, false, "melee", true, false, {}, true)
		picture = load("res://scripts/animation/event_pictures523.gd")._option_pictures.get(option, {})
		check(picture.get("ok", false) == true, "the picture %d of option %d" % [int(SOURCE.row("InvokeOption", option).TargetEffectSpriteID), option])
	skills.local_runtime.tick(20.0)
	check(not world.hud._buff_views.has("응수"), "gone with it")

func ends() -> void:
	var foe: TwilightMonster = ready()
	start_answer(foe)
	world._clear_combat_actions()
	check(guard.left > 0.0, "a map change keeps it for its seconds")
	world.hp = 0
	world.death_recovery.begin_death("시험")
	check(world.hp <= 0 and guard.left == 0.0, "death ends it")
	skills.local_runtime.tick(1.0)
	world.death_recovery.state.dead_id = ""
	foe = ready()
	start_answer(foe)
	var state: Dictionary = JSON.parse_string(JSON.stringify(skills.export_state()))
	# A save of the older version held the wait of the invented counter hit.
	state.local_design.cooldowns = {guard.ID:3.5}
	skills.import_state(state)
	check(guard.left == 0.0 and not skills.local_runtime.cooldowns.has(guard.ID), "a load starts without it and without the old wait")
	foe = ready()
	start_answer(foe)
	check(world._save_game(true) == OK, "saved while it runs")
	await world._load_game(true)
	await frames(3)
	world.ai_users.set_enabled(false)
	check(int(catalog.learned.get(guard.ID, 0)) == 1 and guard.left == 0.0 and not world._combined_active_buffs().has("응수"), "loaded: learned, no 응수")
	foe = ready()
	check(start_answer(foe), "and it works on")
