extends RefCounted
## PVP 랭킹 of the player and the AI users (original PVP북 rules; the numbers of
## the rule text are in ai_user_rules.json "ranking", the bands in
## rank_source523.gd). Held by ai_user_state, saved under its key.
## A kill changes only the killer, the victim and the assisters. The order is
## sorted only when a score changed, and at most once per original refresh
## interval. Every Wednesday 05:00 KST the order freezes into the ranks that
## give the buff until the next Wednesday, and the scores are cleared: the first
## scored kill, 도움 or death of the new week gives the start score of the level.
const SOURCE := preload("res://scripts/ai_users/rank_source523.gd")
const PLAYER := "player"
const VERSION := 1
const WEEK_SECONDS := 604800
## Wednesday 1970-01-07 05:00 KST, in unix seconds.
const WEEK_ANCHOR := 6 * 86400 + 5 * 3600 - 9 * 3600
const SCORE_MAX := 1000000000

## Original rows (rank_source523.tables()); a test may set its own.
var tables: Dictionary = {}
var rules: Dictionary = {}
## The daily experience ranking (set by ai_user_state).
var exp_ranking: RefCounted
var week: int = -1
## id -> [score, order number of the change that reached it].
var scores: Dictionary = {}
var _changes: int = 0
## Read-only copies for the save, made again only after a change: a save
## shares them instead of copying them. The key is what they were made from.
var _saved_scores: Dictionary = {}
var _saved_scores_of: Array = []
var _saved_held: Array = []
var _saved_held_of: Array = []
## id -> unix time of the last counted death.
var deaths: Dictionary = {}
## The same for deaths in off-field fights. Nobody saw them, so they only limit
## the next off-field fight. Not saved: rank_users.gd waits after a load.
var away_deaths: Dictionary = {}
## Ranks frozen at the last weekly boundary: id -> rank.
var held: Dictionary = {}
var held_week: int = -1
## The player's 랭커 버프 is another one (or none) since the last read of the
## boundary (take_player_band_change).
var _player_band_changed: bool = false
## Published order [[id, score at the refresh]] and its id -> rank.
var order: Array = []
var ranks: Dictionary = {}
var sorts: int = 0
var _slot: int = -1
var _dirty: bool = false

static func week_of(at: int) -> int:
	return floori(float(at - WEEK_ANCHOR) / WEEK_SECONDS)

static func week_end(at: int) -> int:
	return (week_of(at) + 1) * WEEK_SECONDS + WEEK_ANCHOR

func reset() -> void:
	week = -1
	held_week = -1
	_slot = -1
	_changes = 0
	_saved_scores_of = []
	_saved_held_of = []
	_dirty = false
	for part: Variant in [scores, deaths, away_deaths, held, order, ranks]: part.clear()

func rows() -> Dictionary:
	if tables.is_empty(): tables = SOURCE.tables()
	return tables

## Without the original rows there is no ranking: nothing counts.
func available() -> bool:
	return not rows().is_empty() and not rules.is_empty()

func refresh_seconds() -> int:
	return maxi(1, int(tables.get("refresh_seconds", 300)))

## A value TWILIGHT decided because the original states none (rules "twilight").
func local_rule(key: String, fallback: Variant) -> Variant:
	var part: Variant = rules.get("twilight", {})
	return (part as Dictionary).get(key, fallback) if part is Dictionary else fallback

func score(id: String) -> int:
	return int(scores[id][0]) if scores.has(id) else 0

func rank(id: String) -> int:
	return int(ranks.get(id, 0))

# ---------------------------------------------------------------- scoring

## PVP기록 rule: a victim of level 45+, once per 5 minutes. Counts the death.
## An off-field fight waits for both kinds of death, a seen one for seen ones.
func count_death(victim: String, victim_level: int, at: int, off_field: bool = false) -> bool:
	if victim_level < int(rules.get("victim_min_level", 45)): return false
	var wait: int = int(rules.get("repeat_death_seconds", 300))
	for table: Dictionary in [deaths, away_deaths]:
		for id: String in table.keys():
			if at - int(table[id]) >= wait: table.erase(id)
			elif int(table[id]) > at: table[id] = at # the clock went back: wait again
	if deaths.has(victim) or (off_field and away_deaths.has(victim)): return false
	(away_deaths if off_field else deaths)[victim] = at
	return true

