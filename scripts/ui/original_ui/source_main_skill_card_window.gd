extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
const Skip=preload("res://scripts/ui/presentation_skip.gd")
const FeatureReview=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
## The original 523 스킬카드 window over the existing skill card deck 41
## feature (#556: world.skill_card523_deck / _materials / _merge_quote /
## _merge_execute / _levelup_quote / _levelup_execute,
## docs/cards523_reroll_skillcard.md). Rules, rolls, costs and saves are the
## feature's; every action is quote -> HUD confirmation -> execute.
## - 스킬 tab (SkillCard_Tab_Skill): the grade column (SkillCard_List_Class,
##   learned cards per grade), the learned cards (SkillCard_Slot_A: grade
##   frame, the spell's own original icon, Lv), the selected card's info
##   (SkillCard_Tab_Skill_Info: name, grade, the UIBuffCardLevelUpDesc stage
##   texts, the stage gauge, 스킬 강화 / MAX, 스킬 바로가기 -> skills).
## - 스킬 강화 (SkillCard_Popup_Enchant): the card (SkillCard_Slot_B), its
##   stage texts, the same-grade duplicate cards (3 x 3 per page, ◀ ▶,
##   자동 선택 / 취소, tap to toggle), the experience before / after, the
##   original success chance and the Adena price; 강화 feeds the chosen cards
##   and tries when the gauge is full (else feeds only).
## - 합성 tab (SkillCard_Tab_Compose): the source grades 일반 / 영웅 / 전설
##   with their duplicate cards (중복 카드, as 변신 합성), tap to register (SkillCard_Slot_A), 카드 자동
##   등록, the registered cards, the target and the original merge chance;
##   합 성 runs the existing merge (failure loses the cards: OnFailReward false).
##   A success opens the client's result page as 변신 합성 (Change_Fusion_All
##   with SkillCard_Fusion_CardSet: the card back, a tap spins its candidate reel);
##   a failure, or a UI pack without that page, shows the saved result inside
##   the original compose panel. 확정 합성 shows as the client's off tab.
## - The popup's 성공 확률 shows the levelup quote's chance; its 전체 button
##   orders the cards 전체 / 수량순 / 이름순 (TWILIGHT 근사(근거 약함)).
## - The deck (skill_card523): skill cards held as cards (draws, synthesis) and
##   cards registered by a skill book; the 스킬 tab shows a card's held copies.
## 확정 합성 (Nd_TabMenu Btn_Fixed_*, Nd_Fixed): skill_card523.fixed_merge_rule.
## 실패 이력 조회 and 실패 횟수 / 보상 받기 (Nd_Reward) belonged to the removed TJ
## coupon system (2026-12-08) and are not shown.
## - 합성 확률 (Btn_Probability) opens the original Common_Compose popup over
##   this window (source_main_compose_probability_window) for the shown grade,
##   with or without registered cards. Without that scene in the installed UI,
##   and for 확정 합성, it stays one message line.
## Left empty (no TWILIGHT feature or data): the four-lane
## 합성 시도 보상 gauges (deck 41 has no point lane), the lock buttons, the grade filter
## of the popup (its books are one grade), the result roulette and stage 4.
const ROOT="UI/SkillCard/SkillCard_All.csb"
const POPUP="UI/SkillCard/SkillCard_Popup_Enchant.csb"
const FUSION_CARD="UI/SkillCard/SkillCard_Fusion_Card.csb"
const FUSION_REEL="UI/SkillCard/SkillCard_Fusion_Roultte.csb"
const REEL_SLOTS="Card_Roultte/Fx_Skill_Roultte/Panel/Change_Slot_Skill_"
const CLASS_ROW="UI/SkillCard/SkillCard_List_Class.csb"
const SLOT="UI/SkillCard/SkillCard_Slot_A.csb"
const SLOT_B="UI/SkillCard/SkillCard_Slot_B.csb"
const COMMON_SLOT="UI/CommonUi/Common_Slot.csb"
const SkillImages=preload("res://scripts/ui/source523_skill_buff_images.gd")
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const Rows=preload("res://scripts/resources/current523_definition_rows.gd")
const TextWrap=preload("res://scripts/ui/original_ui/source_text_wrap.gd")
const GradeFx=preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
const Probability=preload("res://scripts/ui/original_ui/source_main_compose_probability_window.gd")
const RESULT_PAGE="res://scripts/ui/original_ui/source_main_fusion_result_window.gd"
## The draw / fusion category of skill cards (source_main_card_gacha_window.SKILL_CATEGORY).
const RESULT_CATEGORY="스킬 카드"
## Skill card GradeID -> name and the client's per-grade picture suffix.
const GRADES={1:"일반",4:"영웅",5:"전설",32:"신화"}
const GRADE_SUFFIX={1:"Common",4:"Legend",5:"Epic",32:"Myth"}
const SUFFIXES: Array[String]=["Common","Rare","Unique","Legend","Epic","Myth"]
## Merge source grade -> target grade (BuffCardRuleMergeView deck 41).
const MERGE_TARGET={1:4,4:5,5:32}
const SLOT_EXCLUDED: Array[String]=["Nd_Grace","Nd_Properties","Nd_Properties_Smelt","Nd_Lock","Nd_Wrong","Sp_Select","Sp_Center","Sp_Left_Top","Sp_Left_Middle","Sp_Right_Top","Sp_Left_Bottom","Text_Amount","Label_Center","Sp_Random","Sp_Choice","Sp_Infinity","Sp_Check","Img_Enchant","Sp_Pause","Btn_Probability","Btn_Detail","Nd_Collected"]
## Client sentences this window shows: [table, ID, the same sentence when the
## definition archive is absent]. {0} is the client's own placeholder.
const TEXT_MERGE_CHANCE: Array=Probability.TEXT_CHANCE
const TEXT_LEVELUP_CHANCE: Array=["UITextData_Korean",50024,"스킬 강화 성공확률은 {0}%입니다."]
const TEXT_LEVELUP_SUCCESS: Array=["UITextData_Korean",47204,"스킬 강화에 성공하였습니다."]
const TEXT_LEVELUP_FAILURE: Array=["UITextData_Korean",47214,"스킬 강화에 실패하였습니다."]
const TEXT_MAX_LEVEL: Array=["UITextData_Korean",47184,"스킬카드가 최대 레벨에 도달했습니다."]
const TEXT_LOCKED: Array=["UITextData_Korean",48382,"잠금 상태에서는 합성 및 스킬 강화 재료로 사용할 수 없습니다."]
const TEXT_UNLOCKED: Array=["UITextData_Korean",48392,"잠금이 해제되어 합성 및 스킬 강화 재료로 사용할 수 있습니다."]
const TEXT_MERGE_SHORT: Array=["UIErrorTextData_Korean",30078,"합성에 필요한 재료가 부족합니다."]
const PAGE_SIZE: int=9
const PAGE_ROWS: Array[String]=["ListView_1","ListView_2","ListView_3"]
const GRID_COLUMNS: int=4
const SKILL_DETAIL="SkillCard_Tab_Skill_Info"
const DETAIL=SKILL_DETAIL+"/Nd_Detail/"
const DETAIL_STAGES=DETAIL+"Nd_LvInfo/ListView"
const ENCHANT_STAGES="Nd_Skill/Nd_Info/ListView"
## The enhanced card's picture in the popup (SkillCard_Slot_B).
const ENCHANT_ICON="Nd_Skill/Nd_Skill/SkillCard_Slot_B/Panel/Panel_Slot/Common_Slot/Sp_IconSample"
const COMPOSE_INFO="SkillCard_Tab_Compose_Info/Nd_Compose/"
const COMPOSE_GRID="SkillCard_Tab_Compose/Nd_SkillList/ListView"
const REGISTERED_LIST=COMPOSE_INFO+"Nd_Card/ListView"
## The client's row of that list, SkillCard_List_Compose: 466 x 113, five
## 90 x 113 panels centered at x 45 + 94 n. SkillCard_Slot_A (102 x 102)
## sits at its authored scale 1 (8 px over the next panel), as Change_Card_A
## (124 wide) does in Change_Card_Set (pitch 116) for 변신 합성.
const REGISTERED_COLUMNS: int=5
const REGISTERED_FIRST_X: float=45.0
const REGISTERED_PITCH_X: float=94.0
const REGISTERED_ROW: float=113.0
## skill / compose / enchant
var tab: String="skill"
var grade: int=1
var selected: int=-1
var _shown_id: int=0
var compose_grade: int=1
## 확정 합성 tab (skill_card523.fixed_merge_rule: TWILIGHT 근사 of the original
## BuffCardRuleFixedMergeView deck-41 rows, IsUse false on the 523 servers).
var fixed_mode: bool=false
var registered: Dictionary={}
var feed: Dictionary={}
var page: int=0
## The enchant popup's book order (Btn_Sort "전체"): TWILIGHT 근사(근거 약함),
## docs/original_ui523_approx.md.
const BOOK_ORDERS: Array[String]=["전체","수량순","이름순"]
var book_order: int=0
var _grid_positions: Dictionary={}
var _held_slot: int=-1
var _slot_scrolled: bool=false
var _stage_deck: Variant=null
var _showing_stages: bool=false
var _fusion_result: Dictionary={}
var _fusion_candidates: Array=[]
var _fusion_opened: bool=false
var _fusion_opening: bool=false
var _merge_token: String=""
var _merge_dialog: WeakRef
## The 합성 확률 popup, made on its first use.
var _probability: RefCounted

func required_members() -> Array[String]:
	return [ROOT,POPUP,CLASS_ROW,SLOT,SLOT_B,COMMON_SLOT]

func _root_member() -> String:
	return POPUP if tab=="enchant" else ROOT

func _call(method: String, args: Array=[]) -> Variant:
	var owner: Object=world()
	return owner.callv(method,args) if owner!=null and owner.has_method(method) else null

func open(parent: Node) -> Dictionary:
	if world()==null or not world().has_method("skill_card523_deck"):return _fail("source_skill_card_window_runtime_unavailable")
	tab="skill"
	selected=-1
	fixed_mode=false
	_showing_stages=false
	registered.clear()
	feed.clear()
	_fusion_result={}
	_fusion_candidates=[]
	_fusion_opened=false
	_fusion_opening=false
	_merge_token=""
	_merge_dialog=null
	_grid_positions.clear()
	var deck: Array=deck()
	grade=int(deck[0].grade_id) if not deck.is_empty() else 1
	return open_window(parent)

func close() -> void:
	_fusion_result={}
	_fusion_candidates=[]
	_fusion_opening=false
	_merge_token=""
	_merge_dialog=null
	close_probability()
	super.close()

func deck() -> Array:
	var value: Variant=_call("skill_card523_deck")
	return value if value is Array else []

func materials(grade_id: int) -> Array:
	var value: Variant=_call("skill_card523_materials",[grade_id])
	return value if value is Array else []

