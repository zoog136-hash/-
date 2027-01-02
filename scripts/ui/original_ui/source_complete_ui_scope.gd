extends RefCounted
## Read a verified scene scope from the installed complete 523 UI.
const Pack = preload("res://scripts/ui/original_ui/source_pack.gd")
const Images = preload("res://scripts/ui/source523_image_assets.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const SELECTION_SHA = "1db371078b85599ce124dee1c825ec088c43f00ab0abe61404a855934089e027"
const MANIFEST_SHA = "121efdebdb481b6630972507aabba4ed434972795f38266ac86525495d4d2eb5"

static func _selection_path() -> String:
	var selection: Dictionary = Images.original_ui_selection(OS.get_cmdline_user_args(),
		OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS"), OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS_SHA256"))
	if selection.get("sha256") != SELECTION_SHA: return ""
	var path: String = ProjectSettings.globalize_path(str(selection.get("path", "")))
	return path if FileAccess.file_exists(path) and FileAccess.get_sha256(path) == SELECTION_SHA else ""

static func open_selected(index_file: String) -> RefCounted:
	var started: int = FRAME_HITCH.now()
	var path: String = _selection_path()
	if path.is_empty(): return null
	var result: RefCounted = read_installed(path.get_base_dir().path_join("complete_pack"), index_file)
	FRAME_HITCH.detail("ui.scope_open", started)
	return result

## The complete UI is chosen and its selection file is there; its contents are
## checked by the read itself.
static func selected() -> bool:
	var selection: Dictionary = Images.original_ui_selection(OS.get_cmdline_user_args(),
		OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS"), OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS_SHA256"))
	return selection.get("sha256") == SELECTION_SHA and FileAccess.file_exists(ProjectSettings.globalize_path(str(selection.get("path", ""))))

static func read_installed(root: String, index_file: String) -> RefCounted:
	return adopt(_checked(root, index_file))

## Worker: what open_selected() reads and checks, touching no shared pack
## state; adopt() makes the pack of it on the main thread. {} = not usable.
static func read_selected(index_file: String) -> Dictionary:
	var path: String = _selection_path()
	return {} if path.is_empty() else _checked(path.get_base_dir().path_join("complete_pack"), index_file)

static func adopt(read: Dictionary) -> RefCounted:
	if read.is_empty(): return null
	var result := Pack.new()
	result._adopt(read.scope, read.root, read.sha)
	return result

static func _checked(root: String, index_file: String) -> Dictionary:
	var index: Variant = JSON.parse_string(FileAccess.get_file_as_string(index_file))
	if not index is Dictionary or index.get("source_manifest_sha256") != MANIFEST_SHA: return {}
	var file := FileAccess.open(root.path_join("original_ui.json"), FileAccess.READ)
	if file == null or file.get_length() != index.manifest_bytes: return {}
	var subset: Dictionary = {"schema":"twilight-original-ui-v1", "blockers":[], "scenes":{}, "atlases":{}, "files":index.files}
	for section: String in ["scenes", "atlases"]:
		for member: String in index[section]:
			var entry: Array = index[section][member]
			file.seek(int(entry[0]))
			var bytes: PackedByteArray = file.get_buffer(int(entry[1]))
			if bytes.size() != int(entry[1]) or Pack._sha256(bytes) != entry[2]: return {}
			var value: Variant = JSON.parse_string(bytes.get_string_from_utf8())
			if not value is Dictionary: return {}
			subset[section][member] = value
	file.close()
	# Every file as the main pack checks its own: a file this device already
	# hashed is not read again while it is unchanged. MANIFEST.verify() hashes
	# its "files" on every call (16 MB for the death popup, in the hit's frame),
	# so it is given only the scene records it compares.
	if not index.get("files") is Dictionary or not Pack._files_intact(root, index.files).is_empty(): return {}
	var checked: Dictionary = subset.duplicate(false)
	checked.files = {}
	for member: String in subset.scenes:
		if index.files.has(member): checked.files[member] = index.files[member]
	if not Pack.MANIFEST.verify(checked, root).is_empty(): return {}
	return {"scope":subset, "root":root, "sha":FileAccess.get_sha256(index_file)}
