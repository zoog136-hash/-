extends "res://tests/schedule_aden_main_test.gd"
## Disposable profile, 523 UI built with the original Schedule report pair
## and installed maps for Aden #4 and #104 and the actual return destination.
## --expect-no-report requires a pack without both native scenes and A2.
## --check-selected-report exercises UI52 plus the selected A2 records.
func text_at(row,offset):
	var n=row.source_nodes.get(offset)
	if not is_instance_valid(n) or not n.is_visible_in_tree() or not n.has_meta("source_text"):return ""
	return "".join(n.get_meta("source_text").source_lines)

func inspect_report(win,w,expected):
	var initial=holdings(w)
	var selection=win.selected
	if not await click(win._scene,"_open_report"):return
	if not check(win._scene.source_member==win.REPORT and win.last_result.filled.mounted==expected.size(),"report mounted"):return
	if not expected.is_empty():
		var view=win._scrolls.values()[0]
		for i in expected.size():
			var row=view.mounted[i]
			var coin=row.source_nodes[1904]
			var paid=expected[i]=="사냥터 입장"
			var amount="-11,000" if text_at(row,3096)=="용의 계곡 삼거리" else "-8,000"
			print("REPORT_ROW ",i," ",text_at(row,3464)," ",text_at(row,3096)," ",text_at(row,2732)," ",text_at(row,2336))
			check(row.source_member==win.REPORT_ROW and text_at(row,2732)==expected[i],"original report text "+expected[i])
			check(not text_at(row,3464).is_empty(),"clock displayed")
			check(coin.is_visible_in_tree()==paid and text_at(row,2336)==(amount if paid else ""),"only committed entry has a debit")
			if paid:
				check(coin.get_meta("source_sprite").texture==win._pack.texture({"path":"Com_Icn_Adena.png","plistFile":"UI_Resource/Atlas_Common.plist","resourceType":1},true),"actual Adena frame")
				check(not text_at(row,3096).is_empty(),"destination displayed")
	await click(win._scene,"_close_requested")
	check(win.is_open() and win._scene.source_member==win.ROOT and win.selected==selection and holdings(w)==initial,"back preserves selection and holdings")

