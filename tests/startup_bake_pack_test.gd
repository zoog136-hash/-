extends SceneTree
## Regression for a sealed bootstrap pack and its regular device-cache readers.
const SEED := preload("res://scripts/boot/startup_bake_pack.gd")
const BAKE := preload("res://scripts/resources/current523_bake_cache.gd")
const QUEST := preload("res://scripts/quests/quest_item_provider238.gd")
const NAME := "startup_seed_fixture"
var KEY := "a".repeat(64)
var failures: Array[String] = []
var checks := 0

class CatalogHost extends Node:
	var catalog_db := {"아이템":[]}
	var catalog_item_by_source_id: Dictionary = {}
	func _catalog_item_from_source_id(id: String) -> Dictionary:
		return catalog_item_by_source_id.get(id, {})

func check_quest_restore() -> void:
	var host := CatalogHost.new()
	var provider := QUEST.new()
	provider._definition_ids = {31:true}
	var row := {"sourceId":"m523:item:3020", "quest238_definition_only":true}
	var cached := {"ids":[3020], "definitions":{}, "rows":[row]}
	var duplicate := {"ids":[3020, 3020], "definitions":{}, "rows":[row]}
	check(not provider._apply_startup_rewards(host, duplicate) and provider.definition_ids() == [31] and host.catalog_db["아이템"].is_empty(), "invalid quest cache leaves all owners untouched")
	check(provider._apply_startup_rewards(host, cached) and provider.definition_ids() == [31, 3020] and host.catalog_db["아이템"] == [row], "verified quest cache preserves catalog order and ownership separation")
	var collision := {"ids":[3021], "definitions":{}, "rows":[row]}
	check(not provider._apply_startup_rewards(host, collision) and provider.definition_ids() == [31, 3020] and host.catalog_db["아이템"] == [row], "a cached definition cannot overwrite an existing catalog owner")
	host.free()

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition: failures.append(label)

func archive(path: String, index: PackedByteArray, data: PackedByteArray) -> String:
	return archive_member(path, index, NAME, data)

func archive_member(path: String, index: PackedByteArray, name: String, data: PackedByteArray) -> String:
	var zip := ZIPPacker.new()
	zip.open(path)
	zip.start_file(SEED.INDEX)
	zip.write_file(index)
	zip.close_file()
	for i: int in ceili(float(data.size()) / SEED.CHUNK):
		zip.start_file("data/%s/%d" % [name, i])
		zip.write_file(data.slice(i * SEED.CHUNK, mini((i + 1) * SEED.CHUNK, data.size())))
		zip.close_file()
	zip.close()
	return FileAccess.get_sha256(path)

func mount_pin(base: String, document: Dictionary, label: String) -> bool:
	var path := base.path_join(label + ".json")
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null or not out.store_string(JSON.stringify(document)): return false
	out.close()
	var pack := PCKPacker.new()
	var target := base.path_join(label + ".pck")
	return pack.pck_start(target) == OK and pack.add_file(SEED.BUILD_PIN_PATH, path) == OK \
		and pack.flush() == OK and ProjectSettings.load_resource_pack(target)

