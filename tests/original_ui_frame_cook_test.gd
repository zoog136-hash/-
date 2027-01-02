extends SceneTree
## Device-cooked original UI frames (scripts/ui/original_ui/source_frame_cook.gd).
## Synthetic pages; with the pack, frames of the real atlases too. A cooked
## frame is the frame the original path cuts, pixel for pixel, read without its
## page; a changed, damaged or foreign file is never used.
const PACK = preload("res://scripts/ui/original_ui/source_pack.gd")
const COOK = preload("res://scripts/ui/original_ui/source_frame_cook.gd")
const PAGES = preload("res://scripts/ui/original_ui/source_page_cook.gd")
const CACHE = preload("res://scripts/ui/original_ui/source_pack_page_cache.gd")
const PREWARM = preload("res://scripts/ui/original_ui/source_window_prewarm.gd")
const VERIFIED = preload("res://scripts/resources/verified_file_memo.gd")
const PAGE = "UI/Atlas.png"
const PLIST = "UI/Atlas.plist"
const FRAMES = {
	"plain":{"rect":[0,0,20,10],"source_rect":[0,0,20,10],"source_size":[20,10],"rotated":false},
	"trimmed":{"rect":[4,12,9,7],"source_rect":[3,2,9,7],"source_size":[16,12],"rotated":false},
	"rotated":{"rect":[21,2,12,5],"source_rect":[1,1,12,5],"source_size":[14,8],"rotated":true}}
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_UI_FRAME_COOK_FAIL: ", label)
	return ok

func _page(path: String, seed: int) -> String:
	var image := Image.create(64, 48, false, Image.FORMAT_RGBA8)
	for y: int in 48:
		for x: int in 64: image.set_pixel(x, y, Color8((x * 37 + y * 11 + seed) % 256, (x * 5 + y * 53) % 256, (x * 91 + y * 7) % 256, [0, 1, 77, 128, 200, 255][(x + y * 3) % 6]))
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	image.save_png(path)
	return FileAccess.get_sha256(path)

func _open(root: String, sha: String) -> RefCounted:
	CACHE.reset()
	VERIFIED.clear()
	COOK._stamps.clear()
	COOK.counters.clear()
	var pack: RefCounted = PACK.new()
	pack.manifest = {"files":{PAGE:{"sha256":sha,"bytes":FileAccess.get_size(root.path_join("originals").path_join(PAGE))}},"atlases":{PLIST:{"page":PAGE,"frames":FRAMES}}}
	pack.root = root
	pack.manifest_sha256 = "c".repeat(64)
	return pack

func _pictures(pack: RefCounted) -> Dictionary:
	var found: Dictionary = {}
	for cocos: bool in [true, false]:
		for name: String in FRAMES: found["%s %s" % [name, cocos]] = _look(pack.texture({"path":name,"plistFile":PLIST,"resourceType":1}, cocos))
		found["page %s" % cocos] = _look(pack.texture({"path":PAGE,"plistFile":"","resourceType":0}, cocos))
	return found

