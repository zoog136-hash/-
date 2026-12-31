extends RefCounted
## Process teardown: waits for the background WorkerThreadPool tasks that
## script-static owners may still have in flight, before the engine shuts its
## worker pool down.
##
## Godot 4.7.2: when more low-priority tasks (add_task(..., false)) are still
## queued or running at quit() than the pool has low-priority threads
## (threading/worker_pool/low_priority_thread_ratio x threads; 1 of 4 by
## default), the process never exits; finished tasks do not matter, even if
## never waited for (6-line repro in tests/exit_task_drain_test.gd). Original
## 523 pack runs on CI printed their result and then ran into the 900 s
## timeout (dialog_touch, character_nickname_tab, ...); on the phone the same
## shutdown can hang the app at exit. Node owners already wait for their tasks
## in _exit_tree (map renderers, texture store, minimap, feedback sidecar);
## owners held in script statics were never waited for at quit.
##
## Called from the MapUsagePump autoload's _exit_tree (process teardown only).
## Each owner's existing teardown entry point is used; an owner whose script
## was never loaded has no tasks and is not loaded here.
const OWNERS: Array = [
	["res://scripts/resources/sp2_background_loader.gd", "clear"],
	["res://scripts/animation/effect_prewarm523.gd", "clear"],
	["res://scripts/resources/cooked_actor_store.gd", "finish_warm_pages"],
	["res://scripts/resources/cooked_actor_store.gd", "finish_prepared_pages"],
	["res://scripts/resources/cooked_actor_store.gd", "finish_ahead_pages"],
	["res://scripts/ui/original_ui/source_page_cook.gd", "finish"],
	["res://scripts/ui/original_ui/source_frame_cook.gd", "finish"],
	["res://scripts/resources/current523_seed_adoption.gd", "wait"],
	# A thread, not a pool task; destroyed while it runs, it aborts the process.
	["res://scripts/ui/original_ui/source_window_script_warm.gd", "finish"],
]
## Tasks whose owner awaits them across frames in a coroutine (which never
## resumes after quit): track() when started, untrack() before its own wait.
static var _tracked: Dictionary = {}
## What the last drain() waited for (tests and diagnostics).
static var last_drain: Dictionary = {}

static func track(task: int) -> void:
	if task >= 0: _tracked[task] = true

static func untrack(task: int) -> void:
	_tracked.erase(task)

static func tracked() -> int:
	return _tracked.size()

static func drain() -> Dictionary:
	var started: int = Time.get_ticks_usec()
	var waited: int = _tracked.size()
	for task: Variant in _tracked.keys(): WorkerThreadPool.wait_for_task_completion(int(task))
	_tracked.clear()
	var owners: Array[String] = []
	for owner: Array in OWNERS:
		var path: String = str(owner[0])
		# Owners are scripts only (never a data or picture path).
		if not path.begins_with("res://scripts/") or not ResourceLoader.has_cached(path): continue
		var script: Script = load(path) as Script
		if script == null or not script.has_method(str(owner[1])): continue
		script.call(str(owner[1]))
		owners.append(path.get_file() + ":" + str(owner[1]))
	last_drain = {"tracked": waited, "owners": owners, "usec": Time.get_ticks_usec() - started}
	return last_drain
