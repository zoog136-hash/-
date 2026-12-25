extends SceneTree
## Map time pool after an app that died, or a full disk, in the middle of a
## change (no ZIP needed). Each case starts a new pool, as a restart does:
## - a lock left over (empty, cut short, no owner, dead owner, interrupted
##   reclaim) is taken back once it is old; one just made is not touched;
## - a map without a time limit opens in every case;
## - the remaining time neither grows nor shrinks beyond the real seconds;
## - a ledger that cannot be read is kept and only maps with a limit stay shut.
const POOL = preload("res://scripts/maps/current523_map_time_pool.gd")
const PROFILE: Dictionary = {"source_snapshot":"patch523","ServiceRegionCode":"KR","WorldNo":1}
const GROUP: Dictionary = {"ID":41,"DescID":1,"ContentsResetScheduleTypeID":52,"TimeLimit":3600,"MaxRechargeTime":7200,"StartDateTimeID":0,"EndDateTimeID":0,"ServiceTypeID":13}
const LEFT: int = 1800000
var OWNER: String = POOL.LOCK_PATH.path_join("owner.json")
var HEAD: String = POOL.REGISTRATION_PATH.path_join("head.json")
var GUARD: String = POOL.LOCK_PATH.path_join("reclaim")
var checks: int = 0
var failures: Array[String] = []
var hosts: Array[Node] = []

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("MAP_TIME_LOCK523_FAIL: ", label)
	return condition

func _initialize() -> void: run.call_deferred()

func put(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text); file.close()

func wipe() -> void:
	for folder: String in [GUARD, POOL.LOCK_PATH, POOL.REGISTRATION_PATH]:
		if not DirAccess.dir_exists_absolute(folder): continue
		for name: String in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
		DirAccess.remove_absolute(folder)
	for path: String in [POOL.PATH, POOL.PATH + ".tmp"]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)

func age(path: String, seconds: int) -> void:
	OS.execute("touch", ["-d", "@%d" % (int(Time.get_unix_time_from_system()) - seconds), ProjectSettings.globalize_path(path)])

func restart() -> RefCounted:
	var host := Node.new(); root.add_child(host); hosts.append(host)
	var pool = POOL.new(); pool.configure(host)
	return pool

## A ledger with half of the hour spent and no open lease.
func ledger() -> void:
	wipe()
	var pool = restart()
	pool.prepare([GROUP], PROFILE)
	var state: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(POOL.PATH))
	for scope: Dictionary in state.scopes.values(): scope.groups["41"].remaining_ms = LEFT
	var text: String = JSON.stringify(state, "", true, true)
	put(POOL.PATH, text)
	var head: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HEAD))
	head.state_sha256 = text.sha256_text()
	put(HEAD, JSON.stringify(head, "", true, true))

func owner(pid: int) -> String:
	return JSON.stringify({"pid":pid,"token":"a".repeat(64),"owner_token":"b".repeat(64),"world_id":5}, "", true, true)

## `text` null: the directory without an owner file.
func lock(text: Variant, seconds: int) -> void:
	DirAccess.make_dir_absolute(POOL.LOCK_PATH)
	if text != null: put(OWNER, text); age(OWNER, seconds)
	age(POOL.LOCK_PATH, seconds)

func left(pool: RefCounted) -> int:
	return int(pool.quote([GROUP], PROFILE).get("remaining_ms", -1))

