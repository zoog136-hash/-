extends SceneTree
## The phone's memory by kind and what its slow frames waited for
## (memory_map_report.gd): sums, judgement, cost bounds and the exported report.
const MAP = preload("res://scripts/boot/memory_map_report.gd")
const REPORT = preload("res://scripts/boot/performance_report_session.gd")
const PROBE = preload("res://scripts/boot/frame_hitch_probe.gd")
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("MEMORY_MAP_REPORT_FAIL: ", label)

func write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func mapping(name: String, rss: int, swap: int) -> String:
	return "7a10000000-7a10200000 rw-p 00000000 00:00 0                    %s\nSize:   2048 kB\nRss:    %d kB\nPss:    1 kB\nSwap:   %d kB\nSwapPss: 9 kB\nVmFlags: rd wr\n" % [name, rss, swap]

func groups() -> void:
	for pair: Array in [["[anon:scudo:primary]", "heap"], ["[heap]", "heap"], ["/dev/kgsl-3d0", "gpu"], ["/dev/mali0", "gpu"], ["/dmabuf:system", "gpu"],
			["[anon:dalvik-main space]", "java"], ["/data/app/x/base.apk", "java"], ["/data/app/x/lib/arm64/libgodot_android.so", "code"], ["[stack]", "stack"],
			["[anon:stack_and_tls:123]", "stack"], ["/data/user/0/app/files/pack.zip", "file"], ["", "anon"], ["[anon:.bss]", "anon"]]:
		check(MAP.group_of(pair[0]) == pair[1], "%s is %s" % [pair[0], pair[1]])

func sums() -> void:
	var path: String = "user://memory_map_test/smaps"
	write(path, mapping("[anon:scudo:primary]", 1000, 4000) + mapping("[anon:scudo:secondary]", 24, 96) + mapping("/dev/kgsl-3d0", 512, 0) + mapping("", 100, 200) + mapping("/data/a folder/libgodot_android.so", 2048, 0))
	var totals: Dictionary = MAP.measure(path)
	check(totals == {"heap": [1024, 4096], "gpu": [512, 0], "anon": [100, 200], "code": [2048, 0]}, "resident and swapped KB per kind: %s" % [totals])
	check(MAP.measure("user://memory_map_test/none").is_empty(), "no file, no numbers")
	MAP.reset_for_tests()
	check(MAP.heartbeat(59.0, path).is_empty() and MAP._task < 0, "nothing is read before its time")
	check(MAP.heartbeat(61.0, path).is_empty() and MAP._task >= 0, "the reading runs on a worker")
	var fields: Dictionary = {}
	for turn: int in 200:
		fields = MAP.heartbeat(66.0, path)
		if not fields.is_empty(): break
		OS.delay_msec(5)
	check(fields.has("read_ms") and fields.get("heap_rss_mb") == 1 and fields.get("heap_swap_mb") == 4 and fields.get("code_rss_mb") == 2, "its numbers come with a later heartbeat: %s" % [fields])
	check(MAP.heartbeat(600.0, path).is_empty() and MAP._task < 0, "once, not every heartbeat")
	MAP.heartbeat(1201.0, path)
	check(MAP._task >= 0, "and once more well into the session")
	for turn: int in 200:
		if not MAP.heartbeat(1206.0, path).is_empty(): break
		OS.delay_msec(5)
	check(MAP.heartbeat(9000.0, path).is_empty() and MAP._task < 0 and MAP._maps.size() == 2, "two samples a run")

## The process that ends while a reading runs must end normally. The real probe
## is in the tree, as in the game, and the source is long enough to be read.
func closing() -> void:
	var path: String = "user://memory_map_test/long_smaps"
	write(path, mapping("[anon:scudo:primary]", 1, 1).repeat(60000))
	if "--memory-map-quit" in OS.get_cmdline_user_args():
		root.add_child(PROBE.new())
		await process_frame
		MAP.reset_for_tests()
		MAP.heartbeat(61.0, path)
		print("MEMORY_MAP_QUIT running=", MAP._task >= 0 and not WorkerThreadPool.is_task_completed(MAP._task))
		quit(0)
		return
	var output: Array = []
	var code: int = OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", "res://tests/memory_map_report_test.gd", "--", "--memory-map-quit"], output, true)
	check(code == 0 and "MEMORY_MAP_QUIT running=true" in str(output), "closing during a reading ends normally: exit %d" % code)
	MAP.reset_for_tests()
	MAP.heartbeat(61.0, path)
	var started: int = Time.get_ticks_msec()
	MAP.finish()
	check(MAP._task < 0 and MAP._sampled == 0 and MAP._maps.is_empty() and Time.get_ticks_msec() - started < 200, "the reading stops at once: %d ms" % (Time.get_ticks_msec() - started))
	MAP.heartbeat(70.0, "user://memory_map_test/smaps")
	check(MAP._task >= 0, "and is taken again when play goes on")
	MAP.reset_for_tests()

