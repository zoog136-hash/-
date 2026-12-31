extends RefCounted
const JOB := "다크엘프"

func run(t) -> void:
	shadow_shock(t)
	nightmare(t)
	shadow_step(t)
	shadow_recovery(t)
	venom(t)
	assassin(t)
	thin_wall(t)
	untouchable(t)

## 쉐도우 쇼크 6283: every 40th landed attack (BuffClass 21713) runs 6293, its damage,
## its stun of 3-4 s and the AC of BuffClass 21723. That
## the 40 of its row is the "certain number of landed attacks" of the notice is an estimate.
func shadow_shock(t) -> void:
	t.arrange(["쉐도우 쇼크"], "이도류")
	var enemy = t.spawn(Vector2(64, 0))
	enemy.monster_level = 90
	enemy.set("stun_resistance", 0)
	var attack: Dictionary = {"attack_type":"melee", "by_spell":false, "main_target":true}
	var every: int = int(t.catalog.source523.buff_flags(21713).MaxStackAttackCountForInvokeAttackCountSpell)
	var stuns: Array = []
	for i: int in every * 3:
		enemy.stun_remaining = 0.0
		t.skills.status.clear()
		enemy.hp = enemy.max_hp
		t.skills.approx_attack_spells(enemy, attack.merged({"main_target":false}, true))
		t.skills.approx_attack_spells(enemy, attack)
		if not enemy.is_stunned(): continue
		stuns.append(i + 1)
		t.check(enemy.stun_remaining >= 3.0 and enemy.stun_remaining <= 4.0 and t.skills.status.modifier(enemy, "ac") == 10.0 and enemy.max_hp - enemy.hp > 0, "6293: %s s, AC +%s, %d damage" % [enemy.stun_remaining, t.skills.status.modifier(enemy, "ac"), enemy.max_hp - enemy.hp])
	t.check(every == 40 and stuns == [40, 80, 120], "a stun at every 40th attack on the main target: %s" % [stuns])
	# A hit that kills counts as well; full on such a hit, the stun comes with the
	# next hit on a living target.
	t.skills.reference_hit_counts.clear()
	var id: String = ""
	for i: int in every:
		var weak = t.spawn(Vector2(64, 0))
		weak.monster_level = 90
		weak.dead = true
		t.skills.approx_attack_spells(weak, attack)
		weak.free()
		if id.is_empty(): id = t.skills.reference_hit_counts.keys()[0]
		if i == 9: t.check(int(t.skills.reference_hit_counts[id]) == 10, "ten kills count ten: %s" % t.skills.reference_hit_counts[id])
	enemy.stun_remaining = 0.0
	t.skills.status.clear()
	t.skills.approx_attack_spells(enemy, attack)
	t.check(enemy.is_stunned() and int(t.skills.reference_hit_counts[id]) == 0, "40 kills, then the next hit stuns")
	t.check(not str(t.resolved("쉐도우 쇼크").desc).contains("MaxStackAttackCount"), "its count is not listed as unread")

func value(t, spell: int, name: String) -> float: return float(t.read_value(spell, name))

