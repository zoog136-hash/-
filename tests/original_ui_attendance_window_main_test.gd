extends SceneTree
## The original 523 출석체크 window (source_main_attendance_window.gd) over
## the existing attendance feature (unconfirmed523 events_domain).
## Pack-free: with a fake runtime, opening receives exactly what the feature
## offers (next daily first, then 누적 rewards; one execute each, stop at the
## first refusal), names Einasad amounts without an item picture, and the
## HUD routes the 출석체크 menu cell (original MainMenuUIButtons 106, row 2
## column 2) to the window. With --source523-pack (actual Main): the menu
## opens AttendanceScene, the 35 daily days of AttendanceVersion 8 mount as
## five Attendance_SlotSet rows and the four 누적 goals of version 18 as
## Attendance_List_SlotBig rows, opening receives today's reward once (the
## existing claim saves it), a second open the same day receives nothing,
## and the next 05:00 KST day receives the next one.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_attendance_window.gd")
var checks: int=0
var failures: Array[String]=[]

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ATTENDANCE_WINDOW_FAIL: ",label)

## The full-screen Btn_Close lies behind the two lists: a finger that drags
## from a gap between the cells scrolls the list, a tap still closes.
func close_on_tap_only(window: Object) -> void:
	var list: Dictionary=window._locate(window._scene,window._out,WINDOW.D+"Nd_Slot/ListView")
	var node: Node2D=list.player.source_nodes[list.offset]
	var area: Control=node.find_child("OriginalSourceInput",true,false)
	var content: Node2D=node.get_meta("source_list_content")
	# The left edge of the 600 wide list is no cell (Attendance_SlotSet).
	var to_screen: Transform2D=root.get_final_transform()*area.get_global_transform_with_canvas()
	var from: Vector2=to_screen*Vector2(3.0,area.size.y*0.75)
	var before: float=content.position.y
	await finger(from,[Vector2(0,-40),Vector2(0,-60),Vector2(0,-60)])
	check(window.is_open() and content.position.y<before-20.0,"a drag from a gap scrolls the days and leaves the window open (%.0f -> %.0f)" % [before,content.position.y])
	var outside: Vector2=to_screen*Vector2(-150.0,area.size.y*0.5)
	await finger(outside,[Vector2(0,-80)])
	check(window.is_open(),"a drag beside the lists does not close the window")
	await finger(outside,[])
	check(not window.is_open(),"a tap beside the lists closes it")

func finger(from: Vector2, moves: Array) -> void:
	var at: Vector2=from
	var down:=InputEventScreenTouch.new();down.index=0;down.pressed=true;down.position=at
	Input.parse_input_event(down)
	for i: int in range(2):await process_frame
	for move: Vector2 in moves:
		at+=move
		var drag:=InputEventScreenDrag.new();drag.index=0;drag.position=at;drag.relative=move
		Input.parse_input_event(drag)
		await process_frame
	var up:=InputEventScreenTouch.new();up.index=0;up.pressed=false;up.position=at
	Input.parse_input_event(up)
	for i: int in range(3):await process_frame

func _initialize() -> void:
	_run.call_deferred()

class FakeRuntime extends RefCounted:
	var state: Dictionary={"revision":0}
	var rows: Array=[]
	var executed: Array=[]
	var refuse_index: int=-1
	func attendance_rows() -> Dictionary:
		return {"ok":true,"rows":rows.duplicate(true),"counts":{"8:39:KR":_count()},"revision":int(state.revision)}
	func _count() -> int:
		var count: int=0
		for row: Dictionary in rows:
			if int(row.type_id)==1 and bool(row.claimed):count+=1
		return count
	func fingerprint() -> String:
		return "fp"
	func execute(key: String, request: Dictionary, revision: int, expected: String) -> Dictionary:
		executed.append([key,request.duplicate(true),revision,expected])
		if int(request.index)==refuse_index:return {"ok":false,"error":"거절"}
		for row: Dictionary in rows:
			if int(row.version_id)==int(request.version_id) and int(row.index)==int(request.index):row.claimed=true
		# The existing rules: one daily per day; the stack goal of 1 opens now.
		for row: Dictionary in rows:
			row.reason="오늘 출석을 이미 수령했습니다." if int(row.type_id)==1 and not bool(row.claimed) else row.reason
			if int(row.type_id)==2 and _count()>=int(row.goal) and not bool(row.claimed):row.reason=""
		state.revision=int(state.revision)+1
		return {"ok":true}

class FakeWorld extends Node:
	var unconfirmed523: FakeRuntime

class FakeHud extends Node:
	var messages: Array[String]=[]
	func show_message(text: String) -> void:
		messages.append(text)

