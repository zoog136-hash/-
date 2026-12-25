extends SceneTree
## A phone runs its APK with a newer update pack mounted over it. Scripts the
## autoloads up to Updater read are in memory before the mount and stay the
## APK's own: 523.2403 called a new function of save_writer.gd, an updated phone
## still had the old one, and no save was loaded. So these scripts must offer
## nothing new: a new function, constant or variable goes into a new file.
## DECLARED is what the APK 523.2008 (21040bdc) has, minus what is gone since.
const UPDATER: String = "res://scripts/boot/updater.gd"
const LAZY: String = "res://scripts/skills/save_writer.gd"
const DECLARED: Dictionary = {
	"res://scripts/boot/map_usage_pump.gd": ["USAGE", "RETIRED_MAP_JOBS", "EXIT_TASKS", "BOOT_GUARD", "_init", "_ready", "_process", "_notification", "_exit_tree"],
	"res://scripts/maps/current523_map_usage.gd": ["WRITER", "PATH", "INVENTORY_SHA", "DENOMINATOR", "FLUSH_INTERVAL_MSEC", "MAX_PENDING", "MAX_PENDING_BYTES", "MAX_RECENT", "MAX_RETAINED", "MAX_RETAINED_BYTES", "Observation", "_retained", "_retained_bytes", "_dropped", "_committed_drops", "_recorded", "_pending", "_pending_bytes", "_task", "_result", "_worker", "_last_flush", "_force", "_dirty", "_disabled", "_member_count", "_accepted", "_committed", "_rejected", "_conflicts", "_inflight", "_last_worker_usec", "problem", "actual_main", "_origin", "observe", "observe_result", "observe_ground_refs", "_enqueue", "_enqueue_result", "flush", "pump", "_collect", "finish", "status", "Batch", "LedgerWorker"],
	"res://scripts/skills/save_writer.gd": ["write", "write_text", "write_text_if_unchanged", "_writer"],
	"res://scripts/boot/frame_hitch_log.gd": ["FILE_NAME", "PREV_NAME", "PREFIX", "THRESHOLD_USEC", "KEEP", "FLUSH_USEC", "LABELS", "_dir", "_sections", "_details", "DETAIL_SPAN_USEC", "_detail_peak_start", "_counters", "_slow_spawn", "_build", "_frames", "_hitches", "_over_16ms", "_over_16667us", "_over_33ms", "_at_least_4s", "_worst", "BUDGET_KEEP", "BUDGET_SAMPLE_USEC", "_budget_next", "_budget_rows", "_last_frame", "_dirty", "_last_flush", "_started", "_previous", "enabled", "_nested", "_main_thread", "_window_sections", "_window_details", "_window_frames", "_window_usec", "_window_render_usec", "_draw_delivery", "_pre_draw_usec", "_post_draw_usec", "_pre_draw_count", "_post_draw_count", "_dispatch_usec", "_dispatch_was_physics", "_process_dispatch_usec", "_logger_usec", "_inside_probe", "_flush_worker", "_process_tail_usec", "_process_tail_count", "_application_paused", "_application_focused", "_pause_at_start", "_focus_at_start", "_lifecycle_counts", "_lifecycle_first_usec", "_lifecycle_last_usec", "_physics_steps", "_physics_usec", "_physics_max_usec", "_physics_head_usec", "_physics_nested_at_head", "_physics_section_usec", "now", "TRAIL_SECONDS", "_trail_until_msec", "_trail_seq", "arm_trail", "TRAIL_LINES_PER_FRAME", "_trail_frame", "_trail_frame_lines", "_trail_skipped", "trail", "detail_next", "detail", "count", "count_untrailed", "slow_spawn", "add", "nested", "add_self", "frame", "_close_frame", "_clear_pending", "physics_head", "physics_tail", "_mark_physics", "_physics_sample", "process_tail", "_mark_process_tail", "_process_tail_sample", "lifecycle", "_mark_lifecycle", "_lifecycle_sample", "_clear_draw_callbacks", "configure_draw_delivery", "draw_pre", "draw_post", "_mark_draw", "_draw_sample", "scene_dispatch", "_mark_dispatch", "_dispatch_sample", "_sample_budget_frame", "_record", "take_window", "_top_keys", "summary", "flush", "_join_flush", "_flush_periodic", "_write_record", "start", "read_previous", "previous_line", "reset_for_test", "backdate_frame_for_test", "frame_at_for_test", "draw_at_for_test", "process_tail_at_for_test", "physics_at_for_test", "lifecycle_at_for_test", "scene_dispatch_at_for_test"],
	"res://scripts/maps/current523_retired_map_jobs.gd": ["FRAME_HITCH", "BACKLOG_LIMIT", "REAP_LIMIT", "REAP_BUDGET_USEC", "_retired", "accept_new_work", "retire", "pending_count", "pump", "finish"],
	"res://scripts/boot/exit_task_drain.gd": ["OWNERS", "_tracked", "last_drain", "track", "untrack", "tracked", "drain"],
	"res://scripts/boot/boot_guard.gd": ["state_path", "FAILED_STARTS", "MAX_RECOVERIES", "caches", "SUFFIX", "EXIT_TASKS", "started", "on_start", "armed", "on_finished", "quarantine", "_has_quarantine", "_delete_quarantine", "remove_tree", "_read", "_write"],
	"res://scripts/boot/updater.gd": ["BUILD_INFO", "DIR", "ACTIVE", "INCOMING", "FEED", "RELEASE_PAGE", "STYLE_PATH", "MAX_FEED_BYTES", "builtin", "active", "feed_url", "state", "problem", "_feed", "_http", "_layer", "_label", "_bar", "read_json", "code", "fits", "decide", "_init", "mount", "_remove_stale", "version_name", "_ready", "check", "_on_feed", "_download", "_process", "_on_pack", "install", "_finish", "_show"],
}
var failures: Array[String] = []
var checks: int = 0

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition: failures.append(label); printerr("SCRIPTS_BEFORE_UPDATE_FAIL: ", label)

