extends SceneTree
## Whole-pack seed adoption (current523_seed_adoption.gd): after boot every
## seed of the installed startup pack is copied into the local bake, also the
## ones this run never read, so the next update - even one that cannot open
## the seed (an unsealed build, 523.1380) - finds them under the same key. An
## interrupted run resumes; outcomes are counted for the performance report.
const SEED := preload("res://scripts/boot/startup_bake_pack.gd")
const BAKE := preload("res://scripts/resources/current523_bake_cache.gd")
const ADOPTION := preload("res://scripts/resources/current523_seed_adoption.gd")
const REPORT := preload("res://scripts/boot/performance_report_session.gd")
const PRODUCERS := preload("res://scripts/resources/current523_bake_producers.gd")
var KEY := "d".repeat(64)
var failures: Array[String] = []
var checks := 0

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		printerr("SEED_PACK_ADOPTION_FAIL: ", label)

func _initialize() -> void:
	run.call_deferred()

## Installs one archive holding `name` (stored bytes `stored`, index row `row`)
## and selects it as the installed seed.
func install(base: String, name: String, row: Dictionary, stored: PackedByteArray) -> bool:
	var index := JSON.stringify({"schema": SEED.SCHEMA, "files": {name: row}}).to_utf8_buffer()
	var path := base.path_join(name + ".zip")
	var zip := ZIPPacker.new()
	zip.open(path)
	zip.start_file(SEED.INDEX)
	zip.write_file(index)
	zip.close_file()
	for i: int in ceili(float(stored.size()) / SEED.CHUNK):
		zip.start_file("data/%s/%d" % [name, i])
		zip.write_file(stored.slice(i * SEED.CHUNK, mini((i + 1) * SEED.CHUNK, stored.size())))
		zip.close_file()
	zip.close()
	var archive_sha := FileAccess.get_sha256(path)
	var pin := {"archive_sha256": archive_sha, "index_sha256": SEED._hash(index)}
	var installer := SEED.new()
	if not installer.begin(path, base, pin, archive_sha): return false
	for n: int in range(24):
		if installer.done or not installer.problem.is_empty(): break
		installer.advance()
	installer.close()
	SEED.select(base, SEED._hash(index))
	return installer.done

func local_key(name: String) -> String:
	var meta: Variant = BAKE._meta_value(name)
	return str(meta.get("key", "")) if meta is Dictionary else ""

func adopt() -> void:
	ADOPTION.counts = {}
	ADOPTION.start()
	ADOPTION.wait()
	await process_frame
	await process_frame