func start_score(level: int) -> int:
	var found: int = 0
	for band: Array in local_rule("start_scores", []):
		if level >= int(band[0]): found = maxi(found, int(band[1]))
	return found

## The start score, once a week: at the first scored kill, 도움 or death.
func enrol(id: String, level: int) -> void:
	if not scores.has(id): _write(id, start_score(level))

## 처치 점수 with the gap correction: a half rounds up.
func kill_points(killer_score: int, victim_score: int) -> int:
	var gap: float = float(victim_score - killer_score) / float(local_rule("gap_divisor", 100))
	return clampi(floori(float(rules.get("kill_score", 10)) + gap + 0.5), int(local_rule("kill_score_min", 1)), int(local_rule("kill_score_max", 20)))

## `assists`: the other attackers, most damage first; everybody is enrolled.
## Returns the gains {id: points}, the victim's as a negative number.
func award(killer: String, victim: String, assists: Array) -> Dictionary:
	var extra: bool = rank(victim) > 0 and rank(victim) <= int(local_rule("extra_rank_max", 10))
	var claims: Array = [[killer, kill_points(score(killer), score(victim)) + (int(rules.get("kill_extra_score", 10)) if extra else 0)]]
	var base: Array = rules.get("assist_scores", [])
	var more: Array = rules.get("assist_extra_scores", [])
	for i: int in range(mini(assists.size(), base.size())):
		claims.append([assists[i], int(base[i]) + (int(more[i]) if extra and i < more.size() else 0)])
	var before: int = score(victim)
	var left: int = before if local_rule("zero_score_victim_gives_nothing", false) == true else SCORE_MAX
	var gains: Dictionary = {}
	var total: int = 0
	# 처치, then 도움 in order, share what the victim has left.
	for claim: Array in claims:
		var gain: int = mini(int(claim[1]), left)
		if gain <= 0: continue
		left -= gain
		total += gain
		gains[claim[0]] = gain
		_set_score(claim[0], score(claim[0]) + gain)
	_set_score(victim, before - total)
	if before > 0 and total > 0: gains[victim] = -mini(before, total)
	return gains

func _set_score(id: String, value: int) -> void:
	var next: int = clampi(value, 0, SCORE_MAX)
	if next != score(id): _write(id, next)

func _write(id: String, value: int) -> void:
	_changes += 1
	_put(id, value, _changes)
	_dirty = true

func _put(id: String, value: int, change: int) -> void:
	var entry: Array = [value, change]
	entry.make_read_only()
	scores[id] = entry

# ---------------------------------------------------------------- order

func refresh_left(at: int) -> int:
	return refresh_seconds() - posmod(at, refresh_seconds())

## Sorts when a score changed and the refresh time came. True when published.
func refresh(at: int) -> bool:
	var slot: int = floori(float(at) / refresh_seconds())
	if slot == _slot: return false
	_slot = slot
	if not _dirty: return false
	_publish()
	return true

## Score, then who reached it first (TWILIGHT 근사: the original states this
## only for equal assists). The id only orders a damaged save.
func _publish() -> void:
	_dirty = false
	sorts += 1
	order = []
	for id: String in scores:
		if int(scores[id][0]) > 0: order.append([id, int(scores[id][0]), int(scores[id][1])])
	order.sort_custom(func(a: Array, b: Array) -> bool:
		if a[1] != b[1]: return a[1] > b[1]
		if a[2] != b[2]: return a[2] < b[2]
		return str(a[0]) < str(b[0]))
	order.resize(mini(order.size(), int(tables.get("count", 100))))
	ranks = {}
	for i: int in range(order.size()): ranks[order[i][0]] = i + 1

## The weekly boundary. Only the week right after a scored week holds ranks:
## after several weeks away they have expired. True when something changed.
func advance(at: int) -> bool:
	var current: int = week_of(at)
	if current == week: return false
	var changed: bool = not scores.is_empty() or not held.is_empty()
	var player_band: int = _player_band()
	if current > week:
		held = {}
		if week >= 0 and current == week + 1 and not scores.is_empty():
			_publish()
			held = ranks
		held_week = current
		scores = {}
		_changes = 0
		order = []
		ranks = {}
		_dirty = false
	elif held_week != current: held = {} # the clock went back
	week = current
	if _player_band() != player_band: _player_band_changed = true
	return changed

