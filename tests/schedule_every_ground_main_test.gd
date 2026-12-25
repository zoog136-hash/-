extends "res://tests/schedule_gem_start_main_test.gd"
## User report 2026-12-25 (a 다이아 ground could not be started): every one of the
## original schedule's 80 grounds is entered on actual Main as the player would
## enter it, by its map destination or its own 특수 던전 entry, from any Land. A
## refused save pays nothing, and a run whose dungeon hours or daily time are
## spent goes on with the next ground of its list.
var grounds: Dictionary={}
var clock: int=0

func link(id: int) -> int:return int(grounds[id].destinations[0].link.ID)
func price(id: int) -> int:return int(grounds[id].teleport.TeleportCost)
func gem(id: int) -> bool:return int(grounds[id].currency.ID)==4
func land(id: int) -> int:return int(grounds[id].destinations[0].land.ID)
func special(id: int) -> bool:return int(grounds[id].category.ID)==1
func ready(w) -> void:
	w.portal_cooldown=0.0
	w.player.movement_locked=false
	w.hp=w._effective_max_hp()
func quote(w,id: int) -> Dictionary:
	ready(w)
	return w.auto_hunting_movement_assessment(id,link(id),price(id) if gem(id) else -1)
func go(w,id: int) -> Dictionary:
	ready(w)
	return w.auto_hunting_move(id,link(id),price(id) if gem(id) else -1)
func purse(w) -> Array:return [int(w.gold),int(w.inventory.get(GEM,0))]
func paid(before: Array,id: int) -> Array:return [before[0]-(0 if gem(id) else price(id)),before[1]-(price(id) if gem(id) else 0)]
func tick(w) -> void:
	clock+=1
	w.dungeon_play.tick(1.0,clock)

## IDs refused from here, but for a landing a monster stands on.
func refused(w) -> Dictionary:
	var result: Dictionary={}
	for id: int in grounds:
		var found: Dictionary=quote(w,id)
		if not found.get("ok",false) and found.get("code")!="NO_SAFE_CELL":result[id]="%s %s" % [found.get("code"),found.get("reason")]
	return result

func exercise(w,h,m,win):
	await QA.wait_for_aden_source(self,w)
	w.level=99
	w.gold=90000000
	w.inventory[GEM]=5000
	clock=int(Time.get_unix_time_from_system())
	check(w.auto_hunting_set_local_settings({"enabled":true,"end_inclusive":true,"search_order":"center_first"}).ok,"the movement is on")
	for entry: Dictionary in w.auto_hunting_destinations().entries:grounds[int(entry.schedule.ID)]=entry
	if not check(grounds.size()==80,"the 80 original grounds: %d" % grounds.size()):return
	var from_village: Dictionary=refused(w)
	print("GROUNDS_VILLAGE ",from_village)
	check(from_village.is_empty(),"every ground may be started from the village: %s" % [from_village])
	# One ground of every Land, one after another, so most are left from another Land.
	var lands: Dictionary={}
	for id: int in grounds:
		if not lands.has([land(id),special(id)]):lands[[land(id),special(id)]]=id
	var hunting: Array=lands.values()
	check(hunting.size()>=22,"Lands of the schedule: %d" % hunting.size())
	h.auto_pressed.emit()
	check(w.player.auto_enabled,"AUTO is on")
	var elsewhere: bool=false
	for id: int in hunting:
		var before: Array=purse(w)
		var found: Dictionary=quote(w,id)
		if special(id):check(found.has("special_dungeon_id") and not found.has("area_id"),"%d is entered as its dungeon" % id)
		else:check(found.get("price")==TRAVEL.quote(w,str(found.get("area_id",""))).get("price"),"%d is its map destination" % id)
		var moved: Dictionary=go(w,id)
		var here: Dictionary=w.orim_current_land()
		print("GROUND ",id," ",win.entry_name(grounds[id])," ",moved.get("code")," ",moved.get("reason")," ",here)
		if not check(moved.get("ok",false) and int(here.get("land_id",-1))==land(id),"%d arrives: %s" % [id,moved.get("reason")]):continue
		check(grounds[id].destinations.any(func(box: Dictionary) -> bool:
			var t: Dictionary=box.territory
			return int(here.cell[0])>=int(t.StartX) and int(here.cell[0])<=int(t.EndX) and int(here.cell[1])>=int(t.StartY) and int(here.cell[1])<=int(t.EndY)),"%d lands in its own box" % id)
		check(purse(w)==paid(before,id),"%d is paid once: %s -> %s" % [id,before,purse(w)])
		check(w.player.auto_enabled,"%d keeps AUTO on" % id)
		var run: Dictionary=w.dungeon_play.state.active
		if special(id):
			check(run.get("kind","")=="special" and int(run.get("land",-1))==land(id),"%d runs its dungeon's hours" % id)
			clock=w.dungeon_play.special_last_tick # The entry's own second.
			var left: int=w.dungeon_play.special_left(clock)
			for second: int in 12:tick(w)
			check(w.dungeon_play.special_left(clock)==left-12,"%d: twelve seconds of them: %d -> %d" % [id,left,w.dungeon_play.special_left(clock)])
		if not elsewhere:
			elsewhere=land(id)!=4
			if elsewhere:
				var away: Dictionary=refused(w)
				away.erase(id)
				for other: int in grounds: # Its own Land: already there.
					if land(other)==land(id):away.erase(other)
				print("GROUNDS_AWAY ",away)
				check(away.is_empty(),"every other ground may be started from another Land: %s" % [away])
		come_back(w,m,id)
		if not w.player.auto_enabled:h.auto_pressed.emit()
	leaving(w,hunting.filter(special))
	if w.player.auto_enabled:h.auto_pressed.emit()
	refuse_save(w)
	await goes_on(w,h,m,win)
	h.open_macro_info()
	await frames()
	var pane: Node=h.find_child("AutoHuntingDestinations",true,false)
	check(pane!=null and pane.move_button.is_visible_in_tree() and not pane.entry_area_enabled.visible and not pane.search_order.visible,"the settings that change nothing on an original Land are not shown")
	exercise_finished=true

