extends RefCounted
## 랭킹 window (original UI/RankingScene.csb): the experience ranking of the
## player and the AI users, server and per class, and its rank bonuses
## (exp_rank_source523.gd). Held by ai_user_state, saved under its key.
## The order is taken once a day at rules "exp_ranking" refresh time; until the
## next one the order, the classes in it and the bonuses stand still. Several
## days away are one refresh. A clock set back never refreshes: it waits for the
## next refresh time after the present one. Before the first one nobody ranks.
const SOURCE := preload("res://scripts/ai_users/exp_rank_source523.gd")
const PLAYER := "player"
const VERSION := 1
const DAY := 86400
const KST := 9 * 3600
## More places than the original count are never read from a save.
const PLACES_MAX := 1000

## Original rows (exp_rank_source523.tables()); a test may set its own.
var tables: Dictionary = {}
var rules: Dictionary = {}
## Day number of the last refresh, or of the first sight without one; -1 none.
var day: int = -1
## Read-only [[id, class id], ...] in rank order, shared with every save, and
## the one before it (for the original 상승 / 하락 / 유지 / 신규 marks). The
## place of a user who is gone is ["", 0].
var order: Array = []
var before: Array = []
## id -> rank, from `order` and `before`: [server, class].
var ranks: Dictionary = {}
var ranks_before: Dictionary = {}
## Counts every new order; an open window compares it.
var version: int = 0
var _boards: Dictionary = {}
var _bonuses: Dictionary = {}
var _rows: Dictionary = {}

func reset() -> void:
	day = -1
	_set_order([], [])

func rows() -> Dictionary:
	if tables.is_empty(): tables = SOURCE.tables()
	return tables

## Without the original rows there is no ranking.
func available() -> bool:
	return not rows().is_empty() and not rules.is_empty()

func _anchor() -> int:
	return int(rules.get("refresh_hour", 5)) * 3600 + int(rules.get("refresh_minute", 1)) * 60 - KST

func day_of(at: int) -> int:
	return floori(float(at - _anchor()) / DAY)

func next_refresh(at: int) -> int:
	return (day_of(at) + 1) * DAY + _anchor()

## True when the daily refresh is due. The first sight of the ranking and a
## clock that went back only note the present day.
func due(at: int) -> bool:
	var today: int = day_of(at)
	if today == day or not available(): return false
	if day >= 0 and today > day: return true
	day = today
	return false

## `entries`: [[id, class id, level, share of the next level's experience]].
## Equal ones keep their previous order, then the id decides (TWILIGHT 추정).
## True when the player's own bonuses changed.
func refresh(at: int, entries: Array) -> bool:
	var own: Array = bonuses(PLAYER).views
	entries.sort_custom(func(a: Array, b: Array) -> bool:
		if a[2] != b[2]: return a[2] > b[2]
		if a[3] != b[3]: return a[3] > b[3]
		var first: int = _place(ranks, a[0])
		var second: int = _place(ranks, b[0])
		return first < second if first != second else str(a[0]) < str(b[0]))
	entries.resize(mini(entries.size(), int(rows().get("count", 100))))
	day = day_of(at)
	_set_order(entries.map(func(entry: Array) -> Array: return [entry[0], entry[1]]), order)
	return bonuses(PLAYER).views != own

static func _place(from: Dictionary, id: String) -> int:
	return int(from[id][0]) if from.has(id) else PLACES_MAX + 1

func _set_order(next: Array, previous: Array) -> void:
	order = _locked(next)
	before = _locked(previous)
	ranks = _ranks_of(order)
	ranks_before = _ranks_of(before)
	version += 1
	_boards = {}
	_bonuses = {}
	_rows = {}

static func _locked(list: Array) -> Array:
	if list.is_read_only(): return list
	for entry: Array in list: entry.make_read_only()
	list.make_read_only()
	return list

static func _ranks_of(list: Array) -> Dictionary:
	var out: Dictionary = {}
	var seen: Dictionary = {}
	for i: int in range(list.size()):
		var id: String = list[i][0]
		var class_id: int = list[i][1]
		seen[class_id] = int(seen.get(class_id, 0)) + 1
		if not id.is_empty(): out[id] = [i + 1, seen[class_id] if class_id > 0 else 0]
	return out

# ---------------------------------------------------------------- reading

## Rank of `id` on the server (class_board false) or its class board; 0 none.
func rank(id: String, class_board: bool = false) -> int:
	return int(ranks[id][1 if class_board else 0]) if ranks.has(id) else 0

