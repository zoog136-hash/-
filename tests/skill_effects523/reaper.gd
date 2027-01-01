extends RefCounted
## 패러독스 and the wraith of 고스트 카운터, against their own rows.
const JOB := "사신"
const PARADOX := "패러독스"
const GHOST: Array = ["고스트 아머", "고스트 카운터", "고스트 카운터(레퀴엠)", "고스트 카운터 (이클립스)"]
var t

func run(suite) -> void:
	t = suite
	paradox()
	leaving()
	wraith()
	old_shape()
	genocide()

func value(spell: int, name: String) -> float: return float(t.read_value(spell, name))
func modifier(target, name: String) -> float: return t.skills.status.modifier(target, name)
func buff_value(buff: int, name: String) -> float: return float(t.catalog.source523.buff_flags(buff).get(name, 0)) * 0.0001
func at(offset: Vector2, level: int = 90):
	var enemy = t.spawn(offset)
	enemy.monster_level = level
	return enemy
func link() -> Dictionary: return t.skills.public_combat.damage_link
## Casts until the contract holds.
func bind(enemy) -> bool:
	for i: int in 200:
		t.world.hp = t.world._effective_max_hp()
		t.world.mp = t.world._effective_max_mp()
		t.cast(PARADOX, enemy)
		if not link().is_empty(): return true
	return false

func paradox() -> void:
	t.arrange([PARADOX], "사이드", 80)
	var skill: Dictionary = t.resolved(PARADOX)
	for row: Array in [[80, 80], [80, 85], [80, 95], [80, 60]]:
		var enemy = at(Vector2(64, 0), row[1])
		var wanted: float = clampf((value(62954, "SpellHitProbabilityBase") / 10000.0 + value(62954, "SpellHitProbabilityMultiplier") * float(row[0] - row[1])) / 100.0, value(62954, "SpellHitProbabilityMin") / 1000000.0, value(62954, "SpellHitProbabilityMax") / 1000000.0)
		t.check(skill.has("contract523") and is_equal_approx(t.skills.Status.row_chance(skill, float(skill.contract523.chance), enemy, t.world), wanted), "62954 at %d against %d: %.2f" % [row[0], row[1], wanted])
		enemy.free()
	t.check(int(skill.power) == int(value(62954, "SpellDamageBase")) and int(skill.source_damage_dice.number) == int(value(62954, "SpellDamageDiceNumber")), "its own damage stays")
	t.check(str(skill.runtime_desc).contains("28%") and str(skill.runtime_desc).contains("7초") and str(skill.runtime_desc).contains("8칸"), "the text says what it does")
	var enemy = at(Vector2(64, 0), 80)
	if not t.check(bind(enemy), "패러독스 takes hold"): return
	t.check(not enemy.is_held() and not enemy.is_stunned() and is_equal_approx(float(link().remaining), value(62954, "LifeDuration")), "no hold inside the circle; LifeDuration 7 s")
	t.check(modifier(enemy, "source_cannot_teleport") > 0.0, "78623: no teleport")
	var hp: int = enemy.hp
	var left: int = t.skills.incoming_damage(enemy, "melee", 1000)
	t.check(absf(float(hp - enemy.hp) / float(maxi(1, left + hp - enemy.hp)) - 0.28) < 0.01, "28 %% of the damage goes over: %d of %d" % [hp - enemy.hp, left + hp - enemy.hp])
	t.pass_time(value(62954, "LifeDuration") - 0.3)
	t.check(not link().is_empty() and not enemy.is_held(), "it lasts 7 s")
	t.pass_time(0.5)
	enemy.global_position += Vector2(2000, 0)
	t.pass_time(0.2)
	t.check(link().is_empty() and not enemy.is_held() and modifier(enemy, "source_cannot_teleport") == 0.0, "then the target may leave")

func leaving() -> void:
	t.arrange([PARADOX], "사이드", 80)
	var reach: float = float(t.SOURCE.related("ContractDistanceCheck", "ContractID", int(value(62954, "ContractID")))[0].MaxDistance) * 32.0
	var enemy = at(Vector2(64, 0), 80)
	if not t.check(bind(enemy), "패러독스 takes hold again"): return
	enemy.global_position = t.world.player.global_position + Vector2(reach - 2.0, 0)
	t.pass_time(0.1)
	t.check(not enemy.is_held(), "free at 8 cells")
	enemy.global_position += Vector2(6, 0)
	t.pass_time(0.1)
	t.check(enemy.is_held() and is_equal_approx(enemy.hold_remaining, value(93233, "SpellDebuffMaxDuration")) and link().is_empty(), "beyond them 93233 holds it for 4 s at once: %s" % enemy.hold_remaining)
	t.check(enemy.silence_remaining > 0.0 and is_equal_approx(modifier(enemy, "source_melee_taken_pct"), buff_value(77833, "AttackedMeleeDamageScale")) and is_equal_approx(modifier(enemy, "source_melee_evasion"), -25.0), "77833: no skill, more melee damage, less melee evasion")
	for i: int in 45: enemy._physics_step(0.1)
	t.pass_time(4.2)
	t.check(not enemy.is_held() and enemy.silence_remaining <= 0.0 and modifier(enemy, "source_melee_taken_pct") == 0.0, "and it ends")
	# The original immunities and the boss factors stay.
	for immunity: String in ["hold", "fear"]:
		enemy = at(Vector2(64, 0), 80)
		enemy.status_immunities.append(immunity)
		if not bind(enemy): t.check(false, "the contract is no hold: " + immunity); continue
		enemy.global_position += Vector2(2000, 0)
		t.pass_time(0.1)
		t.check(not enemy.is_held() and enemy.silence_remaining <= 0.0 and link().is_empty(), "an immunity to %s keeps the hold off" % immunity)
	var rules: Dictionary = t.skills.status.rules
	var held: int = 0
	for i: int in 200:
		if i % 40 == 0: t.arrange([PARADOX], "사이드", 80)
		enemy = at(Vector2(64, 0), 80)
		enemy.is_boss = true
		bind(enemy)
		enemy.global_position += Vector2(2000, 0)
		t.pass_time(0.1)
		if enemy.is_held():
			held += 1
			if enemy.hold_remaining > value(93233, "SpellDebuffMaxDuration") * float(rules.boss_duration_factor) + 0.01: t.check(false, "a boss is held no longer than its factor")
		enemy.free()
	var wanted: float = float(rules.boss_chance_factor)
	t.check(absf(held - 200 * wanted) <= 5.0 * sqrt(200 * wanted * (1.0 - wanted)), "a boss is held at its factor: %d of 200" % held)

