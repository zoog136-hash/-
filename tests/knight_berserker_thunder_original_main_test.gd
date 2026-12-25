extends "res://tests/original_proc_main_base.gd"
## 플링 weapon hit, 팬텀 블레이드 forced target, 타이탄 스턴 recovery, 라그나로크
## charge, 오버 차지(미스틱) hit motion and 플라즈마 다이브 look on their original
## rows, on actual Main. Before: 플링 did 0 damage, the taunt changed no
## target, 타이탄 스턴 healed 0, a held quick slot did nothing, 오버 차지(미스틱)
## kept the hit motion and 플라즈마 다이브 was drawn opaque.
const EXTRAS = preload("res://scripts/skills/class_extras523.gd")
const AI_USER = preload("res://scenes/AiUser.tscn")
const L = preload("res://scripts/ui/reference_layout.gd")
const FLING = "lmref_dc4779971782ae28"
const TITAN = "lmref_60e149ee8774c1ca"
const RAGNAROK = "lmref_b50a6d3e9d8942d6"
var current_job: String = "기사"
var held: String = "한손검"

class OpenField extends PlayableField:
	func _init() -> void:
		bounds = Rect2(0, 0, 8000, 8000)
		data = {"map_id":"class_extras_test", "map_name":"검증 필드"}
	func walkable(p: Vector2) -> bool: return bounds.has_point(p)
	func point_clear(_p: Vector2, _padding: float = 24.0) -> bool: return true
	func is_safe(_p: Vector2) -> bool: return false
	func line_clear(_from: Vector2, _to: Vector2) -> bool: return true
	func path(_from: Vector2, to: Vector2) -> PackedVector2Array: return PackedVector2Array([to])
	func region_at(_p: Vector2) -> Dictionary: return {"id":"field", "type":"combat"}

func job() -> String: return current_job
func marker() -> String: return "KNIGHT_BERSERKER_THUNDER"
func weapon() -> Dictionary: return {"name":"검증 무기", "slot":"weapon", "type":held, "small_damage":10, "large_damage":10}

func cases() -> void:
	rows()
	world.field_map = OpenField.new()
	world.player.global_position = Vector2(4000, 4000)
	fling()
	phantom_blade_on_monsters()
	phantom_blade_on_users()
	titan_stun()
	ragnarok()
	await ragnarok_quick_slot()
	over_charge()
	plasma_dive()
	costs()
	await save_and_reload()

## The number of a BonusType on a spell ("SpellBonus") or buff ("BuffBonus").
func value(table: String, id: int, kind: String, application: Array = [0, 0]) -> int:
	for link: Dictionary in SOURCE.related(table, "SpellClassID" if table == "SpellBonus" else "BuffClassID", id):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		if int(link.get("MinSpellLevel", 0)) == 0 and SOURCE.row("BonusType", int(bonus.BonusTypeID)).get("Name") == kind \
			and [int(bonus.get("BonusApplicationTypeID", 0)), int(bonus.get("BonusApplicationTargetID", 0))] == application: return int(bonus.Value)
	return -1

func learned(id: String) -> int: return int(catalog.source523.profiles[id].row.ID)