func _deck_of(grade_id: int) -> Array:
	var found: Array=[]
	for card: Dictionary in (deck() if _stage_deck==null else _stage_deck):
		if int(card.grade_id)==grade_id:found.append(card)
	return found

func _card() -> Dictionary:
	var shown: Array=_deck_of(grade)
	return shown[selected] if selected>=0 and selected<shown.size() else {}

static func grade_text(grade_id: int) -> String:
	var name: String=str(GRADES.get(grade_id,""))
	return name.substr(0,1)+" "+name.substr(1,1) if name.length()==2 else name

static func percent_text(value: float) -> String:
	return Probability.chance_value(value)+"%"

## One of the TEXT_* sentences from the installed tables, {0} filled.
static func original_text(entry: Array, value: String="") -> String:
	return Probability.original_text(entry,value)

## The {0} of a chance sentence, which carries its own % sign.
static func chance_value(value: float) -> String:
	return Probability.chance_value(value)

## --- Spec ---------------------------------------------------------------------

func _spec() -> Dictionary:
	if tab=="enchant":return _enchant_spec()
	var spec: Dictionary={}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	# The backdrop particle is left out as in the other original full windows.
	spec["FullFrameType_A/Fx_Img_BG_Particle"]={"exclude":true}
	spec["Nd_SkillCard_Tab/Btn_BMStore"]={"activate":Callable(self,"_route").bind("open_shop")}
	spec["Nd_SkillCard_Tab/Icon_New"]={"visible":false}
	spec["Nd_SkillCard_Tab/Icon_New_1"]={"visible":false}
	spec["Nd_SkillCard_Tab/Btn_Skill_On"]={"visible":tab=="skill","activate":Callable(self,"_tab").bind("skill")}
	spec["Nd_SkillCard_Tab/Btn_Skill_Off"]={"visible":tab!="skill","activate":Callable(self,"_tab").bind("skill")}
	spec["Nd_SkillCard_Tab/Btn_Compose_On"]={"visible":tab=="compose","activate":Callable(self,"_tab").bind("compose")}
	spec["Nd_SkillCard_Tab/Btn_Compose_Off"]={"visible":tab!="compose","activate":Callable(self,"_tab").bind("compose")}
	if tab=="skill":
		spec["SkillCard_Tab_Compose"]={"exclude":true}
		_skill_spec(spec)
	else:
		spec["SkillCard_Tab_Skill"]={"exclude":true}
		_compose_spec(spec)
	return spec

func _skill_spec(spec: Dictionary) -> void:
	var p: String="SkillCard_Tab_Skill/"
	spec[p+"Nd_SelectEffect"]={"exclude":true}
	spec[p+"Nd_SkillList/Label_Notice"]={"visible":_deck_of(grade).is_empty()}
	_skill_detail_spec(spec,_card())

func _skill_detail_spec(spec: Dictionary, card: Dictionary) -> void:
	_shown_id=int(card.get("card_id",0))
	var i: String=DETAIL
	spec[SKILL_DETAIL]={"visible":not card.is_empty()}
	spec[i+"Nd_Title/Label_Skill"]=GradeFx.name_spec(card,str(card.get("name","")))
	# The grade word in the same original grade colour as the name (the
	# authored red is the editor sample of one grade).
	spec[i+"Nd_Info/Label_Class_Value"]=GradeFx.name_spec(card,grade_text(int(card.get("grade_id",0))))
	spec[i+"Nd_Info/ListView"]={"exclude":true}
	spec[i+"Nd_Info"]={"visible":not _showing_stages}
	spec[i+"Nd_LvInfo"]={"visible":_showing_stages}
	spec[DETAIL_STAGES]={"row_offsets":[]}
	spec[DETAIL_STAGES+"/Panel_Effect_Text"]={"exclude":true}
	spec[i+"Nd_LvInfo/Label_None"]={"visible":true}
	spec[i+"Nd_LvInfo_Btn/Btn_Off"]={"visible":not _showing_stages,"activate":Callable(self,"_toggle_stage_details").bind(true)}
	spec[i+"Nd_LvInfo_Btn/Btn_On"]={"visible":_showing_stages,"activate":Callable(self,"_toggle_stage_details").bind(false)}
	spec[i+"Nd_Btn_Set/Nd_Move"]={"exclude":true}
	var cards: Variant=world().get("skill_cards523")
	if cards!=null and cards.has_method("change_material_lock"):
		var locked: bool=not card.is_empty() and cards.material_locked(int(card.card_id))
		spec[i+"Btn_Lock"]={"visible":locked,"activate":_change_lock.bind(false)}
		spec[i+"Btn_Unlock"]={"visible":not card.is_empty() and not locked,"activate":_change_lock.bind(true)}
	else:
		spec[i+"Btn_Lock"]={"exclude":true}
		spec[i+"Btn_Unlock"]={"exclude":true}
	var e: String=i+"Nd_Btn_Set/Nd_Enchant/"
	var maxed: bool=not bool(card.get("enhanceable",false))
	var required: int=maxi(1,int(card.get("required_exp",0)))
	var progress: float=100.0*float(card.get("exp",0))/float(required)
	spec[e+"Nd_ProgressBar/Label_Level"]={"role":"source_text","text":"Lv.%d" % int(card.get("level",0))}
	spec[e+"Nd_ProgressBar/Label_Effect"]={"visible":false}
	spec[e+"Nd_ProgressBar/Label_Value"]={"role":"source_text","text":percent_text(progress),"visible":not maxed}
	spec[e+"Nd_ProgressBar/Label_Value_Max"]={"visible":maxed}
	spec[e+"Nd_ProgressBar/ProgressBar"]={"role":"source_percent","percent":100.0 if maxed else clampf(progress,0.0,100.0)}
	spec[e+"Btn_Skill"]={"activate":Callable(self,"_enchant")}
	spec[e+"Btn_Skill/Normal"]={"visible":not maxed}
	spec[e+"Btn_Skill/Disabled"]={"visible":maxed}
	spec[e+"Btn_Move"]={"activate":Callable(self,"_route").bind("open_skills")}

func _compose_spec(spec: Dictionary) -> void:
	var p: String="SkillCard_Tab_Compose/"
	spec[p+"Nd_SelectEffect"]={"exclude":true}
	# 실패 이력 조회 showed the TJ coupon failure records; removed with the
	# coupon system (2026-12-08), so the history button is not shown.
	spec[p+"Nd_Fail_History"]={"visible":false}
	spec[p+"Nd_SkillList/Label_Notice"]={"visible":materials(compose_grade).is_empty()}
	var c: String=COMPOSE_INFO
	var target: int=int(MERGE_TARGET.get(compose_grade,0))
	spec[c+"Label_Tip"]={"role":"source_text","text":"%s 1장 획득 가능!" % str(GRADES.get(target,""))}
	spec[c+"Btn_Probability"]={"activate":Callable(self,"_merge_probability")}
	for name: String in ["Nd_Reward_All","Nd_Message"]:spec[c+name]={"exclude":true}
	_reward_spec(spec,c)
	# 일반 합성 / 확정 합성: the client's on / off tab pairs.
	spec[c+"Nd_TabMenu/Btn_Normal_On"]={"visible":not fixed_mode,"activate":Callable(self,"_ignore")}
	spec[c+"Nd_TabMenu/Btn_Normal_Off"]={"visible":fixed_mode,"activate":Callable(self,"_set_fixed").bind(false)}
	spec[c+"Nd_TabMenu/Btn_Fixed_On"]={"visible":fixed_mode,"activate":Callable(self,"_ignore")}
	spec[c+"Nd_TabMenu/Btn_Fixed_Off"]={"visible":not fixed_mode,"activate":Callable(self,"_set_fixed").bind(true)}
	# Nd_Fixed: the client's line "희귀 25장 합성 시 영웅 1장 획득" with the fixed rule.
	var fixed_rule: Dictionary=_fixed_rule()
	spec[c+"Nd_Fixed"]={"visible":fixed_mode and not fixed_rule.is_empty()}
	spec[c+"Nd_Fixed/Label"]={"role":"source_text","text":"%s %d장 합성 시 %s 1장 획득" % [str(GRADES.get(compose_grade,"")),int(fixed_rule.get("SourceAmount",0)),str(GRADES.get(int(fixed_rule.get("SuccessGradeID",0)),""))]}
	if not _fusion_result.is_empty():
		var title: String="카드를 눌러 결과 확인"
		if _fusion_opened:title="합성 성공" if _fusion_result.success else "합성 실패"
		spec[c+"Label_Title"]={"role":"source_text","text":title}
		spec[c+"Label_Tip"]={"visible":false}
		spec[c+"Btn_Probability"]={"visible":false}
		spec[c+"Nd_Card/Label_Message"]={"visible":false}
		spec[REGISTERED_LIST]={"exclude":true}
		spec[c+"Btn_Auto"]={"visible":false}
		spec[c+"Btn_Compose"]={"visible":_fusion_opened,"activate":Callable(self,"_dismiss_fusion")}
		spec[c+"Btn_Compose/Normal"]={"visible":true}
		spec[c+"Btn_Compose/Normal/Label"]={"role":"source_text","text":"확인"}
		spec[c+"Btn_Compose/Disabled"]={"visible":false}
		return
	spec[c+"Btn_Compose"]={"activate":Callable(self,"_merge")}
	spec[c+"Btn_Auto"]={"activate":Callable(self,"_auto_register")}
	_compose_status_spec(spec)

func _compose_status_spec(spec: Dictionary) -> void:
	var c: String=COMPOSE_INFO
	var quote: Dictionary=_merge_preview(registered)
	var count: int=_registered_count()
	var ready: bool=quote.get("ok",false) and count>=int(quote.get("source_amount",0))
	spec[c+"Label_Title"]={"role":"source_text","text":"왼쪽 카드를 선택해 주세요." if count==0 else "등록한 카드 %d / %d" % [count,int(quote.get("source_amount",0))]}
	spec[c+"Nd_Card/Label_Message"]={"visible":count==0}
	spec[c+"Btn_Compose/Normal"]={"visible":ready}
	spec[c+"Btn_Compose/Disabled"]={"visible":not ready}

