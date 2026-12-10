extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 우편 window (PostScene / Post_All, ui51) over the offline
## 우편함 (사용자 결정 2026-12-10: attendance and pass rewards are mailed and
## received here; unconfirmed523 events_domain mailbox, its own validated
## state and transactional save).
## - 우편 tab (Post_Tab_Post): one Post_List_Item per mail (title = what it
##   is, From = 출석 / 패스, the rewards it holds), 받기 receives that mail and
##   모두 받기 (Btn_Confirm) every mail, through runtime.execute("events",
##   mail_claim / mail_claim_all), which applies the rewards and saves.
## - Label_PostAmount: 남은 우편 N개; Nd_Notice when the box is empty.
## Left out (online only, no TWILIGHT feature): the 쪽지 / 쪽지 보내기 tabs,
## the read page (Nd_Read: sender, reply, follow, report), 선택 받기 and the
## mail expiry (a mailed reward here does not expire).
const ROOT="UI/Post/Post_All.csb"
const TAB="UI/Post/Post_Tab_Post.csb"
const ROW="UI/Post/Post_List_Item.csb"
const FROM: Dictionary={"attendance":"출석","pass":"패스"}

func required_members() -> Array[String]:
	return [ROOT,TAB,ROW]

func _root_member() -> String:
	return ROOT

func _runtime() -> Object:
	var owner: Object=world()
	return owner.get("unconfirmed523") if owner!=null else null

func _events() -> Object:
	var runtime: Object=_runtime()
	var domains: Variant=runtime.get("domains") if runtime!=null else null
	return domains.get("events") if domains is Dictionary else null

## The mails, oldest first ([] when the content archive is not installed).
func mails() -> Array:
	var runtime: Object=_runtime()
	var events: Object=_events()
	if runtime==null or events==null or not events.has_method("mailbox"):return []
	var state: Variant=runtime.get("state")
	var domain_state: Variant=state.get("domains",{}).get("events",{}) if state is Dictionary else {}
	return events.mailbox(domain_state) if domain_state is Dictionary else []

func open(parent: Node) -> Dictionary:
	if _events()==null:return _fail("source_post_window_runtime_unavailable")
	return open_window(parent)

func _spec() -> Dictionary:
	var box: Array=mails()
	var spec: Dictionary={}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec["Nd_Post_Tab/Btn_All_On"]={"visible":true}
	for name: String in ["Btn_All_Off","Btn_Note_On","Btn_Note_Off","Btn_Send_On","Btn_Send_Off","Sprite_New_All","Sprite_New_Note","Sprite_New_Send"]:
		spec["Nd_Post_Tab/"+name]={"exclude":true}
	spec["Tab_Post"]={"visible":true}
	for name: String in ["Tab_Note","Tab_Send"]:spec[name]={"exclude":true}
	spec["Nd_Read"]={"exclude":true}
	spec["Label_PostAmount"]={"role":"source_text","text":"남은 우편 %d개" % box.size()}
	spec["Nd_List/Nd_Notice"]={"visible":box.is_empty()}
	spec["Nd_List/Btn_Confirm"]={"activate":Callable(self,"_receive_all"),"displaystate":not box.is_empty()}
	spec["Btn_Confirm/Normal"]={"visible":not box.is_empty()}
	spec["Btn_Confirm/Disabled"]={"visible":box.is_empty()}
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var rows: Array=[]
	for mail: Dictionary in mails():
		var id: String=str(mail.get("id",""))
		rows.append({"member":ROW,"spec":{
			"Nd_Bg/Text_Post_Title":{"role":"source_text","text":"%s · %s" % [str(mail.get("label","")),reward_text(mail.get("rewards",[]))]},
			"Nd_Bg/Text_Post_From":{"role":"source_text","text":str(FROM.get(str(mail.get("source","")),""))},
			"Nd_Bg/Text_Post_Day":{"visible":false},
			"Nd_Bg/Btn_Post_Direct":{"activate":Callable(self,"_receive").bind(id)},
			"Nd_Bg/Btn_Post_Select":{"exclude":true},
			"Panel/ListView_PostSlot":{"exclude":true}}})
	var placed: Dictionary=_fill_list(root,out,"Nd_List/ListView",rows)
	if not placed.get("ok",false):return placed
	return {"ok":true,"mails":rows.size()}

## What a mail holds, in the player's words (item names from the catalog).
func reward_text(rewards: Variant) -> String:
	var parts: PackedStringArray=[]
	var owner: Object=world()
	for reward: Variant in rewards if rewards is Array else []:
		if not reward is Dictionary:continue
		var amount: int=int(reward.get("amount",0))
		match str(reward.get("kind","")):
			"item":
				var record: Dictionary=owner.call("_catalog_item_from_source_id","m523:item:%d" % int(reward.get("id",0))) if owner!=null and owner.has_method("_catalog_item_from_source_id") else {}
				var name: String=str(record.get("name","")).get_slice(" · 원본#",0)
				parts.append("%s %s개" % [name if not name.is_empty() else "아이템", _number(amount)])
			"currency":parts.append(("아데나 %s" if int(reward.get("id",0))==1 else "재화 %s") % _number(amount))
			"blessing":parts.append("아인하사드의 축복 %s" % _number(amount))
			"experience":parts.append("경험치 %s" % _number(amount))
			"bonus":parts.append("패스 보너스 효과")
			_:parts.append("보상")
	return ", ".join(parts)

## --- Actions -----------------------------------------------------------------

func _receive(id: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	return _execute({"action":"mail_claim","mail_id":id})

func _receive_all() -> Dictionary:
	if mails().is_empty():
		_message("받을 우편이 없습니다.")
		return {"ok":false}
	return _execute({"action":"mail_claim_all"})

func _execute(request: Dictionary) -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null:return _fail("source_post_window_runtime_unavailable")
	var done: Variant=runtime.call("execute","events",request)
	var result: Dictionary=done if done is Dictionary else {"ok":false}
	_message("우편을 받았습니다." if result.get("ok",false) else str(result.get("error","우편을 받을 수 없습니다.")))
	if is_open():_stage()
	return result