func rows() -> void:
	var data: Dictionary = EXTRAS.data()
	var hit: Dictionary = data.skills[FLING].weapon_hit
	check(learned(FLING) == int(hit.spell) and value("SpellBonus", int(hit.spell), "AmmoClassID") == int(hit.ammo) and value("SpellBonus", int(hit.spell), "SpellDamageBase") == -1 and value("SpellBonus", int(hit.spell), "SpellAttackType") == -1, "플링: ammunition, no damage dice and no attack type")
	var regen: Dictionary = data.skills[TITAN].self_regen
	check(value("SpellBonus", int(regen.spell), "BuffClassID") == int(regen.buff) and value("BuffBonus", int(regen.buff), "IncreaseHPSec") == int(regen.hp) and value("SpellBonus", int(regen.spell), "SpellBuffDuration") == int(regen.seconds), "타이탄 스턴: 49711 recovery")
	check(SOURCE.related("SpellBonus", "SpellClassID", learned(TITAN)).any(func(link: Dictionary) -> bool: return int(SOURCE.row("Bonus", int(link.BonusID)).get("Value", 0)) == int(regen.spell)), "타이탄 스턴 runs it")
	var charge: Dictionary = data.skills[RAGNAROK].charge
	check(value("SpellBonus", learned(RAGNAROK), "ChargeID") == int(charge.charge_id), "라그나로크 ChargeID")
	var steps: Array = SOURCE.related("ChargeBonus", "ChargeID", int(charge.charge_id))
	if check(steps.size() == 1 and float(steps[0].Time) / 1000.0 == float(charge.step), "one charge step of 0.5 s"):
		var links: Array = SOURCE.related("ChargeEffectBonus", "ChargeBonusID", int(steps[0].ID)).filter(func(row: Dictionary) -> bool: return int(row.ChargeTriggerType) == 11)
		check(links.size() == 1 and int(links[0].TargetSpellClassID) == int(charge.after_spell) and int(SOURCE.row("Bonus", int(links[0].BonusID)).Value) == int(charge.next_spell), "the charged spell follows 107863")
	for taunt: Array in [[55594, 63584], [55614, 63784]]:
		var child: Dictionary = catalog.source523.original_status_child(taunt[0])
		check(value("SpellBonus", taunt[0], "BuffClassID") == taunt[1] and value("BuffBonus", taunt[1], "ForceFixTarget") == 1 and maxi(0, value("BuffBonus", taunt[1], "LimitMaxAttackRange")) == int(child.get("taunt_reach", -1)) and str(child.get("status", "")) == "silence", "팬텀 블레이드 %d: forced target and reach, no stun" % taunt[0])
	check(value("BuffBonus", 70401, "IgnoreDamageMotionDelay") == 1 and value("BuffBonus", 70391, "IgnoreDamageMotionDelay") == -1, "오버 차지(미스틱) alone ignores the hit motion")
	check(value("BuffBonus", 70051, "StatusEffectID") == value("BuffBonus", 21523, "StatusEffectID"), "플라즈마 다이브 looks like 쉐도우 하이딩")

func arrange(class_name_value: String, names: Array, weapon_type: String) -> void:
	current_job = class_name_value
	held = weapon_type
	world.pending_attack.clear()
	world.player.cancel_attack()
	world.player.global_position = Vector2(4000, 4000)
	for kind: String in ["stun", "hold", "fear", "silence"]: world.player.set(kind + "_remaining", 0.0)
	world.skill_global_cooldown = 0
	skills.status.clear()
	prepare(names)
	catalog.revision += 1
	world.hp = world._effective_max_hp()
	world.mp = 5000
	world._refresh_skill_stealth_visual()

func prey(offset: Vector2 = Vector2(150, 0)) -> TwilightMonster:
	var target: TwilightMonster = spawn(offset)
	target.armor_class = 100
	return target

## A manual press on `target`; `hold` seconds as the quick slot reports them.
func press(name: String, target: TwilightMonster, hold: float = 0.0, keep_reuse: bool = false, manual: bool = true, contact: bool = true) -> bool:
	if not keep_reuse:
		world.skill_cooldowns.clear()
		world.skill_global_cooldown = 0
	world.pending_attack.clear()
	world.player.cancel_attack()
	world.selected_monster = target
	var record: Dictionary = catalog.record_for(name)
	for item: String in catalog.resolve(record).get("items", {}): world.inventory[item] = 100000
	world.mp = 5000
	if skills.get("class_extras") != null: skills.class_extras.held_seconds = hold
	var ok: bool = skills.cast(record, manual)
	if contact: land()
	return ok

func land() -> void:
	if world.pending_attack.is_empty(): return
	var id: int = int(world.pending_attack.id)
	for _i: int in 2: world._release_player_attack(id)
	for _i: int in 40: world.combat_flights._physics_process(1.0 / 30.0)

func shown() -> String: return str(world.hud.message_label.text)

