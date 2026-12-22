extends RefCounted
## Whole-session totals of every slow frame, so a report ranks what repeats and
## not only the last examples. Reads the open frame of frame_hitch_log.gd just
## before the probe closes it. Kept apart from that file because its source is
## hashed into the startup bake keys (a change there rebuilds them on the phone).
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
## Over 16.667, 33, 50 and 100 ms; a frame is in exactly one band. The first
## band is most frames of a session and keeps the wall phases only.
const BANDS_USEC: Array[int] = [16667, 33000, 50000, HITCH.THRESHOLD_USEC]
const BAND_ROWS: int = 10
## Consecutive wall phases of one frame, probe to probe: process callbacks,
## then deferred calls and _draw up to the draw, the draw itself, buffer swap
## and pacing up to the first input event, input handlers, physics steps, and
## what is left. "rest" holds the whole frame when its markers are unusable.
const PHASES: Array[String] = ["process","deferred","render","swap","input","physics","rest"]
static var _bands: Array = []
static var _first_input_usec: int = 0

## The longest frames that spent at least half their time between the draw and
## the next callback (523.1884: 1.3-2.7 s stalls there, nearly unnamed). Each
## names the input event whose handlers ran longest and the screen it hit.
const STALL_USEC: int = 100000
const STALL_KEEP: int = 8
static var _stalls: Array = []
static var _events: int = 0
static var _event_kind: String = ""
static var _event_screen: String = ""
static var _event_usec: int = 0
static var _longest: Array = ["", "", 0]

## Heartbeat windows by major page faults (pages read back from storage or
## swap) of this process: shows whether slow frames come with memory pressure.
## A window is counted in the row of its fault count.
const FAULT_STEPS: Array[int] = [0, 10, 100, 1000]
static var _fault_rows: Array = []
static var _last_faults: int = -1
static var _window_counts: PackedInt64Array = PackedInt64Array([0, 0, 0])
static var _previous_window: PackedInt64Array = PackedInt64Array()

## Called by the probe right before FRAME_HITCH.frame().
static func close_frame() -> void:
	_close(Time.get_ticks_usec())

static func _close(at: int) -> void:
	if HITCH.enabled and HITCH._last_frame > 0:
		var total: int = at - HITCH._last_frame
		if total > BANDS_USEC[0]: _add_band(total, at)
		_window_counts[0] += 1
		if total > 33000: _window_counts[1] += 1
		if total > STALL_USEC:
			_window_counts[2] += 1
			_add_stall(total, at)
	_first_input_usec = 0
	_events = 0
	_event_usec = 0
	_longest = ["", "", 0]

## First input event after the draw of the open frame. Its handlers run before
## the next scene callback; the time before it is swap, pacing or OS delay.
static func input_event(kind: String = "other", screen: String = "") -> void:
	_mark_input(Time.get_ticks_usec(), kind, screen)

static func _mark_input(at: int, kind: String = "other", screen: String = "") -> void:
	if not HITCH.enabled or HITCH._post_draw_count != 1 or HITCH._dispatch_usec != 0: return
	if _first_input_usec == 0: _first_input_usec = at
	_end_event(at)
	_events += 1
	_event_kind = kind
	_event_screen = screen
	_event_usec = at

## An event's handlers run until the next event or the next scene callback.
static func _end_event(at: int) -> void:
	if _event_usec == 0: return
	if at - _event_usec > int(_longest[2]): _longest = [_event_kind, _event_screen, at - _event_usec]
	_event_usec = 0

static func _add_stall(total: int, at: int) -> void:
	var phases: PackedInt64Array = _phases(total, at)
	if (phases[3] + phases[4]) * 2 < total: return
	_end_event(HITCH._dispatch_usec)
	var index: int = _stalls.size()
	while index > 0 and int(_stalls[index - 1].usec) < total: index -= 1
	if index >= STALL_KEEP: return
	_stalls.insert(index, {"at_s":Time.get_ticks_msec() / 1000, "usec":total, "swap_usec":phases[3], "input_usec":phases[4],
		"events":_events, "event":_longest[0], "screen":_longest[1], "event_usec":_longest[2]})
	if _stalls.size() > STALL_KEEP: _stalls.resize(STALL_KEEP)

## Heartbeat: `faults` is the process total (-1 unknown). `delayed` when the
## number was read at the previous heartbeat (Android reads it in a child
## process), so it belongs to the window before this one.
static func close_window(faults: int, delayed: bool) -> void:
	var counts: PackedInt64Array = _previous_window if delayed else _window_counts
	_previous_window = _window_counts
	_window_counts = PackedInt64Array([0, 0, 0])
	if faults < 0: return
	var added: int = faults - _last_faults
	var known: bool = _last_faults >= 0 and added >= 0
	_last_faults = faults
	if not known or counts.is_empty(): return
	if _fault_rows.is_empty():
		for step: int in FAULT_STEPS: _fault_rows.append([step, 0, 0, 0, 0, 0])
	var index: int = FAULT_STEPS.size() - 1
	while index > 0 and added < FAULT_STEPS[index]: index -= 1
	var row: Array = _fault_rows[index]
	row[1] += 1
	row[2] += added
	for position: int in 3: row[3 + position] += counts[position]

