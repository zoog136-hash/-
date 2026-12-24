extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original PVP 랭킹 help popup (PVPBook_Popup_HelpBox) in the original
## HelpBoxLayout (dimmed screen, a tap closes it): the PVP 랭킹 운영
## 규칙 tab and the 상위 랭커 혜택 tab, whose table is built from the original
## PVPRank -> BuffClass -> Bonus rows (ai_users/rank_source523.gd).
const LAYOUT="UI/CsbFile/Help/HelpBoxLayout.csb"
const HELP="UI/PVPBook/PVPBook_Popup_HelpBox.csb"
const ROW="UI/PVPBook/PVPBook_Popup_HelpBoxTextSet.csb"
## The score rules of UIStaticTextData_Korean (PVPBOOK_POPUP_HELPBOX\ND_HELP\
## SCROLLVIEW\ND_TEXT_B); the CSB still carries the older ones (사망 -5).
## Constants like source_main_skill_window TAB_TEXT: the table has no index.
## pvp_ranking_main_test compares them with the rows.
const SCORE_TEXT: Dictionary={
	"Text_Info_B_1":"시작 점수 : 70레벨 이상 캐릭터의 레벨과 경험치에 비례하여 부여됩니다.",
	"Text_Info_B_2":"점수 보정 : 처치자와 사망자의 PVP 점수 차이로 점수 획득량이 보정됩니다.",
	"Text_Info_B_1_0":"추가 점수 : 처치와 도움 발생 시, 사망자의 정보에 따라 PVP 추가 점수가\n               발생합니다. (클래스 랭커, PVP 랭커, 쌍방 적대혈맹원)",
	"Text_Info_B_2_0":"점수 : 기본 점수(처치 +10, 도움 +3~+1), 추가 점수(처치 +10, 도움 +3~+1)",
	"Text_Info_B_1_0_0":"사망 점수 : 처치자와 도움자가 획득한 점수의 총합 만큼 점수가 감소합니다.",
	"Text_Info_B_2_0_0":"획득 : 보유 점수가 0 이하인 플레이어 처치 시, 점수를 획득할 수 없습니다.",
}
var source: Dictionary={}
var benefit: bool=false
var _top: float=0.0
var _list_key: String=""

func required_members() -> Array[String]:
	return [LAYOUT,HELP,ROW]

func _root_member() -> String:
	return LAYOUT

func open_window(parent: Node) -> Dictionary:
	benefit=false
	_scrolls.clear()
	return super.open_window(parent)

## Above the PVP북 window, which mounts itself again when the ranking changes.
func _stage() -> Dictionary:
	var result: Dictionary=super._stage()
	if result.get("ok",false):_scene.z_index=160
	return result

func _scroll_to(key: String, value: float) -> void:
	super._scroll_to(key,value)
	var view: Dictionary=_scrolls.get(key,{})
	if key=="rules" and not view.is_empty():(view.content as Node2D).position.y=_top+float(view.value)

func _spec() -> Dictionary:
	return {"Black_BG":{"role":"consume"},"Btn_Close":{"activate":Callable(self,"_close_requested")}}

## The native button router gives the full-screen Btn_Close every press no tab
## takes (as in source_main_help_box), so it hands a drag to the shown list.
func _screen_input(event: InputEvent) -> void:
	_list_input(event,_list_key)

func _fill(root: Node2D, out_keys: Dictionary) -> Dictionary:
	var spec: Dictionary={"Nd_Help":{"visible":not benefit},"Nd_Benefit":{"visible":benefit},
		"Tab/Btn_Help_On":{"visible":not benefit},"Tab/Btn_Help_Off":{"visible":benefit,"activate":Callable(self,"_tab").bind(false)},
		"Tab/Btn_Benefit_On":{"visible":benefit},"Tab/Btn_Benefit_Off":{"visible":not benefit,"activate":Callable(self,"_tab").bind(true)},
		"Nd_Help/ScrollView":{"role":"source_scroll","input":Callable(self,"_list_input").bind("rules")}}
	for name: String in SCORE_TEXT:spec["Nd_Text_B/"+name]={"role":"source_text","text":SCORE_TEXT[name]}
	var out: Dictionary={}
	var help: Dictionary=_scene_of(HELP,spec,out)
	if not help.get("ok",false):return help
	root.add_child(help.scene)
	var close: Dictionary=_locate(root,out_keys,"Btn_Close")
	var button: Variant=close.player.source_nodes[close.offset] if close.get("ok",false) else null
	if button is Node2D and button.has_meta("source_button"):(button.get_meta("source_button") as Object).set_meta(Router.DRAG_META,Callable(self,"_screen_input"))
	if not benefit:
		var located: Dictionary=_locate(help.scene,out,"Nd_Help/ScrollView")
		var node: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
		if not is_instance_valid(node) or not node.has_meta("source_scroll"):return _fail("source_pvp_help_scroll_missing")
		var content: Node2D=node.get_meta("source_scroll").content
		# The authored start position is the top of the text.
		_top=content.position.y
		_list_key="rules"
		_scrolls["rules"]={"content":content,"min":-_top,"value":0.0}
		return {"ok":true,"tab":"rules","scroll":_top}
	var rows: Array=[]
	for band: Dictionary in source.get("bands",[]):
		var grade: String="%d위" % band.min if band.min==band.max else "%d~%d위" % [band.min,band.max]
		for line: String in band.lines:
			rows.append({"member":ROW,"spec":{"Panel/Label_Grade":{"role":"source_text","text":grade},"Panel/Label_Info":{"role":"source_text","text":line}}})
			grade=""
	var filled: Dictionary=_fill_list(help.scene,out,"Nd_Benefit/ListView",rows)
	_list_key=_list(help.scene,out,"Nd_Benefit/ListView").get("key","")
	return {"ok":true,"tab":"benefit","rows":rows.size()} if filled.get("ok",false) else filled

func _tab(next: bool) -> Dictionary:
	benefit=next
	_scrolls.clear()
	return _stage()