func _enchant_spec() -> Dictionary:
	var spec: Dictionary={}
	var card: Dictionary=_card()
	var quote: Dictionary=_levelup_quote()
	spec["Nd_Skill/Btn_Close"]={"activate":Callable(self,"_tab").bind("skill")}
	spec["Fx_Start"]={"exclude":true}
	spec["Nd_Skill/Nd_Bg/Img_bg1"]={"role":"consume"}
	var inv: String="Nd_Inventory/"
	spec[inv+"Btn_Close"]={"exclude":true}
	for name: String in ["Common_ButtonSet_Grade","Img_Disabled"]:spec[inv+name]={"exclude":true}
	spec[inv+"Btn_Sort"]={"activate":Callable(self,"_cycle_book_order")}
	spec[inv+"Btn_Sort/Normal"]={"visible":true}
	spec[inv+"Btn_Sort/Disabled"]={"visible":false}
	spec[inv+"Btn_Sort/Normal/Label_Class"]={"role":"source_text","text":BOOK_ORDERS[book_order]}
	var books: Array=_books(card)
	var pages: int=maxi(1,ceili(float(books.size())/float(PAGE_SIZE)))
	page=clampi(page,0,pages-1)
	spec[inv+"Btn_Prev"]={"activate":Callable(self,"_page").bind(-1)}
	spec[inv+"Btn_Next"]={"activate":Callable(self,"_page").bind(1)}
	spec[inv+"Label_PageInfo"]={"role":"source_text","text":"(%d/%d)" % [page+1,pages]}
	spec[inv+"Btn_Auto"]={"activate":Callable(self,"_auto_feed")}
	spec[inv+"Btn_Cancel"]={"activate":Callable(self,"_clear_feed")}
	spec[inv+"Nd_Notice"]={"visible":books.is_empty()}
	var s: String="Nd_Skill/Nd_Skill/"
	spec[s+"Label_Title"]=GradeFx.name_spec(card,str(card.get("name","")))
	spec[s+"Btn_Probability"]={"activate":Callable(self,"_enchant_probability")}
	spec[s+"Fx_CardSelect_Material"]={"exclude":true}
	spec[s+"Nd_Enchant/Label_Skill_Percent"]={"role":"source_text","text":"성공 확률 "+percent_text(float(quote.get("probability_percent",0.0)))}
	spec[s+"Nd_Enchant/Nd_Arrow"]={"visible":true}
	# Before: the card's level and gauge; after: the gauge with the fed books
	# (the next level once the gauge is full).
	var need: float=maxf(1.0,float(quote.get("required_exp",card.get("required_exp",0))))
	var exp_now: float=float(quote.get("exp",card.get("exp",0)))
	var exp_after: float=float(quote.get("exp_after_feed",exp_now))
	var level: int=int(card.get("level",0))
	var maxed: bool=level>=int(card.get("max_level",level))
	var full: bool=exp_after>=need and not maxed
	var n: String=s+"Nd_Enchant/"
	spec[n+"Panel_Exp_Before/Label_Level"]={"role":"source_text","text":"Lv.%d" % level}
	spec[n+"Panel_Exp_Before/Label_Exp_0"]={"role":"source_text","text":exp_text(100.0*exp_now/need)}
	spec[n+"Panel_Exp_After/Label_Level"]={"role":"source_text","text":"Lv.%d" % (level+1 if full else level)}
	spec[n+"Panel_Exp_After/Label_Exp_0"]={"role":"source_text","text":exp_text(100.0*minf(exp_after,need)/need)}
	spec[n+"Panel_Exp_After/Label_Max_On"]={"visible":maxed}
	spec[n+"Panel_Exp_After/Label_Max_Off"]={"visible":false}
	spec[n+"Panel_Exp_After/Fx_Levelup"]={"exclude":true}
	spec[n+"Nd_ProgressBar/ProgressBar_Exp"]={"role":"source_percent","percent":100.0*minf(exp_after,need)/need}
	spec[n+"ListView"]={"exclude":true}
	var cost: int=int(quote.get("cost",{}).get("amount",0))
	var can: bool=bool(quote.get("ok",false))
	spec[s+"Btn_Production"]={"activate":Callable(self,"_levelup")}
	spec[s+"Btn_Production/Normal"]={"visible":can}
	spec[s+"Btn_Production/Disabled"]={"visible":not can}
	spec[s+"Btn_Production/Text_Price"]={"role":"source_text","text":_number(cost)}
	spec[s+"Fx_Btn_Production"]={"exclude":true}
	spec["Nd_Skill/Nd_Info/Nd_Title/Label"]=GradeFx.name_spec(card,str(card.get("name","")))
	spec[ENCHANT_STAGES]={"row_offsets":[]}
	spec[ENCHANT_STAGES+"/Panel_Info_Text"]={"exclude":true}
	spec[s+"SkillCard_Slot_B"]={"visible":true}
	slot_art_spec(spec,s+"SkillCard_Slot_B/Panel/",int(card.get("grade_id",1)),int(card.get("level",0)),"Panel_Slot/")
	spec[s+"SkillCard_Slot_B/Panel/Label_Amount"]={"visible":false}
	for name: String in ["Btn_Recycle","CB_Check","Sp_Lock","Icon_New","Panel_Fx"]:spec[s+"SkillCard_Slot_B/Panel/"+name]={"exclude":true}
	return spec

## Grade frame (Nd_Grade/Item_<suffix>), Common_Slot trimmed to its picture.
func _slot_spec(spec: Dictionary, p: String, grade_id: int, level: int) -> void:
	slot_art_spec(spec,p,grade_id,level)
	spec[p+"Common_Slot/Btn"]={"activate":Callable(self,"_ignore")}

static func slot_art_spec(spec: Dictionary, p: String, grade_id: int, level: int = -1, slot_parent: String = "") -> void:
	for suffix: String in SUFFIXES:spec[p+"Nd_Grade/Item_"+suffix]={"visible":suffix==str(GRADE_SUFFIX.get(grade_id,""))}
	spec[p+"Nd_Grade/Item_Disabled"]={"visible":false}
	spec[p+"Label_Level"]={"role":"source_text","text":"Lv.%d" % level,"visible":level>=0}
	var slot: String=p+slot_parent+"Common_Slot/"
	spec[slot+"Btn"]={"exclude":true}
	spec[slot+"Sp_IconSample"]={"role":"source_asset_slot","visible":false}
	for name: String in SLOT_EXCLUDED:spec[slot+name]={"exclude":true}

## Shared by the skill draw and fusion results. The display binds the
## committed BuffCard's SpellClass icon, independently of its inventory book.
static func mount_result_face(window: RefCounted, host: Node2D, card: Dictionary) -> Dictionary:
	var spec: Dictionary={}
	slot_art_spec(spec,"Panel/",int(card.get("grade_id",0)),-1,"Panel_Slot/")
	spec["Panel_Fx"]={"exclude":true}
	var keys: Dictionary={}
	var built: Dictionary=window._scene_of(SLOT,spec,keys)
	if not built.get("ok",false):return built
	var scene: Node2D=built.scene
	scene.name="SkillCardResultFace"
	host.add_child(scene)
	var shown: bool=bind_spell_icon(window,scene,keys,"Common_Slot/Sp_IconSample",int(card.get("spell_class_id",0)))
	return {"ok":true,"picture":shown,"face":scene}

static func bind_spell_icon(window: RefCounted, root: Node2D, keys: Dictionary, key: String, spell_class_id: int) -> bool:
	var located: Dictionary=window._locate(root,keys,key)
	if not located.get("ok",false):return false
	var info: Dictionary=spell_icon(spell_class_id)
	return window._show_item_icon(located.player,located.offset,info)

## The candidate reel of SkillCard_Fusion_Card: its Card_Roultte holds the
## client's SkillCard_Fusion_Roultte, six SkillCard_Slot_A of the result
## grade in a 103-wide clipping panel that its own clips scroll sideways
## (Fx_Skill_Roultte/Panel Position only). Fx_Roultte_Start runs the six slots
## once in 24 frames; Fx_Stop_Tornado runs them once more slowing down and
## stops on the sixth slot, the result. The card itself does not move: the
## cell's Fx_Tornado (the Card_Roultte X-scale flips and the Fx_Seet_Skill_Card
## turning frames, i.e. the card turning over) is not played — user request
## 2026-12-01 "원본처럼 카드 후보만 돌아가라고". The other five slots show other
## skills. Two Fx_Roultte_Start runs before the stop and their use for a draw /
## fusion reveal are TWILIGHT 근사 (the client code is not in the data).
const REEL_SPIN_CLIP="Fx_Roultte_Start"
const REEL_STOP_CLIP="Fx_Stop_Tornado"
const REEL_SPINS: int=2
const REEL_SIZE: int=6
const REEL_HOST="Card_Roultte"

static func reel_spec(spec: Dictionary, prefix: String, grade_id: int) -> void:
	# SkillCard_Fusion_Card targets the roulette project with a Scale track.
	# The hidden slot carries that transform until this card is tapped.
	spec[prefix+REEL_HOST]={"visible":false,"defer_until_shown":true,"defer_with_scale_track":true}
	for index: int in range(1,REEL_SIZE+1):
		var slot: String=prefix+REEL_SLOTS+str(index)+"/"
		var panel: String=slot+"Panel/"
		slot_art_spec(spec,panel,grade_id,-1,"Panel_Slot/")
		# This strip has a fixed result grade and no level. The unused grade
		# frames and level label have no tracks in SkillCard_Slot_A.
		for suffix: String in SUFFIXES:
			if suffix!=str(GRADE_SUFFIX.get(grade_id,"")):spec[panel+"Nd_Grade/Item_"+suffix]={"exclude":true}
		spec[panel+"Nd_Grade/Item_Disabled"]={"exclude":true}
		spec[panel+"Label_Level"]={"exclude":true}
		spec[slot+"Panel_Fx"]={"exclude":true}

## Five other skills (in turn), then the result on the stopping slot.
static func reel_spells(result_spell: int, others: Array) -> Array:
	var pool: Array=[]
	for spell: Variant in others:
		if int(spell)>0 and int(spell)!=result_spell and not pool.has(int(spell)):pool.append(int(spell))
	var spells: Array=[]
	for index: int in range(REEL_SIZE-1):spells.append(pool[index%pool.size()] if not pool.is_empty() else result_spell)
	spells.append(result_spell)
	return spells

## Mounts and binds just the tapped card's candidate reel. It stays hidden
## until the original spin clip starts. A missing reel leaves the face path.
static func prepare_reel(window: RefCounted, root: Node2D, out: Dictionary, cell: String, spells: Array, icons: Dictionary={}) -> int:
	var prefix: String=cell+"/" if not cell.is_empty() else ""
	var located: Dictionary=window._locate(root,out,prefix+REEL_HOST)
	if not located.get("ok",false) or not SkillImages.selected():return 0
	# The caller may share verified spell descriptions for one synchronous
	# Open All. The original slot binding and scene owner stay per instance.
	var slots: int=mini(spells.size(),REEL_SIZE)
	var has_picture: bool=false
	for index: int in slots:
		var id: int=int(spells[index])
		if not icons.has(id):icons[id]=spell_icon(id)
		var info: Dictionary=icons[id]
		has_picture=has_picture or info.get("ok",false) or info.get("reason")=="unsupported_csb"
	if not has_picture or not located.player.set_bound_visible(int(located.offset),true).get("ok",false):return 0
	var host: Node2D=located.player.source_nodes.get(located.offset) as Node2D
	if host==null:return 0
	host.hide()
	var bound: int=0
	for index: int in slots:
		var key: String=prefix+REEL_SLOTS+str(index+1)+"/Panel/Panel_Slot/Common_Slot/Sp_IconSample"
		var target: Dictionary=window._locate(root,out,key)
		if target.get("ok",false) and window._show_item_icon(target.player,target.offset,icons[int(spells[index])]):bound+=1
	host.set_meta("skill_reel_icons",bound)
	return bound

