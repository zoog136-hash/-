extends RefCounted
## The player's alignment (성향치) on the original HUD:
## Hud_CharInfo Nd_Stat holds one group per state, each with its icon and its
## Text_Stat_Value number, above the HP bar.
##
## Stage: the original 523 AlignmentSection rows. The table is on the user's
## cut list (current523_cut_tables.gd, 2026-11-10) and stays there; its ranges
## are written out here to choose the picture; the stage effects are in
## scripts/ai_users/alignment_buff523.gd. AI users go on judging with their own rule (ai_user_rules.json:
## -500 and below is chaotic), so -1 to -499 shows the chaotic icon here while
## the name colour and AI users still treat the player as neutral.
##
## TWILIGHT 해석: the number keeps its sign (the authored sample is "8888"; the
## client code that writes it is not in the pack). Left out: the particles of
## the two High groups and the icon pulse clips (they would step every frame),
## the Btn_Tip_Stat hint and Fx_Alignment_Change.
##
## The main UI pack holds this member without these nodes. Their records are
## read from the complete pack's manifest (original_ui.json, always installed),
## at the pinned bytes of the index; the member's own CSB file is not needed,
## its identity is the one the main pack already verified. The pictures
## (Atlas_Hud), the font and the header position come from the main pack.
## Only the shown group is built; the ten groups' records stay packed.
const COMPLETE=preload("res://scripts/ui/original_ui/source_complete_ui_scope.gd")
const Images=preload("res://scripts/ui/source523_image_assets.gd")
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const INDEX="res://data/ui/current523_alignment_index.json"
const MEMBER="UI/Main/Hud_CharInfo.csb"
const ND_STAT=21368
## [AlignmentSection ID, AlignmentMin, AlignmentMax, group]
const SECTIONS: Array=[
	[13,-32768,-30000,"chaotic_high"],
	[12,-29999,-20000,"chaotic_medium"],
	[9,-19999,-1,"chaotic_low"],
	[1,0,499,"neutral"],
	[2,500,19999,"lawful_low"],
	[3,20000,29999,"lawful_medium"],
	[8,30000,32767,"lawful_high"]]
## group -> [group node, Text_Stat_Value, its pictures...]
const GROUPS: Dictionary={
	"chaotic_low":[32504,33228,32892,32564],
	"chaotic_medium":[31272,31996,31660,31332],
	"chaotic_high":[29396,30764,30428,30096,29768],
	"chaotic_purple":[28496,28888,28552],
	"lawful_low":[27276,27992,27660,27336],
	"lawful_medium":[26052,26768,26436,26112],
	"lawful_high":[24188,25552,25212,24880,24556],
	"lawful_purple":[23276,23664,23332],
	"neutral":[22372,22760,22428],
	"neutral_purple":[21456,21848,21512]}

## The records of the alignment nodes over the main pack's pictures and fonts.
class Borrowed extends RefCounted:
	var main: RefCounted
	var manifest: Dictionary={}
	var manifest_sha256: String=""
	var tree: Dictionary={}
	func scene(member: String) -> Dictionary:return tree if member==MEMBER else {}
	func layout_source(member: String) -> Dictionary:return main.layout_source(member)
	func texture(reference: Dictionary, cocos_pixels: bool=false) -> Texture2D:return main.texture(reference,cocos_pixels)
	func font(reference: Dictionary) -> FontFile:return main.font(reference)

static func section(value: int) -> Array:
	for row: Array in SECTIONS:
		if value>=int(row[1]) and value<=int(row[2]):return row
	return SECTIONS[0] if value<0 else SECTIONS[-1]

## The Nd_Stat group shown for `value`; a purple name has its own three.
static func group_for(value: int, purple: bool) -> String:
	var name: String=str(section(value)[3])
	return name.get_slice("_",0)+"_purple" if purple else name

var scene: Node2D
var shown_value: int=0
var shown_group: String=""
## The last failed read or build ("" when shown).
var problem: String=""
var _records: PackedByteArray
var _parent: WeakRef
var _pack: Borrowed
var _header: String=""
var _project: int=0

