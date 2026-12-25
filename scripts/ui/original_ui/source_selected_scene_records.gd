extends RefCounted
## Selected A2 includes decoded 523 records even when the small UI52
## scene list omits them. Borrow only the installed HUD's verified assets.
## Keep the overlay local to this window. Never mutate the shared manifest.
const Source=preload("res://scripts/ui/original_ui/source_pack.gd")
const Scope=preload("res://scripts/ui/original_ui/source_complete_ui_scope.gd")
const Images=preload("res://scripts/ui/source523_image_assets.gd")
const INDEX_BYTES=193507654
const BASE="5cfa18bb592e9aeacbf1a2ea2a6a79e706c006c4b6318a9b10cf38da980b5be2"

## Whether the files selected() reads are installed, without reading them.
static func present(base: RefCounted) -> bool:
	if base==null or base.manifest_sha256!=BASE:return false
	var choice: Dictionary=Images.original_ui_selection(OS.get_cmdline_user_args(),
		OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS"),OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS_SHA256"))
	if choice.get("sha256")!=Scope.SELECTION_SHA:return false
	var index:=FileAccess.open(str(choice.path).get_base_dir().path_join("complete_pack/original_ui.json"),FileAccess.READ)
	return index!=null and index.get_length()==INDEX_BYTES

static func selected(base: RefCounted, spans: Dictionary, slots: Dictionary) -> RefCounted:
	if base==null or spans.is_empty():return null
	if base.manifest_sha256!=BASE:return null
	var choice: Dictionary=Images.original_ui_selection(OS.get_cmdline_user_args(),
		OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS"),OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS_SHA256"))
	if choice.get("sha256")!=Scope.SELECTION_SHA:return null
	var path: String=choice.path
	if not FileAccess.file_exists(path) or FileAccess.get_sha256(path)!=Scope.SELECTION_SHA:return null
	var index:=FileAccess.open(path.get_base_dir().path_join("complete_pack/original_ui.json"),FileAccess.READ)
	if index==null or index.get_length()!=INDEX_BYTES:return null
	var scenes: Dictionary={}
	for member: String in spans:
		var span: Array=spans[member]
		index.seek(span[0])
		var bytes:=index.get_buffer(span[1])
		if bytes.size()!=span[1] or Source._sha256(bytes)!=span[2]:return null
		var parsed: Variant=JSON.parse_string(bytes.get_string_from_utf8())
		if not parsed is Dictionary or not parsed.get("nodeTree") is Dictionary:return null
		scenes[member]=parsed
	var subset: Dictionary={"scenes":scenes,"atlases":base.manifest.atlases,"files":base.manifest.files,
		"externally_bound_texture_nodes":slots}
	var scoped:=Source.new()
	scoped._adopt(subset,base.root,base.manifest_sha256)
	return scoped
