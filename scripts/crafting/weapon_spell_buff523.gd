extends RefCounted
## 포텐셜 (SpellClass 69471, BuffClass 69931): while the buff is on, the magic a
## worn weapon invokes is replaced by the rows of SpellTransformID (뇌신검 1122 ->
## 69501, 커츠의 검 1242 -> 69511). The weapon's own invoke row keeps its chance
## and is rolled once; every other invoke is left alone.
##
## Readings of the replacing rows (추정): TargetAreaRadius counts cells around the
## struck target, as for the other weapon spells (enchant_attack_spell523);
## TargetLimitCount 0 is the usual 8 targets; IgnoreMagicResistance leaves the
## target's MR out of the magic hit roll, as for a cast spell. Each target has
## its own hit roll and dice. The pictures play once, on the struck target.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const BUFF_NAME := "포텐셜"
const BUFF_CLASS := 69931
const TARGETS := 8
const VALUES := {"SpellDamageBase":"base", "SpellDamageDiceNumber":"dice", "SpellDamageDiceSpotCount":"sides", "IgnoreMagicResistance":"ignore_mr"}
const ELEMENTS := {0:"physical", 1:"fire", 2:"water", 3:"wind", 4:"earth"}
static var _spells: Dictionary = {}
static var _generation: int = -1
static var _useful: Dictionary = {}

## Replaced SpellClass ID -> the replacing spell, read once per installed pack.
static func spells() -> Dictionary:
	if _generation == SOURCE.cache_generation(): return _spells
	_generation = SOURCE.cache_generation()
	_spells = {}
	if SOURCE.not_installed(): return _spells
	for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", BUFF_CLASS):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", -1)))
		if _type(bonus) != "SpellTransformID" or int(bonus.get("BonusApplicationTypeID", -1)) != 1 or int(link.get("MinSpellLevel", 0)) != 0: continue
		var spell: Dictionary = _spell(int(bonus.Value))
		if not spell.is_empty(): _spells[int(bonus.BonusApplicationTargetID)] = spell
	return _spells

static func _type(bonus: Dictionary) -> String:
	return str(SOURCE.row("BonusType", int(bonus.get("BonusTypeID", -1))).get("Name", ""))

static func _spell(id: int) -> Dictionary:
	var raw: Dictionary = SOURCE.row("SpellClass", id)
	if raw.is_empty() or raw.get("TestSpell") != false or not ELEMENTS.has(int(raw.get("ElementalTypeID", -1))): return {}
	var name: String = str(raw.Name)
	var result: Dictionary = {"id":id, "raw":raw, "name":name.substr(name.rfind("]") + 1).strip_edges(), "base":0, "dice":0, "sides":1, "ignore_mr":0,
		"element":ELEMENTS[int(raw.ElementalTypeID)], "radius":int(raw.TargetAreaRadius), "range":int(raw.CastRange)}
	for link: Dictionary in SOURCE.related("SpellBonus", "SpellClassID", id):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", -1)))
		# A row this owner does not read: the weapon keeps its own spell.
		if not VALUES.has(_type(bonus)): return {}
		result[VALUES[_type(bonus)]] = int(bonus.Value)
	return result if int(result.base) > 0 else {}

## {} while the buff is off, and for a spell it does not replace.
static func replacement(world: Node, spell_id: int) -> Dictionary:
	return spells().get(spell_id, {}) if world.active_skill_buffs.has(BUFF_NAME) else {}

static func reaches(world: Node, spell: Dictionary, target: Node) -> bool:
	return spell.is_empty() or world._weapon_cell_distance(target) <= int(spell.range)

## Whether a worn item invokes a spell the buff replaces; looked up again only
## when the worn items or their drawn slots change.
static func useful(world: Node) -> bool:
	world._all_equipped_records()
	# A drawn mythic slot changes the invokes without a rebuild of the records.
	var mythic: Variant = world.get("item_invoke523")
	var stamp: Array = [world.get_instance_id(), world.equipment_record_rebuilds, mythic.revision if mythic != null else 0, SOURCE.cache_generation()]
	if _useful.get("stamp") != stamp:
		var combat: Script = load("res://scripts/crafting/patch523_equipment_combat.gd")
		_useful = {"stamp":stamp, "value":combat.active(world, "attack_source_spell").any(func(effect: Dictionary) -> bool: return int(effect.probability) > 0 and spells().has(int(effect.option.Param1)))}
	return _useful.value

static func victims(world: Node, spell: Dictionary, target: Node) -> Array:
	var others: Array = []
	var centre: Vector2i = world._world_to_cell(target.global_position)
	for node: Node in world.monsters_root.get_children():
		if node == target or not node.has_method("is_twilight_monster") or node.dead or not node.visible or node.is_queued_for_deletion() or node.concealed523: continue
		var away: Vector2i = (world._world_to_cell(node.global_position) - centre).abs()
		if maxi(away.x, away.y) <= int(spell.radius) and world._has_line_of_sight_world(world.player.global_position, node.global_position): others.append(node)
	if others.size() >= TARGETS:
		others.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.global_position.distance_squared_to(target.global_position) < b.global_position.distance_squared_to(target.global_position))
		others.resize(TARGETS - 1)
	return [target] + others

## The weapon's roll succeeded.
static func run(world: Node, spell: Dictionary, target: Node) -> Dictionary:
	var struck: Array = victims(world, spell, target)
	var service: Object = world.original_skills
	service.triggered_fx += 1
	if world.option_awakening != null: world.option_awakening.combat.emit_spell(spell.raw, target)
	service._emit_verified_source_effect({"id":"weapon_spell:%d" % int(spell.id), "mode":"buff", "source523_effect_row":spell.raw}, "impact", target.global_position)
	service.triggered_fx -= 1
	service.original_procs.line_up(struck, _hit.bind(world, spell))
	return {"ok":true, "activated":true, "spell_class_id":int(spell.id), "targets":struck.size()}

static func _hit(victim: Node, world: Node, spell: Dictionary) -> void:
	var service: Object = world.original_skills
	if world.rng.randf() >= service.hit_chance({"attack_type":"magic", "source_spell_ignores":{"magic_resistance":int(spell.ignore_mr) == 1}}, victim):
		victim.show_miss()
		return
	var amount: int = int(spell.base)
	for die: int in int(spell.dice): amount += world.rng.randi_range(1, int(spell.sides))
	amount = service.target_damage(world._elemental_damage_to_monster(maxi(1, amount), str(spell.element), victim), victim, "magic")
	service.equipment_source_depth += 1
	victim.take_damage(maxi(0, amount), false, "magic")
	service.equipment_source_depth -= 1
	world.hud.append_log("포텐셜 · %s · 피해 %d" % [str(spell.name), amount])