func _initialize() -> void:
	var early: Array[String] = []
	for name: String in _autoloads():
		_read(name, early)
		if name == UPDATER: break
	check(UPDATER in early, "Updater is an autoload")
	for path: String in early:
		check(DECLARED.has(path), "%s is read before an update is mounted: read it later (load() when it is needed)" % path)
		for name: String in _declared(FileAccess.get_file_as_string(path)):
			check(name in DECLARED.get(path, []), "%s declares %s: an updated phone does not have it, put it into a new file" % [path, name])
	for path: String in _scripts("res://scripts"):
		if path in early or path.ends_with("current523_bake_producers.gd"): continue
		check(not FileAccess.get_file_as_string(path).contains(LAZY), "%s uses the APK's save writer: use save_file_writer.gd" % path)
	print("SCRIPTS_BEFORE_UPDATE_RESULT ", JSON.stringify({"checks":checks, "early":early, "failures":failures}))
	quit(0 if failures.is_empty() else 1)

## The autoload scripts in their order in project.godot.
func _autoloads() -> Array[String]:
	var out: Array[String] = []
	var inside: bool = false
	for line: String in FileAccess.get_file_as_string("res://project.godot").split("\n"):
		if line.begins_with("["): inside = line.strip_edges() == "[autoload]"
		elif inside and line.contains("\"*res://"): out.append(line.get_slice("\"*", 1).trim_suffix("\"").strip_edges())
	return out

func _read(path: String, into: Array[String]) -> void:
	if path in into: return
	into.append(path)
	var pattern := RegEx.create_from_string("preload\\(\\s*\"(res://[^\"]+\\.gd)\"|^extends\\s+\"(res://[^\"]+\\.gd)\"")
	for line: String in FileAccess.get_file_as_string(path).split("\n"):
		if line.strip_edges().begins_with("#"): continue
		for found: RegExMatch in pattern.search_all(line): _read(found.get_string(1) + found.get_string(2), into)

static func _declared(text: String) -> Array[String]:
	var out: Array[String] = []
	var pattern := RegEx.create_from_string("(?m)^(?:static )?(?:func|const|var|signal|enum|class) +([A-Za-z_0-9]+)")
	for found: RegExMatch in pattern.search_all(text): out.append(found.get_string(1))
	return out

func _scripts(folder: String) -> Array[String]:
	var out: Array[String] = []
	for name: String in DirAccess.get_files_at(folder):
		if name.ends_with(".gd"): out.append(folder.path_join(name))
	for name: String in DirAccess.get_directories_at(folder): out.append_array(_scripts(folder.path_join(name)))
	return out
