extends RefCounted
## The original 523 장비 강화 window: EnchantScene with Enchant_All (단일 강화
## page: "+N 이름을 강화 하시겠습니까?", 주문서 + 대상 slots, 안전 / 비안전 구간,
## stat rows (Enchant_Text_Set), 수수료 / 주문서 수, 강화 확률, 강 화 시 작)
## and Enchant_Inventory (장비 / 주문서 tabs over Inventory_Slot_Set rows,
## 보유 아데나, close). Candidates, chances, costs, the confirmation and the
## roll stay with the existing owners: world._enhancement_candidates supplies
## the rows, 강화 시작 emits hud.enhancement_requested at once (no extra
## confirmation: the original window has none, user request 2026-11-22),
## the world rolls and reopens this window.
## The result is the client's own 강화 결과 screen (Enchant_Result.csb,
## source_main_enchant_result_window): "결과 확인 / 화면을 터치하세요." first,
## a touch reveals the outcome (banner, stat lines), the next touch closes it
## (user request 2026-11-27; nothing closes by itself). A UI pack without
## Enchant_Result keeps the earlier in-window presentation: Enchant_All's
## Fx_Enchant_Start (slot glow) and Enchant_Popup_Message (Success / Fail
## banner, Text_Item) play over the window, then hold their legible result;
## a tap anywhere ends it. No TWILIGHT full-screen result is drawn over the
## original window. Text_Item's result text is a TWILIGHT 근사 (the client's
## string is not in the 523 tables).
## 다중 강화 (Nd_Enchant_Multi, TWILIGHT 근사: the existing single roll run in
## turn): bag taps pick up to MULTI_MAX targets, Nd_Btn_01..10 choose the goal
## +N, 강화 시작 starts scripts/enhancement_series.gd, one roll per ROLL_SECONDS
## with the rolled level's Nd_Gauge filling; the button is then 59094 "강화
## 중지", and stopping or closing keeps the rolls made (NC 2021-04-28). The
## series goes on past a failed or destroyed item (사용자 결정 2026-12-22, the 523
## tables carry no rule for it) and stops at 중지 or when the scroll cannot be
## used. Fewer scrolls (48912) or Adena than
## the goal needs refuse the start. Per level, World.enhancement_series_quote
## reads the same rule owner as the single roll: Label_Num "주문서 필요 수량"
## (the fewest scrolls), Nd_Money Text_Price (수수료, the smallest fee) and
## Text_0 "안전 인챈트 구간이 아닌 아이템이 있습니다." (a roll at or past a
## target's safe level). The client's 48892 confirmation for such a roll is
## not asked: 강화 시작 starts at once (user decision 2026-11-22 "강화 확인창
## 없애", enchant_direct_result_test). No pick / goal says UITextData_Korean
## 48942, a series stopped by the scroll running out says 49011, and each
## target that reached the goal logs 48902 "다중 강화로 %param%(을)(를)
## 획득했습니다.".
## ListView_Item lists the picks as Common_Slot cells (layout: TWILIGHT 근사,
## PICK_CELL); the page's one slot holds the 주문서.
## 다중 강화 bag tools: 강화 단계 선택 opens Nd_SelectMode (+0..+9 / 전체, 확 인
## picks the listed targets at those levels) and 동일 장비 선택 picks every
## target named like the last picked one (both up to MULTI_MAX).
## (실패이력 조회 and the saved 강화 실패 이력 were removed with the attempt
## histories, 사용자 결정 2026-12-08.)
## The 등급 row (Nd_Grade) is authored hidden on the Adena line and stays off.
## 은총 부여 (Nd_Enchant_Grace, opened by using a 성배 from the bag): the owned
## grails, their 절대 / 기본 은총 (Enchant_List_Grace), 주문서 / 수수료 from
## ItemGraceCost, 부여 확률 from ItemGraceBonus; 강화 시작 rolls through the
## existing jade_grail domain (unconfirmed523) and re-granting asks first.
## Left out (no rule for them in this project): the other Enchant_All pages
## (스킬 / 용해 / 삭제), 상세보기,
## tooltips and the other effect layers. The
## 제련 / 속성 제련 / 속성 세공 / 속성 변환 pages open from their bag materials.
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const NativeIcons=preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd")
const Forge=preload("res://scripts/ui/renewal_forge.gd")
const ENCHANT=preload("res://scripts/original_enhancement.gd")
const ResultScreen=preload("res://scripts/ui/original_ui/source_main_enchant_result_window.gd")
const ROOT="UI/EnchantScene.csb"
const ALL="UI/FloatingUi/Enchant_All.csb"
const INVENTORY="UI/FloatingUi/Enchant_Inventory.csb"
const TEXT_SET="UI/FloatingUi/Enchant_Text_Set.csb"
const SMELT_BODY="UI/FloatingUi/Enchant_Tab_Smelt.csb"
const SPIRIT_BODY="UI/FloatingUi/Enchant_Tab_Properties_Smelt.csb"
const TITLE="UI/CommonUi/Inven_Icon_TitleLayout.csb"
const SET="UI/FloatingUi/Inventory_Slot_Set.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
## Common_Slot keeps its button, frame, item picture, selection, amount and
## the (authored hidden) Img_Enchant border.
const MEMBER_SCOPES={SLOT:[15728,15316,15012,9004,6880,4760]}
const REQUIRED: Array[String]=[ROOT,ALL,INVENTORY,TEXT_SET,TITLE,SET,SLOT]
## The result presentation members (an older UI pack without them keeps the
## window and leaves the result to the HUD's fallback).
const FX_START="UI/Effect/Effect_Source/Fx_Enchant_Start.csb"
const POPUP="UI/FloatingUi/Enchant_Popup_Message.csb"
const PRESENTATION: Array[String]=[FX_START,POPUP]
const P_FX="Enchant_All_Layout/Fx_Enchant_Start"
const P_POPUP="Enchant_All_Layout/Enchant_Popup_Message"
const POPUP_SETS: Array[String]=["EnChant_Success","EnChant_Fail"]
## The tab row Enchant_Popup_Message's banner lies on: its texts are hidden
## while the banner plays, so no window text shows through the banner.
const P_TAB="Enchant_All_Layout/Nd_Common/Tab"
## Fx_Enchant_Start's clip (frames 5..115) at the Cocos 60 fps timeline: the
## longer of the two clips (Success 0..80, Fail 100..165).
const PRESENT_SECONDS: float=110.0/60.0
## Enchant_Popup_Message Success (0..80) at 60 fps; Fail is a little shorter.
const BANNER_SECONDS: float=80.0/60.0
## Fx_Enchant_Start's own clip: the 주문서 -> 대상 light streak.
const BEAM_CLIP="Fx_Enchant_Start"
const P_ALL="Enchant_All_Layout/"
const P_COMMON="Enchant_All_Layout/Nd_Common/"
const P_ENCHANT="Enchant_All_Layout/Nd_Enchant/"
const P_PROPERTY="Enchant_All_Layout/Nd_ChangeProperty/"
const P_INV="Enchant_Inventory_Layout/Nd_Inven/Nd_InvenMode/"
const P_SMELT_START=P_ALL+"Nd_Enchant_Btn/Nd_Enchant/Btn_Enchant"
const PROPERTY_BUTTONS={"fire":"Fire","water":"Water","wind":"Wind","earth":"Ground"}
const PROPERTY_NAMES={"fire":"화령","water":"수령","wind":"풍령","earth":"지령"}
const SET_SLOTS: Array[String]=["Slot_1","Slot_2","Slot_3","Slot_4"]
## Inventory_Slot_Set's authored horizontal slot pitch (-117, -41, 35, 111)
## as the line pitch, as the main inventory and the refine window use.
const ROW_PITCH: float=76.0
const ROW_TAIL: float=40.0
## Enchant_Text_Set authors one 40 px line; further stat lines follow it.
const TEXT_PITCH: float=30.0
const TEXT_TAIL: float=20.0
## 다중 강화 picks at most 35 items: the 523 table ConstantData 53162
## MaxMultipleEnchantItemAmount.
const MULTI_MAX: int=35
## Nd_Btn_Auto and Nd_Auto_Enchant stay off: the published evidence for the
## 자동 강화 switch is 축복 / 은총 부여 only (사용자 결정 2026-12-22).
## Seconds per 다중 강화 roll. TWILIGHT 근사: the tables have no 다중 value;
## this is ConstantData 55444 AutoEnchantRepeatInterval (800 ms).
const ROLL_SECONDS: float=0.8
## ListView_Item (426 x 142) holds 6 x 2 cells of exactly 71. TWILIGHT 근사:
## the client fills the list in code, the pack has no row scene for it.
const PICK_CELL: float=71.0
const PICK_COLUMNS: int=6
const PICK_ROWS: int=2
## 동일 장비 선택's basis item is outlined red (NC 2023-03-22 patch note);
## TWILIGHT 근사: the exact tint of the white Img_Enchant border.
const BASIS_TINT:=Color(1.0,0.16,0.12)
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const ITEM_IDENTITY=preload("res://scripts/ui/source523_item_identity.gd")
## UITextData_Korean rows of the client's 다중 강화 (text read from the
## installed tables; the literal is the same row, used without them).
const MULTI_TEXTS: Dictionary={
	31:"아데나가 부족합니다.",
	48882:"최대 {0}개까지 선택할 수 있습니다.",
	48902:"다중 강화로 %param%(을)(를) 획득했습니다.",
	48912:"강화 주문서 수량이 부족합니다.",
	48942:"강화할 아이템과 강화 단계를 선택해 주세요.",
	49011:"강화 주문서를 사용할 수 없는 상태로 인해 다중 강화가 중단되었습니다.",
	59094:"강화 중지"}
## TWILIGHT 근사: the client's sentence is not in the tables.
const MULTI_BARRED="이 주문서는 다중 강화에 사용할 수 없습니다."
const MULTI_NO_ADENA: int=31
const MULTI_LIMIT: int=48882
const MULTI_NO_SCROLL: int=48912
const MULTI_STOP: int=59094
const MULTI_ACQUIRED: int=48902
const MULTI_PICK: int=48942
const MULTI_HALTED: int=49011
const P_MULTI="Enchant_All_Layout/Nd_Enchant_Multi/"
## Enchant_All pages with no rule here, kept out of the scene.
const OTHER_PAGES: Array[String]=["Nd_Enchant_Bless","Nd_Enchant_Smelt","Nd_Enchant_Grace","Nd_ChangeProperty","Nd_Enchant_Properties_Smelt","Nd_Enchant_Skill","Nd_Dissolve","Nd_Delete",
	"Enchant_ToolTip_Bless","Enchant_ToolTip_Skill","Enchant_ToolTip_Smelt","Enchant_ToolTip_Grace","Enchant_ToolTip_Properties_Smelt"]
## The re-grant confirmation (the client's common message box) and its place on
## the 1200x675 design frame (as the dissolve popup).
const MESSAGE="UI/CommonUi/Common_MessageBox.csb"
const MESSAGE_POSITION:=Vector2(600.0,-337.5)
const OTHER_TABS: Array[String]=["Nd_Properties","Nd_Bless","Nd_Magic","Nd_Smelt","Nd_Grace","Nd_Properties_Smelt","Nd_Label"]
signal closed
var _pack: RefCounted
var _tree: RefCounted
var _hud: WeakRef
var _parent: WeakRef
var _scene: Node2D
var _scroll: String=""
var _scroll_row: Dictionary={}
var _blessing: bool=false
var _candidates: Array=[]
var _selected: String=""
var _tab: String="equip"
var multi: bool=false
## 다중 강화 bag tools: 강화 단계 선택 (Nd_SelectMode, levels chosen there;
## [] = 전체) and 동일 장비 선택.
var select_mode: bool=false
var select_levels: Array[int]=[]
## 다중 강화 주문서 tab, Nd_UseBtn: 일괄 사용 (every held scroll of the same use)
## instead of 개별 사용. Each opening of the window starts with 개별 사용 (NC
## 2023-03-22).
var use_all: bool=false
var _pool: Array=[]
var _picked: Array[String]=[]
var _goal: int=0
## World.enhancement_series_quote for the current picks (cached per key).
var _quote_key: Array=[]
var _quote: Dictionary={}
## The pending confirmation (Common_MessageBox).
var _confirm: Dictionary={}
var last_series: Dictionary={}
## The running 다중 강화 (scripts/enhancement_series.gd, one roll per
## ROLL_SECONDS) and its {before, goal, token}.
var _series: RefCounted
var _run: Dictionary={}
var _gauge: Tween
## target_id -> [[player, Text_Amount offset], ...] of the drawn cells.
var _level_texts: Dictionary={}
var _bag: Scroller=Scroller.new()
var _picks: Scroller=Scroller.new()
var _text: Scroller=Scroller.new()
var _last_out: Dictionary={}
var last_result: Dictionary={}
## The pack has Fx_Enchant_Start and Enchant_Popup_Message.
var _presents: bool=false
## The 강화 결과 screen (null: the pack lacks Enchant_Result or its effects).
var _screen: RefCounted
## {kind: "success" | "fail", text, token} while the result plays.
var _presentation: Dictionary={}
## The result screen's data while Fx_Enchant_Start plays before it.
var _beam_detail: Dictionary={}
var _pending_result_refresh: Dictionary = {}
## The committed by-product of the next presented roll ({label, amount}):
## 소실 pays 축복의 가루. Consumed by present_result.
var _result_reward: Dictionary = {}
## {kind, text, message} waiting for the streak and the refreshed list, then
## {scene, token} while the in-window banner plays.
var _banner_next: Dictionary = {}
var _banner: Dictionary = {}
## A 소실 told by the banner leaves nothing selected: the next tap on 강화 시작
## must not roll another item the player did not pick.
var _deselect: bool = false
var _last_presentation_problem: String = ""
var _blocker: Control
var _token: int=0
var _smelt:Dictionary={}
var _smelt_quote:Dictionary={}
var _smelt_status:String=""
var _smith_results: Array[Dictionary]=[]
var _property: Dictionary={}
var _property_choice: String=""

## Drag scrolling of one original ScrollView whose authored first line is
## extended by added lines (the refine window's rule).
class Scroller extends RefCounted:
	var content: Node2D
	var top: float=0.0
	var bottom: float=0.0
	var y: Variant=null
	var drag: bool=false
	var moved: float=0.0
	var pitch: float=76.0

	func bind(row: Variant, lines: int, line_pitch: float, tail: float) -> void:
		content=null
		pitch=line_pitch
		if not row is Node2D:return
		var node: Node=(row as Node2D).get_parent()
		var row_offset: float=(row as Node2D).position.y
		while node!=null and node.name!="SourceOriginalScrollContent":
			if node is Node2D:row_offset+=(node as Node2D).position.y
			node=node.get_parent()
		if not node is Node2D:return
		content=node
		top=content.position.y
		bottom=minf(top,-(row_offset+line_pitch*float(lines-1)+tail))
		if y!=null:content.position.y=clampf(float(y),bottom,top)

	## A ListView's added rows: `extra` px of them lie below its window.
	func bind_list(node: Variant, extra: float, line_pitch: float) -> void:
		content=node if node is Node2D else null
		pitch=line_pitch
		if content==null:return
		top=content.position.y
		bottom=top-maxf(0.0,extra)
		if y!=null:content.position.y=clampf(float(y),bottom,top)

	func keep() -> void:
		if is_instance_valid(content):y=content.position.y

	func input(event: InputEvent) -> void:
		if not is_instance_valid(content):return
		if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
			drag=event.pressed
			if event.pressed:moved=0.0
			return
		var delta: float=0.0
		if event is InputEventScreenDrag:delta=event.relative.y
		elif event is InputEventMouseMotion and drag:delta=event.relative.y
		elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			delta=pitch*(1.0 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1.0)
		if delta==0.0:return
		var scale_y: float=absf(content.get_global_transform_with_canvas().get_scale().y)
		if scale_y>0.0 and not event is InputEventMouseButton:delta/=scale_y
		moved+=absf(delta)
		content.position.y=clampf(content.position.y+delta,bottom,top)
		y=content.position.y

