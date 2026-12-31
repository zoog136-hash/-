extends RefCounted
## What a slow frame gave the GPU, and the slow frames of each boss fight. The
## engine has no GPU clock on the phone (gl_compatibility), so a frame is told
## apart by its wall phases (frame_hitch_bands.gd PHASES), the texture memory it
## added and its draw calls:
## - "render" long, much new texture: pictures drawn for the first time;
## - "render" long, no new texture, usual draw calls: a shader's first use or the
##   driver;
## - "swap" long: the GPU is behind (too much drawn) or the system paced it;
## - "process" long: script; its details name it ("cooked.page_upload" is the
##   upload itself).
## Kept apart from frame_hitch_log.gd, whose source is hashed into the startup
## bake keys. An ordinary frame costs one engine counter and a few lookups.
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const BANDS = preload("res://scripts/boot/frame_hitch_bands.gd")
const SLOW_USEC: int = 33000
## A frame that added at least this much texture memory counts as an upload.
const UPLOAD_BYTES: int = 262144
## The longest frames, by the frame number of frame_hitch_log's worst list.
const LONGEST: int = 12
static var _longest: Array = []
## By band of BANDS over 33 ms: [frames that uploaded, their usec, their render
## usec, KB added, draw calls of all frames of the band].
static var _uploads: Array = []
static var _texture_bytes: int = -1
## Work that mostly runs in frames that are not slow, so no slow frame names it:
## its detail -> the counter beside it. Totals of the whole session:
## [frames it ran in, counted, usec, its longest frame's usec].
const WATCHED: Dictionary = {"population.far_release":"population.far_released"}
static var _watched: Dictionary = {}
## The longest-running names of the totals that go into the report.
const TOTALS: int = 24
const TOTAL_NAMES: int = 96
const REFUSED := "hud.material_refused."

## One run of a named work since `started_usec`, slow frame or not: which call
## published the whole HUD ("hud.full.<caller>") and why a light publish was not
## enough. Totals of the session; a slow frame's own rows keep their few places.
static func ran(name: String, started_usec: int) -> void:
	if not HITCH.enabled or OS.get_thread_caller_id() != HITCH._main_thread: return
	if _watched.has(name) or _watched.size() < TOTAL_NAMES: _add_watched(name, maxi(0, Time.get_ticks_usec() - started_usec), 1)

## A fight: the frames with a living boss within the boss bar's range.
## A gap longer than this starts another one.
const FIGHT_GAP_USEC: int = 20000000
const FIRST_USEC: int = 10000000
const FIGHTS: int = 4
const FIRST_ROWS: int = 4
const LATER_ROWS: int = 3
const DETAILS: int = 4
static var _fights: Array = []
static var _near_usec: int = 0
## Where the time of a whole fight went, slow frames or not: its wall phases,
## what it drew (draw calls, drawn objects, nodes: sums over its frames) and its
## script sections. The finer details are read in one frame of SAMPLE_EVERY.
const SAMPLE_EVERY: int = 4
const SHARE_SECTIONS: int = 8
const SHARE_DETAILS: int = 12
const SHARE_NUMBERS: Array[String] = ["draw_calls", "drawn", "nodes", "sampled"]

## The slowest runs of an automatic step, each with everything that ran in its
## frame and the casts, publishes and saves it made ("cast.<SpellClass ID>").
const WORK: Array[String] = ["world.auto_slots", "auto.attack"]
const WORK_USEC: int = 40000
const WORK_ROWS: int = 3
const WORK_DETAILS: int = 10
const WORK_COUNTS: int = 8
const WORK_COUNTED: Array[String] = ["cast.", "repeat.", "save.", "hud."]
static var _work: Dictionary = {}

## Called by the probe before BANDS.close_frame(), which clears the input mark
## the phases need. `world` names the boss, once per fight.
static func close_frame(world: Node = null) -> void:
	_close(Time.get_ticks_usec(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED), world)