func thread(faults: int, cpu_ms: int, schedstat: bool = true) -> String:
	var folder: String = "user://memory_map_test/thread"
	write(folder + "/stat", "77 (Godot (main) x) S 1 77 0 0 -1 4194560 5000 0 %d 0 %d %d 0 0 20 0 60 0 1 2 3\n" % [faults, cpu_ms / 10, 0])
	if schedstat: write(folder + "/schedstat", "%d 5 6\n" % (cpu_ms * 1000000))
	elif FileAccess.file_exists(folder + "/schedstat"): DirAccess.remove_absolute(folder + "/schedstat")
	return folder

func slow_frames() -> void:
	check(MAP.thread_counters(thread(12, 340)) == PackedInt64Array([12, 340000000]), "faults and CPU time of the thread")
	check(MAP.thread_counters(thread(12, 340, false)) == PackedInt64Array([12, 340000000]), "without schedstat from the 10 ms ticks")
	check(MAP.thread_counters("user://memory_map_test/none").is_empty(), "nothing where the system has none")
	MAP.reset_for_tests()
	MAP.frame(16000, thread(0, 0))
	check(MAP._before.is_empty() and MAP.take_slow().is_empty(), "smooth play reads nothing")
	MAP.frame(80000, thread(100, 100))
	check(MAP.take_slow() == {"slow_unread_n": 1, "slow_unread_ms": 80}, "the first slow frame has no reading before it")
	MAP.reset_for_tests()
	MAP.frame(80000, "user://memory_map_test/none")
	MAP.frame(90000, "user://memory_map_test/none")
	check(MAP.take_slow() == {"slow_unread_n": 2, "slow_unread_ms": 170}, "without the thread's file nothing is judged")
	MAP.reset_for_tests()
	MAP.frame(80000, thread(100, 100), 5000)
	MAP.take_slow()
	MAP.frame(16000, thread(100, 110), 5016)
	MAP.frame(100000, thread(101, 200), 5116)
	MAP.frame(100000, thread(102, 210), 5216)
	MAP.frame(100000, thread(400, 290), 5316)
	check(MAP.take_slow() == {"slow_busy_n": 1, "slow_busy_ms": 100, "slow_waited_n": 1, "slow_waited_ms": 100, "slow_paged_n": 1, "slow_paged_ms": 100}, "computing, waiting and reading memory back are told apart")
	check(MAP.take_slow().is_empty(), "each heartbeat counts its own frames")
	# A fight: slow frames go on. The batch still ends, and the next starts a minute later.
	for turn: int in 200: MAP.frame(100000, thread(400, 300), 5400 + turn * 100)
	var reads: int = MAP._cost[0]
	check(reads == MAP.WATCH_FRAMES + 1 and MAP._watch == 0 and MAP._before.is_empty(), "one batch however long the slow frames last: %d" % reads)
	check(MAP.take_slow().get("slow_skipped_n") == 200 - (reads - 5), "the slow frames after it are counted apart")
	MAP.frame(100000, thread(400, 300), 64999)
	check(MAP._cost[0] == reads, "not again within the minute")
	MAP.frame(100000, thread(400, 300), 65000)
	check(MAP._cost[0] == reads + 1 and MAP._watch == MAP.WATCH_FRAMES, "then one more batch")
	for turn: int in MAP.WATCH_FRAMES: MAP.frame(16000, thread(400, 300), 65016)
	check(MAP._watch == 0, "smooth frames end it as well")
	var totals: Dictionary = MAP.summary()
	check(totals.slow.busy == [1, 100] and totals.slow.waited[0] > 1 and totals.read_cost[0] == MAP._cost[0] and totals.read_cost[2] <= totals.read_cost[1], "the run keeps its totals and what the readings cost")
	# Readings that cost too much end for this run.
	MAP.reset_for_tests()
	for turn: int in MAP.COST_CHECK_READS - 1: MAP._add_cost(1000)
	check(not MAP._stopped, "a few slow readings are not judged yet")
	MAP._add_cost(1000)
	MAP.frame(100000, thread(400, 300), 200000)
	check(MAP._stopped and MAP._cost[0] == MAP.COST_CHECK_READS and MAP.take_slow() == {"slow_skipped_n": 1, "slow_skipped_ms": 100} and MAP.summary().thread_status == "too_slow", "an expensive reading stops for the run")
	MAP.reset_for_tests()
	MAP.frame(80000, thread(100, 100))
	MAP.frame(100000, thread(400, 190))

