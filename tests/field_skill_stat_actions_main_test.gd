extends "res://tests/field_ui52_main_test.gd"

## Optional full Main route, using the selected 523/UI52 pack and an
## isolated empty profile. No texture adapter, manual signal or simulated HUD.
func run()->void:
	if OS.get_environment("TWILIGHT_SOURCE_UI").is_empty():
		print("FIELD_UI52_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures},false,"original HUD, stat, skill and map windows on actual Main")))
		quit(0)
		return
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
	await combat(w,h,ui)
	await stats(w,h,ui)
	h._close_workspace()
	await frames(8)
	await skills(w,h,ui)
	h._close_workspace()
	await frames(8)
	await shortcut(w,h,ui)
	await menu_actions(w,h,ui)
	await finish52(w)

func combat(w,h,ui):
	var before=w.self_mode_enabled
	if not await click(ui._combat_scene,"toggle_self"):return
	check(w.self_mode_enabled!=before,"self mode toggled")
	if not await click(ui._combat_scene,"toggle_self"):return
	check(w.self_mode_enabled==before,"self mode restored")
	if not await click(ui._combat_scene,"toggle_auto"):return
	check(w.player.auto_enabled,"AUTO started")
	if not await click(ui._combat_scene,"toggle_auto"):return
	check(not w.player.auto_enabled,"AUTO stopped")
	if not await click(ui._menu_scene,"open_menu"):return
	var menu=[]
	for tile in h.menu_tiles:menu.append(str(tile.name).trim_prefix("MenuTile_"))
	print("FIELD_MENU ",menu)
	# 46 tiles less the six whose screen another original route opens
	# (renewal_hud.ORIGINAL_ROUTE_TILES): 44 on 2026-12-13, then 성 관리
	# (siege523, 12-24) and 랭킹 (ranking, 12-25), both original menu entries.
	check(menu.size()==46-h.ORIGINAL_ROUTE_TILES.size(),"full menu inventory")
	for id in ["restart","source_dungeons","settings","memory_places","auto","status_board","skill_card523","siege523","ranking"]:
		check(menu.count(id)==1,"one tile "+id)
	for id in h.ORIGINAL_ROUTE_TILES:
		check(menu.count(id)==0,"no tile beside its original route: "+id)
	var tile=h.workspace.find_child("MenuTile_restart",true,false)
	h.menu_scroll_view.ensure_control_visible(tile)
	await frames(4)
	await tap(center(tile))
	var dialog=h.get_node_or_null("Root/TwilightConfirmation")
	if check(is_instance_valid(dialog),"restart confirmation"):
		await tap(center(dialog.cancel_button))
		check(h.get_node_or_null("Root/TwilightConfirmation")==null and w.player.is_inside_tree(),"restart cancelled")
	h._close_workspace()
	await frames(8)

func stats(w,h,ui):
	w.stat_points=4
	var badge=ui._char_scene.source_nodes[20060].get_meta("source_button")._input_area
	await tap(center(badge))
	if not check(ui.character_is_open(),"HUD level badge opens character"):return
	if not await click(root,"_stats_tab_requested"):return
	if not await click(root,"_stat_points_requested"):return
	var win=ui.feature_window("stat_points")
	if not check(win!=null and win.is_open(),"real stat window"):return
	var old_str=w.str_stat
	check(not win._projected.is_empty() and win._current==win._projected,"right panel values on entry")
	check_face(win._scene,true)
	if not await click(win._scene,"_maximum",["STR",true]):return
	check(win._projected.get("STR",0)==w._effective_attribute("STR")+4,"project STR only")
	check(win._scene.find_child("Text_Value_Modify",true,false)!=null,"installed Elixir original delta row")
	if not await click(win._scene,"_close_requested"):return
	check(w.stat_points==4 and w.str_stat==old_str,"cancel max unspent")
	check(not win.is_open(),"stat panel dismissed")
	if not ui.character_is_open():
		await tap(center(ui._char_scene.source_nodes[20060].get_meta("source_button")._input_area))
		await frames(10)
		check(ui.character_is_open(),"character reopens")
		if not pick(root,"_stat_points_requested") and not await click(root,"_stats_tab_requested"):return
	if not await click(root,"_stat_points_requested"):return
	win=ui.feature_window("stat_points")
	check(win.staged.is_empty(),"staging cleared on reopen")
	if not await click(win._scene,"_maximum",["STR",true]):return
	check_face(win._scene,false)
	check(win.staged=={"STR":4} and w.stat_points==4 and w.str_stat==old_str,"stage all")
	if not await click(win._scene,"_maximum",["STR",false]):return
	check(win.staged.is_empty() and w.stat_points==4,"unstage")
	if not await click(win._scene,"_step",["DEX",1]):return
	if not await click(win._scene,"_maximum",["STR",true]):return
	check(win.staged=={"STR":3,"DEX":1},"remaining")
	var shown=win._projected.duplicate()
	check(shown.get("근거리 명중",0)>w._melee_accuracy_stat() and shown.get("원거리 명중",0)>w._ranged_accuracy_stat(),"mixed accuracy preview")
	check(w._stat_memo_depth==0 and w._stat_memo.is_empty(),"preview isolated")
	if not await click(win._scene,"_decide"):return
	check(w.stat_points==0 and w.str_stat==old_str+3,"confirmed")
	check(shown==w.investment_sheet({}) and shown.get("근거리 명중",0)==w._melee_accuracy_stat(),"all projected values match committed sheet")

func skills(w,h,ui):
	if not await click(ui._menu_scene,"open_skills"):return
	var win=ui.skill_window()
	if not check(win!=null and win.is_open(),"skill window"):return
	var all=win.records().duplicate()
	for key in ["myth","equip","all"]:
		if not await click(win._scene,"_tab_requested",[key]):return
		check(win.tab==key and win.records()==all.filter(func(row):return win.in_tab(row,key)),"skill rows "+key)
	while win.filling():await process_frame
	for slot in win._slots.values():
		var area=slot.get("area")
		if not area is Control:continue
		var at=center(area)
		var hit=h.original_skill_window_hit_at(at)
		if hit.is_empty():continue
		var source=w.original_skills.catalog
		var base=source.record_for(str(hit.id))
		if base.is_empty():continue
		var skill=source.resolve(base)
		if skill.get("activation")!="active" or skill.get("source523",{}).get("target_kind")!="Enemy" or skill.source523.targeting_type!="SingleObject":continue
		touch(at,true)
		await create_timer(L.DETAIL_HOLD_SECONDS+0.15).timeout
		touch(at,false)
		await frames(6)
		if not check(win.detail_is_open(),"held original detail"):return
		var target=win._detail._target
		if not check(is_instance_valid(target),"target toggle mounted"):return
		var before=[w.mp,w.hp,w.quickslots.duplicate(true)]
		if not await click(target,"_show_target",[true]):return
		var label=target.source_nodes[1184]
		var text="".join(label.get_meta("source_text").source_lines)
		check(label.is_visible_in_tree() and text=="대상 : 적","source label")
		if not await click(target,"_show_target",[false]):return
		check(not label.is_visible_in_tree() and target.source_nodes[2256].is_visible_in_tree(),"collapsed")
		if not await click(win._detail._scene,"_close_pressed"):return
		check(not win.detail_is_open() and win.is_open() and before==[w.mp,w.hp,w.quickslots],"back without cast or reassignment")
		if not await click(win._scene,"_skill_cards_requested"):return
		var cards=ui.feature_window("skill_cards")
		if check(cards!=null and cards.is_open() and not win.is_open(),"skill cards in place of skills"):
			if await click(cards._scene,"_close_requested"):
				check(not cards.is_open() and before==[w.mp,w.hp,w.quickslots],"back from cards without consumption")
		return
	check(false,"active skill")

const MapArea=preload("res://scripts/ui/original_ui/source_main_map_area_tab.gd")

func shortcut(w,h,ui):
	var before=[w.active_map_id,w.gold,w.inventory.get("다이아",0)]
	var mini=h.find_child("FieldMinimap",true,false)
	if not check(mini!=null and mini.is_visible_in_tree() and ui.has_world_map_binding(),"live minimap"):return
	await tap(center(mini))
	await frames(8)
	var map=ui._world_map
	if not check(map.is_open(),"mounted map"):return
	var tab=map.area_tab()
	if check(tab!=null,"original area view"):
		if not await click(map._scene,"zoom",[1]):return
		check(tab.zoom_level()==1,"zoom into NPC controls")
		var old=MapArea.npc_shown.shop
		if await click(map._scene,"toggle_npc_filter",["shop"]):
			check(MapArea.npc_shown.shop!=old,"NPC filter changed")
			await click(map._scene,"toggle_npc_filter",["shop"])
			check(MapArea.npc_shown.shop==old,"NPC filter restored")
		if not await click(map._scene,"zoom",[-1]):return
		check(tab.zoom_level()==0,"zoom out to land filters")
		if await click(map._scene,"_select"):
			check(not tab.selected_area().is_empty(),"area selected")
			if await click(map._scene,"open_area_info"):
				if check(tab.area_info_open(),"area popup"):
					await close_area(map,tab)
		if await click(map._scene,"self_position"):
			check(not tab._player_area().is_empty() and tab.selected_area().get("area_id")==tab._player_area().get("area_id"),"back to current area")
	if check(map._overview!=null,"overview installed"):
		for mode in ["World","Dungeon","Aden"]:
			if not await click(map._scene,"map_tab_pressed",[mode]):break
			check(map._bindings.shown_tab==mode,"tab "+mode)
			if mode=="Aden":continue
			var count=map._overview.markers.size()
			if await click(map._scene,"toggle",["dungeon"]):
				var filtered=map._overview.markers.size()
				await click(map._scene,"toggle",["dungeon"])
				check(filtered<count and map._overview.markers.size()==count,"marker visibility "+mode)
	var shortcut_button=pick(map._scene,"_special_shortcut")
	if not check(shortcut_button!=null,"shortcut visible"):return
	var start=center(shortcut_button)
	touch(start,true)
	await frames(2)
	touch(Vector2(15,50),false)
	await frames(4)
	check(map.is_open() and not ui.dungeon_window_is_open(),"release outside cancels shortcut")
	if not await click(map._scene,"_special_shortcut"):return
	if not check(ui.dungeon_window_is_open() and not map.is_open(),"map to dungeon"):return
	var win=ui.dungeon_window()
	check(win.tab=="special","special destination")
	if not await click(win._scene,"_open_time"):return
	check(win.time_open,"functional special tab")
	if not await click(win._scene,"_close_time"):return
	var close=pick(win._scene,"_close_requested")
	if not check(close!=null,"dungeon close"):return
	var top_right=Vector2(root.get_visible_rect().end.x-24.0,32.0)
	check(Rect2(Vector2.ZERO,close.size).has_point(close.get_global_transform_with_canvas().affine_inverse()*top_right),"source close at edge")
	await tap(top_right)
	check(not ui.dungeon_window_is_open(),"return to field")
	check(before==[w.active_map_id,w.gold,w.inventory.get("다이아",0)],"no charge or travel")

## The popup closes on its X and on the screen around it. The second button
## (Btn_Close) spans the whole screen, so its centre is under the popup's panel.
func close_area(map,tab):
	var buttons=[]
	for n in tab._popup.find_children("*","Node2D",true,false):
		if n.has_meta("source_button") and n.get_meta("source_button")._activation.get_method()=="close_area_info":buttons.append(n.get_meta("source_button")._input_area)
	if not check(buttons.size()==2,"area popup has its X and the screen around it"):return
	buttons.sort_custom(func(a,b):return a.size.x<b.size.x)
	await tap(center(buttons[1]))
	check(tab.area_info_open(),"a touch on the panel keeps the area popup")
	await tap(center(buttons[0]))
	check(not tab.area_info_open(),"area closed")
	if not await click(map._scene,"open_area_info"):return
	if not check(tab.area_info_open(),"area popup again"):return
	await tap(Vector2(24,root.get_visible_rect().size.y*0.5))
	check(not tab.area_info_open() and map.is_open(),"area closed by a touch around it")

func check_face(scene,up):
	for node in scene.find_children("*","Node2D",true,false):
		if not node.has_meta("source_button"):continue
		var button=node.get_meta("source_button")
		if button._activation.get_method()=="_maximum" and button._activation.get_bound_arguments()==["STR",up]:
			check(node.is_visible_in_tree() and node.get_meta("source_display_color",Color.TRANSPARENT).a8>0,"visible max "+str(up))
			return
	check(false,"max facing")

func menu_tile(h,ui,key):
	if h.active_section!="menu":
		if not await click(ui._menu_scene,"open_menu"):return false
	var tile=h.workspace.find_child("MenuTile_"+key,true,false)
	if not check(is_instance_valid(tile) and tile.is_visible_in_tree(),"present "+key):return false
	h.menu_scroll_view.ensure_control_visible(tile)
	await frames(3)
	await tap(center(tile))
	return true

func menu_actions(w,h,ui):
	h._close_workspace()
	await frames(6)
	var start=[w.gold,w.active_map_id]
	if not await menu_tile(h,ui,"content523"):return
	if check(ui.dungeon_window_is_open(),"Escaros dungeon window"):
		var win=ui.dungeon_window()
		check(win.tab=="world" and win.rows.size()==1 and int(win.rows[0].id)==314,"Escaros only")
		var quote=w.content523.escaros_entry_quote()
		if not quote.get("ok",false) and await click(win._scene,"_competition_pressed",[314]):
			check(h.message_label.text==quote.reason and start==[w.gold,w.active_map_id],"blocked Escaros no debit")
		await tap(Vector2(root.get_visible_rect().end.x-24.0,32.0))
	h._close_workspace()
	await frames(6)
	w._finish_background_save(true)
	var path=w.save_path()
	var prior=FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
	# A single unspent point in a disposable profile. Do not call
	# a save routine directly or inject a synthesized signal.
	w.stat_points+=1
	if not await menu_tile(h,ui,"save"):return
	w._finish_background_save(true)
	check(FileAccess.file_exists(path) and FileAccess.get_sha256(path)!=prior,"manual save committed")
