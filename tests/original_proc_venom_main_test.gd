extends "res://tests/original_proc_main_base.gd"
## 다크엘프 베놈 마스터리 on its original rows (user decision 2026-12-22).
## Before: 22% with 이도류 and 크로우 only, 12 damage a second for 5 s.
const VENOM = "lmref_91c2505f87247504"
var held: String = "이도류"

func job() -> String: return "다크엘프"
func marker() -> String: return "ORIGINAL_PROC_VENOM"
func weapon() -> Dictionary: return {"name":"검증 무기", "slot":"weapon", "type":held}

func cases() -> void:
	var rows: Array = [["PoisonDamageDiceNumber", 12], ["PoisonDamageDiceSpotCount", 3]]
	for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", 21693):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		var name: String = str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name)
		for row: Array in rows:
			if row[0] == name: check(int(bonus.Value) == row[1], "%s %d" % row)
	check([read_value(6233, "SpellHitProbabilityBase"), read_value(6233, "SpellDebuffMinDuration"), read_value(6233, "SpellDebuffMaxDuration")] == [400000, 10, 20], "40%, 10 to 20 s in the rows")
	var weapons: Array = SOURCE.related("WeaponTypeForWeaponGroup", "WeaponGroupID", 13).map(func(row: Dictionary) -> int: return int(row.WeaponTypeID))
	for kind: String in ["한손검", "단검", "이도류", "크로우", "활"]:
		held = kind
		prepare(["베놈 마스터리"])
		check(weapons.has(catalog.source_weapon_type_id()) == (kind != "활"), "WeaponGroup 13: " + kind)
		check((skills.stat("poisonImmune") > 0.0) == (kind != "활") and skills.stat("poisonResistance") == 0.0, "immunity with " + kind)
	for destiny: bool in [false, true]:
		held = "이도류"
		prepare(["베놈 마스터리"] + (["베놈 마스터리(데스티니)"] if destiny else []))
		var target: TwilightMonster = spawn(Vector2(40, 0))
		target.set("poison_resistance", 0)
		var landed: float = 0.38 * skills.status.chance(catalog.resolve(catalog.record_for("베놈 마스터리")), target, world)
		# 6233, and 66271 of the 데스티니: Multiplier %p for each level (ByLevel), at most Max.
		var spell: int = 66271 if destiny else 6233
		var venom: Dictionary = catalog.resolve(catalog.record_for("베놈 마스터리"))
		var own_level: int = target.monster_level
		check(read_value(spell, "SpellHitProbabilityByLevel") == 1, "%d is by level" % spell)
		for difference: int in [-20, -5, 0, 5, 30]:
			target.monster_level = world.level - difference
			var expected: float = clampf((read_value(spell, "SpellHitProbabilityBase") + read_value(spell, "SpellHitProbabilityMultiplier") * 10000.0 * difference) / 1000000.0, 0.0, read_value(spell, "SpellHitProbabilityMax") / 1000000.0)
			check(is_equal_approx(skills.status.chance(venom, target, world), expected), "%+d levels: %s" % [difference, expected])
		target.monster_level = own_level
		var poisoned: int = 0
		var spans: Array = []
		for i: int in 3000:
			target.poison_remaining = 0.0
			target.poison_tick_damage = 0
			attack(target)
			if target.poison_remaining <= 0.0: continue
			poisoned += 1
			spans.append(target.poison_remaining)
			if poisoned == 1: check(target.poison_tick_damage == (60 if destiny else 24), "%d damage a tick" % target.poison_tick_damage)
		evidence["destiny" if destiny else "venom"] = [poisoned, landed, spans.min(), spans.max()]
		check(absf(poisoned - 3000 * landed) < 5.0 * sqrt(3000 * landed), "38%% x its hit chance: %d of 3000 (%.3f)" % [poisoned, landed])
		check(spans.min() >= 10.0 and spans.max() <= 20.0 and spans.max() - spans.min() > 8.0, "10 to 20 seconds")
	# A monster's poison: refused with the weapon, taken with a bow.
	for kind: String in ["이도류", "활"]:
		held = kind
		prepare(["베놈 마스터리"])
		var attacker: TwilightMonster = spawn(Vector2(40, 0))
		attacker.poison_duration = 5.0
		attacker.poison_accuracy = 100000
		attacker.poison_tick_damage = 1
		attacker.melee_accuracy = 100000
		world.player.clear_poison()
		var old_field = world.field_map
		world.field_map = null
		for i: int in 60:
			world.hp = 1000
			world._on_player_hit(attacker, 1, "melee")
		world.field_map = old_field
		check(world.player.is_poisoned() == (kind == "활"), "a monster's poison with " + kind)
		world.player.clear_poison()
