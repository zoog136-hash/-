extends RefCounted
## Copies EVERY seed of the installed startup pack into the local bake after
## boot, not only the ones this run read (current523_bake_cache.gd adopts
## those). A bake first read later - a window opened afterwards, or the next
## update's first boot - is then already local, so an update that cannot open
## the seed (an unsealed build: 523.1380 rebuilt 36 bakes cold) still finds
## it under the same key.
##
## Seeds read during boot keep their place in the bake cache's own queue;
## the rest follow smallest first, so a short session copies as many as it
## can. Each copy is published on its own through the cache's atomic
## generation swap, so an interrupted run resumes where it stopped: the next
## start skips every bake already local under the seed's key.
##
## This file is deliberately not part of any bake key: the bake cache, the
## startup pack and the boot log are inputs of the sealed models' keys, so the
## whole-pack pass lives here and only reads their state.
## Off unless TWILIGHT_SEED_ADOPT=1, like the cache's own adoption: the game
## pack's seeds are read where they are installed.
const BAKE := preload("res://scripts/resources/current523_bake_cache.gd")
const SEEDS := preload("res://scripts/boot/startup_bake_pack.gd")
const SELF := "res://scripts/resources/current523_seed_adoption.gd"
## Background copy during play: storage is left to the game between files.
const PAUSE_MSEC := 20
const REASONS: PackedStringArray = ["ok", "present", "no_space", "copy_fail", "verify_fail",
	"seed_open_fail", "seed_meta", "open_fail", "publish_fail", "other"]

static var _mutex: Mutex = Mutex.new()
static var _candidates: Array[Dictionary] = []
static var _running: bool = false
static var _task: int = -1
## {seeds, local, queued, by_cache (the cache copies it), <reason>: count}
## of this process.
static var counts: Dictionary = {}

## After boot (world.gd): the cache's adoption of the bakes read so far,
## then this pass over the rest of the installed pack.
static func start() -> void:
	BAKE.start_seed_adoption()
	if not BAKE.adoption_enabled(): return
	# In-memory index rows only; the worker reads the local pointers.
	var found: Array[Dictionary] = candidates()
	_mutex.lock()
	_candidates.append_array(found)
	var begin: bool = not _running and not _candidates.is_empty()
	if begin: _running = true
	_mutex.unlock()
	if begin: _task = WorkerThreadPool.add_task(Callable(load(SELF), "_worker"), false, "seed adoption (pack)")

## Tests and shutdown: waits for the copies (published on later idle frames).
static func wait() -> void:
	BAKE.wait_seed_adoption()
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

## Every seed the installed pack serves under a key it states itself, with
## the entry the cache would read: [{name, key, bytes, entry}], smallest
## first. A seed that only a reuse proof maps to another key is left to its
## reader (the cache adopts it when it is read).
##
## Entries carried from an earlier build's installation (startup_bake_carry.gd,
## an unsealed OTA) are never candidates: they are offered for exact-key reads
## only, and their key is the earlier build's. Copying them replaced the bakes
## this build had just rebuilt under its own key with the older generation, so
## every later start missed them again (key_changed) and rebuilt them cold
## (523.1433: 372 copies, then 353 misses on the next boot). A carried entry
## whose key is still current is read, and then adopted, by the cache itself.
static func candidates() -> Array[Dictionary]:
	var keys: Dictionary = {}
	var carried: Dictionary = {}
	for name: String in SEEDS._prepared_files:
		var prepared: Dictionary = SEEDS._prepared_files[name]
		if bool(prepared.get("carried", false)): carried[name] = true
		else: keys[name] = str(prepared.meta.key)
	for name: String in SEEDS._installed_reuse:
		if not keys.has(name) and not carried.has(name): keys[name] = str(SEEDS._installed_reuse[name].key)
	if not SEEDS._root.is_empty():
		for name: String in SEEDS._files:
			if not keys.has(name) and not carried.has(name) and SEEDS._files[name] is Dictionary: keys[name] = str(SEEDS._files[name].key)
	var found: Array[Dictionary] = []
	for name: String in keys:
		var key: String = keys[name]
		if key.length() != 64: continue
		var entry: Dictionary = SEEDS.entry(name, key)
		if entry.is_empty() or bool(entry.get("reused", false)): continue
		found.append({"name": name, "key": key, "bytes": int(entry.meta.get("bytes", 0)), "entry": entry})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.bytes) < int(b.bytes) or (int(a.bytes) == int(b.bytes) and str(a.name) < str(b.name)))
	return found

static func _local(name: String, key: String) -> bool:
	var meta: Variant = BAKE._meta_value(name)
	return meta is Dictionary and meta.get("schema") == BAKE.SCHEMA and meta.get("key") == key and not BAKE._data_for(name, meta).is_empty()

## Claims `name|key` in the cache's own adoption ledger, so the two never copy
## the same bake: false when the cache has it queued or has taken it already.
static func _claim(name: String, key: String) -> bool:
	var tag: String = name + "|" + key
	BAKE._adopt_mutex.lock()
	var free: bool = not BAKE._adopt_done.has(tag) and not BAKE._adopt_queue.has(name)
	if free: BAKE._adopt_done[tag] = true
	BAKE._adopt_mutex.unlock()
	return free

static func _count(key: String, amount: int = 1) -> void:
	_mutex.lock()
	counts[key] = int(counts.get(key, 0)) + amount
	_mutex.unlock()

static func summary() -> Dictionary:
	_mutex.lock()
	var result: Dictionary = counts.duplicate()
	_mutex.unlock()
	return result

## Worker thread: file I/O only; each finished copy is published on the main
## thread (the cache's writers run there).
static func _worker() -> void:
	while true:
		_mutex.lock()
		if _candidates.is_empty():
			_running = false
			_mutex.unlock()
			return
		var rows: Array[Dictionary] = _candidates
		_candidates = []
		_mutex.unlock()
		var local: int = 0
		var queued: Array[Dictionary] = []
		for row: Dictionary in rows:
			if _local(row.name, row.key): local += 1
			else: queued.append(row)
		_count("seeds", rows.size())
		_count("local", local)
		_count("queued", queued.size())
		for row: Dictionary in queued:
			if not _claim(row.name, row.key):
				_count("by_cache")
				continue
			var meta: Dictionary = row.entry.meta
			var job := {"key": row.key, "path": str(row.entry.path), "sha256": str(meta.get("sha256", "")),
				"bytes": int(meta.get("bytes", -1)), "compact": BAKE._compact(row.entry)}
			var result: Dictionary = BAKE._adopt_copy(row.name, job)
			Callable(load(SELF), "_publish").call_deferred(row.name, job, result)
			OS.delay_msec(PAUSE_MSEC)

## Main thread: the cache's atomic publish, unless a writer stored this key meanwhile.
static func _publish(name: String, job: Dictionary, result: Dictionary) -> void:
	if not result.has("part"):
		var reason: String = str(result.get("reason", "other"))
		_count(reason if REASONS.has(reason) else "other")
		BAKE.LOG.io(name, "adopt", reason, {"bytes": int(job.bytes)})
		return
	if _local(name, job.key):
		DirAccess.remove_absolute(result.part)
		_count("present")
		return
	var published: bool = BAKE._publish(name, job.key, result.part, "adopt", int(job.bytes), str(job.sha256), true)
	_count("ok" if published else "publish_fail")