## 나이트메어 66211 runs 101811: 4 weapon attacks x 1.35 (InvokeOption 10481),
## HP 40 for each that lands (BuffClass 68791), 5 cells, again after 4 s.
func nightmare(t) -> void:
	const NAME := "나이트메어"
	t.arrange([NAME], "이도류")
	var world: Node = t.world
	var row: Dictionary = t.SOURCE.row("SpellClass", 101811)
	var skill: Dictionary = t.resolved(NAME)
	var hits: int = int(value(t, 101811, "SpellAttackMultiple"))
	var scale: float = float(t.SOURCE.row("InvokeOption", 10481).Param1) / 1000000.0
	t.check(is_equal_approx(float(skill.cooldown), float(row.CastDelay) / 1000.0) and is_equal_approx(float(skill.range), float(row.CastRange) * 32.0) and int(skill.mp) == int(row.MPCost) and int(skill.hits) == hits and int(skill.source523_effect_row.ID) == 101811, "101811: %s s, %s px, its pictures" % [skill.cooldown, skill.range])
	var enemy = t.spawn(Vector2(64, 0))
	var plain: float = 0.0
	var dealt: float = 0.0
	var landed: int = 0
	var rounds: int = 400
	for i: int in rounds:
		enemy.hp = enemy.max_hp
		world.hp = 100
		world.mp = world._effective_max_mp()
		plain += int(world._normal_hit_damage_roll(enemy, "melee", {}, -1).damage)
		if not t.cast(NAME, enemy): t.check(false, "나이트메어 is cast"); return
		# Each of the four rolls its own hit; every one that lands returns HP.
		if (world.hp - 100) % 40 != 0 or (world.hp == 100) != (enemy.hp == enemy.max_hp): t.check(false, "HP 40 a hit: %d" % world.hp); return
		landed += (world.hp - 100) / 40
		dealt += enemy.max_hp - enemy.hp
	var wanted: float = plain / rounds * scale
	t.evidence["nightmare"] = [snappedf(plain / rounds, 0.1), snappedf(dealt / maxi(1, landed), 0.1), landed]
	t.check(landed > rounds * hits * 0.5 and absf(dealt / maxi(1, landed) - wanted) < 0.08 * wanted, "weapon attacks x %.2f: %s" % [scale, t.evidence["nightmare"]])

## 쉐도우 스텝 ON 101491 -> 101481: up to 2 cells from a monster; OFF 101501 and a
## player from where it stands.
func shadow_step(t) -> void:
	const NAME := "쉐도우 스텝"
	var stop: float = value(t, 101481, "CasterMoveLimitMaxRange") * 32.0
	t.arrange([NAME], "이도류")
	var id: String = str(t.record(NAME).id)
	var world: Node = t.world
	for case: Array in [[true, false], [false, false], [true, true]]:
		world.player.global_position = t.ground
		if case[0]: t.skills.toggles.erase(id)
		else: t.skills.toggles[id] = false
		var enemy = t.spawn(Vector2(200, 0))
		enemy.set_meta("is_player_combatant", case[1])
		var used: bool = t.cast(NAME, enemy)
		var gap: float = world.player.global_position.distance_to(enemy.global_position)
		t.check(used and is_equal_approx(gap, stop if case[0] and not case[1] else 200.0), "ON %s, a player %s: %.0f px away" % [case[0], case[1], gap])
		enemy.free()
	t.skills.toggles.erase(id)
	world.player.global_position = t.ground

## 쉐도우 리커버리: at 30 % HP and below it also ends stun, hold and fear and makes
## the pursuers let go; above, neither.
func shadow_recovery(t) -> void:
	const NAME := "쉐도우 리커버리"
	var world: Node = t.world
	for share: float in [0.3, 0.6]:
		t.arrange([NAME], "이도류")
		world.hp = int(world._effective_max_hp() * share)
		var enemy = t.spawn(Vector2(-300, 0))
		enemy.aggro_remaining = 9.0
		world.player.apply_stun(5.0)
		var used: bool = t.cast(NAME)
		t.check(used and world.player.is_stunned() == (share > 0.3) and (enemy.aggro_remaining == 0.0) == (share <= 0.3), "at %.0f%% HP: used %s, stunned %s, chased %s" % [share * 100.0, used, world.player.is_stunned(), enemy.aggro_remaining])
		world.player.clear_status_effects()