func fling() -> void:
	arrange("기사", ["플링"], "한손검")
	var target: TwilightMonster = prey()
	var dealt: Array = []
	var normal: int = 0
	for i: int in 200:
		skills.status.clear()
		normal += int(world._normal_hit_damage_roll(target, "melee", {}, -1).damage)
		dealt.append(lost([target], press.bind("플링", target))[0])
	var landed: Array = dealt.filter(func(amount: int) -> bool: return amount > 0)
	var hit: float = skills.hit_chance({"attack_type":"melee"}, target)
	var mean: float = float(landed.reduce(func(a: int, b: int) -> int: return a + b, 0)) / maxf(1.0, landed.size())
	evidence["플링"] = {"before":0, "mean":mean, "normal attack":normal / 200.0, "landed":landed.size(), "hit chance":hit}
	check(landed.size() > 0 and absf(mean - normal / 200.0) < normal / 200.0 * 0.12, "플링 deals one normal weapon hit: %s" % [evidence["플링"]])
	check(absf(landed.size() - 200 * hit) <= maxf(3.0, 4.0 * sqrt(200 * hit * (1.0 - hit))), "it is rolled like one: %d of 200 at %.2f" % [landed.size(), hit])
	# A target that is hard to hit: no damage, the child spells still run.
	target.armor_class = -100
	target.set_meta("fixture", true)
	skills.status.set_modifiers(target, "fixture", 9999, {"dg":400})
	hit = skills.hit_chance({"attack_type":"melee"}, target)
	var missed: int = 0
	for i: int in 200:
		if lost([target], press.bind("플링", target))[0] == 0: missed += 1
	check(hit < 0.9 and missed > 0 and absf(missed - 200 * (1.0 - hit)) <= maxf(3.0, 4.0 * sqrt(200 * hit * (1.0 - hit))), "misses at 1 - %.2f: %d of 200" % [hit, missed])
	check(skills.status.modifier(target, "ac") == absf(value("BuffBonus", 75671, "ArmorClass")) and world._active_skill_speed_multiplier() > 1.0, "AC debuff and speed as before")
	# Costs, reuse and refusals.
	var row: Dictionary = SOURCE.row("SpellClass", 86711)
	world.mp = 5000
	press("플링", target)
	check(world.mp == 5000 - int(row.MPCost) and is_equal_approx(float(world.skill_cooldowns.get("플링", 0)), float(row.CastDelay) / 1000.0 * world._skill_cooldown_factor()), "MP and reuse of its row")
	check(lost([target], func() -> void: check(not press("플링", target, 0.0, true), "not again before its reuse")) == [0], "and no hit")
	world.selected_monster = null
	var far: TwilightMonster = prey(Vector2(900, 0))
	check(not press("플링", far) and not shown().is_empty(), "out of 8 cells it says why: %s" % shown())
	# The target dies before the contact; one blow kills it.
	var gone: TwilightMonster = prey(Vector2(100, 0))
	press("플링", gone, 0.0, false, true, false)
	gone.take_damage(gone.hp)
	land()
	check(gone.dead and not skills.status.debuffs.has(gone.get_instance_id()), "a dead target takes nothing")
	var weak: TwilightMonster = prey(Vector2(100, 0))
	weak.hp = 1
	for i: int in 40:
		world._tick_skill_buffs(1000.0)
		if press("플링", weak) and weak.dead: break
	check(weak.dead and world._active_skill_speed_multiplier() > 1.0, "it can kill, and the caster is still faster")
	# AUTO presses it like any attack.
	check(lost([target], press.bind("플링", target, 0.0, false, false))[0] >= 0 and fired_cast("플링"), "AUTO casts it")

func fired_cast(name: String) -> bool: return float(world.skill_cooldowns.get(name, 0)) > 0.0

