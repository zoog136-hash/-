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
## SpellDrainHP returns that share of the HP the targets lost (발록의 핏빛
## 망토), a spell's WeaponGroup needs that weapon worn (단테스의 통찰), and an
## empty CircularSector spell strikes with its NextSpell damage child (어비스
## 웨이브: the struck target and, of the monsters TargetAreaRadius cells around
## it, those within the sector angle seen from the player; the original area
## table is not in the pack, so this geometry is 추정).
## Rows with Param2/Param3/Param6 or any other spell field stay out here;
## equipment_proc_spell523 takes the debuff, fixed damage and self buff shapes.
## The rows come from the worn items' enchant rows, their direct ItemBonus rows
## and the drawn mythic slots (item_invoke_replacement523). Read at runtime from
## the definition rows: the baked equipment_rules model is unchanged.
const OPTION_PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const DEFENCE = preload("res://scripts/crafting/defence_spell523.gd")
const COMBAT = preload("res://scripts/crafting/patch523_equipment_combat.gd")
const PROFILES = preload("res://scripts/crafting/current523_equipment_spell_profiles.gd")
const PROC = preload("res://scripts/crafting/equipment_proc_spell523.gd")
const TYPE_ID := 1
const DEFENCE_SPELL_TYPE := 2
const DEFENCE_REDUCTION_TYPE := 5
const SPELL_RANGE := 62 # AttackType 62 SpellRange
const CIRCULAR_SECTOR := 111 # TargettingType 111
const ZERO_KEYS := ["MaterialTypeID","MaterialAmount","IsAmmoAttack","WeaponGroupID","ShieldTypeID","SuccessedInvokeOptionID","TargetKind","SiegeTargetKind","Param2","Param3","Param6"]
const ZERO_SPELL := ["HPCost","MPCost","VPCost","SpellMaterialTypeID","SpellMaterialItemAmount","SpellCompositionNode","CopySpellClassID","IsChargeSpell","CastingWeaponType","AlignmentChangeAmount","TargetLimitCount","BackwardPathCount","SiegeTargetKindID"]
const VALUE_NAMES := ["SpellAttackType","SpellDamageBase","SpellDamageDiceNumber","SpellDamageDiceSpotCount","SpellWeaponBasedDamage","SpellDamagePercentByHP","SpellDamageMinByHP","SpellDamageMaxByHP","SpellDamagePercentByHPType","SpellDrainHP","WeaponGroup"]
const WAVE_NAMES := ["ShiftedCircularSectorAngle","CircularSectorOffset","CustomSpellTargetArea","IgnoreCannotCastSkill"]
const WAVE_PARENT := {"IgnoreCannotCastSkill":1,"SpellEmptyDamage":1,"FixedMagicDamage":1}
const ATTACK_KINDS := {1:"melee",2:"ranged",3:"magic"}
static var _spells: Dictionary = {}
static var _rows: Dictionary = {}
static var _direct: Dictionary = {}
## The worn rows of one world until its equipment records are rebuilt.
static var _worn: Dictionary = {}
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
	if int(raw.get("TargettingTypeID", -1)) == CIRCULAR_SECTOR: out = _wave(raw)
	# "[안씀]" (unused) and "[테스트]" spells stay out even where a row links them.
	elif not raw.is_empty() and raw.get("TestSpell") == false and not str(raw.get("Name", "")).contains("[안씀]") and not str(raw.get("Name", "")).contains("[테스트]") and SOURCE.declared_exclusion("SpellClass", raw).is_empty() and int(raw.get("TargettingTypeID", -1)) == 2 and int(raw.get("TargetKindID", -1)) in [10, 11]:
		out = _damage(raw, VALUE_NAMES)
	if _spells.size() >= 512: _spells.clear()
	_spells[key] = out
	return out

## The SpellBonus values of a spell, {} when one is not in `names`.
static func _spell_values(id: int, names: Array) -> Dictionary:
	var values: Dictionary = {}
	for link: Dictionary in SOURCE.related("SpellBonus", "SpellClassID", id):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", -1)))
		var name: String = str(SOURCE.row("BonusType", int(bonus.get("BonusTypeID", -1))).get("Name", ""))
		if not _zero(link.get("MinSpellLevel", 0)) or name not in names or values.has(name) or not _whole(bonus.get("Value")) or int(bonus.Value) < 0: return {}
		values[name] = int(bonus.Value)
	return values

