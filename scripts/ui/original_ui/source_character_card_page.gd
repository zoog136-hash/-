extends RefCounted
## CharacterInfo_EquipSlotSet_D, the equipment window's card page: Nd_Basic
## holds the worn 변신 / 마법인형 / 성물, Btn_Swap plays the member's own
## Add_On / Basic_On clips to and from Nd_Add, the extra summon slot (slot
## index 11). The game's owners keep every rule, message and save: this page
## only opens the category's card window and asks for a release.
const Extra=preload("res://scripts/ui/original_ui/source_character_extra_page.gd")
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const ChangeWindow=preload("res://scripts/ui/original_ui/source_main_change_window.gd")
const GradeFx=preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
const Cards=preload("res://scripts/card_draw_fusion.gd")
const Doll=preload("res://scripts/cards/native_doll_subslot.gd")
const Relic=preload("res://scripts/cards/native_relic_subslot.gd")
const MEMBER: String=Extra.CARDS.member
const EMPTY="UI/Change/Change_Card_A_Empty.csb"
const EMPTY_PLUS=192
const PANEL=288
## Img_TitleDeco_L: flipX about its own anchor (0,0.5), a Cocos widget's mirror.
const TITLE_DECO_L=25792
const SWAP=21552
const HELP_BUTTON=9776
const HELP=420
const HELP_TITLE=2084
const HELP_LIST=480
const HELP_TEXT=532
## Slot nodes: Label_Name, Label_Notice, Nd_Card, Btn_Clear, Btn_Info.
const SLOTS: Array[Dictionary]=[
	{"category":"변신","extra":false,"name":20512,"notice":20104,"card":19884,"clear":19024,"info":18156},
	{"category":"마법인형","extra":false,"name":17288,"notice":16928,"card":16708,"clear":15588,"info":14720},
	{"category":"성물","extra":false,"name":14152,"notice":13792,"card":13572,"clear":12424,"info":11556},
	{"category":"마법인형","extra":true,"name":9284,"notice":8924,"card":8704,"clear":7584,"info":6716},
	{"category":"성물","extra":true,"name":6148,"notice":5788,"card":5568,"clear":4448,"info":3580}]
## Fx_CardSelect is authored hidden and nothing in the data shows it here.
const SELECT_FX: Array[int]=[17852,16448,13284,8444,5308]
## UIStaticTextData_Korean CHARACTERINFO_EQUIPSLOTSET_D\PANEL: the client's
## final texts where they differ from the member's own.
const NOTICE="카드를 등록해 주세요."
const HELP_TITLE_KR="마법인형/성물 추가 소환 도움말"
const HELP_KR="1. 기존 슬롯에 등록되어 있는 마법인형/성물과\n   동일하거나 등급이 같은 마법인형/성물은\n   등록할 수 없습니다.\n\n2. 추가 마법인형/성물은 해당 마법인형/성물이\n   가지고 있는 고유한 능력치만 적용됩니다.\n\n   적용 불가 옵션 (마법인형)\n   - 경험치 획득량 증가\n   - 무게 보너스\n   - 축복 소모량 감소\n\n   적용 불가 옵션 (성물)\n   - 경험치 획득량 증가\n   - 스킬 쿨타임 감소\n   - 스킬 레벨 증가"
var page: Node2D
## Nd_Add is the side shown (kept while the window is closed for a pick).
var adding: bool=false
var _hud: WeakRef
var _source: RefCounted
var _pack: RefCounted
var _faces: RefCounted
var _shown: Array[String]=[]

func mount(pack: RefCounted, hud: Object, pages: Node2D, index: int) -> bool:
	close()
	_hud=weakref(hud)
	_pack=pack
	var path: String=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	if path.is_empty():return false
	if _source==null:
		var source:=Extra.new()
		if not source.select(pack,path,Extra.CARDS):return false
		var faces:=ChangeWindow.new()
		if not faces.configure(pack,hud).get("ok",false) or not pack.manifest.get("scenes",{}).has(EMPTY):return false
		_source=source
		_faces=faces
	var tree: Dictionary=_source.scene(MEMBER).get("nodeTree",{})
	var scope: Array[int]=[]
	ChangeWindow._collect(tree,scope)
	for offset: int in SELECT_FX:scope.erase(offset)
	var bindings: Dictionary={HELP:{"visible":false},SWAP:{"role":"button","activate":_swap},HELP_BUTTON:{"role":"button","activate":_show_help.bind(true)},
		HELP_LIST:{"role":"source_list","row_offsets":[HELP_TEXT]},HELP_TITLE:{"role":"source_text","text":HELP_TITLE_KR},HELP_TEXT:{"role":"source_text","text":HELP_KR}}
	for i: int in SLOTS.size():
		bindings[SLOTS[i].name]={"role":"source_text","text":"","visible":false}
		bindings[SLOTS[i].notice]={"role":"static_source_text","visible":true}
		bindings[SLOTS[i].card]={"role":"project","bindings":{}}
		bindings[SLOTS[i].clear]={"role":"button","activate":_clear.bind(i)}
		bindings[SLOTS[i].info]={"role":"button","activate":_info.bind(i)}
	ChangeWindow._consume_subtree(tree,bindings,scope)
	var next:=Scene.new()
	var result: Dictionary=next.configure_nodes(_source,MEMBER,scope,bindings)
	if result.get("ok",false):result=pages.register_original_page(next,PANEL,index)
	if not result.get("ok",false):
		next.free()
		return false
	page=next
	var deco: Node2D=page.source_nodes[TITLE_DECO_L]
	var line: Control=deco.get_meta("source_image")
	line.scale.x=1.0
	line.position.x=0.0
	deco.scale.x=-1.0
	if adding:page.seek_frame(20.0)
	refresh()
	return true

