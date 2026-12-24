extends "res://scripts/ui/original_ui/source_main_change_page.gd"
## The original 523 card fusion window: Change_WinTotal with its
## Change_DetailView_Mix page (일반 합성). The right list shows eligible
## duplicates with their own pictures, the grade sidebar picks the material
## grade, and the center shows the copies the player registered, the
## 실패 횟수/합성 시도 보상 gauges (희귀/영웅 pity) and the original
## 카드 자동 등록 / 합 성 buttons. 합 성 goes through the existing
## confirmation (renewal_hud._confirm_card_fusion_request ->
## card_fusion_requested -> TwilightCardDrawFusion.fuse); rules, rolls and
## saves stay there. Change_Fusion_All is the client's result reveal page
## (PageView of Change_Fusion_CardSet): the existing card reveal keeps
## showing results. Not connected (no TWILIGHT rule): 확정 합성, the
## fourth mileage gauge (no verified point lane).
## 합성 확률 opens the original Common_Compose popup over this window with the
## chance and the cards card_fusion523.fuse draws from. The ? beside 합성
## 시도 보상 opens its other half with the reward's real cards and shares
## (source_fusion_points523.reward); which button shows that half is 미확인.
## The page's own content sits under its Nd_Card_Change node.
const P="Change_DetailView_Mix/Nd_Card_Change/"
const MATERIAL_GRADES: Array[String]=["일반","고급","희귀","영웅","전설","신화"]
const Probability=preload("res://scripts/ui/original_ui/source_main_compose_probability_window.gd")
const Points=preload("res://scripts/cards/source_fusion_points523.gd")
const Locks=preload("res://scripts/cards/card_lock523.gd")
## [original table, ID, the same sentence when the tables are absent].
const TEXT_NO_FUSION: Array=["UITextData_Korean",49708,"해당 등급은 합성할 수 없습니다."]
const TEXT_AUTO_EMPTY: Array=["UITextData_Korean",21243,"자동 등록할 카드가 없습니다."]
const TEXT_SHORT: Array=["UIErrorTextData_Korean",30078,"합성에 필요한 재료가 부족합니다."]
## UIStaticTextData_Korean CHANGE_DETAILVIEW_MIX\ND_CARD_CHANGE\ND_CARDMIX\
## ND_CARD\LABEL_MESSAGE (a constant: TextDesc has no index to read by).
const REGISTER_TEXT: String="카드 등록 시 합성을 할 수 있습니다."
## The same page's ND_CARDMIX\LABEL_TIP "왼쪽 카드를 선택해 주세요." with the side
## its card list has in this window.
const TIP_TEXT: String="오른쪽 카드를 선택해 주세요."
var grade: String="고급"
var filter_grade: String="전체"
var _owned_records: Array[Dictionary]=[]
var _materials: Array[Dictionary]=[]
var _registered: Array[String]=[]
var _covered_by_reveal: bool=false
var _amount_reads: Dictionary={}
## The 합성 확률 popup, made on its first use.
var _probability_popup: RefCounted

func required_members() -> Array[String]:
	var members: Array[String]=[WIN_TOTAL,"UI/Change/Change_DetailView_Mix.csb",GRADE_ROW,CARD_SET]
	for member: String in GRADE_MEMBERS.values():members.append(member)
	return members

func _page() -> String:
	return "Change_DetailView_Mix"

func _tab() -> String:
	return "mix"

func open(parent: Node, category_name: String) -> Dictionary:
	if not Cards.CATEGORIES.has(category_name):return _fail("source_card_fusion_category_unsupported")
	if category_name!=category:filter_grade="전체"
	_registered.clear()
	_moved=0.0
	category=category_name
	return open_window(parent)

func set_reveal_covered(value: bool) -> void:
	if _covered_by_reveal==value or not is_open():return
	_covered_by_reveal=value
	close_probability()
	_scene.visible=not value
	if value:
		_registered.clear()
	else:
		refresh()

