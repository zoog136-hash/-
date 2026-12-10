extends RefCounted
## 강화 단계 방어 발동: 피격 스턴 시간 감소 (InvokeOption type 26
## Defence_DebuffTimeDecrease, 지휘관의 휘장 +8 등). Original columns:
## Param1 = the SpellClassID the wearer is hit by, Param2 = seconds taken off
## that debuff, BySpellAttack true (spell hits only). Probability =
## Bonus.Value / 1000000 (the ItemEnchantBonus row's Bonus). Rows are read at
## runtime from the definition rows exactly like defence_spell523 /
## enchant_attack_spell523 (same groups, same BlessCode rule, strongest
## probability per InvokeOption); the baked equipment_rules model is unchanged.
## Receiver: the only player stun that carries a SpellClassID is an NPC spell
## (base508_boss_combat release, SpellID of the NPC attack row). Monster melee
## stuns and AI-user hits carry no spell and never match. The duration never
## goes below 0; at 0 no stun is applied.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const DEFENCE = preload("res://scripts/crafting/defence_spell523.gd")
const COMBAT = preload("res://scripts/crafting/patch523_equipment_combat.gd")
const TYPE_ID := 26
static var _rows: Dictionary = {}
static var fired: Array[Dictionary] = []

static func _whole(value: Variant) -> bool:
	return (value is int or (value is float and value == floorf(value)))

## True for a Defence_DebuffTimeDecrease row this owner runs.
static func supported(option: Dictionary) -> bool:
	if int(option.get("InvokeOptionTypeID", -1)) != TYPE_ID or not _whole(option.get("ID")): return false
	if not _whole(option.get("Param1")) or int(option.Param1) <= 0 or not _whole(option.get("Param2")) or int(option.Param2) <= 0: return false
	return option.get("BySpellAttack") == true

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
			if not supported(option): continue
			out.append({"option": option, "probability": clampi(int(bonus.Value), 0, 1000000), "row_id": int(row.ID)})
	if _rows.size() >= 512: _rows.clear()
	_rows[key] = out
	return out

## The worn items' rows, strongest probability per option.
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
				chosen["item_name"] = str(worn.get("name", ""))
				strongest[key] = chosen
	return strongest.values()

## The stun duration after the worn rows answering a hit by `spell_id`.
static func reduce(world: Node, spell_id: int, duration: float) -> float:
	fired.clear()
	if spell_id <= 0 or duration <= 0.0 or SOURCE.not_installed(): return duration
	return apply_rows(world, active(world), spell_id, duration)

## `entries` ({option, probability, item_name}) answering a hit by `spell_id`.
static func apply_rows(world: Node, entries: Array, spell_id: int, duration: float) -> float:
	for entry: Dictionary in entries:
		if duration <= 0.0: break
		var option: Dictionary = entry.option
		if int(option.Param1) != spell_id or not COMBAT.roll(world, int(entry.probability)): continue
		var before: float = duration
		duration = maxf(0.0, duration - float(int(option.Param2)))
		fired.append({"option": int(option.ID), "spell": spell_id, "item": entry.item_name, "before": before, "after": duration})
		if world.get("hud") != null and world.hud.has_method("append_log"):
			world.hud.append_log("원본 장비 발동 · %s · 스턴 시간 -%d초" % [str(entry.item_name), int(option.Param2)])
	return duration
