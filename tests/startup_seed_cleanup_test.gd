extends SceneTree
## startup_seed_cleanup.gd: seeds of older add-ons are removed only after a
## sealed build loaded with its own, the newest earlier one always stays, and
## a cleanup cut short at any file resumes. Once a start of the same build
## missed nothing and stored a save, the next one removes that one too. The installs have the shape of the
## phone's: a game pack with two seed folders and add-ons a3 to a8 with two
## each, recorded in source523_addons.json in install order.
const CLEANUP := preload("res://scripts/boot/startup_seed_cleanup.gd")
const SEEDS := preload("res://scripts/boot/startup_bake_pack.gd")
const CARRY := preload("res://scripts/boot/startup_bake_carry.gd")
const LOG := preload("res://scripts/boot/boot_progress_log.gd")
const GC := preload("res://scripts/boot/user_data_gc.gd")
var KEY := "a".repeat(64)
var SOURCE := "1".repeat(64)
var checks := 0
var failures: Array[String] = []
var serial := 0

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("STARTUP_SEED_CLEANUP_FAIL: ", label)
	return ok

func put(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

## One installed seed folder; its index SHA-256.
func shard(base: String, names: Array, salt: String) -> String:
	var files := {}
	for name: String in names:
		var bytes: PackedByteArray = (salt + name).repeat(20).to_utf8_buffer()
		files[name] = {"key": KEY, "sha256": SEEDS._hash(bytes), "bytes": bytes.size()}
	var index: String = JSON.stringify({"schema": SEEDS.SCHEMA, "files": files})
	var sha: String = SEEDS._hash(index.to_utf8_buffer())
	var folder: String = base.path_join(SEEDS.FOLDER).path_join(sha)
	for name: String in names: put(folder.path_join(name + ".bin"), (salt + name).repeat(20))
	put(folder.path_join(SEEDS.INDEX), index)
	return sha

const BIG := ["definitions_a", "definitions_b", "native_item_templates"]
# One name sorts after the index file, one before it.
const SMALL := ["original_ui_lobby", "world_initial_item_weights"]

## {base, pack: [2], a3..: [2]}; the last add-on is the running build's.
func phone(addons: Array) -> Dictionary:
	serial += 1
	var base: String = ProjectSettings.globalize_path("user://seed_cleanup_%d_%d" % [Time.get_ticks_usec(), serial])
	var made := {"base": base, "pack": [shard(base, BIG, "pack"), shard(base, SMALL, "pack")]}
	put(base.path_join("source523_pack.json"), JSON.stringify({"pack_id": "4".repeat(64), "game_pack": {"startup": made.pack}}))
	var listed: Array = []
	for name: String in addons:
		made[name] = [shard(base, BIG, name), shard(base, SMALL, name)]
		listed.append_array(made[name])
	put(base.path_join("source523_addons.json"), JSON.stringify({"startup": listed, "ui": {"root": "ui52", "manifest": "ui52/original_ui.json", "manifest_sha256": "5".repeat(64)}}))
	# Things a cleanup must not look at.
	put(base.path_join("ui52/original_ui.json"), "ui")
	put(base.path_join("bank/manifest.json"), "bank")
	put(base.path_join("cooked/v2/actors/npc_1.twca"), "cooked")
	return made

func exists(made: Dictionary, index: String) -> bool:
	return DirAccess.dir_exists_absolute(str(made.base).path_join(SEEDS.FOLDER).path_join(index))

func alive(made: Dictionary, name: String) -> int:
	return (made[name] as Array).filter(func(index: String) -> bool: return exists(made, index)).size()

func recorded(made: Dictionary) -> Array:
	return CLEANUP._json(str(made.base).path_join("source523_addons.json")).get("startup", [])

## The state select() leaves after a start with the receipt of `name`.
func boot(made: Dictionary, name: String) -> void:
	var indexes := {}
	var pins: Array = []
	for index: String in made[name]:
		var rows := {}
		var entries: Dictionary = SEEDS._read_index(str(made.base).path_join(SEEDS.FOLDER).path_join(index), index)
		for entry: String in entries: rows[entry] = {"previous_key": KEY, "key": KEY, "sha256": entries[entry].sha256, "bytes": entries[entry].bytes}
		if rows.is_empty(): rows["not_installed"] = {"previous_key": KEY, "key": KEY, "sha256": KEY, "bytes": 1}
		indexes[index] = rows
		pins.append({"index_sha256": index})
	SEEDS.select(made.base, "", SOURCE)
	SEEDS._published = {"source": SOURCE, "tag": "startup-523.1", "pins": pins, "indexes": indexes}
	SEEDS.refresh_published(made.base)
	# A new process: nothing missed yet, nothing proven here.
	LOG.reset_for_test("user://seed_cleanup_log")
	CLEANUP._proved_here = false

## Runs a cleanup to its end, or until `stop` says the app closed there.
func clean(made: Dictionary, stop: Callable = Callable()) -> Node:
	var node: Node = CLEANUP.begin(self, made.base)
	if node == null: return null
	node.pause_seconds = 0.0
	node._wait = 0.0
	var began: int = Time.get_ticks_msec()
	while is_instance_valid(node) and not node.done and Time.get_ticks_msec() - began < 60000:
		if stop.is_valid() and stop.call(node):
			root.remove_child(node)
			node.free()
			return null
		await process_frame
	check(Time.get_ticks_msec() - began < 60000, "the cleanup ends")
	await process_frame
	# Without a world nothing will be saved: this start closes here.
	if current_scene == null: close()
	return node if is_instance_valid(node) else null

func close() -> void:
	var node: Node = root.get_node_or_null(CLEANUP.NODE_NAME)
	if node == null: return
	root.remove_child(node)
	node.free()

func untouched(made: Dictionary, label: String) -> void:
	var base: String = made.base
	check(alive(made, "pack") == 2 and FileAccess.get_file_as_string(base.path_join("ui52/original_ui.json")) == "ui" and FileAccess.get_file_as_string(base.path_join("bank/manifest.json")) == "bank" \
		and FileAccess.get_file_as_string(base.path_join("cooked/v2/actors/npc_1.twca")) == "cooked" and FileAccess.file_exists(base.path_join("source523_pack.json")) \
		and str(CLEANUP._json(base.path_join("source523_addons.json")).get("ui", {}).get("root", "")) == "ui52", "the game pack and other add-on content stay: " + label)

func _initialize() -> void: run.call_deferred()

func version(number: int) -> void:
	CLEANUP.build_info = "user://seed_cleanup_build_info.json"
	put(ProjectSettings.globalize_path(CLEANUP.build_info), JSON.stringify({"version_code": number}))

func run() -> void:
	version(1)
	await all_installed()
	await only_up_to_a7()
	await reinstalled_older()
	await cut_short()
	await proven_build()
	await proven_cut_short()
	await not_proven()
	changes_only_add_on()
	await pack_seeds()
	await pack_seeds_kept()
	await pack_seeds_cut_short()
	await fighting()
	ahead_of_its_update()
	await refusals()
	await real_start_and_installer()
	shipped_shape()
	SEEDS.select("", "")
	print("STARTUP_SEED_CLEANUP_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)

func all_installed() -> void:
	var made: Dictionary = phone(["a3", "a4", "a5", "a6", "a7", "a8"])
	boot(made, "a8")
	var plan: Dictionary = CLEANUP.plan(made.base, CLEANUP.sealed_pins())
	check(plan.ok and Array(plan.own) == made.a8 and Array(plan.pack) == made.pack, "a8's own seeds and the game pack's are named as kept")
	check(plan.previous.size() == 2 and made.a7.all(func(index: String) -> bool: return plan.previous.has(index)), "a7, the newest earlier add-on, is kept whole")
	check(plan.remove.size() == 8 and made.a3.has(plan.remove[0]) and made.a6.has(plan.remove[7]), "a3 to a6 go, oldest first")
	await clean(made)
	check(alive(made, "a8") == 2 and alive(made, "a7") == 2, "a7 and a8 stay on disk")
	check(["a3", "a4", "a5", "a6"].all(func(name: String) -> bool: return alive(made, name) == 0), "a3 to a6 are gone")
	check(recorded(made) == made.a7 + made.a8, "the record lists what is left, in order")
	untouched(made, "a3 to a8")
	# The next start's own cleanup leaves the same folders.
	GC.run(made.base, "install")
	check(alive(made, "a8") == 2 and alive(made, "a7") == 2 and alive(made, "pack") == 2, "user_data_gc keeps them")
	boot(made, "a8")
	check(CLEANUP.plan(made.base, CLEANUP.sealed_pins()).remove.is_empty(), "nothing is left to remove")

func only_up_to_a7() -> void:
	# The next build (a8) started before its add-on was installed.
	var made: Dictionary = phone(["a3", "a4", "a5", "a6", "a7"])
	made["a8"] = ["8".repeat(64), "9".repeat(64)]
	boot(made, "a8")
	check(not CARRY.sealed_complete() and CLEANUP.begin(self, made.base) == null, "without its own seeds a build removes nothing")
	check(not CLEANUP.plan(made.base, CLEANUP.sealed_pins()).ok, "and has no plan")
	check(recorded(made).size() == 10 and alive(made, "a3") == 2, "every earlier seed stays")
	# a7's own build.
	boot(made, "a7")
	await clean(made)
	check(alive(made, "a7") == 2 and alive(made, "a6") == 2 and alive(made, "a5") + alive(made, "a4") + alive(made, "a3") == 0, "on a7's build a6 is the earlier one kept")
	untouched(made, "a3 to a7")
	made = phone(["a8"])
	boot(made, "a8")
	check(CLEANUP.plan(made.base, CLEANUP.sealed_pins()).remove.is_empty(), "one add-on only: nothing to remove")

func stamp(made: Dictionary, times: Dictionary) -> void:
	for name: String in times:
		for index: String in made[name]:
			OS.execute("touch", ["-d", "2026-12-20 10:%s:00" % times[name], str(made.base).path_join(SEEDS.FOLDER).path_join(index).path_join(SEEDS.INDEX)])

func has_all(list: PackedStringArray, wanted: Array) -> bool:
	return wanted.all(func(index: String) -> bool: return list.has(index))

func ahead_of_its_update() -> void:
	# a9 installed while a8 runs; then a7 picked again, so a7 has the newest index.
	var made: Dictionary = phone(["a6", "a7", "a8", "a9"])
	stamp(made, {"a6": "10", "a8": "20", "a9": "30", "a7": "40"})
	boot(made, "a8")
	var plan: Dictionary = CLEANUP.plan(made.base, CLEANUP.sealed_pins())
	check(has_all(plan.ahead, made.a9) and has_all(plan.previous, made.a7) and Array(plan.remove).size() == 2 and has_all(plan.remove, made.a6), "an add-on installed ahead of its update stays, and does not stand in for the earlier one")
	boot(made, "a9")
	plan = CLEANUP.plan(made.base, CLEANUP.sealed_pins())
	check(plan.ahead.is_empty() and has_all(plan.previous, made.a7), "once its update runs, the usual rule applies")

func reinstalled_older() -> void:
	# a5 picked again later: it is the newest earlier install, as the reader sees it.
	var made: Dictionary = phone(["a5", "a6", "a7", "a8"])
	stamp(made, {"a6": "10", "a7": "20", "a8": "30", "a5": "40"})
	boot(made, "a8")
	var plan: Dictionary = CLEANUP.plan(made.base, CLEANUP.sealed_pins())
	check(Array(plan.previous).size() == 2 and made.a5.all(func(index: String) -> bool: return plan.previous.has(index)), "the most recently installed earlier add-on is the one kept")
	# A damaged newest one does not count as the one to keep.
	DirAccess.remove_absolute(str(made.base).path_join(SEEDS.FOLDER).path_join(made.a5[0]).path_join("definitions_a.bin"))
	plan = CLEANUP.plan(made.base, CLEANUP.sealed_pins())
	check(made.a7.all(func(index: String) -> bool: return plan.previous.has(index)), "a damaged earlier seed is not the one kept")

func cut_short() -> void:
	# The app closes after every possible number of steps, then starts again.
	var worst := 0
	for limit: int in range(1, 46, 2):
		var made: Dictionary = phone(["a5", "a6", "a7", "a8"])
		boot(made, "a8")
		var frames := [0]
		await clean(made, func(_node: Node) -> bool:
			frames[0] += 1
			return frames[0] > limit)
		if recorded(made).size() < 8: worst += 1
		# No reader takes a half-removed folder for a seed.
		for index: String in made.a5 + made.a6:
			var folder: String = str(made.base).path_join(SEEDS.FOLDER).path_join(index)
			var entries: Dictionary = SEEDS._read_index(folder, index)
			if not entries.is_empty() and not CLEANUP._complete(folder, entries):
				check(false, "a half-removed folder still has its index (closed after %d frames)" % limit)
		GC.run(made.base, "install")
		boot(made, "a8")
		await clean(made)
		if alive(made, "a5") + alive(made, "a6") != 0 or alive(made, "a7") != 2 or alive(made, "a8") != 2 or recorded(made) != made.a7 + made.a8:
			check(false, "resumed after %d frames: a5 %d a6 %d a7 %d a8 %d" % [limit, alive(made, "a5"), alive(made, "a6"), alive(made, "a7"), alive(made, "a8")])
	check(worst > 0, "some closings fell between two folders")

## A world whose save runtime counts stored saves, as the game scene.
func world() -> Node:
	var runtime := GDScript.new()
	runtime.source_code = "extends RefCounted\nvar save_writes: int = 4\nvar _last_payload_hash: String = \"\"\n"
	runtime.reload()
	var script := GDScript.new()
	script.source_code = "extends Node\nvar equipment_collections: RefCounted\n"
	script.reload()
	var node: Node = script.new()
	node.equipment_collections = runtime.new()
	root.add_child(node)
	current_scene = node
	return node

func leave(node: Node) -> void:
	close()
	current_scene = null
	root.remove_child(node)
	node.free()

func save(node: Node) -> void:
	node.equipment_collections.save_writes += 1
	node.equipment_collections._last_payload_hash = KEY

func proof(made: Dictionary) -> Dictionary:
	return CLEANUP._json(str(made.base).path_join(CLEANUP.PROOF))

## One start of `name`'s build that stores a save when `saves`, then closes.
func start(made: Dictionary, name: String, saves: bool, missed: String = "") -> void:
	boot(made, name)
	if not missed.is_empty(): LOG.cache(missed, "missing")
	var scene: Node = world()
	await clean(made)
	for frame: int in 3: await process_frame
	if saves: save(scene)
	for frame: int in 3: await process_frame
	leave(scene)

func proven_build() -> void:
	var made: Dictionary = phone(["a6", "a7", "a8"])
	await start(made, "a8", false)
	check(proof(made).is_empty() and alive(made, "a6") == 0 and alive(made, "a7") == 2, "without a stored save the build is not proven and the earlier seed stays")
	await start(made, "a8", true)
	check(proof(made).get("startup") == made.a8 and alive(made, "a7") == 2, "the start that stores a save records it and removes nothing more")
	# The same process loading the game again is not the next start.
	var scene: Node = world()
	await clean(made)
	check(alive(made, "a7") == 2, "a second load in the same process does not use its own proof")
	leave(scene)
	version(2)
	await start(made, "a8", false)
	check(alive(made, "a7") == 2, "an update with the same seeds is a build of its own")
	version(1)
	await start(made, "a8", false)
	check(alive(made, "a7") == 0 and alive(made, "a8") == 2 and recorded(made) == made.a8, "the next start removes the earlier seed and its record")
	untouched(made, "proven a8")
	check(not FileAccess.file_exists(str(made.base).path_join(CLEANUP.PROOF + ".pending")), "no unfinished file is left")
	GC.run(made.base, "install")
	boot(made, "a8")
	check(CARRY.sealed_complete() and alive(made, "pack") == 2, "the build still has all of its own data")
	# An add-on installed ahead stays through a proven cleanup.
	made = phone(["a7", "a8", "a9"])
	await start(made, "a8", true)
	await start(made, "a8", false)
	check(alive(made, "a7") == 0 and alive(made, "a8") == 2 and alive(made, "a9") == 2, "an add-on installed ahead of its update stays")
	# a9's update: a8 is kept again until a9 is proven.
	await start(made, "a9", false)
	check(alive(made, "a8") == 2 and alive(made, "a9") == 2, "a proof of the last build says nothing about the next")

func proven_cut_short() -> void:
	var partial := 0
	for limit: int in range(1, 24, 2):
		var made: Dictionary = phone(["a7", "a8"])
		await start(made, "a8", true)
		boot(made, "a8")
		var frames := [0]
		await clean(made, func(_node: Node) -> bool:
			frames[0] += 1
			return frames[0] > limit)
		if recorded(made).size() == 3 or alive(made, "a7") == 1: partial += 1
		GC.run(made.base, "install")
		boot(made, "a8")
		if not check(CARRY.sealed_complete(), "closed after %d frames: the next start has all of its own data" % limit): return
		await clean(made)
		if alive(made, "a7") != 0 or alive(made, "a8") != 2 or recorded(made) != made.a8: check(false, "a proven cleanup resumes after %d frames" % limit)
		untouched(made, "cut short")
	check(partial > 0, "some closings fell inside the earlier seed")

func not_proven() -> void:
	var made: Dictionary = phone(["a7", "a8"])
	await start(made, "a8", true, BIG[0])
	check(proof(made).is_empty(), "a start that missed one of its own bakes proves nothing")
	await start(made, "a8", true, "not_in_any_seed")
	check(proof(made).get("startup") == made.a8, "a bake no seed holds does not count")
	await start(made, "a8", false, SMALL[0])
	check(alive(made, "a7") == 2, "a start that missed one removes nothing even when proven")
	for wrong: Dictionary in [{"build": "0".repeat(64), "startup": made.a8}, {"build": CLEANUP.build_id(), "startup": made.a7}, {"build": CLEANUP.build_id()}]:
		put(str(made.base).path_join(CLEANUP.PROOF), JSON.stringify(wrong))
		await start(made, "a8", false)
		check(alive(made, "a7") == 2, "another build's or other seeds' proof does not count: %s" % ",".join(wrong.keys()))
	put(str(made.base).path_join(CLEANUP.PROOF), "[]")
	check(not CLEANUP.proven(made.base, PackedStringArray(made.a8), CLEANUP.build_id()), "a damaged proof is none")
	put(str(made.base).path_join(CLEANUP.PROOF), JSON.stringify({"build": "", "startup": made.a8}))
	check(not CLEANUP.proven(made.base, PackedStringArray(made.a8), ""), "a build without a version stamp is never proven")
	# A save whose file did not match its bytes is not a stored one.
	DirAccess.remove_absolute(str(made.base).path_join(CLEANUP.PROOF))
	boot(made, "a8")
	var scene: Node = world()
	await clean(made)
	scene.equipment_collections.save_writes += 1
	for frame: int in 3: await process_frame
	check(proof(made).is_empty(), "an unverified save proves nothing")
	save(scene)
	for frame: int in 3: await process_frame
	check(not proof(made).is_empty() and not root.has_node(CLEANUP.NODE_NAME), "a verified one does, and the watch ends")
	leave(scene)

## a15 and a17 hold only what changed since a14.
func changes_only_add_on() -> void:
	var made: Dictionary = phone(["a13", "a14"])
	made["a17"] = [shard(made.base, [BIG[0], SMALL[0]], "a17")]
	made["a18"] = [shard(made.base, BIG, "a18"), shard(made.base, SMALL, "a18")]
	var record: Dictionary = CLEANUP._json(str(made.base).path_join("source523_addons.json"))
	record.startup = made.a13 + made.a14 + made.a17 + made.a18
	put(str(made.base).path_join("source523_addons.json"), JSON.stringify(record))
	stamp(made, {"a13": "10", "a14": "20", "a17": "30", "a18": "40"})
	made["a17 whole"] = made.a14 + made.a17
	boot(made, "a18")
	var plan: Dictionary = CLEANUP.plan(made.base, CLEANUP.sealed_pins())
	check(plan.previous.size() == 3 and has_all(plan.previous, made["a17 whole"]) and has_all(plan.remove, made.a13), "an earlier add-on of changes stays with the seed it changes")
	plan = CLEANUP.plan(made.base, CLEANUP.sealed_pins(), true)
	check(plan.previous.is_empty() and plan.remove.size() == 5 and Array(plan.own) == made.a18, "proven: both go")
	boot(made, "a17 whole")
	plan = CLEANUP.plan(made.base, CLEANUP.sealed_pins(), true)
	check(has_all(plan.own, made["a17 whole"]) and has_all(plan.ahead, made.a18) and Array(plan.remove).size() == 2 and has_all(plan.remove, made.a13), "the seed the running add-on changes is its own and never goes")

## The two folders PACK_SEEDS would name in the pack of `made`.
func name_pack(made: Dictionary) -> void:
	CLEANUP.pack_seeds.assign(made.pack)

## Every entry a start with add-on `name`'s receipt would read, by any key.
func offered(made: Dictionary, name: String) -> Dictionary:
	boot(made, name)
	SEEDS._prepared_files = {}
	CARRY.carry(made.base)
	var out := {}
	for entry: String in BIG + SMALL:
		var found: Dictionary = SEEDS.entry(entry, KEY)
		out[entry] = str(found.get("path", "")).get_base_dir().get_file()
	return out

func pack_seeds() -> void:
	check(CLEANUP.PACK_SEEDS == ["f56b533f1532fb244d409da24fa02b34fc74c905f86b2cebcd1a9afa27476349", "cd16c07b8d00fbb23a2259a77c2f56b8c8a2389c94f7fdc4a39658b4bf5dbcef"], "exactly the two seed folders of game pack 47cdd35e")
	var made: Dictionary = phone(["a7", "a8"])
	name_pack(made)
	var descriptor: String = FileAccess.get_file_as_string(str(made.base).path_join("source523_pack.json"))
	await start(made, "a8", true)
	check(alive(made, "pack") == 2 and alive(made, "a7") == 2, "an unproven build keeps the pack's seeds")
	# An update whose add-on is not installed yet, before and after.
	made["a9"] = ["8".repeat(64), "9".repeat(64)]
	var before: Dictionary = offered(made, "a9")
	await start(made, "a8", false)
	check(alive(made, "pack") == 0 and alive(made, "a7") == 0 and alive(made, "a8") == 2 and recorded(made) == made.a8, "a proven one removes them after the earlier add-on's")
	check(FileAccess.get_file_as_string(str(made.base).path_join("source523_pack.json")) == descriptor, "the pack's own description is not rewritten")
	check(FileAccess.get_file_as_string(str(made.base).path_join("bank/manifest.json")) == "bank" and FileAccess.get_file_as_string(str(made.base).path_join("cooked/v2/actors/npc_1.twca")) == "cooked", "no other file of the pack goes")
	var after: Dictionary = offered(made, "a9")
	check(before == after and after.values().all(func(index: String) -> bool: return made.a8.has(index)), "an update still without its add-on reads the same seeds as before")
	GC.run(made.base, "boot", PackedStringArray(made.a8), str(made.base).path_join("no_bakes"))
	boot(made, "a8")
	check(CARRY.sealed_complete(), "the build still has all of its own data")
	await start(made, "a8", false)
	check(alive(made, "a8") == 2, "the next start finds nothing left to do")

func pack_seeds_kept() -> void:
	# No add-on of this build: nothing is even planned.
	var made: Dictionary = phone([])
	name_pack(made)
	made["a8"] = ["8".repeat(64), "9".repeat(64)]
	boot(made, "a8")
	put(str(made.base).path_join(CLEANUP.PROOF), JSON.stringify({"build": CLEANUP.build_id(), "startup": made.a8}))
	check(CLEANUP.begin(self, made.base) == null and not CLEANUP.plan(made.base, PackedStringArray(made.a8), true).ok, "without its add-on a build keeps the pack's seeds")
	# One file of the add-on missing or short.
	made = phone(["a8"])
	name_pack(made)
	var file: String = str(made.base).path_join(SEEDS.FOLDER).path_join(made.a8[0]).path_join(BIG[0] + ".bin")
	var text: String = FileAccess.get_file_as_string(file)
	put(file, text.left(-1))
	check(CLEANUP.plan(made.base, PackedStringArray(made.a8), true).reason == "own_seed_incomplete", "a short file of the add-on keeps them")
	put(file, text)
	check(CLEANUP.plan(made.base, PackedStringArray(made.a8), true).remove.size() == 2, "the whole add-on lets them go")
	check(CLEANUP.plan(made.base, PackedStringArray(made.a8), false).remove.is_empty(), "but not unproven")
	# A name only the pack has.
	var extra: String = shard(made.base, ["only_in_the_pack"], "pack")
	put(str(made.base).path_join("source523_pack.json"), JSON.stringify({"pack_id": "4".repeat(64), "game_pack": {"startup": [made.pack[0], extra]}}))
	CLEANUP.pack_seeds.assign([made.pack[0], extra])
	var plan: Dictionary = CLEANUP.plan(made.base, PackedStringArray(made.a8), true)
	check(Array(plan.remove) == [made.pack[0]] and Array(plan.pack) == [extra], "a seed with a bake the add-on lacks stays")
	DirAccess.remove_absolute(str(made.base).path_join(SEEDS.FOLDER).path_join(extra).path_join(SEEDS.INDEX))
	check(CLEANUP.plan(made.base, PackedStringArray(made.a8), true).pack.has(extra), "also without its index")
	# Another pack's folders, or a folder an add-on also lists.
	made = phone(["a8"])
	CLEANUP.pack_seeds.assign(CLEANUP.PACK_SEEDS)
	check(CLEANUP.plan(made.base, PackedStringArray(made.a8), true).remove.is_empty(), "pack seeds with other names stay")
	name_pack(made)
	var record: Dictionary = CLEANUP._json(str(made.base).path_join("source523_addons.json"))
	record.startup = [made.pack[0]] + record.startup
	put(str(made.base).path_join("source523_addons.json"), JSON.stringify(record))
	check(Array(CLEANUP.plan(made.base, PackedStringArray(made.a8), true).remove) == [made.pack[1]], "a folder an add-on also lists stays")
	CLEANUP.pack_seeds.assign(CLEANUP.PACK_SEEDS)

func pack_seeds_cut_short() -> void:
	var partial := 0
	for limit: int in range(1, 26, 2):
		var made: Dictionary = phone(["a8"])
		name_pack(made)
		await start(made, "a8", true)
		boot(made, "a8")
		var frames := [0]
		await clean(made, func(_node: Node) -> bool:
			frames[0] += 1
			return frames[0] > limit)
		for index: String in made.pack:
			var folder: String = str(made.base).path_join(SEEDS.FOLDER).path_join(index)
			var entries: Dictionary = SEEDS._read_index(folder, index)
			if entries.is_empty() and DirAccess.dir_exists_absolute(folder): partial += 1
			if not entries.is_empty() and not CLEANUP._complete(folder, entries): check(false, "a half-removed pack seed still has its index (closed after %d frames)" % limit)
		boot(made, "a8")
		if not check(CARRY.sealed_complete(), "closed after %d frames: the next start has all of its own data" % limit): return
		await clean(made)
		if alive(made, "pack") != 0 or alive(made, "a8") != 2 or recorded(made) != made.a8: check(false, "removing the pack's seeds resumes after %d frames" % limit)
	check(partial > 0, "some closings fell inside a pack seed")
	CLEANUP.pack_seeds.assign(CLEANUP.PACK_SEEDS)

class Target extends RefCounted:
	var dead := false
	var is_boss := false

class Monster extends Node2D:
	var dead := false
	var is_boss := false
	var aggro_remaining := 0.0

func fighting() -> void:
	# The names it reads are the game's own.
	for named: Array in [["res://scripts/monster.gd", "var aggro_remaining: float"], ["res://scripts/monster.gd", "var dead: bool"], ["res://scripts/monster.gd", "var is_boss"], ["res://scripts/world.gd", "var auto_target: TwilightMonster"], ["res://scripts/world.gd", "monsters_root"]]:
		check(FileAccess.get_file_as_string(named[0]).contains(named[1]), "%s has %s" % named)
	var made: Dictionary = phone(["a7", "a8"])
	name_pack(made)
	await start(made, "a8", true)
	boot(made, "a8")
	var scene: Node = world()
	var script := GDScript.new()
	script.source_code = "extends Node\nvar equipment_collections: RefCounted\nvar auto_target: Variant\nvar player: Node2D\nvar monsters_root: Node\n"
	script.reload()
	leave(scene)
	scene = script.new()
	root.add_child(scene)
	current_scene = scene
	scene.auto_target = Target.new()
	var node: Node = CLEANUP.begin(self, made.base)
	node.pause_seconds = 0.0
	node._wait = 0.0
	for frame: int in 30: await process_frame
	check(node.plan_result.is_empty() and alive(made, "a7") == 2, "nothing is removed while the player has a target")
	scene.auto_target.dead = true
	while not node._opened: await process_frame
	scene.player = Node2D.new()
	scene.monsters_root = Node.new()
	scene.add_child(scene.player)
	scene.add_child(scene.monsters_root)
	var monster := Monster.new()
	monster.aggro_remaining = 5.0
	check(node._fight() == CLEANUP.Fight.NONE, "no monster near")
	scene.monsters_root.add_child(monster)
	check(node._fight() == CLEANUP.Fight.FIELD, "a provoked monster near the player is a fight")
	monster.global_position = Vector2(CLEANUP.FIGHT_RADIUS + 50.0, 0.0)
	check(node._fight() == CLEANUP.Fight.NONE, "one far away is somebody else's")
	monster.global_position = Vector2.ZERO
	for frame: int in 3: await process_frame
	var files: int = node._files.size()
	for frame: int in 30: await process_frame
	check(node._files.size() == files and node._held > 0.0, "a fight stops it in the middle of a folder")
	# Hunting without a break: it goes on after HELD_SECONDS, slowly.
	node._held = CLEANUP.HELD_SECONDS
	monster.is_boss = true
	for frame: int in 30: await process_frame
	check(node._files.size() == files and node._fight() == CLEANUP.Fight.BOSS, "a boss fight holds it however long it has waited")
	monster.is_boss = false
	scene.auto_target.dead = false
	scene.auto_target.is_boss = true
	check(node._fight() == CLEANUP.Fight.BOSS, "a boss as the target too")
	scene.auto_target.dead = true
	var smallest: String = node._files[0]
	node.slow_seconds = 1000.0
	while node._files.size() == files: await process_frame
	check(node._files.size() == files - 1 and not node._files.has(smallest) and node._wait > 900.0, "then one file goes, the smallest, and the slow pause follows")
	for frame: int in 30: await process_frame
	check(node._files.size() == files - 1, "no second one before that pause ends")
	monster.aggro_remaining = 0.0
	node._wait = 0.0
	var largest: String = node._files[-1] if not node._files.is_empty() else ""
	if not largest.is_empty():
		while node._files.size() == files - 1: await process_frame
		check(not node._files.has(largest) and node._wait < 1.0, "without a fight the usual pace and the largest first")
	while is_instance_valid(node) and not node.done: await process_frame
	check(alive(made, "a7") == 0 and alive(made, "pack") == 0 and alive(made, "a8") == 2, "and it goes on afterwards")
	leave(scene)
	CLEANUP.pack_seeds.assign(CLEANUP.PACK_SEEDS)

func refusals() -> void:
	var made: Dictionary = phone(["a6", "a7", "a8"])
	boot(made, "a8")
	DirAccess.remove_absolute(str(made.base).path_join(SEEDS.FOLDER).path_join(made.a8[1]).path_join("original_ui_lobby.bin"))
	check(CLEANUP.plan(made.base, CLEANUP.sealed_pins()).reason == "own_seed_incomplete", "a damaged own seed removes nothing")
	made = phone(["a6", "a7", "a8"])
	SEEDS.select(made.base, "", SOURCE)
	check(CLEANUP.begin(self, made.base) == null, "an unsealed build removes nothing")
	# A folder with something unexpected in it is not forced, and does not hold up the rest.
	made = phone(["a5", "a6", "a7", "a8"])
	boot(made, "a8")
	var first: String = CLEANUP.plan(made.base, CLEANUP.sealed_pins()).remove[0]
	var kept: String = str(made.base).path_join(SEEDS.FOLDER).path_join(first)
	put(kept.path_join("other/keep.txt"), "x")
	await clean(made)
	check(FileAccess.file_exists(kept.path_join("other/keep.txt")) and recorded(made).has(first), "an unexpected subfolder is not removed and stays recorded")
	check(alive(made, "a5") + alive(made, "a6") == 1 and alive(made, "a7") == 2 and alive(made, "a8") == 2, "the other old folders still go and the kept seeds are unharmed")
	# A linked folder is not followed.
	made = phone(["a5", "a6", "a7", "a8"])
	var real: String = str(made.base).path_join(SEEDS.FOLDER).path_join(made.a5[0])
	var outside: String = str(made.base).path_join("outside")
	DirAccess.rename_absolute(real, outside)
	DirAccess.open(real.get_base_dir()).create_link(outside, real)
	boot(made, "a8")
	await clean(made)
	check(FileAccess.file_exists(outside.path_join(SEEDS.INDEX)) and FileAccess.file_exists(outside.path_join("native_item_templates.bin")), "a linked folder keeps its files")
	# A pack seed an add-on also lists (same bytes) is still the pack's.
	made = phone(["a6", "a7", "a8"])
	var record: Dictionary = CLEANUP._json(str(made.base).path_join("source523_addons.json"))
	record.startup = made.pack + record.startup
	put(str(made.base).path_join("source523_addons.json"), JSON.stringify(record))
	boot(made, "a8")
	await clean(made)
	check(alive(made, "pack") == 2 and alive(made, "a7") == 2 and alive(made, "a6") == 0, "a game pack seed listed by an add-on stays")
	# Folders the record does not list are not this file's business.
	made = phone(["a6", "a7", "a8"])
	var foreign: String = shard(made.base, BIG, "foreign")
	boot(made, "a8")
	check(not CLEANUP.plan(made.base, CLEANUP.sealed_pins()).remove.has(foreign), "an unlisted folder is not in the plan")

## The app's own pack node, saying it runs from an exported build.
func exported_pack(made: Dictionary) -> Node:
	var old: Node = root.get_node_or_null("Source523Pack")
	if old != null:
		root.remove_child(old)
		old.free()
	var script := GDScript.new()
	script.source_code = "extends \"res://scripts/boot/source523_pack.gd\"\nfunc exported_install() -> bool: return true\nfunc _ready() -> void: set_process(false)\n"
	script.reload()
	var pack: Node = script.new()
	pack.name = "Source523Pack"
	pack.root = ProjectSettings.localize_path(str(made.base))
	pack.configured = true
	root.add_child(pack)
	return pack

func steps(node: Node, frames: int) -> void:
	for frame: int in frames:
		if is_instance_valid(node): node._wait = minf(node._wait, 0.0)
		await process_frame

## on_game_ready through the real pack node, and its real installer screen.
func real_start_and_installer() -> void:
	const GUARD := preload("res://scripts/boot/boot_guard.gd")
	var made: Dictionary = phone(["a5", "a6", "a7", "a8"])
	var pack: Node = exported_pack(made)
	boot(made, "a8")
	GUARD.started = {"recovered": true}
	CLEANUP.on_game_ready(self)
	check(not root.has_node(CLEANUP.NODE_NAME), "a start that recovered from failed starts removes nothing")
	GUARD.started = {}
	CLEANUP.on_game_ready(self)
	CLEANUP.on_game_ready(self)
	var node: Node = root.get_node_or_null(CLEANUP.NODE_NAME)
	if not check(node != null and node.base == made.base and root.find_children(CLEANUP.NODE_NAME + "*", "", false, false).size() == 1, "a finished start begins one cleanup in the installed folder"): return
	# Paused time (the title over the ready game) does not count.
	paused = true
	node._wait = 0.01
	for frame: int in 20: await process_frame
	check(node.plan_result.is_empty() and node._wait > 0.0, "nothing starts while the game is paused")
	paused = false
	node.pause_seconds = 0.0
	while is_instance_valid(node) and not node._opened: await steps(node, 1)
	await steps(node, 3)
	var before: int = recorded(made).size()
	# The player opens the installer in the middle of a folder and puts a5 back.
	pack.open_addon_installer()
	check(pack.installer_open() and paused, "the real installer screen is open")
	for frame: int in 30: await process_frame
	check(not is_instance_valid(node), "opening the installer ends the cleanup")
	for name_and_salt: Array in [[BIG, "a5"], [SMALL, "a5"]]: shard(made.base, name_and_salt[0], name_and_salt[1])
	pack._close_installer()
	for frame: int in 30: await process_frame
	check(alive(made, "a5") == 2 and recorded(made).size() == before and not paused, "what was just installed stays after the installer closes")
	for index: String in made.a5: check(CLEANUP._complete(str(made.base).path_join(SEEDS.FOLDER).path_join(index), SEEDS._read_index(str(made.base).path_join(SEEDS.FOLDER).path_join(index), index)), "and is whole")
	root.remove_child(pack)
	pack.free()

## The hook and the rules other files rely on.
func shipped_shape() -> void:
	var loading: String = FileAccess.get_file_as_string("res://scripts/boot/loading_screen.gd")
	check(loading.contains("if destination == MAIN: SEED_CLEANUP.on_game_ready(get_tree())"), "only a finished game scene starts it")
	var producers: String = FileAccess.get_file_as_string("res://scripts/resources/current523_bake_producers.gd")
	check(not producers.contains("startup_seed_cleanup.gd") and not producers.contains("loading_screen.gd"), "not an input of the sealed models")
	CLEANUP.on_game_ready(self)
	check(not root.has_node(CLEANUP.NODE_NAME), "a desktop run starts nothing")
