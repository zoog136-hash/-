extends RefCounted
## Connect exact accessory triggers while the physical rank is in use. The
## existing equipment bake remains an unchanged, verified original-row index.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const ENHANCE = preload("res://scripts/crafting/patch523_enhancement.gd")
const PROJECTOR = preload("res://scripts/crafting/patch523_enchantment_projection.gd")
const RULES_PROJECTION = preload("res://scripts/crafting/patch523_rules_projection.gd")
const COMBAT = preload("res://scripts/crafting/patch523_equipment_combat.gd")
const KINDS := {3:"attack_fixed_damage", 5:"defence_flat_reduction", 6:"attack_weapon_scale"}
const MAX_RANKS := 256

static var _ranks: Dictionary = {}

static func recovered_effect(row_id: int, option: Dictionary, bonus_type: Dictionary, bonus: Dictionary) -> Dictionary:
	var kind: Variant = option.get("InvokeOptionTypeID")
	var attack_type: Variant = option.get("AttackTypeID")
	if not PROJECTOR._integer(kind) or not PROJECTOR._integer(attack_type) or not KINDS.has(int(kind)):
		return {}
	if not PROJECTOR._integer(bonus.get("Value")) or typeof(bonus_type.get("UnitID")) not in [TYPE_INT, TYPE_FLOAT]:
		return {}
	var normalized: Dictionary = option.duplicate()
	normalized["InvokeOptionTypeID"] = int(kind)
	normalized["AttackTypeID"] = int(attack_type)
	if not PROJECTOR.new()._live_invoke(normalized, bonus_type, bonus): return {}
	var effect: Dictionary = {"row_id":row_id, "probability":bonus.Value, "option":option, "kind":KINDS[int(kind)]}
	return effect if COMBAT.valid(effect) else {}

static func for_physical_rank(book: Object, record: Dictionary, bless: int, rank: int) -> Dictionary:
	var basis: Dictionary = record.get("patch523_effect_basis", {})
	if basis.get("selection") != "source_exact_level" or basis.get("sha256") != book.digest 			or basis.get("bless_code") != bless or bless not in [1,2] or rank < 0 or rank > 21:
		return record
	var identity: Dictionary = SOURCE.identity()
	if identity.get("source_sha256") != SOURCE.SOURCE_SHA or record.get("source_definition_archive") != identity:
		return record
	var id: String = ENHANCE.item_id(record)
	if id.is_empty(): return record
	var key: Array = [book.digest, id, bless, rank]
	if not _ranks.has(key):
		if _ranks.size() >= MAX_RANKS: _ranks.clear()
		_ranks[key] = _read_rank(id, bless, rank) if book.catalog_identity_matches(record, id) else []
	var recovered: Array = _ranks[key]
	if recovered.is_empty(): return record
	var levels: Dictionary = record.get("patch523_invoke_options", {}).duplicate()
	var level_key: String = str(rank)
	var active: Array = levels.get(level_key, []).duplicate()
	var already: Dictionary = {}
	for effect: Dictionary in active: already[int(effect.row_id)] = true
	for effect: Dictionary in recovered:
		if already.has(effect.row_id): continue
		active.append(effect.duplicate(true))
	levels[level_key] = active
	var output: Dictionary = record.duplicate()
	output["patch523_invoke_options"] = levels
	return output

static func _read_rank(id: String, bless: int, rank: int) -> Array[Dictionary]:
	# Apply the existing group and blessing selectors to verified source
	# rows for this item. The caller keeps existing compiled rows by ID.
	var rows: Array = RULES_PROJECTION.source_fields(id).get("enchant_effects", [])
	var exact_groups: Dictionary = {}
	for row: Dictionary in rows:
		if row.BlessCode == bless: exact_groups[int(row.ItemEnchantBonusGroupID)] = true
	var effects: Array[Dictionary] = _read_selected(rows, exact_groups, bless, rank)
	if rank == 21 and effects.is_empty() and ENHANCE.policy().get("missing_level21_invoke") == "keep_level20":
		return _read_selected(rows, exact_groups, bless, 20)
	return effects

static func _read_selected(rows: Array, exact_groups: Dictionary, bless: int, rank: int) -> Array[Dictionary]:
	var effects: Array[Dictionary] = []
	var seen: Dictionary = {}
	for row: Dictionary in rows:
		if row.EnchantLevel != rank or row.BlessCode != (bless if exact_groups.has(int(row.ItemEnchantBonusGroupID)) else 0):
			continue
		var row_id: int = int(row.ID)
		if seen.has(row_id):
			continue
		var bonus: Dictionary = SOURCE.row("Bonus", int(row.BonusID))
		if bonus.get("BonusApplicationTypeID") != 10 or not PROJECTOR._integer(bonus.get("BonusApplicationTargetID")):
			continue
		var type: Dictionary = SOURCE.row("BonusType", int(bonus.get("BonusTypeID", 0)))
		if type.get("Name") != "InvokeOption": continue
		var option: Dictionary = SOURCE.row("InvokeOption", int(bonus.BonusApplicationTargetID))
		var effect: Dictionary = recovered_effect(row_id, option, type, bonus)
		if effect.is_empty(): continue
		seen[row_id] = true
		effects.append(effect)
	return effects
