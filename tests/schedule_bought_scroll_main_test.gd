extends "res://tests/schedule_every_ground_main_test.gd"
## A 스케줄 goes home with return scrolls bought in the shop when no other is
## left (found 2027-01-02: the save refused the return and the run stopped).
## Actual Main, original pack: three trips with three bought scrolls, each spent
## once and saved, nothing spent when the scroll is locked.
const STACK=preload("res://scripts/loot/current523_native_stack.gd")

func bought(w,key: String) -> int:
	var sum: int=0
	for uid: String in w.item_instances:
		var entry: Variant=w.item_instances[uid]
		if entry is Dictionary and entry.get("name")==key and entry.has(STACK.RECEIPT):sum+=int(STACK.proof(w,uid).get("remaining",0))
	return sum

func home(w,m) -> bool:
	ready(w)
	return m.schedule_machine._return(m.schedule_settings(),m.schedule_definitions(),TIME.RETURN_FULL)

func exercise(w,_h,m,_win):
	await QA.wait_for_aden_source(self,w)
	w.level=99
	w.gold=90000000
	check(w.auto_hunting_set_local_settings({"enabled":true,"end_inclusive":true,"search_order":"center_first"}).ok,"the movement is on")
	for entry: Dictionary in w.auto_hunting_destinations().entries:grounds[int(entry.schedule.ID)]=entry
	var schedule: Dictionary=m.schedule_settings()
	schedule.merge({"enabled":true,"buy":false,"deposit":false,"sell":false,"save_life_percent":0},true)
	check(m.schedule_save(schedule),"options")
	if not check(go(w,104).get("ok",false),"at the ground"):return
	if not w.player.auto_enabled:w.player.set_auto_enabled(true)
	m.potion_waived=true
	var key: String=w.source_shop.quote_merchant(int(m.schedule_buy_offer(239).offer_id),1).get("name","")
	var got: Dictionary=m.schedule_buy({"item_class_id":239,"offer_id":m.schedule_buy_offer(239).offer_id,"key":key,"count":int(w.inventory.get(key,0))+3},3)
	check(got.get("ok",false) and bought(w,key)==3,"three are bought: %s" % got)
	# The starting scrolls are gone.
	w.inventory[key]=3
	w.mark_ownership_changed()
	check(w._save_game_durable(true)==OK and m.schedule_scroll_key(239)==key,"only the bought ones are left, saved")
	var field: Vector2=w.player.global_position
	w.ui_preferences["item_locks"]={key:true}
	var refused: Dictionary=m.schedule_use_return_scroll(key)
	check(not refused.get("ok",false) and int(w.inventory[key])==3 and bought(w,key)==3 and w.player.global_position==field,"a locked one is not spent: %s, %s held, %d bought" % [refused.get("reason",""),w.inventory[key],bought(w,key)])
	w.ui_preferences["item_locks"]={}
	for trip: int in 3:
		field=w.player.global_position # The way back may land up to three cells off.
		var gone: bool=home(w,m)
		check(gone and m.schedule_settings().phase=="returned" and w.player.global_position.distance_to(field)>1000.0,"trip %d: home: %s" % [trip,m.schedule_machine.status])
		check(int(w.inventory.get(key,0))==2-trip and bought(w,key)<=2-trip,"trip %d: one scroll spent: %s (%d bought)" % [trip,w.inventory.get(key,0),bought(w,key)])
		check(w._save_game_durable(true)==OK and int(JSON.parse_string(FileAccess.get_file_as_string(w.save_path())).get("inventory",{}).get(key,0))==2-trip,"trip %d: and saved" % trip)
		steps(w,m)
		check(w.player.auto_enabled and m.schedule_settings().phase=="idle" and w.player.global_position.distance_to(field)<400.0,"trip %d: it hunts on: %s %s" % [trip,m.schedule_machine.last_step,m.schedule_machine.status])
	check(home(w,m) and m.schedule_machine.last_step=="cancel" and not w.player.auto_enabled,"none left: the run stops as before")
	exercise_finished=true