func check_build_shards(base: String) -> void:
	var source := "1".repeat(64)
	var entries := {"build_index_a": {"id": 1}, "build_index_b": {"id": 2}}
	var pins: Array[Dictionary] = []
	for name: String in entries:
		var payload := var_to_bytes(entries[name])
		var index := JSON.stringify({"schema": SEED.SCHEMA, "files": {
			name: {"key": KEY, "sha256": SEED._hash(payload), "bytes": payload.size()}
		}}).to_utf8_buffer()
		var path := base.path_join(name + ".zip")
		var digest := archive_member(path, index, name, payload)
		var pin := {"archive_sha256": digest, "index_sha256": SEED._hash(index), "archive_bytes": FileAccess.get_size(path)}
		pins.append(pin)
	var info := {"schema": SEED.BUILD_PIN_SCHEMA, "source": source, "archives": pins}
	check(mount_pin(base, info, "private"), "compiled private build pin mounted")
	check(SEED.build_pins("2".repeat(64)).is_empty(), "different original pack rejects all prepared shards")
	var cursor := 0
	for name: String in entries:
		var pin: Dictionary = pins[cursor]
		var length := int(pin.archive_bytes)
		check(SEED.installation_pin(source, length, "f".repeat(64)).is_empty(), "archive SHA must be approved")
		var approved := SEED.installation_pin(source, length, str(pin.archive_sha256))
		var installer := SEED.new()
		check(installer.begin(base.path_join(name + ".zip"), base, approved, str(pin.archive_sha256)), "selected shard opens " + name)
		installer.advance()
		installer.advance()
		check(installer.done, "selected shard installs " + name)
		installer.close()
		cursor += 1
	SEED.select(base, "", source)
	check(BAKE.read("build_index_a", KEY) == entries.build_index_a and BAKE.read("build_index_b", KEY) == entries.build_index_b, "both compiled shards feed the normal cache reader")
	check(BAKE.read("build_index_a", "f".repeat(64)) == null, "prepared model keeps its exact code key")
	var artifact := BAKE.verified_file("build_index_a", KEY)
	var damaged := FileAccess.open(artifact, FileAccess.READ_WRITE)
	damaged.store_8(0xff)
	damaged.close()
	check(BAKE.read("build_index_a", KEY) == null and BAKE.read("build_index_b", KEY) == entries.build_index_b, "one corrupted member doesn't mask another shard")
	check(BAKE.write("build_index_a", KEY, entries.build_index_a) and BAKE.read("build_index_a", KEY) == entries.build_index_a, "ordinary rebuild works for a corrupted prepared entry")
	BAKE.clear("build_index_a")
	check(mount_pin(base, {}, "plain_ota"), "next plain OTA shadows the private pin")
	SEED.select(base, "", source)
	check(BAKE.read("build_index_b", KEY) == null, "plain OTA restores normal unseeded behavior")

func check_compact(base: String) -> void:
	var source := "4".repeat(64)
	var record := {"key": KEY, "bytes": SEED.CHUNK, "sha256": ""}
	var canonical := var_to_bytes({"large": "DATA".repeat(SEED.CHUNK)})
	record.bytes = canonical.size()
	record.sha256 = SEED._hash(canonical)
	var path := base.path_join("compact-input.bin")
	var stream := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	check(stream != null, "compact fixture stream created")
	if stream == null: return
	check(stream.store_buffer(canonical), "compact fixture contains canonical bytes")
	stream.close()
	var stored := FileAccess.get_file_as_bytes(path)
	record.encoding = SEED.COMPACT
	record.stored_bytes = stored.size()
	record.stored_sha256 = SEED._hash(stored)
	var manifest := {"schema": SEED.SCHEMA, "files": {"compact_fixture": record}}
	for bad_digest: bool in [true, false]:
		if bad_digest: record.sha256 = "6".repeat(64)
		else: record.sha256 = SEED._hash(canonical)
		var index := JSON.stringify(manifest).to_utf8_buffer()
		var archive_path := base.path_join("compact-%d.zip" % int(bad_digest))
		var archive_sha := archive_member(archive_path, index, "compact_fixture", stored)
		var pin := {"archive_sha256": archive_sha, "index_sha256": SEED._hash(index), "archive_bytes": FileAccess.get_size(archive_path)}
		var seed := SEED.new()
		check(seed.begin(archive_path, base, pin, archive_sha), "compact archive accepted for checking")
		for n: int in range(24):
			if seed.done or not seed.problem.is_empty(): break
			seed.advance()
		seed.close()
		if bad_digest:
			check(not seed.done and seed.problem == "decoded_verify", "matching compressed digest alone does not approve wrong canonical bytes")
			continue
		check(seed.done and seed.problem.is_empty(), "both compact and canonical bytes verified before install")
		var info := {"schema": SEED.BUILD_PIN_SCHEMA, "source": source, "archives": [pin]}
		check(mount_pin(base, info, "compact"), "compact pin mounted")
		SEED.select(base, "", source)
		check(BAKE.present("compact_fixture", KEY), "logical size is independent of the stored size")
		check(BAKE.read("compact_fixture", KEY) == bytes_to_var(canonical), "normal bake reader decodes the verified compact payload")
		var seekable := BAKE.open_verified_file("compact_fixture", KEY)
		check(seekable != null, "file consumer sees the same logical stream")
		if seekable != null:
			seekable.seek(SEED.CHUNK - 3)
			check(seekable.get_buffer(11) == canonical.slice(SEED.CHUNK - 3, SEED.CHUNK + 8), "seek crosses compact block boundaries")
			seekable.close()
		var installed: String = SEED.entry("compact_fixture", KEY).path
		var corrupt := FileAccess.open(installed, FileAccess.READ_WRITE)
		corrupt.store_8(0xff)
		corrupt.close()
		check(BAKE.read("compact_fixture", KEY) == null and BAKE.open_verified_file("compact_fixture", KEY) == null,
			"same-length stored corruption is refused without entering the decoder")
		check(BAKE.write("compact_fixture", KEY, {"rebuilt": true}) and BAKE.read("compact_fixture", KEY) == {"rebuilt": true},
			"the ordinary atomic local writer recovers from a damaged compact install")
		BAKE.clear("compact_fixture")

