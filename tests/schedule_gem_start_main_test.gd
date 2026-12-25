extends "res://tests/schedule_aden_main_test.gd"
## 다이아 grounds of the original 스케줄 window, by touch: its 시작 accepts the
## 다이아 the review shows, for that run only, and the saved setting stays off.
const GEM="다이아"
var writes:=0

func run():
	if not "--source523-pack=" in " ".join(OS.get_cmdline_user_args()):
		print("SCHEDULE_PRESETS_MAIN_RESULT ",JSON.stringify({"checks":0,"failures":[],"skipped":true,"skip_reason":"the original 스케줄 window needs the source pack"}))
		quit()
		return
	await super.run()

func setting(w) -> bool:return bool(w.auto_hunting_local_settings().gem_wallet_enabled)

func on_screen(win,grounds: Array) -> Array:
	return grounds.filter(func(entry):return pick(win._scene,"_select",[int(entry.schedule.ID)])!=null)

## A long review has pages: 시작 comes after the last one is shown.
func review(h,accept: bool):
	var dialog=h.get_node_or_null("Root/TwilightConfirmation")
	if accept and is_instance_valid(dialog):
		for turn in dialog._pages.size()-1:await tap(center(dialog.confirm_button))
	await super.review(h,accept)

func body(h) -> String:
	var dialog=h.get_node_or_null("Root/TwilightConfirmation")
	return " ".join(dialog._pages).replace("\n"," ") if check(is_instance_valid(dialog),"original confirmation") else ""