## 62774, 63184, 63194: engine C runs them; their slow is theirs, not the poison alone.
func wraith() -> void:
	var tiers: Array = [[2, 62774, 65874], [3, 63184, 66164], [4, 63194, 66174]]
	for tier: Array in tiers:
		t.arrange(GHOST.slice(0, tier[0]), "사이드")
		var enemy = at(Vector2(32, 0))
		t.check(t.cast("고스트 카운터"), "고스트 카운터 starts")
		for i: int in 300:
			t.skills.on_evaded(enemy)
			if t.skills.status.has_source_debuff(enemy, tier[2]): break
		t.check(is_equal_approx(modifier(enemy, "source_move_decrease_pct"), buff_value(tier[2], "MoveSpeedDecrease")) and is_equal_approx(modifier(enemy, "source_attack_speed_pct"), buff_value(tier[2], "AttackSpeedBonus")), "%d: movement %s, attack speed %s" % [tier[1], modifier(enemy, "source_move_decrease_pct"), modifier(enemy, "source_attack_speed_pct")])
		t.pass_time(value(tier[1], "SpellDebuffMaxDuration") - 0.2)
		t.check(modifier(enemy, "source_move_decrease_pct") > 0.0, "for its 3 s")
		t.pass_time(0.4)
		t.check(modifier(enemy, "source_move_decrease_pct") == 0.0, "no longer")

## 고스트 셰이프 of a save older than its original rows brought 16 % speed along.
func old_shape() -> void:
	const SHAPE := "고스트 셰이프"
	t.arrange([SHAPE], "사이드")
	t.skills.apply_buff(t.resolved(SHAPE))
	var speed: float = t.world._active_skill_speed_multiplier()
	t.world.active_skill_buffs[SHAPE]["speed"] = 1.16
	t.skills.import_state(JSON.parse_string(JSON.stringify(t.skills.export_state())))
	t.check(t.world.active_skill_buffs.has(SHAPE) and is_equal_approx(t.world._active_skill_speed_multiplier(), speed), "its speed is the skill's own: %s, %s" % [t.world._active_skill_speed_multiplier(), speed])
	t.world.active_skill_buffs.clear()

## 제노사이드 62624 states no CastDelay: once per normal attack interval (user
## decision 2027-01-01), whatever shortens the reuse of other skills.
func genocide() -> void:
	const NAME := "제노사이드"
	t.arrange([NAME], "사이드", 80)
	var world = t.world
	var enemy = at(Vector2(40, 0))
	t.check(int(t.SOURCE.row("SpellClass", 62624).CastDelay) == 0, "62624 has no reuse of its own")
	var seen: Array = []
	for haste: float in [0.0, 50.0]:
		world.active_skill_buffs.clear()
		world.active_skill_buffs["검증 가속"] = {"remaining":60.0, "skill_id":"test", "skill_stats":{"attackSpeed":haste, "castSpeed":haste}, "speed":1.0}
		world.skill_cooldowns.clear()
		world.skill_global_cooldown = 0.0
		world.inventory["영혼석"] = 100
		t.check(t.cast(NAME, enemy), "cast: " + world.hud.message_label.text)
		seen.append(world._normal_attack_interval())
		t.check(is_equal_approx(t.reuse(NAME), seen[-1]) and int(world.inventory["영혼석"]) == 99, "one stone, again after a normal attack's %.2f s: %.2f" % [seen[-1], t.reuse(NAME)])
		world.skill_global_cooldown = 0.0
		t.check(not t.cast(NAME, enemy, true), "not sooner by hand either")
	t.check(seen[1] < seen[0], "attack speed shortens it: %s" % [seen])
	t.check(is_equal_approx(float(t.resolved(NAME).cooldown) * t.skills.reuse_factor(t.resolved(NAME)), seen[1]), "the windows show the same")
	world.active_skill_buffs.clear()
	# Without a stone AUTO passes the slot by, without a word, and attacks on.
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0.0
	world.inventory["영혼석"] = 0
	world.hud.message_label.text = ""
	for i: int in 20: t.check(not t.skills.auto_wants(t.record(NAME), enemy), "AUTO passes it by without a stone") if i == 0 else t.skills.auto_wants(t.record(NAME), enemy)
	t.check(world.hud.message_label.text.is_empty(), "silently: " + world.hud.message_label.text)
	enemy.free()
