extends SceneTree
## Town NPC idle bodies skip an advance whose shown frame cannot change yet
## (523.1250 phone: town_npc_bodies 6-12 ms per frame in town). The skipped
## time stays banked, so the animation clock is unchanged, and a body is never
## shown a frame staler than the previous always-advance round robin shows.
## Previews without exact frame timing (stubs, children, overlays, one-shot
## tracks) keep the previous behaviour.
##   godot --headless --path <repo> --script res://tests/town_npc_idle_due_test.gd
const BODIES = preload("res://scripts/npc/source523_town_npc_bodies.gd")
var checks: int = 0
var failures: Array[String] = []

## Same frame choice as original_source_preview._advance_selected_source().
class TimedPreview extends Node:
	var _cooked: Variant = null
	var _playback_tracks: Dictionary = {}
	var _clock: float = 0.0
	var _reference_source_children: Dictionary = {}
	var _reference_overlay_parents: Dictionary = {}
	var _record: Dictionary = {"independent_source_layers": {}}
	var calls: int = 0
	var shown: int = -1
	var changes: int = 0
	func _init(durations: Array, use_presentation: bool) -> void:
		var frames: Array = []
		for d: float in durations:
			frames.append({"presentation_duration": d} if use_presentation else {"duration": d})
		var directions: Array = []
		for i: int in 8: directions.append(frames)
		_playback_tracks = {"idle": {"loop": true, "directions": directions}}
	static func frame_at(frames: Array, clock: float) -> int:
		var total: float = 0.0
		for item: Dictionary in frames: total += float(item.get("presentation_duration", item.get("duration", 0.0)))
		var time: float = fmod(clock, total)
		var eps: float = 0.000000001 if frames[0].has("presentation_duration") else 0.0
		if total - time <= eps: time = 0.0
		var index: int = frames.size() - 1
		for at: int in frames.size():
			var d: float = float(frames[at].get("presentation_duration", frames[at].get("duration", 0.0)))
			if time + eps < d: return at
			time -= d
		return index
	func advance_reference_source(delta: float, role: String, direction: int) -> bool:
		calls += 1
		_clock += delta
		var now: int = frame_at(_playback_tracks[role].directions[direction], _clock)
		if now != shown: changes += 1
		shown = now
		return true

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("TOWN_NPC_IDLE_DUE_FAIL: " + label)

func _initialize() -> void:
	_run.call_deferred()

## Previous behaviour: every turn advances.
class AlwaysAdvance extends BODIES:
	func _advance_body_frame(delta: float, frame: int) -> void:
		if _body_order.is_empty(): return
		_idle_clock += delta
		if frame % ADVANCE_EVERY_FRAMES != 0: return
		var count: int = _body_order.size()
		var advanced: int = 0
		var visited: int = 0
		while advanced < ADVANCES_PER_FRAME and visited < count:
			_advance_cursor = (_advance_cursor + 1) % count
			visited += 1
			var holder: Node2D = _body_order[_advance_cursor]
			var preview: Node = holder.get_meta("preview")
			var pending: float = _pending_idle(holder)
			holder.set_meta("last_idle_clock", _idle_clock)
			preview.advance_reference_source(pending, "idle", int(holder.get_meta("direction")))
			advanced += 1

