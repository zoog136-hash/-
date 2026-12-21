extends SceneTree
const REPORT = preload("res://scripts/boot/performance_report_session.gd")
const DOWNLOADS = preload("res://scripts/boot/performance_report_downloads.gd")
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const BOOT_LOG = preload("res://scripts/boot/boot_progress_log.gd")
const DIR := "user://performance_report_session_test"
const ACTIVE := "2026-11-23T044501Z-012345678901234567890123"
const PREV := "2026-11-22T181532Z-abcdefabcdefabcdefabcdef"

var checks: int = 0
var failures: Array[String] = []

class FakeValues extends RefCounted:
	var fields: Dictionary = {}
	func put(key: String, value: String) -> void: fields[key] = value
	func ContentValues() -> FakeValues: return FakeValues.new()

class FakeStream extends RefCounted:
	var failed: bool = false
	var output: String
	var closed: bool = false
	func print(payload: String) -> void: output = payload
	func close() -> void: closed = true
	func checkError() -> bool: return failed
	func PrintStream(stream: FakeStream, _auto_flush: bool, _charset: String) -> FakeStream: return stream

class FakeResolver extends RefCounted:
	var stream := FakeStream.new()
	var operations: Array[String] = []
	var published: bool = false
	var wants_pending: bool = false
	var write_before_publish: bool = false
	var has_existing: bool = false
	var update_result: int = 1
	func query(_collection: String, _cols: PackedStringArray, _where: String, _args: PackedStringArray, _order: String) -> Variant:
		return self if has_existing else null
	func moveToFirst() -> bool: return true
	func close() -> void: operations.append("cursor_closed")
	func insert(_collection: String, values: FakeValues) -> String:
		wants_pending = values.fields.get("is_pending") == "1" and values.fields.get("relative_path") == "Download/TWILIGHT" and values.fields.get("mime_type") == "application/json"
		operations.append("insert")
		return "app_report"
	func openOutputStream(_uri: String, _mode: String) -> FakeStream:
		operations.append("open")
		return stream
	func update(_uri: String, visible: FakeValues, _selection: String, _args: PackedStringArray) -> int:
		operations.append("update")
		write_before_publish = stream.closed and not stream.output.is_empty()
		published = visible.fields.get("is_pending") == "0" and update_result == 1
		return update_result
	func delete(_uri: String, _selection: String, _args: PackedStringArray) -> int:
		operations.append("delete")
		return 1

func _initialize() -> void: _run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("PERFORMANCE_REPORT_FAIL ", label)

func _clear_dir() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for file: String in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(file))

func _publish_policy() -> void:
	var resolver := FakeResolver.new()
	var ok: bool = DOWNLOADS._write_download(resolver, "downloads", FakeValues.new(), FakeStream.new(), "run.json", '{"example":1}')
	check(ok and resolver.published and resolver.write_before_publish and resolver.wants_pending
		and resolver.operations == ["insert", "open", "update"], "pending row becomes visible only after complete stream close")
	resolver = FakeResolver.new()
	resolver.stream.failed = true
	ok = DOWNLOADS._write_download(resolver, "downloads", FakeValues.new(), FakeStream.new(), "run.json", "{}")
	check(not ok and resolver.operations == ["insert", "open", "delete"], "stream I/O failure removes pending row without publishing")
	resolver = FakeResolver.new()
	resolver.update_result = 0
	ok = DOWNLOADS._write_download(resolver, "downloads", FakeValues.new(), FakeStream.new(), "run.json", "{}")
	check(not ok and resolver.operations == ["insert", "open", "update", "delete"], "zero changed rows counts as a failed export")
	resolver = FakeResolver.new()
	resolver.has_existing = true
	ok = DOWNLOADS._write_download(resolver, "downloads", FakeValues.new(), FakeStream.new(), "run.json", "{}")
	check(ok and resolver.operations == ["cursor_closed"], "retry of already committed session produces no duplicate row")
	check(not DOWNLOADS.publish("test.json", "{}"), "non-Android process never tries to use the public writer")

