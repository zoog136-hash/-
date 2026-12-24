extends "res://tests/schedule_aden_main_test.gd"

func exercise(w,h,m,win):
	w.level=99
	w.gold=9876543
	await QA.wait_for_aden_source(self,w)
	if not await select_crossroads(win):return
	# The first start turns the local movement on; here it is on before.
	var options=w.auto_hunting_local_settings()
	options.enabled=true
	check(w.auto_hunting_set_local_settings(options).ok,"enable existing policy")
	win.refresh()
	await frames()
	var q=win._assess(win._entry(104))
	print("NOTICE travel ",q.get("ok",false)," ",q.get("reason",""))
	if not check(q.ok and q.price==11000,"travel ready"):return
	var settings=m.schedule_settings()
	settings.enabled=true
	settings.buy=true
	settings.buy_first=false
	if not check(m.schedule_save(settings),"enabled"):return
	var chosen: Dictionary={}
	for entry: Dictionary in m.schedule_buy_candidates():
		if int(entry.item_class_id)==237 and m.schedule_owned(entry.key)==0 and entry.bundle==1:
			chosen=entry
			break
	if not check(not chosen.is_empty() and m.schedule_register_buy(chosen.item_class_id,2,chosen).ok,"registered zero"):return
	var price=w.source_shop.merchant_price(chosen.offer_id)
	if not check(price.ok and price.amount==100,"single registered unit price"):return
	await _review_notice(h,win,false)
	await review(h,false)
	check(m.schedule_set_options({"buy_first":true}).ok,"enable start check")
	var before=holdings(w)
	var digest=FileAccess.get_sha256(w.save_path())
	await _review_notice(h,win,true)
	await review(h,false)
	check(before==holdings(w) and digest==FileAccess.get_sha256(w.save_path()),"cancel without moving, buying or saving")
	# The shortage vanished between review and Confirm.
	await _review_notice(h,win,true)
	w.inventory[chosen.key]=1
	await review(h,true)
	check(not w.player.auto_enabled and w.gold==before[2] and w.player.global_position==before[1],"stale warning waits for another tap")
	# Below target, but nonzero. Check the reverse change as well.
	await _review_notice(h,win,false)
	w.inventory.erase(chosen.key)
	await review(h,true)
	check(before==holdings(w),"fresh shortage never starts silently")
	await _review_notice(h,win,true)
	await review(h,true)
	print("NOTICE arrived ",w.gold," ",w.player.auto_enabled," ",m.schedule_owned(chosen.key)," ",m.schedule_machine.status)
	check(w.player.auto_enabled and m.schedule_started and w.player.global_position==q.destination,"accepted travel and AUTO")
	check(m.schedule_owned(chosen.key)==2 and w.gold==before[2]-q.price-2*price.amount,"one registered target bought")
	var paid=w.gold
	await click(win._scene,"_stop")
	await click(win._scene,"_close_requested")
	w._load_game(true)
	await frames()
	check(w.gold==paid and m.schedule_owned(chosen.key)==2,"reload preserves target and debit")
	exercise_finished=true

func _review_notice(h,win,warning: bool):
	await click(win._scene,"_start")
	var dialog=h.get_node_or_null("Root/TwilightConfirmation")
	if not check(is_instance_valid(dialog),"original confirmation"):return
	var body=" ".join(dialog._pages)
	check(dialog._title==("아이템 부족" if warning else "스케줄 시작"),"start heading")
	check(("보유 개수 0" in body)==warning and "11,000" in body,"stock notice with travel price")
