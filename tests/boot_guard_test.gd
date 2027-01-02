extends SceneTree
## boot_guard.gd: after FAILED_STARTS starts in a row that never reached the
## loading screen's ready scene, the derived caches are moved aside before
## anything opens them; saves and installed packs are never touched, and a
## crash the caches do not cause cannot turn every start into a cold rebuild.
const GUARD := preload("res://scripts/boot/boot_guard.gd")
const EXITS := preload("res://scripts/boot/boot_guard_exits.gd")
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
	var asked: Array = []
	# The guard's own look first, then the second one after the update's mount.
	var start := func(rows: Array) -> Dictionary:
		GUARD.on_start()
		EXITS.review(func(count: int) -> Array:
			asked.append(count)
			return rows)
		return GUARD.started
	var begin := func() -> void:
		GUARD.on_finished()
		GUARD.EXIT_TASKS.drain()
		put(bake.path_join("a.bin"), "kept")
		asked.clear()
	var file: String = bake.path_join("a.bin")
	var low: Dictionary = {"reason": 3, "status": 0}
	begin.call()
	start.call([low]); start.call([low, low])
	check(asked.is_empty(), "an ordinary start asks Android for nothing")
	var third: Dictionary = start.call([low, low])
	check(third.killed == 2 and third.put_back == 1 and asked == [2] and FileAccess.get_file_as_string(file) == "kept" and not DirAccess.dir_exists_absolute(bake + GUARD.SUFFIX), "two starts out of memory keep the caches: %s" % [third])
	start.call([low, low])
	check(FileAccess.file_exists(file), "so does the fourth")
	var fifth: Dictionary = start.call([low, low])
	check(fifth.recovered and not fifth.has("put_back") and not DirAccess.dir_exists_absolute(bake), "then the recovery stands: a damaged cache can also eat the memory: %s" % [fifth])
	var ends: Dictionary = {
		"a crash and a SIGKILL are not two crashes": [[{"reason": 5, "status": 11}, {"reason": 2, "status": 9}], true],
		"two crashes are": [[{"reason": 5, "status": 11}, {"reason": 4, "status": 0}, low], false],
		"another signal and a frozen start count": [[{"reason": 2, "status": 11}, {"reason": 6, "status": 0}], false],
		"without Android's list every start counts": [[], false]}
	for label: String in ends:
		begin.call()
		start.call([]); start.call([])
		start.call(ends[label][0])
		check(FileAccess.file_exists(file) == ends[label][1], label)
	# A cache made since is never replaced.
	begin.call()
	GUARD.on_start(); GUARD.on_start(); GUARD.on_start()
	put(file, "new")
	EXITS.review(func(_count: int) -> Array: return [low, low])
	check(FileAccess.get_file_as_string(file) == "new" and GUARD.started.put_back == 0, "a new cache stays")
	check(EXITS.summary() == {"unfinished_before": 2, "recoveries": 1, "killed": 2, "put_back": 0, "recovered": true}, "the report gets the numbers: %s" % [EXITS.summary()])
	check(EXITS.clean({"unfinished_before": 2.0, "moved": "user://x", "recovered": "yes"}) == {"unfinished_before": 2}, "and nothing else")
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
