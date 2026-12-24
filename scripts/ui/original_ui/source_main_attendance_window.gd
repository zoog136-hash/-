extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 출석체크 window (AttendanceScene / Attendance_All with
## Attendance_Tab_Daily) over the existing attendance feature
## (world.unconfirmed523, domain "events": attendance_rows / execute
## attendance_claim, which checks the 05:00 KST day, the claim order and the
## server row, grants and saves). No attendance rule lives here.
## - Opening the window receives what the existing feature offers now: the
##   next daily reward (one per day) and every 누적 reward whose goal is met,
##   each through runtime.execute("events", ...). The original has no receive
##   button: its own notice says "보상은 소지품으로 즉시 지급됩니다." (rewards
##   go straight to the bag, not to the mailbox).
## - Nd_Slot/ListView: AttendanceVersion 8 (Daily) as Attendance_SlotSet rows
##   of seven Attendance_Slot (Text_day, the reward's original item picture
##   and amount, Nd_Complete once received). Button_Tooltip opens the item
##   information; an 아인하사드 reward names its amount and shows the
##   Einasad currency icon (its reward row has no icon of its own).
## - Nd_Reward: AttendanceVersion 18 (Stack) as Attendance_List_SlotBig rows
##   (goal days, picture, amount, Nd_Complete); Text_StackDay is the daily
##   attendance count the existing feature keeps.
## Left out (no offline equivalent / no original rule here): the promotion
## tabs (server-limited events), the weekly special bonus purchase
## (Nd_BonusInfo, ListView_Bonus, AttendanceWeeklyBonus MarketPurchase), the
## period label. Nd_Reward_Daily (일일 출석 완료 보상) has no identified
## table row: it is shown as 미해석 and grants nothing.
const ROOT="UI/AttendanceScene.csb"
const SET_ROW="UI/Attendance/Attendance_SlotSet.csb"
const STACK_ROW="UI/Attendance/Attendance_List_SlotBig.csb"
const SLOT="UI/Attendance/Attendance_Slot.csb"
const Choices=preload("res://scripts/ui/patch523_reward_choice.gd")
const BUILD_FLAGS=preload("res://scripts/boot/build_flags.gd")
const IMAGES=preload("res://scripts/ui/source523_image_assets.gd")
const A="Attendance_All_Layout/"
const D="Attendance_All_Layout/Nd_Attendance/Attendance_Tab_Daily/Nd_Daily/"
## AttendanceType.ID: Daily, Stack.
const DAILY: int=1
const STACK: int=2
const PER_ROW: int=7
## Einasad (RewardType 5) rewards: no item picture, the amount is named.
const EINASAD: int=5
## First line of Label_Event.
const DELIVERY_NOTICE="보상은 소지품으로 즉시 지급됩니다."
var _rows: Array=[]
var _counts: Dictionary={}
## Rewards received by the last open (tests; the HUD message names them).
var received: Array=[]

func required_members() -> Array[String]:
	return [ROOT,"UI/Attendance/Attendance_All.csb","UI/Attendance/Attendance_Tab_Daily.csb",SET_ROW,STACK_ROW,SLOT,"UI/Attendance/Attendance_SlotBig.csb"]

func _root_member() -> String:
	return ROOT

## AttendanceScene is laid out on the 1200x675 design frame.
func _root_position() -> Vector2:
	return Vector2.ZERO

func _runtime() -> Object:
	var owner: Object=world()
	return owner.get("unconfirmed523") if owner!=null else null

func _read() -> Dictionary:
	var runtime: Object=_runtime()
	if runtime==null or not runtime.has_method("attendance_rows"):return _fail("source_attendance_window_runtime_unavailable")
	var listed: Dictionary=runtime.attendance_rows()
	if not listed.get("ok",false):return {"ok":false,"handled":false,"code":"source_attendance_window_rows_unavailable","error":str(listed.get("error",""))}
	_rows=listed.get("rows",[])
	_counts=listed.get("counts",{})
	return {"ok":true}

func open(parent: Node) -> Dictionary:
	var read: Dictionary=_read()
	if not read.get("ok",false):return read
	if _of_type(DAILY).is_empty():return _fail("source_attendance_window_daily_rows_missing")
	received=_receive_offered()
	if not is_open():_cache.remember(_pack)
	var opened: Dictionary=open_window(parent)
	if opened.get("handled",false):opened["clip"]=_play_start()
	var given: Array=received.filter(func(name: String) -> bool:return name!=ENDED)
	if not received.is_empty():_message("출석 보상을 받았습니다 · "+", ".join(given) if not given.is_empty() else ENDED)
	return opened

## Attendance_Tab_Daily authors its labels transparent until its opening
## clip Fx_Start (frames 5-60) fades them in. Play it once and hold its last
## frame; the decorative Fx_Loop (75-200) is not repeated (no per-frame cost
## while the window stays open).
func _play_start() -> String:
	for key: String in _out:
		if not key.ends_with("/Attendance_Tab_Daily"):continue
		var entry: Dictionary=_out[key]
		var projected: Dictionary=_scene.project_player((entry.chain as Array)+[int(entry.offset)])
		if not projected.get("ok",false):return ""
		return "Fx_Start" if projected.player.play("Fx_Start",false).get("ok",false) else ""
	return ""

## Closing returns what the window added to the shared UI caches.
var _cache=preload("res://scripts/ui/original_ui/source_window_cache_floor.gd").new()
var last_release: Dictionary={}
func close() -> void:
	var was_open: bool=is_open()
	super.close()
	if was_open:last_release=_cache.release(_pack)

## Every claim the existing feature offers now, oldest first: the next daily
## reward, then 누적 rewards whose goal the new count reached. Each one is a
## separate execute (its own checks and save); a refusal stops the loop.
func _receive_offered() -> Array:
	var names: Array=[]
	var runtime: Object=_runtime()
	for _guard: int in range(8):
		var offered: Dictionary=_next_offered()
		if offered.is_empty():break
		var result: Dictionary=runtime.execute("events",offered.request.duplicate(true),int(runtime.state.get("revision",-1)),str(runtime.fingerprint()))
		if not result.get("ok",false):
			_message(str(result.get("error","출석 보상을 받을 수 없습니다")))
			break
		names.append(_reward_label(offered))
		if not _read().get("ok",false):break
	return names

func _next_offered() -> Dictionary:
	for type_id: int in [DAILY,STACK]:
		for entry: Dictionary in _of_type(type_id):
			if not bool(entry.get("claimed",false)) and str(entry.get("reason","x")).is_empty():return entry
	return {}

func _of_type(type_id: int) -> Array:
	return _rows.filter(func(entry: Dictionary) -> bool: return int(entry.get("type_id",0))==type_id)

func _daily_count() -> int:
	for entry: Dictionary in _of_type(DAILY):return int(_counts.get(str(entry.key),0))
	return 0

## A day whose reward item was removed or has expired: only the count moves.
const ENDED="출석했습니다 · 오늘 보상은 지급이 끝난 아이템입니다"
static func _reward_label(entry: Dictionary) -> String:
	if not str(entry.get("ended","")).is_empty():return ENDED
	return str(entry.get("summary","")).replace("TWILIGHT 축복 충전","아인하사드의 축복 +").replace("+ ","+")

static func _amount_text(entry: Dictionary) -> String:
	if int(entry.get("reward_type",0))==EINASAD and int(entry.get("amount",0))==0:
		var words: PackedStringArray=str(entry.get("summary","")).split(" ")
		return words[-1] if not words.is_empty() and words[-1].is_valid_int() else ""
	return _number(int(entry.get("amount",0)))

## --- Spec -----------------------------------------------------------------------

func _spec() -> Dictionary:
	var spec: Dictionary={}
	spec[A+"Black_BG"]={"role":"consume"}
	# Daily attendance only: the daily-only title instead of the tab bars.
	spec[A+"Nd_Tab"]={"exclude":true}
	spec[A+"Nd_Tab_Max"]={"exclude":true}
	spec[A+"Nd_DailyTitle"]={"visible":true}
	spec[A+"Nd_Attendance/Attendance_Tab_Promotion"]={"exclude":true}
	spec[D+"Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec[D+"Nd_BonusInfo"]={"exclude":true}
	spec[D+"Label_Date"]={"exclude":true}
	spec[D+"Nd_Slot/ListView_Bonus"]={"exclude":true}
	spec[D+"Nd_Slot/ListView"]={"visible":true}
	spec[D+"Nd_Reward/Label_Count/Text_StackDay"]={"role":"source_text","text":str(_daily_count())}
	# 일일 출석 완료 보상 has no identified table row. Release builds leave
	# the section out (no developer wording on player screens); developer
	# builds show it marked 미해석 for verification.
	if not BUILD_FLAGS.developer_ui():
		spec[D+"Nd_Reward_Daily"]={"exclude":true}
		# Its notice's second line explains the section left out.
		spec[D+"Label_Event"]={"role":"source_text","text":DELIVERY_NOTICE}
		return spec
	var unresolved: String=D+"Nd_Reward_Daily/Attendance_Slot/"
	spec[unresolved+"Sp_IconSample"]={"visible":false}
	spec[unresolved+"Text_day"]={"visible":false}
	spec[unresolved+"Text_Amount"]={"role":"source_text","text":"미해석"}
	spec[unresolved+"Nd_Complete"]={"visible":false}
	spec[unresolved+"Button_Tooltip"]={"activate":Callable(self,"_message_tap").bind("일일 출석 완료 보상 · 원본 표 근거 미해석")}
	return spec

static func _slot_spec(spec: Dictionary, p: String, entry: Dictionary, day: bool) -> void:
	spec[p+"Sp_IconSample"]={"role":"source_asset_slot","visible":false}
	if day:spec[p+"Text_day"]={"role":"source_text","text":"%02d" % int(entry.get("index",0))}
	var amount: String=_amount_text(entry)
	spec[p+"Text_Amount"]={"role":"source_text","text":amount,"visible":not amount.is_empty()}
	spec[p+"Nd_Complete"]={"visible":bool(entry.get("claimed",false))}

func _empty_slot_spec(spec: Dictionary, p: String) -> void:
	for name: String in ["Sp_IconSample","Text_day","Text_Amount","Nd_Complete","Button_Tooltip","Sp_BG"]:spec[p+name]={"visible":false}

## --- Fill -----------------------------------------------------------------------

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var daily: Array=_of_type(DAILY)
	var sets: Array=[]
	for start: int in range(0,daily.size(),PER_ROW):
		var spec: Dictionary={}
		for slot: int in range(PER_ROW):
			var p: String="Panel/Attendance_Slot_%d/" % (slot+1)
			if start+slot>=daily.size():
				_empty_slot_spec(spec,p)
				continue
			var entry: Dictionary=daily[start+slot]
			_slot_spec(spec,p,entry,true)
			spec[p+"Button_Tooltip"]={"activate":Callable(self,"_tooltip").bind(entry)}
		sets.append({"member":SET_ROW,"spec":spec})
	var placed: Dictionary=_fill_list(root,out,D+"Nd_Slot/ListView",sets)
	if not placed.get("ok",false):return placed
	var pictures: int=0
	for row: int in range(sets.size()):
		for slot: int in range(PER_ROW):
			if row*PER_ROW+slot<daily.size():pictures+=_picture(placed.scenes[row],placed.outs[row],"Attendance_Slot_%d/Sp_IconSample" % (slot+1),daily[row*PER_ROW+slot])
	var stack: Array=_of_type(STACK)
	var goals: Array=[]
	for entry: Dictionary in stack:
		var spec: Dictionary={}
		var p: String="Panel/Attendance_SlotBig/"
		_slot_spec(spec,p,entry,false)
		spec[p+"Text_StackDays"]={"role":"source_text","text":"%d 일" % int(entry.get("goal",0))}
		spec[p+"Button_Tooltip"]={"activate":Callable(self,"_tooltip").bind(entry)}
		goals.append({"member":STACK_ROW,"spec":spec})
	var stacked: Dictionary=_fill_list(root,out,D+"Nd_Reward/ListView",goals,NAN,true) if not goals.is_empty() else {"ok":true,"scenes":[],"outs":[]}
	if not stacked.get("ok",false):return stacked
	for index: int in range(goals.size()):pictures+=_picture(stacked.scenes[index],stacked.outs[index],"Attendance_SlotBig/Sp_IconSample",stack[index])
	# The full-screen Btn_Close lies behind the two lists.
	var close: Dictionary=_locate(root,out,D+"Btn_Close")
	if close.get("ok",false):Router.close_behind_lists(close.player.source_nodes[close.offset].get_meta("source_button"),root)
	return {"ok":true,"days":daily.size(),"day_rows":sets.size(),"goals":goals.size(),"pictures":pictures,"count":_daily_count(),
		"claimed_days":daily.filter(func(entry: Dictionary) -> bool: return bool(entry.get("claimed",false))).size(),"received":received.duplicate()}

## An item reward's item picture; otherwise the reward's original icon
## (events_domain._reward_icon_asset: the 아인하사드 blessing shows the
## Einasad currency icon).
func _picture(scene: Node2D, out: Dictionary, suffix: String, entry: Dictionary) -> int:
	var item: int=int(entry.get("item_class_id",0))
	var info: Dictionary={}
	if item>0:info=Choices.describe_choice_icon(item,str(entry.get("summary","")))
	elif int(entry.get("icon_asset_id",0))>0:
		var resolved: Dictionary=IMAGES.resolve_asset(int(entry.icon_asset_id))
		if resolved.get("ok",false) and resolved.get("texture") is Texture2D:info=resolved
	if info.is_empty():return 0
	var located: Dictionary=_locate(scene,out,suffix)
	if not located.get("ok",false):return 0
	return 1 if _show_item_icon(located.player,located.offset,info) else 0

## --- Actions --------------------------------------------------------------------

func _tooltip(entry: Dictionary) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var item: int=int(entry.get("item_class_id",0))
	if item>0:return _open_item_info(item)
	var when: String="%d일차" % int(entry.get("index",0)) if int(entry.get("type_id",0))==DAILY else "누적 %d일" % int(entry.get("goal",0))
	_message("%s 출석 보상 · %s" % [when,_reward_label(entry)])
	return {"ok":true,"named":true}

func _message_tap(text: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	_message(text)
	return {"ok":true}
