extends "res://tests/original_proc_main_base.gd"
## A weapon's and an armor's enchant-rank options (ItemEnchantBonus: 대미지 증가
## %, PvP / PvE 리덕션, 마법 대미지 감소 ...) were shown but not applied; only an
## accessory's were (user decision 2026-12-23 "원본처럼"). Every weapon and armor
## that has one is worn on actual Main at +0 and at its ranks: the value the
## game reads grows by exactly the original row of that rank, once.
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const COMBAT = preload("res://scripts/crafting/patch523_equipment_combat.gd")
const TwilightAiUser = preload("res://scripts/ai_users/ai_user_actor.gd")
## Original BonusType -> [option key, divisor]; `:` = its application target.
const ROWS_OF := {"PierceDamageReductionPercent":["damage_amp_pct", 10000], "PVPDamageReduction":["pvp_damage_reduction", 1], "PVPMeleeAdditionDamage":["pvp_melee_damage", 1],
	"PVPRangeAdditionDamage":["pvp_ranged_damage", 1], "PVEDamageReduction":["pve_damage_reduction", 1], "PVEDamageReductionPercent":["pve_damage_reduction_pct", 10000],
	"MagicDamageReductionPercent":["magic_damage_reduction_pct", 10000], "RangeEvasion":["er", 1], "PierceDamageReduction":["damage_reduction_ignore", 1],
	"HitSpecialResistance:2:6":["stun_accuracy", 10000], "HitSpecialResistance:2:8":["fear_accuracy", 10000], "IncreaseNpcItemDropAmount:5:26":["adena_drop_pct", 1],
	"AttackDrainHP":["source_attack_drain_hp", 1], "AttackDrainMP":["source_attack_drain_mp", 1], "UndeadAdditionalMaxDamage":["source_undead_damage_max", 1],
	"MoveSpeedBonus":["speedBonusPct", 10000], "RegenMP":["mpRecoveryTick", 1], "Strength":["strFlat", 1], "Dexterity":["dexFlat", 1], "Intelligence":["intFlat", 1],
	"IgnoreMeleeDamageReductionPercent":["melee_reduction_ignore_pct", 10000], "IgnoreRangeDamageReductionPercent":["ranged_reduction_ignore_pct", 10000], "IgnoreMagicDamageReductionPercent":["magic_reduction_ignore_pct", 10000]}
var counts: Dictionary = {}
var tiers: Dictionary = {}

class OpenField extends PlayableField:
	func _init() -> void:
		bounds = Rect2(0, 0, 4000, 4000)
		data = {"map_id":"enchant_rank_test", "map_name":"검증 필드"}
	func walkable(p: Vector2) -> bool: return bounds.has_point(p)
	func point_clear(_p: Vector2, _padding: float = 24.0) -> bool: return true
	func is_safe(_p: Vector2) -> bool: return false
	func line_clear(_from: Vector2, _to: Vector2) -> bool: return true
	func path(_from: Vector2, to: Vector2) -> PackedVector2Array: return PackedVector2Array([to])
	func region_at(_p: Vector2) -> Dictionary: return {"id":"field", "type":"combat"}

func job() -> String: return "기사"
func marker() -> String: return "ENCHANT_RANK_OPTIONS"

