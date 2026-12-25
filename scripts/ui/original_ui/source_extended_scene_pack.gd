extends "res://scripts/ui/original_ui/source_pack.gd"
## The open UI pack plus scene records it does not list, for one window.
## - spans: records in the installed complete manifest (source_selected_scene_records).
## - files: records a pack add-on carries under ui_icons/extra_scenes/ (decoded
##   from the original .csb when the add-on is built, tools/pack/make_addon_pack.py).
## - wider: records of the base pack that the window gives back more of their
##   original nodes (their node scope follows the record).
## Every record is read by exact length and SHA-256. One missing or different
## record gives null, and the window stays as it is without them.
## Scenes, pictures and fonts of the base pack are shared, not opened or decoded
## a second time; its manifest is never changed.
const Records=preload("res://scripts/ui/original_ui/source_selected_scene_records.gd")
const EXTRA_ROOT="extra_scenes"
var _extra: Dictionary={}

static func over(base: RefCounted, spans: Dictionary, files: Dictionary={}, wider: Dictionary={}) -> RefCounted:
	if base==null:return null
	var extra: Dictionary={}
	# The small files first: a phone without the add-on stops here.
	for member: String in files:
		var record: Dictionary=_extra_file(member,files[member])
		if record.is_empty():return null
		extra[member]=record
	if not spans.is_empty():
		var listed: RefCounted=Records.selected(base,spans,{})
		if listed==null:return null
		extra.merge(listed.manifest.scenes)
	extra.merge(wider)
	# A window that already reads wider records keeps them.
	if "_extra" in base:extra.merge(base._extra)
	var value: Dictionary=base.manifest.duplicate()
	value.scenes=base.manifest.scenes.duplicate()
	value.scenes.merge(extra,true)
	value.node_scopes=base.manifest.get("node_scopes",{}).duplicate()
	for member: String in wider:value.node_scopes[member]=wider[member].get("_selected_source_offsets",[])
	var pack: RefCounted=new()
	pack._adopt(value,base.root,base.manifest_sha256)
	pack._extra=extra
	pack._records=base._records
	pack._texture_cache=base._texture_cache
	pack._fonts=base._fonts
	pack._bitmap_fonts=base._bitmap_fonts
	return pack

func scene(member: String) -> Dictionary:
	return _extra[member].duplicate(true) if _extra.has(member) else super.scene(member)

func scope_input(member: String) -> Dictionary:
	return {"tree":_extra[member],"owned":false} if _extra.has(member) else super.scope_input(member)

static func _extra_file(member: String, pin: Array) -> Dictionary:
	var choice: Dictionary=Records.Images.original_ui_selection(OS.get_cmdline_user_args(),
		OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS"),OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS_SHA256"))
	if choice.get("sha256")!=Records.Scope.SELECTION_SHA:return {}
	var file:=FileAccess.open(str(choice.path).get_base_dir().path_join(EXTRA_ROOT).path_join(member.get_basename()+".json"),FileAccess.READ)
	if file==null or file.get_length()!=int(pin[0]):return {}
	var bytes:=file.get_buffer(int(pin[0]))
	if bytes.size()!=int(pin[0]) or _sha256(bytes)!=pin[1]:return {}
	var parsed: Variant=JSON.parse_string(bytes.get_string_from_utf8())
	return parsed if parsed is Dictionary and parsed.get("nodeTree") is Dictionary else {}
