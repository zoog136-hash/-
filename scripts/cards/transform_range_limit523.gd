extends RefCounted
## Original current523 BonusType 642 MaxAttackRange (최대 공격 거리 제한): the
## equipped 변신 card's own BuffBonus row caps the weapon's attack range in
## cells. A card with class/gender rows (BuffCardByClass) uses the row of the
## playing character, exactly as its other bonuses do. A card without the row
## has no cap.
## BonusType 8912 IgnoreMaxAttackRange (변신 무관): a learned passive whose own
## buff carries it lifts the cap (룬 마스터리, 어쌔신, 체인소드 마스터리(임팩트) ...).
## 활, 건틀렛, 라이플, 핸드캐넌 and 바주카 are not capped. 추정(해석): the tables
## state no such exemption. The rows sit mostly on forms whose buff is named 근거리,
## 중거리 or 마법, never on a 원거리 form and on only 5 of the 48 만능 forms;
## of those, 해방된 할파스 and 지배자 기르타스 give the 총사 3 cells although
## that class shoots with weapons that reach 6-10.
## Nothing here is computed per hit: the cap is kept until the card, the class
## or the original tables change, the passives until the learned skills do.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const BASE = preload("res://scripts/lineagem_base508.gd")
const ITEM_USES = preload("res://scripts/loot/original_item_uses523.gd")
const MAX_ATTACK_RANGE := 642
const IGNORE_MAX_ATTACK_RANGE := 8912
const WEAPON_TYPE := 31
const BUFF_CLASS := 78
const REQUIRED_SPELL := 4514
## SpellClassID, ActiveSpellPassiveSpellClassID: spells that come with a spell.
const CHILD_SPELLS: Array[int] = [66, 9372]

var world: Node
var _card: Dictionary = {}
var _card_context: Array = []
var _cap: int = 0
var _lifting: Array[Dictionary] = []
var _lifting_context: Array = []
## Diagnostics: how often each part was read again.
var cap_reads: int = 0
var passive_reads: int = 0
static var _spell_memo: Dictionary = {}
static var _spell_memo_generation: int = -1

func _init(owner: Node) -> void: world = owner

func invalidate() -> void:
	_card_context.clear()
	_lifting_context.clear()

## The equipped form's cap in cells, 0 without one. While a 영웅 변신 주문서 runs
## the worn card waits, and the scroll's own row counts.
func cap() -> int:
	var scroll: int = ITEM_USES.form_range_cap(world)
	if scroll >= 0: return scroll
	var value: Variant = world.equipped_catalog.get("변신", {})
	var card: Dictionary = value if value is Dictionary else {}
	if card.is_empty(): return 0
	if _card_context.size() == 3 and is_same(card, _card) and _card_context[0] == BASE.character_class_id \
		and _card_context[1] == BASE.character_gender_id and _card_context[2] == SOURCE.cache_generation(): return _cap
	cap_reads += 1
	_cap = of_record(world._verified_catalog_record("변신", card))
	_card = card
	_card_context = [BASE.character_class_id, BASE.character_gender_id, SOURCE.cache_generation()]
	return _cap

## MaxAttackRange of a resolved card record (its class row already applied).
static func of_record(record: Dictionary) -> int:
	var result: int = 0
	for detail: Dictionary in record.get("source_bonuses", []):
		if int(detail.get("bonus_type", {}).get("ID", 0)) != MAX_ATTACK_RANGE or not _plain(detail.get("buff_bonus", {}), detail.get("bonus", {})): continue
		var value: int = int(detail.bonus.get("Value", 0))
		if value > 0: result = value if result == 0 else mini(result, value)
	return result

static func _plain(link: Dictionary, bonus: Dictionary) -> bool:
	for field: String in ["CharacterLevel", "CharacterClass", "MinSpellLevel"]:
		if int(link.get(field, 0)) != 0: return false
	return int(bonus.get("BonusApplicationTypeID", 0)) == 0 and int(bonus.get("BonusApplicationTargetID", 0)) == 0

## Whether a learned passive ignores the cap with this weapon now.
func lifted(weapon_type_id: int) -> bool:
	if world.original_skills == null: return false
	var catalog: Object = world.original_skills.catalog
	_refresh_lifting(catalog)
	for row: Dictionary in _lifting:
		if (row.weapons.is_empty() or weapon_type_id in row.weapons) and catalog.by_id.has(row.id) and catalog.enabled(catalog.by_id[row.id]) \
			and row.requires.all(func(id: String) -> bool: return int(catalog.learned.get(id, 0)) > 0): return true
	return false

func _refresh_lifting(catalog: Object) -> void:
	# The revision also changes when a loaded state holds as many skills.
	var context: Array = [catalog.revision, catalog.learned.size(), SOURCE.cache_generation(), world.job_class]
	if _lifting_context == context: return
	passive_reads += 1
	_lifting_context = context
	_lifting.clear()
	var bindings: Dictionary = catalog.source523.bindings.get("skills", {})
	for id: String in catalog.learned:
		var spell_id: int = int(bindings.get(id, {}).get("spell_id", 0))
		if spell_id <= 0: continue
		for grant: Dictionary in spell_grants(spell_id):
			var requires: Array[String] = []
			var known: bool = true
			for required: int in grant.requires:
				if required == spell_id: continue
				var holder: String = ""
				for other: String in bindings:
					if int(bindings[other].get("spell_id", 0)) == required: holder = other; break
				if holder.is_empty(): known = false
				else: requires.append(holder)
			if known: _lifting.append({"id":id, "weapons":grant.weapons, "requires":requires})

## The IgnoreMaxAttackRange buffs a passive spell gives: the weapon types the
## spell and buff rows name (none: any) and the other spells they need.
static func spell_grants(spell_id: int) -> Array:
	if _spell_memo_generation != SOURCE.cache_generation():
		_spell_memo.clear()
		_spell_memo_generation = SOURCE.cache_generation()
	if not _spell_memo.has(spell_id): _spell_memo[spell_id] = _walk(spell_id, [], [], 0)
	return _spell_memo[spell_id]

static func _walk(spell_id: int, weapons: Array, requires: Array, depth: int) -> Array:
	var result: Array = []
	if depth > 3: return result
	var held: Array = weapons.duplicate()
	var needed: Array = requires.duplicate()
	var buffs: Array[int] = []
	var children: Array[int] = []
	for link: Dictionary in SOURCE.related("SpellBonus", "SpellClassID", spell_id):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", 0)))
		if not _plain(link, bonus): continue
		var kind: int = int(bonus.get("BonusTypeID", 0))
		var value: int = int(bonus.get("Value", 0))
		if kind == WEAPON_TYPE: held.append(value)
		elif kind == REQUIRED_SPELL and depth > 0: needed.append(value) # learning the spell itself already asked for the rest
		elif kind == BUFF_CLASS: buffs.append(value)
		elif kind in CHILD_SPELLS: children.append(value)
	for buff_id: int in buffs:
		var named: Array = held.duplicate()
		var ignores: bool = false
		for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", buff_id):
			var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", 0)))
			if not _plain(link, bonus): continue
			match int(bonus.get("BonusTypeID", 0)):
				IGNORE_MAX_ATTACK_RANGE: ignores = ignores or int(bonus.get("Value", 0)) == 1
				WEAPON_TYPE: named.append(int(bonus.get("Value", 0)))
		if ignores: result.append({"buff":buff_id, "weapons":named, "requires":needed})
	for child: int in children: result.append_array(_walk(child, held, needed, depth + 1))
	return result