func report() -> void:
	MAP._maps.append({"at_s": 66, "heap_rss_mb": 300, "heap_swap_mb": 900})
	var cleaned: Dictionary = REPORT.clean_snapshot(JSON.parse_string(JSON.stringify({"session": "s", "memory": MAP.summary()})))
	check(cleaned.get("memory", {}).get("maps") == [{"at_s": 66, "heap_rss_mb": 300, "heap_swap_mb": 900}] and cleaned.memory.slow.paged == [1, 100] and cleaned.memory.loop_is_first == 0, "the exported report carries both: %s" % [cleaned.get("memory")])
	check(REPORT.clean_snapshot({"memory": {"maps": [{"path": "/data/user", "heap_rss_mb": "x"}], "slow": {"other": [1, 2], "paged": ["a", 2]}}}).get("memory") == null, "names and texts from elsewhere are dropped")
	check(not REPORT.clean_snapshot({}).has("memory"), "a run without numbers exports nothing new")

## The phone's path with stand-ins for its Java classes: the engine cannot open
## /proc there, so every number comes through them.
class FakeInfo extends RefCounted:
	var stats: Dictionary = {}
	func getMemoryStat(name: String) -> Variant: return stats.get(name)
class FakeManager extends RefCounted:
	var info: Variant = null
	var pids: Array = []
	func getProcessMemoryInfo(asked: PackedInt32Array) -> Array:
		pids.append_array(asked)
		return [info] if info != null else []
class FakeDebug extends RefCounted:
	var cpu: int = 0
	func getNativeHeapAllocatedSize() -> int: return 900 * 1024 * 1024
	func threadCpuTimeNanos() -> int: return cpu
class FakeFile extends RefCounted:
	var line: String = ""
	var opened: int = 0
	var asked: int = 0
	func RandomAccessFile(_path: String, _mode: String) -> Object:
		opened += 1
		asked += 1
		return self
	func readLine() -> String: return line
	func close() -> void: opened -= 1

func android() -> void:
	var info := FakeInfo.new()
	info.stats = {"summary.native-heap": "409600", "summary.graphics": "204800", "summary.total-swap": "1863680", "summary.code": "x"}
	var manager := FakeManager.new()
	var debug := FakeDebug.new()
	var file := FakeFile.new()
	MAP.reset_for_tests()
	MAP._bridge = {"manager": manager, "debug": debug, "file": file}
	check(MAP.measure_android(MAP._bridge).is_empty() and MAP.summary().get("status") == "no_memory_info", "an empty answer is named")
	manager.info = info
	MAP.heartbeat(61.0, "/none")
	var fields: Dictionary = {}
	for turn: int in 200:
		fields = MAP.heartbeat(66.0, "/none")
		if not fields.is_empty(): break
		OS.delay_msec(5)
	fields.erase("read_ms")
	check(fields == {"native_mb": 400, "graphics_mb": 200, "swap_mb": 1820, "native_alloc_mb": 900} and manager.pids[-1] == OS.get_process_id(), "this process's kinds: %s" % [fields])
	check(not MAP.summary().has("status"), "no reason once there are numbers")
	file.line = "78 (GLThread 90) R 1 77 0 0 -1 4194560 5000 0 7 0 34 0 0 0 20 0 60 0 1 2 3"
	debug.cpu = 340000000
	check(MAP.thread_counters() == PackedInt64Array([7, 340000000]) and MAP._loop_is_first == 0 and file.opened == 0, "faults and CPU time of the loop thread, the file closed")
	file.line = ""
	check(MAP.thread_counters() == PackedInt64Array([-1, 340000000]) and MAP.summary().get("thread_status") == "no_faults", "without the stat line the CPU time still counts")
	check(MAP.judge(100000, PackedInt64Array([-1, 0]), PackedInt64Array([-1, 90000000])) == "busy" and MAP.judge(100000, PackedInt64Array([-1, 0]), PackedInt64Array([400, 9000000])) == "waited", "unknown faults never count as paging")
	MAP.thread_counters()
	check(file.asked == 2, "a refused file is not asked again")
	debug.cpu = 0
	check(MAP.thread_counters().is_empty() and MAP.summary().get("thread_status") == "no_thread_time" and MAP._stopped, "no CPU time, no judgement, with the reason")
	var cleaned: Dictionary = REPORT.clean_snapshot(JSON.parse_string(JSON.stringify({"session": "s", "memory": MAP.summary()})))
	check(cleaned.get("memory", {}).get("thread_status") == "no_thread_time" and int(cleaned.memory.maps[0].native_alloc_mb) == 900, "the exported report keeps numbers and reasons")
	check(not REPORT.clean_snapshot({"memory": {"status": "/data/user/0"}}).has("memory"), "only known reasons are exported")
	MAP.reset_for_tests()
	MAP.heartbeat(61.0, "user://memory_map_test/none")
	check(MAP.summary().get("status") == "no_file", "a missing file is named")
	MAP.reset_for_tests()

