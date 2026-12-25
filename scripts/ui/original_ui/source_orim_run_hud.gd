extends RefCounted
## The original 523 screen of a running 오림의 흔적, each part at the place its
## parent scene gives it (MainScene, HUDScene):
## - Set_T_Top_TracesOrim: Lv and experience gauge (its own gauge in 하드 모드).
##   The token count beside it plays its clip Fx_ItemInfo_On when a token is
##   picked up (TWILIGHT 근사: it is the number held, and it is not shown before
##   the first one of the run, though the scene itself has it visible from the
##   start; the scene has no clip that hides it again).
## - Hud_Orim_SkillSlotGroup: 공격 5 · 유틸리티 3 · 시너지 1 with their levels; its
##   magnifier opens 시너지 스킬 조합. The scene has no cooldown node, so none is
##   drawn.
## - Hud_Mission_Time > Set_L_Top_TracesOrim_Time: the mode and the time left.
## - Hud_CharInfo_Orim: the hero's portrait (OrimsTrailCharacter.PortraitNode,
##   PortraitAssetID) in the place of the class badge. His HP is written into
##   the HUD's own Hud_CharInfo gauge by source_main_hud.gd.
## - Set_L_Top_Orim_Character, Set_R_Top_Orim_Boss: the words before the middle
##   boss and the boss (source_orim_talk.gd).
## - CutScene_OrimHero_*: the hero's cut-in 15 seconds into the run
##   (source_orim_cut_in.gd).
## Built once per run; a value, and a skill's slot, is written only when it changed.
## Without the bar or the slots nothing is mounted and the plain panel
## (orim523_hud.gd) stays; every other part may be missing alone.
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const ExtendedPack=preload("res://scripts/ui/original_ui/source_extended_scene_pack.gd")
const TopBar=preload("res://scripts/ui/original_ui/source_orim_top_bar.gd")
const Slots=preload("res://scripts/ui/original_ui/source_orim_skill_slots.gd")
const Pictures=preload("res://scripts/ui/original_ui/source_orim_pictures.gd")
const Marks=preload("res://scripts/ui/original_ui/source_orim_map_marks.gd")
const Talk=preload("res://scripts/ui/original_ui/source_orim_talk.gd")
const CutIn=preload("res://scripts/ui/original_ui/source_orim_cut_in.gd")
const SkillPopup=preload("res://scripts/ui/original_ui/source_main_orim_skill_popup.gd")
const Tables=preload("res://scripts/resources/current523_definition_rows.gd")
const MAIN="UI/MainScene.csb"
const HEADER="UI/HUDScene.csb"
const GROUP="UI/Main/Hud_Orim_SkillSlotGroup.csb"
const TIME="UI/Main/Hud_Mission_Time.csb"
const CLOCK="UI/Main/Set_L_Top_TracesOrim_Time.csb"
const PORTRAIT="UI/Main/Hud_CharInfo_Orim.csb"
## The parts' nodes in their parent scenes.
const PLACES: Dictionary={TopBar.MEMBER:[MAIN,6156],GROUP:[MAIN,5864],TIME:[MAIN,17644],Talk.LEFT:[MAIN,4188],Talk.RIGHT:[MAIN,4756],PORTRAIT:[HEADER,1800]}
## member -> [byte offset, length, SHA-256] in the complete manifest.
const SPANS: Dictionary={
	TIME:[110557801,9898,"baea4284095a8662d62567dfc1d1a7f714a7ba926f45f06e85fb8e0ef4a2afa1"],
	CLOCK:[110595606,14038,"5688055d8f2f303178dc587803ae5ad4453de1c5e3983ae8f91c17ad51ef81c0"],
	PORTRAIT:[101265746,11321,"97d212064ab5de4b67638fb6b9379c720c181567bf67a406e6d36f1f08e10f3a"]}
