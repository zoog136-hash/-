extends RefCounted
## The original 523 오림의 흔적 level-up skill choice: Hud_TracesOrim_Skill
## ("새로운 스킬을 선택해주세요.", three Panel_Orim cards in its ListView,
## 새로고침 with its price, the owned skills below). Each offered card
## (world.dungeon_play.orim_status) shows its skill picture and effect text
## (SpellClass IconID / EffectDescID of its cast group's first row), its
## OrimsTrailSpellClass name in NameColorID's colour, "Lv.n" / "Lv.Max", and the
## frame and mark of its OrimsTrailSpellType; 결 정 runs dungeon_play.choose_skill
## and 새로고침 dungeon_play.reroll (cost from OrimsTrailRerollCurrencyCost).
## The magnifier opens 시너지 스킬 조합 and the 확률 mark 스킬 등장 확률
## (source_main_orim_skill_popup). Every rule and save stays in
## scripts/dungeons/dungeon_play_service.gd and scripts/orim523.
## The clips are the authored ones: Fx_On (Fx_Refresh after 새로고침), then
## Fx_Loop. No card or button takes a press before its clip has shown it.
const Skip=preload("res://scripts/ui/presentation_skip.gd")
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const Slots=preload("res://scripts/ui/original_ui/source_orim_skill_slots.gd")
const SkillPopup=preload("res://scripts/ui/original_ui/source_main_orim_skill_popup.gd")
const Tables=preload("res://scripts/resources/current523_definition_rows.gd")
const ROOT="UI/Main/Hud_TracesOrim_Skill.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const MEMBER_SCOPES={SLOT:[15316,15012]}
const CARDS: Array[String]=["Panel_Orim_01","Panel_Orim_02","Panel_Orim_03"]
## OrimsTrailSpellType.Name -> the card's Nd_Type node.
const TYPES={"Attack":"Nd_Attack","Utility":"Nd_Utility","Reward":"Nd_Reward","Synergy":"Nd_Synergy"}
const SLOT_PATH="Nd_Skill_Info/Panel_Slot/Common_Slot"
## The reroll currency the authored 새로고침 price sprite belongs to (다이아).
const PRICE_CURRENCY: int=4
## UITextData_Korean 51544, {0} = the rerolls left (TWILIGHT 근사: the row does
## not say what it counts). 51574 is the same words with a coloured count, whose
## colour no table names.
const REFRESH_TEXT: Array=[51544,"새로고침 ({0})"]
## Authored keys: from which frame of a clip each part can be read. The cards
## turn over (Scale) until 53 and 252, the buttons fade in (Alpha) once.
## 새로고침 pays for new cards, so in Fx_Refresh it waits for them too.
const SHOWN_AT={
	"ListView":{"Fx_On":53.0,"Fx_Refresh":252.0},
	"Nd_Refresh":{"Fx_On":73.0,"Fx_Refresh":252.0},
	"Nd_SlotGroup":{"Fx_On":90.0},
	"Nd_Probability":{"Fx_On":90.0}}
## The first frame of Fx_Loop, where a player who reduces motion rests.
const REST_FRAME: float=95.0
## Parts only the opening and refresh clips use (clear through Fx_Loop).
const LOOP_HIDDEN: Array[String]=["Nd_Orim_Skill/Fx_Reward_Top","Nd_Orim_Skill/Nd_Flash","Nd_Orim_Skill/Fx_RefreshCircle","Nd_Flash01"]
var _pack: RefCounted
var _tree: RefCounted
var _world: WeakRef
var _parent: WeakRef
var _scene: Node2D
var _out: Dictionary={}
var _popup: RefCounted
var _signature: String=""
var _rerolls: int=-1
var last_result: Dictionary={}

func configure(pack: RefCounted) -> Dictionary:
	if not pack.manifest.get("scenes",{}).has(ROOT):return {"ok":false,"handled":false,"code":"source_orim_skill_window_member_missing","member":ROOT}
	_pack=pack
	_tree=NamedTree.new(pack,MEMBER_SCOPES,true)
	return {"ok":true,"configured":true}

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

