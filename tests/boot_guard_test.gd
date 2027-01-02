extends SceneTree
## boot_guard.gd: after FAILED_STARTS starts in a row that never reached the
## loading screen's ready scene, the derived caches are moved aside before
## anything opens them; saves and installed packs are never touched, and a
## crash the caches do not cause cannot turn every start into a cold rebuild.
const GUARD := preload("res://scripts/boot/boot_guard.gd")
var failures: Array[String] = []
var checks := 0

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		printerr("BOOT_GUARD_FAIL: ", label)

func put(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

## Starts that Android or the user ended do not blame the caches.
func ended_from_outside(bake: String) -> void:
	var rows: Array = []
	var asked: Array = []
	GUARD.exits = func(count: int) -> Array:
		asked.append(count)
		return rows
	var begin := func(list: Array) -> void:
		GUARD.on_finished()
		GUARD.EXIT_TASKS.drain()
		put(bake.path_join("a.bin"), "kept")
		rows.assign(list)
		asked.clear()
	var low: Dictionary = {"reason": 3, "status": 0}
	begin.call([low, low, low, low, low])
	GUARD.on_start(); GUARD.on_start()
	check(asked.is_empty(), "an ordinary start asks Android for nothing")
	var third: Dictionary = GUARD.on_start()
	check(not third.recovered and third.killed == 2 and asked == [2] and FileAccess.file_exists(bake.path_join("a.bin")), "two starts out of memory keep the caches: %s" % [third])
	check(not GUARD.on_start().recovered and not GUARD.on_start().recovered, "so do three and four")
	var sixth: Dictionary = GUARD.on_start()
	check(sixth.recovered and not DirAccess.dir_exists_absolute(bake), "five in a row: a damaged cache can also eat the memory: %s" % [sixth])
	# A crash between them counts, one is not enough.
	begin.call([{"reason": 5, "status": 11}, {"reason": 2, "status": 9}])
	GUARD.on_start(); GUARD.on_start()
	check(not GUARD.on_start().recovered, "one crash and one SIGKILL are not two crashes")
	rows.assign([{"reason": 5, "status": 11}, {"reason": 5, "status": 11}, {"reason": 2, "status": 9}])
	check(GUARD.on_start().recovered, "two crashes among the last starts are")
	begin.call([{"reason": 2, "status": 11}, {"reason": 6, "status": 0}])
	GUARD.on_start(); GUARD.on_start()
	check(GUARD.on_start().recovered, "another signal and a frozen start count as before")
	# Nothing known: as before.
	begin.call([])
	GUARD.on_start(); GUARD.on_start()
	var unknown: Dictionary = GUARD.on_start()
	check(unknown.recovered and unknown.killed == 0, "without Android's list every start counts")
	# The limit of recoveries holds for these, too.
	begin.call([low, low, low, low, low, low])
	var recovered: int = 0
	for turn: int in 30:
		if GUARD.on_start().recovered: recovered += 1
	check(recovered == GUARD.MAX_RECOVERIES, "never more than %d rebuilds: %d" % [GUARD.MAX_RECOVERIES, recovered])
	check(GUARD.summary().keys() == ["unfinished_before", "recoveries", "killed", "recovered"], "the report gets the numbers: %s" % [GUARD.summary()])
	check(GUARD.clean({"unfinished_before": 2.0, "moved": "user://x", "recovered": "yes"}) == {"unfinished_before": 2}, "and nothing else")
	GUARD.exits = Callable()
	GUARD.on_finished()
	GUARD.EXIT_TASKS.drain()

func _initialize() -> void:
	var base := "user://boot_guard_test_" + str(Time.get_ticks_usec())
	GUARD.state_path = base.path_join("guard.json")
	GUARD.caches = [base.path_join("bake"), base.path_join("pages")]
	var bake: String = GUARD.caches[0]
	put(bake.path_join("a.bin"), "old")
	put(bake.path_join("sub/b.bin"), "old")
	put(base.path_join("save.json"), "save")
	put(base.path_join("source523/pack.bin"), "pack")
	check(GUARD.on_start().is_empty(), "editor runs never count")
	OS.set_environment("TWILIGHT_BOOT_GUARD", "1")
	# Two starts that never finish loading: nothing is moved yet.
	check(not GUARD.on_start().recovered and not GUARD.on_start().recovered, "the first two unfinished starts keep the caches")
	check(FileAccess.file_exists(bake.path_join("a.bin")), "caches still in place")
	# The third start moves the caches aside before anything opens them.
	var third: Dictionary = GUARD.on_start()
	check(third.recovered and str(third.moved) == bake, "the third start after two unfinished ones moves the caches aside (%s)" % JSON.stringify(third))
	check(not DirAccess.dir_exists_absolute(bake) and FileAccess.file_exists(bake + GUARD.SUFFIX + "/sub/b.bin"), "moved, not deleted, at start")
	check(FileAccess.file_exists(base.path_join("save.json")) and FileAccess.file_exists(base.path_join("source523/pack.bin")), "saves and installed packs are untouched")
	# Still crashing: one more recovery, then never again until a finished start.
	put(bake.path_join("a.bin"), "rebuilt")
	GUARD.on_start()
	var fifth: Dictionary = GUARD.on_start()
	check(fifth.recovered and not FileAccess.file_exists(bake + GUARD.SUFFIX + "/sub/b.bin") and FileAccess.file_exists(bake + GUARD.SUFFIX + "/a.bin"), "a second recovery replaces the older moved-aside copy")
	put(bake.path_join("a.bin"), "again")
	for n: int in 4: check(not GUARD.on_start().recovered, "no third recovery without a finished start (%d)" % n)
	check(FileAccess.file_exists(bake.path_join("a.bin")), "caches kept once recoveries are spent")
	# A finished start resets the count and deletes the moved-aside copy.
	GUARD.on_finished()
	GUARD.EXIT_TASKS.drain()
	check(not DirAccess.dir_exists_absolute(bake + GUARD.SUFFIX), "the moved-aside copy is deleted after a finished start")
	check(not GUARD.on_start().recovered and not GUARD.on_start().recovered, "the count starts over after a finished start")
	check(GUARD.on_start().recovered, "and a new crash loop is recovered again")
	ended_from_outside(bake)
	OS.set_environment("TWILIGHT_BOOT_GUARD", "")
	GUARD.remove_tree(base)
	check(not DirAccess.dir_exists_absolute(base), "test folder removed")
	var producers := FileAccess.get_file_as_string("res://scripts/resources/current523_bake_producers.gd")
	check(not producers.contains("boot_guard.gd") and not producers.contains("map_usage_pump.gd"), "not a sealed startup-model input")
	print("BOOT_GUARD_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
