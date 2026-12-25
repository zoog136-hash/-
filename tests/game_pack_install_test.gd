extends SceneTree
## Game pack install (tools/pack/build_game_pack.py layout): synthetic parts,
## no original files, no network. Every member row carries its SHA-256; the
## cooked rows must reproduce the code's members digest; the install ends with
## the cooked pack recorded as installed and the install leftovers removed.
const PACK = preload("res://scripts/boot/source523_pack.gd")
const PINS = preload("res://scripts/boot/cooked_actor_pins.gd")
const FORMAT = preload("res://scripts/resources/cooked_actor_format.gd")
const GC = preload("res://scripts/boot/user_data_gc.gd")
const GUARDIAN = preload("res://scripts/growth/guardian_media.gd")
const BASE := "user://game_pack_install_test"
var checks: int = 0
var failures: Array[String] = []

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition: failures.append(label)

func _initialize() -> void: call_deferred("run")

func sha(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode()

func remove_tree(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory == null: return
	for name: String in directory.get_files(): directory.remove(name)
	for name: String in directory.get_directories(): remove_tree(path.path_join(name))
	DirAccess.remove_absolute(path)

func write_file(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()

## files: name -> bytes, in builder order (group, then path).
func write_part(path: String, pack_id: String, part: int, parts: int, files: Dictionary, descriptor: PackedByteArray = PackedByteArray(), tamper: String = "", copies: Array = []) -> void:
	var rows: Array = []
	for name: String in files: rows.append([name, files[name].size(), sha(files[name])])
	var packer := ZIPPacker.new()
	packer.open(path)
	packer.start_file("source523/source523_part.json")
	var index: Dictionary = {"schema":PACK.PART_SCHEMA,"pack_id":pack_id,"part":part,"parts":parts,"game":true,"members":rows}
	if not copies.is_empty(): index["copies"] = copies
	packer.write_file(JSON.stringify(index).to_utf8_buffer())
	packer.close_file()
	if not descriptor.is_empty():
		packer.start_file("source523/source523_pack.json")
		packer.write_file(descriptor)
		packer.close_file()
	for name: String in files:
		packer.start_file("source523/" + name)
		var bytes: PackedByteArray = files[name].duplicate()
		if name == tamper: bytes[0] ^= 0xff
		packer.write_file(bytes)
		packer.close_file()
	packer.close()

func write_addon(path: String, addon_id: String, requires: String, part: int, parts: int, files: Dictionary, all_files: Dictionary, startup: Array = [], sections: Dictionary = {}, needs: Variant = null) -> void:
	var all_rows: Array = []
	for name: String in all_files: all_rows.append([name, all_files[name].size(), sha(all_files[name])])
	var descriptor: Dictionary = {"schema":PACK.ADDON_V2_SCHEMA,"cumulative_version":523,"addon_id":addon_id,"requires_pack_id":requires,
		"members":all_rows,"parts":parts,"startup":startup}
	if not sections.is_empty(): descriptor["sections"] = sections
	if needs != null: descriptor["needs"] = needs
	var rows: Array = []
	for name: String in files: rows.append([name, files[name].size(), sha(files[name])])
	var packer := ZIPPacker.new()
	packer.open(path)
	packer.start_file("source523/source523_part.json")
	packer.write_file(JSON.stringify({"schema":PACK.PART_SCHEMA,"pack_id":addon_id,"part":part,"parts":parts,"addon":true,"game":true,"members":rows}).to_utf8_buffer())
	packer.close_file()
	packer.start_file("source523/source523_addon.json")
	packer.write_file(JSON.stringify(descriptor).to_utf8_buffer())
	packer.close_file()
	for name: String in files:
		packer.start_file("source523/" + name)
		packer.write_file(files[name])
		packer.close_file()
	packer.close()

func install(node: Node, paths: Array) -> void:
	node._queue_parts(PackedStringArray(paths))
	for frame: int in 600:
		if not node.is_processing() and not node._mounted and node._copy_source == null and node._verify.is_empty(): return
		await process_frame

func new_node(target: String, tables: PackedByteArray) -> Node:
	var node: Node = PACK.new()
	node.configured = false; node.needed = false; node.addon_needed = false; node.problem = ""
	node._base = ""; node.startup_source_key = ""; node._configured_bank_sha = ""; node._missing.clear()
	node.root = target
	node.tables_sha = sha(tables)
	root.add_child(node)
	node._show_installer()
	return node

func run() -> void:
	remove_tree(BASE)
	DirAccess.make_dir_recursive_absolute(BASE.path_join("in"))
	var tables := "tables".to_utf8_buffer()
	var originals: Dictionary = {"bank/manifest.json":"{}".to_utf8_buffer(),"images/manifest.json":"{}".to_utf8_buffer(),
		"maps/source523.json":"{}".to_utf8_buffer(),"tables/source.zip":tables,"tiles/tilepack523.json":"{}".to_utf8_buffer()}
	var cooked_a: Dictionary = {"cooked/cooked_manifest.json":"{}".to_utf8_buffer(),"cooked/v2/actors/a.twca":PackedByteArray([1,2,3])}
	var cooked_b: Dictionary = {"cooked/v2/actors/b.twca":PackedByteArray([4,5,6,7])}
	var rows := PackedByteArray()
	for files: Dictionary in [cooked_a, cooked_b]:
		for name: String in files: rows.append_array(PACK.member_row([name, files[name].size(), sha(files[name])]))
	var digest: String = sha(rows)
	PINS.members_digest = digest
	var pack_id: String = "cd".repeat(32)
	var descriptor: Dictionary = {"schema":PACK.SCHEMA,"cumulative_version":523,"pack_id":pack_id,"start_land_id":4,"parts":2,
		"tables":{"path":"tables/source.zip","sha256":sha(tables)},
		"game_pack":{"schema":PACK.GAME_SCHEMA,"groups":{"original":{},"cooked":{"digest":digest}},
			"cooked":{"cooked_id":PINS.cooked_id,"root":"cooked/v2"}}}
	for section: String in ["bank","images","maps","tiles"]:
		var manifest: String = section + "/" + PACK.SECTIONS[section]
		descriptor[section] = {"root":section,"manifest":manifest,"manifest_sha256":sha(originals[manifest])}
	# The planner mixes members across parts: the later paths come first.
	var part1: Dictionary = originals.duplicate()
	part1.merge(cooked_b)
	var descriptor_bytes: PackedByteArray = JSON.stringify(descriptor).to_utf8_buffer()
	# Identical bytes travel once; the installer writes the listed copy.
	write_part(BASE.path_join("in/g1.zip"), pack_id, 1, 2, part1, descriptor_bytes, "", [["maps/copy_of_manifest.json", "maps/source523.json"]])
	write_part(BASE.path_join("in/g2.zip"), pack_id, 2, 2, cooked_a)
	write_part(BASE.path_join("in/g2bad.zip"), pack_id, 2, 2, cooked_a, PackedByteArray(), "cooked/v2/actors/a.twca")

	# A member whose bytes differ from its row installs nothing of that part.
	var target: String = BASE.path_join("root")
	var node: Node = new_node(target, tables)
	await install(node, [BASE.path_join("in/g2bad.zip")])
	check(node._state().get("done", []).is_empty() and node._status.text.contains("SHA-256"), "a member that differs from its SHA-256 row is refused")
	# 2026-12-10 (a phone download damaged past 1 GiB): the message names the
	# part to download again and the game pack's file names, not the old ones.
	check(node._status.text.contains("2 / 2 조각") and node._status.text.contains("g2bad.zip") and node._status.text.contains("cooked/v2/actors/a.twca") \
		and node._status.text.contains("다시 받아"), "a damaged member names its part and asks for that ZIP again")
	check(node._status.text.contains("twilight523-game-*.zip") and not node._status.text.contains("twilight523-resources-"), "the waiting text names the game pack's part files")
	# Both parts picked at once, in reverse order: one pick installs the pack.
	await install(node, [BASE.path_join("in/g2.zip"), BASE.path_join("in/g1.zip")])
	check(FileAccess.file_exists(target.path_join("source523_pack.json")), "both parts in one pick activate the pack")
	var state: Dictionary = PACK.cooked_state(target)
	check(state.get("complete") == true and state.get("cooked_id") == PINS.cooked_id and state.get("format") == FORMAT.FORMAT and Array(state.get("done", [])).map(func(v: Variant) -> int: return int(v)) == range(1, PINS.parts.size() + 1), "the cooked pack is recorded as installed without its separate ZIPs")
	check(not DirAccess.dir_exists_absolute(target.path_join(PACK.INSTALL_ROWS)), "install rows are removed after the check")
	check(FileAccess.get_file_as_bytes(target.path_join("cooked/v2/actors/b.twca")) == PackedByteArray([4,5,6,7]), "cooked members are extracted unchanged")
	check(FileAccess.get_file_as_bytes(target.path_join("maps/copy_of_manifest.json")) == originals["maps/source523.json"], "a listed copy is written as a real file")
	check(PACK.write_copies(target, [["../escape", "maps/source523.json"]]) == "copies", "a copy path outside the pack is refused")
	var leftovers: Array = Array(DirAccess.get_files_at(target)).filter(func(n: String) -> bool: return n.begins_with("incoming-") or n.ends_with(".pending.json"))
	check(leftovers.is_empty(), "no copied ZIP or pending descriptor remains")
	node.queue_free()

	# A different cooked digest pin: the descriptor never becomes active.
	var other: String = BASE.path_join("root2")
	PINS.members_digest = "00".repeat(32)
	node = new_node(other, tables)
	await install(node, [BASE.path_join("in/g1.zip"), BASE.path_join("in/g2.zip")])
	check(not FileAccess.file_exists(other.path_join("source523_pack.json")) and node._status.text.contains("cooked_members_digest"), "cooked members that do not match the code pin are refused")
	check(PACK.cooked_state(other).is_empty(), "no cooked state without the pinned digest")
	node.queue_free()
	PINS.members_digest = PINS.MEMBERS_DIGEST

	# The equipment five-systems section is handed to pack_store.gd by folder.
	var with_equipment: Dictionary = descriptor.duplicate(true)
	with_equipment["equipment523"] = {"root":"equipment523","manifest":"equipment523/rules.json","manifest_sha256":"ab".repeat(32)}
	check(PACK.selections("/pack", with_equipment).environment.get("TWILIGHT_EQUIPMENT523_PACK") == "/pack/equipment523", "the equipment section is selected for the equipment service")
	check(not PACK.selections("/pack", descriptor).environment.has("TWILIGHT_EQUIPMENT523_PACK"), "no equipment selection without the section")

	# The original lobby Spine and guardian glow sections go to their readers.
	var with_media: Dictionary = descriptor.duplicate(true)
	with_media["lobby"] = {"root":"lobby","manifest":"lobby/original_ui.json","manifest_sha256":PACK.LOBBY.MANIFEST_SHA}
	var page_pin: String = str(PACK.GUARDIAN_INDEX.data.members[PACK.GUARDIAN_PAGE].sha256)
	with_media["guardian523"] = {"root":"guardian523","manifest":"guardian523/" + PACK.GUARDIAN_PAGE,"manifest_sha256":page_pin}
	var media_env: Dictionary = PACK.selections("/pack", with_media).environment
	check(media_env.get("TWILIGHT_SOURCE_LOBBY") == "/pack/lobby" and media_env.get("TWILIGHT_SOURCE_LOBBY_SHA256") == PACK.LOBBY.MANIFEST_SHA, "the lobby section is the lobby selection")
	check(media_env.get("TWILIGHT_GUARDIAN523_PACK") == "/pack/guardian523", "the guardian section is handed to guardian_media.gd")
	check(PACK._startup_source_key(with_media, {}) == PACK._startup_source_key(descriptor, {}), "presentation sections leave startup bakes valid")
	var media_path: String = BASE.path_join("media_descriptor.json")
	var media_file := FileAccess.open(media_path, FileAccess.WRITE)
	media_file.store_string(JSON.stringify(with_media)); media_file.close()
	check(PACK.read_descriptor(media_path, str(descriptor.tables.sha256)).ok, "pinned lobby and guardian sections are accepted")
	for section: String in ["lobby","guardian523"]:
		var wrong: Dictionary = with_media.duplicate(true)
		wrong[section].manifest_sha256 = "cd".repeat(32)
		media_file = FileAccess.open(media_path, FileAccess.WRITE)
		media_file.store_string(JSON.stringify(wrong)); media_file.close()
		check(PACK.read_descriptor(media_path, str(descriptor.tables.sha256)).reason == "source523_pack_%s_pin" % section.trim_suffix("523"), "a %s section with other bytes is refused" % section)
	var guardian_root: String = ProjectSettings.globalize_path(BASE.path_join("guardian523"))
	DirAccess.make_dir_recursive_absolute(guardian_root.path_join(PACK.GUARDIAN_PAGE).get_base_dir())
	var page_file := FileAccess.open(guardian_root.path_join(PACK.GUARDIAN_PAGE), FileAccess.WRITE)
	page_file.store_buffer(PackedByteArray()); page_file.close()
	OS.set_environment(GUARDIAN.GAME_PACK_ENV, guardian_root)
	check(GUARDIAN.game_pack_root().is_empty(), "a guardian page of another size is not used")
	page_file = FileAccess.open(guardian_root.path_join(PACK.GUARDIAN_PAGE), FileAccess.WRITE)
	var page_bytes := PackedByteArray(); page_bytes.resize(int(PACK.GUARDIAN_INDEX.data.members[PACK.GUARDIAN_PAGE].bytes))
	page_file.store_buffer(page_bytes); page_file.close()
	check(GUARDIAN.installed() and GUARDIAN.root_path() == guardian_root, "the guardian section counts as installed")
	check(GUARDIAN.texture(PACK.GUARDIAN_INDEX.data.frames.keys()[0]) == null and GUARDIAN.missing == "page_hash_mismatch", "the guardian page is still checked byte for byte")
	OS.unset_environment(GUARDIAN.GAME_PACK_ENV)

	# A game pack that names the feedback group needs the pinned feedback files.
	check(PACK.finish_game_pack(other, {"schema":PACK.GAME_SCHEMA,"groups":{"feedback":{}}}, 0) == "feedback_files", "missing feedback files fail the install check")

	# v2 add-on: bound to the installed game pack, two parts in two picks.
	var seed_index: String = "5a".repeat(32)
	var add_a: Dictionary = {"bank/extra.sp2":PackedByteArray([9,8,7])}
	var add_b: Dictionary = {"startup_bakes/" + seed_index + "/x.bin":PackedByteArray([1,1])}
	var add_all: Dictionary = add_a.duplicate()
	add_all.merge(add_b)
	var addon_id: String = "6b".repeat(32)
	write_addon(BASE.path_join("in/a1.zip"), addon_id, pack_id, 1, 2, add_a, add_all, [seed_index])
	write_addon(BASE.path_join("in/a2.zip"), addon_id, pack_id, 2, 2, add_b, add_all, [seed_index])
	write_addon(BASE.path_join("in/aother.zip"), addon_id, "77".repeat(32), 1, 2, add_a, add_all, [seed_index])
	# Device 2026-12-11 (523.1714/1719): the app closed during "설치한 원본
	# 확인 중..." after every part was recorded. The pending descriptor stays,
	# no pack is active, and a picked add-on was refused as "추가 리소스 정보가
	# 다릅니다". Opening the installer resumes the check; an add-on picked
	# meanwhile says why it waits instead.
	PINS.members_digest = digest
	var cut: String = BASE.path_join("root_cut")
	node = new_node(cut, tables)
	node._queue_parts(PackedStringArray([BASE.path_join("in/g1.zip"), BASE.path_join("in/g2.zip")]))
	for frame: int in 600:
		if not node._verify.is_empty(): break
		await process_frame
	check(not node._verify.is_empty(), "the cut install reaches the original check")
	node.queue_free()
	await process_frame
	check(FileAccess.file_exists(cut.path_join("source523_pack.pending.json")) and not FileAccess.file_exists(cut.path_join("source523_pack.json")) \
		and Array(JSON.parse_string(FileAccess.get_file_as_string(cut.path_join("installed_parts.json"))).get("done", [])).size() == 2, "a cut check leaves every part recorded, the descriptor pending and no active pack")
	node = new_node(cut, tables)
	check(node._interrupted_install(), "the cut install is recognised")
	# Pick the add-on before the deferred resume runs (the device order).
	node._queue_parts(PackedStringArray([BASE.path_join("in/a1.zip")]))
	for frame: int in 600:
		if not node._verify.is_empty() or not node.is_processing() and node._copy_source == null and not node._mounted: break
		await process_frame
	check(node._status.text.contains("설치 확인이 아직 끝나지 않아") and not node._status.text.contains("추가 리소스 정보가 다릅니다"), "an add-on picked during a cut install says it waits for the pack check: " + node._status.text)
	check(not FileAccess.file_exists(cut.path_join("bank/extra.sp2")), "the waiting add-on installs nothing")
	for frame: int in 600:
		if node._verify.is_empty() and not node.is_processing(): break
		await process_frame
	check(FileAccess.file_exists(cut.path_join("source523_pack.json")) and not FileAccess.file_exists(cut.path_join("source523_pack.pending.json")) \
		and node._status.text.contains("설치 완료"), "the resumed check activates the pack")
	node.queue_free()
	node = new_node(cut, tables)
	await install(node, [BASE.path_join("in/a1.zip")])
	check(FileAccess.file_exists(cut.path_join("bank/extra.sp2")), "after the resumed check the add-on installs")
	node.queue_free()
	# Opening the installer alone resumes a cut check too.
	var cut2: String = BASE.path_join("root_cut2")
	node = new_node(cut2, tables)
	node._queue_parts(PackedStringArray([BASE.path_join("in/g1.zip"), BASE.path_join("in/g2.zip")]))
	for frame: int in 600:
		if not node._verify.is_empty(): break
		await process_frame
	node.queue_free()
	await process_frame
	node = new_node(cut2, tables)
	for frame: int in 600:
		if FileAccess.file_exists(cut2.path_join("source523_pack.json")) and node._verify.is_empty(): break
		await process_frame
	check(FileAccess.file_exists(cut2.path_join("source523_pack.json")) and node._status.text.contains("설치 완료"), "opening the installer resumes a cut check")
	node.queue_free()
	remove_tree(cut); remove_tree(cut2)
	PINS.members_digest = PINS.MEMBERS_DIGEST

	node = new_node(target, tables)
	await install(node, [BASE.path_join("in/aother.zip")])
	check(not FileAccess.file_exists(target.path_join("bank/extra.sp2")), "an add-on for another game pack installs nothing")
	await install(node, [BASE.path_join("in/a1.zip")])
	check(FileAccess.file_exists(target.path_join("bank/extra.sp2")) and not PACK.read_addons(target).has("startup") and node._status.text.contains("남은 조각"), "the first add-on part waits for the rest")
	await install(node, [BASE.path_join("in/a2.zip")])
	var recorded: Variant = JSON.parse_string(FileAccess.get_file_as_string(target.path_join(PACK.ADDONS)))
	check(recorded is Dictionary and recorded.get("startup") == [seed_index], "the complete add-on records its seed folder")
	check(FileAccess.get_file_as_bytes(target.path_join("startup_bakes/" + seed_index + "/x.bin")) == PackedByteArray([1,1]), "add-on members land in the same root")
	node.queue_free()

	# Storage runs out. The part says how much it needs, takes back what it
	# made, leaves every installed file and record alone, and the same file
	# installs once there is room.
	var full: Dictionary = {"bank/extra.sp2":PackedByteArray([6,6,6,6]),"cooked/v2/actors/new.twca":PackedByteArray([1,2]),"images/blocked.png":PackedByteArray([3,3,3])}
	var full_id: String = "6e".repeat(32)
	var full_zip: String = BASE.path_join("in/full.zip")
	write_addon(full_zip, full_id, pack_id, 1, 1, full, full, [seed_index])
	var record_sha: String = FileAccess.get_sha256(target.path_join(PACK.ADDONS))
	check(PACK.install_bytes("", {"members":[["a", 1], ["b", 4097]], "copies":[["c", "b"]]}) == 5 * 4096, "needed space counts whole blocks and copies")
	check(PACK.install_bytes(target, {"members":[["bank/extra.sp2", 4], ["none", 1]]}) == 4096, "an installed file gives its own space back")
	var untouched := func() -> bool:
		return FileAccess.get_file_as_bytes(target.path_join("bank/extra.sp2")) == PackedByteArray([9,8,7]) \
			and not FileAccess.file_exists(target.path_join("bank/extra.sp2.installing")) \
			and not FileAccess.file_exists(target.path_join("cooked/v2/actors/new.twca")) and not FileAccess.file_exists(target.path_join("images/blocked.png")) \
			and FileAccess.get_sha256(target.path_join(PACK.ADDONS)) == record_sha \
			and not Array(DirAccess.get_files_at(target)).any(func(name: String) -> bool: return name.begins_with("incoming-"))
	node = new_node(target, tables)
	# No room for the picked copy, then room for the copy but not for its files.
	for left: int in [1000, PACK.SPACE_MARGIN + int(FileAccess.get_size(full_zip))]:
		node.space_left_override = left
		await install(node, [full_zip])
		check(node._status.text.contains("저장 공간이 부족해") and node._status.text.contains("필요한 빈 공간") and not node._status.text.contains("남은 조각"), "a full device is told what it needs (%d)" % left)
		check(untouched.call(), "too little space installs nothing (%d)" % left)
	# The device ran full in the middle although it had room: a write fails.
	node.space_left_override = -1
	DirAccess.make_dir_recursive_absolute(target.path_join("images/blocked.png"))
	await install(node, [full_zip])
	DirAccess.remove_absolute(target.path_join("images/blocked.png"))
	check(not node._status.text.contains("남은 조각") and node._status.text.contains("이미 설치된 리소스는 그대로입니다"), "a failed write is reported as one")
	check(not FileAccess.file_exists(target.path_join("cooked/v2/actors/new.twca")) and FileAccess.get_sha256(target.path_join(PACK.ADDONS)) == record_sha, "a failed write takes back the files of its part")
	check(FileAccess.get_file_as_bytes(target.path_join("bank/extra.sp2")).size() in [3, 4], "an installed file is whole before and after its replacement")
	await install(node, [full_zip])
	check(node._status.text.contains("설치 완료") and full.keys().all(func(name: String) -> bool: return FileAccess.get_file_as_bytes(target.path_join(name)) == full[name]), "the same file installs once there is room")
	node.queue_free()

	# A small add-on installs only on top of the add-on it names; elsewhere it
	# says which file to take instead and changes nothing.
	var base_seed: String = "7a".repeat(32)
	var small: Dictionary = {"images/small.png":PackedByteArray([7,7])}
	var needs: Dictionary = {"name":"a14","startup":[base_seed],"full":"twilight523-addon-0123abcd-1of1.zip"}
	write_addon(BASE.path_join("in/small.zip"), "6f".repeat(32), pack_id, 1, 1, small, small, [], {}, needs)
	write_addon(BASE.path_join("in/smallbad.zip"), "70".repeat(32), pack_id, 1, 1, small, small, [], {}, {"name":"a14","startup":[],"full":"x.zip"})
	node = new_node(target, tables)
	var kept_record: String = FileAccess.get_file_as_string(target.path_join(PACK.ADDONS))
	await install(node, [BASE.path_join("in/small.zip")])
	check(not FileAccess.file_exists(target.path_join("images/small.png")) and FileAccess.get_file_as_string(target.path_join(PACK.ADDONS)) == kept_record, "a small add-on installs nothing without the add-on it needs")
	check(node._status.text.contains("필요한 추가 팩(a14)") and node._status.text.contains(needs.full), "it names the add-on it needs and the full file")
	await install(node, [BASE.path_join("in/smallbad.zip")])
	check(not FileAccess.file_exists(target.path_join("images/small.png")) and node._status.text.contains("추가 리소스 정보가 다릅니다"), "an add-on that names no seed of the one it needs is refused")
	# Recorded but its folder is gone (or the other way round): not installed.
	var with_base: Dictionary = JSON.parse_string(kept_record)
	with_base.startup = (with_base.startup as Array) + [base_seed]
	check(not PACK.needs_met(target, needs), "nothing of the needed add-on: not met")
	write_file(target.path_join("startup_bakes/" + base_seed + "/startup_bakes.json"), "{}".to_utf8_buffer())
	check(not PACK.needs_met(target, needs), "an unfinished install of the needed add-on: not met")
	write_file(target.path_join(PACK.ADDONS), JSON.stringify(with_base).to_utf8_buffer())
	check(PACK.needs_met(target, needs), "recorded and in place: met")
	await install(node, [BASE.path_join("in/small.zip")])
	check(FileAccess.get_file_as_bytes(target.path_join("images/small.png")) == PackedByteArray([7,7]) and node._status.text.contains("설치 완료"), "on top of the add-on it needs the small one installs")
	node.queue_free()
	write_file(target.path_join(PACK.ADDONS), kept_record.to_utf8_buffer())

	# A v2 add-on carrying a newer UI for the installed pack (ui51 over the
	# pack's own ui50): recorded with the pack_id, it replaces the pack's
	# section in the selections and in the startup seed key.
	var ui_bytes: PackedByteArray = "{\"ui\":51}".to_utf8_buffer()
	var ui_files: Dictionary = {"ui51/original_ui.json":ui_bytes}
	var ui_section: Dictionary = {"root":"ui51","manifest":"ui51/original_ui.json","manifest_sha256":sha(ui_bytes),"pack_id":"77".repeat(32)}
	write_addon(BASE.path_join("in/ui51.zip"), "6c".repeat(32), pack_id, 1, 1, ui_files, ui_files, [], {"ui":ui_section})
	node = new_node(target, tables)
	await install(node, [BASE.path_join("in/ui51.zip")])
	node.queue_free()
	var addons: Dictionary = PACK.read_addons(target)
	var raw_addons: Variant = JSON.parse_string(FileAccess.get_file_as_string(target.path_join(PACK.ADDONS)))
	check(addons.get("ui", {}).get("pack_id") == pack_id and raw_addons is Dictionary and raw_addons.get("startup") == [seed_index], "a v2 add-on section is recorded with the installed pack_id (not the one it declares)")
	var own: Dictionary = {"pack_id":pack_id,"tables":{"sha256":"aa".repeat(32)},"ui":{"root":"ui","manifest":"ui/original_ui.json","manifest_sha256":"19".repeat(32)}}
	check(PACK.section_of(own, addons, "ui").get("root") == "ui51", "the bound add-on UI replaces the pack's own UI")
	check(PACK._startup_source_key(own, addons) != PACK._startup_source_key(own, {}), "the startup seed key follows the selected add-on UI")
	var other_pack: Dictionary = own.duplicate(true)
	other_pack["pack_id"] = "88".repeat(32)
	check(PACK.section_of(other_pack, addons, "ui").get("root") == "ui", "an add-on recorded for another pack never replaces a pack's own section")
	var unbound: Dictionary = {"ui":{"root":"ui49","manifest":"ui49/original_ui.json","manifest_sha256":"49".repeat(32)}}
	check(PACK.section_of(own, unbound, "ui").get("root") == "ui", "an unbound (v1) add-on entry does not replace the pack's own section")
	var bare: Dictionary = {"pack_id":pack_id,"tables":{"sha256":"aa".repeat(32)}}
	check(PACK.section_of(bare, unbound, "ui").get("root") == "ui49", "an unbound add-on entry still fills a missing section")
	var crafted: String = BASE.path_join("crafted")
	DirAccess.make_dir_recursive_absolute(crafted)
	check(PACK.record_addon_sections(crafted, {"ui":ui_section}) and not PACK.read_addons(crafted).get("ui", {}).has("pack_id"), "a declared pack_id is never recorded without the installer binding it")

	# GC: the pack's own ui/ goes only once a bound add-on replaced it.
	var gc_root: String = BASE.path_join("gc_replaced")
	var gc_pack: String = "9a".repeat(32)
	var gc_descriptor: Dictionary = {"pack_id":gc_pack,"game_pack":{},"ui":{"root":"ui","manifest":"ui/original_ui.json","manifest_sha256":"19".repeat(32)},
		"ui_icons":{"root":"ui_icons","manifest":"ui_icons/icon-selection.json","manifest_sha256":"1c".repeat(32)},"tables":{"path":"tables/source.zip"}}
	var bound_ui: Dictionary = {"root":"ui51","manifest":"ui51/original_ui.json","manifest_sha256":sha(ui_bytes),"pack_id":gc_pack}
	var gc_case := func(addons: Dictionary, with_manifest: bool, done: bool, extra: Dictionary = {}) -> bool:
		remove_tree(gc_root)
		var gc_written: Dictionary = gc_descriptor.duplicate(true)
		gc_written.merge(extra, true)
		write_file(gc_root.path_join("source523_pack.json"), JSON.stringify(gc_written).to_utf8_buffer())
		write_file(gc_root.path_join("installed_parts.json"), JSON.stringify({"pack_id":gc_pack,"parts":1,"done":[1] if done else []}).to_utf8_buffer())
		write_file(gc_root.path_join(PACK.ADDONS), JSON.stringify(addons).to_utf8_buffer())
		write_file(gc_root.path_join("ui/original_ui.json"), PackedByteArray([5]))
		write_file(gc_root.path_join("ui/originals/a.csb"), PackedByteArray([6]))
		write_file(gc_root.path_join("ui_icons/icon-selection.json"), PackedByteArray([7]))
		if with_manifest: write_file(gc_root.path_join("ui51/original_ui.json"), ui_bytes)
		GC.run(gc_root, "boot", PackedStringArray(), BASE.path_join("gc_bake"))
		return not DirAccess.dir_exists_absolute(gc_root.path_join("ui"))
	check(gc_case.call({"ui":bound_ui}, true, true) and DirAccess.dir_exists_absolute(gc_root.path_join("ui51")) and FileAccess.file_exists(gc_root.path_join("ui_icons/icon-selection.json")), "GC removes the pack's ui/ a bound add-on replaced, nothing else")
	var unbound_ui: Dictionary = bound_ui.duplicate()
	unbound_ui.erase("pack_id")
	check(not gc_case.call({"ui":unbound_ui}, true, true), "an unbound add-on entry never frees the pack's folder")
	check(not gc_case.call({"ui":bound_ui}, false, true), "the pack's folder stays while the add-on's manifest is missing")
	check(not gc_case.call({"ui":bound_ui}, true, false), "the pack's folder stays during an unfinished install")
	check(not gc_case.call({"ui":bound_ui}, true, true, {"lobby":{"root":"ui/lobby","manifest":"ui/lobby/original_ui.json","manifest_sha256":"1d".repeat(32)}}), "a folder another selection reads stays")
	remove_tree(gc_root)

	# User data GC: only derived leftovers go.
	write_file(target.path_join("incoming-7.zip"), PackedByteArray([1]))
	write_file(target.path_join("startup-recovery-download.zip.part"), PackedByteArray([1]))
	write_file(target.path_join("cooked/v1/old.twca"), PackedByteArray([1, 2]))
	write_file(target.path_join("cooked-feedback/" + "ee".repeat(32) + "/x.twca"), PackedByteArray([1]))
	write_file(target.path_join("startup_bakes/" + "ab".repeat(32) + "/a.bin"), PackedByteArray([1, 2, 3]))
	write_file(target.path_join("saves_like.json"), "{}".to_utf8_buffer())
	var bake: String = BASE.path_join("bake")
	write_file(bake.path_join("definitions_x.json"), JSON.stringify({"file":"definitions_x.g0123456789abcdef.bin"}).to_utf8_buffer())
	write_file(bake.path_join("definitions_x.g0123456789abcdef.bin"), PackedByteArray([1]))
	write_file(bake.path_join("definitions_x.gfedcba9876543210.bin"), PackedByteArray([1, 2]))
	write_file(bake.path_join("definitions_y.g1111111111111111.bin.part"), PackedByteArray([1]))
	var install_result: Dictionary = GC.run(target, "install", PackedStringArray(), bake)
	check(FileAccess.file_exists(bake.path_join("definitions_x.gfedcba9876543210.bin")), "an install never touches the bake folder")
	var result: Dictionary = GC.run(target, "boot", PackedStringArray(), bake)
	check(int(install_result.get("install", {}).get("files", 0)) == 2, "copied ZIPs and download leftovers are removed")
	check(not DirAccess.dir_exists_absolute(target.path_join("cooked/v1")) and FileAccess.file_exists(target.path_join("cooked/v2/actors/a.twca")), "older cooked generations go, the current one stays")
	check(not DirAccess.dir_exists_absolute(target.path_join("cooked-feedback/" + "ee".repeat(32))), "another feedback generation goes")
	check(not DirAccess.dir_exists_absolute(target.path_join("startup_bakes/" + "ab".repeat(32))), "startup seeds no pin names go")
	check(DirAccess.dir_exists_absolute(target.path_join("startup_bakes/" + seed_index)), "an add-on's seed folder stays")
	check(FileAccess.file_exists(target.path_join("saves_like.json")) and FileAccess.file_exists(target.path_join("source523_pack.json")) and FileAccess.file_exists(target.path_join("tables/source.zip")), "other files and the installed pack stay")
	check(FileAccess.file_exists(bake.path_join("definitions_x.g0123456789abcdef.bin")) and not FileAccess.file_exists(bake.path_join("definitions_x.gfedcba9876543210.bin")) and not FileAccess.file_exists(bake.path_join("definitions_y.g1111111111111111.bin.part")), "only bake generations nothing points to go")
	check(int(result.get("bake", {}).get("files", 0)) == 2, "GC reports what it removed")
	paused = false
	remove_tree(BASE)
	print("GAME_PACK_INSTALL_RESULT " + JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