static func _look(texture: Texture2D) -> Array:
	if texture == null: return []
	var image: Image = texture.get_image()
	return [image.get_size(), image.get_format(), image.get_data(), texture.get_meta("cocos_premultiplied", null)]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var base: String = "user://original_ui_frame_cook_test_%d" % Time.get_ticks_usec()
	PAGES.root_override = base.path_join("cooked")
	PAGES.enabled = true
	var file: String = base.path_join("originals").path_join(PAGE)
	var sha: String = _page(file, 3)
	var old: String = COOK.root().path_join("0123456789abcdef/aa")
	DirAccess.make_dir_recursive_absolute(old)
	FileAccess.open(old.path_join("old.twuf"), FileAccess.WRITE).store_string("old")
	var first: Dictionary = _pictures(_open(base, sha))
	check(first.values().all(func(look: Array) -> bool: return not look.is_empty()) and int(COOK.counters.get("hit", 0)) == 0, "every frame is cut from its page first")
	COOK.finish()
	PAGES.finish()
	check(not DirAccess.dir_exists_absolute(old.get_base_dir()), "frames of another cutting code are removed")
	# A worker cuts the same pictures (source_window_prewarm.gd, a due scene).
	PAGES.enabled = false
	var borrowed: RefCounted = _open(base, sha)
	var references: Array = [{"path":PAGE,"plistFile":"","resourceType":0}, {"path":"none","plistFile":PLIST,"resourceType":1}]
	for name: String in FRAMES: references.append({"path":name,"plistFile":PLIST,"resourceType":1})
	var work: Dictionary = {"path":file,"bytes":FileAccess.get_size(file),"sha":sha,"modified":FileAccess.get_modified_time(file),"cut":references.map(borrowed.cut_spec)}
	PREWARM._load_page(work)
	PAGES.enabled = true
	check(work.cuts[1] == null, "a frame the atlas does not hold gives no picture")
	var adopted: Dictionary = {}
	for index: int in [0, 2, 3, 4]: adopted[PAGE if index == 0 else references[index].path] = _look(borrowed.adopt_cut(references[index], work.cuts[index], work.pma))
	check(adopted[PAGE] == first["page true"] and FRAMES.keys().all(func(name: String) -> bool: return adopted[name] == first[name + " true"]), "the worker's cuts are the same pictures")
	check(references.all(func(reference: Dictionary) -> bool: return reference.path == "none" or _look(borrowed.texture(reference, true)) == adopted[reference.path]) and borrowed._pages.is_empty(), "a window then finds them without the page")
	COOK.finish()
	# The whole page in straight pixels stays the page cook's own.
	var pack: RefCounted = _open(base, sha)
	check(_pictures(pack) == first and int(COOK.counters.get("hit", 0)) == FRAMES.size() * 2 + 1, "the same pictures come back cooked: %s" % str(COOK.counters))
	pack = _open(base, sha)
	for cocos: bool in [true, false]: pack.texture({"path":"rotated","plistFile":PLIST,"resourceType":1}, cocos)
	check(pack._pages.is_empty() and pack.frame_is_cooked({"path":"trimmed","plistFile":PLIST}) and pack.frame_is_cooked({"path":PAGE}) and not pack.frame_is_cooked({"path":"none","plistFile":PLIST}), "a cooked frame does not touch its page")
	# A damaged file is removed, the page serves and cooks it again.
	var identity: String = COOK.identity(sha, FRAMES.plain, true)
	var path: String = COOK.path_for(identity)
	var good: PackedByteArray = FileAccess.get_file_as_bytes(path)
	for at: int in [9, good.size() - 1]:
		var bad: PackedByteArray = good.duplicate()
		bad[at] = bad[at] ^ 0x5a
		_store(path, bad)
		pack = _open(base, sha)
		check(_look(pack.texture({"path":"plain","plistFile":PLIST,"resourceType":1}, true)) == first["plain true"] and int(COOK.counters.get("sha", 0)) == 1 and not pack._pages.is_empty(), "a file changed at byte %d is refused, the page serves" % at)
		COOK.finish()
		check(FileAccess.get_file_as_bytes(path) == good, "and is cooked again")
	var other: String = COOK.identity(sha, FRAMES.trimmed, true)
	_store(COOK.path_for(other), good)
	check(COOK.read(other, file) == null and not FileAccess.file_exists(COOK.path_for(other)), "another frame's file is refused")
	check(COOK.identity(sha, FRAMES.plain, false) != identity and COOK.identity("d".repeat(64), FRAMES.plain, true) != identity and COOK.identity("x", FRAMES.plain, true).is_empty(), "page, cut and pixel mode name a frame")
	# A replaced original is refused as before, cooked frames or not.
	OS.delay_msec(1100)
	_page(file, 9)
	pack = _open(base, sha)
	check(pack.texture({"path":"plain","plistFile":PLIST,"resourceType":1}, true) == null and int(COOK.counters.get("original_changed", 0)) == 1, "a changed page fails closed")
	_packed_rows(base)
	_limits(base)
	PAGES.enabled = false
	check(not COOK.enabled() and COOK.read(identity, file) == null, "off with the page cook")
	PAGES.enabled = true
	_real(base)
	COOK.finish()
	PAGES.finish()
	var partial: Dictionary = {} if not _pack_dir().is_empty() else {"skipped":true,"skip_reason":"partial: pack-only part not run (frames of the real atlases)"}
	print("ORIGINAL_UI_FRAME_COOK_RESULT ", JSON.stringify({"checks":checks,"failures":failures}.merged(partial)))
	quit(0 if failures.is_empty() else 1)

