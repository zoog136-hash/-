extends SceneTree
## 인벤토리 유지시간 결정 전 측정 (user 2026-12-06 "진행해"): a full inventory
## build records how much GPU texture memory, nodes and UI page cache it added,
## and the phone performance report carries those numbers (inv_*).
const VIEW = preload("res://scripts/ui/original_ui/source_main_inventory_view.gd")
const PROBE = preload("res://scripts/boot/frame_hitch_probe.gd")
const REPORT = preload("res://scripts/boot/performance_report_session.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("INVENTORY_BUILD_MEMORY_FAIL: ", label)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	VIEW.record_build_memory([1000, 200, 512], [9192, 650, 4608])
	check(VIEW.memory_probe.builds == 1 and VIEW.memory_probe.tex_kb == 8192 and VIEW.memory_probe.nodes == 450 and VIEW.memory_probe.uipage_kb == 4096, "a build records its texture, node and page deltas: %s" % str(VIEW.memory_probe))
	VIEW.record_build_memory([-1, 300, 100], [-1, 400, 100])
	check(VIEW.memory_probe.builds == 2 and VIEW.memory_probe.tex_kb == 8192 and VIEW.memory_probe.tex_kb_max == 8192 and VIEW.memory_probe.nodes == 100 and VIEW.memory_probe.nodes_max == 450 and VIEW.memory_probe.uipage_kb == 0 and VIEW.memory_probe.uipage_kb_max == 4096, "headless keeps the last measured texture delta and the maxima")
	var fields: Dictionary = PROBE.alive_fields("aden_world")
	check(fields.get("inv_builds") == 2 and fields.get("inv_tex_kb_max") == 8192 and fields.get("inv_nodes_max") == 450 and fields.get("inv_uipage_kb_max") == 4096, "alive fields carry the inventory numbers")
	var cleaned: Dictionary = REPORT.clean_snapshot({"session":"s", "last_sample":fields, "hitch_log":{}})
	check(cleaned.last_sample.get("inv_tex_kb_max") == 8192 and cleaned.last_sample.get("inv_nodes") == 100 and cleaned.last_sample.get("inv_builds") == 2, "the saved report keeps them: %s" % str(cleaned.last_sample))
	var source: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_inventory_view.gd")
	check(source.contains("var before: Array=_memory_now() if initial_open else []") and source.contains("if initial_open: record_build_memory(before,_memory_now())") and source.contains("const REOPEN_WINDOW_MS: int=60000"), "only an initial open is measured; the reopen window is the measured one-minute keep-alive")
	print("INVENTORY_BUILD_MEMORY_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