## Shows (or refreshes) the choice for the current offer; closes it when the
## run offers no card.
func show(parent: Node, world: Node) -> Dictionary:
	if not is_instance_valid(parent) or not is_instance_valid(world) or world.get("dungeon_play")==null:return _fail("source_orim_skill_window_host_unavailable")
	_parent=weakref(parent)
	_world=weakref(world)
	var info: Dictionary=world.dungeon_play.orim_status()
	var active: bool=not info.is_empty() and str(world.dungeon_play.state.active.get("status",""))=="active"
	if not active or (info.get("cards",[]) as Array).is_empty():
		close()
		return {"ok":true,"handled":false,"closed":true}
	var cards: Array=info.cards
	var signature: String=str([cards.map(func(card: Dictionary) -> Array:return [card.group,card.level]),info.rerolls,info.reroll_cost])
	if is_open() and signature==_signature:return last_result
	close_probability()
	var pictures: Dictionary={}
	var spec: Dictionary=Slots.group_spec(info.skills,pictures)
	spec["ListView"]={"role":"source_list","input":Callable(_tree,"_ignore_input")}
	spec["Orim_SkillSlotGroup/Panel_SlotGroup/Btn_SynergySystem"]={"activate":Callable(self,"_open_synergy")}
	spec["Nd_Probability/Btn_Probability"]={"activate":Callable(self,"_open_chances")}
	for index: int in range(CARDS.size()):
		if index<cards.size():_card_spec(CARDS[index]+"/",cards[index],info,spec,pictures)
		else:spec[CARDS[index]]={"visible":false}
	var cost: int=int(info.get("reroll_cost",-1))
	var can_reroll: bool=cost>0
	var refresh: String=refresh_text(int(info.get("reroll_left",0)))
	spec["Nd_Refresh/Btn_Refresh"]={"activate":Callable(self,"_reroll"),"displaystate":can_reroll}
	for state: String in ["Normal","Disabled"]:
		spec["Nd_Refresh/Btn_Refresh/"+state]={"visible":can_reroll==(state=="Normal")}
		spec["Nd_Refresh/Btn_Refresh/"+state+"/Label"]={"role":"source_text","text":refresh}
	var currency: int=int(world.dungeon_play.state.get("settings",{}).get("reroll_currency",0))
	spec["Nd_Refresh/Nd_Pay"]={"visible":can_reroll and currency==PRICE_CURRENCY}
	spec["Nd_Refresh/Nd_Pay/Text_Price"]={"role":"source_text","text":str(cost)}
	var out: Dictionary={}
	# The twelve skill slots repeat three members: read each once.
	var built: Dictionary=_tree.scene_of(ROOT,spec,out,{})
	if not built.get("ok",false):
		last_result=built
		return built
	var next: Node2D=built.scene
	var shown: int=0
	for suffix: String in pictures:
		if Slots.show_picture(next,out,suffix,int(pictures[suffix])):shown+=1
	var previous: Node2D=_scene
	# The same choice with other cards is a 새로고침; anything else is a new one.
	var clip: String="Fx_Refresh" if is_open() and int(info.rerolls)==_rerolls+1 else "Fx_On"
	next.position=Vector2(600.0,-337.5)
	parent.add_child(next)
	next.z_index=140
	_scene=next
	_out=out
	_signature=signature
	_rerolls=int(info.rerolls)
	_play(next,clip,info.skills,_reduced_motion(world))
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()
	last_result={"ok":true,"handled":true,"member":ROOT,"cards":cards.size(),"pictures":shown,"reroll_cost":cost,"reroll_price_shown":can_reroll and currency==PRICE_CURRENCY}
	return last_result