func run() -> void:
	var live: int = OS.create_process("sleep", ["300"])
	var dead: int = OS.create_process("true", [])
	await create_timer(0.3).timeout
	OS.is_process_running(dead)
	var cases: Dictionary = {"empty owner":"", "owner cut short":owner(live).left(40), "no owner file":null, "dead owner":owner(dead), "live owner":owner(live)}
	for name: String in cases:
		# Just made: another process may be in the middle of it.
		ledger(); lock(cases[name], 0)
		var pool = restart()
		var refused: Dictionary = pool.switch_session(7, [GROUP], PROFILE)
		check(not refused.ok and refused.reason in ["map_time_mutex_owner_unconfirmed", "map_time_mutex_held_by_live_process"], "%s, just made: a map with a limit waits: %s" % [name, refused.reason])
		check(DirAccess.dir_exists_absolute(POOL.LOCK_PATH) and (cases[name] == null or FileAccess.get_file_as_string(OWNER) == cases[name]), "%s, just made: the lock is not touched" % name)
		var free: Dictionary = pool.switch_session(4, [], PROFILE)
		check(free.ok and not str(free.get("settlement_deferred", "")).is_empty(), "%s, just made: a map without a limit opens" % name)
		check(left(pool) == LEFT, "%s, just made: the time is unchanged" % name)
		# Left over, also when the clock was set back since.
		for seconds: int in [60, -86400]:
			ledger(); lock(cases[name], seconds)
			pool = restart()
			var opened: Dictionary = pool.switch_session(7, [GROUP], PROFILE)
			check(opened.ok and opened.active and int(opened.remaining_ms) == LEFT, "%s, %d s old: taken back, the time is unchanged: %s %s" % [name, seconds, opened.reason, opened.remaining_ms])
			check(not DirAccess.dir_exists_absolute(POOL.LOCK_PATH), "%s, %d s old: no lock is left" % [name, seconds])
			check(pool.end_session().ok and left(pool) <= LEFT and left(pool) > LEFT - 5000, "%s, %d s old: only real seconds are spent" % [name, seconds])
	OS.kill(live)
	# A reclaim that was interrupted itself.
	for seconds: int in [0, 60]:
		ledger(); lock("", 60)
		DirAccess.make_dir_absolute(GUARD); put(GUARD.path_join("owner.json"), ""); age(GUARD, seconds)
		var pool = restart()
		var opened: Dictionary = pool.switch_session(7, [GROUP], PROFILE)
		check(opened.ok == (seconds > 0), "reclaim %d s old: %s" % [seconds, opened.reason])
		if opened.ok: check(int(opened.remaining_ms) == LEFT and not DirAccess.dir_exists_absolute(POOL.LOCK_PATH), "interrupted reclaim cleaned, time unchanged")
	# The own lock whose owner was cut short is given back in the same run.
	ledger()
	var own = restart()
	check(own._acquire_mutex().ok, "lock taken")
	put(OWNER, "")
	check(own._release_mutex() == OK and not DirAccess.dir_exists_absolute(POOL.LOCK_PATH), "own cut-short lock released")
	# The head of an interrupted change: cut short, or one change ahead.
	ledger()
	var good: String = FileAccess.get_file_as_string(HEAD)
	var ahead: Dictionary = JSON.parse_string(good)
	ahead.revision += 1; ahead.state_sha256 = "c".repeat(64); ahead.clock_highwater_ms += 1000
	var far: Dictionary = ahead.duplicate(); far.revision += 1
	for row: Array in [["empty", "", true], ["cut short", good.left(50), true], ["one ahead", JSON.stringify(ahead), true], ["two ahead", JSON.stringify(far), false]]:
		ledger(); put(HEAD, row[1])
		var pool = restart()
		var opened: Dictionary = pool.switch_session(7, [GROUP], PROFILE)
		check(opened.ok == row[2] and (not opened.ok or int(opened.remaining_ms) == LEFT), "head %s: %s %s" % [row[0], opened.reason, opened.remaining_ms])
		if opened.ok: check(pool.end_session().ok and pool.prepare([GROUP], PROFILE).ok, "head %s: later changes work" % row[0])
	# An open lease of the interrupted run is still charged, not refunded.
	ledger()
	var before = restart()
	check(before.switch_session(7, [GROUP], PROFILE).ok, "lease opened")
	await create_timer(1.2).timeout
	put(HEAD, "")
	var after = restart()
	var settled: Dictionary = after.prepare([GROUP], PROFILE)
	check(settled.ok and int(settled.remaining_ms) <= LEFT - 1000 and int(settled.remaining_ms) > LEFT - 10000, "the open lease is charged: %s" % settled.remaining_ms)
	# The first change of all ended before its ledger was there.
	for text: Variant in [null, "{\"revision\":1}"]:
		wipe(); DirAccess.make_dir_absolute(POOL.REGISTRATION_PATH)
		if text != null: put(HEAD, text)
		var first: Dictionary = restart().prepare([GROUP], PROFILE)
		check(first.ok and int(first.remaining_ms) == 3600000, "first change interrupted (%s): %s" % [text, first.reason])
	# A ledger that is gone or cannot be read is never replaced by a full one.
	for text: Variant in [null, "", "{\"schema\":1"]:
		ledger(); restart().switch_session(7, [GROUP], PROFILE)
		if text == null: DirAccess.remove_absolute(POOL.PATH)
		else: put(POOL.PATH, text)
		var pool = restart()
		var shut: Dictionary = pool.prepare([GROUP], PROFILE)
		check(not shut.ok, "ledger %s: a map with a limit stays shut: %s" % [text, shut.reason])
		check(pool.switch_session(4, [], PROFILE).ok, "ledger %s: a map without a limit opens" % [text])
		check(FileAccess.file_exists(POOL.PATH) == (text != null) and (text == null or FileAccess.get_file_as_string(POOL.PATH) == text), "ledger %s: kept as it is" % [text])
	wipe()
	for host: Node in hosts: host.queue_free()
	print("MAP_TIME_LOCK523_RESULT ", JSON.stringify({"passed":failures.is_empty(), "checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
