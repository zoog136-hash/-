extends "res://tests/schedule_every_ground_main_test.gd"
## The adena a running 스케줄 spends on actual Main (found 2027-01-02), written
## down by what spent it (a time away stops it: schedule_away_stop_main_test):
## a ground is paid once a day, what
## hunting drank is bought once, and nothing is paid for no hunting
## (stored and bought again, too heavy after buying, a ground about to close).
var ledger: Dictionary={}
var trips: Array=[]
var seen: int=0
var what: String="start"

func spend(w,label: String) -> void:
	var gone: int=seen-int(w.gold)
	seen=int(w.gold)
	if gone==0:return
	var row: Array=ledger.get(label,[0,0])
	ledger[label]=[int(row[0])+1,int(row[1])+gone]

func use(w,key: String,amount: int) -> void:
	if int(w.inventory.get(key,0))<=0:return
	w.mark_ownership_changed()
	for uid: String in w.item_instances.keys():
		if w.item_instances[uid] is Dictionary and w.item_instances[uid].get("name")==key:
			w.offline_reward._debit(key,mini(amount,w.offline_reward._held(key)))
			return
	w.inventory[key]=int(w.inventory[key])-amount
	if int(w.inventory[key])<=0:w.inventory.erase(key)

func exercise(w,h,m,win):
	await QA.wait_for_aden_source(self,w)
	w.level=99
	w.gold=90000000
	clock=int(Time.get_unix_time_from_system())
	check(w.auto_hunting_set_local_settings({"enabled":true,"end_inclusive":true,"search_order":"center_first"}).ok,"the movement is on")
	for entry: Dictionary in w.auto_hunting_destinations().entries:grounds[int(entry.schedule.ID)]=entry
	if w.player.auto_enabled:h.auto_pressed.emit()
	m.schedule_step_listener=func(name: String,detail: Dictionary) -> void:
		var gone: int=seen-int(w.gold)
		if gone!=0:spend(w,"%s %s" % [name,str(detail.get("name",""))])
		if name!="wait" and name!="heal_wait":trips.append([clock,name,str(detail.get("report",""))+" "+str(detail.get("text","")) if name=="cancel" else detail.get("report",""),str(detail.get("name","")),gone,(detail.get("items",[]) as Array).map(func(row: Dictionary) -> Array:return [row.get("key",row.get("name")),row.get("bought",row.get("quantity"))])])
	w.offline_reward._settled=true
	await dungeons(w,h,m)
	await potions(w,h,m)
	await stored(w,h,m)
	await heavy(w,h,m)
	await closing(w,h,m)
	exercise_finished=true

## A schedule of `list` with `buy` ([[item class, count]]), started as its window does.
func begin(w,h,m,label: String,list: Array,buy: Array) -> bool:
	if w.player.auto_enabled:h.auto_pressed.emit()
	m.schedule_stop()
	m.reset_session()
	ledger={};trips=[]
	w.gold=90000000
	var schedule: Dictionary=m.schedule_settings()
	schedule.presets={"active":1,"lists":[list,[],[]]}
	schedule.merge({"phase":"idle","record":{},"enabled":false,"started_here":false,"buy":true,"buy_first":true,"save_life_percent":0,"deposit":true,"sell":true,"buy_list":[]},true)
	if not check(m.schedule_save(schedule),label+": options"):return false
	for row: Array in buy:
		var put: Dictionary=m.schedule_register_buy(int(row[0]),int(row[1]))
		check(put.get("ok",false),"%s: %d registered: %s" % [label,row[0],put.get("reason","")])
	seen=int(w.gold)
	ready(w)
	var first: int=int(list[0])
	var begun: Dictionary=m.schedule_begin(int(grounds[first].category.ID),false);spend(w,"start: buy")
	check(begun.get("ok",false),label+": begins: "+str(begun.get("reason","")))
	var moved: Dictionary=go(w,first);spend(w,"start: fee")
	if not w.player.auto_enabled:h.auto_pressed.emit()
	m.schedule_begun(moved.get("ok",false) and w.player.auto_enabled,{})
	return check(moved.get("ok",false) and w.player.auto_enabled,label+": starts: "+str(moved.get("reason","")))