func configure(pack: RefCounted, hud: Node) -> Dictionary:
	for member: String in REQUIRED:
		if not pack.manifest.get("scenes",{}).has(member):return {"ok":false,"handled":false,"code":"source_enchant_window_member_missing","member":member}
	_pack=pack
	_presents=PRESENTATION.all(func(member: String) -> bool: return pack.manifest.get("scenes",{}).has(member))
	var screen: RefCounted=ResultScreen.new()
	_screen=screen if screen.configure(pack,hud).get("ok",false) else null
	if _screen!=null:_screen.finished.connect(_screen_finished)
	_tree=NamedTree.new(pack,MEMBER_SCOPES)
	_hud=weakref(hud)
	return {"ok":true,"configured":true}

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

## Opens on `scroll`'s targets (장비 tab), or on the 주문서 tab without one.
## From a bag detail, a scroll must target that exact physical item.
var _bag_target: String = ""

func open(parent: Node, scroll: String, candidates: Array, blessing: bool=false, bag_target: String="") -> Dictionary:
	if not is_instance_valid(parent):return _fail("source_enchant_window_host_unavailable")
	_parent=weakref(parent)
	_bag.y=null
	_text.y=null
	_selected=""
	use_all=false
	_bag_target=bag_target
	return update(scroll,candidates,blessing)

## The native inventory chose this exact physical material. The source
## EnchantScene still owns the layout and touch controls; only its confirmed
## common start invokes the existing equipment transaction.
func open_smelt(parent:Node,offer:Dictionary)->Dictionary:
	var kind:String=str(offer.get("kind",""))
	var member:String=str({"smelt":SMELT_BODY,"spirit_smelt":SPIRIT_BODY,"elemental_smith":TEXT_SET}.get(kind,""))
	if member.is_empty() or not offer.get("ok",false) or str(offer.get("uid","")).is_empty() or not is_instance_valid(parent):
		return _fail("source_smelt_entry_unavailable")
	if not _pack.manifest.get("scenes",{}).has(member):return _fail("source_smelt_body_unavailable")
	close()
	_parent=weakref(parent)
	_bag.y=null;_text.y=null
	_smelt=offer.duplicate(true)
	_candidates=offer.get("targets",[]).duplicate(true)
	_scroll=str(offer.get("name",""))
	_selected="";_tab="equip";multi=false
	_blessing=false
	_smelt_status="가방에 이 재료에 맞는 장비가 없습니다"
	if kind=="elemental_smith":_smelt_status="주문서와 같은 속성 3단계 이상의 무기가 필요합니다"
	if not _candidates.is_empty():_smelt_status="속성 세공할 무기를 선택하세요" if kind=="elemental_smith" else "제련할 장비를 선택하세요"
	return _restage()

func open_element_management(parent: Node, offer: Dictionary) -> Dictionary:
	if not is_instance_valid(parent) or not offer.get("ok",false) or offer.get("kind") not in ["element_convert","element_remove"]:
		return _fail("source_enchant_element_offer_unavailable")
	close()
	_parent=weakref(parent)
	_bag.y=null
	_text.y=null
	_property=offer.duplicate(true)
	_candidates=_property.targets
	_scroll=str(_property.name)
	_selected=""
	_tab="equip"
	_blessing=false
	multi=false
	return _restage()

## New candidates after an attempt (or another scroll): keeps the selected
## physical item when it is still listed.
func update(scroll: String, candidates: Array, blessing: bool=false) -> Dictionary:
	# The committed world requests refreshed rows immediately. Keep the
	# exact pre-roll slot (including a destroyed item) under the running
	# authored proof, and apply the refreshed owner rows when it ends.
	if is_presenting():
		_pending_result_refresh = {"scroll":scroll,"candidates":candidates.duplicate(true),"blessing":blessing}
		return {"ok":true,"handled":true,"result_refresh_pending":true}
	# A running 다중 강화 owns the window until it ends or is stopped.
	if _series!=null:return {"ok":true,"handled":true,"series_running":true}
	_smelt.clear();_smelt_quote.clear();_smelt_status=""
	_smith_results.clear()
	_property.clear();_property_choice=""
	_grace.clear()
	_blessing=blessing
	if blessing:multi=false
	var blessing_reference: String=str(candidates[0].get("scroll_reference",scroll)) if blessing and not candidates.is_empty() else ""
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var selected_scroll: Dictionary=Forge.selected_scroll(hud,scroll,blessing_reference) if is_instance_valid(hud) else {"reference":scroll}
	if selected_scroll.reference!=_scroll_row.get("reference","") and not _pool.any(func(row: Dictionary) -> bool: return row.reference==selected_scroll.reference):
		_bag.y=null
		_picked.clear()
	_scroll_row=selected_scroll
	_scroll=scroll
	if not _bag_target.is_empty():
		candidates=candidates.filter(func(row: Dictionary) -> bool: return row.get("target_id","")==_bag_target)
		if not scroll.is_empty() and candidates.is_empty() and is_instance_valid(hud):
			hud.show_message("선택한 장비에 사용할 수 있는 주문서를 선택하세요.")
	_candidates=candidates.duplicate(true)
	_prune_picked()
	if scroll.is_empty():multi=false
	if multi and not _multi_allowed():
		multi=false
		_notice(MULTI_BARRED)
	_tab="equip" if not scroll.is_empty() else "scroll"
	if _entry().is_empty():_selected=str(_candidates[0].get("target_id","")) if not _candidates.is_empty() and not _deselect else ""
	_deselect=false
	var staged: Dictionary=_restage()
	_start_banner()
	return staged

func close() -> void:
	# Leaving stops a running 다중 강화; the rolls made so far are saved.
	_end_series(true)
	# Closed under the streak: the result is still told.
	if not _banner_next.is_empty() and not str(_banner_next.message).is_empty():_notice(str(_banner_next.message))
	_banner_next={}
	_banner={}
	_deselect=false
	if _screen!=null and _screen.is_open():_screen.close()
	_blessing=false
	_grace.clear()
	_confirm={}
	_bag_target=""
	_scroll_row={}
	_smelt.clear();_smelt_quote.clear();_smelt_status=""
	_smith_results.clear()
	_property.clear();_property_choice=""
	_presentation={}
	_beam_detail={}
	_pending_result_refresh={}
	_blocker=null
	var previous: Node2D=_scene
	_scene=null
	_bag.content=null
	_text.content=null
	_picks.content=null
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

func scroll_name() -> String:
	return _scroll

func selected() -> String:
	return _selected

func tab() -> String:
	return _tab

func node_keys() -> Dictionary:
	return _last_out

## --- Model ------------------------------------------------------------------

func _entry() -> Dictionary:
	for entry: Variant in _candidates:
		if entry is Dictionary and str(entry.get("target_id",""))==_selected and not _selected.is_empty():return entry
	return {}

func _listing(hud: Node) -> Array:
	if _tab=="equip":return _candidates
	var scrolls: Array=Forge.owned_scrolls(hud)
	if multi:scrolls=scrolls.filter(func(row: Dictionary) -> bool: return _multi_allowed(str(row.name)))
	if hud.get_parent().has_method("enhancement_scroll_pool"):scrolls=hud.get_parent().ENHANCEMENT_SCROLL_USE.sorted(hud.get_parent(),scrolls)
	if _bag_target.is_empty():return scrolls
	var world: Node=hud.get_parent()
	return scrolls.filter(func(row: Dictionary) -> bool:
		var physical: Dictionary=world.item_instances.get(row.get("instance_id",""),{})
		var record: Dictionary=physical.get("record",{})
		return world._scroll_kind(str(row.name),record) in ["weapon","armor","accessory","source"])

## Stat lines: every stat the item has now or after success, with the
## current and the success value.
func _stat_rows(entry: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary]=[]
	var now: Dictionary=entry.get("stats_now",{}) if entry.get("stats_now") is Dictionary else {}
	var next: Dictionary=entry.get("stats_next",{}) if entry.get("stats_next") is Dictionary else {}
	var keys: Array=now.keys()
	for key: Variant in next.keys():
		if not keys.has(key):keys.append(key)
	for key: Variant in keys:
		var a: float=float(now.get(key,0.0))
		var b: float=float(next.get(key,0.0))
		if is_zero_approx(a) and is_zero_approx(b):continue
		var label: String=ENCHANT.stat_label(str(key))
		var sign: float=1.0
		if str(key)=="defense":
			label="AC"
			sign=-1.0
		rows.append({"label":label,"now":_value(a*sign),"next":"%s(%s)" % [_value(b*sign),_delta((b-a)*sign)]})
	return rows

static func _value(value: float) -> String:
	return str(int(round(value))) if is_equal_approx(value,round(value)) else "%.2f" % value

static func _delta(value: float) -> String:
	return ("+" if value>=0.0 else "")+_value(value)

## "+11 마법 지팡이를 강화 하시겠습니까?" with the particle of the last syllable.
static func _title(entry: Dictionary) -> String:
	var name: String=str(entry.get("name","")).get_slice(" · 원본#",0)
	var particle: String="를"
	# "장갑 (각인)" takes the particle of 장갑, not of the closing bracket.
	var spoken: String=name
	while spoken.ends_with(")") and spoken.rfind("(")>0:spoken=spoken.left(spoken.rfind("(")).strip_edges()
	if not spoken.is_empty():
		var code: int=spoken.unicode_at(spoken.length()-1)
		if code>=0xAC00 and code<=0xD7A3 and (code-0xAC00)%28!=0:particle="을"
	var level: int=int(entry.get("level",0))
	return "%s%s%s 강화 하시겠습니까?" % ["+%d " % level if level>0 else "",name,particle]

## --- Stage ------------------------------------------------------------------

func _restage() -> Dictionary:
	_bag.keep()
	_text.keep()
	_picks.keep()
	return _stage()

func _stage() -> Dictionary:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if parent==null or hud==null:return _fail("source_enchant_window_host_unavailable")
	_pool=_scroll_pool(hud)
	var entry: Dictionary=_entry()
	var listing: Array=_listing(hud)
	var smith: bool=_smelt.get("kind")=="elemental_smith"
	var rows: Array[Dictionary]=_smith_rows() if smith else _stat_rows(entry)
	var spec: Dictionary=_spec(hud,entry,listing,rows)
	var out: Dictionary={}
	var built: Dictionary=_tree.scene_of(ROOT,spec,out)
	if not built.get("ok",false):
		last_result=built
		return built
	var next: Node2D=built.scene
	if not _smelt.is_empty():
		var body:String=_smelt_body_path(_smelt.kind)
		if not NamedTree.locate(next,out,body).get("ok",false) or not NamedTree.locate(next,out,P_SMELT_START).get("ok",false):
			next.free()
			return _fail("source_smelt_controls_unavailable")
	if not _property.is_empty() and (not NamedTree.locate(next,out,P_PROPERTY.trim_suffix("/")).get("ok",false) or not NamedTree.locate(next,out,P_SMELT_START).get("ok",false)):
		next.free()
		return _fail("source_enchant_element_controls_unavailable")
	var pictures: int=0
	_level_texts.clear()
	var paged: bool=multi and _smelt.is_empty() and _property.is_empty() and _grace.is_empty()
	var material:Dictionary=Forge.image_record_of(hud,_scroll_row) if not _scroll.is_empty() and _smelt.is_empty() else _smelt.get("record",{})
	if not _property.is_empty():material=_property.record
	if not _grace.is_empty():material=_grace.get("scroll_record",{})
	var material_slot: String=P_MULTI+"Nd_Slot_Multi/Inventory_Slot/Sp_IconSample" if paged else P_COMMON+"Nd_Slot/Inventory_Slot0/Sp_IconSample"
	if not _scroll.is_empty() and _picture(next,out,material_slot,material,_scroll):pictures+=1
	if not paged and not entry.is_empty() and _picture(next,out,P_COMMON+"Nd_Slot/Inventory_Slot1/Sp_IconSample",Forge.image_record_of(hud,entry),str(entry.get("name",""))):pictures+=1
	var filled: Dictionary=_fill_bag(hud,next,out,listing)
	if filled.get("ok",false) and paged:
		var picked_rows: Dictionary=_fill_picks(hud,next,out)
		if not picked_rows.get("ok",false):filled=picked_rows
	var texts: Dictionary=_fill_text(next,out,rows) if filled.get("ok",false) and (_smelt.is_empty() or smith) else filled
	if not texts.get("ok",false):
		next.free()
		last_result=texts
		return texts
	pictures+=int(filled.get("pictures",0))
	var previous: Node2D=_scene
	# EnchantScene is laid out on the 1200x675 design frame.
	next.position=Vector2.ZERO
	parent.add_child(next)
	next.z_index=150
	_scene=next
	_last_out=out
	_input_below_content(next,out,P_INV+"ScrollView_Item")
	_input_below_content(next,out,P_ENCHANT+"Nd_TextSet/ScrollView")
	_bag.bind(_row(next,out,P_INV+"ScrollView_Item/Inventory_Slot_Set"),maxi(1,ceili(float(listing.size())/float(SET_SLOTS.size()))),ROW_PITCH,ROW_TAIL)
	_text.bind(_row(next,out,P_ENCHANT+"Nd_TextSet/ScrollView/TextSet"),maxi(1,rows.size()),TEXT_PITCH,TEXT_TAIL)
	if not _confirm.is_empty():_mount_confirm(next)
	if _series!=null:_start_gauge()
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()
	last_result={"ok":true,"handled":true,"member":ROOT,"scroll":_scroll,"tab":_tab,"candidates":_candidates.size(),"listed":listing.size(),"selected":_selected,
		"stat_rows":rows.size(),"pictures":pictures,"bag_pictures":int(filled.get("bag_pictures",0)),"can_enchant":not entry.is_empty()}
	if not _smelt.is_empty():
		last_result["mode"]=_smelt.kind
		last_result["material_uid"]=_smelt.uid
		last_result["can_smelt"]=_smelt_quote.get("ok",false)
	if not _property.is_empty():
		last_result.merge({"mode":_property.kind,"material_uid":_property.uid,"cost":_property.cost,
			"element_choice":_property_choice,"can_enchant":_property_ready(entry)},true)
	return last_result

