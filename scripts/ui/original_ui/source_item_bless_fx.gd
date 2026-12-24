extends RefCounted
## The original 523 blessed-item glint on an item slot icon
## (UI/Effect/Effect_Source/Fx_Item_Bless.csb, clip Fx_Bless_Loop, 0..300 at
## the Cocos 60 fps timeline, repeating), and the cursed-item smoke
## (UI/Effect/Effect_Source/Fx_Item_Curse.csb, clip FX_Curse_Loop, 0..180).
##
## Original data:
## - ItemBlessCode 2 "Blessed" (DescID 1408434 "축복받은") is the blessed state.
## - The CSB holds one 64 x 64 clipped panel per grade colour:
##   Panel_Fx_Common / _Rare / _Unique / _Legend / _Epic / _Myth, the same
##   sprites with white, Green, Blue, Red, Purple and Gold particle plists
##   (Fx_Glow_Loop_09*, Fx_Glow_Loop_05*). Only Panel_Fx_Common is visible in
##   the authored scene.
## - Grade.ColorID -> ColorTable names GradeCommon (ffffff), GradeRare
##   (00dc15), GradeUnique (00a2ff), GradeLegend (ff0000), GradeEpic (d44fff):
##   the panel of a grade is Panel_Fx_ + that name without "Grade".
## - ItemBlessCode 3 "Cursed" (DescID 1408444) is the cursed state. The curse
##   scene has one panel (Fx_Curse / Curse_Panel, 64 x 64 at -32.07, -30.17,
##   so centred on the scene origin like the bless panels) and no grade
##   variant: every cursed item shows the same smoke.
## TWILIGHT 해석: Grade 6 (신화, ColorTable "Grade6" ffde00) takes the gold
## Panel_Fx_Myth (the only gold panel). The scene has no panel in the colour of
## Grade "BM" (특수, ColorTable "Bm" ff7522: 124 of the 485 original
## accessories, and 룸티스 / 스냅퍼 / 휘장 are crafted blessed by original
## ItemCraftOutputView rows) and Grade 7 (유일, 18f4b0): their blessed items
## show the scene as it is authored, Panel_Fx_Common. The client code that
## attaches the scene is not in the pack: the scene's centred 64 x 64 panel
## sits on the slot icon's centred 64 x 64 square (Common_Slot Sp_IconSample).
const COMPLETE=preload("res://scripts/ui/original_ui/source_complete_ui_scope.gd")
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const GRADE=preload("res://scripts/loot/current523_item_grade.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const INDEX="res://data/ui/current523_item_bless_fx_index.json"
const MEMBER="UI/Effect/Effect_Source/Fx_Item_Bless.csb"
const CLIP="Fx_Bless_Loop"
const CURSE_MEMBER="UI/Effect/Effect_Source/Fx_Item_Curse.csb"
const CURSE_CLIP="FX_Curse_Loop"
## The panel key of the cursed smoke (not a bless panel).
const CURSE="Fx_Curse"
const CURSED_CODE := 3
const PANELS: Array[String]=["Panel_Fx_Common","Panel_Fx_Rare","Panel_Fx_Unique","Panel_Fx_Legend","Panel_Fx_Epic","Panel_Fx_Myth"]
## The panel the scene is authored with (the only visible one).
const AUTHORED_PANEL := "Panel_Fx_Common"
const BLESSED_CODE := 2
## The icon square (Common_Slot Sp_IconSample 64 x 64).
const ICON_SIZE := 64.0
const NODE_NAME := "SourceItemBlessFx"

static var _pack: RefCounted=null
static var _opened: bool=false

static func pack() -> RefCounted:
	if not _opened:
		_opened=true
		_pack=COMPLETE.open_selected(INDEX)
	return _pack

## True for a record in the original blessed state (ItemBlessCode 2). A record
## re-read from the catalog (world._source_catalog_record) can be the unblessed
## row (source_bless_raw 1) with the owned item's bless_state: either one
## says blessed. The name never does: original ItemBlessCode 1 items such as
## 138633 are called "축복받은 …" too. Also reads an item_instances row.
static func blessed(record: Dictionary) -> bool:
	return int(record.get("source_bless_raw",0))==BLESSED_CODE or str(record.get("bless_state","")) in ["blessed","축복"] or record.get("blessed")==true

## `record` in the bless state of its owned physical item (item_instances row).
## 축복 부여 writes that item only: a worn slot's record is the copy made when
## it was put on, so its own state can be older.
static func owned_record(record: Dictionary, instances: Variant, instance_id: String) -> Dictionary:
	if record.is_empty() or instance_id.is_empty() or not instances is Dictionary:return record
	var physical: Variant=(instances as Dictionary).get(instance_id)
	if not physical is Dictionary or not physical.get("record") is Dictionary or blessed(record):return record
	if not blessed(physical.record) and not blessed(physical):return record
	var shown: Dictionary=record.duplicate()
	shown["bless_state"]="blessed"
	return shown

## True for a record in the original cursed state (ItemBlessCode 3).
static func cursed(record: Dictionary) -> bool:
	if record.has("source_bless_raw"):return int(record.get("source_bless_raw",0))==CURSED_CODE
	return str(record.get("bless_state","")) in ["cursed","저주"]

## The grade panel of `record` ("" when its grade has none).
static func panel_for(record: Dictionary) -> String:
	var info: Dictionary=GRADE.color_info(record)
	if not info.get("ok",false):return ""
	var name: String=str(info.color_table_name)
	if name=="Grade6":return "Panel_Fx_Myth"
	var panel: String="Panel_Fx_"+name.trim_prefix("Grade")
	return panel if panel in PANELS else AUTHORED_PANEL

## What the slot of an original ItemClass in ItemBlessCode `bless` shows.
static func item_class_record(item_class_id: int, bless: int) -> Dictionary:
	var row: Dictionary={} if SOURCE.not_installed() else SOURCE.row("ItemClass",item_class_id)
	return {"source_grade_id":int(row.get("GradeID",0)),"source_bless_raw":bless} if not row.is_empty() else {}

## The panel a slot showing `record` plays ("" = no effect): a grade panel
## of the bless glint, or CURSE for the cursed smoke.
static func wanted(record: Dictionary) -> String:
	if blessed(record):return panel_for(record)
	return CURSE if cursed(record) else ""

## {ok, scene} playing the glint with `panel` shown, or ok false.
static func build(panel: String) -> Dictionary:
	if panel==CURSE:return _build_curse()
	if panel not in PANELS:return {"ok":false,"code":"source_item_bless_fx_unknown_panel"}
	var source: RefCounted=pack()
	if source==null or not source.manifest.get("scenes",{}).has(MEMBER):return {"ok":false,"code":"source_item_bless_fx_member_missing"}
	var spec: Dictionary={}
	# The five other panels are left out of the build: each would otherwise
	# parse its particle plists, run its emitters and 7 timeline tracks, and
	# join the per-frame colour sync, while never being shown.
	for name: String in PANELS:spec[name]={"visible":true} if name==panel else {"exclude":true}
	var built: Dictionary=NamedTree.new(source).scene_of(MEMBER,spec,{})
	if not built.get("ok",false):return built
	var scene: Node2D=built.scene
	scene.name=NODE_NAME
	var played: Dictionary=scene.play(CLIP,true)
	if not played.get("ok",false):
		scene.free()
		return played
	return {"ok":true,"scene":scene,"panel":panel}

static func _build_curse() -> Dictionary:
	var source: RefCounted=pack()
	if source==null or not source.manifest.get("scenes",{}).has(CURSE_MEMBER):return {"ok":false,"code":"source_item_curse_fx_member_missing"}
	var built: Dictionary=NamedTree.new(source).scene_of(CURSE_MEMBER,{},{})
	if not built.get("ok",false):return built
	var scene: Node2D=built.scene
	scene.name=NODE_NAME
	var played: Dictionary=scene.play(CURSE_CLIP,true)
	if not played.get("ok",false):
		scene.free()
		return played
	return {"ok":true,"scene":scene,"panel":CURSE}

## The panel now over `icon` ("" for none).
static func shown_panel(icon: Node2D) -> String:
	var scene: Node=icon.get_parent().get_node_or_null(NODE_NAME) if icon.get_parent()!=null else null
	return str(scene.get_meta("panel","")) if scene!=null else ""

## Shows, keeps or removes the glint over `icon` (a slot's icon node,
## centred on the icon square) for `record`. Rebuilds only when the panel
## changes. Returns the shown panel ("" for none).
static func apply(icon: Node2D, record: Dictionary) -> String:
	if not is_instance_valid(icon) or icon.get_parent()==null:return ""
	var parent: Node=icon.get_parent()
	var current: Node2D=parent.get_node_or_null(NODE_NAME) as Node2D
	var panel: String=wanted(record)
	if current!=null and str(current.get_meta("panel",""))==panel and not panel.is_empty():
		current.visible=icon.visible
		return panel
	if current!=null:
		parent.remove_child(current)
		current.queue_free()
	if panel.is_empty():return ""
	var built: Dictionary=build(panel)
	if not built.get("ok",false):return ""
	var scene: Node2D=built.scene
	scene.set_meta("panel",panel)
	# A glint that is not drawn (closed window, slot out of view) is not stepped.
	var follow: Callable=_follow_visibility.bind(weakref(scene))
	scene.visibility_changed.connect(follow)
	scene.tree_entered.connect(follow)
	# Each panel is anchored at its centre (anchor 0.5, 0.5) on the scene
	# origin, the same as the slot's centred Sp_IconSample: same position.
	scene.position=icon.position
	scene.visible=icon.visible
	parent.add_child(scene)
	parent.move_child(scene,icon.get_index()+1)
	return panel

static func _follow_visibility(reference: WeakRef) -> void:
	var scene: Node2D=reference.get_ref() as Node2D
	if scene==null:return
	var wanted_mode: int=Node.PROCESS_MODE_INHERIT if scene.is_visible_in_tree() else Node.PROCESS_MODE_DISABLED
	if scene.process_mode!=wanted_mode:scene.process_mode=wanted_mode

## Shows the glint over `icon` only while its slot is in view (`seen`).
static func set_in_view(icon: Variant, seen: bool) -> void:
	if not is_instance_valid(icon) or not icon is Node2D or (icon as Node2D).get_parent()==null:return
	var scene: Node2D=(icon as Node2D).get_parent().get_node_or_null(NODE_NAME) as Node2D
	if scene!=null:scene.visible=seen and (icon as Node2D).visible