## Ten minutes of hunting are on record, then the app is in the background for
## `hours` and comes back. {uses: bag name -> used of it in the ten minutes}
func pause(w,hours: float,uses: Dictionary) -> void:
	var offline: RefCounted=w.offline_reward
	offline.pending={}
	for second: int in 600:offline.record.pass_time(1.0,true)
	offline.record.add("kills",100);offline.record.add("gold",30000);offline.record.add("exp",1000)
	for key: String in uses:offline.record.count("hp",key,int(uses[key]))
	offline._place="시험"
	offline.suspended()
	offline._alive-=int(hours*3600.0);offline.mark.at-=int(hours*3600.0)
	offline.resumed()
	for frame: int in 2000:
		offline.tick(1.0)
		if offline._settled:break
	print("SPEND_AWAY ",JSON.stringify({"seconds":offline.pending.get("seconds"),"stopped":offline.pending.get("stopped"),"gold":offline.pending.get("gold"),"hp":offline.pending.get("hp")}))
	spend(w,"offline settle")

## The hunted dungeon's hours are spent.
func hours_over(w) -> void:
	var run: Dictionary=w.dungeon_play.state.active
	if run.is_empty():return
	for id: Variant in run.groups:
		var pool: Dictionary=w.dungeon_play.state.pools[str(int(id))]
		pool.base=0;pool.bonus=0

## Frames of play after it, until the schedule hunts again or has ended.
func play(w,m,frames_of: int=40) -> void:
	for frame: int in frames_of:
		ready(w)
		w.dungeon_play.tick(1.0,int(Time.get_unix_time_from_system()));spend(w,"dungeon tick")
		m.next_automatic_check_ms=0;m.next_schedule_step_ms=0
		m.tick();spend(w,"town")
		m.try_automatic();spend(w,"return")

func told(w,label: String) -> Dictionary:
	var total: int=0
	for key: String in ledger:total+=int(ledger[key][1])
	print("SPEND_DAY ",JSON.stringify({"label":label,"total":total,"ledger":ledger,"land":w.orim_current_land().get("land_id"),"auto":w.player.auto_enabled}))
	for trip: Array in trips:print("SPEND_TRIP ",label," ",trip.slice(1))
	return {"total":total,"ledger":ledger}

## The adena spent under the names that start with `name`, and how often.
func spent(name: String) -> Array:
	var sum: Array=[0,0]
	for key: String in ledger:
		if key.begins_with(name):sum=[sum[0]+int(ledger[key][0]),sum[1]+int(ledger[key][1])]
	return sum

## Each dungeon's hours are used up, and the run goes on with the next ground:
## each is paid once, a spent one not again.
func dungeons(w,h,m) -> void:
	var list: Array=[594,604,624,732,782]
	if not begin(w,h,m,"dungeons",list,[[239,10]]):return
	for round: int in 5:
		hours_over(w);play(w,m)
	told(w,"dungeons")
	var fees: int=0
	for id: int in list.slice(1):fees+=price(id)
	check(spent("next_ground")==[4,fees] and spent("start: fee")==[1,price(594)],"every ground is paid once: %s" % ledger)
	check(spent("return")==[0,0] and spent("dungeon")==[0,0] and spent("offline")==[0,0] and spent("town")==[0,0],"nothing else is paid: %s" % ledger)
	check(int(w.orim_current_land().get("land_id",-1))==4 and w.player.auto_enabled,"it hunts on the last ground")

## Potions that were drunk are bought again, once for each time.
func potions(w,h,m) -> void:
	if not begin(w,h,m,"potions",[104],[[236,200],[239,10]]):return
	var key: String=str(m.schedule_settings().buy_list[0].key)
	for round: int in 2:
		use(w,key,200);play(w,m)
		check(int(w.inventory.get(key,0))==200 and w.player.auto_enabled,"%d: the bag is filled and it hunts: %s" % [round,w.inventory.get(key,0)])
	told(w,"potions")
	check(spent("buy ")[0]==2,"bought once for each time: %s" % ledger)