## Spins the reel of the cell at `cell` in place of its card back; `done`
## runs once the reel has stopped on the result. False without the reel.
static func spin(window: RefCounted, root: Node2D, out: Dictionary, cell: String, done: Callable) -> bool:
	var host: Node2D=GradeFx.cell_node(window,root,out,cell+"/"+REEL_HOST)
	var reel: Node2D=GradeFx.project(window,root,out,cell+"/"+REEL_HOST)
	var backs: Array=[GradeFx.cell_node(window,root,out,cell+"/Fx_Glow/Card_Back"),GradeFx.cell_node(window,root,out,cell+"/Fx_Glow/Fx_Card_BackGlow")]
	return spin_reel(host,reel,backs,done)

## The reel in `host` (its nested player `reel`) replaces the nodes `backs`.
static func spin_reel(host: Node2D, reel: Node2D, backs: Array, done: Callable) -> bool:
	if host==null or reel==null or not reel.is_inside_tree() or int(host.get_meta("skill_reel_icons",0))<=0:return false
	var lengths: Dictionary={}
	for clip: Dictionary in reel.source_tree.get("animationList",[]):lengths[str(clip.name)]=float(clip.endIndex)-float(clip.startIndex)
	if not lengths.has(REEL_SPIN_CLIP) or not lengths.has(REEL_STOP_CLIP):return false
	if not reel.play(REEL_SPIN_CLIP,true).get("ok",false):return false
	for back: Variant in backs:
		if back is CanvasItem:(back as CanvasItem).hide()
	host.show()
	var speed: float=maxf(0.01,float(reel.source_tree.get("action",{}).get("speed",1.0)))
	var timer: Tween=reel.create_tween()
	reel.set_meta(Skip.CLOCK,timer)
	timer.tween_interval(float(REEL_SPINS)*float(lengths[REEL_SPIN_CLIP])/60.0/speed)
	timer.tween_callback(func() -> void: reel.play(REEL_STOP_CLIP,false))
	timer.tween_interval(float(lengths[REEL_STOP_CLIP])/60.0/speed)
	timer.tween_callback(func() -> void:
		if is_instance_valid(host):host.hide()
		done.call())
	return true

static func motion_allowed(owner: Object) -> bool:
	var settings: Variant=owner.get("presentation_settings") if owner!=null else null
	return not (settings is Dictionary and (settings.get("reduced_motion",false) or float(settings.get("impact_intensity",1.0))<=0.0))

static func reveal_intro(effect: Node2D, done: Callable, motion: bool) -> bool:
	if not is_instance_valid(effect) or not effect.is_inside_tree() or not motion:return false
	if not effect.play("Fx_Start_Active",false).get("ok",false):return false
	for clip: Dictionary in effect.source_tree.get("animationList",[]):
		if clip.name!="Fx_Start_Active":continue
		var speed: float=maxf(0.01,float(effect.source_tree.get("action",{}).get("speed",1.0)))
		var length: float=float(clip.endIndex)-float(clip.startIndex)
		var timer: Tween=effect.create_tween()
		effect.set_meta(Skip.CLOCK,timer)
		timer.tween_interval(length/60.0/speed)
		timer.tween_callback(done)
		return true
	return false

## --- Fill ---------------------------------------------------------------------

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	if tab=="enchant":return _fill_enchant(root,out)
	var list: String="SkillCard_Tab_Skill/" if tab=="skill" else "SkillCard_Tab_Compose/"
	var grades: Array=[1,4,5,32] if tab=="skill" else [1,4,5]
	var current: int=grade if tab=="skill" else compose_grade
	var classes: Array=[]
	var counts: Dictionary={}
	for id: int in grades:
		var count: int=_deck_of(id).size() if tab=="skill" else _book_count(id)
		counts[id]=count
		var on: bool=id==current
		var spec: Dictionary={"Panel/Btn_Normal":{"visible":not on,"activate":Callable(self,"_grade").bind(id)},"Panel/Btn_Pressed":{"visible":on,"activate":Callable(self,"_grade").bind(id)},
			"Btn_Normal/Label_Normal":{"role":"source_text","text":grade_text(id)},"Btn_Pressed/Label_Pressed":{"role":"source_text","text":grade_text(id)},
			"Btn_Normal/Label_Normal_Num":{"role":"source_text","text":"( %d )" % count},"Btn_Pressed/Label_Pressed_Num":{"role":"source_text","text":"( %d )" % count},
			"Panel/Icon_New":{"visible":false}}
		for suffix: String in SUFFIXES:spec["Btn_Pressed/Img_"+suffix]={"visible":suffix==str(GRADE_SUFFIX.get(id,""))}
		classes.append({"member":CLASS_ROW,"spec":spec})
	var placed: Dictionary=_fill_list(root,out,list+"ListView_Class",classes)
	if not placed.get("ok",false):return placed
	var shown: Array=_deck_of(grade) if tab=="skill" else materials(compose_grade)
	var grid: Dictionary=_fill_skill_grid(root,out,list+"Nd_SkillList/ListView",shown,current)
	if not grid.get("ok",false):return grid
	var filled: Dictionary={"ok":true,"tab":tab,"grade":current,"cards":shown.size(),"icons":grid.icons,"mounted_cards":grid.mounted}
	if tab=="skill" and _showing_stages:_update_stage_list(root,out,_card())
	if tab=="compose":
		root.set_meta("compose_material_counts",counts)
		if not _fusion_result.is_empty():
			return _fill_fusion_result(root,out,filled)
		var reg: Dictionary=_prepare_registered(root,out,shown)
		if not reg.get("ok",false):return reg
		_commit_registered(reg)
		filled["icons"]+=reg.icons
		filled["registered"]=reg.ordered.size()
		filled["registered_icons"]=reg.icons
	return filled

func _fill_fusion_result(root: Node2D, out: Dictionary, filled: Dictionary) -> Dictionary:
	var anchor: Dictionary=_locate(root,out,COMPOSE_INFO+"Nd_Card")
	if not anchor.get("ok",false):return anchor
	var success: bool=_fusion_result.success
	var item: Dictionary=_fusion_result.get("result",{})
	var caption: String=str(item.get("name","")) if success else "재료 %d장 소멸" % int(_fusion_result.consumed)
	# The sealed result mounts the preview slots; the settled face uses only
	# the committed spell and its grade.
	# A success names the card in its new grade's original colour; the
	# consumed-materials caption keeps the authored colour.
	var spec: Dictionary={"Text_Card_Name":GradeFx.name_spec({"grade_id":_fusion_result.get("target_grade_id")} if success else {},caption,_fusion_opened),
		"Panel/Fx_Result_Loop_2":{"exclude":true},"Nd_Info":{"exclude":true},
		"Fx_Glow/Fx_Greade":{"exclude":true},"Fx_Glow/Fx_Result_Start":{"exclude":true}}
	if not _fusion_opened and success and not _fusion_candidates.is_empty() and _pack.manifest.get("scenes",{}).has(FUSION_REEL):
		reel_spec(spec,"",int(_fusion_result.target_grade_id))
	else: spec["Card_Roultte"]={"exclude":true}
	spec["Btn_Card"]={"exclude":true} if _fusion_opened else {"activate":Callable(self,"_open_fusion_result")}
	if not success:
		spec["Fx_Result_Loop_1"]={"exclude":true}
		if _fusion_opened:spec["Fx_Glow"]={"exclude":true}
	var bound: Dictionary={}
	var shown: Dictionary=_scene_of(FUSION_CARD,spec,bound)
	if not shown.get("ok",false):return shown
	var effect: Node2D=shown.scene
	var host: Node2D=anchor.player.source_nodes[anchor.offset]
	host.add_child(effect)
	effect.name="SkillFusionResultCard"
	if not _fusion_opened:
		effect.set_meta("skill_result_bindings",bound)
		effect.seek_frame(60)
		filled["fusion_result"]={"revealed":false,"member":FUSION_CARD}
		return filled
	if success:
		var face: Dictionary=mount_result_face(self,effect,item.merged({"grade_id":_fusion_result.target_grade_id},true))
		filled["result_icon"]=face.get("picture",false)
		var settings: Variant=world().get("presentation_settings")
		var motion: bool=not (settings is Dictionary and (settings.get("reduced_motion",false) or float(settings.get("impact_intensity",1.0))<=0.0))
		if not motion or not effect.play("Fx_Cardname",false).get("ok",false):effect.seek_frame(155)
	else:
		effect.seek_frame(155)
	filled["fusion_result"]={"revealed":true,"success":success,"caption":caption,"member":FUSION_CARD}
	return filled

func _open_fusion_result() -> Dictionary:
	if _fusion_result.is_empty() or _fusion_opened or _fusion_opening:return {"ok":false}
	var effect: Node2D=_scene.find_child("SkillFusionResultCard",true,false)
	var settings: Variant=world().get("presentation_settings")
	var reduced: bool=settings is Dictionary and (settings.get("reduced_motion",false) or float(settings.get("impact_intensity",1.0))<=0.0)
	var finish: Callable=Callable(self,"_finish_fusion_result").bind(_fusion_result)
	if not reduced and is_instance_valid(effect) and _fusion_result.get("success",false) and not _fusion_candidates.is_empty():
		var bound: Dictionary=effect.get_meta("skill_result_bindings",{})
		if _locate(effect,bound,REEL_HOST).get("ok",false):
			var others: Array=[]
			for candidate: Dictionary in _fusion_candidates:
				others.append(int(Rows.row("BuffCard",int(candidate.card_id)).get("SpellClassID",0)))
			var item: Dictionary=_fusion_result.get("result",{})
			var count: int=prepare_reel(self,effect,bound,"",reel_spells(int(item.get("spell_class_id",0)),others))
			if count>0:
				var reel_host: Node2D=GradeFx.cell_node(self,effect,bound,REEL_HOST)
				var reel: Node2D=GradeFx.project(self,effect,bound,REEL_HOST)
				reel_host.name="SkillFusionCandidateReel"
				if _tornado(effect,reel_host,reel,finish):
					_fusion_opening=true
					return {"ok":true,"opening":true}
	if not reveal_intro(effect,finish,not reduced):return _finish_fusion_result()
	_fusion_opening=true
	return {"ok":true,"opening":true}

