extends SceneTree
## Seed adoption (current523_bake_cache.gd): a bake served from the installed
## startup seed is copied into the local bake under the reader's key after
## boot, so the next build without the seed proof still finds it.
##   godot --headless --path <repo> --script res://tests/startup_seed_adoption_test.gd
const SEED := preload("res://scripts/boot/startup_bake_pack.gd")
const BAKE := preload("res://scripts/resources/current523_bake_cache.gd")
var KEY := "a".repeat(64)
var failures: Array[String] = []
var checks := 0

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition: failures.append(label)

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
	BAKE.start_seed_adoption()
	BAKE.wait_seed_adoption()
	await process_frame
	await process_frame

func run() -> void:
	var base := "user://seed_adoption_test_" + str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(base)
	OS.set_environment(BAKE.ADOPT_ENV, "1")
	# 1. Plain seed: copied only after start_seed_adoption(), then read locally
	#    when no seed is selected (the next ordinary OTA).
	var plain_value := {"plain": "x".repeat(SEED.CHUNK + 17)}
	var plain := var_to_bytes(plain_value)
	BAKE.clear("adopt_plain")
	check(install(base, "adopt_plain", {"key": KEY, "sha256": SEED._hash(plain), "bytes": plain.size()}, plain), "plain seed installed")
	check(BAKE.read("adopt_plain", KEY) == plain_value, "plain seed served")
	await process_frame
	check(local_key("adopt_plain").is_empty(), "nothing is copied before boot is done")
	await adopt()
	check(local_key("adopt_plain") == KEY, "seed hit adopted under the reader's key")
	var local_path := BAKE.data_path("adopt_plain")
	check(local_path.begins_with(BAKE.ROOT) and FileAccess.get_sha256(local_path) == SEED._hash(plain), "local copy holds the exact payload")
	SEED.select("", "")
	check(BAKE.read("adopt_plain", KEY) == plain_value, "without the seed the local copy serves the same key")
	check(BAKE.read("adopt_plain", "b".repeat(64)) == null, "a different key still misses")
	# 2. Compact (zstd) seed: stored decompressed and verified against the payload SHA.
	var compact_value := {"compact": "DATA".repeat(SEED.CHUNK)}
	var canonical := var_to_bytes(compact_value)
	var zpath := base.path_join("compact-input.bin")
	var stream := FileAccess.open_compressed(zpath, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	stream.store_buffer(canonical)
	stream.close()
	var stored := FileAccess.get_file_as_bytes(zpath)
	BAKE.clear("adopt_compact")
	check(install(base, "adopt_compact", {"key": KEY, "sha256": SEED._hash(canonical), "bytes": canonical.size(),
		"encoding": SEED.COMPACT, "stored_bytes": stored.size(), "stored_sha256": SEED._hash(stored)}, stored), "compact seed installed")
	check(BAKE.read("adopt_compact", KEY) == compact_value, "compact seed served")
	await adopt()
	check(local_key("adopt_compact") == KEY and FileAccess.get_sha256(BAKE.data_path("adopt_compact")) == SEED._hash(canonical), "compact seed adopted decompressed")
	SEED.select("", "")
	check(BAKE.read("adopt_compact", KEY) == compact_value, "local reader serves the adopted compact payload")
	# 3. A damaged seed is never adopted; the local state stays as it was.
	var bad_value := {"bad": "y".repeat(4096)}
	var bad := var_to_bytes(bad_value)
	BAKE.clear("adopt_bad")
	check(BAKE.write("adopt_bad", "c".repeat(64), {"older": true}), "older local generation present")
	check(install(base, "adopt_bad", {"key": KEY, "sha256": SEED._hash(bad), "bytes": bad.size()}, bad), "seed installed")
	var member: String = SEED.entry("adopt_bad", KEY).path
	var damaged := FileAccess.open(member, FileAccess.READ_WRITE)
	damaged.store_8(0xff)
	damaged.close()
	check(BAKE.read("adopt_bad", KEY) == null, "damaged seed refused by the reader")
	await adopt()
	check(local_key("adopt_bad") == "c".repeat(64) and BAKE.read("adopt_bad", "c".repeat(64)) == {"older": true}, "damaged seed not adopted, older local kept")
	check(not FileAccess.file_exists(BAKE._data("adopt_bad") + ".adopt.part"), "failed copy leaves no part file")
	# 4. A writer that stored the same key first wins; adoption does not replace it.
	var mine := var_to_bytes({"seed": 1})
	BAKE.clear("adopt_race")
	check(install(base, "adopt_race", {"key": KEY, "sha256": SEED._hash(mine), "bytes": mine.size()}, mine), "race seed installed")
	check(BAKE.read("adopt_race", KEY) == {"seed": 1}, "race seed served")
	check(BAKE.write("adopt_race", KEY, {"seed": 1}), "writer stores the key first")
	var before: Variant = BAKE._meta_value("adopt_race")
	await adopt()
	check(BAKE._meta_value("adopt_race") == before, "existing local generation of the key is kept")
	# 5. Turned off by the environment.
	OS.set_environment(BAKE.ADOPT_ENV, "0")
	var off := var_to_bytes({"off": 1})
	BAKE.clear("adopt_off")
	check(install(base, "adopt_off", {"key": KEY, "sha256": SEED._hash(off), "bytes": off.size()}, off), "off seed installed")
	check(BAKE.read("adopt_off", KEY) == {"off": 1}, "off seed served")
	await adopt()
	check(local_key("adopt_off").is_empty(), "TWILIGHT_SEED_ADOPT=0 copies nothing")
	# 6. The default since the game pack: seeds are read in place, never copied.
	OS.set_environment(BAKE.ADOPT_ENV, "")
	BAKE.clear("adopt_off")
	check(BAKE.read("adopt_off", KEY) == {"off": 1}, "default: seed served in place")
	await adopt()
	check(local_key("adopt_off").is_empty(), "default: no second copy of a seed")
	OS.set_environment(BAKE.ADOPT_ENV, "1")
	SEED.select("", "")
	for name: String in ["adopt_plain", "adopt_compact", "adopt_bad", "adopt_race", "adopt_off"]: BAKE.clear(name)
	print("STARTUP_SEED_ADOPTION_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
