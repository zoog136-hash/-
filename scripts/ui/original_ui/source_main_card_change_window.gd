extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 카드 다시 뽑기 window: CardChange_All over the existing
## card swap feature (#556/#565: world.card523_swap_quote / _execute /
## _confirm / _pending, docs/cards523_reroll_skillcard.md). Rules, costs,
## counts and saves are the feature's.
## - The list (ListView_Swipe of CardChange_Slot_Card): newly acquired 변신 /
##   마법인형 / 성물 cards awaiting confirmation (cards with a paid waiting result
##   first). A slot shows its card (the client card prefab
##   Change_Card_A_<grade> with its own picture in Nd_Card) or, while a result
##   waits, that result; 다시 뽑기 opens CardChange_Popup_Retry (remaining
##   count, the Diamond price and balance), 카드 확정 opens
##   CardChange_Popup_Confirm for a waiting result.
## - 다시 뽑기 runs card523_swap_execute (the result waits, user decision
##   2026-11-16); the 6th swap (PickCount) first opens
##   CardChange_Popup_RetrySpecial_Select with the fixed candidates.
##   카드 확정 runs card523_swap_confirm. There is no cancel of a waiting result.
## - 뽑기 확률 / 목록 보기 / 주의 사항 of the retry popup: the quote's
##   candidates (each 1 / count, the feature draws evenly) and the feature's
##   own rules. 목록 보기 lists them in Common_Compose, as the fusion windows
##   do (TWILIGHT approximation: which window the client opens is 미확인).
## - 다시뽑기 카드 컬렉션 보기 opens CardChange_Popup_CollectionView: this
##   list's cards with the number of collections each is in, the chosen card's
##   collections with their member cards, and the options that card would add
##   by completing a collection. Its rows come by exact span and hash from the
##   installed complete UI manifest (source_selected_scene_records). That it
##   lists this window's cards is a TWILIGHT approximation.
## - The list mounts only the slots in view (it can hold every owned card).
## - The reveal as in the client: after 다시 뽑기 CardChange_Gacha flips the
##   card (the card before in Nd_Card_Before, the card back of its kind, the
##   result in the Change_Fusion_Card cell; the clip of the card's kind);
##   after 카드 확정 CardChange_Result shows the confirmed card, and a card of
##   영웅 이상 lights up in its grade (source_main_card_grade_fx). A tap or
##   the close button returns to the list.
## 전체 선택 (Nd_CheckBox_All) selects every waiting card for 선택 확정 (off
## disables it). Left empty (no TWILIGHT data): the confirm time limit and the
## cash notice. The place of 상품 안내 (cash goods) holds TWILIGHT's own switch
## to the owned cards.
const ROOT="UI/CardChange/CardChange_All.csb"
const SLOT="UI/CardChange/CardChange_Slot_Card.csb"
const RETRY="UI/CardChange/CardChange_Popup_Retry.csb"
const CONFIRM="UI/CardChange/CardChange_Popup_Confirm.csb"
const PICK="UI/CardChange/CardChange_Popup_RetrySpecial_Select.csb"
const PICK_ROW="UI/CardChange/CardChange_List_RetrySpecial_Select.csb"
const GACHA="UI/CardChange/CardChange_Gacha.csb"
const RESULT="UI/CardChange/CardChange_Result.csb"
const GradeFx=preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
## CardChange_Gacha clips by card kind (Nd_Card_Before shows until frame 265,
## the result from there: the name follows).
const GACHA_CLIPS={"변신":"CardSet_One","마법인형":"Doll_CardSet_One","성물":"HolyStuff_CardSet_One"}
const GACHA_REVEAL_FRAMES: float=65.0
const CELL="Nd_Card/Change_Fusion_Card"
const Page=preload("res://scripts/ui/original_ui/source_main_change_page.gd")
const Presentation=preload("res://scripts/ui/source_card_presentation.gd")
const Cards=preload("res://scripts/card_draw_fusion.gd")
const CATEGORIES: Array[String]=["변신","마법인형","성물"]
const GRADES: Array[String]=["영웅","전설","신화","유일"]
const Probability=preload("res://scripts/ui/original_ui/source_main_compose_probability_window.gd")
const Records=preload("res://scripts/ui/original_ui/source_selected_scene_records.gd")
const CollectionText=preload("res://scripts/ui/source_collection_presentation.gd")
const COLLECTION="UI/CardChange/CardChange_Popup_CollectionView.csb"
const COLLECTION_CARD="UI/CardChange/CardChange_Slot_CardCollectionView.csb"
const COLLECTION_TITLE="UI/CardChange/CardChange_List_Popup_CollectionView_OptionTitle.csb"
const COLLECTION_MEMBERS="UI/CardChange/CardChange_List_Popup_CollectionView_OptionCard.csb"
## member -> [byte offset, length, SHA-256] in the complete manifest.
const COLLECTION_SPANS: Dictionary={
	COLLECTION_CARD:[8494287,13385,"84807f69a614649399504adc2011a468536287100910249bfc6f17df3323bb72"],
	COLLECTION_TITLE:[8174723,9893,"c0afb2cca67ae47af83671323f5af066e23c112b20a64dcdc6883b4272f09bc1"],
	COLLECTION_MEMBERS:[8170545,4108,"cc84cf13caad93d38a71e3f08d064f92da063b5ed191df090fb9cb9230c0c8d9"],
}
## Label_Option lines (16) with the list's itemMargin (3).
const OPTION_STEP: float=19.0
const OPTION_LINES: int=10
## Slots mounted beyond each edge of a card list's view.
const OVERSCAN: int=1
var _owned_mode: bool=false
## Card list key -> its scroll, kept over a rebuild of the window.
var _swiped: Dictionary={}
## 전체 선택 (Nd_CheckBox_All): on selects every waiting card for 선택 확정.
var select_all: bool=true
## The chosen card and collection of CardChange_Popup_CollectionView.
var collection_card: int=0
var collection_open: String=""
var _collection_pack: RefCounted
var _collection_from: RefCounted
## The candidate list (Common_Compose), made on its first use.
var _candidates: RefCounted
## "" / retry / confirm / confirm_all / pick / gacha / result / collection
var popup: String=""
## The reveal: {before{name,grade,record}, after{name,grade,record}}.
var reveal: Dictionary={}
var target: Dictionary={}
var quote: Dictionary={}
var pick: String=""