func _spec(hud: Node, entry: Dictionary, listing: Array, rows: Array[Dictionary]) -> Dictionary:
	var spec: Dictionary={}
	for page: String in OTHER_PAGES:spec[P_ALL+page]={"exclude":true}
	for tab_name: String in OTHER_TABS:spec[P_COMMON+"Tab/"+tab_name]={"exclude":true}
	for fx: String in ["Fx_Popup_LeftUp","Fx_Popup_RightBottom","Fx_Enchant_Safety","Fx_Item_Active_Right"]:spec[fx]={"exclude":true}
	# The result presentation rests hidden; _play_presentation shows and plays it.
	if _presents:
		spec[P_FX]={"visible":false}
		spec[P_POPUP]={"visible":false}
		for set_name: String in POPUP_SETS:spec[P_POPUP+"/Set/"+set_name+"/Text_Item"]={"role":"source_text","text":" "}
	else:
		spec[P_FX]={"exclude":true}
		spec[P_POPUP]={"exclude":true}
	var has: bool=not entry.is_empty()
	var level: int=int(entry.get("level",0))
	var safe: bool=has and level<int(entry.get("safe_level",0))
	if multi:
		# 목표 수치가 안전이면 푸른색, 비안전이면 붉은색 테두리 (NC 2021-04-28).
		has=not _picked.is_empty() and _goal>0
		safe=has and not bool(series_quote().get("unsafe",false))
	var cursed: bool=_scroll.contains("저주")
	# Frame: 저주 주문서 → Curse; past the safe level → Unsafety; else Bless.
	spec[P_COMMON+"Enchant_Base_Curse"]={"visible":cursed}
	spec[P_COMMON+"Enchant_Base_Unsafety"]={"visible":not cursed and has and not safe}
	spec[P_COMMON+"Enchant_Base_Bless"]={"visible":not cursed and not (has and not safe)}
	# 단일 강화 / 다중 강화 tabs (hidden under the result banner while it plays).
	spec[P_COMMON+"Tab"]={"visible":true}
	spec[P_COMMON+"Tab/Nd_Single"]={"visible":true}
	spec[P_COMMON+"Tab/Nd_Multi"]={"visible":true}
	spec[P_COMMON+"Tab/Nd_Single/Btn_Single_On"]={"visible":not multi}
	spec[P_COMMON+"Tab/Nd_Single/Btn_Single_Off"]={"visible":multi,"activate":Callable(self,"_set_multi").bind(false)}
	spec[P_COMMON+"Tab/Nd_Multi/Btn_Multi_On"]={"visible":multi}
	spec[P_COMMON+"Tab/Nd_Multi/Btn_Multi_Off"]={"visible":not multi,"activate":Callable(self,"_set_multi").bind(true)}
	if multi:
		_multi_spec(hud,spec)
		# The page has its own one slot; the single page's two stay off.
		spec[P_COMMON+"Nd_Slot"]={"exclude":true}
	else:spec[P_ALL+"Nd_Enchant_Multi"]={"exclude":true}
	spec[P_COMMON+"Label_Title"]={"role":"source_text","text":_multi_title() if multi else _title(entry) if has else ("강화할 장비를 선택하세요" if not _scroll.is_empty() else "강화 주문서를 선택하세요")}
	# Slot0: the scroll; Slot1: the target (TWILIGHT forge order 주문서 + 대상).
	var owned: int=int(_scroll_row.get("count",0))
	for slot: String in ["Inventory_Slot0","Inventory_Slot1"]:
		var key: String=P_COMMON+"Nd_Slot/"+slot+"/"
		spec[key+"Sp_IconSample"]={"role":"source_asset_slot","visible":false}
		spec[key+"Sp_Select"]={"visible":false}
		var amount: String=(str(owned) if owned>0 else "") if slot=="Inventory_Slot0" else ("+%d" % level if has and level>0 else "")
		spec[key+"Text_Amount"]={"role":"source_text","text":amount,"visible":not amount.is_empty()}
	spec[P_COMMON+"Nd_Slot/Inventory_Slot0/Btn"]={"activate":Callable(self,"_set_tab").bind("scroll")}
	spec[P_COMMON+"Nd_Slot/Inventory_Slot1/Btn"]={"activate":Callable(self,"_set_tab").bind("equip")}
	spec[P_ALL+"Nd_Enchant"]={"visible":not multi}
	# Nd_Enchant: zone, stats, cost, probability.
	spec[P_ENCHANT+"Label_Safe"]={"visible":has and safe}
	spec[P_ENCHANT+"Label_Unsafe"]={"visible":has and not safe}
	spec[P_ENCHANT+"Nd_TextSet"]={"visible":has and not rows.is_empty()}
	spec[P_ENCHANT+"Nd_TextSet/ScrollView"]={"role":"source_scroll","input":Callable(_text,"input")}
	spec.merge(_text_spec(rows,0,P_ENCHANT+"Nd_TextSet/ScrollView/TextSet/"),true)
	var count: int=int(entry.get("count",1))
	var cost: int=int(entry.get("cost",0))
	spec[P_ENCHANT+"Nd_Money"]={"visible":has and count<=1}
	spec[P_ENCHANT+"Nd_Money/Sp_Icon_Bless"]={"visible":false}
	spec[P_ENCHANT+"Nd_Money/Text_Price"]={"role":"source_text","text":_number(cost)}
	spec[P_ENCHANT+"Nd_Blessed_Cost"]={"visible":has and count>1}
	spec[P_ENCHANT+"Nd_Blessed_Cost/Text_Price"]={"role":"source_text","text":_number(cost)}
	spec[P_ENCHANT+"Nd_Blessed_Cost/Text_Scroll_Amount"]={"role":"source_text","text":_number(count)}
	spec[P_ENCHANT+"Btn_Probability"]={"visible":has,"activate":Callable(self,"_probability")}
	spec[P_ENCHANT+"Btn_Probability_Bless"]={"visible":false}
	spec[P_ALL+"Nd_Enchant_Btn/Nd_Enchant/Btn_Enchant"]={"activate":Callable(self,"_enchant_requested"),"displaystate":has}
	spec[P_ALL+"Nd_Enchant_Btn/Nd_Enchant/Btn_Enchant/Normal"]={"visible":has}
	spec[P_ALL+"Nd_Enchant_Btn/Nd_Enchant/Btn_Enchant/Disabled"]={"visible":not has}
	_button_spec(spec)
	spec[P_ALL+"Btn_FailHistory"]={"visible":false}
	# Enchant_Inventory: 장비 / 주문서 tabs, owned list, Adena, close.
	spec["Enchant_Inventory_Layout/Nd_Inven/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	for name: String in ["Nd_Tab/Nd_Dissolve","Nd_Tab/Nd_Delete","Nd_Number"]:spec[P_INV+name]={"exclude":true}
	# Nd_Grade is authored hidden on the Nd_Adena line: the 용해 list's filter,
	# never shown with the 강화 list.
	spec[P_INV+"Nd_Grade"]={"exclude":true}
	_select_spec(spec)
	var equip: bool=_tab=="equip"
	spec[P_INV+"Nd_Tab/Nd_Equipment/Btn_All_On"]={"visible":equip}
	spec[P_INV+"Nd_Tab/Nd_Equipment/Btn_All_Off"]={"visible":not equip,"activate":Callable(self,"_set_tab").bind("equip")}
	spec[P_INV+"Nd_Tab/Nd_Equipment/Btn_Equip_On"]={"visible":not equip}
	spec[P_INV+"Nd_Tab/Nd_Equipment/Btn_Equip_Off"]={"visible":equip,"activate":Callable(self,"_set_tab").bind("scroll")}
	spec[P_INV+"Nd_Adena/Text_Volume"]={"role":"source_text","text":_number(int(hud.character_state.get("gold",0)))}
	spec[P_INV+"ScrollView_Item"]={"role":"source_scroll","input":Callable(_bag,"input")}
	spec[P_INV+"ScrollView_Item/Inventory_Slot_Set/Nd_Slot/Fx_Slot_UnLock"]={"exclude":true}
	spec[P_INV+"ScrollView_Item/Inventory_Slot_Set/Nd_Slot_Extension"]={"exclude":true}
	spec[P_INV+"ScrollView_Item/Inventory_Slot_Set/Nd_Slot_Extension_Lock"]={"exclude":true}
	spec.merge(_row_spec(listing,0,P_INV+"ScrollView_Item/Inventory_Slot_Set/Nd_Slot/"),true)
	if _blessing:
		var tab_path: String=P_COMMON+"Tab/Nd_Bless"
		spec[tab_path]={"visible":true}
		spec[tab_path+"/Btn_Bless_On"]={"visible":true}
		spec[tab_path+"/Btn_Bless_Off"]={"exclude":true}
		spec[P_COMMON+"Tab/Nd_Single"]={"exclude":true}
		spec[P_COMMON+"Tab/Nd_Multi"]={"exclude":true}
		for suffix: String in ["Label_Safe","Label_Unsafe","Nd_Money","Nd_Blessed_Cost","Btn_Probability"]:
			spec[P_ENCHANT+suffix]={"exclude":true}
		spec[P_COMMON+"Enchant_Base_Unsafety"]={"visible":false}
		spec[P_COMMON+"Enchant_Base_Bless"]={"visible":true}
		spec[P_COMMON+"Label_Title"]={"role":"source_text","text":str(entry.get("name","장비 선택")).get_slice(" · 원본#",0)+" · 축복 부여"}
		spec[P_ENCHANT+"Btn_Probability_Bless"]={"visible":has,"activate":Callable(self,"_probability"),"touch_enabled":has}
	if _blessing or not _smelt.is_empty() or not _property.is_empty():
		spec[P_ALL+"Nd_Btn_Auto"]={"exclude":true}
		spec[P_ALL+"Nd_Enchant_Btn/Nd_Auto_Enchant"]={"exclude":true}
		spec[P_ALL+"Nd_Enchant_Btn/Nd_Enchant"]={"visible":true}
	if not _grace.is_empty():_apply_grace_spec(spec,entry)
	if _smelt.get("kind")=="elemental_smith":_apply_smith_spec(spec,rows)
	elif not _smelt.is_empty():_apply_smelt_spec(spec)
	if not _property.is_empty():_apply_property_spec(spec,entry)
	return spec

## --- 은총 부여 (Nd_Enchant_Grace over the jade_grail domain) -------------------
## {offers, scroll_name, scroll_record} while the 은총 부여 page is shown.
var _grace: Dictionary={}
const GRACE_DOMAIN="jade_grail"

## The 은총 부여 offers of `world` (the existing unconfirmed523 jade_grail
## domain: ItemGrace / ItemGraceCost / ItemGraceBonus); [] without it.
static func grace_offers(world: Node) -> Array:
	var runtime: Object=world.get("unconfirmed523") if world!=null else null
	if runtime==null or not runtime.get("domains") is Dictionary or not (runtime.domains as Dictionary).has(GRACE_DOMAIN):return []
	var domain: Object=runtime.domains[GRACE_DOMAIN]
	if not domain.has_method("grace_offers") or not runtime.has_method("context"):return []
	return domain.grace_offers(runtime.context(),runtime.state.domains.get(GRACE_DOMAIN,{}))

## Opens the window's 은총 부여 page on the owned grails (a bag use of a 성배).
static func open_grace_from(world: Node) -> Dictionary:
	var hud: Object=world.get("hud") if world!=null else null
	var controller: Variant=hud.get("original_main_ui_controller") if hud!=null else null
	if not is_instance_valid(controller) or not controller.has_method("enchant_window"):return {"ok":false,"code":"source_enchant_window_unavailable"}
	if grace_offers(world).is_empty():return {"ok":false,"code":"source_grace_no_grail"}
	if not bool(hud.call("open_original_enhancement","",[])):return {"ok":false,"code":"source_enchant_window_unavailable"}
	var window: RefCounted=controller.enchant_window()
	return window.enter_grace() if window!=null else {"ok":false,"code":"source_enchant_window_unavailable"}

func enter_grace() -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var world: Node=hud.get_parent() if hud!=null else null
	var offers: Array=grace_offers(world)
	if offers.is_empty():return _notice("은총을 부여할 성배가 없습니다")
	var scroll_id: int=int(offers[0].get("scroll_id",0))
	var record: Dictionary=world._catalog_item_from_source_id(str(scroll_id)) if world.has_method("_catalog_item_from_source_id") and scroll_id>0 else {}
	_smelt.clear();_property.clear();_blessing=false;multi=false;_confirm={}
	_grace={"offers":offers,"scroll_record":record,"scroll_name":str(record.get("name","은총 주문서"))}
	_scroll=str(_grace.scroll_name)
	_scroll_row={}
	_candidates=_grace_entries(world,offers)
	_tab="equip"
	if _entry().is_empty():_selected=str(_candidates[0].get("target_id",""))
	return _restage()

static func _grace_entries(world: Node, offers: Array) -> Array:
	var entries: Array=[]
	for offer: Dictionary in offers:
		var uid: String=str(offer.instance_id)
		var name: String=str(world.item_instances.get(uid,{}).get("name","성배"))
		entries.append({"target_id":name+"@@@"+uid,"name":name,"instance_id":uid,"level":0,"count":1,"grace":offer})
	return entries

func grace_mode() -> bool:
	return not _grace.is_empty()

func _apply_grace_spec(spec: Dictionary, entry: Dictionary) -> void:
	var offer: Dictionary=entry.get("grace",{})
	var has: bool=not offer.is_empty()
	var ready: bool=has and str(offer.get("eligibility",""))=="" and int(offer.owned_scrolls)>=int(offer.scrolls) and int(offer.gold)>=int(offer.adena)
	spec[P_COMMON+"Tab/Nd_Single"]={"exclude":true}
	spec[P_COMMON+"Tab/Nd_Multi"]={"exclude":true}
	spec[P_COMMON+"Tab/Nd_Grace"]={"visible":true}
	spec[P_COMMON+"Tab/Nd_Grace/Btn_Grace_On"]={"visible":true}
	spec[P_COMMON+"Tab/Nd_Grace/Btn_Grace_Off"]={"exclude":true}
	spec[P_COMMON+"Enchant_Base_Unsafety"]={"visible":false}
	spec[P_COMMON+"Enchant_Base_Curse"]={"visible":false}
	spec[P_COMMON+"Enchant_Base_Bless"]={"visible":true}
	spec[P_COMMON+"Label_Title"]={"role":"source_text","text":(str(entry.get("name","")).get_slice(" · 원본#",0)+" · 은총 부여") if has else "은총을 부여할 성배를 선택하세요"}
	spec[P_COMMON+"Nd_Slot/Inventory_Slot0/Text_Amount"]={"role":"source_text","text":_number(int(offer.get("owned_scrolls",0))),"visible":has}
	spec[P_COMMON+"Nd_Slot/Inventory_Slot1/Text_Amount"]={"role":"source_text","text":"","visible":false}
	spec[P_COMMON+"Nd_Slot/Inventory_Slot0/Btn"]={"activate":Callable(self,"_grace_odds")}
	spec[P_ALL+"Nd_Enchant"]={"visible":false}
	spec[P_ALL+"Nd_Enchant_Multi"]={"exclude":true}
	spec[P_INV+"Nd_Grade"]={"exclude":true}
	spec[P_INV+"Menu_Button"]={"exclude":true}
	spec[P_ALL+"Nd_Btn_Auto"]={"exclude":true}
	spec[P_ALL+"Nd_Enchant_Btn/Nd_Auto_Enchant"]={"exclude":true}
	var g: String=P_ALL+"Nd_Enchant_Grace/"
	spec[P_ALL+"Nd_Enchant_Grace"]={"visible":true}
	spec[g+"Btn_Probability"]={"visible":has,"activate":Callable(self,"_grace_odds")}
	spec[g+"Nd_Money"]={"visible":has}
	spec[g+"Nd_Money/Sp_Icon_Bless"]={"visible":false}
	spec[g+"Nd_Money/Nd_Scroll/Text_Price_0"]={"role":"source_text","text":"%s/%s" % [_number(int(offer.get("owned_scrolls",0))),_number(int(offer.get("scrolls",0)))]}
	spec[g+"Nd_Money/Text_Price"]={"role":"source_text","text":_number(int(offer.get("adena",0)))}
	var t: String=g+"Enchant_Tab_Grace/"
	spec[t+"Bg"]={"visible":false}
	spec[t+"Sp_Glow"]={"exclude":true}
	spec[t+"Label_Notice"]={"visible":false}
	for index: int in [1,2]:
		var row: String=t+"Enchant_List_Grace_%d/" % index
		var absolute: bool=index==1
		var text: String=str(offer.get("absolute" if absolute else "base",""))
		if text.is_empty():text="은총 없음"
		spec[row+"Nd_Choice_Option"]={"exclude":true}
		spec[row+"Nd_Absolute"]={"visible":absolute}
		spec[row+"Nd_Common"]={"visible":not absolute}
		spec[row+("Nd_Absolute" if absolute else "Nd_Common")+"/Label"]={"role":"source_text","text":text}
	spec[P_ALL+"Nd_Enchant_Btn/Nd_Enchant"]={"visible":true}
	spec[P_ALL+"Nd_Enchant_Btn/Nd_Enchant/Btn_Enchant"]={"activate":Callable(self,"_grace_requested"),"displaystate":ready}
	spec[P_ALL+"Nd_Enchant_Btn/Nd_Enchant/Btn_Enchant/Normal"]={"visible":ready}
	spec[P_ALL+"Nd_Enchant_Btn/Nd_Enchant/Btn_Enchant/Disabled"]={"visible":not ready}

## 부여 확률: the source odds of both grace slots.
func _grace_odds() -> Dictionary:
	var offer: Dictionary=_entry().get("grace",{})
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var runtime: Object=hud.get_parent().get("unconfirmed523") if hud!=null else null
	if offer.is_empty() or runtime==null:return _notice("은총을 부여할 성배를 선택하세요")
	var odds: Dictionary=runtime.domains[GRACE_DOMAIN].grace_odds(int(offer.grace_id))
	var parts: PackedStringArray=[]
	for slot: int in [1,2]:
		var names: PackedStringArray=[]
		for row: Dictionary in odds.get(slot,[]):names.append("%s %.1f%%" % [str(row.name),float(row.percent)])
		parts.append(("절대 은총: " if slot==1 else "기본 은총: ")+", ".join(names))
	return _notice(" / ".join(parts))

## 은총 부여: re-granting asks first (기존 은총은 초기화됩니다).
func _grace_requested() -> Dictionary:
	var entry: Dictionary=_entry()
	var offer: Dictionary=entry.get("grace",{})
	if offer.is_empty():return _notice("은총을 부여할 성배를 선택하세요")
	if bool(offer.get("graced",false)) and _pack.manifest.get("scenes",{}).has(MESSAGE):
		_confirm={"title":"은총 부여","top":"%s의 기존 은총은 초기화됩니다." % str(entry.get("name","")).get_slice(" · 원본#",0),
			"bottom":"주문서 %s개와 아데나 %s를 사용해 다시 부여하시겠습니까?" % [_number(int(offer.scrolls)),_number(int(offer.adena))],
			"yes":Callable(self,"_grace_execute")}
		return _restage()
	return _grace_execute()

func _grace_execute() -> Dictionary:
	var entry: Dictionary=_entry()
	var offer: Dictionary=entry.get("grace",{})
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var world: Node=hud.get_parent() if hud!=null else null
	var runtime: Object=world.get("unconfirmed523") if world!=null else null
	if offer.is_empty() or runtime==null:return _fail("source_grace_unavailable")
	var result: Dictionary=runtime.execute(GRACE_DOMAIN,{"op":"grail_roll","instance_id":str(offer.instance_id)})
	if not result.get("ok",false):
		var reason: String=str(result.get("error",result.get("reason","")))
		return _notice({"grail_insufficient_cost":"은총 주문서 또는 아데나가 부족합니다"}.get(reason,"은총을 부여할 수 없습니다 · "+reason))
	var selected: String=_selected
	var offers: Array=grace_offers(world)
	_grace["offers"]=offers
	_candidates=_grace_entries(world,offers)
	_selected=selected
	if _entry().is_empty() and not _candidates.is_empty():_selected=str(_candidates[0].target_id)
	var now: Dictionary=_entry().get("grace",{})
	_notice("은총 부여 · 절대: %s · 기본: %s" % [str(now.get("absolute","")),str(now.get("base",""))])
	var staged: Dictionary=_restage()
	staged["grace"]=now
	return staged

func _property_ready(entry: Dictionary) -> bool:
	return not entry.is_empty() and (_property.kind=="element_remove" or (PROPERTY_BUTTONS.has(_property_choice) and _property_choice!=entry.element))

func _apply_property_spec(spec: Dictionary, entry: Dictionary) -> void:
	var convert: bool=_property.kind=="element_convert"
	var action: String="속성 변환" if convert else "속성 제거"
	var has_target: bool=not entry.is_empty()
	var ready: bool=_property_ready(entry)
	var current: String=str(entry.get("element",""))
	var stage: int=int(entry.get("element_level",0))
	spec[P_ALL+"Nd_ChangeProperty"]={"visible":true}
	spec[P_ALL+"Nd_Enchant"]={"exclude":true}
	spec[P_COMMON+"Tab/Nd_Single"]={"exclude":true}
	spec[P_COMMON+"Tab/Nd_Multi"]={"exclude":true}
	spec[P_COMMON+"Nd_Slot/Inventory_Slot0/Btn"]={"exclude":true}
	spec[P_COMMON+"Nd_Slot/Inventory_Slot0/Text_Amount"]={"role":"source_text","text":_number(int(_property.quantity))}
	spec[P_INV+"Nd_Tab/Nd_Equipment/Btn_Equip_Off"]={"exclude":true}
	var title: String="%s할 무기를 선택하세요" % action
	if has_target:title=action+" · 기존 세공 효과 제거" if entry.get("smith",false) else action
	spec[P_COMMON+"Label_Title"]={"role":"source_text","text":title}
	spec[P_PROPERTY+"Nd_ButtonSet"]={"visible":convert and has_target}
	for code: String in PROPERTY_BUTTONS:
		var base: String=P_PROPERTY+"Nd_ButtonSet/Btn_"+PROPERTY_BUTTONS[code]+"_"
		var enabled: bool=has_target and code!=current
		var selected: bool=code==_property_choice
		spec[base+"Disabled"]={"visible":not enabled,"touch_enabled":false}
		spec[base+"Pressed"]={"visible":enabled and selected,"touch_enabled":false}
		spec[base+"Normal"]={"visible":enabled and not selected,"activate":Callable(self,"_choose_property").bind(code)}
	var money: String=P_PROPERTY+"Nd_Money/"
	spec[money.trim_suffix("/")]={"visible":has_target}
	for node: String in ["Price_Bg","Sp_Icon_Money","Text_1"]:spec[money+node]={"visible":convert}
	spec[money+"Text_Price"]={"role":"source_text","text":_number(int(_property.cost)),"visible":convert}
	spec[money+"Nd_Option_2"]={"exclude":true}
	spec[money+"Nd_Option_3"]={"exclude":true}
	spec[money+"Nd_Option_1/Text_Before"]={"role":"source_text","text":"%s %d단" % [PROPERTY_NAMES.get(current,""),stage] if has_target else ""}
	var after: String="없음"
	if convert:after="%s %d단" % [PROPERTY_NAMES[_property_choice],stage] if ready else "속성을 선택하세요"
	spec[money+"Nd_Option_1/Text_After"]={"role":"source_text","text":after}
	spec[P_SMELT_START]={"activate":Callable(self,"_execute_property"),"displaystate":ready}
	spec[P_SMELT_START+"/Normal"]={"visible":ready}
	spec[P_SMELT_START+"/Disabled"]={"visible":not ready}
	for state: String in ["Normal","Disabled"]:spec[P_SMELT_START+"/"+state+"/Label"]={"role":"source_text","text":action}

func _choose_property(code: String) -> Dictionary:
	var entry: Dictionary=_entry()
	if _property.get("kind")!="element_convert" or entry.is_empty() or not PROPERTY_BUTTONS.has(code) or code==entry.element:
		return _fail("source_enchant_element_choice_unavailable")
	_property_choice=code
	return _restage()

func _execute_property() -> Dictionary:
	var entry: Dictionary=_entry()
	if _property.is_empty() or not _property_ready(entry):return _fail("source_enchant_element_choice_unavailable")
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var world: Node=hud.get_parent() if is_instance_valid(hud) else null
	if not is_instance_valid(world) or not world.has_method("native_element_management523_commit"):return _fail("source_enchant_element_owner_unavailable")
	var outcome: Dictionary=world.native_element_management523_commit(_property,entry,_property_choice)
	if outcome.get("ok",false):_close_requested()
	return outcome

func _apply_smelt_spec(spec:Dictionary)->void:
	var spirit:bool=_smelt.kind=="spirit_smelt"
	var body:String=P_ALL+("Nd_Enchant_Properties_Smelt" if spirit else "Nd_Enchant_Smelt")
	var tab:String=P_COMMON+"Tab/"+("Nd_Properties_Smelt" if spirit else "Nd_Smelt")
	var tab_button:String="Btn_Properties_Smelt_" if spirit else "Btn_Smelt_"
	var can:bool=_smelt_quote.get("ok",false)
	spec[body]={"visible":true}
	spec[body+"/Nd_Money"]={"visible":can}
	spec[body+"/Nd_Money/Text_Price"]={"role":"source_text","text":_number(int(_smelt_quote.get("gold_cost",0))) if can else ""}
	spec[body+"/Label_Time_Notice"]={"visible":false}
	var content:String="Enchant_Tab_Properties_Smelt" if spirit else "Enchant_Tab_Smelt"
	spec[body+"/"+content+"/Label_Notice"]={"visible":false}
	spec[P_ALL+"Nd_Enchant"]={"exclude":true}
	spec[P_COMMON+"Tab/Nd_Single"]={"exclude":true}
	spec[P_COMMON+"Tab/Nd_Multi"]={"exclude":true}
	spec[tab]={"visible":true}
	spec[tab+"/"+tab_button+"On"]={"visible":true}
	spec[tab+"/"+tab_button+"Off"]={"visible":false}
	spec[P_COMMON+"Label_Title"]={"role":"source_text","text":_smelt_status}
	spec[P_COMMON+"Nd_Slot/Inventory_Slot0/Btn"]={"visible":false}
	spec[P_COMMON+"Nd_Slot/Inventory_Slot0/Text_Amount"]={"role":"source_text","text":str(_smelt.get("quantity",0)),"visible":int(_smelt.get("quantity",0))>0}
	spec[P_INV+"Nd_Tab/Nd_Equipment/Btn_Equip_Off"]={"visible":false}
	var start:String=P_SMELT_START
	spec[start]={"activate":Callable(self,"_smelt_execute"),"displaystate":can}
	spec[start+"/Normal"]={"visible":can}
	spec[start+"/Disabled"]={"visible":not can}
	for state:String in ["Normal","Disabled"]:
		spec[start+"/"+state+"/Label"]={"role":"source_text","text":"제련 시작"}

func _smith_rows() -> Array[Dictionary]:
	if not _smith_results.is_empty():return _smith_results
	if not _smelt_quote.get("ok",false):return []
	return [{"label":"속성 추가 피해","now":"","next":"새로 추첨"},
		{"label":"속성 치명타 확률","now":"","next":"새로 추첨"}]

func _apply_smith_spec(spec: Dictionary, rows: Array[Dictionary]) -> void:
	var tab: String=P_COMMON+"Tab/Nd_Properties"
	var ready: bool=_smelt_quote.get("ok",false)
	spec[P_COMMON+"Tab/Nd_Single"]={"exclude":true}
	spec[P_COMMON+"Tab/Nd_Multi"]={"exclude":true}
	spec[tab]={"visible":true}
	spec[tab+"/Btn_Properties_On"]={"visible":true,"touch_enabled":false}
	spec[tab+"/Btn_Properties_Off"]={"exclude":true}
	spec[P_COMMON+"Label_Title"]={"role":"source_text","text":_smelt_status}
	spec[P_COMMON+"Nd_Slot/Inventory_Slot0/Btn"]={"exclude":true}
	spec[P_COMMON+"Nd_Slot/Inventory_Slot0/Text_Amount"]={"role":"source_text","text":_number(int(_smelt.quantity))}
	spec[P_INV+"Nd_Tab/Nd_Equipment/Btn_Equip_Off"]={"exclude":true}
	for node: String in ["Label_Safe","Label_Unsafe","Nd_Blessed_Cost","Btn_Probability","Btn_Probability_Bless"]:
		spec[P_ENCHANT+node]={"exclude":true}
	spec[P_ENCHANT+"Nd_TextSet"]={"visible":not rows.is_empty()}
	spec[P_ENCHANT+"Nd_Money"]={"visible":ready}
	spec[P_ENCHANT+"Nd_Money/Text_Price"]={"role":"source_text","text":_number(int(_smelt_quote.get("gold_cost",0)))}
	spec[P_SMELT_START]={"activate":Callable(self,"_smelt_execute"),"displaystate":ready}
	spec[P_SMELT_START+"/Normal"]={"visible":ready}
	spec[P_SMELT_START+"/Disabled"]={"visible":not ready}
	for state: String in ["Normal","Disabled"]:spec[P_SMELT_START+"/"+state+"/Label"]={"role":"source_text","text":"세공 시작"}

static func _smelt_body_path(kind:String)->String:
	if kind=="elemental_smith":return P_COMMON+"Tab/Nd_Properties"
	return P_ALL+("Nd_Enchant_Properties_Smelt/Enchant_Tab_Properties_Smelt" if kind=="spirit_smelt" else "Nd_Enchant_Smelt/Enchant_Tab_Smelt")

func _smelt_action()->Dictionary:
	return {"kind":_smelt.get("kind",""),"target_id":_selected,"material_ids":[str(_smelt.get("uid",""))]}

func _smelt_select(entry:Dictionary)->Dictionary:
	_smith_results.clear()
	_selected=str(entry.get("target_id",""))
	var hud:Node=_hud.get_ref() if _hud!=null else null
	var world:Node=hud.get_parent() if is_instance_valid(hud) else null
	if not is_instance_valid(world) or not world.has_method("native_smelt523_quote"):return _fail("source_smelt_owner_unavailable")
	_smelt_quote=world.native_smelt523_quote(_smelt_action())
	_smelt_status="%s · 재료 1개" % str(entry.get("name",""))
	if _smelt.get("kind")=="elemental_smith":_smelt_status="속성 %d단계 · 주문서 1장으로 두 효과를 다시 부여합니다" % int(entry.get("element_level",0))
	if not _smelt_quote.get("ok",false):_smelt_status=str(_smelt_quote.get("error","원본 가공 조건을 확인하세요"))
	return _restage()

func _smelt_execute()->Dictionary:
	if _smelt.is_empty() or not _smelt_quote.get("ok",false):return {"ok":false,"handled":true}
	var hud:Node=_hud.get_ref() if _hud!=null else null
	var world:Node=hud.get_parent() if is_instance_valid(hud) else null
	if not is_instance_valid(world) or not world.has_method("native_smelt523_commit"):return _fail("source_smelt_owner_unavailable")
	_smelt_quote.clear()
	var outcome:Dictionary=world.native_smelt523_commit(_smelt_action())
	_smelt_status=str(outcome.get("detail","제련 완료")) if outcome.get("ok",false) else str(outcome.get("error","제련을 완료하지 못했습니다"))
	if outcome.get("ok",false):
		_smelt["quantity"]=maxi(0,int(_smelt.get("quantity",0))-1)
		if _smelt.get("kind")=="elemental_smith":
			for effect: Dictionary in outcome.get("effects",[]):
				for key: String in effect:
					if key.begins_with("equipment523_element_flat_"):
						_smith_results.append({"label":"속성 추가 피해","now":"","next":"+%d" % int(effect[key])})
					elif key=="equipment523_element_crit_pct":
						_smith_results.append({"label":"속성 치명타 확률","now":"","next":"+%s%%" % _value(float(effect[key]))})
	_restage()
	return outcome


func _text_spec(rows: Array[Dictionary], index: int, prefix: String) -> Dictionary:
	var row: Dictionary=rows[index] if index<rows.size() else {}
	return {prefix+"Text_List_1":{"role":"source_text","text":str(row.get("label",""))},
		prefix+"Text_List_1_0":{"role":"source_text","text":str(row.get("now",""))},
		prefix+"Text_List_1_Value":{"role":"source_text","text":str(row.get("next",""))}}

## Spec of one Inventory_Slot_Set line (four slots from `line`*4).
func _row_spec(listing: Array, line: int, prefix: String) -> Dictionary:
	var spec: Dictionary={}
	for index: int in range(SET_SLOTS.size()):
		var key: String=prefix+SET_SLOTS[index]+"/"
		var at: int=line*SET_SLOTS.size()+index
		var entry: Dictionary=listing[at] if at<listing.size() else {}
		spec[key+"Sp_IconSample"]={"role":"source_asset_slot","visible":false}
		var reference: String=str(entry.get("target_id",entry.get("reference","")))
		var chosen: bool=not entry.is_empty() and ((reference in _picked if multi else reference==_selected) if _tab=="equip" else (reference==_scroll_row.get("reference","") if _pool.is_empty() else _pool.any(func(row: Dictionary) -> bool: return row.reference==reference)))
		spec[key+"Sp_Select"]={"visible":chosen}
		spec[key+"Img_Enchant"]={"visible":multi and _tab=="equip" and not reference.is_empty() and _is_basis(reference)}
		var text: String=""
		if not entry.is_empty():
			if _tab=="equip":text="+%d" % int(entry.get("level",0)) if int(entry.get("level",0))>0 else ""
			else:text=_number(int(entry.get("count",0)))
		spec[key+"Text_Amount"]={"role":"source_text","text":text,"visible":not text.is_empty()}
		spec[key+"Btn"]={"activate":Callable(self,"_slot_pressed").bind(at,reference)}
	return spec

func _fill_bag(hud: Node, root: Node2D, out: Dictionary, listing: Array) -> Dictionary:
	var pictures: int=0
	var lines: int=maxi(1,ceili(float(listing.size())/float(SET_SLOTS.size())))
	var prefix: String=P_INV+"ScrollView_Item/Inventory_Slot_Set/Nd_Slot/"
	for index: int in range(SET_SLOTS.size()):
		_tint_basis(root,out,prefix+SET_SLOTS[index]+"/Img_Enchant")
		if index<listing.size():_keep_level_text(root,out,prefix+SET_SLOTS[index],listing[index])
		_forward(root,out,prefix+SET_SLOTS[index]+"/Btn",_bag)
		if index<listing.size() and _picture(root,out,prefix+SET_SLOTS[index]+"/Sp_IconSample",Forge.image_record_of(hud,listing[index]),str(listing[index].get("name",""))):pictures+=1
	if lines>1:
		var row: Variant=_row(root,out,P_INV+"ScrollView_Item/Inventory_Slot_Set")
		if not row is Node2D or row.get_parent()==null:return _fail("source_enchant_window_slot_row_missing")
		_later_lines=[]
		_later_line={}
		var first: int=_first_line()
		for line: int in range(1,lines):
			if hud.is_inside_tree() and (line<first or line>=first+lines_at_once):
				_later_lines.append(line)
				continue
			var built: Dictionary=_fill_line(hud,row,listing,line)
			if not built.get("ok",false):return built
			pictures+=int(built.pictures)
		if not _later_lines.is_empty():_schedule_lines(root,row,listing.size())
	return {"ok":true,"bag_pictures":pictures,"pictures":pictures}

func _fill_line(hud: Node, row: Node2D, listing: Array, line: int) -> Dictionary:
	var started: Dictionary=_start_line(row,listing,line)
	if not started.get("ok",false):return started
	var pictures: int=0
	for index: int in range(SET_SLOTS.size()):pictures+=_fill_slot(hud,started,listing,index)
	return {"ok":true,"pictures":pictures}

func _start_line(row: Node2D, listing: Array, line: int) -> Dictionary:
	var row_out: Dictionary={}
	var spec: Dictionary=_row_spec(listing,line,"Nd_Slot/")
	spec["Nd_Slot/Fx_Slot_UnLock"]={"exclude":true}
	spec["Nd_Slot_Extension"]={"exclude":true}
	spec["Nd_Slot_Extension_Lock"]={"exclude":true}
	var built: Dictionary=_tree.scene_of(SET,spec,row_out)
	if not built.get("ok",false):return built
	var scene: Node2D=built.scene
	scene.position=row.position+Vector2(0.0,ROW_PITCH*float(line))
	row.get_parent().add_child(scene)
	for index: int in range(SET_SLOTS.size()):
		_tint_basis(scene,row_out,"Nd_Slot/"+SET_SLOTS[index]+"/Img_Enchant")
		_forward(scene,row_out,"Nd_Slot/"+SET_SLOTS[index]+"/Btn",_bag)
		var at: int=line*SET_SLOTS.size()+index
		if at<listing.size():_keep_level_text(scene,row_out,"Nd_Slot/"+SET_SLOTS[index],listing[at])
	return {"ok":true,"scene":scene,"out":row_out,"line":line}

## One item picture of a started line; 1 when it is drawn.
func _fill_slot(hud: Node, started: Dictionary, listing: Array, index: int) -> int:
	var at: int=int(started.line)*SET_SLOTS.size()+index
	if at>=listing.size():return 0
	return 1 if _picture(started.scene,started.out,"Nd_Slot/"+SET_SLOTS[index]+"/Sp_IconSample",Forge.image_record_of(hud,listing[at]),str(listing[at].get("name",""))) else 0

## The bag list is rebuilt when the window opens and on every selection. Only
## the lines in and next to the view are built at once; the others follow in
## LATER_USEC of each frame (a line's scene, then its pictures), the nearest to
## the view first (a drag is met by its next lines).
const LATER_USEC: int=8000
var lines_at_once: int=9
var _later_lines: Array=[]

func _first_line() -> int:
	return maxi(0,floori((_bag.top-float(_bag.y))/ROW_PITCH)-1) if _bag.y!=null else 0

## [page, its first line, listed items] the later lines belong to.
var _later_page: Array=[]
## The started line {scene, out, line, slot: its next picture}, or {}.
var _later_line: Dictionary={}

func _schedule_lines(root: Node2D, row: Node2D, listed: int) -> void:
	_later_page=[weakref(root),weakref(row),listed]
	_later_line={}
	_next_line()

func _next_line() -> void:
	var tree: SceneTree=(_hud.get_ref() as Node).get_tree()
	if not tree.process_frame.is_connected(_fill_later):tree.process_frame.connect(_fill_later,CONNECT_ONE_SHOT)

func _fill_later() -> void:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	# A closed window or a page without later lines has nothing to fill.
	if hud==null or not hud.is_inside_tree() or not _later_pending() or not is_open() or _later_page[0].get_ref()!=_scene or _later_page[1].get_ref()==null:return
	var listing: Array=_listing(hud)
	if listing.size()!=int(_later_page[2]):return
	var started: int=Time.get_ticks_usec()
	while _later_pending() and Time.get_ticks_usec()-started<LATER_USEC:
		if _later_line.is_empty():
			_later_line=_start_line(_later_page[1].get_ref(),listing,_nearest_line())
			_later_line["slot"]=0
			if not _later_line.get("ok",false):_later_line={}
			continue
		var drawn: int=_fill_slot(hud,_later_line,listing,int(_later_line.slot))
		if last_result.has("pictures"):
			last_result.pictures=int(last_result.pictures)+drawn
			last_result.bag_pictures=int(last_result.get("bag_pictures",0))+drawn
		_later_line.slot=int(_later_line.slot)+1
		if int(_later_line.slot)>=SET_SLOTS.size():_later_line={}
	if _later_pending():_next_line()

func _later_pending() -> bool:
	return not _later_lines.is_empty() or not _later_line.is_empty()

## Takes the later line nearest to the view.
func _nearest_line() -> int:
	var middle: float=float(_first_line())+float(lines_at_once)*0.5
	var next: int=0
	for index: int in _later_lines.size():
		if absf(float(_later_lines[index])-middle)<absf(float(_later_lines[next])-middle):next=index
	return int(_later_lines.pop_at(next))

## ListView_Item of the 다중 강화 page: the picked items in pick order.
func _fill_picks(hud: Node, root: Node2D, out: Dictionary) -> Dictionary:
	var node: Variant=_row(root,out,P_MULTI+"ListView_Item")
	var content: Variant=node.get_meta("source_list_content") if is_instance_valid(node) and node.has_meta("source_list_content") else null
	if not content is Node2D:return _fail("source_enchant_window_pick_list_missing")
	var size: Vector2=NamedTree.list_size(out,_pack,ALL,P_MULTI+"ListView_Item")
	var index: int=0
	for id: String in _picked:
		var entry: Dictionary=_listed(id)
		if entry.is_empty():continue
		var level: int=int(entry.get("level",0))
		var row_out: Dictionary={}
		var built: Dictionary=_tree.scene_of(SLOT,{"Btn":{"exclude":true},"Sp_IconSample":{"role":"source_asset_slot","visible":false},"Sp_Select":{"visible":false},
			"Text_Amount":{"role":"source_text","text":"+%d" % level,"visible":level>0}},row_out)
		if not built.get("ok",false):return built
		var cell:=Vector2(float(index%PICK_COLUMNS)+0.5,float(index/PICK_COLUMNS)+0.5)*PICK_CELL
		built.scene.position=Vector2(cell.x,cell.y-size.y)
		(content as Node2D).add_child(built.scene)
		_keep_level_text(built.scene,row_out,"",entry)
		_picture(built.scene,row_out,"Sp_IconSample",Forge.image_record_of(hud,entry),str(entry.get("name","")))
		index+=1
	_picks.bind_list(content,float(ceili(float(index)/float(PICK_COLUMNS))-PICK_ROWS)*PICK_CELL,PICK_CELL)
	return {"ok":true,"picked":index}

func _tint_basis(root: Node2D, out: Dictionary, suffix: String) -> void:
	var node: Variant=_row(root,out,suffix) if multi else null
	if node is CanvasItem:(node as CanvasItem).modulate=BASIS_TINT

func _keep_level_text(root: Node2D, out: Dictionary, slot: String, entry: Dictionary) -> void:
	if not multi or _tab!="equip":return
	var located: Dictionary=NamedTree.locate(root,out,(slot+"/Text_Amount").trim_prefix("/"))
	if not located.get("ok",false):return
	var id: String=str(entry.get("target_id",""))
	if not _level_texts.has(id):_level_texts[id]=[]
	_level_texts[id].append([located.player,located.offset])

func _listed(target_id: String) -> Dictionary:
	for entry: Variant in _candidates:
		if entry is Dictionary and str(entry.get("target_id",""))==target_id:return entry
	return {}

func _fill_text(root: Node2D, out: Dictionary, rows: Array[Dictionary]) -> Dictionary:
	if rows.size()<=1:return {"ok":true}
	var row: Variant=_row(root,out,P_ENCHANT+"Nd_TextSet/ScrollView/TextSet")
	if not row is Node2D or row.get_parent()==null:return _fail("source_enchant_window_text_row_missing")
	for index: int in range(1,rows.size()):
		var built: Dictionary=_tree.scene_of(TEXT_SET,_text_spec(rows,index,""),{})
		if not built.get("ok",false):return built
		var scene: Node2D=built.scene
		scene.position=row.position+Vector2(0.0,TEXT_PITCH*float(index))
		row.get_parent().add_child(scene)
	return {"ok":true}

func _row(root: Node2D, out: Dictionary, suffix: String) -> Variant:
	var located: Dictionary=NamedTree.locate(root,out,suffix)
	if not located.get("ok",false):return null
	return located.player.source_nodes.get(located.offset)

## The ScrollView's drag area is created above its content; under the
## content the slot buttons receive their taps (drags over them are forwarded
## back to the scroll by _forward).
static func _input_below_content(root: Node2D, out: Dictionary, suffix: String) -> void:
	var located: Dictionary=NamedTree.locate(root,out,suffix)
	if not located.get("ok",false):return
	var node: Variant=located.player.source_nodes.get(located.offset)
	var scroll: Variant=node.get_meta("source_scroll") if is_instance_valid(node) and node.has_meta("source_scroll") else null
	var area: Variant=scroll.input_control() if is_instance_valid(scroll) else null
	if area is Control and area.get_parent()==scroll:scroll.move_child(area,0)

## Dragging over a slot scrolls the list (the slot button keeps its tap).
func _forward(root: Node2D, out: Dictionary, suffix: String, scroller: Scroller) -> void:
	var node: Variant=_row(root,out,suffix)
	var button: Variant=node.get_meta("source_button",null) if is_instance_valid(node) and node.has_meta("source_button") else null
	var area: Variant=button.get("_input_area") if is_instance_valid(button) else null
	if area is Control and not area.gui_input.is_connected(scroller.input):area.gui_input.connect(scroller.input)
	# The bag targets in this window belong to this exact transaction, never
	# to the main inventory PointerTransfer. Route their original button.
	if (not _smelt.is_empty() or not _bag_target.is_empty()) and is_instance_valid(button):
		button.set_meta("source_drag_forward",Callable(scroller,"input"))
		var ancestor:Node=node
		while is_instance_valid(ancestor) and ancestor!=root:
			var identity:Variant=ancestor.get_meta("original_ui_source",{})
			if identity is Dictionary and identity.get("scene")==SLOT:
				ancestor.set_meta("source_slot_routed",true)
			ancestor=ancestor.get_parent()

## The item picture the existing image owner resolves; none -> the slot stays empty.
func _picture(root: Node2D, out: Dictionary, suffix: String, record: Dictionary, title: String) -> bool:
	if record.is_empty():return false
	var located: Dictionary=NamedTree.locate(root,out,suffix)
	if not located.get("ok",false):return false
	var info: Dictionary=SourceImages.describe_item(record,title)
	return NativeIcons.show_item(located.player,located.offset,info,_hud.get_ref())

## --- Actions -----------------------------------------------------------------

func _slot_pressed(index: int, expected: Variant=null) -> Dictionary:
	if _series!=null:return {"ok":true,"ignored_while_running":true}
	if not _smelt.is_empty():
		if _bag.moved>12.0 or index<0 or index>=_candidates.size() or int(_smelt.get("quantity",0))<=0:return {"ok":false,"handled":true}
		if expected!=null and expected!=_candidates[index].get("target_id"):return _restage()
		return _smelt_select(_candidates[index])
	if _bag.moved>12.0:return {"ok":true,"ignored_after_drag":true}
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null:return _fail("source_enchant_window_host_unavailable")
	var listing: Array=_listing(hud)
	if index<0 or index>=listing.size():return {"ok":true,"empty_slot":true}
	var entry: Dictionary=listing[index]
	var reference: String=str(entry.get("target_id",entry.get("reference","")))
	if expected!=null and expected!=reference:return _restage()
	if _tab=="equip":
		if multi:return _toggle_pick(str(entry.get("target_id","")))
		return select_target(str(entry.get("target_id","")))
	var name: String=str(entry.get("name",""))
	if reference==_scroll_row.get("reference",""):return _set_tab("equip")
	# The existing scroll activation: the world reopens this window with that
	# scroll's targets (a 축복 부여 scroll opens its own blessing list).
	Forge.activate_listed_scroll(hud,reference)
	return {"ok":true,"scroll_activated":name,"reference":reference}

func select_target(target_id: String) -> Dictionary:
	if target_id!=_selected:_property_choice=""
	_selected=target_id
	_tab="equip"
	return _restage()

func _set_tab(value: String) -> Dictionary:
	if _series!=null:return {"ok":true,"ignored_while_running":true}
	if not _property.is_empty() and value!="equip":return _fail("source_enchant_element_scroll_fixed")
	if value=="equip" and _scroll.is_empty():return _notice("강화 주문서를 먼저 선택하세요")
	if value!=_tab:_bag.y=null
	_tab=value
	return _restage()

func _notice(text: String) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud!=null and hud.has_method("show_message"):hud.call("show_message",text)
	return {"ok":true,"notice":text}

## 강화 확률: the chances the existing rule supplies for this target.
func _probability() -> Dictionary:
	var entry: Dictionary=_entry()
	if entry.is_empty():return _fail("source_enchant_window_target_unselected")
	if _blessing:
		return _notice("축복 부여 %.1f%% · %s\n%s" % [float(entry.get("success_chance",0)),str(entry.get("success_basis","")),str(entry.get("bonus_text",""))])
	return _notice("성공 %.1f%% · 유지 %.1f%% · 하락 %.1f%% · 소실 %.1f%% · 성공 강화폭 %s" % [float(entry.get("success_chance",0.0)),float(entry.get("no_change_chance",0.0)),float(entry.get("decrease_chance",0.0)),float(entry.get("destroy_chance",0.0)),str(entry.get("gain_text","+1"))])

## --- 다중 강화 ----------------------------------------------------------------

func _multi_spec(hud: Node, spec: Dictionary) -> void:
	# Nd_Enchant_Multi is authored hidden: the 다중 강화 tab shows it.
	spec[P_ALL+"Nd_Enchant_Multi"]={"visible":true}
	spec[P_MULTI+"Nd_Fx_Enchant_Sound"]={"exclude":true}
	var quote: Dictionary=series_quote()
	var priced: bool=not quote.is_empty() and not _picked.is_empty() and _goal>0
	spec[P_MULTI+"Nd_Money"]={"visible":priced}
	if priced:
		spec[P_MULTI+"Nd_Money/Sp_Icon_Bless"]={"visible":false}
		spec[P_MULTI+"Nd_Money/Text_Price"]={"role":"source_text","text":_number(int(quote.get("cost",0)))}
		spec[P_MULTI+"Nd_Money/Text_0"]={"visible":bool(quote.get("unsafe",false))}
	spec[P_MULTI+"Label_Num"]={"role":"source_text","text":"주문서 필요 수량 %s" % _number(scrolls_needed())}
	spec[P_MULTI+"Btn_Reset"]={"activate":Callable(self,"_reset_multi"),"displaystate":not _picked.is_empty()}
	spec[P_MULTI+"Btn_Reset/Normal"]={"visible":not _picked.is_empty()}
	spec[P_MULTI+"Btn_Reset/Disabled"]={"visible":_picked.is_empty()}
	var slot: String=P_MULTI+"Nd_Slot_Multi/Inventory_Slot/"
	spec[slot+"Sp_IconSample"]={"role":"source_asset_slot","visible":false}
	spec[slot+"Sp_Select"]={"visible":false}
	# TWILIGHT 근사: the page's one slot holds the 주문서 ("주문서 필요 수량" is
	# its caption, the items have ListView_Item) with the owned count.
	spec[slot+"Btn"]={"activate":Callable(self,"_set_tab").bind("scroll")}
	var owned: int=_scrolls_held()
	spec[slot+"Text_Amount"]={"role":"source_text","text":str(owned),"visible":owned>0}
	spec[P_MULTI+"ListView_Item"]={"input":Callable(_picks,"input")}
	var rolling: int=_rolling_level()
	for n: int in range(1,11):
		var key: String=P_MULTI+"Nd_Progress/Nd_Btn_%02d/" % n
		spec[key+"Btn_On"]={"visible":n==_goal and n!=rolling,"activate":Callable(self,"_set_goal").bind(n)}
		spec[key+"Btn_Off"]={"visible":n!=_goal and n!=rolling,"activate":Callable(self,"_set_goal").bind(n)}
		spec[key+"Nd_Gauge"]={"visible":n==rolling}

## The world's per-level quote of the picked targets ({} without that owner).
func series_quote() -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var world: Node=hud.get_parent() if is_instance_valid(hud) else null
	if world==null or not world.has_method("enhancement_series_quote") or _picked.is_empty() or _goal<=0:return {}
	var levels: Array=[]
	for entry: Variant in _candidates:
		if entry is Dictionary and str(entry.get("target_id","")) in _picked:levels.append([str(entry.target_id),int(entry.get("level",0)),int(entry.get("count",1)),int(entry.get("cost",0))])
	var key: Array=[_scroll,_picked.duplicate(),_goal,levels]
	if key!=_quote_key:
		_quote_key=key
		_quote=world.call("enhancement_series_quote",_scroll,_picked.duplicate(),_goal)
	return _quote

## A client 다중 강화 text (UITextData_Korean), from the installed tables.
static func multi_text(id: int) -> String:
	var text: String="" if DEF.not_installed() else str(DEF.row("UITextData_Korean",id).get("Description","")).strip_edges()
	return (text if not text.is_empty() else str(MULTI_TEXTS.get(id,""))).replace("\r\n","\n")

## The fewest scrolls the picked targets need for the goal (every roll a
## success): the world's per-level quote, else the entry's scroll count per level.
func scrolls_needed() -> int:
	var quote: Dictionary=series_quote()
	if not quote.is_empty():return int(quote.get("scrolls",0))
	var total: int=0
	for entry: Variant in _candidates:
		if entry is Dictionary and str(entry.get("target_id","")) in _picked:
			total+=maxi(0,_goal-int(entry.get("level",0)))*maxi(1,int(entry.get("count",1)))
	return total

func picked() -> Array[String]:
	return _picked

func goal() -> int:
	return _goal

## 다중 강화 bag tools (Enchant_Inventory Menu_Button / Nd_SelectMode): shown
## on the 장비 list of the 다중 강화 tab only.
func _select_spec(spec: Dictionary) -> void:
	var shown: bool=multi and _tab=="equip" and _smelt.is_empty() and _property.is_empty() and not _blessing
	if multi and _tab=="scroll" and not shown:
		spec[P_INV+"Menu_Button"]={"visible":true}
		spec[P_INV+"Menu_Button/Btn_ToolTip"]={"exclude":true}
		spec[P_INV+"Menu_Button/Nd_SelectAllBtn"]={"exclude":true}
		for pair: Array in [["Nd_Use",false],["Nd_UseAll",true]]:
			var use: String=P_INV+"Menu_Button/Nd_UseBtn/"+str(pair[0])+"/"
			spec[use+"Btn_On"]={"visible":use_all==pair[1],"activate":Callable(self,"_set_use_all").bind(pair[1])}
			spec[use+"Btn_Off"]={"visible":use_all!=pair[1],"activate":Callable(self,"_set_use_all").bind(pair[1])}
			spec[use+"Btn_Disabled"]={"visible":false}
		spec["Enchant_Inventory_Layout/Nd_Inven/Nd_SelectMode"]={"exclude":true}
		return
	if not shown:
		spec[P_INV+"Menu_Button"]={"exclude":true}
		spec["Enchant_Inventory_Layout/Nd_Inven/Nd_SelectMode"]={"exclude":true}
		return
	spec[P_INV+"Menu_Button"]={"visible":true}
	spec[P_INV+"Menu_Button/Btn_ToolTip"]={"exclude":true}
	spec[P_INV+"Menu_Button/Nd_UseBtn"]={"exclude":true}
	var any: bool=not _candidates.is_empty()
	var b: String=P_INV+"Menu_Button/Nd_SelectAllBtn/"
	spec[b+"Btn_Enchant"]={"activate":Callable(self,"_open_select_mode"),"displaystate":any}
	spec[b+"Btn_Enchant/Normal"]={"visible":any}
	spec[b+"Btn_Enchant/Disabled"]={"visible":not any}
	var same: bool=any and not _same_basis().is_empty()
	spec[b+"Btn_Equip"]={"activate":Callable(self,"_pick_same"),"displaystate":same}
	spec[b+"Btn_Equip/Normal"]={"visible":same}
	spec[b+"Btn_Equip/Disabled"]={"visible":not same}
	var m: String="Enchant_Inventory_Layout/Nd_Inven/Nd_SelectMode"
	if not select_mode:
		spec[m]={"exclude":true}
		return
	# 일괄 선택 takes the list's place on the shared Inven_Base (its title lies
	# on the tab row): the list, its tabs and the Adena line are off.
	spec[P_INV.trim_suffix("/")]={"visible":false}
	spec[m]={"visible":true}
	spec[m+"/Nd_List/Btn_All_On"]={"visible":select_levels.is_empty(),"activate":Callable(self,"_toggle_level").bind(-1)}
	spec[m+"/Nd_List/Btn_All_Off"]={"visible":not select_levels.is_empty(),"activate":Callable(self,"_toggle_level").bind(-1)}
	for n: int in range(10):
		var on: bool=select_levels.has(n)
		spec[m+"/Nd_List/Btn_%d_On" % n]={"visible":on,"activate":Callable(self,"_toggle_level").bind(n)}
		spec[m+"/Nd_List/Btn_%d_Off" % n]={"visible":not on,"activate":Callable(self,"_toggle_level").bind(n)}
	spec[m+"/Menu_Button/Btn_OK"]={"activate":Callable(self,"_pick_levels")}

func _set_use_all(value: bool) -> Dictionary:
	if _series!=null:return {"ok":true,"ignored_while_running":true}
	use_all=value
	return _restage()

## The stacks 일괄 사용 takes now ([] in 개별 사용).
func _scroll_pool(hud: Node) -> Array:
	var world: Node=hud.get_parent() if is_instance_valid(hud) else null
	return world.enhancement_scroll_pool(_scroll) if multi and use_all and not _scroll.is_empty() and world!=null and world.has_method("enhancement_scroll_pool") else []

func _scrolls_held() -> int:
	return int(_scroll_row.get("count",0)) if _pool.is_empty() else _pool.reduce(func(sum: int, row: Dictionary) -> int: return sum+int(row.count),0)

func _open_select_mode() -> Dictionary:
	if _series!=null:return {"ok":true,"ignored_while_running":true}
	select_mode=true
	return _restage()

func _toggle_level(n: int) -> Dictionary:
	if _series!=null:return {"ok":true,"ignored_while_running":true}
	if n<0:select_levels.clear()
	elif select_levels.has(n):select_levels.erase(n)
	else:
		select_levels.append(n)
		select_levels.sort()
	return _restage()

## 확 인: picks the listed targets at the chosen levels (전체: every one), in
## list order, up to MULTI_MAX.
func _pick_levels() -> Dictionary:
	if _series!=null:return {"ok":true,"ignored_while_running":true}
	select_mode=false
	var chosen: Array[String]=[]
	for entry: Variant in _candidates:
		if not entry is Dictionary or chosen.size()>=MULTI_MAX:continue
		if not select_levels.is_empty() and not select_levels.has(int(entry.get("level",0))):continue
		chosen.append(str(entry.get("target_id","")))
	_picked=chosen
	if chosen.is_empty():_notice("선택한 강화 단계의 장비가 없습니다")
	return _restage()

## 동일 장비 선택's basis is the last picked item (NC 2023-03-22 patch note),
## outlined red in the list. No pick: the item selected on the single page.
func _is_basis(target_id: String) -> bool:
	return not _picked.is_empty() and _picked[-1]==target_id

## The item name 동일 장비 선택 matches.
func _same_basis() -> String:
	var basis: String=_picked[-1] if not _picked.is_empty() else _selected
	for entry: Variant in _candidates:
		if entry is Dictionary and str(entry.get("target_id",""))==basis and not basis.is_empty():
			return str(entry.get("name","")).get_slice(" · 원본#",0)
	return ""

## 동일 장비 선택: every listed target with the basis item's name (up to MULTI_MAX).
func _pick_same() -> Dictionary:
	if _series!=null:return {"ok":true,"ignored_while_running":true}
	var name: String=_same_basis()
	if name.is_empty():return _notice("기준이 될 장비를 먼저 고르세요")
	var chosen: Array[String]=[]
	for entry: Variant in _candidates:
		if entry is Dictionary and chosen.size()<MULTI_MAX and str(entry.get("name","")).get_slice(" · 원본#",0)==name:
			chosen.append(str(entry.get("target_id","")))
	# The basis stays the last pick.
	var basis: String=_picked[-1] if not _picked.is_empty() else ""
	if basis in chosen:
		chosen.erase(basis)
		chosen.append(basis)
	_picked=chosen
	return _restage()

## 강화 시작 / 강화 중지 while a 다중 강화 runs; the 자동 강화 controls stay off.
func _button_spec(spec: Dictionary) -> void:
	spec[P_ALL+"Nd_Btn_Auto"]={"exclude":true}
	spec[P_ALL+"Nd_Enchant_Btn/Nd_Auto_Enchant"]={"exclude":true}
	spec[P_ALL+"Nd_Enchant_Btn/Nd_Enchant"]={"visible":true}
	if _series==null:return
	var running: String=P_ALL+"Nd_Enchant_Btn/Nd_Enchant/Btn_Enchant"
	spec[running]={"activate":Callable(self,"_stop_series"),"displaystate":true}
	spec[running+"/Normal"]={"visible":true}
	spec[running+"/Normal/Label"]={"role":"source_text","text":multi_text(MULTI_STOP)}
	spec[running+"/Disabled"]={"visible":false}

func _mount_confirm(root: Node2D) -> void:
	var spec: Dictionary={"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true},
		"Bg/Text_Title":{"role":"source_text","text":str(_confirm.get("title",""))},
		"Bg/Text_Info":{"visible":false},
		"Bg/Nd_Text_Set":{"visible":true},
		"Bg/Nd_Text_Set/Text_Info_T":{"role":"source_text","text":str(_confirm.get("top",""))},
		"Bg/Nd_Text_Set/Text_Info_B":{"role":"source_text","text":str(_confirm.get("bottom",""))},
		"Btn_Cancel":{"activate":Callable(self,"_confirm_cancel")},
		"Btn_Yes":{"activate":Callable(self,"_confirm_yes")}}
	var out: Dictionary={}
	var built: Dictionary=_tree.scene_of(MESSAGE,spec,out)
	if not built.get("ok",false):
		_confirm={}
		return
	var blocker:=Control.new()
	blocker.name="EnchantConfirmTouch"
	blocker.mouse_filter=Control.MOUSE_FILTER_STOP
	blocker.position=Vector2(-4000.0,-4000.0)
	blocker.size=Vector2(8000.0,8000.0)
	blocker.z_index=40
	root.add_child(blocker)
	var box: Node2D=built.scene
	box.name="EnchantAutoConfirm"
	box.position=MESSAGE_POSITION
	box.z_index=41
	root.add_child(box)

func confirming() -> bool:
	return not _confirm.is_empty()

func _confirm_cancel() -> Dictionary:
	_confirm={}
	return _restage()

func _confirm_yes() -> Dictionary:
	var yes: Callable=_confirm.get("yes",Callable())
	_confirm={}
	return yes.call() if yes.is_valid() else _restage()

func _set_multi(value: bool) -> Dictionary:
	if _series!=null:return {"ok":true,"ignored_while_running":true}
	if value and _scroll.is_empty():return _notice("강화 주문서를 먼저 선택하세요")
	if value and not _multi_allowed():return _notice(MULTI_BARRED)
	_confirm={}
	select_mode=false
	multi=value
	_tab="equip"
	return _restage()

func _multi_allowed(scroll: String="") -> bool:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var world: Node=hud.get_parent() if is_instance_valid(hud) else null
	return world==null or not world.has_method("enhancement_multi_allowed") or bool(world.call("enhancement_multi_allowed",scroll if not scroll.is_empty() else _scroll))

func _toggle_pick(target_id: String) -> Dictionary:
	if _series!=null:return {"ok":true,"ignored_while_running":true}
	if target_id in _picked:_picked.erase(target_id)
	elif _picked.size()>=MULTI_MAX:return _notice(multi_text(MULTI_LIMIT).replace("{0}",str(MULTI_MAX)))
	else:_picked.append(target_id)
	return _restage()

func _set_goal(n: int) -> Dictionary:
	if _series!=null:return {"ok":true,"ignored_while_running":true}
	_goal=n
	return _restage()

func _reset_multi() -> Dictionary:
	if _series!=null:return {"ok":true,"ignored_while_running":true}
	_picked.clear()
	_goal=0
	return _restage()

func _multi_requested() -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null:return _fail("source_enchant_window_host_unavailable")
	if _picked.is_empty() or _goal<=0:return _notice(multi_text(MULTI_PICK))
	if is_presenting():return {"ok":true,"ignored_while_presenting":true}
	if _series!=null:return {"ok":true,"ignored_while_running":true}
	var targets: Array[String]=_picked.duplicate()
	var world: Node=hud.get_parent()
	if world==null or not world.has_method("attempt_enhancement_series"):return _fail("source_enchant_window_series_unavailable")
	# "목표 수치까지 모두 강화할 만큼의 주문서 수량과 수수료가 필요합니다" (NC 2021-04-28).
	var quote: Dictionary=series_quote()
	var bag: Variant=world.get("inventory")
	if bag is Dictionary and not quote.is_empty():
		_pool=_scroll_pool(hud)
		var owned: int=_scrolls_held() if _scrolls_held()>0 else int(bag.get(_scroll,0))
		if owned<int(quote.get("scrolls",0)):return _notice(multi_text(MULTI_NO_SCROLL)).merged({"refused":"scroll"})
		if int(world.get("gold"))<int(quote.get("cost",0)):return _notice(multi_text(MULTI_NO_ADENA)).merged({"refused":"adena"})
	var before: Array=[]
	for entry: Variant in _candidates:
		if entry is Dictionary and str(entry.get("target_id","")) in targets:before.append((entry as Dictionary).duplicate(true))
	var run: Dictionary={"before":before,"goal":_goal}
	var started: Dictionary={"ok":true,"started":"multi","targets":targets.size(),"goal":_goal}
	# 강화 시작 starts the series at once (no confirmation step).
	if world.has_method("enhancement_series_begin") and hud.is_inside_tree():
		_run=run
		select_mode=false
		_series=world.call("enhancement_series_begin",_scroll,targets,_goal,use_all)
		_restage()
		_schedule_roll()
		return started.merged({"running":true})
	var outcome: Variant=world.call("attempt_enhancement_series",_scroll,targets,_goal)
	_series_ended(run,outcome if outcome is Dictionary else {})
	return started.merged({"series":last_series})

func running() -> bool:
	return _series!=null

## The +N the running series is rolling for (0: none).
func _rolling_level() -> int:
	return int(_series.current().get("level",-1))+1 if _series!=null and not _series.current().is_empty() else 0

func _schedule_roll() -> void:
	_token+=1
	_run["token"]=_token
	(_hud.get_ref() as Node).get_tree().create_timer(ROLL_SECONDS,false).timeout.connect(_roll_series.bind(_token))

## The rolled level's own Nd_Gauge fills until its roll.
func _start_gauge() -> void:
	if _gauge!=null:_gauge.kill()
	var located: Dictionary=NamedTree.locate(_scene,_last_out,P_MULTI+"Nd_Progress/Nd_Btn_%02d/Nd_Gauge/Sp_Gauge" % _rolling_level())
	if not located.get("ok",false):return
	_gauge=_scene.create_tween()
	_gauge.tween_method(func(value: float) -> void: located.player.set_bound_percent(located.offset,value),0.0,100.0,ROLL_SECONDS)

func _roll_series(token: int) -> void:
	if _series==null or token!=int(_run.get("token",-1)):return
	if not is_open():
		_end_series(true)
		return
	_series.step()
	if _series.current().is_empty():
		_end_series()
		return
	var listed: int=_candidates.size()
	_candidates=_series.candidates().filter(func(row: Dictionary) -> bool: return _bag_target.is_empty() or row.get("target_id","")==_bag_target)
	# 일괄 사용 may be on another stack by now.
	_scroll=str(_series.scroll)
	_scroll_row=Forge.selected_scroll(_hud.get_ref(),_scroll,"")
	_pool=_scroll_pool(_hud.get_ref())
	if _candidates.size()!=listed:_restage()
	else:_show_roll(str(_series.steps[-1].target))
	_schedule_roll()

## One roll's changes on the drawn page. The item keeps its place in the list;
## rebuilding the whole scene for every roll dropped frames.
func _show_roll(target_id: String) -> void:
	var level: int=int(_listed(target_id).get("level",0))
	for cell: Array in _level_texts.get(target_id,[]):
		cell[0].set_bound_text(cell[1],"+%d" % level if level>0 else "")
		cell[0].set_bound_visible(cell[1],level>0)
	var hud: Node=_hud.get_ref()
	var quote: Dictionary=series_quote()
	for pair: Array in [[P_MULTI+"Nd_Slot_Multi/Inventory_Slot/Text_Amount",str(_scrolls_held())],
			[P_MULTI+"Label_Num","주문서 필요 수량 %s" % _number(scrolls_needed())],[P_MULTI+"Nd_Money/Text_Price",_number(int(quote.get("cost",0)))],
			[P_COMMON+"Label_Title",_multi_title()],[P_INV+"Nd_Adena/Text_Volume",_number(int(hud.character_state.get("gold",0)))]]:
		var located: Dictionary=NamedTree.locate(_scene,_last_out,str(pair[0]))
		if located.get("ok",false):located.player.set_bound_text(located.offset,str(pair[1]))
	var rolling: int=_rolling_level()
	for n: int in range(1,11):
		var key: String=P_MULTI+"Nd_Progress/Nd_Btn_%02d/" % n
		for state: Array in [["Nd_Gauge",n==rolling],["Btn_On",n==_goal and n!=rolling],["Btn_Off",n!=_goal and n!=rolling]]:
			var button: Dictionary=NamedTree.locate(_scene,_last_out,key+str(state[0]))
			if button.get("ok",false):button.player.set_bound_visible(button.offset,bool(state[1]))
	_start_gauge()

## 강화 중지: the rolls made so far stay, the rest is not rolled.
func _stop_series() -> Dictionary:
	_end_series()
	return {"ok":true,"stopped":true}

func _end_series(closing: bool=false) -> void:
	if _series==null:return
	var series: RefCounted=_series
	var run: Dictionary=_run
	var cancelled: bool=not series.current().is_empty()
	_series=null
	_run={}
	_token+=1
	if _gauge!=null:_gauge.kill()
	var outcome: Dictionary=series.finish(series.CANCELLED if cancelled else "",not closing)
	if closing:last_series=outcome
	else:_series_ended(run,outcome)

func _series_ended(run: Dictionary, outcome: Dictionary) -> void:
	last_series=outcome
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null:return
	var stop: String=str(outcome.get("stop",""))
	_multi_messages(hud,run.before,run.goal,stop)
	if int(outcome.get("rolls",0))<=0:return
	var won: bool=(outcome.get("steps",[]) as Array).any(func(step: Dictionary) -> bool: return str(step.result)=="success") if outcome.has("steps") else stop.is_empty()
	var text: String="다중 강화 완료" if stop.is_empty() else "다중 강화 중단"
	if outcome.has("reached"):text+=" · 목표 달성 %d/%d" % [int(outcome.reached),(run.before as Array).size()]
	# 추론 (the client's 다중 result rule is not in the data): the single roll's
	# own rule. The full screen comes once, only when an item was rolled from
	# its group's screen level; else the banner, each item's line in the log.
	if outcome.has("steps") and not (outcome.steps as Array).any(func(step: Dictionary) -> bool: return bool(step.get("screen",true))):
		_banner_next={"kind":"success" if won else "fail","text":text,"message":""}
		_start_banner()
		return
	present("success" if won else "fail",text,_multi_detail(hud,run.before,outcome))

## The item's level now (-1: gone). Read from the item, not from the list:
## the list is empty once the scroll is used up.
func _level_now(hud: Node, target_id: String) -> int:
	var world: Node=hud.get_parent() if is_instance_valid(hud) else null
	var items: Variant=world.get("item_instances") if world!=null else null
	if items is Dictionary and world.has_method("_parse_enhancement_target"):
		var target: Dictionary=world._parse_enhancement_target(target_id)
		var id: String=str(target.get("id",""))
		if not items.has(id):return -1
		return int(items[id].get("element_level",0)) if world._scroll_kind(_scroll)=="elemental" else world._item_instance_level(id,str(target.get("name","")))
	var row: Dictionary=_listed(target_id)
	return -1 if row.is_empty() else int(row.get("level",0))

## "+2 수호의 반지 외 7개를 강화 하시겠습니까?" (TWILIGHT 근사: the client's 다중
## title is set in code); 48942 while something is still to be chosen.
func _multi_title() -> String:
	if _picked.is_empty() or _goal<=0:return multi_text(MULTI_PICK)
	var entry: Dictionary=_listed(_picked[-1])
	if _picked.size()==1:return _title(entry)
	return "%s%s 외 %d개를 강화 하시겠습니까?" % ["+%d " % int(entry.get("level",0)) if int(entry.get("level",0))>0 else "",str(entry.get("name","")).get_slice(" · 원본#",0),_picked.size()-1]

## The client's 다중 강화 log lines: 48902 for each target now at the goal,
## 49011 when the scroll could not be used any more; Adena running out also
## shows the client's own line for that.
func _multi_messages(hud: Node, before: Array, goal_level: int, stop: String) -> void:
	if not hud.has_method("append_log"):return
	for entry: Dictionary in before:
		var id: String=str(entry.get("target_id",""))
		var level: int=_level_now(hud,id)
		if level>=goal_level and int(entry.get("level",0))<goal_level:
			var word: String="+%d %s" % [level,ITEM_IDENTITY.plain_text(str(entry.get("name","")).get_slice(" · 원본#",0))]
			hud.call("append_log",ITEM_IDENTITY.particles(multi_text(MULTI_ACQUIRED).replace("%param%",word),word))
	if stop=="adena" and hud.has_method("show_message"):hud.call("show_message",multi_text(MULTI_NO_ADENA))
	if stop in ["scroll","adena"]:
		hud.call("append_log",multi_text(MULTI_HALTED))
		if stop=="scroll" and hud.has_method("show_message"):hud.call("show_message",multi_text(MULTI_HALTED))

## Drops picked targets that left the candidate list (sold, destroyed).
func _prune_picked() -> void:
	var ids: Array=_candidates.map(func(e: Variant) -> String: return str((e as Dictionary).get("target_id","")) if e is Dictionary else "")
	_picked=_picked.filter(func(id: String) -> bool: return id in ids)

func _enchant_requested() -> Dictionary:
	if is_presenting():return {"ok":true,"ignored_while_presenting":true}
	if multi:return _multi_requested()
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var entry: Dictionary=_entry()
	if hud==null or entry.is_empty() or _scroll.is_empty():
		if hud!=null and hud.has_method("show_message"):hud.call("show_message","강화할 장비를 고르세요" if entry.is_empty() else "강화 주문서가 없습니다")
		return _fail("source_enchant_window_target_unselected")
	if _blessing:
		return {"ok":Forge.request_blessing(hud,_scroll,entry,Callable(self,"_finish_blessing").bind(_scroll_row.reference,_selected))}
	# 강화 시작 rolls at once: the original window has no confirmation step.
	return {"ok":Forge.request_target(hud,_scroll,entry),"request_owner":"renewal_forge.request_target"}

## After 축복 부여 the window stays open like the client's EnchantScene after
## 강화 (user report: "축복 부여 시 꺼짐"): it lists the scroll's remaining
## unblessed targets again (the blessed one leaves the list). It closes only
## when the scroll is used up or no target is left.
func _finish_blessing(reference: String, target: String) -> void:
	if not (is_open() and _blessing and _scroll_row.get("reference")==reference and _selected==target):return
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var service: Variant=hud.get_parent().get("consumable_service") if is_instance_valid(hud) and is_instance_valid(hud.get_parent()) else null
	var listed: Dictionary={}
	if service is Object and (service as Object).has_method("bless_scroll_targets"):
		var uid: String=reference.get_slice("@@@",1) if reference.contains("@@@") else ""
		listed=service.bless_scroll_targets(_scroll,uid)
		if listed.has("error") and not uid.is_empty():listed=service.bless_scroll_targets(_scroll)
	var views: Variant=listed.get("views",[])
	if views is Array and not (views as Array).is_empty():update(_scroll,views,true)
	else:_close_requested()

## --- Result presentation ---------------------------------------------------

func presents() -> bool:
	return _presents or _screen!=null

## The 강화 결과 screen (null: this UI pack lacks Enchant_Result).
func result_screen() -> RefCounted:
	return _screen

func is_presenting() -> bool:
	return not _presentation.is_empty() and is_open()

## The committed result `result` (success / maintain / decrease / destroy)
## of a roll from +from_level to +to_level, shown by the window's own
## presentation. False (nothing shown) when the window is closed or the pack
## lacks the presentation members.
## The owner's committed reward for the next present_result ({} for none).
func set_result_reward(reward: Dictionary) -> void:
	_result_reward = reward.duplicate() if int(reward.get("amount", 0)) > 0 else {}

func present_result(result: String, from_level: int, to_level: int) -> bool:
	var entry: Dictionary=_entry().duplicate(true)
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var reward: Dictionary=_result_reward
	_result_reward={}
	var detail: Dictionary={"outcome":result,"from":from_level,"to":to_level,"title":str(entry.get("name","")).get_slice(" · 원본#",0),
		"record":_record_of(hud,entry),
		"rows":Callable(self,"_single_rows").bind(str(entry.get("target_id","")),entry,result,from_level,to_level,reward)}
	return present("success" if result=="success" else "fail",result_text(result,from_level,to_level),detail)

## Result stat lines of one roll: 강화 단계, then every stat before -> after
## (the refreshed owner row of the same physical item; none once destroyed).
func _single_rows(target_id: String, before: Dictionary, result: String, from_level: int, to_level: int, reward: Dictionary={}) -> Array:
	var rows: Array=[{"label":"강화 단계","now":"+%d" % from_level,"next":"소실" if result=="destroy" else "+%d" % to_level}]
	if int(reward.get("amount",0))>0:
		rows.append({"label":str(reward.get("label","축복의 가루")),"now":"","next":"+%s개" % preload("res://scripts/ui/korean_amount.gd").full(int(reward.amount))})
	if result=="destroy":return rows
	var listing: Array=_pending_result_refresh.get("candidates",_candidates)
	var after: Dictionary={}
	for entry: Variant in listing:
		if entry is Dictionary and str(entry.get("target_id",""))==target_id:after=entry
	var now: Dictionary=before.get("stats_now",{}) if before.get("stats_now") is Dictionary else {}
	var next: Dictionary=after.get("stats_now",now) if after.get("stats_now") is Dictionary else now
	var keys: Array=now.keys()
	for key: Variant in next.keys():
		if not keys.has(key):keys.append(key)
	for key: Variant in keys:
		var a: float=float(now.get(key,0.0))
		var b: float=float(next.get(key,0.0))
		if is_zero_approx(a) and is_zero_approx(b):continue
		var label: String=ENCHANT.stat_label(str(key))
		var sign: float=1.0
		if str(key)=="defense":
			label="AC"
			sign=-1.0
		rows.append({"label":label,"now":_value(a*sign),"next":"%s(%s)" % [_value(b*sign),_delta((b-a)*sign)] if not is_equal_approx(a,b) else _value(b*sign)})
	return rows

## 다중 강화: one line per target, +start -> +result with what became of it
## (달성 / 소실 / 유지 / 하락 / 강화 불가 / 잠김 / 없음 / 중지 / 미진행; TWILIGHT 근사: the client's result rows
## come from the server). The screen's picture is the first item that rose,
## else the first one.
func _multi_detail(hud: Node, before: Array, outcome: Dictionary) -> Dictionary:
	var rows: Array=[]
	var results: Dictionary=outcome.get("results",{})
	var shown: Dictionary={}
	for entry: Dictionary in before:
		var id: String=str(entry.get("target_id",""))
		var from: int=int(entry.get("level",0))
		var level: int=_level_now(hud,id)
		var result: String=str(results.get(id,""))
		var note: String=str({"goal":" 달성","maintain":" 유지","decrease":" 하락","blocked":" 강화 불가","refused":" 강화 불가","locked":" 잠김"}.get(result,""))
		if result.is_empty() and outcome.has("results"):note=" 미진행" if level==from else " 중지"
		rows.append({"label":str(entry.get("name","")).get_slice(" · 원본#",0),"now":"+%d" % from,"next":("소실" if result=="destroy" or not outcome.has("results") else "없음") if level<0 else "+%d%s" % [level,note]})
		if shown.is_empty() or (level>from and int(shown.to)<=int(shown.from)):shown={"entry":entry,"from":from,"to":level}
	var first: Dictionary=shown.get("entry",{})
	var to_level: int=int(shown.get("to",0))
	var from_level: int=int(shown.get("from",0))
	return {"outcome":"destroy" if to_level<0 else ("success" if to_level>from_level else "maintain"),"from":from_level,"to":maxi(0,to_level),
		"title":str(first.get("name","")).get_slice(" · 원본#",0),"record":_record_of(hud,first),"rows":rows,"multi":true}

## The item picture record the existing image owner resolves ({} without one).
static func _record_of(hud: Node, entry: Dictionary) -> Dictionary:
	if entry.is_empty() or not is_instance_valid(hud) or hud.get("lineage_inventory_ui")==null:return {}
	return Forge.image_record_of(hud,entry)

## TWILIGHT 근사: the banner's Text_Item text (the client's string is not in
## the 523 tables). Item names are not repeated here (Label_Title has it).
static func result_text(result: String, from_level: int, to_level: int) -> String:
	match result:
		"success":return "+%d 강화 성공" % to_level
		"decrease":return "강화 실패 +%d → +%d" % [from_level,to_level]
		"destroy":return "강화 실패 · 장비 소실"
	return "강화 실패 · +%d 유지" % from_level

## A guaranteed 안전 구간 success has no 강화 결과 screen (world rule
## PATCH523_ENHANCE.safe_success) but the client still plays its
## Fx_Enchant_Start streak on the roll. False when it cannot play.
func play_beam() -> bool:
	_last_presentation_problem=""
	if not _presents or not is_open() or is_presenting():return false
	_token+=1
	_presentation={"kind":"success","text":"","token":_token,"beam_only":true}
	if _start_beam({}):return true
	_presentation={}
	return false

## A roll below the result-screen level: the streak (touches wait for it),
## then Enchant_All's own banner clip Success / Fail, which fades by itself.
## The banner takes no touch, so the next 강화 시작 may follow at once.
func present_banner(result: String, from_level: int, to_level: int, message: String, banner: String="") -> bool:
	if not _presents or not is_open() or is_presenting():return false
	_end_banner()
	_banner_next={"kind":"success" if result=="success" else "fail","text":banner if not banner.is_empty() else result_text(result,from_level,to_level),"message":message}
	_deselect=result=="destroy"
	# Without the streak (축소 연출) the refreshed list that follows starts it,
	# or the next idle frame when no list follows.
	if not play_beam():_start_banner.call_deferred()
	return true

func _start_banner() -> void:
	if _banner_next.is_empty() or not is_open() or is_presenting():return
	var next: Dictionary=_banner_next
	_banner_next={}
	if not str(next.message).is_empty():_notice(str(next.message))
	_end_banner()
	var success: bool=next.kind=="success"
	var located: Dictionary=NamedTree.locate(_scene,_last_out,P_POPUP)
	var label: Dictionary=NamedTree.locate(_scene,_last_out,P_POPUP+"/Set/"+("EnChant_Success" if success else "EnChant_Fail")+"/Text_Item")
	if not located.get("ok",false) or not label.get("ok",false):return
	var projected: Dictionary=located.player.project_player([located.offset])
	var clip: String="Success" if success else "Fail"
	if not projected.get("ok",false) or not label.player.set_bound_text(label.offset,str(next.text)).get("ok",false) or not projected.player.play(clip,false).get("ok",false):return
	located.player.set_bound_visible(located.offset,true)
	# The banner lies on the tab row.
	var tab: Dictionary=NamedTree.locate(_scene,_last_out,P_TAB)
	if tab.get("ok",false):tab.player.set_bound_visible(tab.offset,false)
	var hud: Node=_hud.get_ref()
	var settings: Variant=hud.get_parent().get("presentation_settings")
	if settings is Dictionary and (settings.get("reduced_motion",false) or float(settings.get("impact_intensity",1.0))<=0.0):
		projected.player.seek_frame(40.0 if success else 145.0)
		projected.player.stop()
	_token+=1
	_banner={"scene":_scene,"token":_token,"text":next.text,"clip":clip}
	hud.get_tree().create_timer(BANNER_SECONDS,true).timeout.connect(_end_banner.bind(_token))

func banner_text() -> String:
	return str(_banner.get("text","")) if _banner.get("scene")==_scene and is_open() else ""

func _end_banner(token: int=-1) -> void:
	if _banner.is_empty() or (token>=0 and token!=int(_banner.token)):return
	var scene: Variant=_banner.scene
	_banner={}
	if not is_open() or scene!=_scene:return
	for pair: Array in [[P_POPUP,false],[P_TAB,true]]:
		var located: Dictionary=NamedTree.locate(_scene,_last_out,str(pair[0]))
		if located.get("ok",false):located.player.set_bound_visible(located.offset,bool(pair[1]))

func presentation_problem() -> String:
	return _last_presentation_problem

func present(kind: String, text: String, detail: Dictionary={}) -> bool:
	_last_presentation_problem = ""
	if (not _presents and _screen==null) or not is_open():
		_last_presentation_problem = "source_enchant_result_members_unavailable"
		return false
	if is_presenting(): return false
	_token+=1
	_presentation={"kind":"success" if kind=="success" else "fail","text":text,"token":_token}
	# The client plays Enchant_All's Fx_Enchant_Start (the light streak
	# Fx_Seet_Enchant from the 주문서 slot to the 대상 slot, slot glows,
	# lens flare) every roll before its 강화 결과 screen, single and 다중.
	# Regression 2026-11-27: the result screen opened at once and this
	# beam no longer played.
	# The 다중 강화 page has no 대상 slot for it to run to; Nd_Gauge is its progress.
	if _screen!=null and not detail.get("multi",false) and _start_beam(detail):return true
	if _screen!=null and _present_screen(detail):return true
	if not _presents:
		_presentation={}
		return false
	if not _play_presentation():
		# A configured manifest alone does not prove the projections or
		# clips mounted. Do not consume the committed result or block input.
		end_presentation(_token)
		return false
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var settings: Variant = hud.get_parent().get("presentation_settings") if hud != null and hud.get_parent() != null else null
	if settings is Dictionary and (settings.get("reduced_motion",false) or float(settings.get("impact_intensity",1.0)) <= 0.0):
		var glow: Dictionary = NamedTree.locate(_scene, _last_out, P_FX)
		if glow.get("ok",false): glow.player.set_bound_visible(glow.offset,false)
		_presentation.players[0].stop()
		_hold_presentation(_token)
	elif hud!=null and hud.is_inside_tree():
		hud.get_tree().create_timer(PRESENT_SECONDS,true).timeout.connect(_hold_presentation.bind(_token))
	return true

## Both original message clips fade their text to zero at the end. Keep
## the outcome on its fully opaque authored key until the player dismisses
## it, including when a slow frame spans the entire entrance animation.
func _hold_presentation(token: int) -> void:
	if _presentation.is_empty() or token != _token or not is_open(): return
	var players: Array = _presentation.get("players", [])
	if players.size() < 2 or not is_instance_valid(players[1]): return
	var banner: Node = players[1]
	banner.seek_frame(40.0 if _presentation.kind == "success" else 145.0)
	banner.stop()
	_presentation["held"] = true

## Fx_Enchant_Start over the window, then the 강화 결과 screen. False (the
## screen opens at once) without the projected clip or under reduced motion.
## Touches meanwhile reach neither the window nor end the roll's result: the
## client gives the streak no skip.
func _start_beam(detail: Dictionary) -> bool:
	if not _presents:return false
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null or not hud.is_inside_tree():return false
	var settings: Variant=hud.get_parent().get("presentation_settings") if hud.get_parent()!=null else null
	if settings is Dictionary and (settings.get("reduced_motion",false) or float(settings.get("impact_intensity",1.0))<=0.0):return false
	var located: Dictionary=NamedTree.locate(_scene,_last_out,P_FX)
	if not located.get("ok",false):
		_last_presentation_problem="source_enchant_beam_projection_missing"
		return false
	var projected: Dictionary=located.player.project_player([located.offset])
	if not projected.get("ok",false) or not projected.player.play(BEAM_CLIP,false).get("ok",false):
		_last_presentation_problem="source_enchant_beam_clip_missing"
		return false
	if not located.player.set_bound_visible(located.offset,true).get("ok",false):
		projected.player.stop()
		_last_presentation_problem="source_enchant_beam_visibility_failed"
		return false
	var token: int=int(_presentation.token)
	_beam_detail=detail
	_presentation["beam"]=true
	_presentation["players"]=[projected.player]
	_presentation["played"]=[BEAM_CLIP]
	var player: Node=projected.player
	if player.has_signal("clip_finished"):
		player.connect("clip_finished",func(_clip: String) -> void: _finish_beam(token),CONNECT_ONE_SHOT)
	# The clip clock stops while the window is hidden; never strand the roll.
	hud.get_tree().create_timer(PRESENT_SECONDS+0.5,true).timeout.connect(_finish_beam.bind(token))
	_block()
	return true

## The streak ended: hide it and open the 강화 결과 screen on the committed
## outcome (the in-window banner if the screen cannot open).
func _finish_beam(token: int) -> void:
	if _presentation.is_empty() or token!=int(_presentation.get("token",-1)) or not _presentation.get("beam",false):return
	_presentation.erase("beam")
	var detail: Dictionary=_beam_detail
	_beam_detail={}
	for player: Variant in _presentation.get("players",[]):
		if is_instance_valid(player):player.stop()
	if is_open():
		var located: Dictionary=NamedTree.locate(_scene,_last_out,P_FX)
		if located.get("ok",false):located.player.set_bound_visible(located.offset,false)
	if not is_open() or _presentation.get("beam_only",false):
		end_presentation(token)
		return
	if _screen!=null and _present_screen(detail):return
	if _presents and _play_presentation():return
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var text: String=str(_presentation.get("text",""))
	end_presentation(token)
	if hud!=null and hud.has_method("show_message") and not text.is_empty():hud.call("show_message",text)

## The 강화 결과 screen over this window: "결과 확인 / 화면을 터치하세요."
## first; the screen's own touches reveal and close it (no timer).
func _present_screen(detail: Dictionary) -> bool:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if not parent is Node or hud==null:return false
	var data: Dictionary=detail.duplicate()
	data["kind"]=_presentation.kind
	data["text"]=_presentation.text
	if not data.has("outcome"):data["outcome"]="success" if _presentation.kind=="success" else "maintain"
	var settings: Variant=hud.get_parent().get("presentation_settings") if hud.get_parent()!=null else null
	var opened: Dictionary=_screen.open(parent,data,settings if settings is Dictionary else {})
	if not opened.get("ok",false):
		_last_presentation_problem="source_enchant_result_screen_failed:"+str(opened.get("code",opened.get("error","")))
		return false
	_presentation["screen"]=true
	_presentation["players"]=[]
	_presentation["played"]=[ResultScreen.ROOT]
	_block()
	return true

func _screen_finished() -> void:
	if _presentation.get("screen",false):end_presentation(int(_presentation.get("token",-1)))

## Ends the presentation `token` (the latest when -1): restore the window.
func end_presentation(token: int=-1) -> void:
	if _presentation.is_empty() or (token>=0 and token!=int(_presentation.get("token",-1))):return
	if _presentation.get("screen",false) and _screen!=null and _screen.is_open():_screen.close()
	for player: Variant in _presentation.get("players",[]):
		if is_instance_valid(player):player.stop()
	_presentation={}
	_beam_detail={}
	if is_instance_valid(_blocker):_blocker.queue_free()
	_blocker=null
	if not is_open():
		_pending_result_refresh={}
		return
	for pair: Array in [[P_FX,false],[P_POPUP,false],[P_TAB,true]]:
		var located: Dictionary=NamedTree.locate(_scene,_last_out,str(pair[0]))
		if located.get("ok",false):located.player.set_bound_visible(located.offset,bool(pair[1]))
	var pending: Dictionary = _pending_result_refresh
	_pending_result_refresh={}
	if not pending.is_empty():update(pending.scroll,pending.candidates,bool(pending.get("blessing",false)))
	else:_start_banner()

func _play_presentation() -> bool:
	var played: Array[String]=[]
	var players: Array=[]
	_presentation["players"]=players
	for pair: Array in [[P_FX,"Fx_Enchant_Start"],[P_POPUP,"Success" if _presentation.kind=="success" else "Fail"]]:
		var located: Dictionary=NamedTree.locate(_scene,_last_out,str(pair[0]))
		if not located.get("ok",false):
			_last_presentation_problem="source_enchant_result_projection_missing:"+str(pair[1])
			return false
		var projected: Dictionary=located.player.project_player([located.offset])
		if not projected.get("ok",false):
			_last_presentation_problem="source_enchant_result_player_missing:"+str(pair[1])
			return false
		var player: Variant=projected.player
		if not player.play(str(pair[1]),false).get("ok",false):
			_last_presentation_problem="source_enchant_result_clip_missing:"+str(pair[1])
			return false
		players.append(player)
		played.append(str(pair[1]))
		if not located.player.set_bound_visible(located.offset,true).get("ok",false):
			_last_presentation_problem="source_enchant_result_visibility_failed:"+str(pair[1])
			return false
	# The failure branch keeps explicit maintain/decrease/destroy text even
	# though they all use the one original Fail banner clip.
	var label_path := P_POPUP+"/Set/"+("EnChant_Success" if _presentation.kind=="success" else "EnChant_Fail")+"/Text_Item"
	var label: Dictionary=NamedTree.locate(_scene,_last_out,label_path)
	if not label.get("ok",false) or not label.player.set_bound_text(label.offset,str(_presentation.text)).get("ok",false):
		_last_presentation_problem="source_enchant_result_text_binding_missing"
		return false
	_presentation["played"]=played
	var tab: Dictionary=NamedTree.locate(_scene,_last_out,P_TAB)
	if tab.get("ok",false):tab.player.set_bound_visible(tab.offset,false)
	_block()
	return true

## A tap anywhere during the presentation ends it (and cannot reach the
## window's buttons underneath, so it never starts another roll).
func _block() -> void:
	if is_instance_valid(_blocker) and _blocker.get_parent()==_scene:return
	var blocker:=Control.new()
	blocker.name="EnchantResultTouch"
	blocker.mouse_filter=Control.MOUSE_FILTER_STOP
	blocker.position=Vector2(-4000.0,-4000.0)
	blocker.size=Vector2(8000.0,8000.0)
	var token: int=int(_presentation.get("token",-1))
	blocker.gui_input.connect(func(event: InputEvent) -> void:
		# Mouse clicks arrive as emulated touches too (emulate_touch_from_mouse).
		if event is InputEventScreenTouch or event is InputEventMouseButton:blocker.accept_event()
		# Under the 강화 결과 screen the screen owns the touches, and the
		# Fx_Enchant_Start streak has no skip; this only keeps them off the
		# window's buttons. Read the live state: the streak hands over to
		# the screen without a new blocker.
		var owned: bool=_presentation.get("screen",false) or _presentation.get("beam",false)
		if event is InputEventScreenTouch and event.pressed and not owned:
			end_presentation(token))
	_scene.add_child(blocker)
	_blocker=blocker

func _close_requested() -> Dictionary:
	close()
	closed.emit()
	return {"ok":true,"closed":true}

static func _number(value: int) -> String:
	var digits: String=str(absi(value))
	var grouped: String=""
	while digits.length()>3:
		grouped=","+digits.right(3)+grouped
		digits=digits.left(digits.length()-3)
	return ("-" if value<0 else "")+digits+grouped

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}