func run() -> void:
	var base := "user://seed_pack_adoption_test_" + str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(base)
	# Adoption is opt-in since the game pack (seeds are read in place).
	OS.set_environment(BAKE.ADOPT_ENV, "1")
	# 1. A seed nobody read is copied after boot, exactly.
	var unread_value := {"unread": "u".repeat(SEED.CHUNK + 5)}
	var unread := var_to_bytes(unread_value)
	BAKE.clear("pack_unread")
	check(install(base, "pack_unread", {"key": KEY, "sha256": SEED._hash(unread), "bytes": unread.size()}, unread), "unread seed installed")
	check(ADOPTION.candidates().size() == 1 and ADOPTION.candidates()[0].name == "pack_unread", "the installed pack's seed is a candidate")
	await adopt()
	check(local_key("pack_unread") == KEY and FileAccess.get_sha256(BAKE.data_path("pack_unread")) == SEED._hash(unread), "a seed nobody read is adopted under its key")
	var counts: Dictionary = ADOPTION.summary()
	check(int(counts.get("seeds", 0)) == 1 and int(counts.get("queued", 0)) == 1 and int(counts.get("ok", 0)) == 1, "seeds/queued/ok are counted (%s)" % JSON.stringify(counts))
	# 2. The next start resumes: a bake already local under the seed's key is skipped.
	await adopt()
	counts = ADOPTION.summary()
	check(int(counts.get("local", 0)) == 1 and int(counts.get("queued", -1)) == 0 and not counts.has("ok"), "an adopted seed is not copied again (%s)" % JSON.stringify(counts))
	SEED.select("", "")
	check(BAKE.read("pack_unread", KEY) == unread_value, "without the seed (unsealed build) the local copy serves the same key")
	# 3. A seed the run read is left to the cache's own adoption (never copied twice).
	var read_value := {"read": "r".repeat(4096)}
	var read_bytes := var_to_bytes(read_value)
	BAKE.clear("pack_read")
	check(install(base, "pack_read", {"key": KEY, "sha256": SEED._hash(read_bytes), "bytes": read_bytes.size()}, read_bytes), "read seed installed")
	check(BAKE.read("pack_read", KEY) == read_value, "read seed served")
	await adopt()
	counts = ADOPTION.summary()
	check(local_key("pack_read") == KEY and int(counts.get("by_cache", 0)) == 1 and not counts.has("ok"), "the cache copies a seed it served; the pack pass does not (%s)" % JSON.stringify(counts))
	# 4. A damaged seed is not adopted; the older local generation stays.
	var bad := var_to_bytes({"bad": "b".repeat(4096)})
	BAKE.clear("pack_bad")
	check(BAKE.write("pack_bad", "e".repeat(64), {"older": true}), "older local generation present")
	check(install(base, "pack_bad", {"key": KEY, "sha256": SEED._hash(bad), "bytes": bad.size()}, bad), "bad seed installed")
	var damaged := FileAccess.open(SEED.entry("pack_bad", KEY).path, FileAccess.READ_WRITE)
	damaged.store_8(0xff)
	damaged.close()
	await adopt()
	counts = ADOPTION.summary()
	check(local_key("pack_bad") == "e".repeat(64) and BAKE.read("pack_bad", "e".repeat(64)) == {"older": true}, "a damaged seed is not adopted, the older local bake is kept")
	check(int(counts.get("verify_fail", 0)) == 1, "the failure is counted by reason (%s)" % JSON.stringify(counts))
	check(not FileAccess.file_exists(BAKE._data("pack_bad") + ".adopt.part"), "a failed copy leaves no part file")
	# 4b. An entry carried from an earlier build's installation (unsealed OTA)
	# is never copied over the bake this build rebuilt under its own key.
	var older := var_to_bytes({"carried": "c".repeat(4096)})
	var current := "f".repeat(64)
	BAKE.clear("pack_carried")
	check(install(base, "pack_carried", {"key": KEY, "sha256": SEED._hash(older), "bytes": older.size()}, older), "carried seed installed")
	# As startup_bake_carry.gd offers it: the earlier installation's row.
	var carried_entry: Dictionary = SEED.entry("pack_carried", KEY)
	check(not carried_entry.is_empty(), "carried seed readable")
	SEED._prepared_files["pack_carried"] = {"meta": carried_entry.get("meta", {}), "path": str(carried_entry.get("path", "")), "carried": true}
	check(BAKE.write("pack_carried", current, {"rebuilt": true}), "this build's local generation present")
	check(ADOPTION.candidates().filter(func(row: Dictionary) -> bool: return row.name == "pack_carried").is_empty(), "a carried entry is not a candidate")
	await adopt()
	check(local_key("pack_carried") == current and BAKE.read("pack_carried", current) == {"rebuilt": true}, "the rebuilt local bake keeps this build's key")
	check(not ADOPTION.summary().has("ok"), "nothing is copied (%s)" % JSON.stringify(ADOPTION.summary()))
	SEED._prepared_files.erase("pack_carried")
	SEED.select("", "")
	# 5. Turned off with the cache's adoption.
	OS.set_environment(BAKE.ADOPT_ENV, "0")
	var off := var_to_bytes({"off": 1})
	BAKE.clear("pack_off")
	check(install(base, "pack_off", {"key": KEY, "sha256": SEED._hash(off), "bytes": off.size()}, off), "off seed installed")
	await adopt()
	check(local_key("pack_off").is_empty() and ADOPTION.summary().is_empty(), "TWILIGHT_SEED_ADOPT=0 copies nothing")
	OS.set_environment(BAKE.ADOPT_ENV, "")
	SEED.select("", "")
	# 6. The performance report keeps the counts and nothing else.
	var boot: Dictionary = REPORT._boot({"adopt": {"seeds": 640, "local": 600, "queued": 40, "ok": 38, "no_space": 2, "path": "/secret"}})
	check(boot.get("adopt") == {"seeds": 640, "local": 600, "queued": 40, "ok": 38, "no_space": 2}, "report keeps adoption counts only (%s)" % JSON.stringify(boot.get("adopt")))
	# 7. Not a bake key input: changing this pass never re-bakes a sealed model.
	for producer: String in PRODUCERS.PRODUCERS:
		check(not (PRODUCERS.PRODUCERS[producer].files as Array).has(ADOPTION.SELF), producer + " does not depend on the pack adoption")
	for name: String in ["pack_unread", "pack_read", "pack_bad", "pack_carried", "pack_off"]: BAKE.clear(name)
	print("SEED_PACK_ADOPTION_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
