extends RefCounted
## The original change of a monster into another one when it is beaten:
## NpcAttribute type 25 of an NpcClass names the next NpcClass (야히1 → 야히2,
## 발록1 → 발록2, 타이탄 골렘 → 광폭한 타이탄 골렘, each 오만의 탑 floor's hidden
## guardian → 감시자 리퍼, 기란감옥 죄수 → 파우스트 악령). The type has no name in
## the client; its 221 rows all read this way. The next class has no spawn pack
## and so no level of its own: it keeps the level of the spawn it came from
## (TWILIGHT approximation). The tables carry no chance, so it always changes.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const NEXT_FORM_TYPE: int = 25
## 제니스 퀸 → 감시자 리퍼 → hidden boss is the longest original chain (3).
const MAX_CHAIN: int = 4
## 기르타스 -> 진 기르타스: the raid's texts tell the change, the tables name no
## attribute for it and put both on one cell (scripts/dungeons/girtas_raid523.gd).
const RAID_FORMS: Dictionary = {64852: 64862}
## [지배의 탑] 보스 소환석 -> [지배의 탑 정상][특수][보스] of the same name (user
## decision 2026-12-24). The original stone casts a summon (NpcAttribute 31)
## whose set names no class in the client. The stones' spawn level is 1, so the
## bosses take the one of the four that have a pack of their own (101214-101244).
const STONE_FORMS: Dictionary = {65153:65994, 65163:66004, 65173:66014, 65183:66024, 65193:66034,
	65203:66044, 65213:66054, 65223:66064, 65233:66074, 65243:66084}
const STONE_BOSS_LEVEL: int = 95
## A boss brought by a summoning item (scripts/dungeons/summoned_boss523.gd) ->
## the spawned classes that drop the item, whose spawn row lends it a level:
## 레버넌트 and 텐타클 (their second forms drop the sticks, 88 and 90), the monsters
## of 과거의 말하는 섬 (75 for 아르피어's stone, 85 for 커츠's).
const SUMMONED: Dictionary = {71674:[71731], 74754:[74794], 92632:[91962,91972,92102,92112], 92652:[91992,92012,92022,92122,92132,93082]}
## The level a class fights at where its spawn row says `placed`.
static func spawn_level(npc_id: int, placed: int) -> int:
	return STONE_BOSS_LEVEL if STONE_FORMS.values().has(npc_id) else placed

## Kinds whose change belongs to content with its own run or staging.
const STAGED_LABELS: Array[String] = ["[이벤트]", "[도전", "[시련", "[초보존]", "[파티던전", "[테스트]", "[월드보스]", "[혈맹레이드]", "[할파스레이드]", "[디펜스]"]

## The NpcClass this one becomes, or 0. 0 as well for staged content and when
## the next class is only a prop (no experience and no original boss row).
## The answer depends on the original rows only: kept per class while the same
## definitions stay read (every spawn view of 아덴 asks it on a first build).
static var _next: Dictionary = {}
static var _next_generation: int = -1
static func next_form(npc_id: int) -> int:
	if npc_id < 1: return 0
	if _next_generation != SOURCE.cache_generation():
		_next = {}
		_next_generation = SOURCE.cache_generation()
	if _next.has(npc_id): return _next[npc_id]
	var form: int = _read_next_form(npc_id)
	if not SOURCE.not_installed(): _next[npc_id] = form
	return form

static func _read_next_form(npc_id: int) -> int:
	var told: int = int(RAID_FORMS.get(npc_id, STONE_FORMS.get(npc_id, 0)))
	if told > 0 and not SOURCE.row("NpcClass", told).is_empty(): return told
	for row: Dictionary in SOURCE.related("NpcAttribute", "NpcClassID", npc_id):
		if int(row.get("NpcAttributeTypeID", 0)) != NEXT_FORM_TYPE: continue
		var target: int = int(row.get("Value", 0))
		var source: Dictionary = SOURCE.row("NpcClass", npc_id)
		var other: Dictionary = SOURCE.row("NpcClass", target)
		if source.is_empty() or other.is_empty() or target == npc_id: return 0
		if source.get("TestNPC") != false or other.get("TestNPC") != false: return 0
		for label: String in STAGED_LABELS:
			if str(source.get("Name", "")).contains(label) or str(other.get("Name", "")).contains(label): return 0
		if int(other.get("Exp", 0)) <= 0 and SOURCE.related("UIBossNpcClass", "NpcClassID", target).is_empty(): return 0
		return target
	return 0

## The [밤] class of a [낮] class, or 0: NpcAttribute 661 is 1 on the day and 11
## on the night kinds of 어둠의 수련 던전, 671 names the other one. Not a change of
## a beaten monster: the class that spawns there at night (is_night).
const DAY_NIGHT_TYPE: int = 661
const DAY: int = 1
const NIGHT: int = 11
const TWIN_TYPE: int = 671
static func night_form(npc_id: int) -> int:
	if npc_id < 1 or _attribute(npc_id, DAY_NIGHT_TYPE) != DAY: return 0
	var twin: int = _attribute(npc_id, TWIN_TYPE)
	return twin if twin > 0 and _attribute(twin, DAY_NIGHT_TYPE) == NIGHT and _attribute(twin, TWIN_TYPE) == npc_id else 0

static func _attribute(npc_id: int, type: int) -> int:
	for row: Dictionary in SOURCE.related("NpcAttribute", "NpcClassID", npc_id):
		if int(row.get("NpcAttributeTypeID", 0)) == type: return int(row.get("Value", 0))
	return 0

## DaynightConstant DayBegin 6 and DayEnd 18, on the Korean clock (user decision
## 2026-12-24; the tables do not name the clock).
const DAY_BEGIN_HOUR: int = 6
const DAY_END_HOUR: int = 18
static func is_night(unix_time: int) -> bool:
	var hour: int = int(Time.get_datetime_dict_from_unix_time(unix_time + 9 * 3600).hour)
	return hour < DAY_BEGIN_HOUR or hour >= DAY_END_HOUR

## True when `npc_id` is a later form, the night class, or a boss summoned with
## an item, of the spawned class `first`.
static func follows(first: int, npc_id: int) -> bool:
	if npc_id > 0 and npc_id == night_form(first): return true
	if SUMMONED.has(npc_id): return first in SUMMONED[npc_id]
	var form: int = first
	for _step: int in MAX_CHAIN:
		form = next_form(form)
		if form == 0: return false
		if form == npc_id: return true
	return false

## The encounter key of a later form: the same spawn and place, the next class.
static func form_key(source_key: String, npc_id: int) -> String:
	var parts: PackedStringArray = source_key.split(":")
	if parts.size() != 7: return ""
	parts[2] = str(npc_id)
	return ":".join(parts)

static func npc_of(source_key: String) -> int:
	var parts: PackedStringArray = source_key.split(":")
	return int(parts[2]) if parts.size() == 7 and parts[2].is_valid_int() else 0