const TIME_BACK="UI/MainImg/Hud_quest_BG.png"
const PORTRAIT_NODES: Array[String]=["Nd_Normal","Nd_Hidden_Xeon","Nd_Hidden_Mave"]
const TOKEN: String="TWILIGHT · 오림의 증표"
var problem: String=""
var _pack: RefCounted
## The clock's and the portrait's records; null without the complete manifest.
var _wide: RefCounted
var _parent: WeakRef
var _world: WeakRef
var _run: String=""
var _top: Node2D
var _top_out: Dictionary={}
var _group: Node2D
var _group_out: Dictionary={}
var _time: Node2D
var _time_out: Dictionary={}
var _face: Node2D
var _marks: Control
var _talk: RefCounted
## Kept over the runs: it holds the record of the last hero's scene.
var cut_in:=CutIn.new()
var _popup: RefCounted
## The skills in the mounted slots, and their signature.
var _owned: Array=[]
var _skills: String=""
var _shown: Dictionary={}
var _tokens: int=-1

func configure(pack: RefCounted) -> bool:
	if not pack.manifest.get("scenes",{}).has(GROUP) or pack.layout_source(MAIN).is_empty():
		problem="source_orim_run_hud_member_missing"
		return false
	_pack=ExtendedPack.over(pack,{},{},{TopBar.MEMBER:TopBar.record()})
	_wide=ExtendedPack.over(pack,SPANS.merged(Talk.SPANS))
	if _wide!=null:
		var external: Dictionary=pack.manifest.get("externally_bound_texture_nodes",{}).duplicate()
		external[PORTRAIT]=_offsets(_wide.scope_input(PORTRAIT).tree.get("nodeTree",{}),["Sp_Orim"])
		external[Talk.LEFT]=_offsets(_wide.scope_input(Talk.LEFT).tree.get("nodeTree",{}),Talk.HEROES.values().map(func(hero: Array) -> String:return "Sp_"+str(hero[0])))
		external[Talk.RIGHT]=_offsets(_wide.scope_input(Talk.RIGHT).tree.get("nodeTree",{}),[Talk.BOSS_PICTURE])
		_wide.manifest["externally_bound_texture_nodes"]=external
	return _pack!=null

static func _offsets(node: Dictionary, wanted: Array) -> Array:
	var found: Array=[]
	var options: Dictionary=node.get("options",{})
	if options.get("nodeOptions",{}).get("name","") in wanted:found.append(int(node._offset))
	for child: Dictionary in node.get("children",[]):found.append_array(_offsets(child,wanted))
	return found

func is_open() -> bool:
	return is_instance_valid(_top) and not _top.is_queued_for_deletion()

## Shows `info` (dungeon_play.orim_status) of the running run; closes when it is
## empty. True while the original screen is on.
func update(parent: Node, world: Node, info: Dictionary) -> bool:
	if info.is_empty():
		close()
		return false
	var run: Dictionary=world.dungeon_play.state.active
	if not is_open() or _run!=str(run.id) or _parent==null or _parent.get_ref()!=parent:
		close()
		_parent=weakref(parent)
		_world=weakref(world)
		if not _mount(parent,world,run,info):
			close()
			return false
	_refresh(world,run,info)
	return true

func _mount(parent: Node, world: Node, run: Dictionary, info: Dictionary) -> bool:
	if not problem.is_empty():return false
	var hard: bool=bool(world.dungeon_play.orim_model().get("stages",{}).get(int(run.stage_id),{}).get("hard",false))
	var spec: Dictionary={"Nd_Gauge_Orim":Slots.only(not hard),"Nd_Gauge_Orim_Hard":Slots.only(hard),
		"Nd_ItemInfo":{"visible":false},"Label_TokenOfOrim":{"role":"source_text","text":"0"},"Label_Level":{"role":"source_text","text":""}}
	_top=_part(_pack,TopBar.MEMBER,spec,_top_out)
	if _top==null or not _build_group(parent,info.skills):
		push_warning("오림의 흔적 screen not mounted: "+problem)
		return false
	parent.add_child(_top)
	_run=str(run.id)
	_tokens=_held(world)
	if _wide!=null:
		spec={"Mission_TimeAttack":{"exclude":true},"Line0":{"role":"source_text","text":""},"BitmapFontLabel_1":{"role":"source_text","text":"00:00:00"},
			"Nd_Normal":Slots.only(not hard),"Nd_Hard":Slots.only(hard)}
		if not _pack.manifest.get("files",{}).has(TIME_BACK):spec["Mission_BG/Sp_BG"]={"exclude":true}
		_time=_part(_wide,TIME,spec,_time_out)
		if _time!=null:parent.add_child(_time)
		_mount_portrait(parent,int(run.orim.character))
		_talk=Talk.new()
		var left: int=int(run.duration)-int(world.dungeon_play.orim_seconds())
		var messages: Array=world.dungeon_play.rules.stage("orim",int(run.stage_id)).get("messages",[])
		_talk.mount(_wide,parent,_part,messages,int(run.orim.character),left,_reduced(world),world.get("field_minimap"))
		cut_in.mount(_wide,parent,_part,messages,int(run.orim.character),left,_reduced(world),world.get("field_minimap"),world.get("hud"))
		# A part that is missing alone does not stop the next run's screen.
		problem=""
	_marks=Marks.new()
	if not _marks.configure(_pack,world.dungeon_play):
		_marks.free()
		_marks=null
	return true

