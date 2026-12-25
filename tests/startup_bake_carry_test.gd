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

## A sealed OTA (accepted receipt) that starts before its own startup add-on is
## installed: 523.2064 on a phone with only the previous add-on.
func sealed_ota_without_its_addon() -> void:
	var base := "user://startup_carry_sealed_" + str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(base)
	install(base, "previous_addon", {"sealed_lobby": {"from": "previous"}, "sealed_rules": {"from": "previous"}})
	# The new add-on is built elsewhere first, to know its index.
	var elsewhere := base.path_join("elsewhere")
	DirAccess.make_dir_recursive_absolute(elsewhere)
	var fresh := {"sealed_lobby": {"from": "own"}, "sealed_rules": {"from": "own"}}
	var own := install(elsewhere, "own_addon", fresh)
	var new_key := "9".repeat(64)
	var rows := {}
	var metas: Dictionary = SEED._read_index(elsewhere.path_join(SEED.FOLDER).path_join(own), own)
	for name: String in metas:
		rows[name] = {"previous_key": KEY, "key": new_key if name == "sealed_rules" else KEY,
			"sha256": metas[name].sha256, "bytes": metas[name].bytes}
	var published := {"source": SOURCE, "tag": "startup-523.1", "pins": [{"index_sha256": own}], "indexes": {own: rows}}
	SEED.select(base, "", SOURCE)
	SEED._published = published
	SEED.refresh_published(base)
	check(BAKE.read("sealed_lobby", KEY) == null, "without its add-on a sealed build has no entry of its own")
	check(not CARRY.sealed_complete() and CARRY.carry(base) == 2 and CARRY.awaiting_addon, "the previous add-on's entries are offered and the add-on is asked for")
	check(BAKE.read("sealed_lobby", KEY) == {"from": "previous"}, "an unchanged key reads the previous add-on")
	check(BAKE.read("sealed_rules", new_key) == null, "a changed key is still a miss")

	var stored := BAKE.verified_file("sealed_lobby", KEY)
	check(stored.begins_with(base), "the carried entry is read from the previous add-on")
	var damaged := FileAccess.open(stored, FileAccess.READ_WRITE)
	damaged.store_8(0xff)
	damaged.close()
	check(BAKE.read("sealed_lobby", KEY) == null, "a damaged carried entry is refused")

	check(install(base, "own_addon", fresh) == own, "the build's own add-on installs")
	SEED.select(base, "", SOURCE)
	SEED._published = published
	SEED.refresh_published(base)
	check(CARRY.sealed_complete() and CARRY.carry(base) == 0 and not CARRY.awaiting_addon, "with its own add-on nothing is carried or asked for")
	check(BAKE.read("sealed_lobby", KEY) == {"from": "own"} and BAKE.read("sealed_rules", new_key) == {"from": "own"},
		"the build reads its own add-on")
	SEED.select("", "")

## A full add-on made as "base seed + changes" is unpacked in the order of its
## folder names, so the base can be the younger folder. An update that starts
## before its own add-on must still be offered the changed entries, not the
## base's old ones of the same name.
func changes_unpacked_before_their_base() -> void:
	var base := "user://startup_carry_order_" + str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(base)
	var changes := install(base, "changes", {"order_rules": {"from": "changes"}})
	OS.delay_msec(1100) # Modification times are whole seconds.
	var older := install(base, "base", {"order_rules": {"from": "base"}, "order_lobby": {"from": "base"}})
	var marker := func(index: String) -> int: return FileAccess.get_modified_time(base.path_join(SEED.FOLDER).path_join(index).path_join(SEED.INDEX))
	check(marker.call(older) > marker.call(changes), "the base folder is the younger one")
	var record := FileAccess.open(base.path_join("source523_addons.json"), FileAccess.WRITE)
	record.store_string(JSON.stringify({"startup": [older, changes]}))
	record.close()
	SEED.select(base, "", SOURCE)
	SEED._published = {"source": SOURCE, "tag": "startup-523.1", "pins": [{"index_sha256": "c".repeat(64)}], "indexes": {"c".repeat(64): {"order_rules": {}}}}
	check(CARRY.carry(base) == 2, "one entry per name is offered")
	check(BAKE.read("order_rules", KEY) == {"from": "changes"}, "the changed entry wins over the base's")
	check(BAKE.read("order_lobby", KEY) == {"from": "base"}, "an entry only the base has is offered from there")
	# Folders no add-on recorded keep the order of their installation.
	DirAccess.remove_absolute(base.path_join("source523_addons.json"))
	SEED._prepared_files = {}
	check(CARRY.carry(base) == 2 and BAKE.read("order_rules", KEY) == {"from": "base"}, "without a record the youngest folder comes first")
	SEED.select("", "")

## The loading screen's pack line carries the notice only while it applies.
func loading_screen_notice() -> void:
	var screen: Control = (load("res://scripts/boot/loading_screen.gd") as Script).new()
	screen._ui_pack = Label.new()
	CARRY.awaiting_addon = true
	screen._refresh_ui_pack()
	check(screen._ui_pack.text.contains(CARRY.ADDON_NOTICE), "the loading screen asks for the missing add-on")
	var names := {"name": "a8", "files": ["twilight523-addon-0123abcd-1of1.zip"]}
	var receipt := {"schema": SEED.BUILD_PIN_SCHEMA, "source": SOURCE, "release_tag": "startup-523.1", "archives": [
		{"archive_sha256": "e".repeat(64), "index_sha256": "f".repeat(64), "archive_bytes": 10}]}
	var base := "user://startup_carry_notice_" + str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(base)
	check(mount_receipt(base, receipt, "unnamed") and CARRY.addon_notice() == CARRY.ADDON_NOTICE, "an older receipt without a name keeps the plain notice")
	SEED.select(base, "", SOURCE)
	check(CARRY.carry(base) == 0 and CARRY.rejected_receipt == "startup-523.1" and not CARRY.awaiting_addon, "a receipt without its proof is reported as rejected")
	check(mount_receipt(base, receipt.merged({"addon": names}), "named"), "named receipt mounted")
	CARRY.awaiting_addon = true
	screen._ui_pack.text = ""
	screen._refresh_ui_pack()
	check(screen._ui_pack.text.contains("추가 팩 a8이") and screen._ui_pack.text.contains(names.files[0]), "the loading screen names the add-on and its file")
	names.files.append("twilight523-addon-0123abcd-2of2.zip")
	check(mount_receipt(base, receipt.merged({"addon": names}), "parts") and CARRY.addon_notice().contains(names.files[0] + " 외 1개"), "a split add-on shows how many files")
	check(mount_receipt(base, receipt.merged({"addon": {"name": "a8", "files": []}}), "broken") and CARRY.addon_notice() == CARRY.ADDON_NOTICE, "a malformed name keeps the plain notice")
	CARRY.awaiting_addon = false
	screen._ui_pack.text = ""
	screen._refresh_ui_pack()
	check(not screen._ui_pack.text.contains(CARRY.ADDON_NOTICE), "no notice when the add-on is installed")
	screen._ui_pack.free()
	screen.free()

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
	sealed_ota_without_its_addon()
	changes_unpacked_before_their_base()
	loading_screen_notice()
	print("STARTUP_BAKE_CARRY_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