## The town trip of a full bag or a missing item: home, and back to the recorded
## spot of every Land by the schedule's own way in, unpaid.
func come_back(w,m,id: int) -> void:
	var record: Dictionary=m.schedule_record_position()
	var before: Array=purse(w)
	ready(w)
	if not check(w.dungeon523_return_to_village().get("ok",false),"%d: home" % id):return
	tick(w)
	check(w.dungeon_play.state.active.is_empty(),"%d: no hour runs in town" % id)
	ready(w)
	var back: Dictionary=w.auto_schedule_reenter(record)
	check(back.get("ok",false) and int(w.orim_current_land().land_id)==land(id) and purse(w)==before,"%d: back to the hunting spot, unpaid: %s" % [id,back.get("reason")])
	tick(w)
	if special(id):check(w.dungeon_play.state.active.get("kind","")=="special","%d: its hours run again" % id)

## From inside a 특수 던전 to another one: its own hour is booked and closed.
func leaving(w,dungeons: Array) -> void:
	var first: int=dungeons[0]
	var second: int=dungeons.filter(func(id: int) -> bool:return land(id)!=land(first))[0]
	if not check(go(w,first).get("ok",false),"in a dungeon"):return
	check(quote(w,first).get("code")=="MAP_REFUSED" and "이미" in str(quote(w,first).get("reason")),"the ground stood on is refused as the map does")
	var before: Array=purse(w)
	w.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary) -> Error:return ERR_CANT_CREATE
	var kept: Dictionary=go(w,second)
	w.equipment_collections.test_save_writer=Callable()
	check(not kept.get("ok",false) and purse(w)==before and int(w.orim_current_land().land_id)==land(first),"an unsaved move stays and pays nothing: %s" % kept.get("reason"))
	var moved: Dictionary=go(w,second)
	check(moved.get("ok",false) and purse(w)==paid(before,second) and int(w.dungeon_play.state.active.get("land",-1))==land(second),"from one dungeon to the next: %s" % moved.get("reason"))
	# An Orim run is paid for and played by hand: nothing starts over it.
	var play: Dictionary=w.dungeon_play.state
	w.dungeon_play.state=play.duplicate()
	w.dungeon_play.state.active={"kind":"orim","status":"active","orim":{}}
	var busy: Dictionary=refused(w)
	w.dungeon_play.state=play
	check(busy.size()==80,"no ground starts during an Orim run: %d" % busy.size())
	check(w.current523_map_teleport("m523area:10249").get("ok",false),"left")
	tick(w)

## Nothing is paid and nothing moves when the arrival cannot be saved.
func refuse_save(w) -> void:
	check(w._save_game_durable(true)==OK,"baseline save")
	var digest: String=FileAccess.get_sha256(w.save_path())
	for id: int in [474,581,624]:
		var before: Array=purse(w)
		var spot: Array=[w.orim_current_land(),w.player.global_position]
		var pools: Dictionary=w.dungeon_play.state.pools.duplicate(true)
		writes=0
		w.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary) -> Error:
			writes+=1
			return ERR_CANT_CREATE
		var moved: Dictionary=go(w,id)
		w.equipment_collections.test_save_writer=Callable()
		print("GROUND_REFUSED ",id," ",moved.get("reason")," writes=",writes)
		check(writes>0 and not moved.get("ok",false) and purse(w)==before and [w.orim_current_land(),w.player.global_position]==spot,"%d: a refused save keeps place and purse" % id)
		check(w.dungeon_play.state.pools==pools and w.dungeon_play.state.active.is_empty() and FileAccess.get_sha256(w.save_path())==digest,"%d: hours and save too" % id)

