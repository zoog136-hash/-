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
	check(MAP.heartbeat(-1.0, path).is_empty() and MAP._task < 0, "nothing is read before its time")
	check(MAP.heartbeat(2.0, path).is_empty() and MAP._task >= 0, "the reading runs on a worker")
	var fields: Dictionary = {}
	for turn: int in 200:
		fields = MAP.heartbeat(4.0, path)
		if not fields.is_empty(): break
		OS.delay_msec(5)
	check(MAP._maps[0].get("names", [])[0] == ["anon.scudo.primary", 1000, 4000] and MAP._maps[0].names.size() == 5 and "libgodot_android.so" in str(MAP._maps[0].names) and not "a folder" in str(MAP._maps[0].names), "the first one names the largest mappings: %s" % [MAP._maps[0].get("names")])
	check(fields.has("read_ms") and fields.get("heap_rss_mb") == 1 and fields.get("heap_swap_mb") == 4 and fields.get("code_rss_mb") == 2, "its numbers come with a later heartbeat: %s" % [fields])
	check(MAP.heartbeat(4.5, path).is_empty() and MAP._task < 0, "once, not every heartbeat")
	for index: int in range(1, MAP.SAMPLE_AT_SECONDS.size()):
		check(MAP.heartbeat(float(MAP.SAMPLE_AT_SECONDS[index]), path).is_empty() and MAP._task >= 0, "again at %d seconds" % MAP.SAMPLE_AT_SECONDS[index])
		finished(path, float(MAP.SAMPLE_AT_SECONDS[index]) + 1.0, {"nodes": 7000 + index, "tex_mb": 300, "map": "aden_world"})
		check(MAP._maps[-1].has("names") == (MAP.SAMPLE_AT_SECONDS[index] in MAP.NAMED_AT_SECONDS), "names at a few of them: %d" % MAP.SAMPLE_AT_SECONDS[index])
	check(MAP.heartbeat(90000.0, path).is_empty() and MAP._task < 0 and MAP._maps.size() == MAP.SAMPLE_AT_SECONDS.size(), "a long run ends its samples: %d" % MAP._maps.size())
	check(MAP._maps[1].get("nodes") == 7001 and MAP._maps[1].get("tex_mb") == 300 and not MAP._maps[1].has("map"), "a row keeps the heartbeat's counts: %s" % [MAP._maps[1]])
	# A device short of memory: one more sample, not close to another one.
	MAP.reset_for_tests()
	MAP.heartbeat(61.0, path)
	finished(path, 66.0, {})
	check(MAP._sampled == MAP.SAMPLE_AT_SECONDS.find(60) + 1 and MAP._maps.size() == 1 and MAP._maps[0].has("names"), "a late start takes one sample for all that are due")
	MAP.note_available(-1)
	MAP.note_available(300 * 1024)
	check(MAP._low == 0, "enough memory, or no number, asks for nothing")
	MAP.note_available(150 * 1024)
	check(MAP.heartbeat(100.0, path).is_empty() and MAP._task < 0, "the system would only repeat its last answer")
	check(MAP.heartbeat(362.0, path).is_empty() and MAP._task >= 0, "short of memory: a sample at once")
	finished(path, 367.0, {})
	check(MAP._maps.size() == 2 and MAP._maps[1].get("low") == 1 and MAP._maps[1].has("names") and MAP._sampled == MAP.SAMPLE_AT_SECONDS.find(60) + 1, "marked, and the planned ones stay: %s" % [MAP._maps])
	MAP.note_available(100 * 1024)
	check(MAP.heartbeat(700.0, path).is_empty() and MAP._task >= 0 and MAP._sampled == MAP.SAMPLE_AT_SECONDS.find(390) + 1, "once a run")
	MAP.reset_for_tests()

