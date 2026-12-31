extends RefCounted
## The original 523 메뉴 tiles (UI/CsbFile/MainMenu/MainMenu_*.csb: 70x67
## panel, Hud_Menu_* picture, caption) for the menu sections that have one.
## A tile is only a picture: the TWILIGHT menu button keeps the tap and the
## scroll drag, so every original touch node is made transparent to input.
## Sections without a client tile keep their TWILIGHT tile. The character
## tile can show its authored notice when stat points can be assigned; any
## tile can be built with its notice on (`notice`), and the built tile returns
## that authored Panel/Sp_New node ("notice") so its owner can switch it later
## (장비 컬렉션: a registrable collection) without rebuilding the tile.
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const COMPLETE=preload("res://scripts/ui/original_ui/source_complete_ui_scope.gd")
const MEMORY_INDEX="res://data/ui/current523_memory_tile_index.json"
const MEMBERS: Dictionary={
	"character":"UI/CsbFile/MainMenu/MainMenu_CharacterInfo.csb",
	"변신":"UI/CsbFile/MainMenu/MainMenu_Change.csb",
	"마법인형":"UI/CsbFile/MainMenu/MainMenu_MagicDoll.csb",
	"성물":"UI/CsbFile/MainMenu/MainMenu_HolyStuff.csb",
	"equipment_collections":"UI/CsbFile/MainMenu/MainMenu_Collection.csb",
	"emblems":"UI/CsbFile/MainMenu/MainMenu_Symbol.csb",
	"clan523":"UI/CsbFile/MainMenu/MainMenu_Alliance.csb",
	"guardians":"UI/CsbFile/MainMenu/MainMenu_SkillTree.csb",
	"half_elixir":"UI/CsbFile/MainMenu/MainMenu_Elixir.csb",
	"titles":"UI/CsbFile/MainMenu/MainMenu_Title.csb",
	"domination_stone":"UI/CsbFile/MainMenu/MainMenu_DominationStone.csb",
	# totems: 토템 삭제 (사용자 결정 2026-12-08), no menu tile.
	"weapon_mastery":"UI/CsbFile/MainMenu/MainMenu_Mastery.csb",
	"skill_card523":"UI/CsbFile/MainMenu/MainMenu_SkillCard.csb",
	"monsterbook523":"UI/CsbFile/MainMenu/MainMenu_MonsterBook.csb",
	"source_dungeons":"UI/CsbFile/MainMenu/MainMenu_Dungeon.csb",
	"attendance":"UI/CsbFile/MainMenu/MainMenu_Attendance.csb",
	"post":"UI/CsbFile/MainMenu/MainMenu_Post.csb",
	"pass":"UI/CsbFile/MainMenu/MainMenu_Pass.csb",
	"pvp_book":"UI/CsbFile/MainMenu/MainMenu_PvpBook.csb",
	"ranking":"UI/CsbFile/MainMenu/MainMenu_Ranking.csb",
	"exchange":"UI/CsbFile/MainMenu/MainMenu_Trade.csb",
	"crafting":"UI/CsbFile/MainMenu/MainMenu_Production.csb",
	"refine523":"UI/CsbFile/MainMenu/MainMenu_Alchemy.csb",
	"memory_places":"UI/CsbFile/MainMenu/MainMenu_Memory.csb",
	"restart":"UI/CsbFile/MainMenu/MainMenu_Restart.csb",
	"siege523":"UI/CsbFile/MainMenu/MainMenu_SiegeManage.csb",
	"auto":"UI/CsbFile/MainMenu/MainMenu_Schedule.csb",
	"settings":"UI/CsbFile/MainMenu/MainMenu_Option.csb",
}
const HIDDEN: Array[String]=["Panel/Sp_New","Panel/Sp_Event","Panel/Sp_Buff","Panel/Img_Disabled"]
const NOTICE_ATLAS="UI/UI_Resource/Atlas_Hud.plist"
var _pack: RefCounted
var _tree: RefCounted
var _memory_tree: RefCounted
var _memory_checked: bool=false

func configure(pack: RefCounted) -> Dictionary:
	if pack==null:return _fail("source_menu_tiles_pack_unavailable")
	if _pack!=pack:
		_extra.clear()
		_memory_tree=null
		_memory_checked=false
	_pack=pack
	_tree=NamedTree.new(pack)
	return {"ok":true}

static func member_of(section: String) -> String:
	return str(MEMBERS.get(section,""))

