extends RefCounted
## 강화 단계 공격 발동: 무기 기반 추가 피해 (InvokeOption type 1 Attack_Spell,
## 사용자 결정 2026-12-08 "강화단계마법 구현"). The baked equipment_rules
## projection only links Attack_Spell rows whose spell the existing equipment
## executor runs (fixed/dice magic damage or a status buff). The original
## weapon-based damage spells were left out:
##   확률 추타 (집행검, 드래곤슬레이어, 가이아의 격노, 크로노스의 공포, 타이탄의 분노,
##     헬리오스의 심판, 붉은그림자의 이도류, 바람칼날의 단검, 명왕의 자비,
##     기르타스 양손검, 포세이돈의 분노, 카오스 크래시): SpellWeaponBasedDamage,
##   미티어 스트라이크 (앨리스 무기, 사냥꾼의 휘장): the same around the target
##     (TargetKind 10, TargetAreaRadius cells),
##   루인 크래시 / 루인 스피어 (유일 무기): plus SpellDamagePercentByHP.
## Damage = SpellDamageBase + dice + one weapon damage roll (when
## SpellWeaponBasedDamage) + the HP part, then the target's hit check and the
## existing typed target reduction stage for SpellAttackType (1 melee, 2 ranged,
## 3 magic). TWILIGHT approximation for the HP part: SpellDamagePercentByHP
## (per million) of the target's current HP, clamped to SpellDamageMinByHP ..
## SpellDamageMaxByHP. InvokeOption Param4 true = main target only; Param5
## (also on a miss) is rolled on landed hits like every equipment invoke.
## Rows with Param2/Param3/Param6, a WeaponGroup condition or any other spell
## field stay out. Read at runtime from the definition rows: the baked
## equipment_rules model is unchanged.
const OPTION_PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const DEFENCE = preload("res://scripts/crafting/defence_spell523.gd")
const COMBAT = preload("res://scripts/crafting/patch523_equipment_combat.gd")
const PROFILES = preload("res://scripts/crafting/current523_equipment_spell_profiles.gd")
const TYPE_ID := 1
const ZERO_KEYS := ["MaterialTypeID","MaterialAmount","IsAmmoAttack","WeaponGroupID","ShieldTypeID","SuccessedInvokeOptionID","TargetKind","SiegeTargetKind","Param2","Param3","Param6"]
const ZERO_SPELL := ["HPCost","MPCost","VPCost","SpellMaterialTypeID","SpellMaterialItemAmount","SpellCompositionNode","CopySpellClassID","IsChargeSpell","CastingWeaponType","AlignmentChangeAmount","TargetLimitCount","BackwardPathCount","SiegeTargetKindID"]
const VALUE_NAMES := ["SpellAttackType","SpellDamageBase","SpellDamageDiceNumber","SpellDamageDiceSpotCount","SpellWeaponBasedDamage","SpellDamagePercentByHP","SpellDamageMinByHP","SpellDamageMaxByHP","SpellDamagePercentByHPType"]
const ATTACK_KINDS := {1:"melee",2:"ranged",3:"magic"}
static var _spells: Dictionary = {}
static var _rows: Dictionary = {}
static var fired: Array[Dictionary] = []

static func _whole(value: Variant) -> bool:
	return (value is int or (value is float and value == floorf(value)))

static func _zero(value: Variant) -> bool:
	return value == null or (typeof(value) == TYPE_BOOL and value == false) or (_whole(value) and int(value) == 0)