static func _close(at: int, texture_bytes: int, world: Node = null, draw_calls: int = -1) -> void:
	var added: int = texture_bytes - _texture_bytes if _texture_bytes >= 0 else 0
	_texture_bytes = texture_bytes
	if not HITCH.enabled or HITCH._last_frame <= 0: return
	var total: int = at - HITCH._last_frame
	for key: String in WATCHED:
		if HITCH._details.has(key): _add_watched(key, int(HITCH._details[key][0]), int(HITCH._counters.get(WATCHED[key], 0)))
	for key: String in WORK:
		if HITCH._details.has(key) and int(HITCH._details[key][0]) >= WORK_USEC: _work_row(key, at, total)
	var near: bool = HITCH._counters.has("boss.near")
	if not near and total <= SLOW_USEC: return
	if draw_calls < 0: draw_calls = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var phases: PackedInt64Array = BANDS._phases(total, at)
	if near: _fight_frame(at, total, added, world, draw_calls, phases)
	if total <= SLOW_USEC: return
	_add_upload(total, added, draw_calls, phases)
	if total >= HITCH.THRESHOLD_USEC: _keep(_longest, [HITCH._frames + 1, total, added / 1024, draw_calls], 1, LONGEST)
	if near: _fight_row(at, total, added, draw_calls, phases)

static func _add_watched(key: String, usec: int, counted: int) -> void:
	var row: Array = _watched.get_or_add(key, [0, 0, 0, 0])
	row[0] += 1
	row[1] += counted
	row[2] += usec
	row[3] = maxi(row[3], usec)

static func _work_row(key: String, at: int, total: int) -> void:
	var rows: Array = _work.get_or_add(key, [])
	var usec: int = int(HITCH._details[key][0])
	if rows.size() >= WORK_ROWS and int(rows[-1].usec) >= usec: return
	var details: Array = []
	for name: String in HITCH._top_keys(HITCH._details, WORK_DETAILS + 1, true):
		if name != key and details.size() < WORK_DETAILS: details.append([name, int(HITCH._details[name][0]), int(HITCH._details[name][1])])
	var counts: Array = []
	for name: String in HITCH._counters:
		if counts.size() < WORK_COUNTS and WORK_COUNTED.any(func(prefix: String) -> bool: return name.begins_with(prefix)): counts.append([name, int(HITCH._counters[name])])
	_keep(rows, {"usec":usec, "frame_usec":total, "at_s":at / 1000000, "details":details, "counts":counts}, "usec", WORK_ROWS)

static func _add_upload(total: int, added: int, draw_calls: int, phases: PackedInt64Array) -> void:
	if _uploads.is_empty():
		for index: int in range(1, BANDS.BANDS_USEC.size()): _uploads.append([0, 0, 0, 0, 0])
	var index: int = BANDS.BANDS_USEC.size() - 1
	while index > 1 and total <= BANDS.BANDS_USEC[index]: index -= 1
	var row: Array = _uploads[index - 1]
	row[4] += draw_calls
	if added < UPLOAD_BYTES: return
	row[0] += 1
	row[1] += total
	row[2] += phases[2]
	row[3] += added / 1024

## Keeps the `limit` rows with the largest value at `field`, largest first.
static func _keep(rows: Array, row: Variant, field: Variant, limit: int) -> void:
	var index: int = rows.size()
	while index > 0 and int(rows[index - 1][field]) < int(row[field]): index -= 1
	if index >= limit: return
	rows.insert(index, row)
	if rows.size() > limit: rows.resize(limit)

static func _fight_frame(at: int, total: int, added: int, world: Node, draw_calls: int, phases: PackedInt64Array) -> void:
	if _fights.is_empty() or at - _near_usec > FIGHT_GAP_USEC:
		_fights.append({"npc":nearest_boss(world), "at_s":at / 1000000, "start":at - total, "frames":0, "usec":0, "over_33ms":0, "over_100ms":0, "tex_kb":0, "first":[], "later":[],
			"phases":[0, 0, 0, 0, 0, 0, 0], "draw_calls":0, "drawn":0, "nodes":0, "sampled":0, "sections":{}, "details":{}})
		if _fights.size() > FIGHTS: _fights.remove_at(_calmest())
	_near_usec = at
	var fight: Dictionary = _fights[-1]
	fight.frames += 1
	fight.usec += total
	if added > 0: fight.tex_kb += added / 1024
	if total > SLOW_USEC: fight.over_33ms += 1
	if total > HITCH.THRESHOLD_USEC: fight.over_100ms += 1
	for index: int in phases.size(): fight.phases[index] += phases[index]
	fight.draw_calls += draw_calls
	fight.drawn += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	fight.nodes += int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var sections: Dictionary = fight.sections
	for key: String in HITCH._sections: sections[key] = int(sections.get(key, 0)) + int(HITCH._sections[key])
	if int(fight.frames) % SAMPLE_EVERY != 0: return
	fight.sampled += 1
	var details: Dictionary = fight.details
	for key: String in HITCH._details: details[key] = int(details.get(key, 0)) + int(HITCH._details[key][0])