func required_members() -> Array[String]:
	return [ROOT,SLOT,RETRY,CONFIRM,PICK,PICK_ROW]

## The reveal scenes come with the ui43 pack; without them the list and
## the messages stay as before.
func _reveal_available() -> bool:
	return _pack!=null and _pack.manifest.get("scenes",{}).has(GACHA) and _pack.manifest.get("scenes",{}).has(RESULT)

func _root_member() -> String:
	return ROOT

func open(parent: Node) -> Dictionary:
	if world()==null or not world().has_method("card523_swap_quote"):return _fail("source_card_change_window_runtime_unavailable")
	popup=""
	_owned_mode=false
	_swiped.clear()
	return open_window(parent)

## The rows of the collection view are not in the main UI pack.
func _pack_for(member: String) -> RefCounted:
	return _collection_pack if COLLECTION_SPANS.has(member) else _pack

func _collection_ready() -> bool:
	if _collection_from!=_pack:
		_collection_from=_pack
		_collection_pack=null
		if _pack!=null and _pack.manifest.get("scenes",{}).has(COLLECTION):
			_collection_pack=_pack if COLLECTION_SPANS.keys().all(func(member: String) -> bool:return _pack.manifest.scenes.has(member)) else Records.selected(_pack,COLLECTION_SPANS,{})
	return _collection_pack!=null

func _call(method: String, args: Array=[]) -> Variant:
	var owner: Object=world()
	return owner.callv(method,args) if owner!=null and owner.has_method(method) else null

func pending() -> Array:
	var value: Variant=_call("card523_swap_pending")
	return value if value is Array else []

## Catalog record of `identity` in `category` (the HUD's card catalog).
func record(category: String, identity: String) -> Dictionary:
	var owner: Object=hud()
	var catalog: Variant=owner.get("catalog_data") if owner!=null else null
	if not catalog is Dictionary:return {}
	for raw: Variant in catalog.get(category,[]):
		if raw is Dictionary and Cards.card_id(raw)==identity:return raw
	return {}

## Persisted acquisition markers and paid reroll results, paid results first.
## Each row carries its category, identity, name, grade and source record.
func cards() -> Array:
	return _rows(false)

func _rows(include_existing: bool) -> Array:
	var owner: Object=hud()
	var catalog: Variant=owner.get("catalog_data") if owner!=null else null
	var state: Variant=owner.get("card_collection_state") if owner!=null else null
	var confirmed: Variant=_call("card523_swap_confirmed")
	if not confirmed is Dictionary:confirmed={}
	var waiting: Dictionary={}
	for row: Dictionary in pending():waiting[str(row.category)+"|"+str(row.identity)]=row
	var found: Array=[]
	if not catalog is Dictionary or not state is Dictionary:return found
	for category: String in CATEGORIES:
		var owned: Dictionary=state.get("owned",{}).get(category,{})
		var markers: Dictionary=state.get("pending_acquisition_confirmation",{}).get(category,{})
		var seen: Dictionary={}
		for raw: Variant in catalog.get(category,[]):
			if not raw is Dictionary or not str(raw.get("grade","")) in GRADES:continue
			var identity: String=Cards.card_id(raw)
			if seen.has(identity) or owned.get(identity,false)!=true:continue
			if not waiting.has(category+"|"+identity) and (confirmed.get(category,{}).has(identity) or (not include_existing and markers.get(identity,false)!=true)):continue
			seen[identity]=true
			found.append({"category":category,"identity":identity,"name":str(raw.get("name","")),"grade":str(raw.grade),"record":raw,"pending":waiting.get(category+"|"+identity,{})})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.pending.is_empty()!=b.pending.is_empty():return not a.pending.is_empty()
		if a.category!=b.category:return CATEGORIES.find(a.category)<CATEGORIES.find(b.category)
		return GRADES.find(a.grade)>GRADES.find(b.grade))
	return found

func _visible_cards() -> Array:
	return _rows(_owned_mode)

func _toggle_owned() -> Dictionary:
	_owned_mode=not _owned_mode
	_swiped.clear()
	# The kit carries every list's scroll over a rebuild.
	for state: Dictionary in _scrolls.values():state.value=0.0
	return _stage()

## The list's own buttons lie under an open popup, whose bare parts let a
## touch through to them.
func _behind(action: Callable) -> Dictionary:
	return action.call() if popup.is_empty() else {"ok":true,"popup_open":true}

func _set_button_text(spec: Dictionary, path: String, text: String) -> void:
	for suffix: String in ["/Label","/Nd_Normal/Label","/Nd_Disable/Label"]:
		spec[path+suffix]={"role":"source_text","text":text}

## The card a slot shows: the waiting result, else the card itself.
func shown(entry: Dictionary) -> Dictionary:
	var waiting: Dictionary=entry.get("pending",{})
	if waiting.is_empty():return {"name":entry.name,"grade":entry.grade,"record":entry.record}
	var result: Dictionary=waiting.get("result",{})
	return {"name":str(result.get("name","")),"grade":str(result.get("grade",entry.grade)),"record":record(str(entry.category),str(result.get("identity","")))}