## The reel of the sealed result (as spin, on the bare SkillCard_Fusion_Card):
## Card_Back and Fx_Card_BackGlow give way to it.
func _tornado(effect: Node2D, reel_host: Node2D, reel: Node2D, done: Callable) -> bool:
	# SkillCard_Fusion_Card offsets: Card_Back 5260, Fx_Card_BackGlow 3584.
	var backs: Array=[effect.source_nodes.get(5260),effect.source_nodes.get(3584)]
	return spin_reel(reel_host,reel,backs,done)

func _finish_fusion_result(expected: Dictionary={}) -> Dictionary:
	if not is_open() or _fusion_result.is_empty() or (not expected.is_empty() and not is_same(expected,_fusion_result)):return {"ok":false}
	_fusion_opened=true
	_fusion_opening=false
	return _stage()

func _prepare_registered(root: Node2D, out: Dictionary, books: Array) -> Dictionary:
	var list: Dictionary=_list(root,out,REGISTERED_LIST)
	if not list.get("ok",false):return list
	var key: String=list.key
	var content: Node2D=list.content
	var previous: Dictionary=content.get_meta("registered_slots",{})
	var slots: Dictionary={}
	var ordered: Array[Node2D]=[]
	var created: Array[Node2D]=[]
	var discard: Array[Node2D]=[]
	var icons: int=0
	for entry: Dictionary in books:
		var id: String=str(entry.physical_id)
		var count: int=int(registered.get(id,0))
		if count<=0:continue
		var existing: Array=previous.get(id,[])
		if fixed_mode:
			# 확정 합성 takes up to 414 copies: one slot per card with its count
			# (Common_Slot/Text_Amount) — TWILIGHT 근사 for the phone.
			var held: Dictionary=existing[0] if not existing.is_empty() and int(existing[0].get("amount",0))==count else {}
			if held.is_empty():
				held=_new_registered_slot(root,key,entry,id,count)
				if not held.get("ok",false):
					for pending: Node2D in created:pending.free()
					return held
				created.append(held.scene)
				if not existing.is_empty():discard.append(existing[0].scene)
			ordered.append(held.scene)
			if held.icon:icons+=1
			slots[id]=[held]
			continue
		var copies: Array=[]
		for n: int in count:
			var slot: Dictionary
			if n<existing.size():
				slot=existing[n]
			else:
				slot=_new_registered_slot(root,key,entry,id)
				if not slot.get("ok",false):
					for pending: Node2D in created:pending.free()
					return slot
				created.append(slot.scene)
			copies.append(slot)
			ordered.append(slot.scene)
			if slot.icon:icons+=1
		slots[id]=copies
	list["previous"]=previous
	list["slots"]=slots
	list["ordered"]=ordered
	list["created"]=created
	list["discard"]=discard
	list["icons"]=icons
	list["geometry"]=_row_geometry(SLOT)
	list["gap"]=float(_node_options(out,REGISTERED_LIST).get("itemMargin",0))
	return list

func _new_registered_slot(root: Node2D, key: String, entry: Dictionary, id: String, amount: int=0) -> Dictionary:
	var spec: Dictionary={}
	_slot_spec(spec,"",int(entry.grade_id),-1)
	if amount>0:spec["Common_Slot/Text_Amount"]={"role":"source_text","text":str(amount),"visible":true}
	spec["Label_Level"]={"visible":false}
	spec["Panel_Fx"]={"exclude":true}
	spec["Common_Slot/Btn"]["touch_enabled"]=false
	spec["Panel/Panel_Slot"]={"input":Callable(self,"_registered_input").bind(id)}
	var out: Dictionary={}
	var built: Dictionary=_scene_of(SLOT,spec,out,key)
	if not built.get("ok",false):return built
	var scene: Node2D=built.scene
	scene.set_meta(ROW_LIST_META,key)
	_forward_row_drags(scene,key,_outer_list_key(root))
	built["icon"]=_slot_icon(scene,out,entry)
	built["amount"]=amount
	return built

func _commit_registered(plan: Dictionary) -> void:
	var content: Node2D=plan.content
	for replaced: Node2D in plan.get("discard",[]):
		if replaced.get_parent()==content:content.remove_child(replaced)
		replaced.queue_free()
	for id: String in plan.previous:
		var old: Array=plan.previous[id]
		var kept: Array=plan.slots.get(id,[])
		for n: int in range(kept.size(),old.size()):
			var removed: Node2D=old[n].scene
			content.remove_child(removed)
			removed.queue_free()
	var ordered: Array[Node2D]=plan.ordered
	var size: Vector2=plan.size
	var geometry: Dictionary=plan.geometry
	var gap: float=plan.gap
	# Authored children precede the dynamic slots, as in the other lists.
	var first: int=content.get_child_count()-(ordered.size()-plan.created.size())
	for index: int in ordered.size():
		var scene: Node2D=ordered[index]
		var at: Vector2=_registered_slot_position(size,geometry.size,gap,index)-(geometry.origin as Vector2)
		scene.position=Vector2(at.x,-at.y)
		if scene.get_parent()==null:content.add_child(scene)
		if scene.get_index()!=first+index:content.move_child(scene,first+index)
	content.set_meta("registered_slots",plan.slots)
	var key: String=plan.key
	var offset: float=float(_scrolls.get(key,{}).get("value",0.0))
	var rows: int=ceili(float(ordered.size())/REGISTERED_COLUMNS)
	var minimum: float=minf(0.0,size.y-(rows*(REGISTERED_ROW+gap)-gap))
	_scrolls[key]={"content":content,"min":minimum,"value":0.0}
	_scroll_to(key,offset)

func _fill_skill_grid(root: Node2D, out: Dictionary, suffix: String, cards: Array, current: int) -> Dictionary:
	var list: Dictionary=_list(root,out,suffix)
	if not list.get("ok",false):return list
	var geometry: Dictionary=_row_geometry(SLOT)
	var gap: float=float(_node_options(out,suffix).get("itemMargin",0))
	var size: Vector2=list.size
	var pitch: float=geometry.size.y+gap
	if size.y<=0.0 or geometry.size.x<=0.0 or geometry.size.y<=0.0 or pitch<=0.0:
		return _fail("source_skill_card_grid_geometry_invalid")
	var key: String=list.key
	var view: String="%s:%d" % [tab,current]
	var rows: int=ceili(float(cards.size())/GRID_COLUMNS)
	var minimum: float=minf(0.0,size.y-(rows*pitch-gap))
	var value: float=clampf(float(_grid_positions.get(view,0.0)),minimum,0.0)
	var state: Dictionary={"content":list.content,"min":minimum,"value":value,"skill_grid":cards,"geometry":geometry,
		"size":size,"gap":gap,"pitch":pitch,"view":view,"mounted":{},"span":Vector2i(-1,-1)}
	var built: Dictionary=_mount_skill_grid(key,state,value)
	if not built.get("ok",false):return built
	_scrolls[key]=state
	(list.content as Node2D).position.y=value
	return {"ok":true,"mounted":state.mounted.size(),"icons":built.icons}

func _mount_skill_grid(key: String, state: Dictionary, value: float) -> Dictionary:
	var size: Vector2=state.size
	var cards: Array=state.skill_grid
	var pitch: float=state.pitch
	var first: int=maxi(0,floori(-value/pitch)-1)*GRID_COLUMNS
	var end: int=mini(cards.size(),(ceili((size.y-value)/pitch)+1)*GRID_COLUMNS)
	var span:=Vector2i(first,end)
	if span==state.span:return {"ok":true,"icons":0}
	var cached_trees: Variant=_stage_trees
	if cached_trees==null:_stage_trees={}
	var prepared: Dictionary=_prepare_skill_slots(key,cards,state.mounted,span)
	_stage_trees=cached_trees
	if not prepared.get("ok",false):return prepared
	var mounted: Dictionary=state.mounted
	var content: Node2D=state.content
	for index: int in mounted.keys():
		if (index>=first and index<end) or (index==_held_slot and _dragging==key):continue
		var old: Node2D=mounted[index]
		content.remove_child(old)
		old.queue_free()
		mounted.erase(index)
	for index: int in prepared.scenes:
		var scene: Node2D=prepared.scenes[index]
		_place(content,scene,state.geometry,_grid_slot_position(size,state.geometry.size,state.gap,index))
		scene.set_meta(ROW_LIST_META,key)
		_forward_row_drags(scene,key)
		mounted[index]=scene
	state.span=span
	return {"ok":true,"icons":prepared.icons}

## Lower-left corner (y up from the list bottom) of registered slot `index`.
static func _registered_slot_position(size: Vector2, extent: Vector2, gap: float, index: int) -> Vector2:
	@warning_ignore("integer_division")
	var row: int=index/REGISTERED_COLUMNS
	var center: Vector2=Vector2(REGISTERED_FIRST_X+float(index%REGISTERED_COLUMNS)*REGISTERED_PITCH_X,float(row)*(REGISTERED_ROW+gap)+REGISTERED_ROW*0.5)
	return Vector2(center.x-extent.x*0.5,size.y-center.y-extent.y*0.5)

static func _grid_slot_position(size: Vector2, extent: Vector2, gap: float, index: int) -> Vector2:
	var left: float=(size.x-extent.x*GRID_COLUMNS-gap*(GRID_COLUMNS-1))*0.5
	@warning_ignore("integer_division")
	var row: int=index/GRID_COLUMNS
	return Vector2(left+float(index%GRID_COLUMNS)*(extent.x+gap),size.y-extent.y-row*(extent.y+gap))

func _prepare_skill_slots(key: String, cards: Array, mounted: Dictionary, span: Vector2i) -> Dictionary:
	var scenes: Dictionary={}
	var icons: int=0
	for index: int in range(span.x,span.y):
		if mounted.has(index):continue
		var entry: Dictionary=cards[index]
		var spec: Dictionary={}
		var remaining: int=int(entry.get("remaining",0))
		_slot_spec(spec,"",int(entry.grade_id),int(entry.get("level",0)) if tab=="skill" else -1)
		spec["Label_Level"]={"role":"source_text","text":"Lv.%d" % int(entry.get("level",0)) if tab=="skill" else str(remaining),"visible":true}
		# Held copies of a deck card (the card and its duplicates), as a 변신 card's count.
		if tab=="skill" and int(entry.get("count",0))>1:spec["Common_Slot/Text_Amount"]={"role":"source_text","text":str(int(entry.count)),"visible":true}
		spec["Panel_Fx"]={"exclude":true}
		# The inner icon button has no action here. Let the slot own touches
		# across its entire surface, including drags that start on the icon.
		spec["Common_Slot/Btn"]["touch_enabled"]=false
		spec["Panel/Panel_Slot"]={"input":Callable(self,"_slot_input").bind(key,index)}
		if tab=="compose":spec["Nd_Grade/Item_Disabled"]={"visible":entry.get("locked",false) or int(registered.get(str(entry.physical_id),0))>=remaining}
		var out: Dictionary={}
		var built: Dictionary=_scene_of(SLOT,spec,out,key)
		if not built.get("ok",false):
			for pending: Node2D in scenes.values():pending.free()
			return built
		var scene: Node2D=built.scene
		scenes[index]=scene
		if tab=="compose":
			var overlay: Dictionary=_locate(scene,out,"Nd_Grade/Item_Disabled")
			if overlay.get("ok",false):
				scene.set_meta("compose_disabled",overlay.player.source_nodes[overlay.offset])
		if _slot_icon(scene,out,entry):icons+=1
	return {"ok":true,"scenes":scenes,"icons":icons}

