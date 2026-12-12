extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 우편 window (PostScene / Post_All, 우편 tab Post_Tab_Post)
## over the offline mailbox (world.unconfirmed523, domain "mailbox":
## mailbox_rows / execute mail_claim, mail_claim_all; the runtime applies the
## mail's rewards to the bag and removes the mail in the same save).
## - Nd_List/ListView: one Post_List_Item per mail, newest first (title,
##   From. sender, 받 기). Its ListView_PostSlot shows the mail's rewards as
##   Common_Slot (original item picture and amount; a tap opens the item
##   information). Only the rows in view are built (virtual list).
## - Btn_Confirm 모두 받기 receives every mail; Nd_Notice "받은 편지가 없습니다."
##   when the mailbox is empty; Label_PostAmount counts the stored mails.
## Left out (online only): the 쪽지 / 쪽지 보내기 tabs, reading, reply,
## follow, delete, block and report (Nd_Read), the 선택 받기 popup. The
## validity line (Text_Post_Day) has no original rule here: 미해석.
const ROOT="UI/PostScene.csb"
const ROW="UI/Post/Post_List_Item.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const Choices=preload("res://scripts/ui/patch523_reward_choice.gd")
const BUILD_FLAGS=preload("res://scripts/boot/build_flags.gd")
const P="Post_All_Layout/"
const T="Post_All_Layout/Tab_Post/"
## Common_Slot nodes left out (badges and states no rule here sets).
const SLOT_EXCLUDED: Array[String]=["Nd_Grace","Nd_Properties","Nd_Properties_Smelt","Nd_Lock","Nd_Wrong","Sp_Center","Sp_Left_Top","Sp_Left_Middle","Sp_Right_Top","Sp_Left_Bottom","Label_Center","Sp_Random","Sp_Choice","Sp_Infinity","Sp_Check","Img_Enchant","Sp_Pause","Btn_Probability","Btn_Detail","Nd_Collected","Sp_Select"]
const Images=preload("res://scripts/ui/source523_image_assets.gd")
var _mails: Array=[]
var _revision: int=-1
## Pictures drawn by the last build (tests).
var pictures: int=0

func required_members() -> Array[String]:
	return [ROOT,"UI/Post/Post_All.csb","UI/Post/Post_Tab_Post.csb",ROW,SLOT]

func _root_member() -> String:
	return ROOT

## PostScene is laid out on the 1200x675 design frame.
func _root_position() -> Vector2:
	return Vector2.ZERO

func _runtime() -> Object:
	var owner: Object=world()
	return owner.get("unconfirmed523") if owner!=null else null

func _read() -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null or not runtime.has_method("mailbox_rows"):return _fail("source_post_window_runtime_unavailable")
	var listed: Dictionary=runtime.mailbox_rows()
	if not listed.get("ok",false):return {"ok":false,"handled":false,"code":"source_post_window_rows_unavailable","error":str(listed.get("error",""))}
	_mails=listed.get("mails",[])
	_revision=int(listed.get("revision",-1))
	return {"ok":true}

func open(parent: Node) -> Dictionary:
	var read: Dictionary=_read()
	if not read.get("ok",false):return read
	if not is_open():_cache.remember(_pack)
	return open_window(parent)

## Closing returns what the window added to the shared UI caches.
var _cache=preload("res://scripts/ui/original_ui/source_window_cache_floor.gd").new()
var last_release: Dictionary={}
func close() -> void:
	var was_open: bool=is_open()
	super.close()
	if was_open:last_release=_cache.release(_pack)

## --- Spec -----------------------------------------------------------------------

