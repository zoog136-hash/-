extends SceneTree
## startup_seed_cleanup.gd: seeds of older add-ons are removed only after a
## sealed build loaded with its own, the newest earlier one always stays, and
## a cleanup cut short at any file resumes. The installs have the shape of the
## phone's: a game pack with two seed folders and add-ons a3 to a8 with two
## each, recorded in source523_addons.json in install order.
const CLEANUP := preload("res://scripts/boot/startup_seed_cleanup.gd")
const SEEDS := preload("res://scripts/boot/startup_bake_pack.gd")
const CARRY := preload("res://scripts/boot/startup_bake_carry.gd")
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
	return node if is_instance_valid(node) else null

func untouched(made: Dictionary, label: String) -> void:
	var base: String = made.base
	check(alive(made, "pack") == 2 and FileAccess.get_file_as_string(base.path_join("ui52/original_ui.json")) == "ui" and FileAccess.get_file_as_string(base.path_join("bank/manifest.json")) == "bank" \
		and FileAccess.get_file_as_string(base.path_join("cooked/v2/actors/npc_1.twca")) == "cooked" and FileAccess.file_exists(base.path_join("source523_pack.json")) \
		and str(CLEANUP._json(base.path_join("source523_addons.json")).get("ui", {}).get("root", "")) == "ui52", "the game pack and other add-on content stay: " + label)

func _initialize() -> void: run.call_deferred()

func run() -> void:
	await all_installed()
	await only_up_to_a7()
	await reinstalled_older()
	await cut_short()
	await refusals()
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

func reinstalled_older() -> void:
	# a5 picked again later: it is the newest earlier install, as the reader sees it.
	var made: Dictionary = phone(["a5", "a6", "a7", "a8"])
	for name: String in ["a5", "a6", "a7", "a8"]:
		for index: String in made[name]:
			var minute: String = {"a6": "10", "a7": "20", "a8": "30", "a5": "40"}[name]
			OS.execute("touch", ["-d", "2026-12-20 10:%s:00" % minute, str(made.base).path_join(SEEDS.FOLDER).path_join(index).path_join(SEEDS.INDEX)])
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

## The hook and the rules other files rely on.
func shipped_shape() -> void:
	var loading: String = FileAccess.get_file_as_string("res://scripts/boot/loading_screen.gd")
	check(loading.contains("if destination == MAIN: SEED_CLEANUP.on_game_ready(get_tree())"), "only a finished game scene starts it")
	var producers: String = FileAccess.get_file_as_string("res://scripts/resources/current523_bake_producers.gd")
	check(not producers.contains("startup_seed_cleanup.gd") and not producers.contains("loading_screen.gd"), "not an input of the sealed models")
	CLEANUP.on_game_ready(self)
	check(not root.has_node(CLEANUP.NODE_NAME), "a desktop run starts nothing")