## 어비스 웨이브: an empty sector spell on the attack, whose damage is its child.
static func _wave(raw: Dictionary) -> Dictionary:
	if raw.get("TestSpell") != false or str(raw.get("Name", "")).contains("[안씀]"): return {}
	var values: Dictionary = _spell_values(int(raw.ID), WAVE_PARENT.keys() + ["NextSpellClassID"])
	for name: String in WAVE_PARENT:
		if int(values.get(name, 0)) != int(WAVE_PARENT[name]): return {}
	# The child row carries the TestSpell flag although released weapons use it.
	var child: Dictionary = SOURCE.row("SpellClass", int(values.get("NextSpellClassID", 0)))
	if child.is_empty() or int(child.get("TargettingTypeID", -1)) != CIRCULAR_SECTOR or int(child.get("TargetAreaRadius", 0)) <= 0: return {}
	var out: Dictionary = _damage(child, VALUE_NAMES + WAVE_NAMES)
	if out.is_empty() or int(out.angle) <= 0: return {}
	out.merge({"name": PROC.label(str(raw.get("Name", ""))), "cast_delay": int(raw.get("CastDelay", 0)), "radius": int(child.TargetAreaRadius)}, true)
	return out

static func _damage(raw: Dictionary, names: Array) -> Dictionary:
	var out: Dictionary = {}
	var id: int = int(raw.ID)
	var values: Dictionary = _spell_values(id, names)
	var valid: bool = not values.is_empty()
	for key_name: String in ZERO_SPELL:
		if not _zero(raw.get(key_name, 0)): valid = false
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
			"range": int(raw.get("CastRange", 0)), "cast_delay": int(raw.get("CastDelay", 0)), "sprite": int(raw.get("EffectSpriteID", 0)), "raw": raw,
			"drain": int(values.get("SpellDrainHP", 0)), "angle": int(values.get("ShiftedCircularSectorAngle", 0)), "weapons": {}}
		# WeaponGroup -> its WeaponTypeIDs, as world._item_buff_weapon_matches reads them.
		for row: Dictionary in SOURCE.related("WeaponTypeForWeaponGroup", "WeaponGroupID", int(values.get("WeaponGroup", 0))) if values.has("WeaponGroup") else []:
			out.weapons[str(int(row.WeaponTypeID))] = true
		if values.has("WeaponGroup") and out.weapons.is_empty(): return {}
	return out

## True for an Attack_Spell row this owner runs (never one the baked executor runs).
static func supplemental(option: Dictionary) -> bool:
	if int(option.get("InvokeOptionTypeID", -1)) != TYPE_ID or not _whole(option.get("ID")) or not _whole(option.get("Param1")): return false
	if not _whole(option.get("AttackTypeID")) or int(option.AttackTypeID) not in [0, 1, 2, 3] or typeof(option.get("BySpellAttack")) != TYPE_BOOL: return false
	for key: String in ZERO_KEYS:
		if not _zero(option.get(key, 0)): return false
	for key: String in ["Param4", "Param5"]:
		if not (typeof(option.get(key)) == TYPE_BOOL or _zero(option.get(key, 0))): return false
	return PROFILES.profile(int(option.Param1)).is_empty() and not (spell(int(option.Param1)).is_empty() and PROC.plan(int(option.Param1)).is_empty())

## A defence row this owner runs: a self buff spell on a hit taken (할파스의 투구
## 램페이지) or a flat reduction of ranged spell hits (신념의 가더).
static func defensive(option: Dictionary) -> bool:
	if not _whole(option.get("ID")) or not _whole(option.get("Param1")) or typeof(option.get("BySpellAttack")) != TYPE_BOOL: return false
	for key: String in ["MaterialTypeID","MaterialAmount","IsAmmoAttack","WeaponGroupID","ShieldTypeID","SuccessedInvokeOptionID","TargetKind","SiegeTargetKind","Param5","Param6"]:
		if not _zero(option.get(key, 0)): return false
	match int(option.get("InvokeOptionTypeID", -1)):
		DEFENCE_SPELL_TYPE: return not PROC.plan(int(option.Param1)).get("self_buff", {}).is_empty()
		DEFENCE_REDUCTION_TYPE: return int(option.get("AttackTypeID", -1)) == SPELL_RANGE and option.BySpellAttack == true and int(option.Param1) > 0
	return false

