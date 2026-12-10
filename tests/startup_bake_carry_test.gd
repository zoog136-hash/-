extends SceneTree
## An unsealed development OTA (startup receipt "{}") keeps installed startup
## entries whose producer key is unchanged; everything else is a normal miss.
const SEED := preload("res://scripts/boot/startup_bake_pack.gd")
const CARRY := preload("res://scripts/boot/startup_bake_carry.gd")
const BAKE := preload("res://scripts/resources/current523_bake_cache.gd")
var KEY := "a".repeat(64)
var SOURCE := "1".repeat(64)
var failures: Array[String] = []
var checks := 0

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition: failures.append(label)

## Installs one ZIP through the game's own installer, as the phone did.
func install(base: String, label: String, entries: Dictionary) -> String:
	var files := {}
	var payloads := {}
	for name: String in entries:
		var payload := var_to_bytes(entries[name])
		payloads[name] = payload
		files[name] = {"key": KEY, "sha256": SEED._hash(payload), "bytes": payload.size()}
	var index := JSON.stringify({"schema": SEED.SCHEMA, "files": files}).to_utf8_buffer()
	var path := base.path_join(label + ".zip")
	var zip := ZIPPacker.new()
	zip.open(path)
	zip.start_file(SEED.INDEX)
	zip.write_file(index)
	zip.close_file()
	for name: String in payloads:
		zip.start_file("data/%s/0" % name)
		zip.write_file(payloads[name])
		zip.close_file()
	zip.close()
	var sha := FileAccess.get_sha256(path)
	var pin := {"archive_sha256": sha, "index_sha256": SEED._hash(index), "archive_bytes": FileAccess.get_size(path)}
	var installer := SEED.new()
	check(installer.begin(path, base, pin, sha), "fixture ZIP opens " + label)
	for step: int in 16:
		if installer.done or not installer.problem.is_empty(): break
		installer.advance()
	installer.close()
	check(installer.done and installer.problem.is_empty(), "fixture ZIP installs " + label)
	DirAccess.remove_absolute(path)
	return SEED._hash(index)

func mount_receipt(base: String, document: Dictionary, label: String) -> bool:
	var path := base.path_join(label + ".json")
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null or not out.store_string(JSON.stringify(document)): return false
	out.close()
	var pack := PCKPacker.new()
	var target := base.path_join(label + ".pck")
	return pack.pck_start(target) == OK and pack.add_file(SEED.BUILD_PIN_PATH, path) == OK \
		and pack.flush() == OK and ProjectSettings.load_resource_pack(target)

func files_in(directory: String) -> int:
	var count := 0
	var dir := DirAccess.open(directory)
	if dir == null: return 0
	count += dir.get_files().size()
	for child: String in dir.get_directories(): count += files_in(directory.path_join(child))
	return count

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var base := "user://startup_carry_test_" + str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(base)
	var entries := {"carry_alpha": {"id": 1}, "carry_beta": {"id": 2}}
	var index := install(base, "previous_build", entries)
	# A half-installed index (no index file) and a foreign folder are ignored.
	DirAccess.make_dir_recursive_absolute(base.path_join(SEED.FOLDER).path_join("b".repeat(64)))
	DirAccess.make_dir_recursive_absolute(base.path_join(SEED.FOLDER).path_join("not_an_index"))
	var tampered := base.path_join(SEED.FOLDER).path_join("c".repeat(64))
	DirAccess.make_dir_recursive_absolute(tampered)
	DirAccess.copy_absolute(base.path_join(SEED.FOLDER).path_join(index).path_join(SEED.INDEX), tampered.path_join(SEED.INDEX))

	check(mount_receipt(base, {}, "unsealed_ota"), "unsealed OTA receipt mounted")
	check(CARRY.plain_receipt(), "an empty receipt is recognised")
	SEED.select(base, "", SOURCE)
	check(BAKE.read("carry_alpha", KEY) == null, "startup_bake_pack alone still authorizes nothing for a plain OTA")
	var before := files_in(base)
	check(CARRY.carry(base) == entries.size(), "only the verified installed index is offered")
	check(BAKE.read("carry_alpha", KEY) == entries.carry_alpha and BAKE.read("carry_beta", KEY) == entries.carry_beta,
		"unchanged producer keys read the installed startup data")
	check(BAKE.read("carry_alpha", "d".repeat(64)) == null, "a changed producer key is an ordinary miss")
	check(not (SEED as Script).get_script_method_list().any(func(m: Dictionary) -> bool: return m.name == "pending_downloads"), "no startup download is offered")
	var path := BAKE.verified_file("carry_beta", KEY)
	check(path.begins_with(base.path_join(SEED.FOLDER).path_join(index)), "reads come from the installed index")
	var damaged := FileAccess.open(path, FileAccess.READ_WRITE)
	damaged.store_8(0xff)
	damaged.close()
	check(BAKE.read("carry_beta", KEY) == null, "damaged installed bytes are refused")
	check(BAKE.write("carry_beta", KEY, {"rebuilt": true}) and BAKE.read("carry_beta", KEY) == {"rebuilt": true},
		"the device rebuilds a refused entry into its own cache")
	check(BAKE.write("carry_alpha", KEY, {"local": true}) and BAKE.read("carry_alpha", KEY) == {"local": true},
		"the device's own cache keeps priority")
	check(files_in(base) == before, "carrying deletes and installs nothing")
	BAKE.clear("carry_alpha")
	BAKE.clear("carry_beta")

	SEED.select(base, "", SOURCE)
	check(CARRY.carry("") == 0, "no pack selected, nothing carried")
	var receipt := {"schema": SEED.BUILD_PIN_SCHEMA, "source": SOURCE, "archives": [
		{"archive_sha256": "e".repeat(64), "index_sha256": "f".repeat(64), "archive_bytes": 10}]}
	check(mount_receipt(base, receipt, "sealed_build"), "build receipt mounted")
	SEED.select(base, "", SOURCE)
	check(not CARRY.plain_receipt() and CARRY.carry(base) == 0, "a build with a receipt keeps its own authorization")
	check(BAKE.read("carry_alpha", KEY) == null, "a sealed build does not read unpinned installed data")
	print("STARTUP_BAKE_CARRY_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