## 베놈 마스터리(데스티니): ON, the poison goes on to the monsters within 2 cells
## after 1 s or as its target dies (66271 -> 66301 -> 66281).
func venom(t) -> void:
	const BASE := "베놈 마스터리"
	const DESTINY := "베놈 마스터리(데스티니)"
	var world: Node = t.world
	t.arrange([BASE, DESTINY], "이도류")
	var id: String = str(t.record(DESTINY).id)
	t.check(t.record(DESTINY).has("switch523") and not t.skills.original_procs.is_on(id) and t.skills.stat("poisonDamageReductionPct") == 10.0, "starts OFF; its own reduction counts")
	var target = t.spawn(Vector2(40, 0))
	var beside := func(offset: Vector2) -> TwilightMonster: return t.spawn(target.global_position - world.player.global_position + offset)
	var near: Array = []
	for i: int in 8: near.append(beside.call(Vector2.from_angle(TAU * i / 8.0) * 80.0))
	var far = beside.call(Vector2(0, 110))
	var user = beside.call(Vector2(0, 60))
	user.set_meta("is_player_combatant", true)
	for actor in [target, far, user] + near: actor.monster_level = int(world.level)
	var poisoned := func() -> int: return near.filter(func(actor) -> bool: return actor.poison_remaining > 0.0).size()
	var strike := func() -> bool:
		for i: int in 400:
			target.poison_remaining = 0.0
			t.attack(target)
			if target.poison_remaining > 0.0: return true
		return false
	t.check(strike.call(), "poisoned")
	t.pass_time(1.5)
	t.check(poisoned.call() == 0 and not t.skills.venom.waits(), "OFF it stays on its target")
	t.check(t.skills.cast(t.record(DESTINY), true) and t.skills.original_procs.is_on(id), "switched ON")
	var total: int = 0
	var rounds: int = 60
	for i: int in rounds:
		for actor in near: actor.poison_remaining = 0.0
		t.skills.venom.clear()
		if not strike.call(): t.check(false, "poisoned again"); return
		if i == 0:
			t.pass_time(0.8)
			t.check(poisoned.call() == 0 and t.skills.venom.waits(), "not before 1 s")
			t.pass_time(0.3)
		else: t.pass_time(1.1)
		total += poisoned.call()
		if near[0].poison_remaining > 0.0 and i < 20: t.check(near[0].poison_remaining >= 8.0 and near[0].poison_remaining <= 20.0, "10 to 20 s: %s" % near[0].poison_remaining)
	t.evidence["venom spread"] = [total, rounds * near.size()]
	t.check(absf(total / float(rounds * near.size()) - 0.4) < 0.1 and far.poison_remaining == 0.0 and user.poison_remaining == 0.0, "to 40 %% of those within 2 cells, no one farther and no player: %s" % [t.evidence["venom spread"]])
	for actor in near: actor.poison_remaining = 0.0
	t.skills.venom.clear()
	t.check(strike.call(), "poisoned once more")
	target.dead = true
	t.pass_time(0.1)
	t.check(poisoned.call() > 0 and not t.skills.venom.waits(), "as it dies, at once: %d" % poisoned.call())
	target.dead = false
	t.skills.toggles.clear()

## 쉐도우 그랩 66251 -> 66261: a hold leaves the 아머 브레이크 101661 (58 % more
## melee damage) when that skill is learned.
func assassin(t) -> void:
	const DASH := "쉐도우 대시"
	for armor: bool in [true, false]:
		t.arrange([DASH, "어쌔신"] + (["아머 브레이크"] if armor else []), "이도류")
		var id: String = str(t.record(DASH).id)
		var target = t.spawn(Vector2(120, 0))
		target.monster_level = 1
		var held: bool = false
		for i: int in 40:
			t.world.player.global_position = t.ground
			t.skills.status.clear()
			target.hold_remaining = 0.0
			target.hp = target.max_hp
			t.skills.stages.clear()
			t.cast(DASH, target)
			if not t.skills.stages.has(id): continue
			t.world.skill_global_cooldown = 0.0
			t.pass_time(0.3)
			t.cast(DASH, target, true)
			held = target.is_held()
			t.check(t.world.player.global_position.distance_to(target.global_position + Vector2(32, 0)) < 1.0, "behind the target: %s" % [t.world.player.global_position - target.global_position])
			# The 아머 브레이크 itself is 99 %.
			if held and (not armor or t.skills.received_damage(1000, target, "melee") > 1000.0): break
			if held: continue
			t.check(t.skills.received_damage(1000, target, "melee") == 1000.0, "no hold, no 아머 브레이크")
		t.check(held, "the grab holds")
		var taken: float = t.skills.received_damage(1000, target, "melee")
		t.evidence["쉐도우 그랩, 아머 브레이크 %s" % armor] = taken
		t.check((taken > 1500.0) == armor, "아머 브레이크 %s: %s of 1000" % [armor, taken])