## The files stay under the limit, oldest first, this session's last; a device
## without room gets none, and a write that fails leaves nothing behind.
## Frames kept as whole numbers give back the same rows; any other shape stays.
func _packed_rows(base: String) -> void:
	var root: String = base.path_join("rows")
	var sha: String = _page(root.path_join("originals").path_join(PAGE), 3)
	var plain: Dictionary = JSON.parse_string(JSON.stringify(FRAMES, "", false))
	var odd: Dictionary = plain.duplicate(true)
	odd.trimmed.rect[0] = 4.5
	var short: Dictionary = {"plain": {"rect":[0.0, 0.0, 1.0, 1.0], "source_rect":[0.0, 0.0, 1.0, 1.0], "source_size":[1.0, 1.0]}}
	var given: Dictionary = {PLIST:{"page":PAGE,"frames":plain,"page_sha256":"x"}, "UI/odd.plist":{"page":PAGE,"frames":odd}, "UI/short.plist":{"page":PAGE,"frames":short}, "UI/none.plist":{"page":PAGE}}
	var before: PackedByteArray = var_to_bytes(given)
	var packed: Dictionary = PACK.FRAME_ROWS.pack(given)
	check(var_to_bytes(given) == before and packed.keys() == given.keys() and packed[PLIST].frame_rows is PackedInt32Array, "packing leaves the given atlases as they are")
	check(is_same(packed["UI/odd.plist"], given["UI/odd.plist"]) and is_same(packed["UI/short.plist"], given["UI/short.plist"]) and is_same(packed["UI/none.plist"], given["UI/none.plist"]), "a frame of another shape keeps its atlas unpacked")
	check(is_same(PACK.FRAME_ROWS.pack(packed)[PLIST], packed[PLIST]) and packed[PLIST].frames.has("rotated") and not packed[PLIST].frames.has("absent"), "packing twice changes nothing and names are still asked")
	var same: bool = PACK.FRAME_ROWS.row(packed[PLIST], "absent").is_empty() and PACK.FRAME_ROWS.row({}, "plain").is_empty()
	for plist: String in given:
		for name: String in given[plist].get("frames", {}):
			same = same and var_to_bytes(PACK.FRAME_ROWS.row(packed[plist], name)) == var_to_bytes(given[plist].frames[name])
	check(same, "each row comes back with the same keys, order and number types")
	var pack: RefCounted = _open(root, sha)
	var expected: Dictionary = _pictures(pack)
	pack = _open(root, sha)
	pack.manifest.atlases = PACK.FRAME_ROWS.pack({PLIST:{"page":PAGE,"frames":plain}})
	check(pack.manifest.atlases[PLIST].has("frame_rows") and _pictures(pack) == expected and not [] in expected.values(), "packed frames cut the same pictures")