func mount(parent: Node, main: RefCounted, header: String, project: int, index: String=INDEX) -> bool:
	var whole: Dictionary=_read_member(index)
	var identity: Dictionary=main.manifest.get("files",{}).get(MEMBER,{})
	if whole.is_empty() or whole.get("_source_sha256")!=identity.get("sha256"):
		problem="source_alignment_records_unavailable"
		return false
	_records=var_to_bytes(_stat_only(whole))
	_parent=weakref(parent)
	_header=header
	_project=project
	_pack=Borrowed.new()
	_pack.main=main
	_pack.manifest={"files":{MEMBER:identity}}
	return true

## The complete pack's record of the member, checked against the index.
static func _read_member(index_file: String) -> Dictionary:
	var index: Variant=JSON.parse_string(FileAccess.get_file_as_string(index_file)) if FileAccess.file_exists(index_file) else null
	if not index is Dictionary or index.get("source_manifest_sha256")!=COMPLETE.MANIFEST_SHA:return {}
	var selection: Dictionary=Images.original_ui_selection(OS.get_cmdline_user_args(),
		OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS"),OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS_SHA256"))
	if selection.get("sha256")!=COMPLETE.SELECTION_SHA:return {}
	var path: String=ProjectSettings.globalize_path(str(selection.get("path",""))).get_base_dir().path_join("complete_pack/original_ui.json")
	if not FileAccess.file_exists(path):return {}
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()!=int(index.manifest_bytes):return {}
	var span: Array=index.scenes[MEMBER]
	file.seek(int(span[0]))
	var bytes: PackedByteArray=file.get_buffer(int(span[1]))
	var hash:=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	if hash.finish().hex_encode()!=str(span[2]):return {}
	var value: Variant=JSON.parse_string(bytes.get_string_from_utf8())
	return value if value is Dictionary else {}

func _build(group: String) -> bool:
	var parent: Node=_parent.get_ref() as Node if _parent!=null else null
	if parent==null or _records.is_empty():return false
	var nodes: Array=GROUPS[group]
	var tree: Dictionary=bytes_to_var(_records)
	var stat: Dictionary=tree.nodeTree.children[0]
	stat["children"]=(stat.children as Array).filter(func(child: Dictionary) -> bool:return int(child._offset)==nodes[0])
	_pack.tree=tree
	var offsets: Array[int]=[]
	offsets.assign(nodes)
	var built:=Scene.new()
	var result: Dictionary=built.configure_project(_pack,_header,_project,{nodes[0]:{"visible":true},nodes[1]:{"role":"source_text","text":"0"}},offsets)
	_pack.tree={}
	if not result.get("ok",false):
		problem=str(result.get("error",""))
		built.free()
		_records=PackedByteArray()
		return false
	if is_instance_valid(scene):
		scene.get_parent().remove_child(scene)
		scene.queue_free()
	parent.add_child(built)
	scene=built
	return true

## The member's root with Nd_Stat alone (its other children are mounted by
## source_main_vitals_bindings and source_main_primary_stats).
static func _stat_only(whole: Dictionary) -> Dictionary:
	var tree: Dictionary=whole.duplicate()
	var node: Dictionary=(whole.nodeTree as Dictionary).duplicate()
	node["children"]=(node.children as Array).filter(func(child: Dictionary) -> bool:return int(child._offset)==ND_STAT).duplicate(true)
	_drop_text_notes(node)
	tree["nodeTree"]=node
	var action: Dictionary=(whole.action as Dictionary).duplicate()
	action["timeLines"]=[]
	tree["action"]=action
	tree["animationList"]=[]
	return tree

## Each Text_Stat_Value carries the note "#0083FF" as user data; Cocos keeps
## it without drawing it (the authored text colours differ per group). Only
## exactly that note is dropped, so the renderer's check stays strict.
static func _drop_text_notes(node: Dictionary) -> void:
	var options: Dictionary=node.get("options",{})
	var widget: Dictionary=options.get("widgetOptions",{})
	if node.get("classname")=="Text" and widget.get("name")=="Text_Stat_Value" and widget.get("customProperty")=="#0083FF":widget["customProperty"]=""
	for child: Dictionary in node.get("children",[]):_drop_text_notes(child)

## Writes only when the number or its group changes.
func show_value(value: int, purple: bool) -> bool:
	var group: String=group_for(value,purple)
	if group==shown_group and value==shown_value:return false
	if group!=shown_group and not _build(group):return false
	shown_group=group
	shown_value=value
	return scene.set_bound_text(GROUPS[group][1],str(value)).get("ok",false)