func _scroll_to(key: String, value: float) -> void:
	var state: Dictionary=_scrolls.get(key,{})
	if state.has("skill_grid") and is_instance_valid(state.content):
		var clamped: float=clampf(value,float(state.min),0.0)
		if not _mount_skill_grid(key,state,clamped).get("ok",false):return
		_grid_positions[state.view]=clamped
	super._scroll_to(key,value)

func _stage() -> Dictionary:
	# The kit remembers ordinary lists by authored node path. The virtual
	# grid restores its own tab/grade position before mounting any slots.
	var previous: Dictionary=_scrolls.duplicate()
	var previous_out: Dictionary=_out
	var previous_result: Dictionary=last_result
	var previous_drag: String=_dragging
	var previous_held: int=_held_slot
	var previous_id:=_shown_id
	for key: String in previous:
		if previous[key].has("skill_grid"):_scrolls.erase(key)
	_held_slot=-1
	if tab=="skill":_stage_deck=deck()
	var result: Dictionary=super._stage()
	_stage_deck=null
	if not result.get("ok",false):
		_scrolls=previous
		_out=previous_out
		last_result=previous_result
		_dragging=previous_drag
		_held_slot=previous_held
		_shown_id=previous_id
	return result

## The card's material books in the popup's order.
func _books(card: Dictionary) -> Array:
	var entries:=materials(int(card.get("grade_id",0)))
	return ordered_books(entries.filter(func(row: Dictionary)->bool:return not row.get("locked",false)),book_order)

## 전체: the feature's order; 수량순: most first; 이름순 (stable).
static func ordered_books(books: Array, order: int) -> Array:
	if order==0:return books
	var keyed: Array=[]
	for index: int in range(books.size()):
		var entry: Dictionary=books[index]
		keyed.append([-int(entry.get("remaining",0)) if order==1 else 0,str(entry.get("name","")) if order==2 else "",index])
	keyed.sort()
	return keyed.map(func(key: Array) -> Dictionary:return books[int(key[2])])

func _cycle_book_order() -> Dictionary:
	book_order=(book_order+1)%BOOK_ORDERS.size()
	page=0
	return _stage()

## 성공 확률 (the popup's Btn_Probability): the levelup quote's own chance.
func _enchant_probability() -> Dictionary:
	var quote: Dictionary=_levelup_quote()
	var card: Dictionary=_card()
	if int(card.get("level",0))>=int(card.get("max_level",0)):
		_message(original_text(TEXT_MAX_LEVEL))
		return {"ok":false}
	_message(original_text(TEXT_LEVELUP_CHANCE,chance_value(float(quote.get("probability_percent",0.0)))))
	return {"ok":true}

func _fill_enchant(root: Node2D, out: Dictionary) -> Dictionary:
	var card: Dictionary=_card()
	var books: Array=_books(card)
	var start: int=page*PAGE_SIZE
	var rows: int=0
	for r: int in range(PAGE_ROWS.size()):
		var line: Array=[]
		for index: int in range(start+r*3,mini(start+r*3+3,books.size())):
			var entry: Dictionary=books[index]
			var spec: Dictionary={}
			_slot_spec(spec,"",int(entry.grade_id),-1)
			var chosen: int=int(feed.get(str(entry.physical_id),0))
			spec["Label_Level"]={"role":"source_text","text":"%d/%d" % [chosen,int(entry.remaining)] if chosen>0 else "%d" % int(entry.remaining),"visible":true}
			spec["Panel_Fx"]={"exclude":true}
			spec["Nd_Grade/Item_Disabled"]={"visible":chosen>=int(entry.remaining)}
			spec["Panel/Panel_Slot"]={"input":Callable(self,"_feed_input").bind(str(entry.physical_id),int(entry.remaining))}
			line.append({"member":SLOT,"spec":spec,"entry":entry})
		var placed: Dictionary=_fill_list(root,out,"Nd_Inventory/ListView_Swipe/"+PAGE_ROWS[r],line,NAN,true)
		if not placed.get("ok",false):return placed
		_icons(placed,line)
		rows+=line.size()
	var shown: Dictionary={"ok":true,"tab":"enchant","card":int(card.get("card_id",0)),"books":books.size(),"page_books":rows,"feed":feed.duplicate()}
	_fill_stage_list(root,out,ENCHANT_STAGES,card)
	var located: Dictionary=_locate(root,out,ENCHANT_ICON)
	if located.get("ok",false):shown["icon"]=_show_picture(located.player,located.offset,spell_icon(int(card.get("spell_class_id",0))))
	return shown

func _icons(placed: Dictionary, rows: Array) -> int:
	var count: int=0
	for index: int in range(rows.size()):
		if _slot_icon(placed.scenes[index],placed.outs[index],rows[index].entry):count+=1
	return count

func _slot_icon(scene: Node2D, out: Dictionary, entry: Dictionary) -> bool:
	var located: Dictionary=_locate(scene,out,"Common_Slot/Sp_IconSample")
	if not located.get("ok",false):return false
	if entry.has("spell_class_id"):return _show_picture(located.player,located.offset,spell_icon(int(entry.spell_class_id)))
	return _show_item_icon(located.player,located.offset,_book_icon(entry))

## The learned card's spell icon (SpellClass IconID).
static func spell_icon(spell_class_id: int) -> Dictionary:
	var rows: Array[Dictionary]=Rows.related("SpellClass","ID",spell_class_id)
	if rows.is_empty():return {"ok":false}
	var info: Dictionary=SkillImages.describe_spell_class_row(rows[-1],"IconID")
	info["ok"]=info.get("texture") is Texture2D
	return info

## A material book's own item icon (its physical record).
func _book_icon(entry: Dictionary) -> Dictionary:
	var instances: Variant=world().get("item_instances")
	var raw: Variant=instances.get(str(entry.get("physical_id","")),{}) if instances is Dictionary else {}
	var record: Dictionary=raw.get("record",{}) if raw is Dictionary else {}
	if record.is_empty():return {"ok":false}
	return SourceImages.describe_item(record,str(entry.get("name","")))

func _book_count(grade_id: int) -> int:
	var total: int=0
	for entry: Dictionary in materials(grade_id):total+=int(entry.get("remaining",0))
	return total

func _registered_count() -> int:
	var total: int=0
	for key: String in registered:total+=int(registered[key])
	return total

func _merge_quote() -> Dictionary:
	var value: Variant=_call("skill_card523_merge_quote",[compose_grade,registered.duplicate(),fixed_mode])
	return value if value is Dictionary else {}

func _merge_preview(selection: Dictionary) -> Dictionary:
	var value: Variant=_call("skill_card523_merge_preview",[compose_grade,selection,fixed_mode])
	return value if value is Dictionary else {}

func _fixed_rule() -> Dictionary:
	var cards: Variant=world().get("skill_cards523") if world()!=null else null
	return cards.fixed_merge_rule(compose_grade) if cards!=null and cards.has_method("fixed_merge_rule") else {}

## 일반 합성 <-> 확정 합성: the registration starts over.
func _set_fixed(value: bool) -> Dictionary:
	if not _fusion_result.is_empty():return _fail("source_skill_card_fusion_result_open")
	if value and _fixed_rule().is_empty():
		_message("이 등급은 확정 합성을 할 수 없습니다")
		return {"ok":false}
	fixed_mode=value
	registered.clear()
	return _stage()

func _levelup_quote() -> Dictionary:
	var card: Dictionary=_card()
	if card.is_empty():return {}
	var tried: Variant=_call("skill_card523_levelup_quote",[int(card.card_id),feed.duplicate(),true])
	if tried is Dictionary and (tried.get("ok",false) or feed.is_empty()):return tried
	var fed: Variant=_call("skill_card523_levelup_quote",[int(card.card_id),feed.duplicate(),false])
	return fed if fed is Dictionary else {}

## --- Input ----------------------------------------------------------------------

static func _released(event: InputEvent) -> bool:
	return (event is InputEventScreenTouch and not event.pressed) or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed)

func _slot_input(event: InputEvent, key: String, index: int) -> void:
	var dragging: bool=_dragging==key
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
		if event.pressed:
			_held_slot=index
			_slot_scrolled=false
	_list_input(event,key)
	# The shared list resets its distance on release. Remember crossing
	# the scroll threshold even when the finger returns to the start.
	if _dragged():_slot_scrolled=true
	if not _released(event):return
	var tap: bool=dragging and _held_slot==index and not _slot_scrolled and not (event is InputEventScreenTouch and event.canceled)
	_held_slot=-1
	_finish_slot_gesture.call_deferred(_scene,key,index,tap)

func _finish_slot_gesture(owner: Node2D, key: String, index: int, tap: bool) -> void:
	if not is_open() or owner!=_scene:return
	var state: Dictionary=_scrolls.get(key,{})
	if not state.has("skill_grid"):return
	if not tap:
		# Release the mounted slot that kept the active drag alive.
		state.span=Vector2i(-1,-1)
		_mount_skill_grid(key,state,state.value)
		return
	var entry: Dictionary=state.skill_grid[index]
	_slot_tap(index,entry)

func _registered_input(event: InputEvent, physical_id: String) -> void:
	if _released(event):_unregister.call_deferred(physical_id)

func _feed_input(event: InputEvent, physical_id: String, remaining: int) -> void:
	if _released(event):_toggle_feed.call_deferred(physical_id,remaining)

## --- Actions --------------------------------------------------------------------

func _tab(name: String) -> Dictionary:
	if not _fusion_result.is_empty():return _fail("source_skill_card_fusion_result_open")
	var previous: String=tab
	var leaving_enchant: bool=name=="skill" and tab=="enchant"
	var was_open: bool=is_open()
	if leaving_enchant and not was_open:feed.clear()
	tab=name
	var result: Dictionary=_stage()
	if result.get("ok",false) and leaving_enchant:feed.clear()
	if not result.get("ok",false) and was_open:tab=previous
	return result