func phantom_blade_on_monsters() -> void:
	for veteran: bool in [false, true]:
		var name: String = "팬텀 블레이드(베테랑)" if veteran else "팬텀 블레이드"
		var spell: int = 55614 if veteran else 55594
		arrange("기사", ["팬텀 블레이드"] + (["팬텀 블레이드(베테랑)"] if veteran else []), "양손검")
		var target: TwilightMonster = prey()
		var other: Node = AI_USER.instantiate()
		target.configured_attack_range = 300.0
		var landed: int = 0
		var spans: Array = []
		for i: int in 300:
			target.taunt_remaining = 0.0
			target.silence_remaining = 0.0
			target.stun_remaining = 0.0
			world.hp = world._effective_max_hp()
			press("팬텀 블레이드", target)
			if target.taunt_remaining <= 0.0: continue
			landed += 1
			spans.append(target.taunt_remaining)
		var chance: float = value("SpellBonus", spell, "SpellHitProbabilityBase") / 1000000.0
		evidence[name] = {"before":0, "landed":landed, "of":300, "seconds":[spans.min(), spans.max()]}
		check(absf(landed - 300 * chance) < 5.0 * sqrt(300 * chance * (1.0 - chance)), "%s taunts at %.0f%%: %d of 300" % [name, chance * 100, landed])
		check(not spans.is_empty() and spans.min() >= value("SpellBonus", spell, "SpellDebuffMinDuration") - 0.01 and spans.max() <= value("SpellBonus", spell, "SpellDebuffMaxDuration") + 0.01, "for its seconds: %s" % [evidence[name]])
		# A longer silence of another skill does not lengthen it.
		for i: int in 200:
			target.taunt_remaining = 0.0
			target.stun_remaining = 0.0
			target.silence_remaining = 30.0
			world.hp = world._effective_max_hp()
			press("팬텀 블레이드", target)
			if target.taunt_remaining > 0.0: break
		check(target.taunt_remaining > 0.0 and target.taunt_remaining <= value("SpellBonus", spell, "SpellDebuffMaxDuration") + 0.01, "at most its own seconds: %s" % target.taunt_remaining)
		target.silence_remaining = 0.0
		target.taunt_remaining = 0.0
		taunt_until_landed(target)
		var reach: int = maxi(0, value("BuffBonus", int(value("SpellBonus", spell, "BuffClassID")), "LimitMaxAttackRange"))
		# The control status is another rule's; only the forced target is tested.
		target.stun_remaining = 0.0
		target.silence_remaining = 0.0
		target.home_position = target.global_position
		check(target.current_attack_range() == (TwilightMonster.ONE_CELL_REACH * reach if reach > 0 else 300.0), "%s: attack range %s" % [name, target.current_attack_range()])
		# It was fighting somebody else.
		world.monsters_root.add_child(other)
		other.set_physics_process(false)
		other.global_position = target.global_position + Vector2(40, 0)
		target.ai_user_foe = other
		target.attack_cooldown = 0.0
		target.motion.cancel_attack()
		target._tick_ai(0.05)
		check(not target.motion.active or target._ai_user_strike_sequence != target.motion.sequence, "%s: it leaves the other fight" % name)
		check(target.aggro_remaining > 0.0, "and is after the player")
		target._tick_ai(10.0)
		check(target.taunt_remaining == 0.0 and target.current_attack_range() == 300.0, "until the time is over")
		target.motion.cancel_attack()
		target.attack_cooldown = 0.0
		target._tick_ai(0.05)
		check(target._ai_user_strike_sequence == target.motion.sequence and target.motion.active, "then it goes back to the other fight")
		other.free()
		taunt_until_landed(target)
		target.take_damage(target.hp)
		target.apply_taunt(3.0, 1)
		check(target.dead, "it can die under it")
		target.setup({"name":"검증 대상", "lv":1, "hp":100, "atk":0, "ac":0, "mr":0, "sprite_id":"", "exp":0}, world.player, world, null)
		check(target.taunt_remaining == 0.0, "a new life is free")
	# Only for a two-handed sword, and the refusal says so.
	held = "한손검"
	world.equipped_items = {"weapon":weapon()}
	world._invalidate_equipment_static()
	catalog.revision += 1
	var free_target: TwilightMonster = prey()
	check(not press("팬텀 블레이드", free_target) and free_target.taunt_remaining == 0.0 and not shown().is_empty(), "no two-handed sword, no cast: %s" % shown())
	# 쇼크 스턴 is no taunt.
	arrange("기사", ["쇼크 스턴"], "양손검")
	var stunned: TwilightMonster = prey(Vector2(40, 0))
	for i: int in 20: press("쇼크 스턴", stunned)
	check(stunned.stun_remaining > 0.0 and stunned.taunt_remaining == 0.0, "another stun forces no target")

