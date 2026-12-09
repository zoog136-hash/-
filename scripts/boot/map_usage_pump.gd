extends Node
## Ledger lifetime spans map scene changes; only process teardown may join.
const USAGE = preload("res://scripts/maps/current523_map_usage.gd")
const RETIRED_MAP_JOBS = preload("res://scripts/maps/current523_retired_map_jobs.gd")
const EXIT_TASKS = preload("res://scripts/boot/exit_task_drain.gd")
const BOOT_GUARD = preload("res://scripts/boot/boot_guard.gd")
## First autoload: the crash-loop guard runs before any cache is opened.
func _init() -> void: BOOT_GUARD.on_start()
func _ready() -> void: process_mode = Node.PROCESS_MODE_ALWAYS
func _process(_delta: float) -> void:
	USAGE.pump()
	RETIRED_MAP_JOBS.pump()
func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST]:
		USAGE.flush(true)
		USAGE.pump()
func _exit_tree() -> void:
	# Background tasks of script-static owners first (exit_task_drain.gd:
	# pending low-priority tasks at quit keep the process from exiting).
	EXIT_TASKS.drain()
	RETIRED_MAP_JOBS.finish()
	USAGE.finish()