## One part's scene at its authored place, not yet in the tree.
func _part(pack: RefCounted, member: String, spec: Dictionary, out: Dictionary) -> Node2D:
	out.clear()
	var built: Dictionary=NamedTree.new(pack,{Slots.SLOT:Slots.SLOT_NODES},true).scene_of(member,spec,out,{})
	if not built.get("ok",false):
		problem="%s: %s %s" % [member,str(built.get("error",built.get("code",""))),str(built.get("details",""))]
		return null
	var where: Array=PLACES.get(member,CutIn.PLACE)
	var place: Dictionary=NamedTree.Scene._node_at_offset(_pack.layout_source(where[0]).get("nodeTree",{}),where[1]).get("options",{})
	var at: Array=place.get("nodeOptions",place.get("widgetOptions",{})).get("position",[0.0,0.0])
	built.scene.position=Vector2(at[0],-at[1])
	return built.scene

func _mount_portrait(parent: Node, character: int) -> void:
	var row: Dictionary={} if Tables.not_installed() else Tables.row("OrimsTrailCharacter",character)
	var shown: String=str(row.get("PortraitNode",""))
	if shown not in PORTRAIT_NODES:return
	var spec: Dictionary={}
	for node: String in PORTRAIT_NODES:spec[node]=Slots.only(node==shown)
	var out: Dictionary={}
	_face=_part(_wide,PORTRAIT,spec,out)
	if _face==null:return
	# The frame alone when the pack has no picture of this hero.
	var slot: Dictionary=NamedTree.locate(_face,out,shown+"/Sp_Orim")
	if slot.get("ok",false):Pictures.show(slot.player,slot.offset,Pictures.ui_image(_pack,int(row.get("PortraitAssetID",0))))
	parent.add_child(_face)

## True when the class badge of Hud_CharInfo gives way to the portrait.
func has_portrait() -> bool:
	return is_instance_valid(_face)

func _build_group(parent: Node, skills: Array) -> bool:
	var pictures: Dictionary={}
	var spec: Dictionary=Slots.group_spec(skills,pictures,true)
	spec["Panel_SlotGroup/Btn_SynergySystem"]={"activate":Callable(self,"_open_synergy")}
	var out: Dictionary={}
	var next: Node2D=_part(_pack,GROUP,spec,out)
	if next==null:return false
	for suffix: String in pictures:Slots.show_picture(next,out,suffix,int(pictures[suffix]))
	parent.add_child(next)
	if is_instance_valid(_group):
		next.visible=_group.visible
		parent.move_child(next,_group.get_index())
		_group.hide()
		_group.queue_free()
	_group=next
	_group_out=out
	_skills=_signature(skills)
	_owned=skills
	var world: Node=_world.get_ref()
	if not _reduced(world):Slots.play_group(next,out,skills)
	return true

static func _reduced(world: Node) -> bool:
	return world.get("presentation_settings") is Dictionary and bool(world.presentation_settings.get("reduced_motion",false))

static func _signature(skills: Array) -> String:
	return str(skills.map(func(skill: Dictionary) -> Array:return [skill.group,skill.level]))

