extends RefCounted
## Original effect rows of 523 skills whose own row has no effect sprite field
## (2026-11-30). "#메인", "#OFF" and "#SpellCastAll" rows such as 데몰리션,
## 트리플 애로우, 스태틱 필드 or 클리어 carry no Caster/Effect/EffectExplosion/
## Success/Fail/CriticalEffectSpriteID: the original client shows the sprites
## of the spells they run (SpellBonus NextSpellClassID, SpellClassID,
## ToggleOnSpellClassID ..., their buffs' invoke options). The cast therefore
## showed no original effect at all.
##
## data/skills/linked_effect_rows523.json (tools/skills/
## build_linked_effect_rows523.py) lists, per skill, the first such linked rows
## of the same skill (canonical row SHA-256 pinned, the skill's own row too).
## The effect owner (skill_service._current_source_effect_row) uses the first
## listed row that selects an original effect; nothing else changes (learning,
## costs, effects and cooldowns stay with the skill's own row). Without the
## original archive, or when a pin differs, nothing changes.
const DATA := "res://data/skills/linked_effect_rows523.json"
const SOURCE_ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const PLAYER_SKILLS = preload("res://scripts/skills/player_skills523.gd")
const STAGE_FIELDS := ["CasterEffectSpriteID", "EffectSpriteID", "EffectExplosionSpriteID", "SuccessEffectSpriteID", "FailEffectSpriteID", "CriticalEffectSpriteID"]

static var _skills: Dictionary = {}
static var _loaded: bool = false
static var _rows: Dictionary = {}
static var _generation: String = ""

static func skills() -> Dictionary:
	if not _loaded:
		_loaded = true
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		if parsed is Dictionary and int(parsed.get("schema", 0)) == 1 and parsed.get("skills") is Dictionary: _skills = parsed.skills
	return _skills

static func has(id: String) -> bool:
	return skills().has(id)

## Whether an original SpellClass row has any effect sprite field of its own.
static func has_sprite_field(row: Dictionary) -> bool:
	for field: String in STAGE_FIELDS:
		var value: Variant = row.get(field)
		if (value is int or value is float) and int(value) > 0: return true
	return false

## The verified linked rows of a skill whose own verified row is `own`, in
## the listed order ([] when the skill is not listed, the archive is not
## installed or any pin differs).
static func rows_for(id: String, own: Dictionary) -> Array:
	var entry: Variant = skills().get(id)
	if not entry is Dictionary or own.is_empty() or SOURCE_ROWS.not_installed(): return []
	if int(own.get("ID", -1)) != int(entry.get("spell_id", -2)) or has_sprite_field(own): return []
	var identity: String = str(SOURCE_ROWS.identity().get("source_sha256", ""))
	if identity != _generation:
		_rows.clear()
		_generation = identity
	if _rows.has(id): return _rows[id]
	var verified: Array = []
	if not PLAYER_SKILLS._source_row_json(own, str(entry.get("row_sha256", ""))).is_empty():
		for linked: Variant in entry.get("rows", []):
			if not linked is Dictionary: continue
			var row: Dictionary = SOURCE_ROWS.row("SpellClass", int(linked.get("spell_id", -1)))
			if row.is_empty() or row.get("TestSpell") != false or int(row.get("ID", -1)) != int(linked.spell_id) or not has_sprite_field(row): continue
			if PLAYER_SKILLS._source_row_json(row, str(linked.get("row_sha256", ""))).is_empty(): continue
			verified.append(row)
	_rows[id] = verified
	return verified

static func reset() -> void:
	_rows.clear()
	_generation = ""