static func _entry(type_id: int, index: int, goal: int, reward_type: int, item: int, amount: int, summary: String, reason: String) -> Dictionary:
	return {"version_id":8 if type_id==1 else 18,"type_id":type_id,"version":39,"key":"%d:39:KR" % (8 if type_id==1 else 18),"index":index,"goal":goal,
		"reward_id":index,"reward_type":reward_type,"item_class_id":item,"amount":amount,"summary":summary,"claimed":false,"reason":reason,
		"request":{"action":"attendance_claim","version_id":8 if type_id==1 else 18,"index":index}}

func _pack_free() -> void:
	var world:=FakeWorld.new()
	world.unconfirmed523=FakeRuntime.new()
	world.unconfirmed523.rows=[_entry(1,1,0,5,0,0,"TWILIGHT 축복 충전 400",""),_entry(1,2,0,2,369132,1,"상자 ×1","앞선 출석 보상부터 수령하세요."),
		_entry(2,1,1,2,369122,1,"뽑기권 ×1","누적 출석 1회 필요"),_entry(2,2,5,2,369122,1,"뽑기권 ×1","누적 출석 5회 필요")]
	var hud:=FakeHud.new()
	world.add_child(hud)
	root.add_child(world)
	var window=WINDOW.new()
	window._hud=weakref(hud)
	check(window._read().get("ok",false),"the window reads the runtime's attendance rows")
	var names: Array=window._receive_offered()
	var executed: Array=world.unconfirmed523.executed
	check(executed.size()==2 and executed[0][1]=={"action":"attendance_claim","version_id":8,"index":1} and executed[1][1]=={"action":"attendance_claim","version_id":18,"index":1},
		"opening receives the next daily reward first, then the 누적 reward its count reached: "+str(executed))
	check(executed.all(func(call: Array) -> bool: return call[0]=="events" and call[3]=="fp"),"every receipt goes through runtime.execute(\"events\") with the live revision and fingerprint")
	check(names==["아인하사드의 축복 +400","뽑기권 ×1"],"the received rewards are named for the player: "+str(names))
	check(window._receive_offered().is_empty() and executed.size()==2,"nothing more is offered the same day")
	check(WINDOW._amount_text(world.unconfirmed523.rows[0])=="400" and WINDOW._amount_text(world.unconfirmed523.rows[1])=="1","an Einasad slot shows its amount, an item slot its count")
	var named: Dictionary=window._tooltip(world.unconfirmed523.rows[0])
	check(named.get("named",false) and hud.messages[-1]=="1일차 출석 보상 · 아인하사드의 축복 +400","an Einasad slot tap names the reward (no item picture): "+str(hud.messages))
	# A refusal stops the loop (no second request after it).
	var refusing:=FakeRuntime.new()
	refusing.rows=[_entry(1,1,0,2,369132,1,"상자 ×1","")]
	refusing.refuse_index=1
	world.unconfirmed523=refusing
	check(window._read().get("ok",false) and window._receive_offered().is_empty() and refusing.executed.size()==1 and hud.messages[-1]=="거절","a refused receipt stops and shows the feature's own reason")
	var spec: Dictionary=window._spec()
	check(spec.get(WINDOW.A+"Nd_Tab",{}).get("exclude",false) and spec.get(WINDOW.A+"Nd_Attendance/Attendance_Tab_Promotion",{}).get("exclude",false) and spec.get(WINDOW.D+"Nd_BonusInfo",{}).get("exclude",false),
		"the promotion tabs and the weekly special purchase are left out")
	check(str(spec.get(WINDOW.D+"Nd_Reward_Daily/Attendance_Slot/Text_Amount",{}).get("text",""))=="미해석","일일 출석 완료 보상 has no identified table row: 미해석")
	# Release (phone) screens: the unresolved section is left out, no 미해석.
	var flags=load("res://scripts/boot/build_flags.gd")
	flags.release_screens_preview=true
	var release: Dictionary=window._spec()
	flags.release_screens_preview=false
	check(release.get(WINDOW.D+"Nd_Reward_Daily",{}).get("exclude",false) and not str(release).contains("미해석"),"release screens leave 일일 출석 완료 보상 out and show no 미해석")
	check(release.get(WINDOW.D+"Label_Event",{}).get("text","")==WINDOW.DELIVERY_NOTICE and not spec.has(WINDOW.D+"Label_Event"),"and its notice does not explain the section left out")
	world.queue_free()
	var hud_text: String=FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(hud_text.contains("\"source_dungeons\",\"attendance\",") and hud_text.contains("\"attendance\": open_attendance()") and hud_text.contains("_open_original_feature(\"attendance\")"),
		"the 출석체크 menu cell (MainMenuUIButtons 106: row 2, column 2) opens the original window")
	var tiles: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_menu_tiles.gd")
	check(tiles.contains("\"attendance\":\"UI/CsbFile/MainMenu/MainMenu_Attendance.csb\""),"the menu cell uses the original MainMenu_Attendance tile")