func exercise(w,h,m,win):
	var plain=OS.get_cmdline_user_args().has("--expect-no-report")
	var journal=m.schedule_report
	if not check(win._has_report()!=plain and journal.events.is_empty(),"installed pair matches case"):return
	if OS.get_cmdline_user_args().has("--check-selected-report"):
		var selected_pack=win._report_pack
		if not check(selected_pack!=null and selected_pack!=win._pack,"scoped A2 pair"):return
		check(not win._pack.manifest.scenes.has(win.REPORT) and not win._pack.manifest.scenes.has(win.REPORT_ROW),"unchanged UI52 manifest")
		check(selected_pack.scene(win.REPORT)._source_sha256=="0c35a55e41ba2bfd1aabf8bb78882af328a769b7b36741b244ba9ebca893ba51","523 report source")
		check(selected_pack.scene(win.REPORT_ROW)._source_sha256=="80e771cda6011ce8fdf732c1d73756d297695b37f27421f1688502801785da71","523 row source")
		for member in [win.REPORT,win.REPORT_ROW]:
			var bad=win.REPORT_SPANS.duplicate(true)
			bad[member][1]-=1
			check(win.EXTRA.selected(win._pack,bad,{})==null,"truncated record refuses whole pair")
			bad=win.REPORT_SPANS.duplicate(true)
			bad[member][2]="0".repeat(64)
			check(win.EXTRA.selected(win._pack,bad,{})==null,"wrong digest refuses whole pair")
		check(win._has_report() and win._report_pack==selected_pack,"reuse while open")
	if plain:
		check(pick(win._scene,"_open_report")==null,"missing popup does not expose inert control")
	else:
		await inspect_report(win,w,[])
	var opt=w.auto_hunting_local_settings()
	opt.enabled=true
	w.auto_hunting_set_local_settings(opt)
	w.level=99
	w.gold=9876543
	var s=m.schedule_settings()
	s.enabled=true
	s.deposit=false
	s.sell=false
	check(m.schedule_save(s),"enable local time")
	var initial=holdings(w)
	await click(win._scene,"_select",[4])
	await click(win._scene,"_start")
	await review(h,false)
	check(holdings(w)==initial and journal.events.is_empty(),"declined quote creates no record")
	check(w._save_game_durable(true)==OK,"baseline save")
	var digest=FileAccess.get_sha256(w.save_path())
	w.equipment_collections.test_save_writer=func(_path:String,_data:Dictionary)->Error:
		refused_writes+=1
		return ERR_CANT_CREATE
	await click(win._scene,"_start")
	await review(h,true)
	w.equipment_collections.test_save_writer=Callable()
	check(refused_writes==1 and holdings(w)==initial and journal.events.is_empty() and FileAccess.get_sha256(w.save_path())==digest,"failed 8000 save creates no report")
	await click(win._scene,"_close_requested")
	win=await open_schedule(h)
	if not await select_crossroads(win):return
	await click(win._scene,"_start")
	await review(h,true)
	if not check(m.schedule_started and w.player.auto_enabled and w.gold==initial[2]-11000,"real field start"):return
	w.gold+=325
	await click(win._scene,"_stop")
	check(not m.schedule_started and not w.player.auto_enabled,"stop")
	if plain:
		check(journal.events.is_empty(),"no hidden journal or fallback")
		exercise_finished=true
		return
	var first=["스케줄 중단","사냥터 입장","스케줄 시작"]
	await inspect_report(win,w,first)
	check(journal.events.size()==3 and journal.events[1].adena==-11000,"one 11000 payment regardless of hunting income")
	await click(win._scene,"_close_requested")
	var auto_button=h.original_main_ui_controller._combat_scene.source_nodes[COMBAT.ROOTS[COMBAT.PAD].auto].get_meta("source_button")
	await tap(center(auto_button._input_area))
	check(w.player.auto_enabled and not m.schedule_started,"ordinary AUTO")
	await tap(center(auto_button._input_area))
	check(not w.player.auto_enabled and journal.events.size()==3,"no ordinary AUTO history")
	win=await open_schedule(h)
	await click(win._scene,"_select",[4])
	await click(win._scene,"_start")
	await review(h,true)
	if not check(m.schedule_started and w.gold==initial[2]-19000+325,"second paid field start"):return
	var clock=[int(Time.get_unix_time_from_system())]
	m.test_unix_time=func():return clock[0]
	var definitions=m.schedule_definitions()
	var key=m.schedule_scroll_key(definitions.scroll_id)
	var before=w.inventory.get(key,0)
	var limit=TIME.category_limit(definitions,11)
	if not check(before>0 and limit>0 and m.schedule_save(TIME.add_time(m.schedule_settings(),11,m.schedule_day(),limit-1)),"last second of field allowance"):return
	m._time_tick()
	clock[0]+=2
	m._time_tick()
	check(m.schedule_time_left(definitions)==0,"elapsed")
	w.portal_cooldown=1.0
	check(not m.try_automatic() and m.schedule_machine.waiting_block=="portal_cooldown" and w.inventory.get(key,0)==before and journal.events.size()==5,"waiting is not a return")
	m.next_automatic_check_ms=0
	w.portal_cooldown=0
	if not check(m.try_automatic(),"time return"):return
	for i in 3:
		m.next_schedule_step_ms=0
		m._schedule_tick()
	print("REPORT_END ",m.schedule_machine.status," ",w.orim_current_land()," ",journal.events)
	check(not m.schedule_started and not w.player.auto_enabled and not journal.active,"time end")
	check(w.inventory.get(key,0)==before-1 and w.gold==initial[2]-19000+325,"one scroll and no further charge")
	var expected=["스케줄 종료","시간종료로 귀환","사냥터 입장","스케줄 시작"]+first
	await inspect_report(win,w,expected)
	await click(win._scene,"_close_requested")
	win=await open_schedule(h)
	await inspect_report(win,w,expected)
	check(journal.events.size()==7,"reopen doesn't replay settlement")
	var saved_gold=w.gold
	w._load_game(true)
	await frames()
	check(w.gold==saved_gold and w.inventory.get(key,0)==before-1,"committed fees and scroll survive reload once")
	check(journal.events.is_empty() and not journal.active and not w.source_save_blocked,"no session history inherited on restore")
	exercise_finished=true
