extends RefCounted
## 강화 단계 방어 발동 (InvokeOption type 2 Defence_Spell, 사용자 결정
## 2026-12-08 "강화단계마법 구현"): 파푸리온/린드비오르 마갑주, 포세이돈의 방패,
## 망각의 휘장 etc. On a successful hit taken, each worn physical item's
## ItemEnchantBonus rows at its exact enchant level (BlessCode = its bless when
## the group authors that code, else 0) name an InvokeOption whose Param1 spell
## restores HP or MP: HPRestoration + HPRestorationDiceNumber d
## HPRestorationDiceSpotCount (MP alike). Probability = Bonus.Value / 1000000.
## Param2 = minimum damage, Param3 1 = PC attacks only (never for monsters),
## Param5 true = only while stunned. Rows come in pairs: BySpellAttack false
## answers melee/ranged hits, true answers magic hits; AttackTypeID filters. One roll per InvokeOption (the strongest
## probability, the equipment policy for duplicate invokes). Read at runtime
## from the definition rows; the baked equipment_rules model is unchanged.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const COMBAT = preload("res://scripts/crafting/patch523_equipment_combat.gd")
const TYPE_ID := 2
static var _groups: Dictionary = {}
static var _rows: Dictionary = {}
static var _spells: Dictionary = {}
static var fired: Array[Dictionary] = []

static func _whole(value: Variant) -> bool:
	return (value is int or (value is float and value == floorf(value)))

## EnchantBonusGroupID values of one ItemClass (its direct ItemBonus rows).
static func groups(item_class_id: int) -> Array:
	var key: String = "%s|%d" % [SOURCE.verified_key(), item_class_id]
	if _groups.has(key): return _groups[key]
	var out: Array = []
	for row: Dictionary in SOURCE.related("ItemBonus", "ItemClassID", item_class_id):
		if row.get("IsPossession") != false or not _whole(row.get("BonusID")): continue
		var bonus: Dictionary = SOURCE.row("Bonus", int(row.BonusID))
		if bonus.is_empty() or not _whole(bonus.get("BonusTypeID")) or not _whole(bonus.get("Value")): continue
		if str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).get("Name", "")) == "EnchantBonusGroupID" and int(bonus.Value) > 0 and not out.has(int(bonus.Value)):
			out.append(int(bonus.Value))
	if _groups.size() >= 512: _groups.clear()
	_groups[key] = out
	return out

## [{option, probability}] Defence_Spell rows of one item at one level/bless.
static func item_options(item_class_id: int, level: int, bless: int) -> Array:
	var key: String = "%s|%d|%d|%d" % [SOURCE.verified_key(), item_class_id, level, bless]
	if _rows.has(key): return _rows[key]
	var out: Array = []
	for group: int in groups(item_class_id):
		var rows: Array[Dictionary] = SOURCE.related("ItemEnchantBonus", "ItemEnchantBonusGroupID", group)
		var codes: Dictionary = {}
		for row: Dictionary in rows: codes[int(row.get("BlessCode", -1))] = true
		var code: int = bless if codes.has(bless) else 0
		for row: Dictionary in rows:
			if int(row.get("EnchantLevel", -1)) != level or int(row.get("BlessCode", -1)) != code or not _whole(row.get("BonusID")): continue
			var bonus: Dictionary = SOURCE.row("Bonus", int(row.BonusID))
			if bonus.is_empty() or not _whole(bonus.get("BonusTypeID")) or not _whole(bonus.get("Value")) or not _whole(bonus.get("BonusApplicationTargetID")): continue
			if str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).get("Name", "")) != "InvokeOption": continue
			var option: Dictionary = SOURCE.row("InvokeOption", int(bonus.BonusApplicationTargetID))
			if int(option.get("InvokeOptionTypeID", -1)) != TYPE_ID or spell(int(option.get("Param1", 0))).is_empty(): continue
			out.append({"option": option, "probability": clampi(int(bonus.Value), 0, 1000000)})
	if _rows.size() >= 512: _rows.clear()
	_rows[key] = out
	return out