## The live values of one card; `pictures` gets its picture node.
func _card_spec(key: String, card: Dictionary, info: Dictionary, spec: Dictionary, pictures: Dictionary) -> void:
	var view: Dictionary=card.get("view",{})
	var type: String=str(card.type)
	var level: int=int(card.level)
	var at_max: bool=bool(view.get("max",false))
	var hidden: bool=bool(view.get("hidden",false))
	var fresh: bool=_owned_level(info,int(card.group))<0
	var lines: String=key+"Nd_Skill_Info/"
	spec[lines+"Label_SkillName"]={"role":"source_text","text":str(view.get("title",card.name))}
	if (view.get("color",[]) as Array).size()==3:spec[lines+"Label_SkillName"]["color"]=view.color
	# Both text nodes lie on one place; the scene shows Full and hides Basic.
	spec[lines+"Nd_SkillInfo/Label_SkilInfo_Basic"]={"exclude":true}
	spec[lines+"Nd_SkillInfo/Label_SkilInfo_Full"]={"role":"source_text","text":str(view.get("effect",card.desc)),"cocos_wrap":true}
	var labels: Array=["Label_Level","Label_Level_Synergy"]
	if type=="Synergy":labels.reverse()
	spec[lines+str(labels[0])]={"role":"source_text","text":Slots.level_text(level,at_max),"visible":true}
	spec[lines+str(labels[1])]={"exclude":true}
	for name: String in TYPES:spec[key+"Nd_Type/"+TYPES[name]]=Slots.only(name==type)
	spec.merge(Slots.slot_spec(key+SLOT_PATH,type,level,at_max,false))
	pictures[key+SLOT_PATH+"/Panel/"+Slots.PICTURE]=int(view.get("spell",0))
	spec[key+"Sp_New"]=Slots.only(fresh and not hidden)
	spec[key+"Sp_Hidden"]=Slots.only(fresh and hidden)
	spec[key+"Btn_Choice"]={"activate":Callable(self,"_choose").bind(int(card.group))}

func _play(scene: Node2D, clip: String, skills: Array, reduced: bool) -> void:
	# A card the offer lacks (fewer than three candidates) stays hidden.
	var unused: Array[Node]=[]
	for card: String in CARDS:
		var panel: Dictionary=NamedTree.locate(scene,_out,card)
		var node: Node=scene.source_nodes.get(panel.get("offset",-1))
		if node!=null and not node.visible:unused.append(node)
	scene.skip_unshown(unused)
	if reduced:
		_rest(scene)
		return
	Slots.play_group(scene,_out,skills)
	scene.clip_finished.connect(_clip_finished.bind(scene,unused))
	if not scene.play(clip).get("ok",false):_rest(scene)

func _clip_finished(_clip: String, scene: Node2D, unused: Array[Node]) -> void:
	if scene!=_scene:return
	unused.append_array(_hide_opening(scene))
	scene.skip_unshown(unused)
	if scene.play("Fx_Loop",true).get("ok",false):scene.skip_still()

func _rest(scene: Node2D) -> void:
	_hide_opening(scene)
	scene.seek_frame(REST_FRAME)

func _hide_opening(scene: Node2D) -> Array[Node]:
	var done: Array[Node]=[]
	for suffix: String in LOOP_HIDDEN:
		var found: Dictionary=NamedTree.locate(scene,_out,suffix)
		var node: Variant=scene.source_nodes.get(found.offset) if found.get("ok",false) else null
		if not node is Node2D:continue
		node.hide()
		done.append(node)
	return done

static func _reduced_motion(world: Node) -> bool:
	return world.get("presentation_settings") is Dictionary and bool(world.presentation_settings.get("reduced_motion",false))

static func refresh_text(left: int) -> String:
	var row: Dictionary={} if Tables.not_installed() else Tables.row("UITextData_Korean",REFRESH_TEXT[0])
	var text: String=str(row.get("Description",""))
	return (text if "{0}" in text else str(REFRESH_TEXT[1])).replace("{0}",str(left))

static func _owned_level(info: Dictionary, group: int) -> int:
	for skill: Dictionary in info.get("skills",[]):
		if int(skill.group)==group:return int(skill.level)
	return -1