func _spool_and_privacy() -> void:
	var before: int = REPORT._over_50ms
	for usec: int in [16000, 49999, 50000, 50001, 1000000]:
		REPORT.observe_frame_elapsed(usec)
	check(REPORT._over_50ms == before + 2, "a frame at exactly 50 ms is allowed; slower frames are counted")
	check(REPORT.valid_session(ACTIVE) and not REPORT.valid_session(ACTIVE + "f")
		and not REPORT.valid_session("../" + ACTIVE), "session naming bounds and disallows traversals")
	var raw: Dictionary = {
		"session":PREV, "capture":"checkpoint", "account":"secret_user", "token":"secret_token",
		"clock_sync":{"start":{"ticks_before_usec":100,"ticks_after_usec":110,"realtime_usec":1795500000000000,"extra":"secret_clock"},
			"capture":{"ticks_before_usec":140,"ticks_after_usec":145,"realtime_usec":1795500000000040}},
		"last_sample":{"fps":30, "vmrss_kb":789, "path":"/data/user/0/private", "tables":25},
		"hitch_log":{"frames":32,"over_16ms":31,"over_16667us":29,"over_33ms":12,"over_50ms":6,"at_least_4s":1,"build":{"version_name":"523.813","commit":"56f5843f","token":"secret_build"},
			"worst":[{"ms":11076,"map":"aden_world","private":"/sdcard/secret",
				"sections":[["other",11057],["/data/private",12]],
				"details":[["save.write",193,3,76]],
				"counters":{"ui.trace.window":1, "ui.trace.window.1.card_collection.open.at_us":1200, "ui.trace.window.1.card_collection.open.duration_us":7100000,
					"ui.trace.open.inventory":1, "ui.trace.open./sdcard/secret":1, "save.journal_rows":9}, "diagnostics":{
				"logger_usec":27,"private":"/tmp/path","detail_spans":[["save.write",40,900]],
				"next_scene_dispatch":{"signal":"physics","status":"ordered_signal","post_to_dispatch_usec":11063000}}}]}}
	var cleaned: Dictionary = REPORT.clean_snapshot(raw)
	var public_data: String = JSON.stringify(cleaned)
	check(not public_data.contains("secret") and not public_data.contains("/data")
		and cleaned.last_sample == {"fps":30, "vmrss_kb":789, "tables":25}, "public projection excludes account, credentials, and private paths")
	var topped: Dictionary = REPORT.clean_snapshot({"session":PREV, "capture":"checkpoint", "last_sample":{"fps":5, "r_blocks":32, "r_chunk_rects":677,
		"cpu_top":"world:52,auto_hunt:41,/data/secret:9", "detail_top":"monster.ai:24*203,map.pending_bake:8*60,bad*:1*2"}})
	check(topped.last_sample.get("cpu_top") == [["world",52],["auto_hunt",41]] and topped.last_sample.get("detail_top") == [["monster.ai",24,203],["map.pending_bake",8,60]]
		and topped.last_sample.get("r_blocks") == 32 and topped.last_sample.get("r_chunk_rects") == 677 and not JSON.stringify(topped).contains("secret"),
		"the busiest heartbeat sections, details and map renderer counts survive the public projection (523.1728 recovered report had none)")
	var forced: bool = REPORT.force
	REPORT.force = true
	REPORT.sample({"fps":5, "cpu_top":"world:52", "detail_top":"monster.ai:24*203", "r_blocks":32}, "vmrss_kb=1")
	REPORT.force = forced
	check(REPORT._latest_metrics.get("cpu_top") == "world:52" and REPORT._latest_metrics.get("detail_top") == "monster.ai:24*203" and REPORT._latest_metrics.get("r_blocks") == 32,
		"the heartbeat sample keeps the top rows for the next checkpoint")
	check(cleaned.hitch_log.over_16ms == 31 and cleaned.hitch_log.over_16667us == 29
		and cleaned.hitch_log.over_33ms == 12 and cleaned.hitch_log.over_50ms == 6 and cleaned.hitch_log.at_least_4s == 1,
		"public report retains only the exact numeric frame budget counters")
	check(cleaned.hitch_log.worst[0].diagnostics.detail_spans[0][0] == "save.write"
		and cleaned.hitch_log.worst[0].diagnostics.next_scene_dispatch.post_to_dispatch_usec == 11063000,
		"public report retains detailed hitch and boundary data")
	check(cleaned.hitch_log.worst[0].get("ui_trace") == {"window":1, "window.1.card_collection.open.at_us":1200, "window.1.card_collection.open.duration_us":7100000, "open.inventory":1},
		"the slow frame names its window (ui.trace counters only, labels only): " + str(cleaned.hitch_log.worst[0].get("ui_trace")))
	check(cleaned.clock_sync.start.size()==3 and cleaned.clock_sync.start.realtime_usec==1795500000000000 and cleaned.clock_sync.capture.ticks_before_usec==140,
		"bounded clock anchors retained; no arbitrary fields")
	var malformed: Dictionary = raw.duplicate(true)
	malformed.clock_sync.start.ticks_after_usec=99
	check(not REPORT.clean_snapshot(malformed).has("clock_sync"),"bad clock brackets are dropped")
	var sampled: Dictionary = REPORT._sample_clock()
	check(sampled.ticks_before_usec<=sampled.ticks_after_usec and sampled.realtime_usec>946684800000000,"live clock read is bracketed")
	check(REPORT.write_private(DIR, cleaned), "valid snapshot writes a private checkpoint")
	var active: Dictionary = cleaned.duplicate(true)
	active.session = ACTIVE
	check(REPORT.write_private(DIR, active), "same-second sessions have separate private files")
	var captured: Array[Dictionary] = []
	REPORT.recover_reports(DIR, ACTIVE, func(_directory: String, report: Dictionary) -> bool:
		captured.append(report)
		return false)
	check(captured.size() == 1 and captured[0].session == PREV and captured[0].capture == "recovered_checkpoint",
		"next-run recovery labels the interrupted report without exporting the current run")
	var previous_path: String = DIR.path_join(REPORT._file_name(PREV))
	check(FileAccess.file_exists(previous_path), "failed public export retains private checkpoint")
	cleaned.capture = "regular_exit"
	check(REPORT.write_private(DIR, cleaned) and not FileAccess.file_exists(previous_path + ".part"), "final checkpoint replaces staged file atomically")
	captured.clear()
	REPORT.recover_reports(DIR, ACTIVE, func(_directory: String, report: Dictionary) -> bool:
		captured.append(report)
		return false)
	check(captured.size() == 1 and captured[0].capture == "regular_exit", "retry preserves a known regular exit")
	for i: int in range(8):
		var another: Dictionary = active.duplicate()
		another.session = "2026-11-%02dT040000Z-abcdefabcdefabcdefabcdef" % (i + 1)
		REPORT.write_private(DIR, another)
	var partial := FileAccess.open(previous_path + ".part", FileAccess.WRITE)
	partial.store_string("interrupted")
	partial.close()
	REPORT.recover_reports(DIR, ACTIVE, func(_directory: String, _report: Dictionary) -> bool: return false)
	check(DirAccess.get_files_at(DIR).size() == REPORT.MAX_PRIVATE_REPORTS and not FileAccess.file_exists(previous_path + ".part"),
		"unexportable recovery files and abandoned temporary files stay bounded")
	var bounds: Dictionary = raw.duplicate(true)
	bounds.hitch_log.worst.resize(100)
	bounds.hitch_log.worst.fill(raw.hitch_log.worst[0])
	check(REPORT.clean_snapshot(bounds).hitch_log.worst.size() == HITCH.KEEP, "public report bounds the number of retained hitches")

