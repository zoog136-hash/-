extends "res://tests/field_ui52_main_test.gd"

## Optional full Main route, using the selected 523/UI52 pack and an
## isolated empty profile. No texture adapter, manual signal or simulated HUD.
func run()->void:
	if FileAccess.file_exists("user://twilight_v20_save.json") or OS.get_environment("XDG_DATA_HOME").is_empty():
		quit(2)
		return
	root.size=Vector2i(2048,919)
	var w=load("res://Main.tscn").instantiate()
	root.add_child(w)
	w.set_process(false)
	w.save_timer=-100000
	check(QA.enter_game(w),"entry")
	for i in 200:
		if w.hud.original_main_ui_controller!=null and w.loading_readiness().get("ready",false):break
		await process_frame
	await frames(12)
	w.player.set_physics_process(false)
	w.field_population.set_process(false)
	var h=w.hud
	var ui=h.original_main_ui_controller
	await locks(w,h,ui)
	await finish52(w)

const CARD=15551
const ID="card:15551"
const OTHER=15561

var refused=false

func refuse(_path: String,_payload: Dictionary)->Error:
	refused=true
	return ERR_CANT_CREATE

func locks(w,h,ui):
	var c=w.skill_cards523
	var amount=int(c.merge_rule(1).SourceAmount)
	var grant=[OTHER,OTHER]
	for i in amount+1:grant.append(CARD)
	var acquired=c.acquire(grant)
	if not check(acquired.get("ok",false),"grant actual deck "+str(acquired.get("reason",""))):return
	var quote=c.merge_quote(1,{ID:amount})
	if not check(quote.get("ok",false),"quote "+str(quote.get("reason",""))):return
	var feed=c.levelup_quote(OTHER,{ID:1},false)
	if not check(feed.get("ok",false),"valid feed before locking"):return
	var before=[w.gold,w.hp,w.mp,w.quickslots.duplicate(true),c.export_state().duplicate(true)]
	if not await click(ui._menu_scene,"open_skills"):return
	var win=ui.skill_window()
	if not check(win!=null and win.is_open(),"skill window"):return
	while win.filling():await process_frame
	for slot in win._slots.values():
		var area=slot.get("area")
		if not area is Control:continue
		var at=center(area)
		var hit=h.original_skill_window_hit_at(at)
		if hit.get("id","")!=c.skill_key(CARD):continue
		touch(at,true)
		await create_timer(L.DETAIL_HOLD_SECONDS+0.15).timeout
		touch(at,false)
		await frames(6)
		if not check(win.detail_is_open(),"long hold skill"):return
		var detail=win._detail
		if not check(is_instance_valid(detail._locks),"authored lock pair"):return
		var off=pick(detail._locks,"_change_lock")
		if not check(off!=null and not detail._locks.source_nodes[13020].is_visible_in_tree(),"unlocked detail"):return
		var start=center(off)
		touch(start,true)
		drag(start+Vector2(90,0),Vector2(90,0))
		touch(start+Vector2(90,0),false)
		await frames(6)
		check(not c.material_locked(CARD),"release outside cancels")
		if not await click(detail._locks,"_change_lock"):return
		if not check(c.material_locked(CARD) and detail._locks.source_nodes[13020].is_visible_in_tree(),"skill lock touch"):return
		check(h.message_label.text.contains("잠금 상태에서는 합성"),"the lock says what it does: "+h.message_label.text)
		check(not c.material_locked(OTHER),"other card unchanged")
		check(not c.merge_execute(quote.token).ok and not c.merge_preview(1).ok,"stale and auto merge blocked")
		check(not c.levelup_execute(feed.token).ok and not c.levelup_quote(OTHER,{ID:1},false).ok,"locked feed blocked")
		if not await click(detail._scene,"_close_pressed"):return
		if not await click(win._scene,"_skill_cards_requested"):return
		var cards=ui.feature_window("skill_cards")
		if not check(cards!=null and cards.is_open(),"cards open"):return
		if not await select_card(cards,CARD):return
		if not check(pick(cards._scene,"_change_lock",[false])!=null,"locked on second screen"):return
		var durable=FileAccess.get_sha256(w.save_path())
		w.equipment_collections.test_save_writer=refuse
		var tapped=await click(cards._scene,"_change_lock",[false])
		w.equipment_collections.test_save_writer=Callable()
		check(refused and not durable.is_empty() and FileAccess.get_sha256(w.save_path())==durable,"actual rejected write, save unchanged")
		if not tapped:return
		check(c.material_locked(CARD) and pick(cards._scene,"_change_lock",[false])!=null,"save failure retains face and protection")
		if not await click(cards._scene,"_change_lock",[false]):return
		check(not c.material_locked(CARD) and c.merge_preview(1).ok,"unlocked eligible again")
		check(h.message_label.text.contains("잠금이 해제되어"),"and so does unlocking: "+h.message_label.text)
		check(before==[w.gold,w.hp,w.mp,w.quickslots,c.export_state()],"no payment, card consumption, cast or slot change")
		if not await click(cards._scene,"_change_lock",[true]):return
		if not await select_card(cards,OTHER):return
		check(pick(cards._scene,"_change_lock",[true])!=null,"different ID unlock face")
		if not await click(cards._scene,"_enchant"):return
		if not check(cards.tab=="enchant" and cards.last_result.filled.books==1,"locked copies excluded from feed"):return
		if not await click(cards._scene,"_auto_feed"):return
		check(cards.feed=={"card:15561":1},"auto excludes locked materials")
		if not await click(cards._scene,"_clear_feed"):return
		check(cards.feed.is_empty(),"clear without paying")
		if not await click(cards._scene,"_tab",["skill"]):return
		if not await click(cards._scene,"_tab",["compose"]):return
		if not await select_card(cards,CARD):return
		check(cards.registered.is_empty(),"manual lock rejection")
		if not await click(cards._scene,"_auto_register"):return
		check(cards.registered.is_empty(),"no complete set of unlocked materials")
		if not await click(cards._scene,"_tab",["skill"]):return
		if not await select_card(cards,CARD):return
		if not await click(cards._scene,"_change_lock",[false]):return
		if not await click(cards._scene,"_tab",["compose"]):return
		if not await click(cards._scene,"_auto_register"):return
		check(cards.registered=={ID:amount},"unlocked copies register normally")
		if not await click(cards._scene,"_tab",["skill"]):return
		if not await select_card(cards,CARD):return
		if not await click(cards._scene,"_change_lock",[true]):return
		if not await click(cards._scene,"_close_requested"):return
		check(not cards.is_open() and before==[w.gold,w.hp,w.mp,w.quickslots,c.export_state()],"registration never paid")
		w.ui_preferences.erase(c.LOCKS)
		w._load_game(true)
		await frames(8)
		check(c.material_locked(CARD) and not c.material_locked(OTHER),"reload exact protection")
		check(c.export_state()==before[4],"same deck after reload")
		if not await click(ui._menu_scene,"open_skills"):return
		win=ui.skill_window()
		if not await click(win._scene,"_skill_cards_requested"):return
		cards=ui.feature_window("skill_cards")
		if not await select_card(cards,CARD):return
		check(pick(cards._scene,"_change_lock",[false])!=null,"saved lock on reopen")
		await click(cards._scene,"_close_requested")
		return
	check(false,"mapped skill hit")

func select_card(cards,id):
	for state in cards._scrolls.values():
		if not state.has("skill_grid"):continue
		for index in state.mounted:
			if state.skill_grid[index].card_id!=id:continue
			var out={}
			cards._bind(cards.SLOT,"",[],{},out)
			var found=cards._locate(state.mounted[index],out,"Panel/Panel_Slot")
			var panel=found.player.source_nodes[found.offset]
			await tap(center(panel.get_node("SourceContentOrigin/OriginalSourceInput")))
			if cards.tab=="compose":return true
			return check(cards.selected==index and cards._card().card_id==id,"card selected")
	return check(false,"held card in grid")