func close() -> void:
	close_probability()
	var previous: Node2D=_scene
	_scene=null
	_out={}
	_signature=""
	_rerolls=-1
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

## Whether the playing clip has shown this part (Fx_Loop and later: yes).
func _part_shown(part: String) -> bool:
	if not is_open():return false
	var status: Dictionary=_scene.playback_status()
	return not status.playing or float(status.frame)>=float(SHOWN_AT[part].get(status.clip,0.0))

func _choose(group: int) -> Dictionary:
	var world: Node=_world.get_ref() if _world!=null else null
	if world==null:return _fail("source_orim_skill_window_host_unavailable")
	if not _part_shown("ListView"):return {"ok":true,"ignored_before_shown":true}
	var view: Dictionary={}
	for card: Dictionary in world.dungeon_play.orim_status().get("cards",[]):
		if int(card.group)==group:view=card.view
	var result: Dictionary=world.dungeon_play.choose_skill(group)
	var more: bool=not (world.dungeon_play.orim_status().get("cards",[]) as Array).is_empty()
	# The notice would lie on the next choice's cards.
	if world.get("hud")!=null and not (result.get("ok",false) and more):world.hud.show_message(("스킬 습득: "+str(view.get("title",result.get("name","")))) if result.get("ok",false) else str(result.get("reason","")))
	_refresh_after()
	return result

func _reroll() -> Dictionary:
	var world: Node=_world.get_ref() if _world!=null else null
	if world==null:return _fail("source_orim_skill_window_host_unavailable")
	if not _part_shown("Nd_Refresh"):return {"ok":true,"ignored_before_shown":true}
	var result: Dictionary=world.dungeon_play.reroll()
	if not result.get("ok",false) and world.get("hud")!=null:world.hud.show_message(str(result.get("reason","다시 고르기 실패")))
	_refresh_after()
	return result

func _refresh_after() -> void:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	var world: Node=_world.get_ref() if _world!=null else null
	if parent!=null and world!=null:show.call_deferred(parent,world)

## --- 시너지 / 확률 popups --------------------------------------------------------

func _open_synergy() -> Dictionary:
	return _open_popup("open_synergy","Nd_SlotGroup")

func _open_chances() -> Dictionary:
	return _open_popup("open_chances","Nd_Probability")

func _open_popup(method: String, part: String) -> Dictionary:
	var world: Node=_world.get_ref() if _world!=null else null
	var parent: Node=_parent.get_ref() if _parent!=null else null
	if world==null or parent==null or not is_open():return _fail("source_orim_skill_window_host_unavailable")
	if not _part_shown(part):return {"ok":true,"ignored_before_shown":true}
	if _popup==null:
		var made:=SkillPopup.new()
		var configured: Dictionary=made.configure(_pack,world.get("hud"))
		if not configured.get("ok",false):
			world.hud.show_message("원본 화면 자료가 설치되지 않아 열 수 없습니다.")
			return configured
		_popup=made
	var opened: Dictionary=_popup.call(method,parent,world.dungeon_play.orim_model(),world.dungeon_play.orim_state())
	if opened.get("ok",false):
		var slots: Dictionary=NamedTree.locate(_scene,_out,"Nd_SlotGroup")
		if slots.get("ok",false):_popup.cover(slots.player.source_nodes[slots.offset])
	return opened

## The open popup's scene (it owns every press), else null. The controller asks
## as for the 합성 확률 popup: the back key closes it, never the choice.
func probability_scene() -> Node2D:
	return _popup.input_scene() if _popup!=null else null

func close_probability() -> bool:
	if probability_scene()==null:return false
	_popup.close()
	return true

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}

## Double tap (presentation_skip.gd): the cards' entrance.
func skippable() -> bool:
	return is_open() and not (_part_shown("ListView") and _part_shown("Nd_Refresh"))

func skip_presentation() -> bool:
	return Skip.finish(_scene)