## [{option, probability, row_id}] rows of one item at one level/bless.
static func item_options(item_class_id: int, level: int, bless: int) -> Array:
	var key: String = "%s|%d|%d|%d" % [SOURCE.verified_key(), item_class_id, level, bless]
	if not _rows.has(key):
		if _rows.size() >= 512: _rows.clear()
		_rows[key] = _enchant_rows(item_class_id, level, bless, supplemental)
	return _rows[key]

static func _enchant_rows(item_class_id: int, level: int, bless: int, wanted: Callable) -> Array:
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
			if not wanted.call(option): continue
			out.append({"option": option, "probability": clampi(int(bonus.Value), 0, 1000000), "row_id": int(row.ID)})
	return out

## The same rows given by the item itself (ItemBonus), at every level.
static func direct_options(item_class_id: int) -> Array:
	var key: String = "%s|%d" % [SOURCE.verified_key(), item_class_id]
	if _direct.has(key): return _direct[key]
	var out: Array = []
	for row: Dictionary in SOURCE.related("ItemBonus", "ItemClassID", item_class_id):
		if row.get("IsPossession") != false or not _whole(row.get("BonusID")) or not _whole(row.get("ID")): continue
		var bonus: Dictionary = SOURCE.row("Bonus", int(row.BonusID))
		if bonus.is_empty() or not _whole(bonus.get("BonusTypeID")) or not _whole(bonus.get("Value")) or int(bonus.get("BonusApplicationTypeID", 0)) != 10: continue
		if str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).get("Name", "")) != "InvokeOption": continue
		var option: Dictionary = SOURCE.row("InvokeOption", int(bonus.get("BonusApplicationTargetID", 0)))
		if supplemental(option): out.append({"option": option, "probability": clampi(int(bonus.Value), 0, 1000000), "row_id": int(row.ID)})
	if _direct.size() >= 512: _direct.clear()
	_direct[key] = out
	return out

## The worn items' rows, strongest probability per option (the equipment
## duplicate-invoke policy).
static func active(world: Node) -> Array:
	return worn_rows(world).attack

static func _keep(strongest: Dictionary, entry: Dictionary, id: String, item_name: String) -> void:
	var key: String = str(int(entry.option.ID))
	if strongest.has(key) and int(entry.probability) <= int(strongest[key].probability): return
	var chosen: Dictionary = entry.duplicate()
	chosen["instance_id"] = id
	chosen["item_name"] = item_name
	strongest[key] = chosen

## {"attack", "defence"} rows of the worn items. Built when the equipment
## records are rebuilt (worn item, rank, blessing) or a mythic slot is drawn;
## a hit only reads them.
static func worn_rows(world: Node) -> Dictionary:
	if world.get("patch523_equipment") == null: return {"attack":[], "defence":[]}
	var mythic: Variant = world.get("item_invoke523")
	var stamp: Array = []
	if world.has_method("_all_equipped_records"):
		world._all_equipped_records()
		stamp = [world.equipment_record_rebuilds, mythic.revision if mythic != null else 0, SOURCE.verified_key()]
		var kept: Dictionary = _worn.get(world.get_instance_id(), {})
		if kept.get("stamp") == stamp: return kept
	var attack: Dictionary = {}
	var defence: Dictionary = {}
	var visited: Dictionary = {}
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
		var level: int = int(physical.get("level", 0))
		var item_name: String = str(worn.get("name", ""))
		for entry: Dictionary in item_options(int(class_id), level, bless) + direct_options(int(class_id)): _keep(attack, entry, id, item_name)
		if mythic != null:
			for effect: Dictionary in mythic.effects(id, level):
				if supplemental(effect.option): _keep(attack, {"option": effect.option, "probability": clampi(int(effect.probability), 0, 1000000), "row_id": int(effect.row_id)}, id, item_name)
		for entry: Dictionary in _enchant_rows(int(class_id), level, bless, defensive): _keep(defence, entry, id, item_name)
	var built: Dictionary = {"stamp":stamp, "attack":attack.values(), "defence":defence.values()}
	if _worn.size() > 8: _worn.clear()
	_worn[world.get_instance_id()] = built
	return built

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
	var before: int = target.hp
	target.take_damage(maxi(0, amount), false, kind)
	if int(effect.drain) > 0: PROC.heal(world, maxi(0, before - target.hp), int(effect.drain))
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
		if effect.is_empty():
			_run_plan(world, entry, target)
			continue
		if not effect.weapons.is_empty() and not world._item_buff_weapon_matches(effect.weapons): continue
		var cooldown: String = "equipment523|%s|%d" % [str(entry.instance_id), int(effect.id)]
		if float(world.skill_cooldowns.get(cooldown, 0)) > 0: continue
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
				if maxi(absi(delta.x), absi(delta.y)) > int(effect.radius): continue
				if int(effect.angle) > 0 and (bool(node.get_meta("is_player_combatant", false)) or not _in_sector(world, target, node, int(effect.angle))): continue
				victims.append(node)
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