func refresh() -> Dictionary:
	if _covered_by_reveal:
		return {"ok":true,"handled":true,"refresh_pending":true}
	close_probability()
	return super.refresh()

func close() -> void:
	_covered_by_reveal=false
	close_probability()
	super.close()

func _catalog() -> Array:
	var owner: Object=hud()
	return owner.get("catalog_data").get(category,[]) if owner!=null else []

## The copies a fusion may spend: a copy held for a quest is not one.
func _spare(id: String, member_category: String="") -> int:
	var count: int=super._spare(id,member_category)
	if count<1 or hud()==null:return count
	var state: Dictionary=hud().get("card_collection_state")
	if (state.get("source_card_receipts",[]) as Array).is_empty():return count
	return maxi(0,count-Cards.quest_reserved_spare(state,member_category if not member_category.is_empty() else category,id))

## A locked card is no material (UITextData 439).
func _locked(identity: String) -> bool:
	return Locks.locked(world(),category,identity)

## Duplicates of `current` grade the existing fusion may consume.
func _available(current: String) -> int:
	var total: int=0
	var seen: Dictionary={}
	for raw: Variant in _catalog():
		if not raw is Dictionary:continue
		var identity: String=Cards.card_id(raw)
		if identity.is_empty() or seen.has(identity):continue
		seen[identity]=true
		if str(raw.get("grade",""))==current and _owned(identity) and not _locked(identity):
			total+=_spare(identity)
	return total

func _collect() -> void:
	_owned_records.clear()
	_materials.clear()
	var seen: Dictionary={}
	var eligible: Dictionary={}
	for raw: Variant in _catalog():
		if not raw is Dictionary:continue
		var identity: String=Cards.card_id(raw)
		if identity.is_empty() or seen.has(identity):continue
		seen[identity]=true
		var current: String=str(raw.get("grade",""))
		if not Cards.FUSION_MATERIALS.has(current) or not _owned(identity) or _spare(identity)<=0 or _locked(identity):continue
		if current==grade:eligible[identity]=raw
		if filter_grade=="전체" or current==filter_grade:_owned_records.append(raw)
	var kept: Array[String]=[]
	var counts: Dictionary={}
	for identity: String in _registered:
		if not eligible.has(identity) or int(counts.get(identity,0))>=_spare(identity):continue
		counts[identity]=int(counts.get(identity,0))+1
		kept.append(identity)
		_materials.append({"record":eligible[identity],"id":identity})
	_registered=kept
	# Eligible duplicates of the filter, highest grade first (stable: ties keep
	# the catalog order); the list builds only the rows in view.
	var keyed: Array=[]
	for index: int in range(_owned_records.size()):keyed.append([-Cards.GRADES.find(str(_owned_records[index].get("grade",""))),index])
	keyed.sort()
	var ordered: Array[Dictionary]=[]
	for entry: Array in keyed:ordered.append(_owned_records[int(entry[1])])
	_owned_records=ordered

func _point_progress(current:String)->Dictionary:
	var owner:Object=hud()
	return owner.call("source_fusion_progress",category,current) if owner!=null and owner.has_method("source_fusion_progress") else {}

func _enough_materials(value: String) -> bool:
	var required: int=int(Cards.FUSION_MATERIALS.get(value,0))
	return required>0 and _available(value)>=required

func _can_fuse() -> bool:
	return _registered.size() >= int(Cards.FUSION_MATERIALS.get(grade,1)) and _enough_materials(grade)

