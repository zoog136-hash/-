extends RefCounted
## AI users who exist for the PVP 랭킹 only (ai_user_rules.json "off_field"):
## with the roster they make up its population of 100. They are kept apart from
## ai_user_state.state.roster, so the field, clans, sieges and raids see the
## same AI users as before. Once per step the AI users who are not on the field
## fight each other, one fight per frame (TWILIGHT 근사).
const VERSION := 1
const NAME_MAX := 12
## id ("r1"...) -> {"name","class_id","level","clan","kills","deaths"}.
var users: Dictionary = {}
var step_at: int = 0
var steps: int = 0
var _fights_left: int = 0
var _pool: Array = []
var _rng := RandomNumberGenerator.new()
## The saved form of the last save, read-only: a save shares it instead of
## copying it, and makes again only the users who changed since.
var _saved: Dictionary = {}

func reset() -> void:
	users.clear()
	_saved = {}
	step_at = 0
	_fights_left = 0
	_pool.clear()

static func _setting(state: Object, key: String, fallback: int) -> int:
	return int(state.rule("ranking", "off_field", {}).get(key, fallback))

static func size(state: Object) -> int:
	return maxi(0, _setting(state, "population", 100) - int(state.rule("population", "roster_size", 24)))

## Fills the missing users; the present ones stay as they are.
func ensure(state: Object) -> void:
	var wanted: int = size(state)
	if users.size() >= wanted: return
	var taken: Dictionary = {}
	for group: Dictionary in [state.state.roster, users]:
		for entry: Dictionary in group.values(): taken[str(entry.get("name", ""))] = true
	var names: Array = state.rule("ranking", "off_field", {}).get("names", []).filter(func(text: String) -> bool: return not taken.has(text))
	var classes: Array = state.rules().classes
	var clans: Array = state.rules().clans
	for i: int in range(1, wanted + 1):
		var id: String = "r%d" % i
		if users.has(id): continue
		var pick: String = names.pop_at(_rng.randi_range(0, names.size() - 1)) if not names.is_empty() else state._unique_name(_rng)
		users[id] = {"name":pick, "class_id":str(classes[_rng.randi_range(0, classes.size() - 1)].id),
			"level":_level(state),
			"clan":str(clans[_rng.randi_range(0, clans.size() - 1)].id) if _rng.randf() < 0.8 else "", "kills":0, "deaths":0}

func _level(state: Object) -> int:
	var spread: int = int(state.rule("population", "level_spread", 6))
	return clampi(state.player_level + _rng.randi_range(-spread, spread), 1, 99)

## These users carry no experience: a fixed share of the next level per user,
## the same in every save, orders equal levels in the 랭킹 (TWILIGHT 추정).
func exp_share(id: String) -> float:
	return float(("%s|%s" % [id, users[id].name]).hash() % 1000) / 1000.0

## Called every frame. `on_field`: ids that are on the field now.
func tick(state: Object, on_field: Dictionary) -> void:
	if _fights_left > 0:
		_fights_left -= 1
		_fight(state, on_field)
		return
	var at: int = state.now()
	if step_at > at: step_at = at # the clock went back: wait again
	if at - step_at < _setting(state, "step_seconds", 300) or not state.ranking.available(): return
	step_at = at
	steps += 1
	_begin(state)

## Users of the ranking follow the player's level by one level per step, so
## they stay within the population's level spread.
func _begin(state: Object) -> void:
	var low: int = state.player_level - int(state.rule("population", "level_spread", 6))
	var least: int = int(state.ranking.rules.get("victim_min_level", 45))
	_pool.clear()
	for id: String in users:
		if int(users[id].level) < low: users[id].level = int(users[id].level) + 1
		if int(users[id].level) >= least: _pool.append(id)
	for id: String in state.state.roster:
		if int(state.state.roster[id].level) >= least: _pool.append(id)
	_fights_left = _setting(state, "step_fights", 10) if _pool.size() > 1 else 0

func _fight(state: Object, on_field: Dictionary) -> void:
	for _attempt: int in range(8):
		var killer: String = _pool[_rng.randi_range(0, _pool.size() - 1)]
		var victim: String = _pool[_rng.randi_range(0, _pool.size() - 1)]
		if killer == victim or on_field.has(killer) or on_field.has(victim): continue
		if state.off_field_kill(killer, victim): return

# ---------------------------------------------------------------- persistence

func export_state() -> Dictionary:
	if users.is_empty(): return {}
	var list: Dictionary = _saved if _saved.size() == users.size() else {}
	for id: String in users:
		var entry: Dictionary = users[id]
		var form: Array = _saved.get(id, [])
		if not form.is_empty() and form[2] == entry.level and form[4] == entry.kills and form[5] == entry.deaths and form[0] == entry.name and form[1] == entry.class_id and form[3] == entry.clan: continue
		if list.is_read_only(): list = _saved.duplicate()
		form = [entry.name, entry.class_id, entry.level, entry.clan, entry.kills, entry.deaths]
		form.make_read_only()
		list[id] = form
	if not list.is_read_only():
		list.make_read_only()
		_saved = list
	return {"v":VERSION, "at":step_at, "list":_saved}

## A save without them (24 AI users) gets them here; a damaged entry is made
## again under its id, so the ranking keeps its places. One far below the
## player (twice the spread: more than the steps catch up soon) joins the range.
func import_state(raw: Variant, state: Object) -> void:
	reset()
	if raw is Dictionary and _whole(raw.get("v")) and int(raw.v) == VERSION and raw.get("list") is Dictionary:
		if _whole(raw.get("at")): step_at = maxi(0, int(raw.at))
		var taken: Dictionary = {}
		for entry: Dictionary in state.state.roster.values(): taken[str(entry.get("name", ""))] = true
		var least: int = state.player_level - 2 * int(state.rule("population", "level_spread", 6))
		for i: int in range(1, size(state) + 1):
			var entry: Dictionary = _read(raw.list.get("r%d" % i), state)
			if entry.is_empty() or taken.has(entry.name): continue
			taken[entry.name] = true
			if int(entry.level) < least: entry.level = _level(state)
			users["r%d" % i] = entry
	if not state.state.roster.is_empty(): ensure(state)

static func _whole(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and absf(float(value)) < 9.0e15

static func _read(raw: Variant, state: Object) -> Dictionary:
	if not raw is Array or raw.size() != 6 or not raw[0] is String or not raw[1] is String or not raw[3] is String: return {}
	if str(raw[0]).strip_edges().is_empty() or str(raw[0]).length() > NAME_MAX or str(state.class_record(raw[1]).id) != raw[1]: return {}
	for i: int in [2, 4, 5]:
		if not _whole(raw[i]): return {}
	return {"name":raw[0], "class_id":raw[1], "level":clampi(int(raw[2]), 1, 99), "clan":raw[3] if not state.clan_record(raw[3]).is_empty() else "",
		"kills":maxi(0, int(raw[4])), "deaths":maxi(0, int(raw[5]))}