## The weapon-based damage spell of one SpellClass ID ({} for any other shape).
static func spell(id: int) -> Dictionary:
	var key: String = "%s|%d" % [SOURCE.verified_key(), id]
	if _spells.has(key): return _spells[key]
	var out: Dictionary = {}
	var raw: Dictionary = SOURCE.row("SpellClass", id) if id > 0 else {}
	# "[안씀]" (unused) and "[테스트]" spells stay out even where a row links them.
	if not raw.is_empty() and raw.get("TestSpell") == false and not str(raw.get("Name", "")).contains("[안씀]") and not str(raw.get("Name", "")).contains("[테스트]") and SOURCE.declared_exclusion("SpellClass", raw).is_empty() and int(raw.get("TargettingTypeID", -1)) == 2 and int(raw.get("TargetKindID", -1)) in [10, 11]:
		var values: Dictionary = {}
		var valid: bool = true
		for key_name: String in ZERO_SPELL:
			if not _zero(raw.get(key_name, 0)): valid = false
		for link: Dictionary in SOURCE.related("SpellBonus", "SpellClassID", id):
			var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", -1)))
			var name: String = str(SOURCE.row("BonusType", int(bonus.get("BonusTypeID", -1))).get("Name", ""))
			if not _zero(link.get("MinSpellLevel", 0)) or name not in VALUE_NAMES or values.has(name) or not _whole(bonus.get("Value")) or int(bonus.Value) < 0: valid = false; break
			values[name] = int(bonus.Value)
		var weapon: bool = int(values.get("SpellWeaponBasedDamage", 0)) == 1
		var by_hp: bool = int(values.get("SpellDamagePercentByHP", 0)) > 0
		var dice: int = int(values.get("SpellDamageDiceNumber", 0))
		var sides: int = int(values.get("SpellDamageDiceSpotCount", 0))
		# No SpellAttackType: a weapon spell is melee, a pure HP spell (루인 스피어) magic.
		var attack: int = int(values.get("SpellAttackType", 1 if weapon else 3))
		if valid and (weapon or by_hp) and ATTACK_KINDS.has(attack) and dice <= 100 and (dice == 0 or sides >= 1) and int(values.get("SpellDamageMinByHP", 0)) <= int(values.get("SpellDamageMaxByHP", 0)):
			out = {"id": id, "name": str(raw.get("Name", "")), "base": int(values.get("SpellDamageBase", 0)), "dice": dice, "sides": sides, "weapon": weapon,
				"hp_rate": int(values.get("SpellDamagePercentByHP", 0)), "hp_min": int(values.get("SpellDamageMinByHP", 0)), "hp_max": int(values.get("SpellDamageMaxByHP", 0)),
				"kind": ATTACK_KINDS[attack], "radius": int(raw.get("TargetAreaRadius", 0)) if int(raw.TargetKindID) == 10 else 0,
				"range": int(raw.get("CastRange", 0)), "cast_delay": int(raw.get("CastDelay", 0)), "sprite": int(raw.get("EffectSpriteID", 0)), "raw": raw}
	if _spells.size() >= 512: _spells.clear()
	_spells[key] = out
	return out

## True for an Attack_Spell row this owner runs (never one the baked executor runs).
static func supplemental(option: Dictionary) -> bool:
	if int(option.get("InvokeOptionTypeID", -1)) != TYPE_ID or not _whole(option.get("ID")) or not _whole(option.get("Param1")): return false
	if not _whole(option.get("AttackTypeID")) or int(option.AttackTypeID) not in [0, 1, 2, 3] or typeof(option.get("BySpellAttack")) != TYPE_BOOL: return false
	for key: String in ZERO_KEYS:
		if not _zero(option.get(key, 0)): return false
	for key: String in ["Param4", "Param5"]:
		if not (typeof(option.get(key)) == TYPE_BOOL or _zero(option.get(key, 0))): return false
	return not spell(int(option.Param1)).is_empty() and PROFILES.profile(int(option.Param1)).is_empty()

## [{option, probability, row_id}] rows of one item at one level/bless.
static func item_options(item_class_id: int, level: int, bless: int) -> Array:
	var key: String = "%s|%d|%d|%d" % [SOURCE.verified_key(), item_class_id, level, bless]
	if _rows.has(key): return _rows[key]
	var out: Array = []
	for group: int in DEFENCE.groups(item_class_id):
		var rows: Array[Dictionary] = SOURCE.related("ItemEnchantBonus", "ItemEnchantBonusGroupID", group)
		var codes: Dictionary = {}
		for row: Dictionary in rows: codes[int(row.get("BlessCode", -1))] = true
		var code: int = bless if codes.has(bless) else 0
		for row: Dictionary in rows:
			if int(row.get("EnchantLevel", -1)) != level or int(row.get("BlessCode", -1)) != code or not _whole(row.get("BonusID")) or not _whole(row.get("ID")): continue
			var bonus: Dictionary = SOURCE.row("Bonus", int(row.BonusID))
			if bonus.is_empty() or not _whole(bonus.get("BonusTypeID")) or not _whole(bonus.get("Value")) or not _whole(bonus.get("BonusApplicationTargetID")): continue
			if str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).get("Name", "")) != "InvokeOption": continue
			var option: Dictionary = SOURCE.row("InvokeOption", int(bonus.BonusApplicationTargetID))
			if not supplemental(option): continue
			out.append({"option": option, "probability": clampi(int(bonus.Value), 0, 1000000), "row_id": int(row.ID)})
	if _rows.size() >= 512: _rows.clear()
	_rows[key] = out
	return out

