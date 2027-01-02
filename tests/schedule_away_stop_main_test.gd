extends "res://tests/schedule_adena_spend_main_test.gd"
## 사용자 결정 2027-01-02: coming back to the app after a time away that was
## settled (오프라인 보상) stops a running 스케줄 before it goes home, buys or pays
## for a ground, and shows the reward. Actual Main, original pack: potions or
## dungeon hours used up, an empty reward, a route of the settings screen, a
## short switch, a visit in town, AUTO without a schedule, and real frames.
const KEPT: Array[String]=["presets","buy_list","buy","buy_first","deposit","sell","save_life_percent","keep_on_death","restore"]
var told_lines: Array=[]

## As pause(), but the schedule gets its turns until the settlement is there.
func away(w,m,hours: float,uses: Dictionary,hunted: bool=true) -> void:
	var offline: RefCounted=w.offline_reward
	offline.pending={};offline._rolls={}
	offline.record.clear()
	for second: int in 600:offline.record.pass_time(1.0,hunted)
	if hunted:
		offline.record.add("kills",100);offline.record.add("gold",30000);offline.record.add("exp",1000)
		for key: String in uses:offline.record.count("hp",key,int(uses[key]))
	offline.suspended()
	offline._alive-=int(hours*3600.0);offline.mark.at-=int(hours*3600.0)
	offline.resumed()
	trips=[];seen=int(w.gold)
	for turn: int in 3:
		play(w,m,2)
		check(trips.is_empty() and offline._settled==false,"nothing is done before the settlement: %s" % [trips])
	for frame: int in 2000:
		offline.tick(1.0)
		if offline._settled:break
		play(w,m,1)
	check(offline._settled and not offline.settling(),"settled")

func settings_of(m) -> Dictionary:
	var kept: Dictionary={}
	var all: Dictionary=m.schedule_settings()
	for key: String in KEPT:kept[key]=all.get(key)
	return kept.duplicate(true)

func stopped(w,m,label: String,before: Array,enabled: bool=false) -> void:
	var now: Dictionary=m.schedule_settings()
	check(trips.size()==1 and trips[0][1]=="cancel" and str(trips[0][2]).begins_with("CancelByDisconnected"),label+": one step, the original report: %s" % [trips])
	check(int(w.gold)==before[0] and w.player.global_position.distance_to(before[1])<1.0 and int(w.orim_current_land().get("land_id",-1))==before[2],label+": nothing paid, nobody moved: %s %s" % [int(w.gold)-before[0],w.orim_current_land()])
	check(not w.player.auto_enabled and now.phase=="idle" and now.record.is_empty() and int(now.hunt_category)==0 and now.enabled==enabled and not m.schedule_started,label+": the run and AUTO are off: %s" % [[now.phase,now.enabled,m.schedule_started]])
	check(settings_of(m)==before[3],label+": its settings and list are kept")
	check(m.schedule_machine.status=="접속 종료로 스케줄 중단",label+": the original line is shown: "+m.schedule_machine.status)
	var saved: Variant=JSON.parse_string(FileAccess.get_file_as_string(w.save_path()))
	var written: Dictionary=saved.get(w.inventory_automation.KEY,{}).get("maintenance",{}).get("schedule",{}) if saved is Dictionary else {}
	check(written.get("phase")=="idle" and written.get("enabled")==enabled and int(saved.gold)==before[0] and not saved.offline_reward523.pending.is_empty(),label+": saved with the reward")
	var wallet: int=int(w.gold)
	play(w,m)
	check(int(w.gold)==wallet and trips.size()==1 and not w.player.auto_enabled,label+": and it stays so: %s" % [trips])

func state(w,m) -> Array:return [int(w.gold),w.player.global_position,int(w.orim_current_land().get("land_id",-1)),settings_of(m)]