func taunt_until_landed(target: TwilightMonster) -> void:
	for i: int in 200:
		world.hp = world._effective_max_hp()
		press("팬텀 블레이드", target)
		if target.taunt_remaining > 0.0: return
	check(false, "팬텀 블레이드 lands")

func phantom_blade_on_users() -> void:
	arrange("기사", ["팬텀 블레이드", "팬텀 블레이드(베테랑)"], "양손검")
	world.ai_users.state.reset()
	world.ai_users.on_map_changed()
	var users: Array = world.ai_users.actors.values()
	if not check(users.size() >= 2, "AI users on the field"): return
	var user: Node = users[0]
	var rival: Node = users[1]
	for actor: Node in users: actor.set_physics_process(false)
	user.global_position = world.player.global_position + Vector2(200, 0)
	rival.global_position = user.global_position + Vector2(30, 0)
	user.max_hp = 100000000
	user.hp = user.max_hp
	user.configured_attack_range = 300.0
	user.attack_type = "ranged"
	taunt_until_landed(user)
	user.stun_remaining = 0.0
	user.silence_remaining = 0.0
	var span: float = user.taunt_remaining
	check(span >= value("SpellBonus", 55614, "SpellDebuffMinDuration") - 0.01 and span <= value("SpellBonus", 55614, "SpellDebuffMaxDuration") + 0.01, "an AI user is taunted %.1f s" % span)
	user.foe = rival
	user.foe_kind = "ai"
	user.hp = 1
	var potions: int = user.potions
	user._think()
	check(user.foe == world.player and user.foe_kind == "player", "the player is its foe")
	check(user.potions == potions and user.hp == 1 and not user.retreating, "no potion and no way home")
	user.motion.cancel_attack()
	user.attack_cooldown = 0.0
	user._act(0.05)
	check(user.current_attack_range() == 70.0 and not user.motion.active, "one cell of reach: from 200 px it walks")
	user.global_position = world.player.global_position + Vector2(50, 0)
	user._act(0.05)
	check(user.motion.active, "and strikes beside the player")
	var hp: int = world.hp
	for i: int in 60:
		world.hp = world._effective_max_hp()
		hp = world.hp
		user._on_strike(user.motion.sequence)
		if world.hp < hp: break
	check(world.hp < hp, "the player")
	# The player dies: nothing holds it any more.
	world.hp = 0
	check(not world.ai_users.foe_valid(user, world.player, "player"), "a dead player is no foe")
	user.hp = user.max_hp
	user._think()
	world.hp = world._effective_max_hp()
	user.taunt_remaining = 0.02
	user.set_physics_process(true)
	user._physics_process(0.05)
	user.set_physics_process(false)
	check(user.taunt_remaining == 0.0 and user.current_attack_range() == 300.0, "over with its time")
	taunt_until_landed(user)
	world.ai_users.on_map_changed()
	check(world.ai_users.actors.values().all(func(actor: Node) -> bool: return actor.taunt_remaining == 0.0), "a map change leaves no taunt")
	world.ai_users.clear_actors()

func titan_stun() -> void:
	arrange("광전사", ["타이탄 스턴"], "도끼")
	var target: TwilightMonster = prey()
	var heal: int = value("BuffBonus", 61991, "IncreaseHPSec") * value("SpellBonus", 49711, "SpellBuffDuration")
	var top: int = world._effective_max_hp()
	world.hp = maxi(1, top - heal - 50)
	var before: int = world.hp
	check(press("타이탄 스턴", target), "타이탄 스턴 is cast")
	evidence["타이탄 스턴"] = {"before":0, "recovered":world.hp - before, "of":heal, "max hp":top}
	check(world.hp == mini(top, before + heal), "it gives %d HP: %d" % [heal, world.hp - before])
	before = world.hp
	check(not press("타이탄 스턴", target, 0.0, true) and world.hp == before, "none on a refused press")
	world.hp = top - 1
	press("타이탄 스턴", target)
	check(world.hp == top, "never above the maximum")
	world.selected_monster = null
	world.hp = 1
	check(not press("타이탄 스턴", prey(Vector2(900, 0))) and world.hp == 1, "none without a target in reach")
	# AUTO gets it too, and a target that died meanwhile takes nothing away.
	var gone: TwilightMonster = prey(Vector2(100, 0))
	press("타이탄 스턴", gone, 0.0, false, false, false)
	gone.take_damage(gone.hp)
	land()
	check(world.hp == mini(top, 1 + heal), "AUTO recovers at the cast: %d" % world.hp)
	world.hp = top