## The earlier fight whose longest frame is the shortest.
static func _calmest() -> int:
	var found: int = 0
	var least: int = -1
	for index: int in _fights.size() - 1:
		var longest: int = 0
		for rows: Array in [_fights[index].first, _fights[index].later]:
			if not rows.is_empty(): longest = maxi(longest, int(rows[0].usec))
		if least < 0 or longest < least: least = longest; found = index
	return found

static func _fight_row(at: int, total: int, added: int, draw_calls: int, phases: PackedInt64Array) -> void:
	var fight: Dictionary = _fights[-1]
	var after: int = at - total - int(fight.start)
	var first: bool = after < FIRST_USEC
	var rows: Array = fight.first if first else fight.later
	var limit: int = FIRST_ROWS if first else LATER_ROWS
	if rows.size() >= limit and int(rows[-1].usec) >= total: return
	var details: Array = []
	for key: String in HITCH._top_keys(HITCH._details, DETAILS, true): details.append([key, int(HITCH._details[key][0])])
	_keep(rows, {"usec":total, "after_ms":after / 1000, "tex_kb":added / 1024, "draw_calls":draw_calls, "phases":Array(phases), "details":details}, "usec", limit)

## {"longest":[[frame, usec, texture KB, draw calls]...], "uploads":[...by band],
## "fights":[...], "totals":[[name, frames, counted, usec, longest usec]...],
## "work":[...the slowest runs of WORK]};
## {} before the first slow frame, boss or watched work.
static func summary() -> Dictionary:
	if _uploads.is_empty() and _fights.is_empty() and _watched.is_empty() and _work.is_empty(): return {}
	var fights: Array = _fights.duplicate(true)
	for fight: Dictionary in fights:
		fight.sections = HITCH._top_keys(fight.sections, SHARE_SECTIONS, false).map(func(key: String) -> Array: return [key, fight.sections[key]])
		fight.details = HITCH._top_keys(fight.details, SHARE_DETAILS, false).map(func(key: String) -> Array: return [key, fight.details[key]])
	var work: Array = []
	for key: String in _work:
		for row: Dictionary in _work[key]: work.append({"name":key}.merged(row.duplicate(true)))
	return {"work":work, "totals":_totals(), "longest":_longest.duplicate(true), "uploads":_uploads.duplicate(true), "fights":fights}

static func _totals() -> Array:
	var rows: Array = _watched.keys().map(func(key: String) -> Array: return [key] + _watched[key])
	# The refusals take no time of their own and come first.
	var rank: Callable = func(row: Array) -> int: return int(row[3]) + (1 << 50 if str(row[0]).begins_with(REFUSED) else 0)
	rows.sort_custom(func(a: Array, b: Array) -> bool: return rank.call(a) > rank.call(b))
	return rows.slice(0, TOTALS)