## A mapping's name without where it lies, and a long text read in blocks.
func names() -> void:
	for pair: Array in [["[anon:scudo:primary]", "anon.scudo.primary"], ["[anon:stack_and_tls:4711]", "anon.stack_and_tls"], ["/dev/kgsl-3d0", "dev.kgsl-3d0"], ["/data/app/~~a1==/com.x-b2==/lib/arm64/libgodot_android.so", "libgodot_android.so"],
			["/data/user/0/app/files/a b.zip", "a_b.zip"], ["", "none"], ["[heap]", "heap"], ["/memfd:jit-cache (deleted)", "memfd.jit-cache"]]:
		check(MAP.map_name(pair[0]) == pair[1], "%s is %s: %s" % [pair[0], pair[1], MAP.map_name(pair[0])])
	var text: String = ""
	for index: int in 9000: text += mapping("[anon:scudo:secondary]" if index % 3 == 0 else "/data/f%d.bin" % (index % 40), 1, 2)
	var bytes: PackedByteArray = text.to_ascii_buffer()
	var started: int = Time.get_ticks_msec()
	var rows: Array = MAP.named(bytes)
	print("MEMORY_MAP_NAMED ms ", Time.get_ticks_msec() - started, " KB ", bytes.size() / 1024)
	check(rows.size() == MAP.NAMED_ROWS and rows[0] == ["anon.scudo.secondary", 3000, 6000], "added up over all blocks, a bounded list: %s" % [rows[0]])
	var sent: Dictionary = REPORT.clean_snapshot(JSON.parse_string(JSON.stringify({"session": "s", "memory": {"maps": [{"at_s": 5, "names": [["a.so", 5, 6], ["/data/x", 1, 2], ["b", "x", 1]]}]}})))
	check(sent.get("memory", {}).get("maps") == [{"at_s": 5, "names": [["a.so", 5, 6]]}], "plain names and numbers only are exported: %s" % [sent.get("memory")])

func finished(path: String, at: float, counts: Dictionary) -> void:
	if MAP._task < 0: return
	for turn: int in 400:
		if not MAP.heartbeat(at, path, counts).is_empty(): return
		OS.delay_msec(5)

class Build:
	var MANUFACTURER: String = "maker"
	var MODEL: String = "AB-123 x/y"
	var SERIAL: String = "secret"
	var FINGERPRINT: String = "secret"
class Version:
	var SDK_INT: int = 34
class System:
	func sysconf(name: int) -> int: return 16384 if name == 39 else -1
class Constants:
	var _SC_PAGESIZE: int = 39

## The phone's kind, not the phone itself.
func device() -> void:
	var read: Dictionary = MAP.read_device(Build.new(), Version.new(), System.new(), Constants.new())
	check(read == {"maker": "maker", "model": "AB-123_x_y", "sdk": 34, "page_kb": 16}, "model, version and page size only: %s" % [read])
	check(MAP.read_device(null, null, null, null).is_empty(), "a bridge without them reads nothing")
	check(MAP.clean({"device": read.merged({"serial": "secret"})}).get("device") == read, "the exported report keeps those four only")
	check(MAP.clean({"device": {"model": "/data/user/0", "sdk": "x"}}).is_empty(), "no other text in them")

## When the heap grew and what the game was doing.
func heap() -> void:
	MAP.reset_for_tests()
	var held: Array = [100 * 1024]
	MAP._heap_reader = func() -> int: return held[0]
	var note: Callable = func(kb: int, label: String) -> void:
		held[0] = kb
		MAP._heap_at = -MAP.HEAP_MSEC
		MAP.note_heap(label)
	note.call(100 * 1024, "boot")
	note.call(115 * 1024, "boot.small")
	note.call(160 * 1024, "world.ready")
	check(MAP._heap.map(func(row: Array) -> Array: return row.slice(1)) == [["boot", 100], ["world.ready", 160]], "a row where it changed enough: %s" % [MAP._heap])
	held[0] = 900 * 1024
	MAP.note_heap("window.shop")
	check(MAP._heap.size() == 2, "not twice within the interval")
	for index: int in MAP.HEAP_ROWS: note.call((1000 + (index % 2) * 60) * 1024, "play.aden_world")
	var loaded: int = MAP._heap.size()
	check(loaded == MAP.HEAP_LOADING_ROWS, "loading leaves rows for playing")
	MAP._maps.append({"at_s": 0})
	note.call(1200 * 1024, "window.shop")
	note.call(1170 * 1024, "path/with a secret")
	check(MAP._heap.size() == loaded + 2 and MAP._heap[-1].slice(1) == ["other", 1170], "falls count, in the same steps while playing, and only plain names: %s" % [MAP._heap.slice(-2)])
	for index: int in 200: note.call((1000 + (index % 2) * 60) * 1024, "play.aden_world")
	check(MAP._heap.size() == MAP.HEAP_ROWS, "a bounded list")
	var cleaned: Dictionary = REPORT.clean_snapshot(JSON.parse_string(JSON.stringify({"session": "s", "memory": MAP.summary()})))
	check(cleaned.get("memory", {}).get("heap_steps") == MAP._heap and cleaned.memory.heap_cost.size() == 2, "the exported report carries them")
	check(MAP.clean({"heap_steps": [[1, "/data/user/0", 5], ["x", "play", 5], [1, "play"]]}).is_empty(), "nothing else is exported")
	device()
	MAP.reset_for_tests()
	MAP._heap_reader = func() -> int: OS.delay_usec(MAP.COST_LIMIT_USEC * 2); return 0
	for index: int in MAP.COST_CHECK_READS + 5: note.call(1, "boot")
	check(MAP._heap_slow and not MAP._heap_stopped and MAP._heap_cost[0] == MAP.COST_CHECK_READS, "an expensive reading waits for the heartbeat: %s" % [MAP._heap_cost])
	MAP._heap_reader = func() -> int: return 900 * 1024
	MAP._heap_at = Time.get_ticks_msec() - MAP.HEAP_SLOW_MSEC
	MAP.note_heap("play.aden_world")
	check(MAP._heap.size() == 1 and MAP._heap[0].slice(1) == ["play.aden_world", 900], "and goes on to the end of the run: %s" % [MAP._heap])
	MAP.reset_for_tests()
	MAP._heap_reader = func() -> int: OS.delay_usec(MAP.HEAP_STOP_USEC + 500); return 0
	for index: int in MAP.COST_CHECK_READS + 5: note.call(1, "boot")
	check(MAP._heap_stopped and MAP._heap_cost[0] == MAP.COST_CHECK_READS and MAP._heap.is_empty(), "one that costs half a frame stops for the run")
	MAP.reset_for_tests()