func ragnarok() -> void:
	arrange("뇌신", ["라그나로크"], "창")
	var target: TwilightMonster = prey(Vector2(220, 0))
	var step: float = float(SOURCE.related("ChargeBonus", "ChargeID", 183)[0].Time) / 1000.0
	var from: Vector2 = world.player.global_position
	check(press("라그나로크", target, step - 0.05) and world.player.global_position == from, "released early it is the ordinary cast")
	check(press("라그나로크", target, step + 0.1) and world.player.global_position.distance_to(target.global_position) < 48.0, "charged it moves to the target")
	check(press("라그나로크", target) and world.player.global_position != from, "and stays there")
	# 45% for 3 s beside the 85% stun: count the spell itself.
	var chance: float = value("SpellBonus", 107433, "SpellHitProbabilityBase") / 1000000.0
	var seconds: float = value("SpellBonus", 107433, "SpellDebuffMinDuration")
	var follow: Dictionary = skills.class_extras._follow_up(107413)
	check(is_equal_approx(float(follow.hit_chance), chance) and follow.duration == [seconds, seconds] and follow.status == "stun" and bool(follow.dash), "107433 on the target: %s" % follow)
	var held_count: int = 0
	for i: int in 400:
		target.stun_remaining = 0.0
		skills.approx_cast_child(RAGNAROK, follow, target)
		if target.stun_remaining > 0.0:
			held_count += 1
			check(is_equal_approx(target.stun_remaining, seconds), "3 s") if not is_equal_approx(target.stun_remaining, seconds) else null
	evidence["뇌제강림"] = {"before":0, "held":held_count, "of":400, "seconds":seconds, "moved":220}
	check(absf(held_count - 400 * chance) < 5.0 * sqrt(400 * chance * (1.0 - chance)), "at 45%%: %d of 400" % held_count)
	# The damage is the same: the rows add none for the charge.
	var plain: int = 0
	var charged: int = 0
	for i: int in 150:
		skills.status.clear()
		plain += lost([target], press.bind("라그나로크", target))[0]
		skills.status.clear()
		charged += lost([target], press.bind("라그나로크", target, step))[0]
	evidence["라그나로크 피해"] = [plain / 150.0, charged / 150.0]
	check(absf(charged - plain) < plain * 0.1, "no damage of its own: %s" % [evidence["라그나로크 피해"]])
	# One press only; AUTO never charges; another skill has no charge.
	world.player.global_position = from
	press("라그나로크", target)
	check(world.player.global_position == from, "the next press is ordinary")
	press("라그나로크", target, step, false, false)
	check(world.player.global_position == from, "AUTO does not charge")
	check(skills.class_extras.charge_seconds(RAGNAROK) == step and skills.class_extras.charge_seconds(TITAN) == 0.0, "only 라그나로크 charges")
	check(not press("라그나로크", target, step, true) and world.player.global_position == from, "no move without its reuse")
	world.selected_monster = null
	check(not press("라그나로크", prey(Vector2(900, 0)), step) and world.player.global_position == from and not shown().is_empty(), "nor without a target: %s" % shown())
	var gone: TwilightMonster = prey(Vector2(200, 0))
	press("라그나로크", gone, step, false, true, false)
	gone.take_damage(gone.hp)
	land()
	check(world.player.global_position == from, "a target that died is not followed")
	catalog.learned.erase(RAGNAROK)
	check(skills.class_extras.charge_seconds(RAGNAROK) == 0.0, "nothing to hold before it is learned")