## The worn items' rows, strongest probability per option (the equipment
## duplicate-invoke policy).
static func active(world: Node) -> Array:
	var strongest: Dictionary = {}
	var visited: Dictionary = {}
	if world.get("patch523_equipment") == null: return []
	for slot: String in world.EQUIPMENT_SLOT_ORDER:
		var worn: Variant = world.equipped_items.get(slot, {})
		if not worn is Dictionary: continue
		var id: String = str(worn.get("instance_id", ""))
		if id.is_empty() or visited.has(id): continue
		visited[id] = true
		var physical: Dictionary = world.item_instances.get(id, {})
		if physical.is_empty() or physical.get("name") != worn.get("name"): continue
		var record: Dictionary = physical.get("record", {}) if physical.get("record") is Dictionary else {}
		var class_id: Variant = record.get("source_item_class_id")
		if record.get("source_m_native_item") != true or not _whole(class_id) or int(class_id) <= 0: continue
		var bless: int = int(world.patch523_equipment.bless_code(physical))
		if bless not in [1, 2]: continue
		for entry: Dictionary in item_options(int(class_id), int(physical.get("level", 0)), bless):
			var key: String = str(int(entry.option.ID))
			if not strongest.has(key) or int(entry.probability) > int(strongest[key].probability):
				var chosen: Dictionary = entry.duplicate()
				chosen["instance_id"] = id
				chosen["item_name"] = str(worn.get("name", ""))
				strongest[key] = chosen
	return strongest.values()

## One target's damage (0 on a miss).
static func damage_to(world: Node, effect: Dictionary, target: TwilightMonster) -> int:
	var kind: String = str(effect.kind)
	if world.rng.randf() >= float(world._normal_attack_hit_chance(target, kind)):
		target.show_miss()
		return 0
	var amount: int = int(effect.base)
	for die: int in int(effect.dice): amount += world.rng.randi_range(1, maxi(1, int(effect.sides)))
	if bool(effect.weapon): amount += int(world._roll_weapon_damage(target))
	if int(effect.hp_rate) > 0:
		amount += clampi(int(int(target.hp) * int(effect.hp_rate) / 1000000), int(effect.hp_min), int(effect.hp_max))
	amount = world.original_skills.target_damage(maxi(1, amount), target, kind)
	target.take_damage(maxi(0, amount), false, kind)
	return amount

## After a landed player attack on `target` (world trigger "on_hit").
static func on_hit(world: Node, target: Node, attack_kind: String, main_target: bool, by_spell: bool) -> void:
	fired.clear()
	if SOURCE.not_installed() or world.get("original_skills") == null or world.original_skills.equipment_source_depth > 0: return
	if world.source_save_blocked or world.hp <= 0 or not target is TwilightMonster: return
	for entry: Dictionary in active(world):
		if not is_instance_valid(target) or bool(target.get("dead")): return
		var option: Dictionary = entry.option
		if not COMBAT.attack_matches(option, attack_kind) or bool(option.BySpellAttack) != by_spell: continue
		if option.get("Param4") == true and not main_target: continue
		var effect: Dictionary = spell(int(option.Param1))
		var cooldown: String = "equipment523|%s|%d" % [str(entry.instance_id), int(effect.id)]
		if effect.is_empty() or float(world.skill_cooldowns.get(cooldown, 0)) > 0: continue
		if world._weapon_cell_distance(target) > maxi(1, int(effect.range)): continue
		if not COMBAT.roll(world, int(entry.probability)): continue
		world.original_skills.equipment_source_depth += 1
		if int(effect.cast_delay) > 0: world.skill_cooldowns[cooldown] = float(effect.cast_delay) / 1000.0
		var victims: Array = [target]
		if int(effect.radius) > 0:
			var centre: Vector2i = world._world_to_cell(target.global_position)
			for node: Node in world.monsters_root.get_children():
				if node == target or not node is TwilightMonster or bool(node.get("dead")) or not node.visible: continue
				var delta: Vector2i = world._world_to_cell(node.global_position) - centre
				if maxi(absi(delta.x), absi(delta.y)) <= int(effect.radius): victims.append(node)
		var total: int = 0
		var hits: int = 0
		for victim: TwilightMonster in victims:
			if not is_instance_valid(victim) or bool(victim.get("dead")): continue
			var amount: int = damage_to(world, effect, victim)
			if amount > 0: hits += 1; total += amount
			if world.option_awakening != null and int(effect.sprite) > 0 and OPTION_PREFS.invoke_effects(): world.option_awakening.combat.emit_sprite(int(effect.sprite), victim)
		world.original_skills.equipment_source_depth -= 1
		fired.append({"option": int(option.ID), "spell": int(effect.id), "item": entry.item_name, "targets": victims.size(), "hits": hits, "damage": total})
		if world.get("hud") != null and world.hud.has_method("append_log"):
			world.hud.append_log("원본 장비 발동 · %s · %s · 피해 %d (%d명)" % [str(entry.item_name), str(effect.name), total, hits])