func _spec() -> Dictionary:
	_collect()
	var spec: Dictionary=_frame_spec()
	var required: int=int(Cards.FUSION_MATERIALS.get(grade,0))
	var target: String=str(Cards.FUSION_NEXT.get(grade,""))
	var pity: Dictionary=hud().get("card_collection_state").get("pity",{}).get(category,{})
	spec[P+"Nd_SelectEffect"]={"exclude":true}
	# 실패 이력 조회 showed the TJ coupon failure records; removed with the
	# coupon system (2026-12-08), so the history button is not shown.
	spec[P+"Nd_Fail_History"]={"visible":false}
	# The third original lane has 20 points as well. The unsupported fourth
	# gauge stays absent; the source-less game keeps its existing two gauges.
	var mileage: String=P+"Nd_Mileage/"
	spec[mileage+"Btn_HelpBox"]={"activate":Callable(self,"_help")}
	for index: int in range(4):
		var gauge: String=mileage+"Nd_Gauge_0%d" % (index+1)
		var tier:String=Cards.ORIGINAL_POINT_GRADES[index] if index<Cards.ORIGINAL_POINT_GRADES.size() else ""
		if tier.is_empty() or (tier not in Cards.ORIGINAL_POINT_GRADES and not _point_progress(tier).get("known",false)):
			spec[gauge]={"visible":false}
			continue
		var count:int=int(pity.get(tier,0))
		spec[gauge+"/Gauge_Bar"]={"role":"source_percent","percent":100.0*float(count)/float(Cards.PITY_LIMIT)}
		spec[gauge+"/Label_Num"]={"role":"source_text","text":"%02d" % count}
		spec[gauge+"/Label_Num_1"]={"role":"source_text","text":"%02d" % Cards.PITY_LIMIT}
	var mix: String=P+"Nd_CardMix/"
	spec[mix+"Label_Tip"]={"visible":_materials.is_empty() and required>0,"role":"source_text","text":TIP_TEXT}
	spec[mix+"Label_Tip02"]={"role":"source_text","text":"%s ~ %s 1장 획득 가능!" % [grade,target] if required>0 else Probability.original_text(TEXT_NO_FUSION)}
	spec[mix+"Btn_Probability"]={"activate":Callable(self,"_probability")}
	var points:Dictionary=_point_progress(grade)
	var pity_grade:bool=Cards.ORIGINAL_POINT_GRADES.has(grade) or points.get("known",false)
	var pending:bool=bool(points.get("pending",false))
	spec[mix+"Nd_Mileage_Reward"]={"visible":pity_grade}
	spec[mix+"Nd_Mileage_Reward/Btn_Reward"]={"visible":pending,"displaystate":pending,"activate":Callable(self,"_claim_reward")}
	var fails: int=int(pity.get(grade,0))
	spec[mix+"Nd_Mileage_Reward/Gauge_Bar"]={"role":"source_percent","percent":100.0*float(fails)/float(Cards.PITY_LIMIT)}
	spec[mix+"Nd_Mileage_Reward/Label_Num"]={"role":"source_text","text":"%02d" % fails}
	spec[mix+"Nd_Mileage_Reward/Label_Num_1"]={"role":"source_text","text":"%02d" % Cards.PITY_LIMIT}
	spec[mix+"Nd_Fixed"]={"visible":false}
	var can_fuse: bool=_can_fuse()
	spec[mix+"Btn_Auto"]={"activate":Callable(self,"_auto_register")}
	spec[mix+"Btn_Merge"]={"activate":Callable(self,"_merge"),"displaystate":can_fuse}
	var need: int=maxi(0,required-_registered.size())
	spec[mix+"Node_Condition"]={"visible":need>0 and required>0}
	spec[mix+"Node_Condition/Label_Dummy"]={"role":"source_text","text":"%s 카드 %d장 추가" % [grade,need]}
	spec[mix+"Nd_TabMenu/Btn_Normal_On"]={"visible":true}
	spec[mix+"Nd_TabMenu/Btn_Normal_Off"]={"visible":false}
	spec[mix+"Nd_TabMenu/Btn_Fixed_On"]={"visible":false}
	spec[mix+"Nd_TabMenu/Btn_Fixed_Off"]={"activate":Callable(self,"_fixed")}
	spec[mix+"Nd_Card/Label_Message"]={"visible":_materials.is_empty()}
	spec[P+"Nd_CardList/Nd_Notice"]={"visible":_owned_records.is_empty()}
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	_amount_reads={}
	var stage: Node2D=_pane(root,out,P+"Nd_CardMix")
	var roster: Node2D=_pane(root,out,P+"Nd_CardList")
	var list: Node2D=_pane(root,out,P+"Nd_CardList/ListView")
	if stage!=null and roster!=null and list!=null:
		# The list is offset inside its parent in these scenes. Move its local
		# center, including the touch targets, to the other panel's center.
		var shift: float=stage.position.x-roster.position.x-list.position.x
		stage.position.x-=shift
		roster.position.x+=shift
	var sidebar: Array=[]
	var total: int=0
	for current: String in MATERIAL_GRADES:total+=_available(current)
	for current: String in SIDEBAR:
		var text: String="( %d )" % total if current=="전체" else ("( %d / %d )" % [_available(current),int(Cards.FUSION_MATERIALS[current])] if Cards.FUSION_MATERIALS.has(current) else "( %d )" % _available(current))
		sidebar.append(_grade_row(current,text,current==filter_grade,Callable(self,"_select_filter").bind(current)))
	var grades: Dictionary=_optional(_fill_list(root,out,P+"Nd_Tab/ListView_Class",sidebar))
	if not grades.get("ok",false):return grades
	var selected_ids: Dictionary={}
	for entry: Dictionary in _materials:selected_ids[entry.id]=true
	var cards: Array=[]
	for record: Dictionary in _owned_records:
		var identity: String=Cards.card_id(record)
		var selectable: bool=Cards.FUSION_MATERIALS.has(record.get("grade")) and _owned(identity) and _spare(identity)>_registered.count(identity)
		var card: Dictionary=_card_row(record,selected_ids.has(identity),Callable(self,"_card_pressed").bind(str(record.get("grade","")),identity))
		if card.is_empty():continue
		card.spec["Panel_Root/CB_Check"].displaystate=selectable
		card.spec["Panel_Root/CB_Check"].touch_enabled=selectable
		card["amount"]=_spare(identity)-_registered.count(identity)
		cards.append(card)
	var owned_path: String=P+"Nd_CardList/ListView"
	var owned: Dictionary=_material_grid(root,out,owned_path,cards)
	if not owned.get("ok",false):return owned
	var pictures: int=int(owned.get("pictures",0))
	var registered: Array=[]
	for entry: Dictionary in _materials:
		var card: Dictionary=_card_row(entry.record,false,Callable(self,"_registered_pressed").bind(str(entry.id)))
		if not card.is_empty():registered.append(card)
	var material_path: String=P+"Nd_CardMix/Nd_Card/ListView"
	var materials: Dictionary=_material_grid(root,out,material_path,registered)
	if not materials.get("ok",false):return materials
	pictures+=int(materials.get("pictures",0))
	return {"ok":true,"category":category,"grade":grade,"filter":filter_grade,"cards":cards.size(),"built_cards":int(owned.get("built",0)),"registered":registered.size(),"pictures":pictures,"can_fuse":_can_fuse(),"available":_available(grade),"required":int(Cards.FUSION_MATERIALS.get(grade,0))}