func touch(at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = at
	event.pressed = down
	root.push_input(event, true)

func hold_slot(at: Vector2, seconds: float) -> String:
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0
	world.pending_attack.clear()
	world.player.cancel_attack()
	touch(at, true)
	var start: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < seconds * 1000.0: await process_frame
	var hint: String = world.hud.pointer_transfer.hint.text if world.hud.pointer_transfer.hint.visible else ""
	var target: TwilightMonster = prey(Vector2(220, 0))
	world.selected_monster = target
	touch(at, false)
	await process_frame
	return hint

## The real gesture on the original quick slot: 0.5 s to 2 s is a charge.
func ragnarok_quick_slot() -> void:
	arrange("뇌신", ["라그나로크", "썬더 스턴"], "창")
	for item: String in ["명예 코인"]: world.inventory[item] = 100000
	var visible: int = 0
	var slot: int = world.hud.quickslot_index(visible)
	var kept: Dictionary = world.quickslots[slot]
	for entry: Array in [[RAGNAROK, 0.1, true, false], [RAGNAROK, 0.7, true, true], [str(catalog.record_for("썬더 스턴").id), 0.7, false, false]]:
		world.quickslots[slot] = {"kind":"skill", "id":str(catalog.by_id[entry[0]].name), "skill_id":entry[0]}
		world._update_hud()
		for i: int in 3: await process_frame
		world.player.global_position = Vector2(4000, 4000)
		var control: Control = world.hud.pointer_transfer._quickslot_control(visible)
		if not check(is_instance_valid(control) and control.is_visible_in_tree(), "the slot is on the screen"): return
		var center: Vector2 = control.get_global_transform_with_canvas() * (control.size / 2.0)
		var hint: String = await hold_slot(center, entry[1])
		check((not world.pending_attack.is_empty()) == entry[2], "%s held %.1f s: cast %s, %s" % [catalog.by_id[entry[0]].name, entry[1], entry[2], shown()])
		check(hint.contains("차징") == entry[3], "the hold shows it: %s" % hint)
		check(bool(world.pending_attack.get("original_skill", {}).get("charged523", false)) == entry[3], "charged %s" % entry[3])
		if not entry[3]: continue
		# Moved off the slot: no hint, no cast.
		world.skill_cooldowns.clear()
		world.pending_attack.clear()
		world.player.cancel_attack()
		touch(center, true)
		var start: int = Time.get_ticks_msec()
		while Time.get_ticks_msec() - start < 700: await process_frame
		var shown_before: bool = world.hud.pointer_transfer.hint.visible
		var move := InputEventScreenDrag.new()
		move.index = 0
		move.position = center + Vector2(0, -120)
		root.push_input(move, true)
		check(shown_before and not world.hud.pointer_transfer.hint.visible, "the hint goes when the finger leaves")
		touch(move.position, false)
		await process_frame
		check(world.pending_attack.is_empty(), "and nothing is cast")
	world.pending_attack.clear()
	world.player.cancel_attack()
	world.quickslots[slot] = kept

func over_charge() -> void:
	for mystic: bool in [false, true]:
		arrange("뇌신", ["썬더 마크", "오버 차지"] + (["오버 차지(미스틱)"] if mystic else []), "창")
		skills.PUBLIC_COMBAT.temporary_buff(skills, catalog._resolved_reference(catalog.record_for("오버 차지")))
		var ignores: bool = skills.stat("ignoreDamageMotion") > 0
		world.player.motion.hit_clock = 0.0
		world.player.show_received_damage(10, false, "melee", world.player.global_position + Vector2(40, 0))
		var reacts: bool = world.player.motion.hit_clock > 0.0
		evidence["오버 차지" + ("(미스틱)" if mystic else "")] = {"ignores":ignores, "hit motion":reacts}
		check(ignores == mystic and reacts == not mystic, "과부하, 미스틱 %s: hit motion %s" % [mystic, reacts])
		world._tick_skill_buffs(value("SpellBonus", 70561, "SpellBuffDuration") + 0.1)
		check(skills.stat("ignoreDamageMotion") == 0, "only while it lasts")
	world.player.motion.hit_clock = 0.0

func alpha() -> float: return world.player.modulate.a

func plasma_dive() -> void:
	arrange("뇌신", ["플라즈마 다이브", "썬더 스턴"], "창")
	var target: TwilightMonster = prey(Vector2(40, 0))
	check(alpha() == 1.0, "opaque before")
	world.hp = 100
	check(press("플라즈마 다이브", null) and alpha() == 0.5, "번개화 is drawn translucent: %s" % alpha())
	evidence["플라즈마 다이브"] = {"before":1.0, "alpha":alpha()}
	check(not world.is_player_concealed(), "but nobody loses sight of the player")
	world._tick_skill_buffs(value("SpellBonus", 69641, "SpellBuffDuration") - 0.1)
	check(alpha() == 0.5, "for its 5 s")
	world._tick_skill_buffs(0.2)
	check(alpha() == 1.0, "and opaque after them")
	# An attack ends it.
	world.hp = 100
	press("플라즈마 다이브", null)
	world.player.cancel_attack()
	check(world._queue_player_attack(target, "melee", func() -> void: pass, 0.4, true) and alpha() == 1.0 and not world.active_skill_buffs.has("플라즈마 다이브"), "a normal attack ends it")
	world.hp = 100
	press("플라즈마 다이브", null)
	press("썬더 스턴", target)
	check(alpha() == 1.0, "so does an attack skill")
	# A refused cost gives the buff and its look back.
	world.hp = 100
	press("플라즈마 다이브", null)
	world.player.cancel_attack()
	var buffs: Dictionary = world._break_on_attack_buffs()
	world._queue_player_attack(target, "melee", func() -> void: pass, 0.4, true)
	world._withdraw_player_attack(int(world.pending_attack.id), buffs)
	check(world.active_skill_buffs.has("플라즈마 다이브") and alpha() == 0.5, "a withdrawn attack keeps it")
	skills.dispel_active_buff("플라즈마 다이브")
	world._refresh_skill_stealth_visual()
	check(alpha() == 1.0, "gone with the buff")
	world.pending_attack.clear()
	world.player.cancel_attack()

## Microseconds of what runs per frame, per attack and per cast.
func costs() -> void:
	arrange("뇌신", ["플라즈마 다이브", "라그나로크"], "창")
	var target: TwilightMonster = prey()
	var skill: Dictionary = {"id":"none"}
	var child: Dictionary = {"buff_id":1, "status":"stun"}
	for entry: Array in [["attack range", target.current_attack_range], ["look per attack", world._refresh_skill_stealth_visual], ["cast hook", skills.class_extras.on_cast.bind(skill)], ["debuff hook", skills.source_status_landed.bind("none", child, target)], ["charge hook", skills.class_extras.charge.bind(skill)]]:
		var act: Callable = entry[1]
		var start: int = Time.get_ticks_usec()
		for i: int in 20000: act.call()
		var cost: float = (Time.get_ticks_usec() - start) / 20000.0
		evidence["usec " + entry[0]] = snappedf(cost, 0.01)
		check(cost < 20.0, "%s costs %.2f us" % [entry[0], cost])

func save_and_reload() -> void:
	arrange("뇌신", ["플라즈마 다이브", "라그나로크"], "창")
	world.hp = 100
	press("플라즈마 다이브", null)
	check(alpha() == 0.5, "translucent when saved")
	check(world._save_game(true) == OK, "saved: %s" % error_string(world._save_game(true)))
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(not JSON.stringify(saved).contains("taunt_remaining") and not JSON.stringify(saved).contains("held_seconds"), "no new saved field")
	world.active_skill_buffs.clear()
	await world._load_game(true)
	check(world.active_skill_buffs.has("플라즈마 다이브") == (alpha() == 0.5), "after loading the look follows the buff: %s, %s" % [world.active_skill_buffs.keys(), alpha()])
	world._tick_skill_buffs(10.0)
	check(alpha() == 1.0, "and ends with it")
	# A save of the version before: the running buff has no such mark.
	world.active_skill_buffs = {"플라즈마 다이브":{"remaining":3.0, "skill_id":"lm_a67097404fc5663e", "skill_stats":{"ignoreDamageMotion":1, "cannotLoot":1}, "stealth":false, "speed":1.0}}
	world._refresh_skill_stealth_visual()
	check(alpha() == 1.0 and skills.stat("ignoreDamageMotion") == 1, "an old save's buff works as it was")
