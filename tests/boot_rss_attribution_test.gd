extends SceneTree
## 523.1868 report (T232641Z): the boot record's largest VmRSS rise, 1.26 GB
## of a 1.33 GB peak, was labelled "gap-----": every one-off event (mark:
## "alive" heartbeats, "title_shown", "loading_ready", ...) has stage "-", and
## the rise up to it was credited by that stage, so all rises between marks,
## the play session's heartbeats included, were summed under one empty name.
## Actual Main: boot, map entry and ALIVE_SECONDS of play (heartbeats every
## 5 s); the summary's rises must all carry a name (a stage, or the two
## events of a gap), and the result lists them with the peak, so the same run
## is the memory harness for later reductions.
const BOOT_LOG = preload("res://scripts/boot/boot_progress_log.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const ALIVE_SECONDS: float = 16.0
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("BOOT_RSS_ATTRIBUTION_FAIL ", label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	await create_timer(ALIVE_SECONDS).timeout
	var summary: Dictionary = BOOT_LOG.summary()
	var growth: Array = summary.get("rss_growth", [])
	var sampled: bool = int(summary.get("memory", {}).get("rss_peak_kb", 0)) > 0
	if sampled:
		check(not growth.is_empty(), "VmRSS rises recorded")
		for row: Array in growth:
			var label: String = str(row[0])
			check(not label.begins_with("gap--") and not label.ends_with("--") and not label.ends_with("---"), "every rise names its stage or both events of its gap: " + label)
	world.queue_free()
	await process_frame
	print("BOOT_RSS_ATTRIBUTION_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "sampled":sampled,
		"memory":summary.get("memory", {}), "rss_growth":growth}))
	quit(0 if failures.is_empty() else 1)
