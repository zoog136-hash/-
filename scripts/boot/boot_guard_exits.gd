extends RefCounted
## Second look at a recovery of boot_guard.gd. The guard moves the device caches
## aside after two starts that never finished loading. A start that the system
## or the user ended (out of memory, app swiped away or stopped) says nothing
## about the caches, and a start without them needs more memory than any other.
## Where Android names the reason, the caches are put back once; if the starts
## still do not finish, the guard's next recovery stands: a damaged cache can
## also eat the memory.
##
## A file of its own: the guard runs before an update pack is mounted, so an
## updated phone keeps the APK's guard (tests/scripts_before_update_test.gd).
## actor_pack.gd calls review() right after the mount, before any cache is read.
const GUARD = preload("res://scripts/boot/boot_guard.gd")
## ApplicationExitInfo reasons: low memory, user requested, user stopped,
## package updated; and "signaled" with SIGKILL, which is how a system that
## does not report low memory names the same end.
const ENDED_FROM_OUTSIDE: Array[int] = [3, 10, 11, 16]
const SIGNALED: int = 2
const SIGKILL: int = 9

## `exits` stands in for Android's list (newest first) in the test.
static func review(exits: Callable = Callable()) -> void:
	var started: Dictionary = GUARD.started
	if started.get("recovered") != true: return
	# Asked only after unfinished starts: an ordinary start reads nothing more.
	var count: int = int(started.get("unfinished_before", 0))
	var rows: Array = exits.call(count) if exits.is_valid() else load("res://scripts/boot/previous_exit.gd").android_exit_reasons(count)
	var killed: int = 0
	for row: Dictionary in rows.slice(0, count):
		var reason: int = int(row.get("reason", 0))
		if reason in ENDED_FROM_OUTSIDE or reason == SIGNALED and int(row.get("status", 0)) == SIGKILL: killed += 1
	started["killed"] = killed
	if count - killed >= GUARD.FAILED_STARTS or int(started.get("recoveries", 0)) != 1: return
	var kept: int = 0
	for cache: String in str(started.get("moved", "")).split(",", false):
		if not DirAccess.dir_exists_absolute(cache) and DirAccess.rename_absolute(cache + GUARD.SUFFIX, cache) == OK: kept += 1
	started["put_back"] = kept

## For the performance report: numbers only.
static func summary() -> Dictionary:
	return clean(GUARD.started)

static func clean(value: Variant) -> Dictionary:
	var result: Dictionary = {}
	if not value is Dictionary: return result
	for name: String in ["unfinished_before", "recoveries", "killed", "put_back"]:
		if value.get(name) is int or value.get(name) is float: result[name] = int(value[name])
	if value.get("recovered") is bool: result["recovered"] = value.recovered
	return result