func _pane(root: Node2D, out: Dictionary, suffix: String) -> Node2D:
	var found: Dictionary=_locate(root,out,suffix)
	return found.player.source_nodes.get(found.offset) as Node2D if found.get("ok",false) else null

func _material_grid(root: Node2D, out: Dictionary, path: String, cards: Array) -> Dictionary:
	var margin: float=float(_node_options(out,path).get("itemMargin",0))
	# The grid keeps this in _scrolls. A lambda here would hold the window
	# itself, and an open window would then outlive its World.
	return _optional(_fill_card_grid(root,out,path,cards,Callable(self,"_decorate_card").bind("/"+path),margin))

func _decorate_card(scene: Node2D, card_out: Dictionary, card: Dictionary, key: String) -> bool:
	_forward_row_drags(scene,key)
	if card.has("amount"):AwakenMark.add_amount(_pack,scene,int(card.amount),_amount_reads)
	return _card_picture(scene,card_out,card.record)

func _select_filter(value: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	filter_grade=value
	if value!="전체" and value!=grade:
		grade=value
		_registered.clear()
	return _stage()

func _card_pressed(_checked: bool, value: String, identity: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var required: int=int(Cards.FUSION_MATERIALS.get(value,0))
	if required==0 or not _owned(identity) or _spare(identity)==0:return _stage()
	if value!=grade:_registered.clear()
	grade=value
	if _registered.count(identity)<_spare(identity) and _registered.size()<required*Cards.MAX_FUSION_BATCH:
		_registered.append(identity)
	return _stage()

func _registered_pressed(_checked: bool, identity: String) -> Dictionary:
	if not _dragged():_registered.erase(identity)
	return _stage()

## Fill complete groups, preferring the current material grade.
func _auto_register() -> Dictionary:
	if not _enough_materials(grade):
		var next: int=MATERIAL_GRADES.find_custom(_enough_materials)
		if next<0:
			_message(Probability.original_text(TEXT_AUTO_EMPTY))
			return {"ok":false,"code":"card_fusion_no_materials"}
		grade=MATERIAL_GRADES[next]
		filter_grade="전체"
		_registered.clear()
	var required: int=int(Cards.FUSION_MATERIALS[grade])
	var cap: int=mini(_available(grade)/required,Cards.MAX_FUSION_BATCH)*required
	var seen: Dictionary={}
	for record: Dictionary in _catalog():
		var identity: String=Cards.card_id(record)
		if record.get("grade")!=grade or not _owned(identity) or _locked(identity) or seen.has(identity):continue
		seen[identity]=true
		var remaining: int=mini(_spare(identity)-_registered.count(identity),cap-_registered.size())
		for copy: int in range(remaining):_registered.append(identity)
		if _registered.size()>=cap:break
	return _stage()

func _merge() -> Dictionary:
	var owner: Object=hud()
	if _registered.is_empty():
		_message(REGISTER_TEXT)
		return {"ok":false,"code":"card_fusion_registration_empty"}
	if owner==null or not _can_fuse():
		_message(Probability.original_text(TEXT_SHORT))
		return {"ok":false,"code":"card_fusion_materials_short"}
	owner.call("_confirm_card_fusion_request",category,grade,_registered.duplicate())
	return {"ok":true,"existing_confirmation":true,"category":category,"grade":grade}

func _probability() -> Dictionary:
	if not Cards.FUSION_NEXT.has(grade):
		_message(Probability.original_text(TEXT_NO_FUSION))
		return {"ok":false,"code":"card_fusion_grade_unsupported"}
	var target: Dictionary=fusion_target(_fusion_rules(),category,grade)
	if not target.is_empty() and _popup_ready():
		var sentence: String=Probability.original_text(Probability.TEXT_CHANCE,Probability.chance_value(float(target.chance)/100.0))
		if _probability_popup.open(_parent.get_ref(),sentence,0,grade,Probability.card_shares(target.cards)).get("ok",false):
			_clear_notice()
			return {"ok":true,"window":true}
	_message("현재 게임 합성 성공률 %.2f%% · 처음 획득한 카드 1장은 영구 보관되며 중복만 소비됩니다" % (float(Cards.FUSION_WEIGHTS.get(grade,0))/100.0))
	return {"ok":true}

## The world's TwilightCardDrawFusion, which fuse() runs on.
func _fusion_rules() -> Object:
	var owner: Object=world()
	var rules: Variant=owner.get("card_draw_fusion") if owner!=null else null
	return rules if rules is Object and rules.get("fusion_pools") is Dictionary else null

## What a successful fuse() of `material` gives: the grade, the chance out of
## 10,000 and the cards it draws one of ({id, record}); {} without a fusion.
## Reads the pools fuse() draws from (card_fusion523.fusion_pools) and rolls nothing.
static func fusion_target(rules: Object, category_name: String, material: String) -> Dictionary:
	if rules==null or not Cards.FUSION_NEXT.has(material) or not (rules.fusion_pools as Dictionary).has(category_name):return {}
	var target: String=Cards.FUSION_NEXT[material]
	return {"grade":target,"chance":int(Cards.FUSION_WEIGHTS[material]),"cards":(rules.fusion_pools[category_name] as Dictionary).get(target,[])}

## The popup's red notice lies on this window's point gauges, as both scenes
## are authored; the gauges are hidden while it is open (TWILIGHT approximation).
func _clear_notice() -> void:
	var gauges: Array[CanvasItem]=[]
	for index: int in range(4):
		var located: Dictionary=_locate(_scene,_out,P+"Nd_Mileage/Nd_Gauge_0%d" % (index+1))
		var node: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
		if node is CanvasItem and node.visible:gauges.append(node)
	_probability_popup.cover(gauges)

func _popup_ready() -> bool:
	if not is_open() or _covered_by_reveal:return false
	_probability_popup=Probability.ready_for(_probability_popup,_pack,hud())
	return _probability_popup!=null

## The 합성 시도 보상 half: every point grade of this category whose reward the
## game can pay (Points.reward proves each candidate). Reads only. A lane names
## its reward grade: the client's help (CHANGE_POPUP_HELPBOX) calls the points
## of failed 희귀 fusions "영웅 등급의 합성 시도 보상".
static func reward_lanes(owner: Object, category_name: String) -> Array:
	var lanes: Array=[]
	if not owner is Node:return lanes
	for current: String in Cards.ORIGINAL_POINT_GRADES:
		var reward: Dictionary=Points.reward(owner,category_name,current)
		if reward.get("ok",false):lanes.append({"grade_name":reward.lane.result_name,"rows":Probability.weighted_shares(reward.draw,Points.WEIGHT)})
	return lanes

func _open_reward_shares() -> bool:
	var owner: Object=world()
	var lanes: Array=reward_lanes(owner,category) if _fusion_rules()!=null else []
	if lanes.is_empty() or not _popup_ready() or not _probability_popup.open_rewards(_parent.get_ref(),lanes).get("ok",false):return false
	_clear_notice()
	return true

## The popup's scene while it is open (it owns every press), else null.
func probability_scene() -> Node2D:
	return _probability_popup.input_scene() if _probability_popup!=null else null

func close_probability() -> bool:
	if probability_scene()==null:return false
	_probability_popup.close()
	return true

func _claim_reward() -> Dictionary:
	var owner:Object=hud()
	if owner==null or not owner.has_method("_claim_source_fusion_reward"):return _fail("source_fusion_reward_unavailable")
	return owner.call("_claim_source_fusion_reward",category,grade)

func _help() -> Dictionary:
	if _open_reward_shares():return {"ok":true,"window":true}
	var points:Dictionary=_point_progress(grade)
	if points.get("known",false):_message("합성 실패나 전용 주문서로 점수를 모으세요. %d점마다 보상을 한 번 받고, 남은 점수는 이월됩니다." % Cards.PITY_LIMIT)
	else:_message("희귀·영웅·전설 합성 실패마다 1점이 쌓입니다. %d점 보상은 원본 보상 자료가 확인되면 받을 수 있고, 점수는 보존됩니다." % Cards.PITY_LIMIT)
	return {"ok":true}

func _fixed() -> Dictionary:
	_message("확정 합성은 지금 이용할 수 없습니다.")
	return {"ok":false,"code":"card_fixed_fusion_not_connected"}
