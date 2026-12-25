extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## PVPBook_Popup_OpponentInfo over the PVP북: the detail of one PvP record as it
## was kept at the kill (ai_user_state.gd "detail"). What a record does not know
## shows the original "-".
## - 복수 is the button of the 복수 요청 tab (pvp_revenge.gd): the same record,
##   price, count, confirmation and refusals. Live on an open death record.
## - 조롱 opens PVPBook_Popup_Mockery. Live for 12 hours on a kill record.
## - 복수 요청 and 적대 요청 need other people: they keep their original disabled
##   look. 수배 and 공유 are authored hidden and stay so.
## - The six item slots stay out: a PvP death takes no item in this game, and
##   the scene has no text there for "-".
const MESSAGES=preload("res://scripts/ai_users/pvp_messages.gd")
const SOURCE=preload("res://scripts/ai_users/pvp_message_source523.gd")
const STATE=preload("res://scripts/ai_users/ai_user_state.gd")
const Mockery=preload("res://scripts/ui/original_ui/source_main_pvp_mockery_popup.gd")
const NOTICE=preload("res://scripts/ui/original_ui/source_pvp_notice.gd")
const ROOT="UI/PVPBookScene.csb"
const MEMBER="UI/PVPBook/PVPBook_Popup_OpponentInfo.csb"
const ROW="UI/PVPBook/PVPBook_Popup_OpponentTextSet.csb"
const O="PVPBook_Popup_OpponentInfo_Layout/OpponentInfo/"
const ACTION=O+"Nd_Action/"
const LOSER=O+"Nd_Loser/"
## The end of the clip Common_Popup_on (source_main_pvp_message_option.gd).
const SHOWN_FRAME=155.0
const NONE=[19932,"-"]
const Z=160
var record: Dictionary={}
var _book: WeakRef
var _bound: Dictionary={}
var _mockery: RefCounted

static func offered(pack: RefCounted) -> bool:
	return [ROOT,MEMBER,ROW].all(func(member: String) -> bool:return pack.manifest.get("scenes",{}).has(member))

func required_members() -> Array[String]:
	return [ROOT,MEMBER,ROW]

func _root_member() -> String:
	return ROOT

func _root_position() -> Vector2:
	return Vector2.ZERO

func open(parent: Node, book: RefCounted, entry: Dictionary) -> Dictionary:
	_book=weakref(book)
	record=entry
	var opened: Dictionary=open_window(parent)
	if opened.get("ok",false):_scene.z_index=Z
	return opened

func close() -> void:
	if _mockery!=null:_mockery.close()
	super.close()
	_bound={}
	var book: Object=_book.get_ref() if _book!=null else null
	if book!=null:book.cover_window()

func mockery_is_open() -> bool:
	return _mockery!=null and _mockery.is_open()

func _users() -> Object:
	return world().ai_users

static func none() -> String:
	return SOURCE.words(NONE[0],NONE[1])

func _name_of(id: String) -> String:
	if id==STATE.PLAYER:return _users().messages.player_name()
	if id==str(record.id):return str(record.name) if not str(record.name).is_empty() else none()
	return str(_users().state.member(id).get("name",none()))

## [[구분, 이름, 대미지, 점수]]; an old record knows only who killed whom.
func rows() -> Array:
	var kill: String=SOURCE.words(13411,"처치")
	var help: String=SOURCE.words(13421,"도움")
	var known: Array=record.get(STATE.MESSAGES.DETAIL,{}).get("a",[])
	if known.is_empty():
		match str(record.kind):
			"kill":return [[kill,_name_of(STATE.PLAYER),none(),none()]]
			"death":return [[kill,_name_of(str(record.id)),none(),none()]]
		return [[kill,none(),none(),none()],[help,_name_of(STATE.PLAYER),none(),none()]]
	var shown: Array=[]
	for index: int in known.size():
		var numbers: Array=known[index].slice(1).map(func(value: int) -> String:return str(value) if value>=0 else none())
		shown.append([kill if index==0 else help,_name_of(str(known[index][0]))]+numbers)
	return shown

static func percent(value: int) -> String:
	return "-%.1f%%" % (value/10.0)

## The open death record behind this one, or {}: the book row is a copy.
func _revenge() -> Dictionary:
	if str(record.kind)!="death":return {}
	var state: Object=_users().state
	var live: Dictionary=state.revenge_record(str(record.id),int(record.at))
	return live if not live.is_empty() and state.revenge_used(live)<state.revenge_costs().size() and state.state.roster.has(live.id) else {}

func _seconds_left() -> int:
	if str(record.kind)=="kill":return _users().messages.seconds_left(record)
	var age: int=_users().state.now()-int(record.at)
	return maxi(0,int(STATE.rule("revenge","window_seconds",43200))-age) if age>=0 else 0

func _time_text() -> String:
	var left: int=_seconds_left()
	if left<=0:return SOURCE.words(12961,"추가 대응 시간 만료")
	return SOURCE.words(12951,"추가 대응 가능 시간: {0}",["%02d시간 %02d분 %02d초" % [left/3600,(left/60)%60,left%60]])

