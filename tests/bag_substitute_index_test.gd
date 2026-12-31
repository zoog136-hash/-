extends SceneTree
## bag_substitute_index.gd: the stored index is the owner's own index, a
## damaged or foreign one is never used, and without definitions nothing
## changes. The synthetic part uses made-up IDs; with --source523-pack the
## stored index is compared with a fresh build from the original tables.
const INDEX = preload("res://scripts/loot/bag_substitute_index.gd")
const SOURCE = INDEX.SOURCE
const BAKE = INDEX.BAKE
const SEED_BUILD = preload("res://tools/boot/benchmark_full_startup.gd")
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void: run.call_deferred()

func ck(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("BAG_SUBSTITUTE_INDEX_FAIL ", label)

func forget() -> void:
	INDEX.OWNER._substitutes = {}
	INDEX.OWNER._substitutes_identity = ""

## Every item's groups are those a look through the whole index finds.
func groups(label: String) -> void:
	var index: Dictionary = INDEX.OWNER._substitutes
	var found: Dictionary = {}
	for key: String in index:
		for id: int in index[key].test: found.get_or_add(id, []).append(key)
	var wrong: Array = found.keys().filter(func(id: int) -> bool: return INDEX.OWNER._substitute_keys(id) != found[id])
	ck(wrong.is_empty() and not found.is_empty() and INDEX.OWNER._substitute_keys(-1) == [], "%s: the groups of %d items by ID, in the index's order: %s" % [label, found.size(), wrong.slice(0, 5)])

func synthetic() -> void:
	ck(not INDEX.ensure() and INDEX.OWNER._substitutes_identity.is_empty(), "without definitions the owner stays untouched")
	DirAccess.make_dir_recursive_absolute(SOURCE.INSTALLED.get_base_dir())
	# With a pack this path is a link to the pack's own table archive: writing
	# through it would replace the original for every later check.
	if FileAccess.file_exists(SOURCE.INSTALLED): DirAccess.remove_absolute(SOURCE.INSTALLED)
	var packer := ZIPPacker.new()
	ck(packer.open(SOURCE.INSTALLED) == OK and packer.start_file("synthetic.txt") == OK, "synthetic archive written")
	packer.write_file("synthetic".to_utf8_buffer())
	packer.close_file()
	packer.close()
	SOURCE._archive = ZIPReader.new()
	ck(SOURCE._archive.open(SOURCE.INSTALLED) == OK, "synthetic archive opened")
	SOURCE._archive_path = SOURCE.INSTALLED
	SOURCE._verified_sha = "synthetic"
	SOURCE._verified_bytes = 1
	var value: Dictionary = {"BuffCardID:5":{"items":[], "test":{9:true}}, "Damage:3":{"items":[2, 4, 4], "test":{7:true}}}
	ck(BAKE.write(INDEX.NAME, INDEX._key("synthetic"), value), "synthetic index stored")
	ck(INDEX.ensure() and INDEX.OWNER._substitutes == value and INDEX.OWNER._substitutes.keys() == value.keys(), "a stored index is read in its own order")
	ck(INDEX.OWNER._substitute_for({"ID":7}) == {"item_class_id":2, "by":"Damage:3"}, "the owner answers from it")
	groups("stored")
	INDEX.OWNER._substitutes = {"Heal:1":{"items":[], "test":{7:true, 8:true}}, "Damage:3":{"items":[2, 4], "test":{7:true}}, "Heal:2":{"items":[6], "test":{7:true}}}
	groups("another index")
	ck(INDEX.OWNER._substitute_for({"ID":7}) == {"item_class_id":2, "by":"Damage:3"} and INDEX.OWNER._substitute_for({"ID":8}) == {}, "the first group with a usable item answers, and none without one")
	INDEX.OWNER._substitutes = value.duplicate(true)
	var kept: Dictionary = INDEX.OWNER._substitutes
	ck(INDEX.ensure() and is_same(kept, INDEX.OWNER._substitutes), "a second call reads nothing")
	for wrong: Variant in [null, {}, [], {"a":1}, {"a":{"items":[3, 2], "test":{}}}, {"a":{"items":["3"], "test":{}}}, {"a":{"items":[], "test":{"9":true}}}, {"a":{"items":[]}}, {1:{"items":[], "test":{}}}]:
		ck(not INDEX.valid(wrong), "refused: " + str(wrong))
	ck(BAKE.read(INDEX.NAME, INDEX._key("another-definition")) == null, "another definition never reads this index")
	BAKE.clear(INDEX.NAME)
	DirAccess.remove_absolute(SOURCE.INSTALLED)
	forget()
	SOURCE.reset()

func original() -> void:
	forget()
	BAKE.clear(INDEX.NAME)
	ck(INDEX.ensure(), "the first run builds the index")
	var built: PackedByteArray = var_to_bytes(INDEX.OWNER._substitutes)
	groups("original")
	forget()
	ck(BAKE.read(INDEX.NAME, INDEX._key(str(SOURCE.identity().source_sha256))) != null, "and stores it")
	ck(INDEX.ensure() and var_to_bytes(INDEX.OWNER._substitutes) == built, "a later run reads the same bytes")
	forget()
	INDEX.OWNER._substitute_for({"ID":0})
	ck(var_to_bytes(INDEX.OWNER._substitutes) == built and INDEX.OWNER._substitutes.size() > 100, "equal to the owner's own build")
	# The seed build: a bag read before leaves the index in memory only, where
	# ensure() alone stores nothing; the build step must still store it.
	var key: String = INDEX._key(str(SOURCE.identity().source_sha256))
	BAKE.clear(INDEX.NAME)
	ck(INDEX.ensure() and not BAKE.present(INDEX.NAME, key), "an index already in memory is not stored by ensure()")
	ck(SEED_BUILD.store_bag_index(INDEX) and var_to_bytes(BAKE.read(INDEX.NAME, key)) == built, "the seed build stores it")

func run() -> void:
	var pack: bool = not SOURCE.identity().is_empty()
	if pack: original()
	else: synthetic()
	var result: Dictionary = {"checks":checks, "failures":failures, "pack":pack}
	if not pack: result.merge({"skipped":true, "skip_reason":"partial: pack-only part not run (stored index against a build from the original tables)"})
	print("BAG_SUBSTITUTE_INDEX_RESULT ", JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