func close() -> void:
	page=null
	_shown.clear()

## Reads five card ids; only a slot whose card changed is drawn again.
func refresh() -> void:
	if not is_instance_valid(page):return
	var ids: Array[String]=[]
	for slot: Dictionary in SLOTS:ids.append(_card_id(slot))
	if ids==_shown:return
	var previous: Array[String]=_shown
	_shown=ids
	for i: int in SLOTS.size():
		if previous.is_empty() or previous[i]!=ids[i]:_show_card(i)

func _show_card(index: int) -> void:
	var slot: Dictionary=SLOTS[index]
	var record: Dictionary=_record(slot,_shown[index])
	page.set_bound_visible(slot.name,not record.is_empty())
	page.set_bound_visible(slot.notice,record.is_empty())
	if not record.is_empty():
		page.set_bound_text(slot.name,str(record.get("name","")))
		page.set_bound_color(slot.name,GradeFx.name_rgb(record))
	var place: Node2D=page.source_nodes[slot.card]
	for child: Node in place.get_children():
		if not child.has_meta("source_card_slot"):continue
		place.remove_child(child)
		child.queue_free()
	var card: Node2D
	if record.is_empty():
		card=Scene.new()
		var scope: Array[int]=[]
		ChangeWindow._collect(_pack.scene(EMPTY).get("nodeTree",{}),scope)
		var bindings: Dictionary={EMPTY_PLUS:{"role":"button","activate":_pick.bind(index)}}
		ChangeWindow._consume_subtree(_pack.scene(EMPTY).get("nodeTree",{}),bindings,scope)
		if not card.configure_nodes(_pack,EMPTY,scope,bindings).get("ok",false):
			card.free()
			return
	else:
		var face: Dictionary=_faces.card_face(slot.category,record,_card_tapped.bind(index))
		if not face.get("ok",false):return
		card=face.scene
	card.set_meta("source_card_slot",index)
	place.add_child(card)

func _card_id(slot: Dictionary) -> String:
	if slot.extra:
		var runtime: Object=_runtime()
		return str(runtime.progress.get(Relic.FIELD if slot.category=="성물" else Doll.FIELD,"")) if runtime!=null else ""
	var worn: Variant=_host().get("character_state").get("equipped",{}).get(slot.category,{})
	return Cards.card_id(worn) if worn is Dictionary and not worn.is_empty() else ""

func _record(slot: Dictionary, id: String) -> Dictionary:
	if id.is_empty():return {}
	if not slot.extra:return _host().get("character_state").equipped[slot.category]
	return _runtime().core.catalog.get(slot.category,{}).get(id,{})

func _host() -> Object:
	return _hud.get_ref()

func _runtime() -> Object:
	return _host().get_parent().get("option_awakening")

func _notice(text: String) -> Dictionary:
	_host().call("show_message",text)
	return {"ok":true,"notice":text}

## The original text of a locked extra slot, "" for a usable slot.
func _locked(slot: Dictionary) -> String:
	if not slot.extra:return ""
	var runtime: Object=_runtime()
	var relic: bool=slot.category=="성물"
	var state: Dictionary=runtime.relic_subslot_view(false) if relic else runtime.subslot_view(false)
	if state.get("unlocked",false):return ""
	return Relic.LOCKED if relic else Doll.locked_text(runtime.progress)

func _card_tapped(_checked: bool, index: int) -> Dictionary:
	var place: Node2D=page.source_nodes[SLOTS[index].card]
	for child: Node in place.get_children():
		if child.has_meta("source_change_card"):child.set_bound_selected_state(ChangeWindow.CARD_NODES[child.get_meta("source_change_card").member].check,false)
	return _pick(index)

## The category's card window: this slot's card first, or one to put in it.
func _pick(index: int) -> Dictionary:
	var slot: Dictionary=SLOTS[index]
	var locked: String=_locked(slot)
	if not locked.is_empty():return _notice(locked)
	_host().call("open_card_slot",slot.category,slot.extra)
	return {"ok":true,"opened":slot.category,"extra":slot.extra}

func _info(index: int) -> Dictionary:
	return _notice(NOTICE) if _shown[index].is_empty() and _locked(SLOTS[index]).is_empty() else _pick(index)

func _clear(index: int) -> Dictionary:
	var slot: Dictionary=SLOTS[index]
	if _shown[index].is_empty():
		var locked: String=_locked(slot)
		return _notice(NOTICE if locked.is_empty() else locked)
	if not slot.extra:_host().emit_signal("catalog_equip_requested",slot.category,{})
	else:_host().emit_signal("secondary_relic_requested" if slot.category=="성물" else "secondary_doll_requested","")
	refresh()
	return {"ok":true,"release_requested":slot.category,"extra":slot.extra}

func _swap() -> Dictionary:
	adding=not adding
	_show_help(false)
	return page.play("Add_On" if adding else "Basic_On",false)

func _show_help(value: bool) -> Dictionary:
	return page.set_bound_visible(HELP,value)

func help_is_open() -> bool:
	return is_instance_valid(page) and page.source_nodes[HELP].is_visible_in_tree()

func close_help() -> void:
	_show_help(false)