func rank_before(id: String, class_board: bool = false) -> int:
	return int(ranks_before[id][1 if class_board else 0]) if ranks_before.has(id) else 0

## The class `id` was ranked with.
func class_of(id: String) -> int:
	return int(order[rank(id) - 1][1]) if ranks.has(id) else 0

## Ranked ids of the whole server (0) or of one class, first rank first.
func board(class_id: int = 0) -> Array:
	if not _boards.has(class_id):
		_boards[class_id] = order.filter(func(entry: Array) -> bool: return entry[0] != "" and (class_id == 0 or entry[1] == class_id)).map(func(entry: Array) -> String: return entry[0])
	return _boards[class_id]

## The four slots of a row: the view of each slot, {} without one.
func slots(id: String, class_board: bool) -> Array:
	var out: Array = [{}, {}, {}, {}]
	var class_id: int = class_of(id)
	for view: Dictionary in rows().get("classes", {}).get(class_id, []) if class_board else rows().get("server", []):
		if view.class_id in [0, class_id]: out[view.slot] = view
	return out

## What `id` holds: {"views":[view id], "values":{key:int}, "server":[view],
## "class":[view]}. Every slot whose rank limit is reached counts (추론:
## RankBonusSetSlot has one slot per limit).
func bonuses(id: String) -> Dictionary:
	if _bonuses.has(id): return _bonuses[id]
	var out: Dictionary = {"views":[], "values":{}, "server":[], "class":[]}
	if not ranks.is_empty() and available():
		for group: String in ["server", "class"]:
			var place: int = rank(id, group == "class")
			if place <= 0: continue
			for view: Dictionary in slots(id, group == "class"):
				if view.is_empty() or place > int(view.max): continue
				out[group].append(view)
				out.views.append(view.id)
				for key: String in view.values: out.values[key] = int(out.values.get(key, 0)) + int(view.values[key])
		_bonuses[id] = out
	return out

func buff_value(id: String, key: String) -> int:
	if ranks.is_empty() or not ranks.has(id): return 0
	return int(bonuses(id).values.get(key, 0))

## A bonus without a receiver says so, as in the PVP북.
static func shown_lines(views: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for view: Dictionary in views:
		for text: String in view.lines: out.append(text + (" (적용되지 않음)" if text in view.unapplied else ""))
	return out

## The player's rank buffs for the effect row and the 버프 정보 window: the
## server one (랭크 1~4단계) and 클래스 랭크. Made once per order.
func player_rows() -> Dictionary:
	if not _rows.is_empty() or not ranks.has(PLAYER) or not available(): return _rows
	var held: Dictionary = bonuses(PLAYER)
	for buff: Dictionary in rows().buffs:
		if rank(PLAYER) <= int(buff.max):
			_add_row(buff, held.server, rank(PLAYER))
			break
	if not held["class"].is_empty(): _add_row(rows().class_buff, held["class"], rank(PLAYER, true))
	return _rows

## place: the rank that gives this buff, on the server or in the class.
func _add_row(buff: Dictionary, views: Array, place: int) -> void:
	_rows["exp_rank_%d" % int(buff.id)] = {"passive":true, "display_name":str(buff.name), "desc":"", "value_lines":shown_lines(views), "row_values":2, "rank":place,
		"source_buff_class":buff.row, "source_snapshot":"patch523"}

# ---------------------------------------------------------------- persistence

func export_state() -> Dictionary:
	return {"v":VERSION, "day":day, "rows":order, "prev":before} if day >= 0 else {}

static func _whole(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and float(value) == floorf(float(value)) and absf(float(value)) < 9.0e15

## A missing or foreign value starts empty; a damaged entry leaves only its own
## place empty, a damaged previous order only its marks.
func import_state(raw: Variant, roster: Dictionary) -> void:
	reset()
	if not raw is Dictionary or not _whole(raw.get("v")) or int(raw.v) != VERSION: return
	if _whole(raw.get("day")) and int(raw.day) >= 0: day = int(raw.day)
	_set_order(_read(raw.get("rows"), roster), _read(raw.get("prev"), roster))

static func _read(raw: Variant, roster: Dictionary) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	if raw is Array:
		for entry: Variant in raw.slice(0, PLACES_MAX):
			var good: bool = entry is Array and entry.size() == 2 and entry[0] is String and _whole(entry[1]) and int(entry[1]) >= 0 and not seen.has(entry[0]) and (entry[0] == PLAYER or roster.has(entry[0]))
			out.append([entry[0], int(entry[1])] if good else ["", 0])
			if good: seen[entry[0]] = true
	return out