func _grade(id: int) -> Dictionary:
	if not _fusion_result.is_empty():return _fail("source_skill_card_fusion_result_open")
	var previous_grade: int=grade if tab=="skill" else compose_grade
	var previous_selected: int=selected
	var previous_registered: Dictionary=registered.duplicate()
	if tab=="skill":
		grade=id
		selected=-1
	else:
		compose_grade=id
		registered.clear()
	var result: Dictionary=_stage()
	if not result.get("ok",false) and is_open():
		if tab=="skill":
			grade=previous_grade
			selected=previous_selected
		else:
			compose_grade=previous_grade
			registered=previous_registered
	return result

func _slot_tap(index: int, entry: Dictionary={}) -> Dictionary:
	if not _fusion_result.is_empty():return _fail("source_skill_card_fusion_result_open")
	if tab=="skill":
		var previous: int=selected
		selected=index
		if not is_open():return {"ok":false}
		var changed: Dictionary=_update_skill_detail(_card() if entry.is_empty() else entry)
		if not changed.get("ok",false):
			selected=previous
			_update_skill_detail(_card())
		return changed
	var source: Dictionary=_read_compose_materials()
	var books: Array=source.books
	if not entry.is_empty():
		var physical_id: String=str(entry.physical_id)
		index=books.find_custom(func(book: Dictionary) -> bool:return str(book.physical_id)==physical_id)
	if index<0 or index>=books.size():return {"ok":false}
	if books[index].get("locked",false):
		_message(original_text(TEXT_LOCKED))
		return {"ok":false,"code":"source_skill_card_material_locked"}
	var key: String=str(books[index].physical_id)
	var quote: Dictionary=_merge_preview(registered)
	var need: int=int(quote.get("source_amount",0))
	if need>0 and _registered_count()>=need:
		_message("합성에는 %d장이 필요합니다" % need)
		return {"ok":false}
	if int(registered.get(key,0))>=int(books[index].remaining):return {"ok":false}
	var previous: Dictionary=registered.duplicate()
	registered[key]=int(registered.get(key,0))+1
	return _stage_registration(previous,source)

func _update_skill_detail(card: Dictionary) -> Dictionary:
	var spec: Dictionary={}
	_skill_detail_spec(spec,card)
	var result: Dictionary=_apply_content_bindings(spec)
	if not result.get("ok",false):return result
	if _showing_stages:_update_stage_list(_scene,_out,card)
	return {"ok":true,"handled":true,"card":int(card.get("card_id",0))}

func _change_lock(locked: bool) -> Dictionary:
	if not is_open() or tab!="skill":return {"ok":false}
	if _shown_id<=0:return {"ok":false}
	var result: Dictionary=world().skill_cards523.change_material_lock(_shown_id,locked)
	if not result.ok:
		_message(result.reason)
		return result
	# No deck rebuild or stage-list read for a change of just these faces.
	_apply_content_bindings({DETAIL+"Btn_Lock":{"visible":locked},DETAIL+"Btn_Unlock":{"visible":not locked}})
	_message(original_text(TEXT_LOCKED if locked else TEXT_UNLOCKED))
	return result

## The label's place fits "00.0000%" and "Exp" hangs on its left edge: a full
## bar is written 100%, or both overlap.
static func exp_text(value: float) -> String:
	return "100%" if value>=100.0 else "%.4f%%" % value

func _toggle_stage_details(enabled: bool) -> Dictionary:
	if not is_open() or tab!="skill":return {"ok":false}
	_showing_stages=enabled
	return _update_skill_detail(_card())

func _update_stage_list(root: Node2D, out: Dictionary, card: Dictionary) -> void:
	var count: int=_fill_stage_list(root,out,DETAIL_STAGES,card)
	var notice: Dictionary=_locate(root,out,DETAIL+"Nd_LvInfo/Label_None")
	if notice.get("ok",false):notice.player.set_bound_visible(notice.offset,count==0)

## Each ListView has one authored panel template. Preserve its original font,
## arrangement and line height, including continuation lines of one stage.
func _fill_stage_list(root: Node2D, out: Dictionary, suffix: String, card: Dictionary) -> int:
	var list: Dictionary=_list(root,out,suffix)
	if not list.get("ok",false):return 0
	var content: Node2D=list.content
	for previous: Node in content.get_children():
		content.remove_child(previous)
		previous.queue_free()
	content.position=Vector2.ZERO
	_scrolls.erase(list.key)
	var texts: Dictionary=card.get("stage_descriptions",{})
	if texts.is_empty():return 0
	var located: Dictionary=_locate(root,out,suffix)
	var source_list: Dictionary=Scene._node_at_offset(_read_stage_tree(located.member),located.offset)
	var children: Array=source_list.get("children",[])
	if children.size()!=1:return 0
	var panel: Dictionary=children[0]
	var labels: Array=panel.get("children",[])
	var compact: bool=suffix==ENCHANT_STAGES
	if labels.size()!=(2 if compact else 1):return 0
	var level_offset: int=int(labels[0]._offset) if compact else -1
	var text_options: Dictionary=labels[-1].options
	var text_offset: int=int(labels[-1]._offset)
	var font: FontFile=_pack.font(text_options.fontResource)
	if font==null:return 0
	var scope: Array[int]=[]
	_collect_subtree(panel,scope)
	var pitch: float=_authored_extent(panel).y+float(source_list.options.itemMargin)
	var input: Callable=Callable(self,"_list_input").bind(list.key)
	var panel_offset: int=int(panel._offset)
	var bindings: Dictionary={int(located.offset):{"role":"source_list","row_offsets":[panel_offset],"input":input},panel_offset:{"input":input}}
	var rows: Array[Node2D]=[]
	# The fourth description is an effective spell level. The CSB's tip
	# explicitly distinguishes relic levels from the three enhancement steps.
	for stage: int in range(1,mini(3,int(card.get("max_level",0)))+1):
		var text: String=str(texts.get(stage,"")).replace("\r\n","\n").strip_edges()
		if text.is_empty():continue
		var name: String="Lv.%d" % stage
		var wrapped: Dictionary=TextWrap.flow_lines(font,text if compact else name+" "+text,int(text_options.fontSize),float(text_options.widgetOptions.size[0]))
		if not wrapped.get("ok",false):
			for row: Node2D in rows:row.free()
			return 0
		for line: String in wrapped.lines:
			bindings[text_offset]={"role":"source_text","text":line}
			if compact:bindings[level_offset]={"role":"source_text","text":name}
			name=""
			var template:=Scene.new()
			var built: Dictionary=template.configure_nodes(_pack,located.member,scope,bindings)
			if not built.get("ok",false):
				template.free()
				for row: Node2D in rows:row.free()
				return 0
			var row: Node2D=template.source_nodes[panel_offset]
			row.position.y+=pitch*float(rows.size())
			row.get_parent().remove_child(row)
			rows.append(row)
			template.free()
	for row: Node2D in rows:content.add_child(row)
	var used: float=pitch*float(rows.size())-float(source_list.options.itemMargin)
	_scrolls[list.key]={"content":content,"value":0.0,"min":minf(0.0,(list.size as Vector2).y-used)}
	return rows.size()

func _apply_content_bindings(spec: Dictionary) -> Dictionary:
	for suffix: String in spec:
		var binding: Dictionary=spec[suffix]
		if not (binding.has("text") or binding.has("visible") or binding.has("percent")):continue
		var located: Dictionary=_locate(_scene,_out,suffix)
		if not located.get("ok",false):continue
		var player: Node2D=located.player
		var offset: int=located.offset
		for property: String in ["text","percent","visible"]:
			if not binding.has(property):continue
			var result: Dictionary=player.call("set_bound_"+property,offset,binding[property])
			if not result.get("ok",false):return result
		# A card name's grade colour follows the in-place update; a name that
		# was tinted before and has no grade now returns to its authored colour.
		var node: Variant=player.source_nodes.get(offset)
		if binding.has("color"):player.set_bound_color(offset,binding.color)
		elif binding.has("text") and node is Node and (node as Node).has_meta("source_authored_rgb"):player.set_bound_color(offset,[])
	return {"ok":true}

func _unregister(physical_id: String) -> Dictionary:
	if not registered.has(physical_id):return {"ok":false}
	var previous: Dictionary=registered.duplicate()
	registered[physical_id]=int(registered[physical_id])-1
	if int(registered[physical_id])<=0:registered.erase(physical_id)
	return _stage_registration(previous)

## 카드 자동 등록: the feature's own automatic pick (an empty selection).
func _auto_register() -> Dictionary:
	if not _fusion_result.is_empty():return _fail("source_skill_card_fusion_result_open")
	var previous: Dictionary=registered.duplicate()
	registered.clear()
	var quote: Dictionary=_merge_preview({})
	for material: Dictionary in quote.get("materials",[]):registered[str(material.physical_id)]=int(registered.get(str(material.physical_id),0))+int(material.get("quantity",1))
	if registered.is_empty():_message(str(quote.get("reason","등록할 카드가 없습니다")))
	return _stage_registration(previous)

func _read_compose_materials() -> Dictionary:
	var counts: Dictionary={1:0,4:0,5:0}
	var books: Array=[]
	for entry: Dictionary in materials(-1):
		var id: int=int(entry.grade_id)
		if counts.has(id):counts[id]+=int(entry.remaining)
		if id==compose_grade:books.append(entry)
	return {"counts":counts,"books":books}

func _stage_registration(previous: Dictionary, source: Dictionary={}) -> Dictionary:
	if not is_open():return _stage()
	var list: Dictionary=_list(_scene,_out,COMPOSE_GRID)
	var grid: Dictionary=_scrolls.get(list.get("key",""),{})
	if source.is_empty():source=_read_compose_materials()
	# An inventory change can invalidate row indices, quantities or another
	# grade's total. Rebuild from the authoritative source in that case.
	var in_place: bool=grid.get("skill_grid") == source.books and _scene.get_meta("compose_material_counts",{}) == source.counts
	var result: Dictionary=_refresh_registered(grid,source.books) if in_place else _stage()
	if not result.get("ok",false):registered=previous
	return result

func _refresh_registered(grid: Dictionary, books: Array) -> Dictionary:
	_stage_trees={}
	var made: Dictionary=_prepare_registered(_scene,_out,books)
	_stage_trees=null
	if not made.get("ok",false):return made
	var status: Dictionary={}
	_compose_status_spec(status)
	var applied: Dictionary=_apply_content_bindings(status)
	if not applied.get("ok",false):
		for pending: Node2D in made.created:pending.free()
		return applied
	_commit_registered(made)
	for index: int in grid.mounted:
		var scene: Node2D=grid.mounted[index]
		var overlay: Node2D=scene.get_meta("compose_disabled",null) if scene.has_meta("compose_disabled") else null
		if overlay==null:continue
		var entry: Dictionary=books[index]
		overlay.visible=entry.get("locked",false) or int(registered.get(str(entry.physical_id),0))>=int(entry.remaining)
	var filled: Dictionary=last_result.filled
	filled.icons+=int(made.icons)-int(filled.registered_icons)
	filled.registered_icons=made.icons
	filled.registered=(made.ordered as Array).size()
	return last_result

