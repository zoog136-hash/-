extends "res://tests/original_proc_main_base.gd"
## An active buff's own "받는 피해 % 감소" rows were read nowhere: 이뮨 투 함 cast
## with 이뮨 투 함(에이션트) learned lost the base skill's 50 % although its row
## keeps it (77541 -> BuffClass 73191), and 우라칸 gave none of its 20 %.
const IMMUNE = "이뮨 투 함"
const ANCIENT = "이뮨 투 함(에이션트)"
var character: String = "마법사"

func job() -> String: return character
func marker() -> String: return "BUFF_RECEIVED_REDUCTION"
func weapon() -> Dictionary: return {"name":"검증 무기", "slot":"weapon", "type":"지팡이" if character == "마법사" else "창"}

func taken(attacker: TwilightMonster) -> Array:
	return ["melee", "ranged", "magic"].map(func(kind: String) -> int: return skills.incoming_damage(attacker, kind, 10000))

func cast(name: String) -> bool:
	var record: Dictionary = catalog.record_for(name)
	world.mp = 100000
	world.skill_global_cooldown = 0.0
	for item: String in catalog.resolve(record).get("items", {}): world.inventory[item] = 100000
	return check(skills.cast(record), "%s is cast: %s" % [name, world.hud.message_label.text])

func cases() -> void:
	# Out of the village: no skill is cast in a safe zone.
	for i: int in 400:
		if not world._skill_zone_blocked(): break
		var spot: Vector2 = world._random_walkable_position(world.player.global_position, 96, 600)
		if spot.is_finite(): world.player.global_position = spot
	var rows: Dictionary = {}
	for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", 73191):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		if int(link.get("MinSpellLevel", 0)) == 0: rows[str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name)] = int(bonus.Value)
	check(rows.get("DamageReductionPercent") == 500000 and rows.get("DamageReduction") == 5 and read_value(77541, "SpellBuffDuration") == 80, "the upgraded spell keeps 50%% and adds 5: %s" % rows)
	for step: Array in [[[IMMUNE], 5000, 60.0], [[IMMUNE, ANCIENT], 4995, 80.0]]:
		prepare(step[0])
		var attacker: TwilightMonster = spawn(Vector2(40, 0))
		check(taken(attacker) == [10000, 10000, 10000], "nothing before the cast")
		if not cast(IMMUNE): continue
		var hit: Array = taken(attacker)
		evidence[step[0][-1]] = hit
		check(hit == [step[1], step[1], step[1]] and is_equal_approx(float(world.active_skill_buffs[IMMUNE].remaining), step[2]), "%s: 10000 becomes %s for %s s" % [step[0][-1], hit, world.active_skill_buffs[IMMUNE].remaining])
		attacker.set_meta("is_player_combatant", true)
		check(taken(attacker)[0] == step[1], "an AI user's hit too")
		skills.dispel_active_buff(IMMUNE)
		check(taken(attacker) == [10000, 10000, 10000], "and nothing after it ends")
	character = "뇌신"
	prepare(["우라칸"])
	var attacker: TwilightMonster = spawn(Vector2(40, 0))
	skills.apply_buff(catalog.resolve(catalog.record_for("우라칸")))
	evidence["우라칸"] = taken(attacker)
	check(taken(attacker) == [8000, 8000, 10000], "우라칸: 20%% of melee and ranged hits: %s" % [taken(attacker)])