func _spec() -> Dictionary:
	var spec: Dictionary={}
	for name: String in ["PVPBook_All_Layout","PVPBook_Popup_Ranking_Layout","Black_BG_0","PVPBook_Popup_MessageBox_Layout","PVPBook_Popup_MessageOption_Layout"]:spec[name]={"exclude":true}
	spec["Black_BG"]={"role":"consume"}
	spec[O+"Btn_Close"]={"activate":Callable(self,"_close_tap")}
	var detail: Dictionary=record.get(STATE.MESSAGES.DETAIL,{})
	var death: bool=str(record.kind)=="death"
	spec[LOSER+"Label_Attacker_0"]={"role":"source_text","text":_name_of(STATE.PLAYER if death else str(record.id))}
	spec[LOSER+"Desc/Text_Volume_1"]={"role":"source_text","text":percent(int(detail.x)) if detail.has("x") else none()}
	spec[LOSER+"Desc/Txt_Loss"]={"role":"source_text","visible":detail.has("e"),"text":SOURCE.words(43442,"추가 손실 {0:.1f}%").replace("{0:.1f}","%.1f" % (int(detail.get("e",0))/10.0))}
	spec[LOSER+"Desc/Txt_Defense"]={"exclude":true}
	spec[LOSER+"Desc/Fx_Karma"]={"exclude":true}
	for slot: int in range(1,7):spec[LOSER+"ItemInfo/Inventory_Slot%02d" % slot]={"exclude":true}
	spec[ACTION+"Label_Attacker_0_0_0"]={"role":"source_text","text":_time_text(),"visible":str(record.kind)!="help"}
	for name: String in ["Btn_Wanted","Btn_Facebook","Nd_Message"]:spec[ACTION+name]={"exclude":true}
	for name: String in ["Btn_RevengeHelp","Btn_Clan_Enemy"]:_button_spec(spec,name,false,Callable())
	var live: Dictionary=_revenge()
	_button_spec(spec,"Btn_Revenge",not live.is_empty(),Callable(self,"_revenge_tap"))
	var costs: Array=STATE.revenge_costs()
	var used: int=STATE.revenge_used(live if not live.is_empty() else record)
	var price: Dictionary=SOURCE.cost(false)
	_button_spec(spec,"Btn_Ridicule",str(record.kind)=="kill" and _seconds_left()>0 and not price.is_empty(),Callable(self,"_mockery_tap"))
	for face: String in ["Normal","Disabled"]:
		spec[ACTION+"Btn_Revenge/%s/Label_Volume" % face]={"role":"source_text","text":str(costs[mini(used,costs.size()-1)])}
		spec[ACTION+"Btn_Revenge/%s/Label_Count" % face]={"role":"source_text","text":"%d/%d" % [used,costs.size()]}
		spec[ACTION+"Btn_Ridicule/%s/Label_Volume" % face]={"role":"source_text","text":str(price.get("adena",none()))}
	return spec

static func _button_spec(spec: Dictionary, name: String, on: bool, activate: Callable) -> void:
	spec[ACTION+name]={"displaystate":on}
	if activate.is_valid():spec[ACTION+name]["activate"]=activate
	spec[ACTION+name+"/Normal"]={"visible":on}
	spec[ACTION+name+"/Disabled"]={"visible":not on}

func _build_stage() -> Dictionary:
	var result: Dictionary=super._build_stage()
	if result.get("ok",false):_bound=_spec()
	return result

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	root.seek_frame(SHOWN_FRAME)
	var listed: Array=[]
	for row: Array in rows():
		var spec: Dictionary={}
		for index: int in range(4):spec["Panel/Text_%d" % index]={"role":"source_text","text":row[index]}
		listed.append({"member":ROW,"spec":spec})
	var filled: Dictionary=_fill_list(root,out,O+"Nd_Attacker/ListView_0",listed)
	NOTICE.settle_names(root)
	return filled

## Once a second from the book: the time and what it allows.
func tick() -> void:
	if not is_open():return
	var next: Dictionary=_spec()
	_apply_changed_bindings(_scene,_out,_bound,next)
	_bound=next
	if mockery_is_open():_mockery.tick()

## --- Actions --------------------------------------------------------------------

func _close_tap() -> Dictionary:
	if mockery_is_open():return _ignore()
	close()
	return {"ok":true}

func _revenge_tap() -> Dictionary:
	var book: Object=_book.get_ref()
	if mockery_is_open() or book==null:return _ignore()
	if _revenge().is_empty():return _ignore()
	return book._revenge_tap({"id":str(record.id),"at":int(record.at)})

func _mockery_tap() -> Dictionary:
	if mockery_is_open() or str(record.kind)!="kill":return _ignore()
	if _users().messages.seconds_left(record)<=0:
		_message(MESSAGES.words(MESSAGES.LATE))
		return {"ok":true,"refused":true}
	if _mockery==null:
		var popup: RefCounted=Mockery.new()
		if not popup.configure(_pack,hud()).get("ok",false):return _ignore()
		_mockery=popup
	return _book.get_ref()._over(_mockery.open(_parent.get_ref(),_book.get_ref(),record))
