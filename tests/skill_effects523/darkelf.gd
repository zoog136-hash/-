extends RefCounted
const JOB := "다크엘프"

func run(t) -> void:
	shadow_shock(t)
	nightmare(t)
	shadow_step(t)
	shadow_recovery(t)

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
