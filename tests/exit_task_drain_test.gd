extends SceneTree
## Process teardown waits for pending background tasks (exit_task_drain.gd).
## Godot 4.7.2 never finishes exiting when more low-priority WorkerThreadPool
## tasks are still queued or running at quit() than the pool has
## low-priority threads (original-pack CI: results printed, then the 900 s
## timeout). This test leaves three slow low-priority tasks in flight, owned
## the way a coroutine owner holds them (tracked, not yet waited), and quits
## at once: the MapUsagePump autoload's _exit_tree drains them, so the
## process exits (a hang here is the failure; the runner's timeout reports
## it). It also checks the drain itself and that every task-owning static
## owner it names has the teardown function it calls.
##   godot --headless --path <repo> --script res://tests/exit_task_drain_test.gd
const EXIT_TASKS = preload("res://scripts/boot/exit_task_drain.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("EXIT_TASK_DRAIN_FAIL: " + label)
	return ok

static func _slow() -> void:
	OS.delay_msec(400)

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	for owner: Array in EXIT_TASKS.OWNERS:
		var script: Script = load(str(owner[0])) as Script
		check(script != null and script.has_method(str(owner[1])), "teardown entry point exists: %s %s" % [str(owner[0]).get_file(), owner[1]])
	var pump: Node = root.get_node_or_null("MapUsagePump")
	check(pump != null and FileAccess.get_file_as_string("res://scripts/boot/map_usage_pump.gd").contains("EXIT_TASKS.drain()"), "the MapUsagePump autoload drains at process teardown")
	# drain() waits for tracked tasks and forgets them.
	var tasks: Array[int] = []
	for index: int in 3:
		var task: int = WorkerThreadPool.add_task(_slow, false, "exit drain test")
		EXIT_TASKS.track(task)
		tasks.append(task)
	var drained: Dictionary = EXIT_TASKS.drain()
	# A waited task's ID is released, so completion shows as the time waited
	# (each task sleeps 400 ms).
	check(int(drained.tracked) == 3 and EXIT_TASKS.tracked() == 0 and int(drained.usec) >= 380000, "drain waits for the tracked tasks: " + str(drained))
	EXIT_TASKS.untrack(tasks[0])
	check(EXIT_TASKS.tracked() == 0, "untrack of a drained task is harmless")
	# The hang condition, left to teardown: three low-priority tasks in flight.
	for index: int in 3: EXIT_TASKS.track(WorkerThreadPool.add_task(_slow, false, "exit drain test (teardown)"))
	check(EXIT_TASKS.tracked() == 3, "three low-priority tasks are in flight at quit")
	print("EXIT_TASK_DRAIN_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "drained": drained}))
	quit(0 if failures.is_empty() else 1)