func _attendance(runtime: Object) -> Dictionary:
	var listed: Dictionary=runtime.attendance_rows()
	var daily: Array=listed.get("rows",[]).filter(func(row: Dictionary) -> bool: return int(row.type_id)==1)
	return {"listed":listed,"daily":daily,"claimed":daily.filter(func(row: Dictionary) -> bool: return bool(row.claimed)).size()}

func _run() -> void:
	_pack_free()
	var ran: bool=false
	# The pack run (--source523-pack) must mount the window; an installed
	# definitions ZIP without the original UI pack only skips the Main part.
	var required: bool=Array(OS.get_cmdline_user_args()).any(func(value: String) -> bool: return value.begins_with("--source523-pack="))
	if PRESENCE.definitions():
		var world: Node=load("res://Main.tscn").instantiate()
		root.add_child(world)
		check(QA.enter_game(world),"actual Main entry")
		await QA.wait_for_aden_source(self,world)
		world.save_timer=-100000
		var hud: Node=world.hud
		var controller: Object=hud.original_main_ui_controller
		var runtime: Object=world.unconfirmed523
		if controller==null and not required:
			world.queue_free()
			await process_frame
			print("ATTENDANCE_WINDOW_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":false},false,"original 출석체크 window on actual Main")))
			quit(0 if failures.is_empty() else 1)
			return
		var before: Dictionary=_attendance(runtime)
		check(before.listed.get("ok",false) and before.daily.size()==35 and before.daily.map(func(row: Dictionary) -> int: return int(row.index))==range(1,36),
			"AttendanceVersion 8 lists its 35 KR1 days in order: "+str(before.listed.get("error","")))
		var offered: bool=before.daily.any(func(row: Dictionary) -> bool: return not bool(row.claimed) and str(row.reason).is_empty())
		hud.open_attendance()
		for i: int in range(3):await process_frame
		var window: Object=controller.feature_window("attendance") if controller!=null else null
		ran=window!=null and window.is_open()
		check(ran,"the 출석체크 menu opens the original AttendanceScene: "+str(hud.original_main_ui_status.get("attendance_window",{})).left(300))
		if ran:
			var filled: Dictionary=window.last_result.get("filled",{})
			check(int(filled.get("days",0))==35 and int(filled.get("day_rows",0))==5 and int(filled.get("goals",0))==4,"35 days in five Attendance_SlotSet rows and four 누적 goals: "+str(filled))
			# Every day and goal has a picture: items their own, 아인하사드
			# days the Einasad currency icon (Item/BlessPoint.png).
			check(int(filled.get("pictures",0))==39,"every reward shows a picture (35 days + 4 goals): "+str(filled.get("pictures",0)))
			var blessing: Array=before.daily.filter(func(row: Dictionary) -> bool: return int(row.reward_type)==5)
			check(not blessing.is_empty() and blessing.all(func(row: Dictionary) -> bool: return int(row.icon_asset_id)==3773),"아인하사드 days use the Einasad currency icon (AssetView 3773)")
			var after: Dictionary=_attendance(runtime)
			check(after.claimed==before.claimed+(1 if offered else 0),"opening receives today's daily reward once (%d -> %d)" % [before.claimed,after.claimed])
			check(int(filled.get("count",-1))==int(after.listed.counts.get("8:39:KR",-2)),"Text_StackDay is the feature's daily count")
			window.close()
			check(bool(window.last_release.get("released",false)),"closing returns the window's page leases and cache growth: "+str(window.last_release))
			hud.open_attendance()
			for i: int in range(2):await process_frame
			check(_attendance(runtime).claimed==after.claimed and window.received.is_empty(),"a second open the same day receives nothing")
			await close_on_tap_only(window)
			window.close()
			if after.claimed<35:
				# One day after the later of now and the last saved claim (a
				# shared profile may already hold a claim dated tomorrow).
				runtime.test_now=maxi(int(Time.get_unix_time_from_system()),int(runtime.state.domains.get("events",{}).get("latest_at",0)))+86400
				hud.open_attendance()
				for i: int in range(2):await process_frame
				var next: Dictionary=_attendance(runtime)
				check(next.claimed==after.claimed+1 and not window.received.is_empty(),"the next 05:00 KST day receives the next reward (%d -> %d)" % [after.claimed,next.claimed])
				window.close()
				runtime.test_now=0
			hud.call("_close_workspace")
		world.queue_free()
		await process_frame
	print("ATTENDANCE_WINDOW_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":ran},ran,"original 출석체크 window on actual Main")))
	quit(0 if failures.is_empty() else 1)