func exercise(w,h,m,win):
	w.level=99
	w.gold=9876543
	w.inventory[GEM]=25
	await QA.wait_for_aden_source(self,w)
	check(not setting(w),"다이아 use is off as delivered")
	var grounds: Array=[]
	for entry in win._grounds.values():
		if win._gem_price(entry)>0 and win._assess(entry).get("ok",false):grounds.append(entry)
	print("GEM_GROUNDS ",grounds.map(func(entry):return [int(entry.schedule.ID),int(entry.category.ID),win.entry_name(entry),win._gem_price(entry)]))
	if not check(grounds.size()>=3,"다이아 grounds that may be started"):return
	await click(win._scene,"_category",[int(grounds[0].category.ID)])
	var shown: Array=on_screen(win,grounds)
	for swipe in 12:
		if not shown.is_empty():break
		var row=pick(win._scene,"_select")
		if not check(row!=null,"a row to swipe"):return
		var at=center(row)
		await gesture(at,at-Vector2(0,200),0.0)
		await frames()
		shown=on_screen(win,grounds)
	if not check(not shown.is_empty(),"a 다이아 ground is on screen"):return
	var first: Dictionary=shown[0]
	var others: Array=grounds.filter(func(entry):return int(entry.schedule.ID)!=int(first.schedule.ID))
	var id:=int(first.schedule.ID)
	var link:=int(first.destinations[0].link.ID)
	var price: int=win._gem_price(first)
	await click(win._scene,"_select",[id])
	var before=holdings(w)
	# Cancel.
	await click(win._scene,"_start")
	var said:=body(h)
	print("GEM_REVIEW ",said)
	check("이동 비용 %d 다이아" % price in said,"the review shows the 다이아 price")
	await review(h,false)
	check(holdings(w)==before and not setting(w) and m.gem_consent.is_empty(),"cancel pays and stores nothing")
	# Too few, before the review and after it.
	w.inventory[GEM]=price-1
	win.refresh()
	await frames()
	await click(win._scene,"_start")
	check(not h.has_node("Root/TwilightConfirmation") and w.inventory[GEM]==price-1 and w.player.global_position==before[1],"too few 다이아: refused without a review")
	check(win._assess(first).code=="INSUFFICIENT_GEM","the refusal names the 다이아")
	w.inventory[GEM]=25
	win.refresh()
	await frames()
	await click(win._scene,"_start")
	w.inventory[GEM]=price-1
	await review(h,true)
	check(w.inventory[GEM]==price-1 and w.player.global_position==before[1] and not w.player.auto_enabled and not m.schedule_started and m.gem_consent.is_empty(),"read again after 시작")
	w.inventory[GEM]=25
	win.refresh()
	await frames()
	check(w.auto_hunting_local_settings().enabled and not setting(w),"only the movement opt-in is stored")
	# No consent, a lower one, a locked stack.
	check(w.auto_hunting_move(id,link).code=="GEM_WALLET_DISABLED","no move without a consent")
	check(w.auto_hunting_move(id,link,price-1).code=="GEM_WALLET_DISABLED","no move above the consent")
	w.ui_preferences["item_locks"]={GEM:true}
	check(w.auto_hunting_move(id,link,price).code=="GEM_LOCKED","a locked 다이아 stack is not used")
	w.ui_preferences["item_locks"]={}
	check(holdings(w)==before,"refusals change nothing")
	# The list: two more 다이아 grounds follow.
	var schedule=m.schedule_settings()
	schedule.presets={"active":1,"lists":[[id,int(others[0].schedule.ID)],[],[]]}
	if not check(m.schedule_save(schedule),"a list with another 다이아 ground"):return
	# A refused save.
	check(w._save_game_durable(true)==OK,"baseline save")
	w.equipment_collections.test_save_writer=func(_path:String,_data:Dictionary)->Error:
		writes+=1
		return ERR_CANT_CREATE
	win.refresh()
	await frames()
	await click(win._scene,"_start")
	await review(h,true)
	w.equipment_collections.test_save_writer=Callable()
	check(writes>0 and holdings(w)==before and m.gem_consent.is_empty(),"a refused save keeps place and 다이아")
	# Start.
	win.refresh()
	await frames()
	await click(win._scene,"_start")
	said=body(h)
	print("GEM_LIST_REVIEW ",said)
	var next_price: int=win._gem_price(others[0])
	check("%s %d" % [win.entry_name(others[0]),next_price] in said and "비용: 최대 %d 다이아" % next_price in said,"the following 다이아 grounds are priced")
	await review(h,true)
	w._finish_background_save(true)
	print("GEM_ARRIVED ",w.orim_current_land()," ",w.inventory.get(GEM,0)," ",w.player.auto_enabled)
	check(w.player.global_position!=before[1] and w.player.auto_enabled and m.schedule_started,"arrived and hunting")
	check(w.inventory.get(GEM,0)==25-price and w.gold==before[2],"the shown 다이아, once")
	check(not setting(w),"the saved setting is still off")
	var next_id:=int(others[0].schedule.ID)
	check(m.gem_consent=={next_id:next_price},"one move to the following ground is accepted")
	# The run's own next move. The first ground was paid: not again.
	var next=m.schedule_next_ground()
	check(int(next.get("id",0))==next_id,"the run goes on to the accepted ground: "+str(next))
	if next.has("id"):
		check(m.schedule_enter_ground(next).ok and w.inventory[GEM]==25-price-next_price and w.player.auto_enabled,"its shown price, once")
	check(m.gem_consent.is_empty() and m.schedule_next_ground().is_empty(),"a move the review did not show is not paid")
	var paid: int=w.inventory[GEM]
	await click(win._scene,"_stop")
	check(not w.player.auto_enabled and m.gem_consent.is_empty(),"stopped")
	# A stopped run leaves no consent behind.
	m.gem_consent={next_id:next_price}
	h.auto_pressed.emit()
	check(w.player.auto_enabled and m.gem_consent.is_empty(),"AUTO by hand has no consent")
	h.auto_pressed.emit()
	w._finish_background_save(true)
	w._load_game(true)
	await frames()
	check(not w.source_save_blocked and w.inventory.get(GEM,0)==paid and not setting(w) and m.gem_consent.is_empty(),"the debit survives a reload, the consent does not")
	exercise_finished=true