func _spec() -> Dictionary:
	var spec: Dictionary={}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec["Nd_Touch"]={"exclude":true}
	# 전체 선택: the bulk confirmation covers every waiting card, so the check
	# box selects all of them (on by default); off leaves 선택 확정 disabled.
	spec["Nd_CheckBox_All"]={"visible":not _owned_mode}
	spec["Nd_CheckBox_All/Btn_On"]={"visible":select_all,"activate":_behind.bind(_toggle_select_all)}
	spec["Nd_CheckBox_All/Btn_Off"]={"visible":not select_all,"activate":_behind.bind(_toggle_select_all)}
	spec["Nd_CheckBox_All/Btn_On/Fx_CheckBox"]={"exclude":true}
	spec["Btn_CollectionView"]={"activate":_behind.bind(_open_collections)}
	spec["Btn_Probability"]={"activate":_behind.bind(_toggle_owned)}
	_set_button_text(spec,"Btn_Probability","확정 대기" if _owned_mode else "보유 카드")
	var all: Array=_rows(_owned_mode)
	var waiting: int=pending().size()
	spec["Nd_PageView/Label_Num"]={"role":"source_text","text":"총 %d개" % all.size()}
	var can_confirm: bool=not _owned_mode and not all.is_empty() and select_all
	spec["Btn_Confirm"]={"activate":_behind.bind(_confirm_all),"displaystate":can_confirm}
	spec["Btn_Confirm/Nd_Normal"]={"visible":can_confirm}
	spec["Btn_Confirm/Nd_Disable"]={"visible":not can_confirm}
	var hint: String = "확정 대기 %d장 · 다시 뽑은 카드를 확정하면 획득합니다." % waiting
	if waiting==0: hint = "획득한 카드를 같은 등급의 카드로 다시 뽑을 수 있습니다."
	if _owned_mode:hint="보유 카드 다시 뽑기 · 선택 확정은 확정 대기 화면에서 할 수 있습니다."
	spec["Nd_PageView/Label_01"]={"role":"source_text","text":hint}
	spec["Nd_PageView/Nd_Notice"]={"visible":all.is_empty()}
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var all: Array=_visible_cards()
	var confirmable: Dictionary={}
	if _owned_mode:
		for row: Dictionary in cards():confirmable[str(row.category)+"|"+str(row.identity)]=true
	var placed: Dictionary=_swipe_list(root,out,"Nd_PageView/ListView_Swipe",all.size(),SLOT,_slot.bind(all,confirmable))
	if not placed.get("ok",false):return placed
	var filled: Dictionary={"ok":true,"cards":all.size(),"mounted":placed.mounted,"pictures":placed.pictures,"popup":popup,"waiting":pending().size()}
	if not popup.is_empty():
		var shown_popup: Dictionary=_popup(root)
		if not shown_popup.get("ok",false):return shown_popup
		filled["popup_fill"]=shown_popup
	return filled

## Slot `index` of the list.
func _slot(index: int, key: String, all: Array, confirmable: Dictionary) -> Dictionary:
	var entry: Dictionary=all[index]
	var card: Dictionary=shown(entry)
	var out: Dictionary={}
	var built: Dictionary=_scene_of(SLOT,{
		"Panel/Label_Card":GradeFx.name_spec(card,str(card.name)),
		"Panel/Btn_Normal":{"activate":Callable(self,"_ignore")},
		"Panel/Btn_Pressed":{"visible":false},
		"Panel/Btn_Retry":{"activate":_behind.bind(_retry.bind(index))},
		"Panel/Btn_Select":{"activate":_behind.bind(_confirm_entry.bind(entry)),"displaystate":not _owned_mode or confirmable.has(str(entry.category)+"|"+str(entry.identity))},
		"Btn_Select/Sp_Icon":{"visible":false},
		"Btn_Select/Label_Time":{"visible":false},
		"Panel/Btn_Special":{"exclude":true}},out,key)
	if built.get("ok",false):built["picture"]=_card_prefab(built.scene,out,"Panel/Nd_Card",card)
	return built

## A horizontal ListView that mounts only the `member` slots in and next to its
## view. `build.call(index, list key)` returns {ok, scene[, picture]}.
func _swipe_list(root: Node2D, out: Dictionary, suffix: String, count: int, member: String, build: Callable) -> Dictionary:
	var list: Dictionary=_list(root,out,suffix)
	if not list.get("ok",false):return list
	var geometry: Dictionary=_row_geometry(member)
	var gap: float=float(_node_options(out,suffix).get("itemMargin",0))
	var width: float=float(count)*(geometry.size.x+gap)-gap
	var state: Dictionary={"content":list.content,"axis":"x","min":minf(0.0,list.size.x-width),"slots":count,"view":list.size,"geometry":geometry,"pitch":geometry.size.x+gap,"slot":build,"built":{}}
	state["value"]=clampf(float(_swiped.get(list.key,0.0)),state.min,0.0)
	(list.content as Node2D).position.x=state.value
	_scrolls[list.key]=state
	return _mount_slots(list.key)

func _mount_slots(key: String) -> Dictionary:
	var state: Dictionary=_scrolls[key]
	var first: int=maxi(0,floori(-state.value/state.pitch)-OVERSCAN)
	var last: int=mini(state.slots,ceili((state.view.x-state.value)/state.pitch)+OVERSCAN)
	# The touched slot stays until the finger lifts.
	if _dragging.is_empty():
		for index: int in state.built.keys():
			if index>=first and index<last:continue
			state.built[index].hide()
			state.built[index].queue_free()
			state.built.erase(index)
	var pictures: int=0
	for index: int in range(first,last):
		if state.built.has(index):continue
		var made: Dictionary=state.slot.call(index,key)
		if not made.get("ok",false):return made
		_place(state.content,made.scene,state.geometry,Vector2(float(index)*state.pitch,state.view.y-state.geometry.size.y))
		made.scene.set_meta(ROW_LIST_META,key)
		_forward_row_drags(made.scene,key)
		state.built[index]=made.scene
		if made.get("picture",false):pictures+=1
	return {"ok":true,"mounted":state.built.size(),"pictures":pictures}