## 쉐도우 그랩 goes behind the target, never through a wall: where the cell behind is
## open but the way to it is not, it stops in front.
func thin_wall(t) -> void:
	var world: Node = t.world
	if world.field_map == null: return
	t.arrange(["쉐도우 대시", "어쌔신"], "이도류")
	var target = t.spawn(Vector2(120, 0))
	var kept: Array = [world.player.global_position, target.global_position]
	var map: Object = world.field_map
	world.field_map = WALLED.new()
	world.player.global_position = t.ground
	target.global_position = t.ground + Vector2(120, 0)
	t.skills._approx_dash(target, {"behind":true})
	world.field_map = map
	t.check(world.player.global_position.distance_to(target.global_position - Vector2(32, 0)) < 1.0, "in front of a target at a wall: %s" % [world.player.global_position - target.global_position])
	world.player.global_position = kept[0]
	target.global_position = kept[1]

class WALLED extends PlayableField:
	func walkable(_point: Vector2) -> bool: return true
	func line_clear(_from: Vector2, _to: Vector2) -> bool: return false

## 어쌔신 104041 -> 82731 CannotBeTargeted: for 2 s after the first dash no monster
## begins a strike; it keeps its target, walks on, and what was begun goes on.
func untouchable(t) -> void:
	const DASH := "쉐도우 대시"
	var world: Node = t.world
	for owned: bool in [true, false]:
		t.arrange([DASH] + (["어쌔신"] if owned else []), "이도류")
		t.skills.clear()
		var target = t.spawn(Vector2(120, 0))
		t.cast(DASH, target)
		t.check(is_equal_approx(t.skills.untargetable, 2.0 if owned else 0.0), "%s 어쌔신: %.1f s" % ["with" if owned else "without", t.skills.untargetable])
		if owned:
			var shown: Array = world.active_skill_buffs.values().filter(func(buff: Dictionary) -> bool: return int(buff.get("source_buff_class_id", 0)) == 82731)
			t.check(shown.size() == 1 and float(shown[0].remaining) == 2.0, "as a buff of 2 s: %s" % [world.active_skill_buffs.keys()])
			# A load or a death clears the service and keeps the buff.
			world._tick_skill_buffs(0.5, false)
			t.skills.clear()
			t.skills.tick(0.0)
			t.check(is_equal_approx(t.skills.untargetable, 1.5), "after a load or a death as long as its buff: %s" % t.skills.untargetable)
			world.active_skill_buffs.erase(world.active_skill_buffs.find_key(shown[0]))
			t.skills.tick(0.0)
			t.check(t.skills.untargetable == 0.0, "and gone with it")
		target.free()
	t.arrange([], "이도류")
	world.active_skill_buffs.clear()
	world.player.global_position = t.ground
	var near = t.spawn(Vector2(30, 0))
	var far = t.spawn(Vector2(200, 0))
	var fresh := func() -> void:
		for foe in [near, far]:
			foe.motion.cancel_attack()
			foe.attack_cooldown = 0.0
			foe.aggro_remaining = 9.0
			foe.home_position = foe.global_position
	var began := func(seconds: float) -> float:
		fresh.call()
		var clock: float = 0.0
		while clock < seconds:
			world.hp = world._effective_max_hp()
			near._physics_process(0.05)
			if near.motion.active: return clock
			clock += 0.05
		return -1.0
	t.skills.untargetable = 0.0
	t.check(began.call(1.5) >= 0.0, "a monster beside the player strikes")
	t.skills.untargetable = 2.0
	t.check(began.call(1.5) < 0.0, "not while it cannot target the player")
	t.check(near.aggro_remaining > 0.0, "it keeps its target")
	fresh.call()
	var away: float = far.global_position.distance_to(world.player.global_position)
	for i: int in 20: far._physics_process(0.05)
	t.evidence["untargetable pursuit"] = [away, far.global_position.distance_to(world.player.global_position)]
	t.check(far.global_position.distance_to(world.player.global_position) < away - 10.0, "and walks on: %s" % [t.evidence["untargetable pursuit"]])
	t.pass_time(2.1)
	t.check(t.skills.untargetable == 0.0 and began.call(1.5) >= 0.0, "2 s later it strikes again")
	t.skills.untargetable = 2.0
	near._physics_process(0.05)
	t.check(near.motion.active, "a strike already begun is not broken off")
	t.skills.clear()