## For the report: numbers, and operation names that pass `label`.
static func clean(value: Variant, label: Callable, number: Callable) -> Dictionary:
	if not value is Dictionary: return {}
	var result: Dictionary = {"longest":_number_rows(value.get("longest"), LONGEST, 4, number),
		"uploads":_number_rows(value.get("uploads"), BANDS.BANDS_USEC.size() - 1, 5, number), "fights":[], "totals":[], "work":[]}
	if value.get("totals") is Array:
		for row: Variant in (value.totals as Array).slice(0, TOTALS):
			if row is Array and row.size() == 5 and not str(label.call(row[0])).is_empty(): result.totals.append([row[0]] + (row as Array).slice(1).map(number))
	if value.get("work") is Array:
		for raw: Variant in (value.work as Array).slice(0, WORK.size() * WORK_ROWS):
			if not raw is Dictionary or not WORK.has(raw.get("name")): continue
			var row: Dictionary = {"name":raw.name}
			for key: String in ["usec", "frame_usec", "at_s"]: row[key] = number.call(raw.get(key))
			row["details"] = _named_rows(raw.get("details"), WORK_DETAILS, 3, label, number)
			row["counts"] = _named_rows(raw.get("counts"), WORK_COUNTS, 2, label, number)
			result.work.append(row)
	if value.get("fights") is Array:
		for raw: Variant in (value.fights as Array).slice(0, FIGHTS):
			if not raw is Dictionary: continue
			var fight: Dictionary = {}
			for key: String in ["npc", "at_s", "frames", "usec", "over_33ms", "over_100ms", "tex_kb"]: fight[key] = number.call(raw.get(key))
			for key: String in SHARE_NUMBERS: fight[key] = number.call(raw.get(key))
			fight["phases"] = _named_phases(raw.get("phases"), number)
			fight["sections"] = _named_rows(raw.get("sections"), SHARE_SECTIONS, 2, label, number)
			fight["details"] = _named_rows(raw.get("details"), SHARE_DETAILS, 2, label, number)
			for part: Array in [["first", FIRST_ROWS], ["later", LATER_ROWS]]:
				fight[part[0]] = []
				if not raw.get(part[0]) is Array: continue
				for source: Variant in (raw[part[0]] as Array).slice(0, part[1]):
					if not source is Dictionary: continue
					var row: Dictionary = {}
					for key: String in ["usec", "after_ms", "tex_kb", "draw_calls"]: row[key] = number.call(source.get(key))
					row["phases"] = _named_phases(source.get("phases"), number)
					row["details"] = _named_rows(source.get("details"), DETAILS, 2, label, number)
					fight[part[0]].append(row)
			result.fights.append(fight)
	return result if not result.longest.is_empty() or not result.uploads.is_empty() or not result.fights.is_empty() or not result.totals.is_empty() or not result.work.is_empty() else {}

## A recovered file holds the phase names already.
static func _named_phases(value: Variant, number: Callable) -> Dictionary:
	var result: Dictionary = {}
	for index: int in BANDS.PHASES.size():
		var name: String = BANDS.PHASES[index]
		if value is Array and value.size() == BANDS.PHASES.size(): result[name] = number.call(value[index])
		elif value is Dictionary: result[name] = number.call(value.get(name))
	return result

static func _named_rows(value: Variant, limit: int, width: int, label: Callable, number: Callable) -> Array:
	var result: Array = []
	if value is Array:
		for row: Variant in (value as Array).slice(0, limit):
			if row is Array and row.size() == width and not str(label.call(row[0])).is_empty(): result.append([row[0]] + (row as Array).slice(1).map(number))
	return result

## For a report that would be too large: the parts beyond the slow frames go
## first. False when there was nothing left of them to drop.
static func shorten(draws: Dictionary) -> bool:
	var dropped: bool = draws.erase("work")
	for fight: Variant in draws.get("fights", []):
		if fight is Dictionary:
			for key: String in ["sections", "details"]: dropped = fight.erase(key) or dropped
	return dropped

static func _number_rows(value: Variant, limit: int, width: int, number: Callable) -> Array:
	var result: Array = []
	if value is Array:
		for row: Variant in (value as Array).slice(0, limit):
			if row is Array and row.size() == width: result.append((row as Array).map(number))
	return result

## The NPC of the boss nearest to the player (0 without one).
static func nearest_boss(world: Node) -> int:
	var found: int = 0
	var least: float = INF
	var monsters: Variant = world.get("monsters_root") if world != null else null
	var player: Variant = world.get("player") if world != null else null
	if not monsters is Node or not player is Node2D: return 0
	for monster: Node in (monsters as Node).get_children():
		if not monster is Node2D or monster.get("dead") == true or not (monster.get("is_boss") == true or monster.get("field_boss_presentation") == true): continue
		var distance: float = (monster as Node2D).global_position.distance_squared_to((player as Node2D).global_position)
		if distance < least: least = distance; found = int(monster.get("source_m_npc_id"))
	return found

static func reset_for_test() -> void:
	_longest.clear()
	_uploads.clear()
	_fights.clear()
	_watched.clear()
	_work.clear()
	_texture_bytes = -1
	_near_usec = 0