# ---------------------------------------------------------------- buff

## BuffClass of the player's band, 0 without one.
func _player_band() -> int:
	return int(band(held_rank(PLAYER)).get("buff_id", 0))

func take_player_band_change() -> bool:
	var changed: bool = _player_band_changed
	_player_band_changed = false
	return changed

func held_rank(id: String) -> int:
	return int(held.get(id, 0))

func band(rank_value: int) -> Dictionary:
	return SOURCE.band_of(rows(), rank_value) if rank_value > 0 else {}

## The one owner world, the AI users and the free recovery ask for a ranker's
## bonus: this 랭커 버프 and the bonuses of the 랭킹 window (exp_ranking.gd).
func buff_value(id: String, key: String) -> int:
	var other: int = exp_ranking.buff_value(id, key) if exp_ranking != null else 0
	if held.is_empty() or not held.has(id): return other
	return other + int(band(int(held[id])).get("values", {}).get(key, 0))

## The band's original lines; one without a receiver says so.
static func shown_lines(active: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for text: String in active.lines: out.append(text + (" (적용되지 않음)" if text in active.unapplied else ""))
	return out

## The player's 랭커 버프 as an active effect row ({} without one).
func player_effect(at: int) -> Dictionary:
	var active: Dictionary = band(held_rank(PLAYER)) if not held.is_empty() else {}
	if active.is_empty(): return {}
	var notes := PackedStringArray(["PVP 랭킹 %d위" % held_rank(PLAYER)])
	notes.append_array(shown_lines(active))
	return {"name":str(active.name), "remaining":float(week_end(at) - at), "desc":"\n".join(notes),
		"source_buff_class":active.row, "source_snapshot":"patch523"}

# ---------------------------------------------------------------- persistence

func export_state() -> Dictionary:
	if scores.is_empty() and held.is_empty() and deaths.is_empty(): return {}
	var now_scores: Array = [week, _changes, scores.size()]
	if _saved_scores_of != now_scores:
		_saved_scores_of = now_scores
		_saved_scores = scores.duplicate()
		_saved_scores.make_read_only()
	var now_held: Array = [week, held_week, held.size()]
	if _saved_held_of != now_held:
		_saved_held_of = now_held
		_saved_held = []
		_saved_held.resize(held.values().max() if not held.is_empty() else 0)
		_saved_held.fill("") # the place of a user who is gone stays empty
		for id: String in held: _saved_held[int(held[id]) - 1] = id
		_saved_held.make_read_only()
	return {"v":VERSION, "week":week, "scores":_saved_scores, "deaths":deaths.duplicate(), "held":{"week":held_week, "ids":_saved_held}}

static func _whole(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and float(value) == floorf(float(value)) and absf(float(value)) < 9.0e15

## Missing or damaged data starts empty.
func import_state(raw: Variant, roster: Dictionary) -> void:
	reset()
	if not _read(raw, roster): reset()

func _read(raw: Variant, roster: Dictionary) -> bool:
	if not raw is Dictionary or not _whole(raw.get("v")) or int(raw.v) != VERSION or not _whole(raw.get("week")): return false
	if not raw.get("scores") is Dictionary or not raw.get("deaths") is Dictionary or not raw.get("held") is Dictionary: return false
	week = int(raw.week)
	for key: Variant in raw.scores:
		var entry: Variant = raw.scores[key]
		if not entry is Array or entry.size() != 2 or not _whole(entry[0]) or not _whole(entry[1]) or int(entry[0]) < 0: return false
		if _known(str(key), roster): _put(str(key), mini(int(entry[0]), SCORE_MAX), int(entry[1]))
		_changes = maxi(_changes, int(entry[1]))
	for key: Variant in raw.deaths:
		if not _whole(raw.deaths[key]): return false
		if _known(str(key), roster): deaths[str(key)] = int(raw.deaths[key])
	if not _whole(raw.held.get("week")) or not raw.held.get("ids") is Array: return false
	held_week = int(raw.held.week)
	for i: int in range(raw.held.ids.size()):
		var id: String = str(raw.held.ids[i])
		if held.has(id): return false
		if _known(id, roster): held[id] = i + 1
	if held_week != week: held = {}
	_dirty = not scores.is_empty()
	return true

static func _known(id: String, roster: Dictionary) -> bool:
	return id == PLAYER or roster.has(id)
