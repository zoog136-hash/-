extends SceneTree
## Device-cooked original UI pages (scripts/ui/original_ui/source_page_cook.gd).
## Synthetic PNGs only (no private pack). A page is cooked only after the
## original path verified its bytes; a later read returns the identical RGBA8
## pixels and PMA flag without the PNG hash/decode, and any cooked file that
## is tampered, mislabeled or older than its original is never used.
const PACK = preload("res://scripts/ui/original_ui/source_pack.gd")
const COOK = preload("res://scripts/ui/original_ui/source_page_cook.gd")
const VERIFIED = preload("res://scripts/resources/verified_file_memo.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_UI_PAGE_COOK_FAIL: ", label)

func _write_png(path: String, rgba: bool, seed: int) -> String:
	var image := Image.create(37 + seed, 29, false, Image.FORMAT_RGBA8 if rgba else Image.FORMAT_RGB8)
	for y: int in image.get_height():
		for x: int in image.get_width():
			image.set_pixel(x, y, Color8((x * 37 + y * 11 + seed) % 256, (x * 5 + y * 53) % 256, (x * 91 + y * 7) % 256, [0, 1, 77, 128, 200, 255][(x + y * 3) % 6] if rgba else 255))
	image.save_png(path)
	return FileAccess.get_sha256(path)

func _initialize() -> void:
	var base: String = "user://original_ui_page_cook_test_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(base.path_join("pages"))
	COOK.root_override = base.path_join("cooked")
	COOK.enabled = true
	var pack = PACK.new()
	for rgba: bool in [true, false]:
		var label: String = "rgba" if rgba else "rgb"
		var member: String = "UI/%s.png" % label
		var path: String = base.path_join("pages").path_join(member.get_file())
		var sha: String = _write_png(path, rgba, 3 if rgba else 5)
		VERIFIED.clear()
		COOK.counters.clear()
		var first: Image = pack._read_verified_page(path, sha, member)
		check(first != null and first.get_format() == Image.FORMAT_RGBA8, label + ": original path decodes")
		COOK.finish()
		var cooked_path: String = COOK.path_for(sha)
		check(FileAccess.file_exists(cooked_path), label + ": verified page cooked on a worker")
		VERIFIED.clear()
		var second: Image = pack._read_verified_page(path, sha, member)
		check(int(COOK.counters.get("hit", 0)) == 1, label + ": next read uses the cooked page")
		check(second != null and second.get_size() == first.get_size() and second.get_data() == first.get_data(), label + ": identical RGBA8 pixels")
		check(second != null and second.get_meta("cocos_png_pma", null) == first.get_meta("cocos_png_pma", null) and first.get_meta("cocos_png_pma", null) == rgba, label + ": identical Cocos PMA flag")
		# The worker warm path always hashes the original itself (it already runs
		# off the main thread) and cooks what it verified.
		DirAccess.remove_absolute(cooked_path)
		var work: Dictionary = {"path":path, "sha":sha, "bytes":FileAccess.get_size(path), "modified":FileAccess.get_modified_time(path)}
		PACK._decode_menu_page(work)
		check(work.get("image") is Image and (work.image as Image).get_data() == first.get_data() and int(COOK.counters.get("hit", 0)) == 1, label + ": menu warm worker decodes the verified original")
		check(COOK.read(sha, path) != null, label + ": menu warm worker cooks the page it verified")
		# Tampered payload: rejected (deleted), the original path still serves.
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(cooked_path)
		bytes[bytes.size() - 1] = bytes[bytes.size() - 1] ^ 0x5a
		var file := FileAccess.open(cooked_path, FileAccess.WRITE)
		file.store_buffer(bytes)
		file.close()
		VERIFIED.clear()
		check(COOK.read(sha, path) == null and int(COOK.counters.get("cooked_ui_page_sha", 0)) == 1 and not FileAccess.file_exists(cooked_path), label + ": tampered cooked payload is refused and removed")
		var third: Image = pack._read_verified_page(path, sha, member)
		check(third != null and third.get_data() == first.get_data(), label + ": original path after a refused cook")
		COOK.finish()
		check(FileAccess.file_exists(cooked_path), label + ": cooked again from verified bytes")
		# A cooked file under another original's name is refused.
		var other: String = "f".repeat(64)
		DirAccess.copy_absolute(cooked_path, COOK.path_for(other))
		check(COOK.read(other, path) == null and not FileAccess.file_exists(COOK.path_for(other)), label + ": original SHA-256 in the header must match")
		# The original replaced after cooking: the cooked page is not used and
		# the old pin fails closed on the normal path.
		_write_png(path, rgba, 11)
		VERIFIED.clear()
		COOK.counters.clear()
		check(COOK.read(sha, path) == null and int(COOK.counters.get("original_changed", 0)) == 1, label + ": changed original stamp bypasses the cooked page")
		check(pack._read_verified_page(path, sha, member) == null and pack.last_error == "source_hash_or_size:" + member, label + ": changed original still fails closed")
		COOK.finish()
	# Malformed inputs never cook.
	check(COOK.encode(PackedByteArray([1, 2, 3]), 1, 1, false, "a".repeat(64), [1, 1]).is_empty(), "size mismatch is not encoded")
	check(COOK.encode(PackedByteArray([1, 2, 3, 4]), 1, 1, false, "XYZ", [1, 1]).is_empty() and COOK.path_for("XYZ").is_empty(), "invalid original SHA is not encoded")
	# Off: neither read nor cook.
	COOK.enabled = false
	var off_path: String = base.path_join("pages/off.png")
	var off_sha: String = _write_png(off_path, true, 7)
	var off_image: Image = pack._read_verified_page(off_path, off_sha, "UI/off.png")
	COOK.finish()
	check(off_image != null and not FileAccess.file_exists(COOK.path_for(off_sha)), "disabled: original path only, nothing cooked")
	COOK.enabled = true
	var source: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_pack.gd")
	check(source.contains("var cooked: Image=PAGE_COOK.read(expected_sha,path)") and source.contains("if original!=null: PAGE_COOK.submit(original,expected_sha,path)"), "source_pack reads cooked pages and cooks only verified originals")
	print("ORIGINAL_UI_PAGE_COOK_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