## Which windows and buttons took the time, over the whole run.
func ui_actions() -> void:
	const ACTIONS = preload("res://scripts/ui/original_ui/source_action_timing.gd")
	ACTIONS._totals = {}
	ACTIONS._add_total("ui.trace.window.1.shop.open.", 120000)
	ACTIONS._add_total("ui.trace.window.2.shop.open.", 80000)
	ACTIONS._add_total("ui.trace.button.1.card_gacha.retry.", 900000)
	ACTIONS._add_total("", 1)
	check(ACTIONS.summary() == [["button.card_gacha.retry", 1, 900, 900], ["window.shop.open", 2, 200, 120]], "times, total and longest: %s" % [ACTIONS.summary()])
	var cleaned: Dictionary = REPORT.clean_snapshot(JSON.parse_string(JSON.stringify({"session": "s", "ui_actions": ACTIONS.summary()})))
	check(cleaned.get("ui_actions", []).size() == 2 and str(cleaned.ui_actions[1][0]) == "window.shop.open", "the exported report names the windows")
	for index: int in 40: ACTIONS._add_total("ui.trace.window.1.w%d.open." % index, 1000)
	check(ACTIONS.summary().size() == ACTIONS.REPORT_ROWS, "a bounded list")
	ACTIONS._totals = {}

func live() -> void:
	# This system's own files, through the real probe.
	MAP.reset_for_tests()
	if not FileAccess.file_exists("/proc/self/smaps"): return
	var totals: Dictionary = MAP.measure("/proc/self/smaps")
	check(int(totals.get("heap", [0])[0]) > 1000 and totals.has("code"), "the running process: %s" % [totals])
	var probe := PROBE.new()
	root.add_child(probe)
	for turn: int in 3: await process_frame
	check(MAP.thread_counters().size() == 2 and MAP._loop_is_first == 1, "the main thread's counters, here the first thread")
	OS.delay_msec(70)
	await process_frame
	await process_frame
	check(MAP._watch > 0, "a slow frame starts the watch")
	var began: int = Time.get_ticks_usec()
	for turn: int in 100: MAP.thread_counters()
	print("MEMORY_MAP_COST usec per read ", (Time.get_ticks_usec() - began) / 100.0)
	probe.queue_free()
	await process_frame
	# Another thread asks about itself: it computes while this one sleeps, as
	# the phone's loop thread does beside Java's idle first thread.
	var idle: PackedInt64Array = MAP.thread_counters()
	var seen: Array = []
	var other := Thread.new()
	other.start(func() -> void:
		var before: PackedInt64Array = MAP.thread_counters()
		var until: int = Time.get_ticks_msec() + 200
		var sum: float = 0.0
		while Time.get_ticks_msec() < until: sum += sqrt(sum + 1.0)
		var after: PackedInt64Array = MAP.thread_counters()
		seen.append_array([before, after, MAP._loop_is_first, MAP.judge(200000, before, after)]))
	OS.delay_msec(260)
	other.wait_to_finish()
	var first: PackedInt64Array = MAP.thread_counters()
	check(seen[1][1] - seen[0][1] > 60000000, "the asking thread's own CPU time: %d ms" % ((seen[1][1] - seen[0][1]) / 1000000))
	check(first[1] - idle[1] < 60000000, "not the sleeping first thread's: %d ms" % ((first[1] - idle[1]) / 1000000))
	check(seen[2] == 0 and MAP._loop_is_first == 1, "and the record says which thread it was")

func run() -> void:
	if "--memory-map-quit" in OS.get_cmdline_user_args():
		await closing()
		return
	groups()
	sums()
	await closing()
	slow_frames()
	report()
	android()
	ui_actions()
	await live()
	print("MEMORY_MAP_REPORT_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