func check_reuse(base: String, index_sha: String, original: PackedByteArray) -> void:
	var source := "c".repeat(64)
	var current_key := "d".repeat(64)
	var receipt := {
		"schema": SEED.REUSE_SCHEMA, "engine": BAKE.engine_key(), "index_sha256": index_sha, "source": source,
		"files": {NAME: {"previous_key": KEY, "key": current_key, "sha256": SEED._hash(original), "bytes": original.size()}}
	}
	var proof := JSON.stringify(receipt).to_utf8_buffer()
	check(SEED._decode_reuse(proof, "e".repeat(64)).is_empty(), "changed original selection rejects proof")
	receipt.engine = "different engine"
	check(SEED._decode_reuse(JSON.stringify(receipt).to_utf8_buffer(), source).is_empty(), "different engine rejects proof")
	SEED._reuse = SEED._decode_reuse(proof, source)
	check(BAKE.read(NAME, current_key) == bytes_to_var(original), "seed with exactly proven payload and new key reopens")
	check(BAKE.read(NAME, "e".repeat(64)) == null, "matching file cannot satisfy a different current input key")
	receipt.engine = BAKE.engine_key()
	receipt.index_sha256 = "e".repeat(64)
	SEED._reuse = SEED._decode_reuse(JSON.stringify(receipt).to_utf8_buffer(), source)
	check(BAKE.read(NAME, current_key) == null and BAKE.read(NAME, KEY) != null, "different index cannot relabel an installed seed")
	receipt.index_sha256 = ""
	var device_proof := SEED._decode_reuse(JSON.stringify(receipt).to_utf8_buffer(), source)
	SEED._reuse = device_proof
	check(BAKE.read(NAME, current_key) == null, "device-only proof cannot relabel an installed seed")
	check(BAKE.write(NAME, KEY, bytes_to_var(original)), "old local cache fixture written")
	check(BAKE.read(NAME, current_key) == bytes_to_var(original), "device-only proof works beside an unrelated seed")
	SEED.select(base, "")
	SEED._reuse = device_proof
	check(BAKE.read(NAME, current_key) == bytes_to_var(original), "device-only proof works without a seed pin")
	var local_entry: Dictionary = BAKE._checked_entry(NAME, current_key)
	check(local_entry.get("reused", false) and not local_entry.get("seed", false), "proven local cache is preferred")
	var local := FileAccess.open(local_entry.path, FileAccess.READ_WRITE)
	local.store_8(0xff)
	local.close()
	check(BAKE.read(NAME, current_key) == null, "reused local cache must still pass the payload SHA")
	BAKE.clear(NAME)
	SEED.select(base, index_sha)
	SEED._reuse = SEED._decode_reuse(proof, source)
	var marker := BAKE.verified_file(NAME, current_key)
	var seed_file := FileAccess.open(marker, FileAccess.READ_WRITE)
	seed_file.store_8(0xff)
	seed_file.close()
	check(BAKE.verified_file(NAME, current_key).is_empty(), "reused seed must still pass the payload SHA")
	var file := FileAccess.open(marker, FileAccess.WRITE)
	file.store_buffer(original)
	file.close()
	SEED.select(base, index_sha)
	check(BAKE.read(NAME, current_key) == null and BAKE.read(NAME, KEY) != null, "selection clears proof and keeps the exact-key path")

