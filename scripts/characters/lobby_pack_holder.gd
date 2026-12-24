extends RefCounted
## The opened original lobby pack, kept for as long as the lobby is. Opening
## it verifies every file (107 MB are hashed on the first start), so it is
## opened once per selection, on a worker thread, and not again for each tap.
const SELECTION = preload("res://scripts/characters/lobby_source_selection.gd")
var _key: String = ""
var _task: int = -1
var _result: Dictionary = {}
var _freeing: Array[int] = []
## Stopped body reads (lobby_source_presentation.gd Run) whose worker has not
## noticed yet.
var _retired: Array[RefCounted] = []
var _closed: bool = false

## Starts opening the selected pack unless that very pack is open already.
func start() -> void:
	if _task >= 0 or _closed: return
	var options: Dictionary = SELECTION.selected_options()
	var key: String = JSON.stringify([options.get("path", ""), options.get("sha256", "")])
	if key == _key and _result.get("ok", false): return
	_key = key
	_result = {}
	# High priority: opening waits for a group of hashing tasks, which only get
	# the few low-priority threads (one on a 4-core phone). A low-priority task
	# would hold that thread and wait forever.
	# A plain method: a lambda would keep this object alive and could free it
	# on the worker thread.
	_task = WorkerThreadPool.add_task(_open.bind(options), true, "lobby pack open")

func _open(options: Dictionary) -> void:
	_result = SELECTION.open_options(options)

func ready() -> bool:
	if _task < 0: return true
	if not WorkerThreadPool.is_task_completed(_task): return false
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	return true

## selected_pack()'s answer for the opened pack; only once ready().
func selected() -> Dictionary:
	return _result

## Frees a body's poses (some 100,000 arrays, tens of milliseconds) on a
## worker. `poses` must hold the only references.
func free_poses(poses: Array) -> void:
	if _closed: return
	_freeing.append(WorkerThreadPool.add_task(func() -> void: poses.clear(), true, "lobby body free"))

## Takes a read that was told to stop, so nobody has to wait for its worker.
func retire(run: RefCounted) -> void:
	_retired.append(run)
	if _closed: _collect(true)

func _collect(wait: bool) -> void:
	for run: RefCounted in _retired.duplicate():
		if not wait and not WorkerThreadPool.is_task_completed(run.task): continue
		WorkerThreadPool.wait_for_task_completion(run.task)
		_retired.erase(run)
		if run.node != null: run.node.free()

## True when nothing of an earlier body is left: the next one is read only
## then. The lobby asks every frame.
func freed() -> bool:
	if _freeing.is_empty() and _retired.is_empty(): return true
	_collect(false)
	for task: int in _freeing.duplicate():
		if not WorkerThreadPool.is_task_completed(task): continue
		WorkerThreadPool.wait_for_task_completion(task)
		_freeing.erase(task)
	return _freeing.is_empty() and _retired.is_empty()

## Waits for this holder's workers; its owner calls it before letting go.
## The engine aborts when it ends with a script task still on a worker.
func close() -> void:
	_closed = true
	if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	for task: int in _freeing: WorkerThreadPool.wait_for_task_completion(task)
	_freeing.clear()
	_collect(true)