## Started by touch in the window: a 특수 던전 whose hours end, then a 하딘 ground
## whose daily time ends, then none is left.
func goes_on(w,h,m,win) -> void:
	var hadin: int=581
	ready(w)
	win.refresh()
	await frames()
	await click(win._scene,"_category",[1])
	await frames()
	var shown: Array=on_screen(win,grounds.values().filter(func(entry: Dictionary) -> bool:return special(int(entry.schedule.ID))))
	if not check(not shown.is_empty(),"a 특수 던전 ground is on screen"):return
	var dungeon: int=int(shown[0].schedule.ID)
	var schedule: Dictionary=m.schedule_settings()
	schedule.presets={"active":1,"lists":[[dungeon,hadin],[],[]]}
	if not check(m.schedule_save(schedule),"a list of a dungeon and a 하딘 ground"):return
	win.refresh()
	await frames()
	await click(win._scene,"_select",[dungeon])
	var before: Array=purse(w)
	await click(win._scene,"_start")
	print("GROUND_REVIEW ",body(h))
	await review(h,true)
	print("GROUND_STARTED ",w.orim_current_land()," auto=",w.player.auto_enabled," ",m.schedule_settings())
	check(int(w.orim_current_land().land_id)==land(dungeon) and purse(w)==paid(before,dungeon),"the window's start enters the dungeon, paid once")
	check(w.player.auto_enabled and m.schedule_started and m.schedule_settings().enabled and int(m.schedule_settings().hunt_category)==1,"it hunts there")
	if w.dungeon_play.state.active.is_empty():return
	m.potion_waived=true
	clock=w.dungeon_play.special_last_tick
	for id: Variant in w.dungeon_play.state.active.groups:
		var pool: Dictionary=w.dungeon_play.state.pools[str(int(id))]
		pool.base=2;pool.bonus=0
	for second: int in 3:tick(w)
	print("GROUND_HOURS_OVER ",w.orim_current_land()," ",m.schedule_settings().phase," ",m.schedule_settings().report," auto=",w.player.auto_enabled)
	check(w.dungeon_play.state.active.is_empty() and int(w.orim_current_land().land_id)!=land(dungeon),"its hours are over: sent home")
	check(m.schedule_settings().phase=="returned" and m.schedule_settings().report==TIME.RETURN_TIME_EXPIRED and m.schedule_settings().enabled,"the schedule is in town, not stopped")
	check(quote(w,dungeon).get("code")=="MAP_REFUSED","the spent dungeon refuses another entry: %s" % quote(w,dungeon).get("reason"))
	steps(w,m)
	check(int(w.orim_current_land().land_id)==land(hadin) and w.player.auto_enabled and int(m.schedule_settings().hunt_category)==21,"it hunts on at the next ground: %s %s" % [w.orim_current_land(),m.schedule_machine.status])
	check(purse(w)==[before[0]-price(dungeon),before[1]-price(hadin)],"each ground paid once")
	# The daily 하딘 time is used up: the return scroll, then nothing is left.
	var definitions: Dictionary=m.schedule_definitions()
	m._schedule_in_memory(TIME.add_time(m.schedule_settings(),21,m.schedule_day(),TIME.category_limit(definitions,21)))
	var scroll: String=m.schedule_scroll_key(int(definitions.scroll_id))
	if not check(not scroll.is_empty(),"a return scroll is held"):return
	var held: int=int(w.inventory[scroll])
	ready(w)
	check(m.schedule_machine.try_return(m.schedule_settings()),"the time return")
	check(int(w.inventory.get(scroll,0))==held-1 and int(w.orim_current_land().land_id)!=land(hadin),"home with one scroll")
	steps(w,m)
	print("GROUND_END ",m.schedule_settings()," ",m.schedule_machine.last_step)
	check(m.schedule_machine.last_step=="time_expired_end" and not w.player.auto_enabled and not m.schedule_settings().enabled,"no ground is left: the schedule ends")
	check(purse(w)==[before[0]-price(dungeon),before[1]-price(hadin)],"nothing more is paid")

func steps(w,m) -> void:
	for step: int in 12:
		if m.schedule_settings().phase=="idle" or m.schedule_machine.paused:break
		ready(w)
		m.next_schedule_step_ms=0
		m._schedule_tick()
