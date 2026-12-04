extends RefCounted

## Throttles saves for state changes that are safe to lose a few seconds of.
##
## The first request opens a window of `interval` seconds; every request that
## arrives inside it rides along, so a burst of quickslot/shop/equip actions
## costs one snapshot instead of one per action. Later requests keep the
## first deadline, even under continuous activity. Result saves and lifecycle
## checkpoints may capture the dirty state before the deadline.

var interval: float = 10.0
var remaining: float = -1.0
var requests: int = 0
var fires: int = 0
var accepted_commit: bool = false
var _wall_clock: bool
var _deadline_usec: int = 0

func _init(seconds: float = 10.0, wall_clock: bool = false) -> void:
	interval = seconds
	_wall_clock = wall_clock

func request(commit_pending: bool = false) -> void:
	requests += 1
	accepted_commit = accepted_commit or commit_pending
	if remaining < 0.0:
		remaining = maxf(0.0, interval)
		if _wall_clock: _deadline_usec = Time.get_ticks_usec() + int(remaining * 1000000.0)

func pending() -> bool:
	return remaining >= 0.0

## Advance the window. Returns true exactly once, on the tick it elapses.
func tick(delta: float) -> bool:
	if remaining < 0.0:
		return false
	if _wall_clock:
		remaining = float(_deadline_usec - Time.get_ticks_usec()) / 1000000.0
	else:
		remaining -= delta
	if remaining > 0.0: return false
	remaining = -1.0
	accepted_commit = false
	fires += 1
	return true

## Drop any pending request. Called whenever a save has just been committed,
## because that save already contains every earlier change.
func cancel(snapshot_captured: bool = false) -> void:
	# Older owners cancel once their save call succeeds. A queued commit is
	# still dirty until a real snapshot captures it.
	if accepted_commit and not snapshot_captured: return
	accepted_commit = false
	remaining = -1.0