## {"stalls":[...], "faults":[[at least, windows, faults, frames, over 33 ms, over 100 ms]...]}
static func cause_summary() -> Dictionary:
	return {"stalls":_stalls.duplicate(true), "faults":_fault_rows.duplicate(true)}

## Wall time of each PHASES entry. The entries always add up to `total`.
static func _phases(total: int, at: int) -> PackedInt64Array:
	var result := PackedInt64Array()
	result.resize(PHASES.size())
	var ordered: bool = HITCH._draw_delivery == "main_thread" and HITCH._pre_draw_count == 1 and HITCH._post_draw_count == 1 \
		and HITCH._process_tail_count == 1 and HITCH._last_frame <= HITCH._process_tail_usec and HITCH._process_tail_usec <= HITCH._pre_draw_usec \
		and HITCH._pre_draw_usec <= HITCH._post_draw_usec and HITCH._post_draw_usec <= HITCH._dispatch_usec and HITCH._dispatch_usec <= at
	if ordered:
		result[0] = HITCH._process_tail_usec - HITCH._last_frame
		result[1] = HITCH._pre_draw_usec - HITCH._process_tail_usec
		result[2] = HITCH._post_draw_usec - HITCH._pre_draw_usec
		var input_at: int = _first_input_usec if _first_input_usec >= HITCH._post_draw_usec and _first_input_usec <= HITCH._dispatch_usec else HITCH._dispatch_usec
		result[3] = input_at - HITCH._post_draw_usec
		result[4] = HITCH._dispatch_usec - input_at
		result[5] = mini(HITCH._physics_usec, at - HITCH._dispatch_usec)
	var known: int = 0
	for value: int in result: known += value
	result[6] = total - known
	return result

static func _add_band(total: int, at: int) -> void:
	if _bands.is_empty():
		for floor_usec: int in BANDS_USEC:
			var empty := PackedInt64Array()
			empty.resize(PHASES.size())
			_bands.append({"over_usec":floor_usec, "frames":0, "usec":0, "unattributed_usec":0, "phases":empty, "sections":{}, "details":{}})
	var index: int = BANDS_USEC.size() - 1
	while total <= BANDS_USEC[index] and index > 0: index -= 1
	var band: Dictionary = _bands[index]
	band.frames += 1
	band.usec += total
	var phases: PackedInt64Array = _phases(total, at)
	for position: int in phases.size(): phases[position] += band.phases[position]
	band.phases = phases
	if index == 0: return
	var known: int = 0
	var lead: String = ""
	var lead_usec: int = 0
	for key: String in HITCH._sections:
		var usec: int = int(HITCH._sections[key])
		known += usec
		_band_row(band.sections, key, usec)
		if usec > lead_usec: lead = key; lead_usec = usec
	if not lead.is_empty(): band.sections[lead][2] += 1
	band.unattributed_usec += maxi(0, total - known)
	lead = ""
	lead_usec = 0
	for key: String in HITCH._details:
		var usec: int = int(HITCH._details[key][0])
		_band_row(band.details, key, usec)
		if usec > lead_usec: lead = key; lead_usec = usec
	if not lead.is_empty(): band.details[lead][2] += 1

## name -> [total usec, longest frame usec, frames it was the largest entry of].
static func _band_row(rows: Dictionary, key: String, usec: int) -> void:
	if not rows.has(key): rows[key] = [0, 0, 0]
	var row: Array = rows[key]
	row[0] += usec
	if usec > int(row[1]): row[1] = usec

## The session bands with their BAND_ROWS largest sections and details.
static func band_summary() -> Array:
	var result: Array = []
	for band: Dictionary in _bands:
		var row: Dictionary = {"over_usec":band.over_usec, "frames":band.frames, "usec":band.usec, "phases":Array(band.phases)}
		if band.over_usec != BANDS_USEC[0]:
			row["unattributed_usec"] = band.unattributed_usec
			for kind: String in ["sections", "details"]:
				var top: Array = []
				for key: String in HITCH._top_keys(band[kind], BAND_ROWS, true): top.append([key] + band[kind][key])
				row[kind] = top
		result.append(row)
	return result

static func reset_for_test() -> void:
	_bands.clear()
	_first_input_usec = 0
	_stalls.clear()
	_events = 0
	_event_usec = 0
	_longest = ["", "", 0]
	_fault_rows.clear()
	_last_faults = -1
	_window_counts = PackedInt64Array([0, 0, 0])
	_previous_window = PackedInt64Array()