func check_template_predecessors() -> void:
	var name := "native_item_templates"
	var earlier := "1".repeat(64)
	var previous := "2".repeat(64)
	var current := "3".repeat(64)
	var source := "4".repeat(64)
	var value := {"item":523}
	var bytes := var_to_bytes(value)
	var row := {"previous_key":previous, "earlier_key":earlier, "key":current,
		"sha256":SEED._hash(bytes), "bytes":bytes.size()}
	var receipt := {"schema":SEED.ITEM_TEMPLATE_REUSE_SCHEMA, "engine":BAKE.engine_key(),
		"source":source, "index_sha256":"", "build_sha256":"5".repeat(64), "files":{name:row}}
	var proof := JSON.stringify(receipt).to_utf8_buffer()
	check(SEED._decode_reuse(proof, "6".repeat(64)).is_empty(), "two-version proof is bound to the original input")
	SEED._reuse = SEED._decode_reuse(proof, source)
	for allowed: String in [earlier, previous]:
		check(BAKE.write(name, allowed, value), "write an independently allowed predecessor")
		var before: Dictionary = BAKE._meta_value(name)
		check(BAKE.read(name, current) == value and BAKE._meta_value(name) == before,
			"both exact predecessors reuse the file without rewriting its metadata")
	check(BAKE.write(name, "7".repeat(64), value) and BAKE.read(name, current) == null,
		"identical data under an unlisted predecessor key is refused")
	check(BAKE.write(name, earlier, value), "write the verified older cache for a same-length change")
	var path := BAKE.verified_file(name, current)
	var corrupt := FileAccess.open(path, FileAccess.READ_WRITE)
	check(corrupt != null, "two-version proof resolves the older cache")
	if corrupt != null:
		corrupt.store_8(0xff)
		corrupt.close()
	check(BAKE.read(name, current) == null, "both allowed keys still require the exact payload SHA")
	BAKE.clear(name)
	row.earlier_key = previous
	check(SEED._decode_reuse(JSON.stringify(receipt).to_utf8_buffer(), source).is_empty(), "duplicate predecessor rejected")
	row.earlier_key = earlier
	row["third_key"] = "8".repeat(64)
	check(SEED._decode_reuse(JSON.stringify(receipt).to_utf8_buffer(), source).is_empty(), "additional unbounded keys rejected")
	row.erase("third_key")
	receipt.files = {NAME:row}
	check(SEED._decode_reuse(JSON.stringify(receipt).to_utf8_buffer(), source).is_empty(), "extra predecessor cannot authorize other files")
	receipt.files = {name:row}
	receipt.schema = SEED.REUSE_SCHEMA
	receipt.erase("build_sha256")
	check(SEED._decode_reuse(JSON.stringify(receipt).to_utf8_buffer(), source).is_empty(), "legacy proof refuses an extra predecessor")

