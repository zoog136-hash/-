extends RefCounted
const JOB := "다크엘프"

func run(t) -> void:
	shadow_shock(t)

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