func _merge_probability() -> Dictionary:
	var quote: Dictionary=_merge_preview(registered)
	if fixed_mode:
		_message("확정 합성 (%s %d장 → %s 1장, 100%%)" % [str(GRADES.get(compose_grade,"")),int(quote.get("source_amount",0)),str(GRADES.get(int(quote.get("target_grade_id",0)),""))])
		return {"ok":true}
	var sentence: String=original_text(TEXT_MERGE_CHANCE,chance_value(float(quote.get("probability_percent",0.0))))
	if _open_probability(quote,sentence).get("ok",false):return {"ok":true,"window":true}
	_message(sentence)
	return {"ok":true}

## The candidates come from the same plan 합 성 draws from; it lists them for
## the shown grade even when the registered cards are short.
func _open_probability(quote: Dictionary, sentence: String) -> Dictionary:
	var candidates: Variant=quote.get("candidates",[])
	if not is_open() or not candidates is Array or (candidates as Array).is_empty():return {"ok":false}
	_probability=Probability.ready_for(_probability,_pack,hud())
	if _probability==null:return {"ok":false}
	var parent: Object=_parent.get_ref() if _parent!=null else null
	return _probability.open(parent,sentence,compose_grade,str(GRADES.get(compose_grade,"")),
		_probability.shares(candidates,int(quote.get("target_grade_id",0))))

## The popup's scene while it is open (it owns every press), else null.
func probability_scene() -> Node2D:
	return _probability.input_scene() if _probability!=null else null

func close_probability() -> bool:
	if probability_scene()==null:return false
	_probability.close()
	return true

## 합 성: quote -> HUD confirmation -> the existing merge.
func _merge() -> Dictionary:
	if not _fusion_result.is_empty():return _fail("source_skill_card_fusion_result_open")
	var existing: Variant=_merge_dialog.get_ref() if _merge_dialog!=null else null
	if is_instance_valid(existing) and not existing.is_queued_for_deletion():return _fail("source_skill_card_fusion_review_open")
	var quote: Dictionary=_merge_quote()
	var short: bool=_registered_count()<int(quote.get("source_amount",0))
	if not quote.get("ok",false) or short:
		_message(original_text(TEXT_MERGE_SHORT) if short else str(quote.get("reason",original_text(TEXT_MERGE_SHORT))))
		return {"ok":false}
	var owner: Object=hud()
	if owner==null or not owner.has_method("confirm_action"):return _fail("source_skill_card_window_confirmation_unavailable")
	var token: String=str(quote.token)
	_merge_token=token
	var body: String="%s %d장 → %s 1장\n성공 확률 %s · 실패하면 재료가 사라집니다" % [
		str(GRADES.get(compose_grade,"")),int(quote.source_amount),str(GRADES.get(int(MERGE_TARGET.get(compose_grade,0)),"")),
		percent_text(float(quote.get("probability_percent",0.0)))]
	if fixed_mode:body="%s %d장 → %s 1장\n확정 합성 · 반드시 1장을 얻습니다" % [str(GRADES.get(compose_grade,"")),int(quote.source_amount),str(GRADES.get(int(quote.get("target_grade_id",0)),""))]
	var method: String="confirm_awakening_action" if owner.has_method("confirm_awakening_action") else "confirm_action"
	var raw_candidates: Variant=quote.get("candidates",[])
	var candidates: Array=raw_candidates if raw_candidates is Array else []
	var confirm: Callable=Callable(self,"_confirm_fusion").bind(token,compose_grade,registered.duplicate(),candidates)
	var dialog: Variant=owner.call(method,"스킬 카드 합성",body,"합성",confirm)
	_merge_dialog=weakref(dialog) if is_instance_valid(dialog) else null
	return {"ok":true,"quoted":"skill_card523_merge"}

func _confirm_fusion(_count: int, token: String, quoted_grade: int, selection: Dictionary, candidates: Array) -> void:
	if token!=_merge_token:return
	_merge_token=""
	if tab!="compose" or compose_grade!=quoted_grade or registered!=selection:return
	var value: Variant=_call("skill_card523_merge_execute",[token])
	var done: Dictionary=value if value is Dictionary else {}
	if not done.get("ok",false) or not done.get("saved",false):
		_message(str(done.get("reason","스킬 카드 합성 저장 실패 · 재료 보존")))
		if is_open():_stage()
		return
	registered.clear()
	if not is_open():
		_message(str(done.get("message","합성 성공" if done.get("success",false) else "합성 실패")))
		return
	if _present_result_page(done,candidates):return
	_fusion_result=done
	_fusion_candidates=candidates
	_fusion_opened=false
	_fusion_opening=false
	if not _stage().get("ok",false):
		_fusion_result={}
		_fusion_candidates=[]
		_message(str(done.get("message","합성 성공" if done.get("success",false) else "합성 실패")))
		_stage()

## A successful 합성 opens the client's result page as 변신 합성 does
## (Change_Fusion_All with SkillCard_Fusion_CardSet, source_main_fusion_result_window);
## this window stays under it, covered, and refreshes when it closes.
func _present_result_page(done: Dictionary, candidates: Array) -> bool:
	if not done.get("success",false) or not load(RESULT_PAGE).skill_available(_pack):return false
	var owner: Object=hud()
	var controller: Variant=owner.get("original_main_ui_controller") if owner!=null else null
	if not is_instance_valid(controller) or not controller.has_method("try_open_overlay_window"):return false
	var spells: Array=[]
	for candidate: Variant in candidates:
		if candidate is Dictionary:spells.append(int(Rows.row("BuffCard",int(candidate.get("card_id",0))).get("SpellClassID",0)))
	var target: int=int(done.get("target_grade_id",0))
	var view: Dictionary=(done.get("result",{}) as Dictionary).merged({"grade_id":target,"grade":str(GRADES.get(target,"")),"category":RESULT_CATEGORY,"candidate_spells":spells},true)
	_stage()
	var scene: Node2D=_scene
	var release: Callable=func() -> void:
		if is_open():
			if _scene==scene and is_instance_valid(scene):scene.show()
			_stage()
	var opened: Dictionary=controller.try_open_overlay_window("fusion_result",[[view],RESULT_CATEGORY,true,release,Callable()])
	if not opened.get("ok",false) and not opened.get("handled",false):return false
	if is_instance_valid(scene):scene.hide()
	return true

## --- 실패 횟수 / 보상 받기 (Nd_Reward) -------------------------------------------
## Deck 41 has no failure points (RewardFailPoint 0); its only failure reward
## was the TJ의 쿠폰 retry, removed with the coupon system (사용자 결정
## 2026-12-08 "쿠폰 자체를 삭제해"), so the gauge and its button are not shown.
func _reward_spec(spec: Dictionary, c: String) -> void:
	spec[c+"Nd_Reward"]={"visible":false}

func _dismiss_fusion() -> Dictionary:
	if not _fusion_opened:return {"ok":false}
	_fusion_result={}
	_fusion_candidates=[]
	return _stage()

func _enchant() -> Dictionary:
	var card: Dictionary=_card()
	if card.is_empty() or not bool(card.get("enhanceable",false)):
		_message(original_text(TEXT_MAX_LEVEL) if not card.is_empty() else "카드를 선택하세요")
		return {"ok":false}
	tab="enchant"
	feed.clear()
	page=0
	return _stage()

func _page(delta: int) -> Dictionary:
	page+=delta
	return _stage()

func _toggle_feed(physical_id: String, remaining: int) -> Dictionary:
	var chosen: int=int(feed.get(physical_id,0))
	if chosen>=remaining:feed.erase(physical_id)
	else:feed[physical_id]=chosen+1
	return _stage()

## 자동 선택: same-grade books in order until the gauge would be full.
func _auto_feed() -> Dictionary:
	feed.clear()
	var card: Dictionary=_card()
	var need: int=int(card.get("required_exp",0))-int(card.get("exp",0))
	for entry: Dictionary in materials(int(card.get("grade_id",0))):
		if entry.get("locked",false):continue
		while need>0 and int(feed.get(str(entry.physical_id),0))<int(entry.remaining):
			feed[str(entry.physical_id)]=int(feed.get(str(entry.physical_id),0))+1
			var quote: Variant=_call("skill_card523_levelup_quote",[int(card.card_id),feed.duplicate(),false])
			if not quote is Dictionary or not quote.get("ok",false):
				feed[str(entry.physical_id)]=int(feed[str(entry.physical_id)])-1
				if int(feed[str(entry.physical_id)])<=0:feed.erase(str(entry.physical_id))
				break
			need=int(quote.required_exp)-int(quote.exp_after_feed)
	if feed.is_empty():_message("먹일 수 있는 같은 등급 카드가 없습니다")
	return _stage()

func _clear_feed() -> Dictionary:
	feed.clear()
	return _stage()

## 강화: quote -> HUD confirmation -> the existing feed / attempt.
func _levelup() -> Dictionary:
	var quote: Dictionary=_levelup_quote()
	if not quote.get("ok",false):
		_message(str(quote.get("reason","강화할 수 없습니다")))
		return {"ok":false}
	var owner: Object=hud()
	if owner==null or not owner.has_method("confirm_action"):return _fail("source_skill_card_window_confirmation_unavailable")
	var token: String=str(quote.token)
	var body: String="%s Lv.%d · 경험치 %d → %d / %d\n%s · 아데나 %s" % [str(quote.name),int(quote.level),int(quote.exp),int(quote.exp_after_feed),int(quote.required_exp),
		"강화 시도 (성공 확률 %s)" % percent_text(float(quote.probability_percent)) if bool(quote.get("attempt",false)) else "카드 먹이기만", _number(int(quote.cost.amount))]
	if int(quote.get("wasted_exp",0))>0:body+="\n넘치는 경험치 %d는 사라집니다" % int(quote.wasted_exp)
	FeatureReview.request(owner,"스킬 강화",body,"강화",func(_count: int) -> void:
		var result: Variant=_call("skill_card523_levelup_execute",[token])
		var done: Dictionary=result if result is Dictionary else {}
		# An attempt ends with the client's own result sentence; feeding alone and
		# a refusal keep the feature's message.
		if done.get("ok",false) and done.get("attempted",false):_message(original_text(TEXT_LEVELUP_SUCCESS if done.get("success",false) else TEXT_LEVELUP_FAILURE))
		else:_message(str(done.get("message",done.get("reason",""))))
		if done.get("ok",false):feed.clear()
		if is_open():_stage())
	return {"ok":true,"quoted":"skill_card523_levelup"}

## --- Double tap (presentation_skip.gd): the 합성 result's card ---------------

func skippable() -> bool:
	return is_open() and _fusion_opening

func skip_presentation() -> bool:
	return Skip.finish(_scene)