func _refresh(world: Node, run: Dictionary, info: Dictionary) -> void:
	_write(_top,_top_out,"Label_Level",str(int(info.level)))
	# OrimsTrailExperience counts up from the level's own start.
	var floor_exp: int=int(info.get("floor",0))
	var share: float=100.0*float(int(info.exp)-floor_exp)/maxf(1.0,float(int(info.next)-floor_exp))
	_percent(clampf(share,0.0,100.0))
	var left: int=int(run.duration)-int(world.dungeon_play.orim_seconds())
	_write(_time,_time_out,"BitmapFontLabel_1",clock_text(left))
	if _talk!=null:_talk.update(left)
	cut_in.update(left)
	var tokens: int=_held(world)
	if tokens>_tokens:
		_write(_top,_top_out,"Label_TokenOfOrim",thousands(tokens))
		var shown: Dictionary=NamedTree.locate(_top,_top_out,"Nd_ItemInfo")
		shown.player.set_bound_visible(shown.offset,true)
		_top.play(TopBar.TOKEN_CLIP)
	_tokens=tokens
	# The card choice draws the same slots itself, the popup lies over them.
	var choosing: bool=not (info.cards as Array).is_empty()
	if choosing:close_probability()
	var free: bool=not choosing and probability_scene()==null
	if _skills!=_signature(info.skills):
		if not Slots.change_group(_group,_group_out,_owned,info.skills,_reduced(world)):_build_group(_group.get_parent(),info.skills)
		_skills=_signature(info.skills)
		_owned=info.skills
	if _group.visible!=free:_group.visible=free
	var minimap: Variant=world.get("field_minimap")
	if _marks!=null and is_instance_valid(minimap) and is_instance_valid(minimap.overlay):
		var parent: Node2D=_top.get_parent()
		_marks.attach(minimap,parent.get_global_transform().get_scale().x/maxf(0.01,minimap.get_global_transform().get_scale().x))

func _write(scene: Node2D, out: Dictionary, suffix: String, text: String) -> void:
	if not is_instance_valid(scene) or _shown.get(suffix)==text:return
	_shown[suffix]=text
	var node: Dictionary=NamedTree.locate(scene,out,suffix)
	if node.get("ok",false):node.player.set_bound_text(node.offset,text)

func _percent(value: float) -> void:
	if is_equal_approx(float(_shown.get("percent",-1.0)),value):return
	_shown["percent"]=value
	var node: Dictionary=NamedTree.locate(_top,_top_out,"LoadingBar_Orim")
	if node.get("ok",false):node.player.set_bound_percent(node.offset,value)

static func _held(world: Node) -> int:
	return int(world.inventory.get(TOKEN,0))

## The label is authored as "00:00:00".
static func clock_text(seconds: int) -> String:
	var left: int=maxi(0,seconds)
	return "%02d:%02d:%02d" % [left/3600,left/60%60,left%60]

## The label is authored as "999,999".
static func thousands(value: int) -> String:
	var text: String=str(value)
	for at: int in range(text.length()-3,0,-3):text=text.insert(at,",")
	return text

func close() -> void:
	close_probability()
	if is_instance_valid(_marks):
		_marks.leave()
		_marks.queue_free()
	_marks=null
	cut_in.close()
	if _talk!=null:_talk.close()
	_talk=null
	for scene: Variant in [_top,_group,_time,_face]:
		if not is_instance_valid(scene) or scene.is_queued_for_deletion():continue
		if not scene.is_inside_tree():
			scene.free()
			continue
		scene.hide()
		scene.queue_free()
	_top=null
	_group=null
	_time=null
	_face=null
	_run=""
	_skills=""
	_owned=[]
	_tokens=-1
	_shown.clear()

## --- 시너지 스킬 조합 -----------------------------------------------------------

func _open_synergy() -> Dictionary:
	var world: Node=_world.get_ref() if _world!=null else null
	if world==null or not is_open():return {"ok":false,"code":"source_orim_run_hud_host_unavailable"}
	if _popup==null:
		var made:=SkillPopup.new()
		var configured: Dictionary=made.configure(_pack,world.get("hud"))
		if not configured.get("ok",false):
			world.hud.show_message("원본 화면 자료가 설치되지 않아 열 수 없습니다.")
			return configured
		_popup=made
	var opened: Dictionary=_popup.open_synergy(_top.get_parent(),world.dungeon_play.orim_model(),world.dungeon_play.orim_state())
	if opened.get("ok",false):_popup.cover(_group)
	return opened

## As the card choice's popups: the controller routes its touches and the back
## key closes it.
func probability_scene() -> Node2D:
	return _popup.input_scene() if _popup!=null else null

func close_probability() -> bool:
	if probability_scene()==null:return false
	_popup.close()
	return true