func dungeons(w,h,m) -> void:
	# The hours of the dungeon are spent in the time away.
	if not begin(w,h,m,"hours",[594,604,782],[[239,10]]):return
	m.schedule_report.active=true
	var before: Array=state(w,m)
	away(w,m,3.0,{})
	check(w.offline_reward.pending.get("stopped","")=="던전 이용 시간 소진","the hours ran out: %s" % w.offline_reward.pending.get("stopped"))
	# The dungeon itself sends the player home on the next step.
	var now: Dictionary=m.schedule_settings()
	check(trips.size()==1 and str(trips[0][2]).begins_with("CancelByDisconnected") and not now.enabled and not w.player.auto_enabled,"hours: the run stops: %s" % [trips])
	check(not m.schedule_report.active and m.schedule_report.events.any(func(event: Dictionary) -> bool:return event.kind=="CancelByDisconnected"),"hours: the schedule's record has the reason: %s" % [m.schedule_report.events])
	check(m.schedule_report.labels().get("CancelByDisconnected")=="접속 종료로 스케줄 중단","and its original title")
	play(w,m)
	check(int(w.gold)==before[0] and trips.size()==1 and settings_of(m)==before[3],"hours: no next ground is paid: %s %s" % [int(w.gold)-before[0],trips])
	check(w.dungeon_play.state.active.is_empty() and int(w.orim_current_land().land_id)!=before[2],"hours: the dungeon still sends the player home")

func potions(w,h,m) -> void:
	if not begin(w,h,m,"potions",[104],[[236,200],[239,10]]):return
	var key: String=str(m.schedule_settings().buy_list[0].key)
	var before: Array=state(w,m)
	away(w,m,8.0,{key:20})
	check(w.offline_reward.pending.get("stopped","")=="물약 소진" and int(w.inventory.get(key,0))==0,"the potions ran out")
	stopped(w,m,"potions",before)
	# Started again, with none left: a settlement without a reward stops it too.
	if not begin(w,h,m,"empty",[34],[[236,50],[239,10]]):return
	use(w,key,999)
	before=state(w,m)
	away(w,m,8.0,{key:20})
	check(int(w.offline_reward.pending.get("seconds",-1))==0 and int(w.offline_reward.pending.get("gold",-1))==0,"an empty reward: %s" % [w.offline_reward.pending])
	stopped(w,m,"empty",before)

func stored(w,h,m) -> void:
	# A short switch, and one without hunting on record: the run goes on.
	if not begin(w,h,m,"short",[44],[[237,20],[239,10]]):return
	var key: String=str(m.schedule_settings().buy_list[0].key)
	away(w,m,0.05,{})
	check(w.offline_reward.pending.is_empty() and w.player.auto_enabled and m.schedule_settings().enabled and trips.is_empty(),"three minutes: it hunts on: %s" % [trips])
	away(w,m,5.0,{},false)
	check(w.offline_reward.pending.is_empty() and w.player.auto_enabled and m.schedule_settings().enabled and trips.is_empty(),"nothing was hunted: it hunts on: %s" % [trips])
	use(w,key,99)
	play(w,m)
	check(trips.any(func(trip: Array) -> bool:return trip[1]=="buy") and trips[-1][1]=="resume","and answers what is missing as before: %s" % [trips.map(func(trip: Array) -> String:return trip[1])])
	# In town between two steps: nothing was hunted there, so the visit goes on.
	for phase: String in ["returned","stocked"]:
		use(w,key,99)
		trips=[]
		for turn: int in 60:
			if m.schedule_settings().phase==phase:break
			play(w,m,1)
		if not check(m.schedule_settings().phase==phase,"in town, "+phase):return
		var auto: bool=w.player.auto_enabled
		w.offline_reward.record.hunting=false
		w.offline_reward.suspended()
		w.offline_reward._alive-=8*3600;w.offline_reward.mark.at-=8*3600
		w.offline_reward.resumed()
		trips=[]
		play(w,m,3)
		check(trips.is_empty(),phase+": it waits for the answer: %s" % [trips])
		w.offline_reward.tick(1.0)
		check(w.offline_reward._settled and w.offline_reward.pending.is_empty(),phase+": nothing to settle (AUTO was %s)" % auto)
		play(w,m)
		check(m.schedule_settings().enabled and w.player.auto_enabled and m.schedule_settings().phase=="idle" and trips.filter(func(trip: Array) -> bool:return trip[1]=="buy").size()==1,phase+": the visit ends and it hunts on, bought once: %s" % [trips.map(func(trip: Array) -> String:return trip[1])])
	# Suspended right as the scroll was read, AUTO still counted as hunting.
	use(w,key,99)
	for turn: int in 60:
		if m.schedule_settings().phase!="idle":break
		play(w,m,1)
	m._set_auto(true)
	var before: Array=state(w,m)
	away(w,m,8.0,{})
	stopped(w,m,"in town",before)