func _scrolled(key: String) -> void:
	if not _scrolls[key].has("slots"):return
	_swiped[key]=_scrolls[key].value
	var trees: Variant=_stage_trees
	if trees==null:_stage_trees=_window_trees()
	_mount_slots(key)
	_stage_trees=trees

func _list_input(event: InputEvent, key: String) -> void:
	super._list_input(event,key)
	if _dragging.is_empty() and event is InputEventScreenTouch and _scrolls.has(key):_scrolled(key)

## The prefab with its own CheckBox as the touch area of a list's card.
static func _touch_spec(activate: Callable) -> Dictionary:
	return _prefab_spec(Callable()).merged({"Panel_Root/CB_Check":{"role":"checkbox","selected":false,"activate":activate}},true)

## The client card prefab Change_Card_A_<grade> in a Nd_Card slot; `chosen`
## makes it a touch target.
func _card_prefab(scene: Node2D, out: Dictionary, suffix: String, card: Dictionary, chosen: Callable=Callable()) -> bool:
	var grade: String=str(card.get("grade",""))
	if not Page.GRADE_MEMBERS.has(grade):return false
	var located: Dictionary=_locate(scene,out,suffix)
	if not located.get("ok",false):return false
	var slot: Node=located.player.source_nodes.get(located.offset)
	if not slot is Node2D:return false
	var card_out: Dictionary={}
	var built: Dictionary=_scene_of(str(Page.GRADE_MEMBERS[grade]),_touch_spec(chosen) if chosen.is_valid() else _prefab_spec(Callable()),card_out)
	if not built.get("ok",false):return false
	(slot as Node2D).add_child(built.scene)
	return _prefab_picture(built.scene,card_out,card.get("record",{}))

static func _prefab_spec(tap: Callable) -> Dictionary:
	var spec: Dictionary={"Panel_Root/CB_Check":{"exclude":true},"Nd_Character/CardSample":{"role":"source_asset_slot","visible":false},
		"Nd_Character/CardSample_A":{"exclude":true},"Panel_Root/Panel_Fx":{"exclude":true},"Panel_Root/Sp_Lock":{"exclude":true},"Panel_Root/Nd_Attribute":{"exclude":true}}
	if tap.is_valid():spec["Panel_Root"]={"input":tap}
	else:spec["Panel_Root"]={"role":"consume"}
	return spec

func _prefab_picture(scene: Node2D, out: Dictionary, raw: Dictionary) -> bool:
	if raw.is_empty():return false
	var card: Dictionary=_locate(scene,out,"Nd_Character/CardSample")
	if not card.get("ok",false):return false
	var detail: Dictionary=Presentation.detail(raw,true,false)
	if detail.get("status","")!="original" or not detail.get("texture") is Texture2D:return false
	return _show_picture(card.player,card.offset,{"ok":true,"texture":detail.texture,"provenance":detail.get("provenance",{}).duplicate(true),"role":str(detail.get("role",""))})

## --- Popups ---------------------------------------------------------------------