func give(id: int, bless: int = 1) -> bool:
	world.inventory = {}
	world.item_instances = {}
	world.equipped_items = {}
	var staged: Dictionary = INVENTORY.stage(world, [{"item_class_id":id, "amount":1, "bless_raw":bless, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	if not staged.get("ok", false): return false
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	for uid: String in world.item_instances:
		var worn: Dictionary = world.item_instances[uid].record.duplicate(true)
		worn["instance_id"] = uid
		var slot: String = str(worn.slot)
		world.equipped_items = {slot if slot in world.EQUIPMENT_SLOT_ORDER else slot + "1":worn}
	return world.equipped_items.size() == 1

func rank(level: int) -> void:
	for uid: String in world.item_instances: world.item_instances[uid]["level"] = level
	world._invalidate_equipment_static()
	world._refresh_equipment_effects()

## What the game itself reads for one option.
func read(key: String) -> float:
	match key:
		"damage_amp_pct", "melee_reduction_ignore_pct", "ranged_reduction_ignore_pct", "magic_reduction_ignore_pct": return float(world.equipment_effects[key])
		"pvp_damage_reduction", "pvp_melee_damage", "pvp_ranged_damage": return world._pvp_stat(key)
		"pve_damage_reduction": return world._equipment_inven_sum(key)
		"pve_damage_reduction_pct": return world._pve_reduction_percent("melee", false)
		"magic_damage_reduction_pct": return world._pve_reduction_percent("magic", false) - world._pve_reduction_percent("melee", false)
		"er": return world._effective_er()
		"damage_reduction_ignore": return world._damage_reduction_ignore("melee")
		"stun_accuracy": return world._stun_accuracy_stat()
		"fear_accuracy": return world._fear_accuracy_stat()
		"adena_drop_pct": return world._equipped_numeric_sum(key)
		"speedBonusPct": return world._effective_move_speed_multiplier() * 100.0
		"mpRecoveryTick": return world.equipment_effects.mp_tick_amount
		"strFlat", "dexFlat", "intFlat": return world._effective_attribute(key.left(3).to_upper())
	return world._equipment_inven_sum(key)

## Option key -> value of the original rows of one rank (BlessCode 0 / `bless`).
func original(record: Dictionary, level: int, bless: int) -> Dictionary:
	var out: Dictionary = {}
	for group: Variant in FIELDS.field_view(record, "source_enchant_group_ids", []):
		if int(group) <= 0: continue
		var rows: Array = SOURCE.related("ItemEnchantBonus", "ItemEnchantBonusGroupID", int(group))
		var coded: bool = rows.any(func(row: Dictionary) -> bool: return int(row.BlessCode) == bless)
		for row: Dictionary in rows:
			if int(row.EnchantLevel) != level or int(row.BlessCode) != (bless if coded else 0): continue
			var bonus: Dictionary = SOURCE.row("Bonus", int(row.BonusID))
			var name: String = str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name)
			if int(bonus.BonusApplicationTypeID) != 0: name += ":%d:%d" % [int(bonus.BonusApplicationTypeID), int(bonus.BonusApplicationTargetID)]
			if ROWS_OF.has(name): out[ROWS_OF[name][0]] = float(out.get(ROWS_OF[name][0], 0)) + float(bonus.Value) / float(ROWS_OF[name][1])
			elif name.begins_with("PVEPierce"): out["pve_damage_amp_pct"] = float(bonus.Value) / 10000.0
	return out

func cases() -> void:
	world.level = 90
	every_item()
	hits()
	blessed()
	kept_once()

func every_item() -> void:
	for row: Dictionary in SOURCE.rows("ItemClass"):
		var id: int = int(row.ID)
		var record: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % id)
		if record.is_empty() or world._enhancement_kind_for_record(record) not in ["weapon", "armor"]: continue
		var kind: String = world._enhancement_kind_for_record(record)
		var levels: Array = range(1, 16).filter(func(level: int) -> bool: return not original(record, level, 1).is_empty())
		if levels.is_empty(): continue
		if not give(id): continue
		rank(0)
		var keys: Dictionary = original(record, levels.back(), 1)
		# A rank's row is its whole value: +0 already has one on some weapons.
		var zero: Dictionary = original(record, 0, 1)
		var base: Dictionary = {}
		for key: String in keys: base[key] = read(key) - float(zero.get(key, 0))
		if keys.has("damage_amp_pct"):
			var kept: Array = tiers.get_or_add("%s %s" % [record.grade, [zero.get("damage_amp_pct", 0.0), original(record, 9, 1).get("damage_amp_pct"), keys.damage_amp_pct]], [])
			kept.append(record.name)
			check(read("damage_amp_pct") == float(zero.get("damage_amp_pct", 0)), "%s +0: %s" % [record.name, read("damage_amp_pct")])
		for level: int in [levels[0], levels[levels.size() / 2], levels.back()]:
			rank(level)
			var expected: Dictionary = original(record, level, 1)
			for key: String in expected:
				if key == "pve_damage_amp_pct" or not base.has(key): continue
				counts[kind + ":" + key] = counts.get(kind + ":" + key, {})
				counts[kind + ":" + key][id] = true
				check(absf(read(key) - base[key] - expected[key]) < 0.011, "%s +%d %s: %s, original %s" % [record.name, level, key, read(key) - base[key], expected[key]])
		check(not keys.has("pve_damage_amp_pct"), "%s: a PvE-only damage row is not read as a general one" % record.name)
	var seen: Dictionary = {}
	for key: String in counts: seen[key] = counts[key].size()
	evidence["items"] = seen
	for tier: String in tiers: evidence["tier " + tier] = [tiers[tier].size(), tiers[tier].slice(0, 4)]
	check(seen.get("weapon:damage_amp_pct", 0) == 258 and seen.get("armor:pvp_damage_reduction", 0) == 20 and seen.get("armor:pve_damage_reduction", 0) == 10 and seen.get("armor:pve_damage_reduction_pct", 0) == 10, "every item was worn: %s" % seen)

func average(target: TwilightMonster) -> float:
	world.rng.seed = 777
	var total: int = 0
	for i: int in 4000:
		var before: int = target.hp
		var roll: Dictionary = world._normal_hit_damage_roll(target, "melee", {}, -1)
		world._deal_successful_player_hit(target, int(roll.damage), bool(roll.critical), "melee", true, false, {}, true)
		total += before - target.hp
	return snappedf(total / 4000.0, 0.1)

func hits() -> void:
	for spec: Array in [[439, 9, 5.0], [439, 11, 7.0], [322, 9, 2.0], [322, 11, 3.0]]:
		if not check(give(spec[0]), "weapon %d" % spec[0]): continue
		rank(spec[1])
		var target: TwilightMonster = spawn(Vector2(40, 0))
		var after: float = average(target)
		world.equipment_effects["damage_amp_pct"] = 0.0
		var before: float = average(target)
		evidence["hit %d +%d" % [spec[0], spec[1]]] = [before, after]
		check(absf(after / before - 1.0 - spec[2] / 100.0) < 0.012, "a real hit is %s%% stronger: %s -> %s" % [spec[2], before, after])
	# Received damage: PvP only from an AI user, PvE only from a monster.
	for spec: Array in [[176662, 10], [236702, 10], [236712, 10]]:
		if not check(give(spec[0]), "armor %d" % spec[0]): continue
		rank(0)
		var bare: Array = [world._pve_damage_after_item_buffs(10000, 0.0, "melee", false), world._pve_damage_after_item_buffs(10000, 0.0, "melee", true)]
		rank(spec[1])
		evidence["taken %d +%d" % [spec[0], spec[1]]] = [bare, [world._pve_damage_after_item_buffs(10000, 0.0, "melee", false), world._pve_damage_after_item_buffs(10000, 0.0, "melee", true)]]
	check(evidence["taken 176662 +10"] == [[10000, 10000], [10000, 9994]], "PvP 6 from an AI user only: %s" % [evidence["taken 176662 +10"]])
	check(evidence["taken 236702 +10"] == [[9999, 10000], [9994, 10000]] and evidence["taken 236712 +10"] == [[9995, 10000], [9495, 10000]], "PvE 5 and 5%% from a monster only: %s, %s" % [evidence["taken 236702 +10"], evidence["taken 236712 +10"]])

## A blessed item takes the blessed row where its group has one.
func blessed() -> void:
	for id: int in [439, 425, 176662]:
		if not check(give(id, 2), "blessed %d" % id): continue
		var record: Dictionary = world.item_instances.values()[0].record
		for level: int in [7, 9]:
			rank(level)
			var expected: Dictionary = original(record, level, 2)
			for key: String in expected: check(read(key) == expected[key], "blessed %d +%d %s: %s, original %s" % [id, level, key, read(key), expected[key]])

## Shown = applied, nothing left behind, nothing looked up while fighting.
func kept_once() -> void:
	give(439)
	rank(9)
	var uid: String = world.item_instances.keys()[0]
	var shown: Dictionary = world.ENCHANT.stat_values("weapon", 9, world._physical_enhancement_record({"instance_id":uid}))
	check(float(shown.damage_amp_pct) == read("damage_amp_pct"), "the item window's number is the applied one: %s" % shown)
	var rebuilt: int = world.equipment_effect_rebuilds
	var row: Dictionary = world._equipment_record_for_stats("weapon", world.equipped_items.weapon)
	var target: TwilightMonster = spawn(Vector2(40, 0))
	for i: int in 200: world._deal_successful_player_hit(target, 100, false, "melee", true, false, {}, true)
	check(world.equipment_effect_rebuilds == rebuilt and is_same(row, world._equipment_record_for_stats("weapon", world.equipped_items.weapon)), "a hit rebuilds nothing")
	var start: int = Time.get_ticks_usec()
	for i: int in 2000: world._deal_successful_player_hit(target, 100, false, "melee", true, false, {}, true)
	evidence["usec per hit"] = snappedf((Time.get_ticks_usec() - start) / 2000.0, 0.1)
	start = Time.get_ticks_usec()
	for i: int in 200:
		world._invalidate_equipment_static()
		world._refresh_equipment_effects()
	evidence["usec per refresh"] = snappedf((Time.get_ticks_usec() - start) / 200.0, 0.1)
	world.equipped_items = {}
	world._invalidate_equipment_static()
	world._refresh_equipment_effects()
	check(read("damage_amp_pct") == 0.0, "nothing is left after taking it off")
	# An AI user: its own numbers never read enchant ranks; the player's hit on
	# it gets the general damage increase, and its hit the PvP reduction.
	world.field_map = OpenField.new()
	world.player.global_position = Vector2(2000, 2000)
	world.ai_users.state.reset()
	world.ai_users.on_map_changed()
	var user: TwilightAiUser = world.ai_users.actors.values()[0]
	user.set_physics_process(false)
	var numbers: Array = []
	var dealt: Array = []
	for level: int in [0, 9]:
		give(439)
		rank(level)
		user.max_hp = 100000000
		user.hp = user.max_hp
		numbers.append([user.damage_reduction, user.pvp_reduction, user.configured_attack_range, user.attack_power if "attack_power" in user else 0])
		world._deal_successful_player_hit(user, 10000, false, "melee", true, false, {}, true)
		dealt.append(user.max_hp - user.hp)
	evidence["ai_user"] = [numbers, dealt]
	check(numbers[0] == numbers[1], "an AI user's own numbers do not change: %s" % [numbers])
	check(dealt[1] - dealt[0] == 500, "the player's hit on it is 5%% stronger: %s" % [dealt])
