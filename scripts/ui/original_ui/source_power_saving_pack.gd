extends "res://scripts/ui/original_ui/source_extended_scene_pack.gd"
## The open UI pack for the 절전 모드 screen: its scene records, and the loose
## pictures only that screen uses (the light running over the HP and MP bars
## and the level font) from the installed complete original UI, each pinned by
## size and SHA-256 in INDEX. Everything else is the base pack's own. A game
## pack built before this screen carries the records and the lights but not the
## font (game-47cdd35e with a22): holds() tells the screen what to leave out.
const LIGHTS="UI/Effect/"
const FONTS="UI/FontImg/"
const INDEX="res://data/ui/current523_power_saving_index.json"
const Plain=preload("res://scripts/ui/original_ui/source_pack.gd")
## The potion slot's picture place (source_main_potion_slot.gd fills the same).
const SLOTS={"UI/Main/Hud_AutoSlot.csb":[2236]}
var _loose: RefCounted

static func for_screen(base: RefCounted, spans: Dictionary) -> RefCounted:
	var wide: RefCounted=over(base,spans)
	if wide==null:return null
	var index: Variant=JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	if not index is Dictionary or not index.get("files") is Dictionary:return null
	var choice: Dictionary=Records.Images.original_ui_selection(OS.get_cmdline_user_args(),
		OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS"),OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS_SHA256"))
	var complete: String=str(choice.get("path","")).get_base_dir().path_join("complete_pack")
	# The font and the lights stand or fall each on its own.
	var held: Dictionary={}
	for folder: String in [FONTS,LIGHTS]:
		var part: Dictionary={}
		for member: String in index.files:
			if member.begins_with(folder):part[member]=index.files[member]
		if Plain._files_intact(complete,part).is_empty():held.merge(part)
	var loose: RefCounted=Plain.new()
	loose._adopt({"scenes":{},"atlases":{},"files":held},complete,FileAccess.get_sha256(INDEX))
	var value: Dictionary=wide.manifest.duplicate()
	var slots: Dictionary=value.get("externally_bound_texture_nodes",{}).duplicate()
	slots.merge(SLOTS)
	value["externally_bound_texture_nodes"]=slots
	var pack: RefCounted=new()
	pack._adopt(value,wide.root,wide.manifest_sha256)
	pack._extra=wide._extra
	pack._records=wide._records
	pack._texture_cache=wide._texture_cache
	pack._fonts=wide._fonts
	pack._bitmap_fonts=wide._bitmap_fonts
	pack._loose=loose
	return pack

## Whether the installed pack carries all files of LIGHTS or FONTS.
func holds(folder: String) -> bool:
	return _loose.manifest.files.keys().any(func(member: String) -> bool: return member.begins_with(folder))

func _is_loose(reference: Dictionary) -> bool:
	return str(reference.get("plistFile","")).is_empty() and _loose.manifest.files.has(_member(str(reference.get("path",""))))

func texture(reference: Dictionary, cocos_pixels: bool=false) -> Texture2D:
	return _loose.texture(reference,cocos_pixels) if _is_loose(reference) else super.texture(reference,cocos_pixels)

func bitmap_font(reference: Dictionary) -> Dictionary:
	return _loose.bitmap_font(reference) if _is_loose(reference) else super.bitmap_font(reference)