func _spec() -> Dictionary:
	var spec: Dictionary={}
	spec[P+"FullFrameType_A/Img_bg1"]={"role":"consume"}
	# The decorative fire particle is left out (no per-frame emitter cost).
	spec[P+"FullFrameType_A/Fx_Img_BG_Particle"]={"exclude":true}
	spec[P+"Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec[P+"Nd_Post_Tab/Btn_All_On"]={"visible":true}
	spec[P+"Nd_Post_Tab/Btn_All_Off"]={"visible":false}
	for name: String in ["Btn_Note_On","Btn_Note_Off","Btn_Send_On","Btn_Send_Off","Sprite_New_Note","Sprite_New_Send"]:spec[P+"Nd_Post_Tab/"+name]={"exclude":true}
	spec[P+"Nd_Post_Tab/Sprite_New_All"]={"visible":false}
	spec[P+"Tab_Post"]={"visible":true}
	spec[P+"Tab_Note"]={"exclude":true}
	spec[P+"Tab_Send"]={"exclude":true}
	spec[T+"Nd_Read"]={"exclude":true}
	var any: bool=not _mails.is_empty()
	spec[T+"Nd_List/Btn_Confirm"]={"activate":Callable(self,"_claim_all").bind(_revision),"displaystate":any}
	spec[T+"Nd_List/Btn_Confirm/Normal"]={"visible":any}
	spec[T+"Nd_List/Btn_Confirm/Disabled"]={"visible":not any}
	spec[T+"Nd_List/Nd_Notice"]={"visible":not any}
	spec[T+"Label_PostAmount"]={"role":"source_text","text":"남은 우편 %d개" % _mails.size()}
	return spec

## --- Fill -----------------------------------------------------------------------

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	pictures=0
	if _mails.is_empty():return {"ok":true,"mails":0,"mounted":0}
	var rows: Array=[]
	for mail: Dictionary in _mails:
		rows.append({"member":ROW,"mail":mail,"spec":{
			"Nd_Bg/Text_Post_Title":{"role":"source_text","text":str(mail.get("title",""))},
			"Nd_Bg/Text_Post_From":{"role":"source_text","text":"From. "+str(mail.get("from",""))},
			# No original validity rule here: developer builds mark it 미해석,
			# release builds leave the line out.
			"Nd_Bg/Text_Post_Day":{"role":"source_text","text":"미해석"} if BUILD_FLAGS.developer_ui() else {"exclude":true},
			"Nd_Bg/Btn_Post_Direct":{"activate":Callable(self,"_claim").bind(int(mail.get("id",0)),_revision)},
			"Nd_Bg/Btn_Post_Select":{"exclude":true}}})
	var listed: Dictionary=_virtual_list(root,out,T+"Nd_List/ListView",rows,_row_geometry(ROW).size,_build_row)
	if not listed.get("ok",false):return listed
	return {"ok":true,"mails":rows.size(),"mounted":int(listed.get("mounted",0)),"pictures":int(listed.get("pictures",0))}

func _build_row(row: Dictionary, key: String) -> Dictionary:
	var row_out: Dictionary={}
	var built: Dictionary=_scene_of(ROW,row.spec,row_out,key)
	if not built.get("ok",false):return built
	var scene: Node2D=built.scene
	# The reward slots' own horizontal list hands vertical drags to the mails.
	scene.set_meta(ROW_LIST_META,key)
	var rewards: Array=row.mail.get("rewards",[])
	var slots: Array=[]
	for reward: Dictionary in rewards:
		var spec: Dictionary={}
		spec["Sp_IconSample"]={"role":"source_asset_slot","visible":false}
		for name: String in SLOT_EXCLUDED:spec[name]={"exclude":true}
		var amount: int=int(reward.get("amount",0))
		spec["Text_Amount"]={"role":"source_text","text":_number(amount),"visible":true}
		spec["Btn"]={"activate":Callable(self,"_reward_info").bind(reward.duplicate(true))}
		slots.append({"member":SLOT,"spec":spec})
	var drawn: int=0
	var placed: Dictionary=_fill_list(scene,row_out,"ListView_PostSlot",slots,NAN,true,1,"post_slots:%d" % int(row.mail.get("id",0)))
	if not placed.get("ok",false):
		scene.free()
		return placed
	for index: int in range(slots.size()):
		var reward: Dictionary=rewards[index]
		var located: Dictionary=_locate(placed.scenes[index],placed.outs[index],"Sp_IconSample")
		if not located.get("ok",false):continue
		var info: Dictionary={}
		if str(reward.get("kind",""))=="item" and int(reward.get("id",0))>0:
			info=Choices.describe_choice_icon(int(reward.id),"")
		else:
			var asset: int=reward_asset(_runtime().source,reward)
			if asset>0:info=Images.resolve_asset(asset)
		if not info.is_empty() and _show_item_icon(located.player,located.offset,info):drawn+=1
	pictures+=drawn
	return {"ok":true,"scene":scene,"origin":_row_geometry(ROW).origin,"slots":slots.size(),"pictures":drawn}

## Only mounted slots ask for an icon. Use the installed Reward, Currency
## and Icon tables, never a path or asset ID from a saved message. As in
## attendance, Einasad uses Currency 174 only when its identity matches.
static func reward_asset(source: Object, reward: Dictionary) -> int:
	var kind: String=str(reward.get("kind",""))
	var expected: int=int({"experience":1,"blessing":5,"currency":6}.get(kind,0))
	if expected==0 or source==null or not source.has_method("row"):return 0
	var icon: int=0
	var original: int=int(reward.get("source_reward_id",0))
	if original>0:
		var record: Dictionary=source.row("Reward",original)
		if int(record.get("RewardTypeID",0))==expected:
			icon=int(record.get("RewardIconID",0))
	if icon<=0 and kind!="experience":
		var currency: int=174 if kind=="blessing" else int(reward.get("id",0))
		if currency<=0:return 0
		var record: Dictionary=source.row("Currency",currency)
		if kind=="blessing" and str(record.get("Name",""))!="Einasad":return 0
		icon=int(record.get("IconID",0))
	return int(source.row("Icon",icon).get("AssetID",0)) if icon>0 else 0

## --- Actions --------------------------------------------------------------------

static func reward_label(reward: Dictionary) -> String:
	match str(reward.get("kind","")):
		"blessing":return "아인하사드의 축복 +%s" % _number(int(reward.get("amount",0)))
		"experience":return "경험치 +%s" % _number(int(reward.get("amount",0)))
		"currency":return ("아데나 " if int(reward.get("id",0))==1 else "재화 ")+"×"+_number(int(reward.get("amount",0)))
	return ""

func _reward_info(reward: Dictionary) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if str(reward.get("kind",""))=="item" and int(reward.get("id",0))>0:return _open_item_info(int(reward.id))
	_message(reward_label(reward))
	return {"ok":true,"named":true}

func _claim(mail_id: int, shown_revision: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	return _execute({"action":"mail_claim","mail_id":mail_id},"우편을 받았습니다",shown_revision)

func _claim_all(shown_revision: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if _mails.is_empty():
		_message("받은 편지가 없습니다.")
		return {"ok":false}
	return _execute({"action":"mail_claim_all"},"우편을 모두 받았습니다",shown_revision)

## The runtime repeats every check, applies the rewards to the bag, removes
## the mail(s) and saves; the window then shows the stored mails again.
func _execute(request: Dictionary, success: String, shown_revision: int) -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null:return _fail("source_post_window_runtime_unavailable")
	if not is_open() or shown_revision<0 or shown_revision!=_revision:return _fail("source_post_expired")
	# execute compares the displayed revision before touching the bag. A new
	# delivery must be shown first, especially for the all-mail operation.
	var result: Dictionary=runtime.execute("mailbox",request,shown_revision,str(runtime.fingerprint()))
	_notify(result,success)
	var refreshed: Dictionary=_read()
	if not refreshed.get("ok",false):
		close()
	elif is_open():_stage()
	return result
