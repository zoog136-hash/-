extends RefCounted
## FRAME_HITCH.detail() without its crash-trail line, for what runs on every
## input event: a drag would use up the lines a frame has in the trail, which
## then no longer shows the last step before a crash. (A file of its own:
## frame_hitch_log.gd is read before an update is mounted.)
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")

static func detail(operation: String, started_usec: int) -> void:
	if not HITCH.enabled or OS.get_thread_caller_id() != HITCH._main_thread: return
	var elapsed: int = maxi(0, HITCH.now() - started_usec)
	var row: Array = HITCH._details.get_or_add(operation, [0, 0, 0])
	row[0] += elapsed
	row[1] += 1
	if elapsed > int(row[2]):
		row[2] = elapsed
		if elapsed >= HITCH.DETAIL_SPAN_USEC: HITCH._detail_peak_start[operation] = started_usec