func _popup(root: Node2D) -> Dictionary:
	var spec: Dictionary={}
	if popup in ["gacha","result"]:return _reveal_popup(root)
	if popup=="collection":return _collection_popup(root)
	var member: String={"retry":RETRY,"confirm":CONFIRM,"confirm_all":CONFIRM,"pick":PICK}[popup]
	var card: Dictionary=shown(target) if popup!="confirm_all" else {}
	match popup:
		"retry":
			spec["Btn_Close"]={"activate":Callable(self,"_close_popup")}
			for name: String in ["Nd_Confirm/Text","Label_Caution"]:spec[name]={"exclude":true}
			spec["Btn_Probability"]={"activate":Callable(self,"_probability")}
			spec["Btn_ListView"]={"activate":Callable(self,"_candidate_list")}
			spec["Btn_Caution"]={"activate":Callable(self,"_caution")}
			spec["Nd_Confirm/Label_01"]={"role":"source_text","text":"남은 다시 뽑기 횟수 : %d회" % int(quote.get("remaining",0))}
			spec["Nd_Confirm/Label_02_Num"]={"role":"source_text","text":_number(int(quote.get("cost",{}).get("amount",0)))}
			spec["Nd_Confirm/Label_03_Num"]={"role":"source_text","text":_number(int(quote.get("diamonds",0)))}
			spec["Nd_Confirm/Label_Card"]=GradeFx.name_spec(card,str(card.name))
			spec["Nd_Confirm/Btn_Ok"]={"activate":Callable(self,"_swap")}
			spec["Nd_Confirm/Btn_No"]={"activate":Callable(self,"_close_popup")}
		"confirm":
			spec["Btn_Close"]={"activate":Callable(self,"_close_popup")}
			spec["Nd_Confirm/ListView"]={"exclude":true}
			spec["Nd_Confirm/Label_Card"]=GradeFx.name_spec(card,str(card.name))
			spec["Nd_Confirm/Btn_Ok"]={"activate":Callable(self,"_confirm_result")}
			spec["Nd_Confirm/Btn_No"]={"activate":Callable(self,"_close_popup")}
		"confirm_all":
			spec["Btn_Close"]={"activate":Callable(self,"_close_popup")}
			spec["Nd_Confirm/ListView"]={"exclude":true}
			spec["Nd_Confirm/Nd_Card"]={"exclude":true}
			spec["Nd_Confirm/Label_Card"]={"role":"source_text","text":"카드 %d장 선택 확정" % int(quote.count)}
			var blocked: int=int(quote.get("blocked",0))
			var detail: String="카드 %d장을 확정하고 목록에서 닫습니다." % int(quote.count)
			if blocked>0:detail+="\n조건을 충족하지 않은 %d장은 대기 상태로 유지됩니다." % blocked
			spec["Nd_Confirm/Label_01"]={"role":"source_text","text":detail}
			spec["Nd_Confirm/Btn_Ok"]={"activate":Callable(self,"_confirm_all_results")}
			spec["Nd_Confirm/Btn_Ok/Label"]={"role":"source_text","text":"선택 확정"}
			spec["Nd_Confirm/Btn_No"]={"activate":Callable(self,"_close_popup")}
		"pick":
			spec["Nd_Popup_Daily/Btn_Close"]={"activate":Callable(self,"_close_popup")}
			spec["Nd_Popup_Daily/Btn_Cancel"]={"activate":Callable(self,"_close_popup")}
			spec["Nd_Popup_Daily/Btn_Yes"]={"activate":Callable(self,"_swap")}
			spec["Btn_Yes/Disable"]={"visible":pick.is_empty()}
			spec["Nd_Popup_Daily/Label_Select_Num"]={"role":"source_text","text":"0" if not pick.is_empty() else "1"}
			for name: String in ["Fx_Popup_RightBottom","Fx_Popup_LeftUp"]:spec["Nd_Popup_Daily/"+name]={"exclude":true}
	var popup_out: Dictionary={}
	var built: Dictionary=_scene_of(member,spec,popup_out)
	if not built.get("ok",false):return built
	root.add_child(built.scene)
	var filled: Dictionary={"ok":true,"popup":popup}
	if popup in ["retry","confirm"]:
		filled["picture"]=_card_prefab(built.scene,popup_out,"Nd_Confirm/Nd_Card",card)
	elif popup=="pick":
		var rows: Array=[]
		for candidate: Dictionary in quote.get("pick_candidates",[]):
			var grade: String=str(candidate.get("grade",""))
			if not Page.GRADE_MEMBERS.has(grade):continue
			var spec_row: Dictionary=_prefab_spec(Callable(self,"_pick_input").bind(str(candidate.identity)))
			rows.append({"member":str(Page.GRADE_MEMBERS[grade]),"spec":spec_row,"candidate":candidate})
		var listed: Dictionary=_fill_list(built.scene,popup_out,"Nd_Popup_Daily/ListView_Card",rows,NAN,false,5)
		if not listed.get("ok",false):return listed
		for index: int in range(rows.size()):_prefab_picture(listed.scenes[index],listed.outs[index],record(str(target.category),str(rows[index].candidate.identity)))
		var names: Array=[]
		for candidate: Dictionary in quote.get("pick_candidates",[]):
			if str(candidate.identity)==pick:names.append({"member":PICK_ROW,"spec":{"Panel_List/Label_CardName":GradeFx.name_spec(candidate.merged({"record":record(str(target.category),str(candidate.identity))}),str(candidate.get("name","")))}})
		var chosen: Dictionary=_fill_list(built.scene,popup_out,"Nd_Popup_Daily/ListView_Select",names)
		if not chosen.get("ok",false):return chosen
		filled["candidates"]=rows.size()
		filled["picked"]=pick
	return filled

func _pick_input(event: InputEvent, identity: String) -> void:
	if (event is InputEventScreenTouch and not event.pressed) or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed):_choose.call_deferred(identity)

## --- Actions --------------------------------------------------------------------

func _quote(entry: Dictionary) -> Dictionary:
	var value: Variant=_call("card523_swap_quote",[str(entry.category),str(entry.identity)])
	return value if value is Dictionary else {}