## {"hp":[base,dice,sides],"mp":[...]} of a restoration spell; {} otherwise.
static func spell(id: int) -> Dictionary:
	var key: String = "%s|%d" % [SOURCE.verified_key(), id]
	if _spells.has(key): return _spells[key]
	var values: Dictionary = {}
	for row: Dictionary in SOURCE.related("SpellBonus", "SpellClassID", id):
		if int(row.get("MinSpellLevel", 0)) > 1 or not _whole(row.get("BonusID")): continue
		var bonus: Dictionary = SOURCE.row("Bonus", int(row.BonusID))
		if bonus.is_empty() or not _whole(bonus.get("BonusTypeID")) or not _whole(bonus.get("Value")): continue
		values[str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).get("Name", ""))] = int(bonus.Value)
	var out: Dictionary = {}
	for pool: String in ["HP", "MP"]:
		var base: int = int(values.get(pool + "Restoration", 0))
		var dice: int = int(values.get(pool + "RestorationDiceNumber", 0))
		var sides: int = int(values.get(pool + "RestorationDiceSpotCount", 0))
		if base > 0 or (dice > 0 and sides > 0): out[pool.to_lower()] = [maxi(0, base), maxi(0, dice), maxi(0, sides)]
	if _spells.size() >= 512: _spells.clear()
	_spells[key] = out
	return out

## The worn items' Defence_Spell options, strongest probability per option.
static func active(world: Node) -> Array:
	var lists: Dictionary = world.worn_lists() if world.has_method("worn_lists") else {}
	if lists.has("defence_spells"): return lists.defence_spells
	var strongest: Dictionary = {}
	var visited: Dictionary = {}
	for slot: String in world.EQUIPMENT_SLOT_ORDER:
		var worn: Variant = world.equipped_items.get(slot, {})
		if not worn is Dictionary: continue
		var id: String = str(worn.get("instance_id", ""))
		if id.is_empty() or visited.has(id): continue
		visited[id] = true
		var physical: Dictionary = world.item_instances.get(id, {})
		if physical.is_empty(): continue
		var record: Dictionary = physical.get("record", {}) if physical.get("record") is Dictionary else {}
		var class_id: Variant = record.get("source_item_class_id")
		if record.get("source_m_native_item") != true or not _whole(class_id) or int(class_id) <= 0: continue
		var bless: int = int(world.patch523_equipment.bless_code(physical)) if world.get("patch523_equipment") != null else 1
		for entry: Dictionary in item_options(int(class_id), int(physical.get("level", 0)), bless):
			var key: String = str(int(entry.option.ID))
			if not strongest.has(key) or int(entry.probability) > int(strongest[key].probability):
				var chosen: Dictionary = entry.duplicate()
				chosen["item_name"] = str(worn.get("name", ""))
				strongest[key] = chosen
	var result: Array = strongest.values()
	if not lists.is_empty():
		for entry: Dictionary in result: entry.make_read_only()
		result.make_read_only()
		lists["defence_spells"] = result
	return result

## After a hit of `damage` (> 0) from a monster landed on the player.
static func on_hit(world: Node, damage: int, attack_kind: String = "melee") -> void:
	fired.clear()
	if damage <= 0 or world.hp <= 0 or SOURCE.not_installed(): return
	var stunned: bool = is_instance_valid(world.player) and world.player.has_method("is_stunned") and world.player.is_stunned()
	for entry: Dictionary in active(world):
		var option: Dictionary = entry.option
		if damage < int(option.get("Param2", 0)) or int(option.get("Param3", 0)) == 1: continue
		if bool(option.get("BySpellAttack", false)) != (attack_kind == "magic") or not COMBAT.attack_matches(option, attack_kind): continue
		if option.get("Param5") == true and not stunned: continue
		if not COMBAT.roll(world, int(entry.probability)): continue
		var effect: Dictionary = spell(int(option.Param1))
		var restored: Dictionary = {}
		for pool: String in effect:
			var spec: Array = effect[pool]
			var amount: int = int(spec[0])
			for die: int in int(spec[1]): amount += world.rng.randi_range(1, maxi(1, int(spec[2])))
			if pool == "hp":
				var before: int = world.hp
				world.hp = mini(world._effective_max_hp(), world.hp + amount)
				restored["hp"] = world.hp - before
			else:
				var before_mp: int = world.mp
				world.mp = mini(world._effective_max_mp(), world.mp + amount)
				restored["mp"] = world.mp - before_mp
		fired.append({"option": int(option.ID), "spell": int(option.Param1), "restored": restored, "item": entry.item_name})
		if world.get("hud") != null and world.hud.has_method("append_log"):
			world.hud.append_log("원본 장비 방어 발동 · %s · %s" % [entry.item_name, " ".join(PackedStringArray(restored.keys().map(func(k): return "%s +%d" % [str(k).to_upper(), int(restored[k])])))])