## The tile scene of `section` (centre of its 70x67 panel at the origin),
## or not ok when the section has no tile or the pack lacks it.
func tile(section: String, stat_points: int=0, notice: bool=false) -> Dictionary:
	var member: String=member_of(section)
	if member.is_empty():return _fail("source_menu_tile_not_in_client")
	var tree: RefCounted=_tree
	var reads: Dictionary={}
	if _pack!=null and not _pack.manifest.get("scenes",{}).has(member):
		tree=_memory_tile_tree() if section=="memory_places" else null
		if EXTRA_TILES.has(member):
			var record:=_extra_record(member)
			if not record.is_empty():
				reads["scene|"+str(_pack.get_instance_id())+"|"+member]=record
				tree=NamedTree.new(_pack,{},true)
	if tree==null:return {"ok":false,"handled":false,"code":"source_menu_tile_member_missing","member":member}
	var spec: Dictionary={}
	for name: String in HIDDEN:spec[name]={"visible":false}
	var notice_art: bool=_pack.manifest.get("atlases",{}).get(NOTICE_ATLAS,{}).get("frames",{}).has("Hud_IconNew.png")
	if notice_art and (notice or (section=="character" and stat_points>0)):
		spec["Panel/Sp_New"]={"visible":true}
	var out: Dictionary={}
	var built: Dictionary=tree.scene_of(member,spec,out,reads)
	if not built.get("ok",false):return built
	var scene: Node2D=built.scene
	_ignore_input(scene)
	var result: Dictionary={"ok":true,"scene":scene,"member":member}
	if notice_art:
		var located: Dictionary=NamedTree.locate(scene,out,"Panel/Sp_New")
		var node: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
		if node is Node2D and is_instance_valid(node):result["notice"]=node
	return result

func _memory_tile_tree() -> RefCounted:
	if not _memory_checked:
		_memory_checked=true
		var installed: RefCounted=COMPLETE.open_selected(MEMORY_INDEX)
		if installed!=null:_memory_tree=NamedTree.new(installed)
	return _memory_tree

static func _ignore_input(node: Node) -> void:
	if node is Control:(node as Control).mouse_filter=Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children():_ignore_input(child)

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}

## UI52 contains the original normal and pressed frames of these live
## actions. Read only their small CSB records from the selected add-on.
## Never install records into the pack manifest or share a rendered node.
const EXTRA_TILES: Dictionary={
	"UI/CsbFile/MainMenu/MainMenu_Restart.csb":[62466960,7108,"86d9744d0e6ae65639a53f6331fc9f7a616dd50e40728bd69d9edae41061caae"],
	"UI/CsbFile/MainMenu/MainMenu_Schedule.csb":[62474113,8335,"e7a8dbce61337d5bf9ba7c7cda95fb72a7dc78d19ab913980386da08df673b24"],
	"UI/CsbFile/MainMenu/MainMenu_Ranking.csb":[62450269,8319,"6020297cdefe4abc11e961aad69e94aa2a9f6312edde8fbfa9cc021dfb636e3d"],
	"UI/CsbFile/MainMenu/MainMenu_SiegeManage.csb":[62482496,8295,"5e14b5ce6885a62dda13a1815193aad364eb9ecb50647b7f17838a7c9cac9858"],
}
var _selection: String=""
var _extra: Dictionary={}

func _extra_record(member: String) -> Dictionary:
	var selection:=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	if selection!=_selection:
		_selection=selection
		_extra.clear()
	if selection.is_empty() or not FileAccess.file_exists(selection):return {}
	if _extra.has(member):return _extra[member]
	var file:=FileAccess.open(selection.get_base_dir().path_join("complete_pack/original_ui.json"),FileAccess.READ)
	if file==null:return {}
	var span: Array=EXTRA_TILES[member]
	if file.get_length()<span[0]+span[1]:return {}
	file.seek(span[0])
	var raw:=file.get_buffer(span[1])
	var digest:=HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(raw)
	if digest.finish().hex_encode()!=span[2]:return {}
	var record: Variant=JSON.parse_string(raw.get_string_from_utf8())
	if not record is Dictionary or not record.get("nodeTree") is Dictionary:return {}
	_extra[member]=record
	return record

## The existing scroll-aware control remains the sole input owner. Mirror
## its state on the authored button, including a cancelled drag or hide.
static func bind_feedback(owner: Button, scene: Node2D) -> void:
	var face: Node=null
	for node: Node in scene.source_nodes.values():
		if node.has_meta("source_button"):
			if face!=null:return
			face=node.get_meta("source_button")
	if not is_instance_valid(face) or face.current_state!="normal" or not face.states.has("pressed"):return
	var transparent:=StyleBoxEmpty.new()
	owner.add_theme_stylebox_override("hover",transparent)
	owner.add_theme_stylebox_override("pressed",transparent)
	owner.set_meta("source_menu_face",face)
	var reset:=Callable(face,"set_source_state").bind("normal")
	owner.button_down.connect(Callable(face,"set_source_state").bind("pressed"))
	owner.button_up.connect(reset)
	owner.mouse_exited.connect(reset)
	owner.visibility_changed.connect(reset)
	if owner.has_signal("feedback_changed"):
		owner.connect("feedback_changed",func(active: bool) -> void:
			face.set_source_state("pressed" if active else "normal"))