func _durations(seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out: Array = []
	for i: int in 4 + seed_value % 9: out.append(snappedf(rng.randf_range(0.08, 0.4), 0.0001))
	return out

func _fill(set: Node, count: int) -> void:
	for index: int in count:
		var holder := Node2D.new()
		var preview := TimedPreview.new(_durations(index), index % 2 == 0)
		holder.add_child(preview)
		holder.set_meta("preview", preview)
		holder.set_meta("role", "idle")
		holder.set_meta("direction", index % 8)
		set.add_child(holder)
		preview.advance_reference_source(0.0, "idle", index % 8)
		holder.set_meta("idle_due", BODIES.until_frame_change(preview, "idle", index % 8))
		set._register_body("npc:%d" % index, holder)

func _stale(set: Node) -> int:
	var stale: int = 0
	for holder: Node2D in set._body_order:
		var preview: TimedPreview = holder.get_meta("preview")
		var frames: Array = preview._playback_tracks.idle.directions[int(holder.get_meta("direction"))]
		if TimedPreview.frame_at(frames, preview._clock + set._pending_idle(holder)) != preview.shown: stale += 1
	return stale

## Same bodies, same frames: previous round robin against the due skip.
func _compare(body_count: int) -> Dictionary:
	var old_set: Node2D = AlwaysAdvance.new()
	var new_set: Node2D = BODIES.new()
	root.add_child(old_set)
	root.add_child(new_set)
	_fill(old_set, body_count)
	_fill(new_set, body_count)
	var old_stale: int = 0
	var new_stale: int = 0
	var frames: int = 1200
	for frame: int in frames:
		var delta: float = (1.0 / 60.0) * (1.0 + 0.3 * float(frame % 3))
		old_set._advance_body_frame(delta, frame)
		new_set._advance_body_frame(delta, frame)
		old_stale += _stale(old_set)
		new_stale += _stale(new_set)
	var old_calls: int = 0
	var new_calls: int = 0
	var old_changes: int = 0
	var new_changes: int = 0
	var clock_kept: bool = true
	for index: int in body_count:
		var a: Node2D = old_set._body_order[index]
		var b: Node2D = new_set._body_order[index]
		var pa: TimedPreview = a.get_meta("preview")
		var pb: TimedPreview = b.get_meta("preview")
		old_calls += pa.calls
		new_calls += pb.calls
		old_changes += pa.changes
		new_changes += pb.changes
		if absf((pa._clock + old_set._pending_idle(a)) - (pb._clock + new_set._pending_idle(b))) > 0.00001: clock_kept = false
	check(clock_kept, "every body keeps the same animation clock (no time lost)")
	check(new_stale <= old_stale, "no body is shown a staler frame than before (%d <= %d stale body-frames)" % [new_stale, old_stale])
	check(new_calls < old_calls, "fewer preview advances (%d < %d)" % [new_calls, old_calls])
	check(new_set.skipped_advances > 0, "advances were skipped")
	old_set.free()
	new_set.free()
	return {"advances_before": old_calls, "advances_after": new_calls, "frame_changes_before": old_changes, "frame_changes_after": new_changes,
		"stale_body_frames_before": old_stale, "stale_body_frames_after": new_stale}

func _run() -> void:
	# until_frame_change() against a brute-force step search.
	var exact: bool = true
	for seed_value: int in 40:
		var durations: Array = _durations(seed_value)
		var preview := TimedPreview.new(durations, seed_value % 2 == 0)
		var frames: Array = preview._playback_tracks.idle.directions[0]
		for step: int in 60:
			preview._clock = seed_value * 0.37 + step * 0.0617
			var due: float = BODIES.until_frame_change(preview, "idle", 0)
			var now: int = TimedPreview.frame_at(frames, preview._clock)
			# No change anywhere before `due` ...
			for probe: int in 20:
				if TimedPreview.frame_at(frames, preview._clock + due * probe / 20.0) != now: exact = false
			# ... and a change right after it.
			if TimedPreview.frame_at(frames, preview._clock + due + 0.00001) == now: exact = false
		preview.free()
	check(exact, "until_frame_change() is the exact time to the next shown frame")
	# Unknown timing keeps advancing every turn.
	var stub := Node.new()
	check(BODIES.until_frame_change(stub, "idle", 0) < 0.0, "a preview without frame timing has no due time")
	var with_child := TimedPreview.new([0.1, 0.2], true)
	with_child._reference_source_children = {"x": null}
	check(BODIES.until_frame_change(with_child, "idle", 0) < 0.0, "a preview with child layers has no due time")
	var one_shot := TimedPreview.new([0.1, 0.2], true)
	one_shot._playback_tracks.idle.loop = false
	check(BODIES.until_frame_change(one_shot, "idle", 0) < 0.0, "a one-shot track has no due time")
	stub.free(); with_child.free(); one_shot.free()
	var evidence: Dictionary = {}
	for body_count: int in [36, 12]:
		evidence["bodies_%d" % body_count] = _compare(body_count)
	print("TOWN_NPC_IDLE_DUE_RESULT " + JSON.stringify({"checks": checks, "failures": failures, "evidence": evidence}))
	quit(0 if failures.is_empty() else 1)