## The character list and back: the second world is sampled like the first.
func second_world(path: String) -> void:
	MAP.reset_for_tests()
	for at: float in [0.0, 5.0, 31.0]:
		MAP.heartbeat(at, path)
		finished(path, at + 1.0, {})
	check(MAP._maps.map(func(row: Dictionary) -> int: return row.world) == [1, 1, 1], "the first world's samples")
	MAP.heartbeat(2.0, path)
	finished(path, 3.0, {})
	MAP.heartbeat(61.0, path)
	finished(path, 62.0, {})
	check(MAP._maps.size() == 5 and MAP._maps.slice(3).map(func(row: Dictionary) -> Array: return [row.world, row.at_s]) == [[2, 3], [2, 62]], "the second starts its own: %s" % [MAP._maps.slice(3)])
	check(MAP._maps.all(func(row: Dictionary) -> bool: return row.run_s is int), "with the second of the run")
	var cleaned: Dictionary = REPORT.clean_snapshot(JSON.parse_string(JSON.stringify({"session": "s", "memory": MAP.summary()})))
	check(cleaned.memory.maps.size() == 5 and cleaned.memory.maps[3].world == 2 and cleaned.memory.maps[3].has("run_s"), "and the exported report says which")
	for index: int in 60:
		MAP.heartbeat(10.0, path)
		finished(path, 11.0, {})
		MAP.heartbeat(0.0, path)
		finished(path, 1.0, {})
	check(MAP._maps.size() == MAP.MAX_MAPS and MAP._task < 0, "a bounded number of rows: %d" % MAP._maps.size())
	MAP.reset_for_tests()

