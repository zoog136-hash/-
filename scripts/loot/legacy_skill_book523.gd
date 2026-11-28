extends RefCounted
## TWILIGHT 근사: legacy original skill books with no BuffCardID.
## Some original 523 BuffCardDrawer rows (마법서 (라이트)(각인) #260, 정령의 수정
## (버닝 웨폰) #342 …) are still sold by merchants and given by boxes but carry
## no ItemBonus at all, so they had no learning rule and showed 사용 then
## "보관용". Each has a later row with the exact same original Name whose
## BuffCardID → SpellClass is defined (#260 → #177192). Such a book learns
## that row's skill through the existing skill-book owner. Only an exact Name
## match to exactly one learnable row is used; nothing is guessed otherwise.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const CATEGORY := 83 ## BuffCardDrawer

static var _names: Dictionary = {}
static var _source: String = ""

static func _index() -> Dictionary:
	var sha: String = str(SOURCE.identity().get("source_sha256", ""))
	if _source == sha: return _names
	_names = {}
	_source = sha
	for row: Dictionary in SOURCE.rows("ItemClass"):
		if int(row.get("CategoryID", 0)) != CATEGORY or row.get("TestItem", true) != false: continue
		var name: String = str(row.get("Name", ""))
		if not _names.has(name): _names[name] = []
		_names[name].append(int(row.get("ID", 0)))
	return _names

## The exact-name row's learning spec, or {} when this book has its own rule,
## has any ItemBonus, or no single learnable exact-name row exists.
static func twin_spec(record: Dictionary, definition: Dictionary) -> Dictionary:
	var raw: Dictionary = definition.get("original_item", {})
	if int(raw.get("CategoryID", 0)) != CATEGORY or raw.get("TestItem") != false: return {}
	if not definition.get("item_bonus", []).is_empty(): return {}
	var own: Dictionary = FIELDS.full(record).get("source_use_spec", {})
	if str(own.get("kind", "")) == "source_skill_book": return {}
	var found: Array[Dictionary] = []
	for id: int in _index().get(str(raw.get("Name", "")), []):
		if id == int(raw.get("ID", 0)): continue
		var twin: Dictionary = D.variant_item(D.definition_id(str(id)).get("native_record", {}), 1)
		if twin.is_empty(): continue
		var spec: Dictionary = FIELDS.full(twin).get("source_use_spec", {})
		if spec.get("kind") == "source_skill_book" and spec.get("activation_status") == "unrestricted": found.append(spec)
	if found.size() != 1: return {}
	var spec: Dictionary = found[0].duplicate(true)
	spec["twilight_legacy_book_of"] = int(spec.get("source_item_class_id", 0))
	return spec
