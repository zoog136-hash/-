extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The 오프라인 보상 window (scripts/offline/offline_reward523.gd) from the
## original client's own parts: the 모두 받기 popup of the pass
## (Pass_Popup_Receive_All) with its reward row (one Common_Slot per item) and
## its information list (Pass_List_Pass_Info rows). Nothing is computed or paid
## here: 받기 is the owner's claim(), 닫기 leaves the reward waiting.
const ROOT="UI/Pass/Pass_Popup_Receive_All.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const ROW="UI/Pass/Pass_List_Pass_Info.csb"
const Identity=preload("res://scripts/ui/source523_item_identity.gd")
const Reward=preload("res://scripts/offline/offline_reward523.gd")
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
## Common_Slot: its touch area, background, picture and amount.
const SLOT_NODES: Array=[15728,15316,15012,6880]
const SLOT_SIZE: float=76.0
var _owner: WeakRef
var _named: Dictionary={}

func required_members() -> Array[String]:
	return [ROOT,SLOT,ROW]

func _root_member() -> String:
	return ROOT

func open(parent: Node, owner: RefCounted) -> Dictionary:
	_owner=weakref(owner)
	return open_window(parent)

func reward() -> Dictionary:
	var owner: Object=_owner.get_ref() if _owner!=null else null
	return owner.pending if owner!=null else {}

## The items in the order of their grade, the best first. 다이아 is a balance and
## stands with the experience and the adena.
func items() -> Array:
	var keys: Array=reward().get("items",{}).keys().filter(func(key: String) -> bool:return key!=Reward.DIAMOND)
	keys.sort_custom(func(a: String,b: String) -> bool:
		var left: int=_grade(a)
		var right: int=_grade(b)
		return left>right if left!=right else a<b)
	return keys

static func _grade(key: String) -> int:
	return int(Identity.row(int(key.get_slice(":",0))).get("GradeID",0))

static func duration(seconds: int) -> String:
	@warning_ignore("integer_division")
	var minutes: int=seconds/60
	@warning_ignore("integer_division")
	return "%d시간 %d분" % [minutes/60,minutes%60] if minutes>=60 else "%d분" % minutes

## [title, text] of each information row.
func lines() -> Array:
	var shown: Dictionary=reward()
	if shown.is_empty():return []
	var rows: Array=[]
	var hunted: String=duration(int(shown.seconds))
	if not str(shown.get("stopped","")).is_empty():hunted+=" · "+str(shown.stopped)
	rows.append([str(shown.get("place","")) if not str(shown.get("place","")).is_empty() else "사냥터","사냥 시간 : "+hunted])
	if shown.get("paid",false):
		rows.append(["남은 아이템","가방의 무게와 칸을 비운 뒤 다시 받으세요"])
		return rows
	var earned: String="EXP +%s · 아데나 +%s" % [_number(int(shown.exp)),_number(int(shown.gold))]
	if shown.items.has(Reward.DIAMOND):earned+=" · 다이아 +%s" % _number(int(shown.items[Reward.DIAMOND]))
	rows.append(["획득한 경험치와 재화",earned])
	var spent: Array[String]=[]
	for kind: String in ["hp","ammo","used"]:
		for name: String in shown[kind]:spent.append("%s %s개" % [name.get_slice(" · 원본#",0),_number(int(shown[kind][name]))])
	if int(shown.get("blessing",0))>0:spent.append("아인하사드의 축복 %s" % _number(int(shown.blessing)))
	# Two to a line: the row's text has one line.
	if spent.is_empty():spent.append("없음")
	for index: int in range(0,spent.size(),2):rows.append(["사용한 것" if index==0 else "",", ".join(spent.slice(index,index+2))])
	return rows

func _spec() -> Dictionary:
	var some: bool=not items().is_empty()
	return {
		"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true},
		"Nd/Label_Title":{"role":"source_text","text":"오프라인 보상"},
		"Nd_Item/Label_Title":{"role":"source_text","text":"획득 아이템"},
		"Nd_Item/Label_Non":{"role":"source_text","text":"획득한 아이템이 없습니다.","visible":not some},
		"Nd_Pass_Info/Label_Title":{"role":"source_text","text":"사냥 정보 (게임을 끄기 전 10분의 자동 사냥 기준)"},
		"Nd_Pass_Info/Label_Non":{"visible":false},
		"Label_Notice":{"visible":false},
		"Btn_Cancel":{"title":"닫기","activate":Callable(self,"_close_requested")},
		"Btn_Yes":{"title":"받기","activate":Callable(self,"_claim")},
	}

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var keys: Array=items()
	if not keys.is_empty():
		var filled: Dictionary=_fill_list(root,out,"Nd_Item/ListView",keys.map(_slot),NAN,true)
		if not filled.get("ok",false):return filled
		for index: int in keys.size():
			var at: Dictionary=_locate(filled.scenes[index],filled.outs[index],"Sp_IconSample")
			var key: String=keys[index]
			if at.get("ok",false):_show_item_icon(at.player,at.offset,SourceImages.describe_item_class(int(key.get_slice(":",0)),Reward.display_name(key)))
	var rows: Array=[]
	for line: Array in lines():
		rows.append({"member":ROW,"spec":{"Label_Pass":{"role":"source_text","text":str(line[0])},"Panel/Label":{"role":"source_text","text":str(line[1])}}})
	return _fill_list(root,out,"Nd_Pass_Info/ListView",rows)

func _slot(key: String) -> Dictionary:
	var amount: int=int(reward().items[key])
	return {"member":SLOT,"spec":{"Btn":{"activate":_open_item_info.bind(int(key.get_slice(":",0)))},
		"Sp_IconSample":{"role":"source_asset_slot","visible":false},
		"Text_Amount":{"role":"source_text","text":_number(amount),"visible":amount>1}}}

func _bind_indexed(source: String, key: String, chain: Array, rules: Dictionary, out: Dictionary, list_key: String) -> Dictionary:
	if source!=SLOT:return super._bind_indexed(source,key,chain,rules,out,list_key)
	var tree: Dictionary=_read_stage_tree(source)
	var scope: Array[int]=[]
	var bindings: Dictionary={}
	for offset: int in SLOT_NODES:_walk(Scene._node_at_offset(tree,offset),source,key,chain,rules,scope,bindings,[15012],out,list_key)
	return {"scope":scope,"bindings":bindings}

func _row_geometry(row_member: String) -> Dictionary:
	if row_member!=SLOT:return super._row_geometry(row_member)
	return {"size":Vector2(SLOT_SIZE,SLOT_SIZE),"origin":Vector2(-SLOT_SIZE,-SLOT_SIZE)*0.5}

func _claim() -> Dictionary:
	var owner: Object=_owner.get_ref() if _owner!=null else null
	if owner==null:
		close()
		return _fail("source_offline_reward_owner_gone")
	var result: Dictionary=owner.claim()
	_message(str(result.message))
	if owner.pending.is_empty():close()
	else:refresh()
	return result