func _limits(base: String) -> void:
	PAGES.root_override = base.path_join("limits")
	var page: String = base.path_join("originals").path_join(PAGE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var ids: Array = []
	COOK._stamps.clear()
	COOK._used.clear()
	COOK.max_bytes = 60000
	var cook: Callable = func(index: int) -> String:
		var pixels := PackedByteArray()
		for _i: int in 64 * 40 * 4: pixels.append(rng.randi() & 255) # about 10 KB, not compressible
		var id: String = ("%d" % index).sha256_text()
		COOK.submit(id, Image.create_from_data(64, 40, false, Image.FORMAT_RGBA8, pixels), false, page)
		COOK.finish()
		return id
	for index: int in 5: ids.append(cook.call(index))
	COOK._used.clear() # the next session, which shows only the first one
	check(COOK.read(ids[0], page) != null and ids.all(func(id: String) -> bool: return COOK.has(id)), "five frames fit")
	OS.delay_msec(1100)
	ids.append(cook.call(5))
	check(COOK.has(ids[0]) and COOK.has(ids[5]) and ids.filter(func(id: String) -> bool: return COOK.has(id)).size() < 6 and _bytes(COOK.root()) <= COOK.max_bytes, "over the limit older files go, not the one in use: %d bytes" % _bytes(COOK.root()))
	for index: int in range(6, 14): cook.call(index)
	check(_bytes(COOK.root()) <= COOK.max_bytes and COOK._stored == _bytes(COOK.root()), "a session that shows more than the limit stops at it: %d" % COOK._stored)
	COOK.max_bytes = COOK.DEFAULT_MAX_BYTES
	COOK.min_free_bytes = 1 << 60
	check(not COOK.has(cook.call(20)), "a device short of storage gets no new file")
	COOK.min_free_bytes = COOK.MIN_FREE_BYTES
	# The folder of this frame cannot be made: a file stands in its place.
	var blocked: String = COOK.path_for("21".sha256_text()).get_base_dir()
	DirAccess.remove_absolute(blocked)
	for name: String in DirAccess.get_files_at(blocked) if DirAccess.dir_exists_absolute(blocked) else PackedStringArray(): DirAccess.remove_absolute(blocked.path_join(name))
	DirAccess.remove_absolute(blocked)
	FileAccess.open(blocked, FileAccess.WRITE).store_string("x")
	var size: int = _bytes(COOK.root())
	check(not COOK.has(cook.call(21)) and _bytes(COOK.root()) == size and COOK.read(cook.call(22), page) != null, "a failed write leaves nothing and the next frame is cooked")
	# A write cut off by the end of the process.
	var torn: String = COOK.path_for(ids[0]).get_base_dir().path_join("torn.twuf.tmp1_1")
	_store(torn, PackedByteArray([1, 2, 3]))
	COOK._swept = ""
	cook.call(23)
	check(not FileAccess.file_exists(torn), "a torn file is removed")
	PAGES.root_override = base.path_join("cooked")

static func _bytes(folder: String) -> int:
	var total: int = 0
	for name: String in DirAccess.get_files_at(folder): total += int(FileAccess.get_size(folder.path_join(name))) if name.contains(".twuf") else 0
	for name: String in DirAccess.get_directories_at(folder): total += _bytes(folder.path_join(name))
	return total

func _store(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()

func _pack_dir() -> String:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--source523-pack="): return argument.trim_prefix("--source523-pack=").path_join("ui")
	return ""

## Forty frames spread over each of the first atlases: cooked equals cut.
func _real(base: String) -> void:
	var dir: String = _pack_dir()
	if dir.is_empty(): return
	var receipt: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("receipt.json")))
	CACHE.reset()
	var pack: RefCounted = PACK.new()
	if not check(receipt is Dictionary and pack.open(dir, str(receipt.manifest_sha256)).get("ok", false), "the real pack opens"): return
	var compared: int = 0
	for plist: String in ["UI/UI_Resource/Atlas_Common.plist", "UI/UI_Resource/Atlas_Common2.plist", "UI/UI_Resource/Atlas_SkillTree.plist", "UI/UI_Resource/Atlas_Shop.plist"]:
		var atlas: Dictionary = pack.manifest.atlases.get(plist, {})
		var names: Array = atlas.get("frames", {}).keys()
		var references: Array = []
		for index: int in range(0, names.size(), maxi(1, names.size() / 40)): references.append({"path":names[index],"plistFile":plist.trim_prefix("UI/"),"resourceType":1})
		COOK.counters.clear()
		var cut: Array = references.map(func(reference: Dictionary) -> Array: return _look(pack.texture(reference, true)))
		COOK.finish()
		pack.trim_texture_cache(0)
		CACHE._frames.clear()
		COOK.counters.clear()
		var again: Array = references.map(func(reference: Dictionary) -> Array: return _look(pack.texture(reference, true)))
		check(not references.is_empty() and cut == again and not [] in cut and int(COOK.counters.get("hit", 0)) == references.size(), "%s: %d cooked frames are the cut ones: %s" % [plist.get_file(), references.size(), str(COOK.counters)])
		compared += references.size()
	check(compared > 100, "enough real frames were compared: %d" % compared)
	# Every frame of the pack comes back as the bake holds it.
	var meta: Variant = pack._records.read("meta") if pack._records != null else null
	if not check(meta is Dictionary, "the baked manifest reads"): return
	var frames: int = 0
	var wrong: Array = []
	for plist: String in meta.atlases:
		var held: Dictionary = pack.manifest.atlases[plist]
		if not held.has("frame_rows") or held.frames.keys() != meta.atlases[plist].frames.keys(): wrong.append(plist)
		for name: String in meta.atlases[plist].frames:
			frames += 1
			if var_to_bytes(PACK.FRAME_ROWS.row(held, name)) != var_to_bytes(meta.atlases[plist].frames[name]): wrong.append(plist + ":" + name)
	check(frames > 6000 and wrong.is_empty(), "%d packed frames equal the originals: %s" % [frames, str(wrong.slice(0, 5))])