## The estimate of a kept table, whole and sampled, and what is exported.
func kept() -> void:
	const KEPT = MAP.KEPT_DATA
	var table: Dictionary = {}
	for id: int in 4000: table[id] = {"ItemClassID": id, "Name": "이름 %d" % id, "rows": [1, 2, 3], "text": "x".repeat(id % 50)}
	var whole: float = KEPT.estimate(table, 0, 1 << 30)
	var sampled: float = 0.0
	var started: int = Time.get_ticks_usec()
	for turn: int in 8: sampled += KEPT.estimate(table, turn) / 8.0
	print("KEPT_ESTIMATE_USEC ", (Time.get_ticks_usec() - started) / 8)
	check(absf(sampled / whole - 1.0) < 0.1, "a sample scales to the whole table: %d of %d KB" % [sampled / 1024.0, whole / 1024.0])
	var before: int = int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var copy: Dictionary = table.duplicate(true)
	var real: int = int(Performance.get_monitor(Performance.MEMORY_STATIC)) - before
	print("KEPT_ESTIMATE_REAL ", real / 1024, " KB, estimated ", int(whole) / 1024, " rows ", copy.size())
	# A field that only points to another table is not counted in each row again.
	var catalog: Dictionary = {}
	for id: int in 2000: catalog["item %d" % id] = {"name": "item %d" % id}
	var rolls: Dictionary = {}
	for id: int in 50: rolls[id] = {"index": catalog, "groups": {id: {"item": catalog["item %d" % id], "variants": [id]}}}
	var fields: Array = KEPT.KEPT["drop_rolls"][2]
	check(KEPT.estimate(rolls) > 50.0 * KEPT.estimate(catalog) * 0.8 and KEPT.estimate(rolls, 0, KEPT.SAMPLES, fields) < 0.1 * KEPT.estimate(catalog) * 50.0, "a shared index counts in its own table only")
	check(KEPT.estimate(rolls, 0, KEPT.SAMPLES, fields) > 50.0 * 300.0, "the rows themselves still count")
	var sources: Array = [{"source": catalog.values(), "size": 2000, "keys": PackedInt64Array(range(2000)), "tail": {}, "misses": {}}]
	var own: float = KEPT.estimate(sources, 0, KEPT.SAMPLES, KEPT.KEPT["item_sources"][2])
	check(own > 16000.0 and own < 20000.0 and KEPT.estimate(sources) > 10.0 * own, "the item index counts its keys, not the catalog it points to")
	var tabs: Dictionary = {}
	for id: int in 2000: tabs["craft %d" % id] = [1, 2, 3]
	own = KEPT.estimate([catalog, 2000, tabs], 0, KEPT.SAMPLES, KEPT.KEPT["craft_tabs"][2])
	check(own > 0.9 * KEPT.estimate(tabs) and own < 1.1 * KEPT.estimate(tabs), "the craft tabs count without the recipe list they point to")
	for name: String in KEPT.KEPT:
		var row: Array = KEPT.KEPT[name]
		check(FileAccess.file_exists(row[0]) and FileAccess.get_file_as_string(row[0]).contains("static var " + str(row[1]) + ":"), name + ": its table exists")
	KEPT._next = 0
	for index: int in KEPT.KEPT.size(): KEPT.step()
	check(KEPT._next == KEPT.KEPT.size(), "one table each heartbeat")
	KEPT._sizes = {"cards": [35000.0 * 1024.0, 1], "drop_rolls": [70000.0 * 1024.0, 1]}
	var sent: Dictionary = MAP.clean({"kept_kb": KEPT.summary() + [["secret", 5], ["cards", "x"]]})
	check(sent.get("kept_kb") == [["drop_rolls", 70000], ["cards", 35000]], "known names and numbers only, the largest first: %s" % [sent])
	KEPT._sizes = {}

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
	func getMemoryInfo(info: Object) -> void: info.stats["summary.native-heap"] = "512000"
	func getNativeHeapFreeSize() -> int: return 50 * 1024 * 1024
	func threadCpuTimeNanos() -> int: return cpu
class FakeFiles extends RefCounted:
	func File(path: String) -> Object: return self if path == "/proc/self/smaps" else null
	func toPath() -> Object: return self
	func readAllBytes(_place: Object) -> PackedByteArray: return "7a10000000-7a10200000 rw-p 00000000 00:00 0    /dev/kgsl-3d0\nRss:    900 kB\nSwap:   8 kB\n".to_ascii_buffer()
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
	var files := FakeFiles.new()
	MAP._bridge = {"manager": manager, "debug": debug, "file": file, "files": files, "path": files}
	check(MAP.measure_android(MAP._bridge).is_empty() and MAP.summary().get("status") == "no_memory_info", "an empty answer is named")
	manager.info = info
	MAP.heartbeat(61.0, "/none")
	var fields: Dictionary = {}
	for turn: int in 200:
		fields = MAP.heartbeat(66.0, "/none")
		if not fields.is_empty(): break
		OS.delay_msec(5)
	fields.erase("read_ms")
	check(MAP._maps[0].get("names") == [["dev.kgsl-3d0", 900, 8]], "the phone's own map: %s" % [MAP._maps[0]])
	check(fields == {"native_mb": 500, "graphics_mb": 200, "swap_mb": 1820, "native_alloc_mb": 900, "native_free_mb": 50} and manager.pids[-1] == OS.get_process_id(), "this process's kinds: %s" % [fields])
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
	names()
	heap()
	second_world("user://memory_map_test/smaps")
	kept()
	await closing()
	slow_frames()
	report()
	android()
	ui_actions()
	await live()
	print("MEMORY_MAP_REPORT_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