func heavy(w,h,m) -> void:
	# The settings screen's route keeps its switch; AUTO goes off.
	if not begin(w,h,m,"route",[54],[[237,20],[239,10]]):return
	var route: Dictionary=m.schedule_settings()
	route.started_here=false
	check(m.schedule_save(route),"as the settings screen turns it on")
	var before: Array=state(w,m)
	away(w,m,8.0,{})
	stopped(w,m,"route",before,true)
	# AUTO without a schedule is not touched.
	check(m.disable_schedule().get("ok",false),"no schedule")
	w.player.set_auto_enabled(true)
	before=state(w,m)
	away(w,m,8.0,{})
	check(not w.offline_reward.pending.is_empty() and w.player.auto_enabled and trips.is_empty() and int(w.gold)==before[0],"AUTO alone hunts on: %s" % [trips])

## The rare drops take frames to roll. The run stops before that, and one the
## player starts meanwhile is not the one that was away.
func rolling(w,h,m) -> void:
	if not begin(w,h,m,"rolling",[74],[[237,20],[239,10]]):return
	var offline: RefCounted=w.offline_reward
	offline.pending={};offline.record.clear()
	for second: int in 600:offline.record.pass_time(1.0,true)
	offline.record.add("kills",100);offline.record.add("gold",30000)
	offline.suspended()
	offline._alive-=8*3600;offline.mark.at-=8*3600
	offline.resumed()
	trips=[]
	offline.tick(1.0)
	check(not offline._settled and not offline._rolls.is_empty() and not offline.settling(),"the drops are still rolled")
	check(trips.size()==1 and str(trips[0][2]).begins_with("CancelByDisconnected") and not w.player.auto_enabled,"the run is stopped already: %s" % [trips])
	if not begin(w,h,m,"new run",[84],[[237,20],[239,10]]):return
	trips=[]
	for frame: int in 50:
		offline.tick(1.0)
		if offline._settled:break
	check(offline._settled and not offline.pending.is_empty() and trips.is_empty() and w.player.auto_enabled and m.schedule_settings().enabled and m.schedule_started,"the new run goes on: %s" % [trips])

## The game's own frames, from the notification on.
func closing(w,h,m) -> void:
	rolling(w,h,m)
	if not begin(w,h,m,"frames",[64],[[236,60],[239,10]]):return
	var key: String=str(m.schedule_settings().buy_list[0].key)
	var offline: RefCounted=w.offline_reward
	offline.pending={};offline.record.clear()
	for second: int in 600:offline.record.pass_time(1.0,true)
	offline.record.add("kills",100);offline.record.add("gold",30000);offline.record.count("hp",key,20)
	var wallet: int=int(w.gold)
	w.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	offline._alive-=8*3600;offline.mark.at-=8*3600
	trips=[]
	w.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	w.hp=w._effective_max_hp()
	w.set_process(true)
	for frame: int in 900:
		await process_frame
		w.hp=w._effective_max_hp()
		if offline._settled and offline._shown:break
	for frame: int in 60:await process_frame
	w.set_process(false)
	check(trips.size()==1 and str(trips[0][2]).begins_with("CancelByDisconnected") and int(w.gold)==wallet and not w.player.auto_enabled,"real frames: it only stops: %s, paid %d" % [trips,wallet-int(w.gold)])
	check(w.hud.original_main_ui_controller.feature_window_is_open("offline_reward"),"real frames: the reward is shown")