func _retry(index: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var all: Array=_visible_cards()
	if index<0 or index>=all.size():return {"ok":false}
	target=all[index]
	quote=_quote(target)
	pick=""
	popup="retry"
	return _stage()

func _confirm_entry(entry: Dictionary) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	target=entry
	var value: Variant=_call("card523_swap_quote",[str(entry.category),str(entry.identity),true])
	quote=value if value is Dictionary else {}
	if not bool(quote.get("can_confirm",false)):
		_message(str(quote.get("confirm_reason",quote.get("reason","확정할 결과가 없습니다"))))
		return {"ok":false}
	popup="confirm"
	return _stage()

func _toggle_select_all() -> Dictionary:
	select_all=not select_all
	return _stage()

func _confirm_all() -> Dictionary:
	if _owned_mode:return {"ok":false}
	if not select_all:
		_message("전체 선택을 켜야 대기 중인 카드를 확정할 수 있습니다")
		return {"ok":false,"code":"card_change_nothing_selected"}
	var value: Variant=_call("card523_swap_quote_all")
	quote=value if value is Dictionary else {}
	if not quote.get("ok",false):
		_message(str(quote.get("reason","확정할 수 있는 대기 결과가 없습니다")))
		return {"ok":false}
	popup="confirm_all"
	return _stage()

func _confirm_all_results() -> Dictionary:
	var token: String=str(quote.get("token",""))
	if popup!="confirm_all" or token.is_empty():return {"ok":false}
	# A stale button signal must not submit the same token or rebuild the list
	# after the first activation.
	quote={}
	popup=""
	var value: Variant=_call("card523_swap_confirm_all",[token])
	var done: Dictionary=value if value is Dictionary else {}
	_message(("카드 선택 확정: %d장" % int(done.count)) if done.get("ok",false) else str(done.get("reason","선택 확정 실패")))
	return _stage()

func _choose(identity: String) -> Dictionary:
	pick=identity
	return _stage()

## 뽑기 확률: the feature draws one of the quote's same-grade candidates
## evenly (card_swap523 execute), so each has 1 / candidate_count.
static func probability_text(offer: Dictionary) -> String:
	var count: int=int(offer.get("candidate_count",(offer.get("candidates",[]) as Array).size()))
	if count<=0:return "다시 뽑을 수 있는 카드가 없습니다"
	var each: String=("%.4f" % (100.0/float(count))).rstrip("0").rstrip(".")
	return "같은 등급 카드 %d종 중 1장이 나옵니다 (각 %s%%, 지금 카드 제외)" % [count,each]

## 목록 보기: the candidate names (the first 20, then the rest's count).
static func list_text(offer: Dictionary) -> String:
	var names: PackedStringArray=[]
	var candidates: Array=offer.get("candidates",[])
	for index: int in range(mini(20,candidates.size())):names.append(str(candidates[index].get("name","")))
	if names.is_empty():return "다시 뽑을 수 있는 카드가 없습니다"
	var more: int=candidates.size()-names.size()
	return "다시 뽑기 후보 %d종: %s%s" % [candidates.size()," · ".join(names)," 외 %d종" % more if more>0 else ""]

func _probability() -> Dictionary:
	_message(probability_text(quote))
	return {"ok":true}

func _candidate_list() -> Dictionary:
	if _open_candidates():return {"ok":true,"window":true}
	_message(list_text(quote))
	return {"ok":true}

## The candidates with their equal shares in Common_Compose.
func _open_candidates() -> bool:
	if not is_open() or (quote.get("candidates",[]) as Array).is_empty():return false
	_candidates=Probability.ready_for(_candidates,_pack,hud())
	if _candidates==null:return false
	var rows: Array=[]
	for candidate: Dictionary in quote.candidates:
		rows.append({"record":candidate.merged(record(str(target.category),str(candidate.get("identity",""))))})
	var sentence: String="같은 등급 카드 %d종 중 1장이 나옵니다." % rows.size()
	return _candidates.open(_parent.get_ref(),sentence,0,str(shown(target).grade),Probability.card_shares(rows),
		{"Label_Title":"다시 뽑기 목록","Panel_Probability/Label_Title":"뽑기 확률","Panel_Detail/Label":"뽑기 확률 상세","row":"등급 카드"}).get("ok",false)

## The candidate list's scene while it is open (it owns every press), else null.
func probability_scene() -> Node2D:
	return _candidates.input_scene() if _candidates!=null else null

func close_probability() -> bool:
	if probability_scene()==null:return false
	_candidates.close()
	return true

func close() -> void:
	close_probability()
	super.close()

## 주의 사항: the feature's own rules (the original text is the cash / mileage
## notice TWILIGHT has no part of).
func _caution() -> Dictionary:
	_message("다시 뽑은 결과는 카드 확정을 눌러야 획득됩니다. 확정 전에는 원래 카드가 유지되며, 다시 뽑기는 영웅 이상 카드만 할 수 있습니다.")
	return {"ok":true}

func _close_popup() -> Dictionary:
	if popup in ["gacha","result"]:preload("res://scripts/ui/touch_guard.gd").hold(hud())
	popup=""
	return _stage()

## 다시 뽑기: the quoted swap (the result waits for 카드 확정); the 6th swap
## first takes one of the fixed candidates.
func _swap() -> Dictionary:
	if not quote.get("ok",false):
		_message(str(quote.get("reason","다시 뽑을 수 없습니다")))
		return {"ok":false}
	if int(quote.get("pick_count",0))>0 and popup!="pick":
		popup="pick"
		return _stage()
	if int(quote.get("pick_count",0))>0 and pick.is_empty():
		_message("후보 카드를 선택하세요")
		return {"ok":false}
	var before: Dictionary=shown(target)
	var result: Variant=_call("card523_swap_execute",[str(quote.token),pick])
	var done: Dictionary=result if result is Dictionary else {}
	popup=""
	if done.get("ok",false):
		var after: Dictionary=done.get("pending",{}).get("result",{})
		# The flip shows the result itself; a message would tell it before.
		if not _reveal_available():
			_message("다시 뽑기 결과: %s · 카드 확정으로 획득합니다" % str(after.get("name","")))
		else:
			reveal={"category":str(target.category),"before":before,"after":{"name":str(after.get("name","")),"grade":str(after.get("grade","")),"record":record(str(target.category),str(after.get("identity","")))}}
			popup="gacha"
	else:_message(str(done.get("reason","다시 뽑기 실패")))
	return _stage()

## 카드 확정: the original card becomes the waiting result.
func _confirm_result() -> Dictionary:
	var result: Variant=_call("card523_swap_confirm",[str(quote.get("confirm_token",""))])
	var done: Dictionary=result if result is Dictionary else {}
	_message(("카드 확정: "+str(done.get("result",{}).get("name",""))) if done.get("ok",false) else str(done.get("reason","확정 실패")))
	popup=""
	if done.get("ok",false) and _reveal_available():
		var got: Dictionary=done.get("result",{})
		var identity: String=str(got.get("identity",got.get("id","")))
		var raw: Dictionary=record(str(done.get("category",target.get("category",""))),identity)
		reveal={"category":str(done.get("category","")),"after":{"name":str(got.get("name",raw.get("name",""))),"grade":str(got.get("grade",raw.get("grade",""))),"record":raw}}
		popup="result"
	return _stage()

## --- 다시뽑기 카드 컬렉션 보기 (CardChange_Popup_CollectionView) ----------------

func _open_collections() -> Dictionary:
	if _visible_cards().is_empty():
		_message("카드가 없습니다.")
		return {"ok":false,"code":"card_change_collection_empty"}
	if not _collection_ready():return _fail("source_card_change_collection_unavailable")
	collection_card=0
	collection_open=""
	# The popup starts at its first card, not where it was left (the open
	# window holds only its own list now).
	for key: String in _swiped.keys():
		if not _scrolls.has(key):_swiped.erase(key)
	popup="collection"
	return _stage()

## Collections that need the card (the runtime's own rows).
func _collections_of(category: String, identity: String) -> Array:
	var owner: Object=world()
	var runtime: Variant=owner.get("card_collections") if owner!=null else null
	return runtime.snapshot(category,identity) if runtime is Object and not identity.is_empty() else []

func _collection_count(category: String, identity: String) -> int:
	var owner: Object=world()
	var runtime: Variant=owner.get("card_collections") if owner!=null else null
	return runtime.collection_count(category,identity) if runtime is Object and not identity.is_empty() else 0

func _is_owned(category: String, identity: String) -> bool:
	return (hud().get("card_collection_state") as Dictionary).get("owned",{}).get(category,{}).get(identity,false)==true

## Whether `row` lacks nothing but this card.
static func completes(row: Dictionary, category: String, identity: String) -> bool:
	if row.get("completed",false) or not row.get("available",true):return false
	for need: Dictionary in row.get("requirements",[]):
		if need.get("met",false):continue
		if need.get("awakened",false) or str(need.category)!=category or str(need.id)!=identity:return false
	return true

## Option lines (label, total) of `rows`' effects.
static func option_lines(rows: Array) -> Array[String]:
	var lines: Array[String]=[]
	for row: Dictionary in rows:
		for effect: Dictionary in row.get("effects",[]):lines.append(CollectionText.interval_description(effect))
	return lines

func _collection_popup(root: Node2D) -> Dictionary:
	var all: Array=_visible_cards()
	collection_card=clampi(collection_card,0,maxi(0,all.size()-1))
	var chosen: Dictionary=shown(all[collection_card]) if not all.is_empty() else {"name":"","grade":"","record":{}}
	var category: String=str(all[collection_card].category) if not all.is_empty() else ""
	var identity: String=Cards.card_id(chosen.record) if not chosen.record.is_empty() else ""
	var rows: Array=_collections_of(category,identity)
	var gained: Array[String]=option_lines(rows.filter(func(row: Dictionary) -> bool:return completes(row,category,identity)))
	var spec: Dictionary={"Nd_Popup_Daily/Btn_Close":{"activate":Callable(self,"_close_popup")},
		"Nd_Popup_Daily/Nd_Option/Label_Name":GradeFx.name_spec(chosen,str(chosen.name)),
		"Nd_Option/ListView/Label_Option":{"visible":false}}
	for name: String in ["Fx_Popup_RightBottom","Fx_Popup_LeftUp"]:spec["Nd_Popup_Daily/"+name]={"exclude":true}
	var out: Dictionary={}
	var built: Dictionary=_scene_of(COLLECTION,spec,out)
	if not built.get("ok",false):return built
	root.add_child(built.scene)
	var card_list: Dictionary=_swipe_list(built.scene,out,"Nd_Popup_Daily/ListView_Card",all.size(),COLLECTION_CARD,_collection_slot.bind(all))
	if not card_list.get("ok",false):return card_list
	var lines: Array=[]
	var members: int=-1
	for row: Dictionary in rows:
		var id: String=str(row.id)
		var on: bool=id==collection_open
		lines.append({"member":COLLECTION_TITLE,"spec":{"Panel_Title/Sp_Normal":{"visible":not on},"Panel_Title/Sp_Selected":{"visible":on},
			"Panel_Title/CheckBox":{"role":"checkbox","selected":on,"activate":Callable(self,"_toggle_collection").bind(id)},
			"Panel_Title/Label_Title":{"role":"source_text","text":"%s (%d/%d)" % [str(row.name),int(row.met_count),(row.requirements as Array).size()]},
			"Panel_Title/Label_Option":{"role":"source_text","text":short_options(option_lines([row]))}}})
		if on:
			members=lines.size()
			lines.append({"member":COLLECTION_MEMBERS,"row":row})
	var listed: Dictionary=_fill_list(built.scene,out,"Nd_Popup_Daily/ListView_Collection",lines)
	if not listed.get("ok",false):return listed
	for index: int in lines.size():
		# Authored fully transparent: it only takes the touch of its line.
		var box: Dictionary=_locate(listed.scenes[index],listed.outs[index],"Panel_Title/CheckBox")
		if box.get("ok",false):box.player.source_nodes[box.offset].modulate.a=0.0
	if members>=0:
		var filled: Dictionary=_collection_members(listed.scenes[members],listed.outs[members],lines[members].row)
		if not filled.get("ok",false):return filled
	if gained.is_empty():gained=["없음"]
	var texts: Array=gained.map(func(line: String) -> Dictionary:return {"Nd_Option/ListView/Label_Option":{"role":"source_text","text":line,"visible":true}})
	var options: Dictionary=_repeat_template(built.scene,COLLECTION,"Nd_Option/ListView/Label_Option",texts,OPTION_STEP,Vector2.ZERO,OPTION_LINES)
	if not options.get("ok",false):return options
	return {"ok":true,"popup":popup,"cards":all.size(),"collections":rows.size(),"options":texts.size(),"identity":identity}

## The effects of one collection on its title line.
static func short_options(lines: Array[String]) -> String:
	var text: String=""
	for index: int in lines.size():
		var next: String=lines[index] if text.is_empty() else text+", "+lines[index]
		if not text.is_empty() and next.length()>36:return "%s 외 %d" % [text,lines.size()-index]
		text=next
	return text

## A card of the top list: its name with the number of its collections.
func _collection_slot(index: int, key: String, all: Array) -> Dictionary:
	var entry: Dictionary=all[index]
	var card: Dictionary=shown(entry)
	var identity: String=Cards.card_id(card.record) if not card.record.is_empty() else ""
	var out: Dictionary={}
	var built: Dictionary=_scene_of(COLLECTION_CARD,{"Panel_Slot/Label_Card":GradeFx.name_spec(card,"%s (%d)" % [str(card.name),_collection_count(str(entry.category),identity)]),
		"Panel_Slot/Nd_Select":{"visible":index==collection_card},
		"Panel_Slot/Nd_Own":{"visible":_is_owned(str(entry.category),identity)}},out,key)
	if built.get("ok",false):built["picture"]=_card_prefab(built.scene,out,"Panel_Slot/Nd_Card",card,Callable(self,"_choose_collection_card").bind(index))
	return built

func _choose_collection_card(_checked: bool, index: int) -> Dictionary:
	if _dragged() or popup!="collection":return {"ok":true}
	collection_card=index
	collection_open=""
	return _stage()

func _toggle_collection(_checked: bool, id: String) -> Dictionary:
	if _dragged() or popup!="collection":return {"ok":true}
	collection_open="" if collection_open==id else id
	return _stage()

## The member cards of the opened collection; those still missing are dimmed.
func _collection_members(scene: Node2D, out: Dictionary, row: Dictionary) -> Dictionary:
	var specs: Array=[]
	for need: Dictionary in row.requirements:
		var raw: Dictionary=record(str(need.category),str(need.id))
		if not Page.GRADE_MEMBERS.has(str(raw.get("grade",""))):continue
		var spec: Dictionary=_touch_spec(func(_checked: bool) -> void:pass)
		specs.append({"member":str(Page.GRADE_MEMBERS[str(raw.grade)]),"spec":spec,"raw":raw,"met":bool(need.get("met",false))})
	var placed: Dictionary=_fill_list(scene,out,"Panel_Card/ListView",specs,NAN,true)
	if not placed.get("ok",false):return placed
	for index: int in specs.size():
		_prefab_picture(placed.scenes[index],placed.outs[index],specs[index].raw)
		if not specs[index].met:placed.scenes[index].modulate=preload("res://scripts/ui/catalog_card_ownership.gd").UNOWNED_ICON_TINT
	return {"ok":true,"cards":specs.size()}

## --- Reveal (CardChange_Gacha / CardChange_Result) ----------------------------

func _reveal_popup(root: Node2D) -> Dictionary:
	var after: Dictionary=reveal.get("after",{})
	var gacha: bool=popup=="gacha"
	var grade: String=str(after.get("grade",""))
	var spec: Dictionary={}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_popup")}
	spec["Nd_ButtonSet/Btn_Open"]={"activate":Callable(self,"_close_popup")}
	spec["FullFrameType_A/Fx_Img_BG_Particle"]={"exclude":true}
	if gacha:
		for name: String in ["Nd_Skill_Card","Fx_Skill_Screen"]:spec[name]={"exclude":true}
	else:
		spec["Btn_Close"]={"activate":Callable(self,"_close_popup")}
		# The authored sample card (a fixed 영웅 prefab) gives way to the result.
		spec["Nd_Card/Change_Card_A_Legend"]={"exclude":true}
	# The flip shows the light of the clip itself; the grade light is the
	# confirmed card's.
	GradeFx.cell_spec(self,spec,CELL+"/",grade if not gacha else "")
	spec[CELL+"/Text_Card_Name"]=GradeFx.name_spec(after,str(after.get("name","")))
	spec[CELL+"/Btn_Card"]={"activate":Callable(self,"_close_popup")}
	var popup_out: Dictionary={}
	var built: Dictionary=_scene_of(GACHA if gacha else RESULT,spec,popup_out)
	if not built.get("ok",false):return built
	var scene: Node2D=built.scene
	root.add_child(scene)
	var filled: Dictionary={"ok":true,"popup":popup,"pictures":0}
	if _cell_prefab(scene,popup_out,CELL+"/Panel",after):filled.pictures+=1
	if gacha:
		var before: Dictionary=reveal.get("before",{})
		if _cell_prefab(scene,popup_out,"Nd_Card_Before",before):filled.pictures+=1
		filled["clip"]=str(GACHA_CLIPS.get(str(reveal.get("category","")),"CardSet_One"))
		scene.play(str(filled.clip),false)
		var nested: Node2D=GradeFx.project(self,scene,popup_out,CELL)
		if nested!=null:
			var ref: WeakRef=weakref(nested)
			(Engine.get_main_loop() as SceneTree).create_timer(GACHA_REVEAL_FRAMES/60.0).timeout.connect(func() -> void:
				var live: Variant=ref.get_ref()
				if live!=null and is_instance_valid(live):live.play("Fx_Cardname",false))
	else:
		filled["clip"]="CardSet_One"
		scene.play("CardSet_One",false)
		var lit: Dictionary=GradeFx.light(self,scene,popup_out,CELL,grade,true,GradeFx.CONFIRMED_OUTLINE_ALPHA)
		filled["lit"]=bool(lit.get("lit",false))
		if not filled.lit:
			var nested: Node2D=GradeFx.project(self,scene,popup_out,CELL)
			if nested!=null:nested.play("Fx_Cardname",false)
	return filled

## The client card prefab of `card` (Change_Card_A_<grade> with its picture)
## under the node at `suffix`.
func _cell_prefab(scene: Node2D, out: Dictionary, suffix: String, card: Dictionary) -> bool:
	var grade: String=str(card.get("grade",""))
	if not Page.GRADE_MEMBERS.has(grade):return false
	var located: Dictionary=_locate(scene,out,suffix)
	if not located.get("ok",false):return false
	var host: Variant=located.player.source_nodes.get(located.offset)
	if not host is Node2D:return false
	var card_out: Dictionary={}
	var built: Dictionary=_scene_of(str(Page.GRADE_MEMBERS[grade]),_prefab_spec(Callable()),card_out)
	if not built.get("ok",false):return false
	(host as Node2D).add_child(built.scene)
	return _prefab_picture(built.scene,card_out,card.get("record",{}))
