extends RefCounted
## Reviewed exact original SpellClass rows that 523 keeps without a learn row
## (2026-11-30: 총사 "[총사][구버전 보관용] 마법탄: 그랩 · 스턴 · 캔슬레이션 ·
## 호러", "브레이크: 배리어 · 카운터" and "[공통][2단] 힐").
##
## The TWILIGHT record stays the owner of learning, costs and effect values.
## Only two things come from the exact row (canonical row SHA-256 checked
## against data/skills/archived_exact_rows523.json and the installed
## definition archive): the original CastDelay as the cooldown and the row
## itself for the original effect sprites (skill_service.
## _current_source_effect_row). The public skill binding file and its pinned
## identity are not changed. Without the original archive nothing changes.
const DATA := "res://data/skills/archived_exact_rows523.json"
const SOURCE_ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const PLAYER_SKILLS = preload("res://scripts/skills/player_skills523.gd")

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

## The verified original row of a reviewed local skill, or {}.
static func row_for(id: String) -> Dictionary:
	var entry: Variant = skills().get(id)
	if not entry is Dictionary or SOURCE_ROWS.not_installed(): return {}
	var identity: String = str(SOURCE_ROWS.identity().get("source_sha256", ""))
	if identity != _generation:
		_rows.clear()
		_generation = identity
	if _rows.has(id): return _rows[id]
	var row: Dictionary = SOURCE_ROWS.row("SpellClass", int(entry.get("spell_id", -1)))
	var ok: bool = not row.is_empty() and row.get("TestSpell") == false and int(row.get("ID", -1)) == int(entry.spell_id) \
		and not PLAYER_SKILLS._source_row_json(row, str(entry.get("row_sha256", ""))).is_empty()
	_rows[id] = row if ok else {}
	return _rows[id]

## Load-time projection: the original CastDelay replaces the TWILIGHT
## approximate cooldown of an active record (evidence kept in source523_archived).
static func apply(record: Dictionary) -> bool:
	var id: String = str(record.get("id", ""))
	if not has(id) or str(record.get("activation", "")) != "active" or bool(record.get("runtime_blocked", false)): return false
	var row: Dictionary = row_for(id)
	if row.is_empty() or not (row.get("CastDelay") is int or row.get("CastDelay") is float) or float(row.CastDelay) <= 0.0: return false
	var seconds: float = float(row.CastDelay) / 1000.0
	record["source523_archived"] = {"spell_id":int(row.ID),"cooldown_before":record.get("cooldown"),"cast_delay_ms":int(row.CastDelay)}
	record["cooldown"] = seconds
	record["source523_cast_delay_ms"] = int(row.CastDelay)
	return true

static func reset() -> void:
	_rows.clear()
	_generation = ""