func _lifecycle() -> void:
	_clear_dir()
	var session := REPORT.new()
	session._directory = DIR
	root.add_child(session)
	var filename: String = DIR.path_join(REPORT._file_name(session._session))
	check(root.go_back_requested.is_connected(session._on_back_request) and root.close_requested.is_connected(session._on_close_request), "real window lifecycle connects once")
	var previous_quit_on_back: bool = quit_on_go_back
	var previous_accept_quit: bool = auto_accept_quit
	quit_on_go_back = false
	auto_accept_quit = false
	session._on_back_request()
	session._on_close_request()
	check(not session._finished, "Back or Close that keeps the game open does not finalize the session")
	root.remove_child(session)
	check(not root.go_back_requested.is_connected(session._on_back_request)
		and not root.close_requested.is_connected(session._on_close_request), "exit removes both lifecycle listeners")
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(filename))
	check(saved is Dictionary and saved.get("capture") == "regular_exit" and session._finished, "tree teardown joins checkpoint worker and finalizes a complete private report")
	session.free()
	quit_on_go_back = previous_quit_on_back
	auto_accept_quit = previous_accept_quit

## First-launch diagnosis: the report carries the slowest boot stages and
## bake misses (names and numbers only), bounded and allowlisted.
func _boot_summary() -> void:
	BOOT_LOG.reset_for_test(DIR.path_join("boot"))
	DirAccess.make_dir_recursive_absolute(DIR.path_join("boot"))
	var outer: int = BOOT_LOG.begin("world_ready")
	var inner: int = BOOT_LOG.begin("world_shop") - 50
	BOOT_LOG.end("world_shop", inner)
	for i: int in BOOT_LOG.SUMMARY_SLOWEST + 6:
		BOOT_LOG.end("tiny_%d" % i, Time.get_ticks_msec() - i)
	BOOT_LOG.end("world_ready", outer - 400)
	BOOT_LOG.cache("disk_ItemClass", "hit")
	BOOT_LOG.cache("equipment_rules", "key_changed")
	var summary: Dictionary = BOOT_LOG.summary()
	check(summary.slowest.size() == BOOT_LOG.SUMMARY_SLOWEST and summary.slowest[0][0] == "world_ready" and summary.slowest[1] == ["world_shop", summary.slowest[1][1], "world_ready"]
		and int(summary.slowest[1][1]) >= 50, "boot summary keeps the slowest stage ends, longest first, with their enclosing stage")
	check(summary.cache_hits == 1 and summary.cache_misses == 1 and summary.missed == [["equipment_rules", "key_changed"]], "bake misses are named with their reason")
	var raw: Dictionary = {"session":ACTIVE, "boot":{"slowest":[["world_shop", 5309, "world_ready"], ["/data/secret", 9, "-"], ["x", "secret", "-"]],
		"missed":[["equipment_rules", "key_changed"], ["/sdcard/secret", "miss"]], "cache_hits":3, "cache_misses":2, "last_end_msec":98000, "token":"secret"}}
	var cleaned: Dictionary = REPORT.clean_snapshot(raw)
	check(cleaned.boot == {"slowest":[["world_shop", 5309, "world_ready"]], "missed":[["equipment_rules", "key_changed"]], "cache_hits":3, "cache_misses":2, "last_end_msec":98000}
		and not JSON.stringify(cleaned).contains("secret"), "public boot summary keeps only labelled stages and numbers")
	check(not REPORT.clean_snapshot({"session":ACTIVE}).has("boot"), "a report without a boot summary has none")
	# Boot memory: peak VmRSS / static with the open stage, VmHWM, the lowest
	# available memory and the VmRSS rises summed per stage, largest first.
	BOOT_LOG.reset_for_test(DIR.path_join("boot"))
	BOOT_LOG._note_memory("static_kb=300000 available_kb=900000 vmrss_kb=400000 vmhwm_kb=400000 memavailable_kb=800000", "item_register")
	BOOT_LOG._note_memory("static_kb=500000 available_kb=700000 vmrss_kb=700000 vmhwm_kb=700000 memavailable_kb=500000", "item_register")
	BOOT_LOG._note_memory("static_kb=450000 available_kb=750000 vmrss_kb=650000 vmhwm_kb=700000", "world_shop")
	BOOT_LOG._note_memory("static_kb=460000 available_kb=740000 vmrss_kb=750000 vmhwm_kb=760000", "world_shop")
	BOOT_LOG._note_memory("static_kb=470000 vmrss_kb=760000 vmhwm_kb=770000", "item_register")
	var memory_summary: Dictionary = BOOT_LOG.summary()
	check(memory_summary.memory == {"rss_peak_kb":760000, "rss_peak_stage":"item_register", "rss_last_kb":760000, "hwm_kb":770000,
		"static_peak_kb":500000, "static_peak_stage":"item_register", "available_kb_min":700000, "memavailable_kb_min":500000},
		"boot memory keeps the peaks with their stage, the last VmHWM and the lowest available memory (%s)" % str(memory_summary.memory))
	check(memory_summary.rss_growth == [["item_register", 310000], ["world_shop", 100000]], "VmRSS rises are summed per stage, largest first, falls ignored (%s)" % str(memory_summary.rss_growth))
	# With no stage open a rise belongs to the stretch between two samples,
	# not to the event that happened to be logged next (523.1335 blamed a few-KB
	# definition table for Land entry); the label survives the public report.
	BOOT_LOG.reset_for_test(DIR.path_join("boot"))
	BOOT_LOG._growth_label("original_ui_pack_d8a5d843528c16ff")
	var gap_label: String = BOOT_LOG._growth_label("definitions_CompetitionDungeonAsset")
	check(gap_label == "gap-original_ui_pack_d8--definitions_Competi", "an unstaged rise is credited to the gap between samples (%s)" % gap_label)
	var staged: int = BOOT_LOG.begin("world_load_game")
	check(BOOT_LOG._growth_label("definitions_Experience") == "world_load_game", "a rise inside an open stage stays with that stage")
	BOOT_LOG.end("world_load_game", staged)
	# A one-off event (mark) names the gap by its event: 523.1868 summed
	# every rise between marks, heartbeats included, as "gap-----" (1.26 GB).
	BOOT_LOG.reset_for_test(DIR.path_join("boot"))
	BOOT_LOG.mark("title_shown")
	BOOT_LOG.mark("alive")
	check(BOOT_LOG._last_sample_name == "alive", "a mark is its own sample name: " + BOOT_LOG._last_sample_name)
	check(BOOT_LOG._growth_label("touch") == "gap-alive--touch", "a gap after a mark names that mark")
	var mark_staged: int = BOOT_LOG.begin("world_shop")
	check(BOOT_LOG._last_sample_name == "world_shop", "a stage event still names its stage: " + BOOT_LOG._last_sample_name)
	BOOT_LOG.end("world_shop", mark_staged)
	BOOT_LOG.reset_for_test(DIR.path_join("boot"))
	var labelled: Dictionary = REPORT.clean_snapshot({"session":ACTIVE, "boot":{"rss_growth":[[gap_label, 185000]]}})
	check(labelled.boot.get("rss_growth") == [[gap_label, 185000]], "gap labels pass the public report's label rule")
	var cleaned_memory: Dictionary = REPORT.clean_snapshot({"session":ACTIVE, "boot":{"memory":{"rss_peak_kb":760000, "rss_peak_stage":"item_register", "hwm_kb":770000, "token":"secret", "static_peak_stage":"/data/secret"},
		"rss_growth":[["item_register", 310000], ["/sdcard/secret", 5], ["x", "secret"]]}})
	check(cleaned_memory.boot.get("memory") == {"rss_peak_kb":760000, "rss_peak_stage":"item_register", "hwm_kb":770000} and cleaned_memory.boot.get("rss_growth") == [["item_register", 310000]]
		and not JSON.stringify(cleaned_memory).contains("secret"), "public boot memory keeps only labelled stages and numbers")
	BOOT_LOG.reset_for_test(DIR.path_join("boot"))
	BOOT_LOG._note_memory("static_kb=0 vmrss_kb=-1", "world_ready")
	check(BOOT_LOG.summary().memory.is_empty() and BOOT_LOG.summary().rss_growth.is_empty(), "no sampled memory, no memory summary")
	BOOT_LOG.reset_for_test("user://")

func _run() -> void:
	_clear_dir()
	HITCH.reset_for_test(DIR)
	_publish_policy()
	_spool_and_privacy()
	_boot_summary()
	_lifecycle()
	_clear_dir()
	print("PERFORMANCE_REPORT_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
