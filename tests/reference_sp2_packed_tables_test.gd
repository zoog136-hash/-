extends SceneTree
## The bank manifest's kept tables are packed (static pictures, the evidence of
## excluded dummy sprites, the record offsets of actors/members). They answer
## exactly as the plain tables did: same values, number types, key order and
## absent ids, through the same public reads. The original manifest is compared
## row by row when the pack is present.
##   godot --headless --path <repo> --script res://tests/reference_sp2_packed_tables_test.gd [-- --source523-pack=<root>]
const BANK = preload("res://scripts/resources/reference_sp2_bank.gd")
const BANK_INDEX = BANK.BANK_INDEX
const INDEX = BANK.MANIFEST_INDEX
const ASSETS = preload("res://scripts/resources/reference_sp2_asset_service.gd")
const SHARING = preload("res://tests/reference_sp2_asset_sharing_test.gd")
const EXCLUSIONS = preload("res://tests/reference_sp2_shared_exclusions_test.gd")
const SOURCE_BANK = preload("res://scripts/resources/current523_source_bank.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PICTURES: int = 75 # two full groups and a short one
const DUMMY: int = 77001
var checks: int = 0
var failures: Array[String] = []
var directory: String = "user://sp2_packed_tables_%d" % OS.get_process_id()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("REFERENCE_SP2_PACKED_TABLES_FAIL: ", label)

func _initialize() -> void:
	run.call_deferred()

## The same value down to number types and key order.
func same(a: Variant, b: Variant) -> bool:
	return typeof(a) == typeof(b) and var_to_bytes(a) == var_to_bytes(b)

func rows() -> void:
	var table: Dictionary = {}
	for index: int in 100:
		var id: int = (index * 7919) % 30011 # not in order
		table["sprite:%d" % id] = {"z":index, "a":float(index), "half":index + 0.1, "on":index % 2 == 0, "none":null, "text":"한글 %d" % id, "list":[index, [], {}]}
	table["sprite:0"] = null
	table["sprite:2147483647"] = {"big":1 << 40}
	var packed: RefCounted = BANK_INDEX.PackedRows.of(table, "sprite:")
	check(packed != null and packed.size() == table.size(), "every row is kept")
	var equal: bool = true
	for key: String in table:
		var id: int = int(key.trim_prefix("sprite:"))
		equal = equal and packed.has_id(id) and same(packed.row(id), table[key])
	check(equal, "every row reads back the same, number types and key order too")
	var absent: bool = true
	for id: int in [-1, 1, 30011, 2147483646, 2147483648, 1 << 32, -(1 << 32)]:
		absent = absent and not table.has("sprite:%d" % id) and not packed.has_id(id) and packed.row(id) == null
	check(absent, "absent ids, also those past 32 bits, are absent")
	var changed: Dictionary = packed.row(7919)
	changed["z"] = -1
	check(same(packed.row(7919), table["sprite:7919"]), "a changed answer does not change the table")
	var empty: RefCounted = BANK_INDEX.PackedRows.of({}, "sprite:")
	check(empty != null and empty.size() == 0 and not empty.has_id(0) and empty.row(0) == null, "an empty registry")
	for key: Variant in ["sprite:x", "sprite:-1", "sprite:01", "sprite: 1", "sprite:", "effect:1", "sprite:2147483648", "1", 1]:
		check(BANK_INDEX.PackedRows.of({"sprite:5":{}, key:{}}, "sprite:") == null, "a registry with the key %s is not packed" % str(key))

func write_json(path: String, value: Variant) -> String:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()
	return FileAccess.get_sha256(path)

## A bank of PICTURES static sprites that share the bytes of one picture.
func fixture(name: String) -> Dictionary:
	var helper: Object = SHARING.new()
	var raw: String = directory.path_join(name + "/raw/Sprite")
	DirAccess.make_dir_recursive_absolute(raw)
	var members: Dictionary = {}
	var sprites: Array = []
	for index: int in PICTURES:
		var id: int = 5000 + (index * 37) % 1000
		var member: String = "Sprite/%d-0.sp2" % id
		var file := FileAccess.open(raw.path_join("%d-0.sp2" % id), FileAccess.WRITE)
		file.store_buffer(helper.make_sp2([0x1111, 0x2222, 0x3333, 0x4444], [[0, 1, 2, 3]]))
		file.close()
		sprites.append(id)
		members[member] = helper.member_spec(member, raw.path_join("%d-0.sp2" % id))
	var manifest: Dictionary = helper.manifest(sprites, members, name)
	helper.free()
	for id: int in sprites: manifest.static_pictures["sprite:%d" % id]["source_declaration"] = {"name":"그림 %d" % id, "line":id, "scale":0.5}
	# A picture whose member is missing, and one that is also a declared dummy.
	for id: int in [4321, DUMMY]: manifest.static_pictures["sprite:%d" % id] = {"branch":"client_static_no_action_descriptor", "layers":[{"kind":"body", "source_sprite_id":id, "group_bit":0, "frame_index":0, "file_sprite_id":id, "member":"Sprite/%d-0.sp2" % id}]}
	manifest.actors = {"sprite:6001":{"3":{"path":"a.json"}}, "sprite:6002":{"0":{"path":"b.json"}}, "sprite:6003":{}}
	var exclusions: Object = EXCLUSIONS.new()
	manifest["excluded_source_actors"] = {}
	for id: int in [DUMMY, 9, 77000]: manifest.excluded_source_actors["sprite:%d" % id] = exclusions.exclusion(id)
	exclusions.free()
	var path: String = directory.path_join(name + "/manifest.json")
	return {"path":path, "sha":write_json(path, manifest), "sprites":sprites, "manifest":manifest}

## Every answer the bank gives about its manifest, from a fresh process state.
func answers(data: Dictionary, ids: Array, compact: bool) -> Array:
	BANK_INDEX.compact = compact
	INDEX._shared.erase(data.sha)
	BANK._shared_exclusions.erase(data.sha)
	BANK.forget_verified_members()
	ASSETS.reset_for_tests()
	var bank: RefCounted = BANK.new()
	var result: Array = []
	for id: int in ids:
		result.append([id, bank.ground_kind(data.path, data.sha, id), bank.load_static(data.path, data.sha, id), bank.source_actor_admission(id)])
	var index: RefCounted = INDEX._shared.get(data.sha)
	check(index != null and (index.top.static_pictures is BANK_INDEX.PackedRows) == compact, "the tables are %s" % ("packed" if compact else "plain"))
	for key: String in ["sprite:6001", "sprite:6003", "sprite:6004", "sprite:"]: result.append([index.contains("actors", key), index.lookup("actors", key)])
	BANK_INDEX.compact = true
	return result

func compare(data: Dictionary, label: String) -> void:
	var ids: Array = data.sprites + [4321, DUMMY, 9, 77000, 6001, 6002, 6003, 6004, 0, -1, 1 << 33]
	var packed: Array = answers(data, ids, true)
	var plain: Array = answers(data, ids, false)
	check(packed.size() == plain.size() and same(packed, plain), label + ": every answer is the same")
	check(packed[0][1] == "static" and packed[0][2].ok and packed[0][2].source_declaration.scale == 0.5, label + ": a static picture loads: " + str(packed[0][2].get("error")))
	var at: int = data.sprites.size()
	check(packed[at][1] == "static" and not packed[at][2].ok and packed[at + 1][1] == "excluded" and not packed[at + 1][3].ok, label + ": a missing member and a dummy are refused")
	check(same(packed[at + 1][3].source_exclusion, JSON.parse_string(JSON.stringify(data.manifest.excluded_source_actors["sprite:%d" % DUMMY]))), label + ": with the dummy's own evidence")
	check(packed[at + 4][1] == "action3" and packed[at + 5][1] == "still" and packed[at + 6][1] == "", label + ": sprites with actions")

func synthetic() -> void:
	rows()
	var data: Dictionary = fixture("a")
	compare(data, "stored records")
	# Storage that cannot be written: the whole-JSON fallback, pictures packed too.
	var other: Dictionary = fixture("b")
	BANK_INDEX.BAKE.fault = "sp2_manifest_members|create"
	compare(other, "no storage")
	check(INDEX._shared[other.sha]._files.is_empty(), "the fallback was used")
	BANK_INDEX.BAKE.fault = ""
	# Two manifests in turn: each keeps its own checked registry.
	var bank: RefCounted = BANK.new()
	var turns: bool = true
	for turn: int in 4:
		var used: Dictionary = [data, other][turn % 2]
		turns = turns and bank.load_static(used.path, used.sha, used.sprites[0]).ok and not bank.source_actor_admission(DUMMY).ok
	check(turns, "two banks opened in turn")
	check(is_same(bank._excluded_source_actors, bank._manifest.excluded_source_actors) and bank._excluded_source_actors.is_read_only(), "one frozen exclusion registry, held once")
	# Keys that are no sprite ids, and a manifest without exclusions.
	var odd: Dictionary = data.manifest.duplicate(true)
	odd.static_pictures["note"] = {}
	odd.erase("excluded_source_actors")
	var odd_path: String = directory.path_join("a/odd.json")
	var odd_sha: String = write_json(odd_path, odd)
	check(bank.load_static(odd_path, odd_sha, data.sprites[0]).ok and bank._manifest.static_pictures is Dictionary, "a registry with another key stays as it was")
	check(not bank._manifest.has("excluded_source_actors") and bank.source_actor_admission(DUMMY).ok, "a manifest without exclusions stays without them")
	odd.static_pictures = []
	odd_sha = write_json(odd_path, odd)
	check(bank.load_static(odd_path, odd_sha, data.sprites[0]).get("error") == "Missing static picture registry.", "no registry is still refused")

## What one opened original manifest, its exclusions checked, keeps in memory.
func opened_bytes(path: String, sha: String, compact: bool) -> int:
	BANK_INDEX.compact = compact
	INDEX._shared.erase(sha)
	BANK._shared_exclusions.erase(sha)
	var before: int = OS.get_static_memory_usage()
	open_original(path, sha)
	return OS.get_static_memory_usage() - before

func open_original(path: String, sha: String) -> void:
	var opened: Dictionary = BANK_INDEX.open(path, sha, BANK.MAX_MANIFEST_JSON, true)
	check(opened.ok, "the original manifest opens: " + str(opened.get("error", "")))
	if not opened.ok: return
	var bank: RefCounted = BANK.new()
	bank._manifest_sha = sha
	bank._manifest = opened.index.top
	bank._index = opened.index
	check(bank._install_source_exclusions().ok, "its exclusions pass")

## The installed bank: every row against the parsed manifest.
func original() -> bool:
	var selected: Dictionary = SOURCE_BANK.options()
	if not selected.get("ok", false): return false
	var path: String = str(selected.options.manifest_path)
	var sha: String = str(selected.options.manifest_sha256)
	opened_bytes(path, sha, false) # writes the bake
	var plain: int = opened_bytes(path, sha, false)
	var packed: int = opened_bytes(path, sha, true)
	BANK_INDEX.compact = true
	var index: RefCounted = INDEX._shared[sha]
	var full: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var pictures: Dictionary = full.get("static_pictures", {})
	var bad: int = 0
	for key: String in pictures:
		if not same(index.top.static_pictures.row(int(key.trim_prefix("sprite:"))), pictures[key]): bad += 1
	check(bad == 0 and index.top.static_pictures.size() == pictures.size() and pictures.size() > 7000, "every original static picture: %d of %d differ" % [bad, pictures.size()])
	var checker: RefCounted = BANK.new()
	checker._excluded_source_actors = BANK._shared_exclusions[sha]
	bad = 0
	for key: String in full.excluded_source_actors:
		if not same(checker.source_actor_admission(int(key.trim_prefix("sprite:"))).get("source_exclusion"), full.excluded_source_actors[key]): bad += 1
	check(bad == 0 and checker._excluded_source_actors.keys() == full.excluded_source_actors.keys(), "every original exclusion: %d differ" % bad)
	for registry: String in INDEX.SPLIT:
		bad = 0
		var table: Dictionary = full[registry]
		for key: String in table:
			if not index.contains(registry, key) or not same(index.lookup(registry, key), table[key]): bad += 1
		check(bad == 0 and index._files[registry].size() == table.size() and not index.contains(registry, "sprite:none"), "every original record of %s: %d of %d differ" % [registry, bad, table.size()])
	print("REFERENCE_SP2_PACKED_TABLES_MEMORY plain=%d packed=%d" % [plain, packed])
	check(packed * 4 < plain, "the packed tables take less than a quarter: %d of %d bytes" % [packed, plain])
	return true

func run() -> void:
	synthetic()
	var ran: bool = original()
	remove(directory)
	print("REFERENCE_SP2_PACKED_TABLES_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures}, ran, "every row of the original bank manifest")))
	quit(0 if failures.is_empty() else 1)

func remove(path: String) -> void:
	for name: String in DirAccess.get_directories_at(path): remove(path.path_join(name))
	for name: String in DirAccess.get_files_at(path): DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)