func check_installed_reuse(base: String, index_sha: String, original: PackedByteArray) -> void:
	var source := "c".repeat(64)
	var new_key := "d".repeat(64)
	var row := {"previous_key":KEY, "key":new_key, "sha256":SEED._hash(original), "bytes":original.size()}
	var proof := {"schema":SEED.INSTALLED_REUSE_SCHEMA, "engine":BAKE.engine_key(), "source":source,
		"build_sha256":"e".repeat(64), "indexes":{index_sha:{NAME:row}}}
	var raw := JSON.stringify(proof).to_utf8_buffer()
	check(SEED._decode_installed_reuse(raw, "b".repeat(64)).is_empty(), "installed proof rejects changed source")
	var decoded := SEED._decode_installed_reuse(raw, source)
	SEED.select(base, "", source)
	SEED._installed_reuse = SEED._select_installed_reuse(base, decoded)
	check(BAKE.read(NAME, new_key) == bytes_to_var(original), "pinned installed bytes serve the authorized current key")
	check(BAKE.read(NAME, KEY) == null, "an unapproved key cannot open the carried entry")
	var path := BAKE.verified_file(NAME, new_key)
	var damaged := FileAccess.open(path, FileAccess.READ_WRITE)
	damaged.store_8(0xff)
	damaged.close()
	check(BAKE.read(NAME, new_key) == null, "carried payload still verifies same-size corruption")
	var restored := FileAccess.open(path, FileAccess.WRITE)
	restored.store_buffer(original)
	restored.close()
	row.previous_key = "3".repeat(64)
	check(SEED._select_installed_reuse(base, proof).is_empty(), "different prior key cannot relabel the index row")
	row.previous_key = KEY
	row.key = KEY
	SEED._installed_reuse = SEED._select_installed_reuse(base, proof)
	check(BAKE.read(NAME, KEY) == bytes_to_var(original), "an unchanged producer key can be carried")
	SEED.select(base, "", source)
	check(BAKE.read(NAME, KEY) == null, "without a current OTA proof the previous shard is not authorized")
	SEED.select(base, index_sha)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var base := "user://startup_seed_test_" + str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(base)
	var bytes := var_to_bytes({"text":"startup", "padding":"x".repeat(SEED.CHUNK)})
	var index := JSON.stringify({"schema":SEED.SCHEMA,"files":{
		NAME:{"key":KEY,"sha256":SEED._hash(bytes),"bytes":bytes.size()}
	}}).to_utf8_buffer()
	var index_sha := SEED._hash(index)
	var path := base.path_join("startup.zip")
	var archive_sha := archive(path, index, bytes)
	var pin := {"archive_sha256":archive_sha, "index_sha256":index_sha}
	var seed := SEED.new()
	check(not seed.begin(path, base, pin, "0".repeat(64)), "unapproved archive digest rejected")
	check(seed.begin(path, base, pin, archive_sha), "pinned ZIP opens")
	seed.advance()
	seed.close()
	SEED.select(base, index_sha)
	check(not BAKE.present(NAME, KEY), "interrupted install publishes no pointer")
	check(seed._written == SEED.CHUNK, "installer advanced by one bounded chunk")
	seed = SEED.new()
	check(seed.begin(path, base, pin, archive_sha), "retry opens")
	for i: int in 5: seed.advance()
	check(seed.done and seed.problem.is_empty(), "all chunks and index published")
	seed.close()
	SEED.select(base, "c".repeat(64))
	check(BAKE.read(NAME, KEY) == null, "different installed bundle ignored")
	SEED.select(base, index_sha)
	check(BAKE.present(NAME, KEY) and BAKE.read(NAME, KEY) == bytes_to_var(bytes), "real cache fallback matches exact payload")
	check(not BAKE.present(NAME, "b".repeat(64)), "different producer key is still a miss")
	check_reuse(base, index_sha, bytes)
	check_template_predecessors()
	check_installed_reuse(base, index_sha, bytes)
	check(BAKE.write(NAME, "b".repeat(64), {"local":true}), "ordinary local cache published")
	check(BAKE.read(NAME, "b".repeat(64)) == {"local":true}, "local generation retained beside seed")
	check(BAKE.read(NAME, KEY) == bytes_to_var(bytes), "different local key does not mask seed")
	var marker := BAKE.verified_file(NAME, KEY)
	check(marker.get_base_dir().begins_with(base), "file-format readers get the verified installed member")
	var data := FileAccess.open(marker, FileAccess.READ_WRITE)
	data.seek(data.get_length()-1)
	data.store_8(0xff)
	data.close()
	check(BAKE.read(NAME, KEY) == null and BAKE.verified_file(NAME, KEY).is_empty(), "corrupted installed seed rejected")
	check(BAKE.read(NAME, "b".repeat(64)) == {"local":true}, "corruption doesn't affect local generation")
	check(BAKE.write(NAME, KEY, {"local":2}) and BAKE.read(NAME, KEY) == {"local":2}, "ordinary rebuild replaces only its local cache")
	SEED.select("", "")
	check(not (SEED as Script).get_script_method_list().any(func(m: Dictionary) -> bool: return m.name == "pending_downloads"), "startup shards are never offered for download")
	BAKE.clear(NAME)
	check_quest_restore()
	check_build_shards(base)
	check_compact(base)
	print("STARTUP_BAKE_PACK_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