## One item both stored and bought by the schedule.
func stored(w,h,m) -> void:
	if not begin(w,h,m,"deposit",[34],[[237,200],[239,10],[421,5]]):return
	var key: String=str(m.schedule_settings().buy_list[0].key)
	var poly: String=str(m.schedule_settings().buy_list[2].key)
	check(w.inventory_automation.set_target("deposit",key,"",true,0).get("ok",false),"the potion is registered for 자동 보관 too")
	for round: int in 3:
		if round==2: # More than the count: the rest is stored.
			check(m.schedule_buy({"item_class_id":237,"offer_id":m.schedule_settings().buy_list[0].offer_id,"key":key,"count":250},50).get("ok",false),"fifty more")
			spend(w,"fifty more")
		use(w,poly,99)
		trips=[]
		play(w,m)
		var moved: Array=trips.filter(func(trip: Array) -> bool:return trip[1]=="deposit").map(func(trip: Array) -> Array:return trip[5])
		var bought: Array=trips.filter(func(trip: Array) -> bool:return trip[1]=="buy").map(func(trip: Array) -> Array:return trip[5].map(func(row: Array) -> String:return row[0]))
		check(moved==[[[key,50]] if round==2 else []] and bought.size()==1 and not key in bought[0] and int(w.inventory.get(key,0))==200,"%d: only what is over the count is stored: %s, bought %s, held %s" % [round,moved,bought,w.inventory.get(key,0)])
		check(w.player.auto_enabled,"%d: it hunts on: %s" % [round,m.schedule_machine.status])
	told(w,"deposit")
	# Without 자동 구매 the rule is what it says.
	var off: Dictionary=m.schedule_settings()
	off.buy=false
	check(m.schedule_stock_pending(off) and not m.schedule_stock_pending(m.schedule_settings()),"without 자동 구매 all of it is stored")
	w.inventory_automation.set_target("deposit",key,"",false,0)

## Bought up to a weight nobody can hunt with: no next ground is paid.
func heavy(w,h,m) -> void:
	if not begin(w,h,m,"heavy",[614,792],[[239,10],[237,10]]):return
	var key: String=str(m.schedule_settings().buy_list[1].key)
	var free: float=0.93*w._carrying_capacity()*w.carried_weight.scale-w._inventory_weight_units()
	var more: int=int(w.inventory.get(key,0))+int(free/w.carried_weight.unit(key,w.item_weight_index))
	var put: Dictionary=m.schedule_register_buy(237,more)
	check(put.get("ok",false),"%d registered: %s" % [more,put.get("reason","")])
	hours_over(w);play(w,m)
	told(w,"heavy")
	check(spent("buy ")[1]>0 and spent("next_ground")==[0,0] and m.schedule_machine.last_step=="cancel" and not w.player.auto_enabled,"too heavy after buying: it stops in town, the ground unpaid: %s %s" % [ledger,m.schedule_machine.status])
	w.offline_reward._debit(key,w.offline_reward._held(key))
	w.publish_bag_change_hud("test")

## A dungeon about to close is passed over.
func closing(w,_h,m) -> void:
	for id: int in [634,668]:
		for group: Variant in w.dungeon_play.timed_land(land(id)).groups:
			var pool: Dictionary=w.dungeon_play.pool(int(group),int(Time.get_unix_time_from_system()))
			pool.base=30 if id==634 else 3600
			pool.bonus=0
			w.dungeon_play.state.pools[str(int(group))]=pool
	check(quote(w,634).get("ok",false) and quote(w,668).get("ok",false),"both may be entered by hand: %s %s" % [quote(w,634).get("reason"),quote(w,668).get("reason")])
	var schedule: Dictionary=m.schedule_settings()
	schedule.presets={"active":1,"lists":[[634,668],[],[]]}
	check(m.schedule_save(schedule),"list")
	check(int(m.schedule_next_ground().get("id",0))==668,"the run passes the one with half a minute: %s" % m.schedule_next_ground())
	check(int(m.schedule_next_ground(true).get("id",0))==634,"a start by the player asks for it")
