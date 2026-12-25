extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## 상대방 조롱 (PVPBook_Popup_Mockery): the 일반 조롱 for 아데나 and the 서버 전체
## 조롱 for 다이아. No scene places it: it stands in the middle of the design
## frame over the dark layer of PVPBookScene (TWILIGHT 추정). A price the player
## cannot pay has the scene's own red Disabled face; a touch then says why. So
## does the 전체 조롱 while there is no 조롱 text for the chat it promises.
## Either button asks first and names the price (source_main_awakening_review.gd).
## The scene draws 아데나 under both prices; the 전체 조롱 row costs 다이아, so
## that icon is the original 다이아 picture.
const MESSAGES=preload("res://scripts/ai_users/pvp_messages.gd")
const SOURCE=preload("res://scripts/ai_users/pvp_message_source523.gd")
const REVIEW=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
const MATERIAL=preload("res://scripts/ui/original_ui/source_material.gd")
const NOTICE=preload("res://scripts/ui/original_ui/source_pvp_notice.gd")
const ROOT="UI/PVPBookScene.csb"
const MEMBER="UI/PVPBook/PVPBook_Popup_Mockery.csb"
const GEM={"path":"Com_Icn_Gem.png","plistFile":"UI_Resource/Atlas_Common.plist","resourceType":1}
const SIDES=[["Nd_Normal/","Btn_Mockery",false],["Nd_Global/","Btn_GlobalMockery",true]]
## The 다이아 looks as wide as the coin it replaces (0.8 of 32 px): its picture
## holds 1/1.6 of it, the rest is glow. The 0.6 of the detail popup's own
## 다이아 prices is the same size; so is the 던전 일정 window's.
const GEM_PX=32.0*0.8*1.6
const Z=161
var record: Dictionary={}
var _book: WeakRef
var _popup: Node2D
var _popup_out: Dictionary={}
var _bound: Dictionary={}

func required_members() -> Array[String]:
	return [ROOT,MEMBER]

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

func _messages() -> RefCounted:
	return world().ai_users.messages

func _spec() -> Dictionary:
	var spec: Dictionary={"Black_BG_0":{"role":"consume"}}
	for name: String in ["PVPBook_All_Layout","Black_BG","PVPBook_Popup_Ranking_Layout","PVPBook_Popup_OpponentInfo_Layout","PVPBook_Popup_MessageBox_Layout","PVPBook_Popup_MessageOption_Layout"]:spec[name]={"exclude":true}
	return spec

func _affordable(global_mockery: bool) -> bool:
	var price: Dictionary=SOURCE.cost(global_mockery)
	return not price.is_empty() and int(world().gold)>=int(price.adena) and int(world().inventory.get(MESSAGES.TELEPORT.DIAMOND,0))>=int(price.gems)

func _popup_spec() -> Dictionary:
	var owner: RefCounted=_messages()
	var line: String=owner.kill_line(owner.player_name(),str(record.name))
	var said: String=str(owner.message(owner.service().PLAYER,2).get("text",""))
	var spec: Dictionary={"Image_2":{"exclude":true},"Bg/Bg":{"role":"consume"},"Label_Title":{"input":_title_input},"Button":{"activate":Callable(self,"_cancel")},
		"Nd_Global/Label_Message_Chat":{"role":"source_text","text":owner.chat_name(str(record.name))+said,"visible":not said.is_empty()}}
	for side: Array in SIDES:
		var price: Dictionary=SOURCE.cost(side[2])
		var on: bool=_affordable(side[2]) and (not side[2] or owner.can_chat(str(record.name)))
		var button: String=side[0]+side[1]
		spec[side[0]+"Label_Message"]={"role":"source_text","text":line}
		spec[button]={"displaystate":on,"activate":_ask.bind(side[2])}
		for face: String in ["Normal","Disabled"]:
			spec[button+"/"+face]={"visible":on==(face=="Normal")}
			if side[2]:spec[button+"/%s/Sp_Icon" % face]={"visible":false}
			spec[button+"/%s/Text_Volume" % face]={"role":"source_text","text":str(int(price.get("adena",0))+int(price.get("gems",0)))}
	return spec

func _fill(root: Node2D, _out_keys: Dictionary) -> Dictionary:
	_popup_out={}
	_bound=_popup_spec()
	var built: Dictionary=_scene_of(MEMBER,_bound,_popup_out)
	if not built.get("ok",false):return built
	_popup=built.scene
	_popup.position=Vector2(600.0,-337.5)
	root.add_child(_popup)
	NOTICE.settle_names(_popup)
	for face: String in ["Normal","Disabled"]:_gem_icon("Nd_Global/Btn_GlobalMockery/%s/Sp_Icon" % face)
	return {"ok":true}

## Beside the authored coin, which stays hidden; without the picture the price
## stands alone.
func _gem_icon(path: String) -> void:
	var located: Dictionary=_locate(_popup,_popup_out,path)
	var texture: Texture2D=_pack.texture(GEM,true)
	if not located.get("ok",false) or texture==null:return
	var coin: Node2D=located.player.source_nodes[located.offset]
	var gem:=Sprite2D.new()
	gem.name="PvpMockeryGem"
	gem.texture=texture
	gem.material=MATERIAL.original_default(texture)
	gem.position=coin.position
	gem.scale=Vector2.ONE*(GEM_PX/maxf(texture.get_width(),texture.get_height()))
	coin.add_sibling(gem)

## The title is authored with a touch that does nothing.
func _title_input(_event: InputEvent) -> void:
	pass

func tick() -> void:
	if not is_open():return
	var next: Dictionary=_popup_spec()
	_apply_changed_bindings(_popup,_popup_out,_bound,next)
	_bound=next

func _cancel() -> Dictionary:
	close()
	return {"ok":true}

## A 조롱 that can be sent asks first, with its price, in the game's shared
## confirmation as the 복수 does; nothing is paid before its 확인.
func _ask(global_mockery: bool) -> Dictionary:
	var offer: Dictionary=_messages().quote(str(record.id),int(record.at),global_mockery)
	if not offer.ok:
		_message(offer.reason)
		tick()
		return {"ok":true,"sent":false,"refused":offer.reason}
	REVIEW.request(hud(),SOURCE.words(20573,"상대방 조롱"),MESSAGES.question(global_mockery,offer.cost),"확인",_send.bind(str(record.id),int(record.at),global_mockery,int(offer.cost)))
	return {"ok":true,"sent":false,"asked":true}

## The confirmation gives its answer once, and only while this popup still
## shows the record it asked about. An accepted 조롱 closes the popup and the
## PVP북, as a 복수 does: the banner and the message are on the field.
func _send(_count: int, id: String, at: int, global_mockery: bool, cost: int) -> void:
	if not is_open() or str(record.id)!=id or int(record.at)!=at:return
	var result: Dictionary=_messages().mock(id,at,global_mockery,cost)
	if not result.ok:
		_message(result.reason)
		tick()
		return
	var book: Object=_book.get_ref()
	close()
	if book!=null and book.is_open():book._close_requested()