static func _in_sector(world: Node, target: Node2D, other: Node2D, angle: int) -> bool:
	var from: Vector2 = world.player.global_position
	return absf(from.direction_to(target.global_position).angle_to(from.direction_to(other.global_position))) <= deg_to_rad(float(angle) / 2.0) + 0.0001

## One roll of a row whose spell is an equipment_proc_spell523 plan.
static func _run_plan(world: Node, entry: Dictionary, target: TwilightMonster) -> void:
	var effect: Dictionary = PROC.plan(int(entry.option.Param1))
	if effect.is_empty(): return
	var cooldown: String = "equipment523|%s|" % str(entry.instance_id)
	if float(world.skill_cooldowns.get(cooldown + str(int(effect.id)), 0)) > 0: return
	if PROC.targets_enemy(effect):
		if target == null or not PROC.allowed(effect, target) or world._weapon_cell_distance(target) > maxi(1, int(effect.range)): return
	# "행동 불가 상태에선 발동하지 않습니다" (할파스의 투구)
	elif world.player.is_stunned() or world.player.is_feared() or world.player.is_held(): return
	if not COMBAT.roll(world, int(entry.probability)): return
	world.original_skills.equipment_source_depth += 1
	if int(effect.cast_delay) > 0: world.skill_cooldowns[cooldown + str(int(effect.id))] = float(effect.cast_delay) / 1000.0
	var result: Dictionary = PROC.run(world, effect, target, {"source":"equipment_proc523", "instance_id":entry.instance_id, "row_id":int(entry.row_id), "option_id":int(entry.option.ID)}, cooldown)
	world.original_skills.equipment_source_depth -= 1
	result.merge({"option":int(entry.option.ID), "spell":int(effect.id), "item":entry.item_name})
	fired.append(result)
	if world.get("hud") != null and world.hud.has_method("append_log"):
		var name: String = str(effect.name) if effect.name != "" else str(effect.buff.get("name", ""))
		world.hud.append_log("원본 장비 발동 · %s · %s · %s" % [str(entry.item_name), name, PROC.summary(result)])

## A hit taken: flat reduction of ranged spells (InvokeOption type 5 whose
## AttackType is SpellRange; patch523_equipment_combat.incoming knows 0..3).
static func incoming(world: Node, guard_kind: String, by_spell: bool, amount: int) -> int:
	if amount <= 0 or not by_spell or guard_kind != "ranged" or SOURCE.not_installed(): return amount
	for entry: Dictionary in worn_rows(world).defence:
		if int(entry.option.InvokeOptionTypeID) != DEFENCE_REDUCTION_TYPE or not COMBAT.roll(world, int(entry.probability)): continue
		amount = maxi(0, amount - int(entry.option.Param1))
		if world.get("hud") != null: world.hud.append_log("원본 장비 발동 · %s · 피격 리덕션 %d" % [str(entry.item_name), int(entry.option.Param1)])
	return amount

## A hit of `damage` from a monster or AI user landed on the player: the self
## buff spells of type 2 rows (defence_spell523 runs the HP/MP ones).
static func on_damaged(world: Node, damage: int, attack_kind: String) -> void:
	if damage <= 0 or world.hp <= 0 or SOURCE.not_installed() or world.get("original_skills") == null: return
	for entry: Dictionary in worn_rows(world).defence:
		var option: Dictionary = entry.option
		if int(option.InvokeOptionTypeID) != DEFENCE_SPELL_TYPE or damage < int(option.get("Param2", 0)) or int(option.get("Param3", 0)) == 1: continue
		if bool(option.BySpellAttack) != (attack_kind == "magic") or not COMBAT.attack_matches(option, attack_kind): continue
		_run_plan(world, entry, null)
