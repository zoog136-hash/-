extends "res://tests/field_ui52_main_test.gd"

## Fresh profile with the original pack and UI52. Never touch a player's save.
func run() -> void:
	if FileAccess.file_exists("user://twilight_v20_save.json") or OS.get_environment("XDG_DATA_HOME").is_empty():
		quit(2)
		return
	root.size=Vector2i(2048,919)
	var w: Node=load("res://Main.tscn").instantiate()
	root.add_child(w)
	w.set_process(false)
	w.save_timer=-100000
	check(QA.enter_game(w),"entry")
	for i in 200:
		if w.hud.original_main_ui_controller!=null and w.loading_readiness().get("ready",false): break
		await process_frame
	await frames(14)
	w.player.set_physics_process(false)
	w.field_population.set_process(false)
	w._clear_monsters()
	var hud: Node=w.hud
	print("PLAY_VILLAGE ",w.field_map.is_safe(w.player.global_position)," ",w._source_combat_targets_hidden())
	check(w.field_map.is_safe(w.player.global_position),"original village")
	w.level=85
	w._update_hud()
	await frames(4)
	await palette(w,hud)
	await support(w,hud)
	await test_zone(w,hud)
	await finish52(w)

func palette(w: Node,hud: Node) -> void:
	var controller: Object=hud.original_main_ui_controller
	var button: Node=controller._menu_scene.source_nodes[preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd").SKILL]
	await tap(center(button.get_meta("source_button")._input_area))
	await frames(16)
	if not check(controller.skill_window_is_open(),"skill window touch"):return
	var win: Object=controller.skill_window()
	var seen: Dictionary={}
	for page in 7:
		for index: int in win._slots:
			var slot: Dictionary=win._slots[index]
			var at:=center(slot.area)
			var hit:Dictionary=hud.original_skill_window_hit_at(at)
			if hit.get("id")!=slot.id:continue
			var rec: Dictionary=win._records[index]
			var original: Dictionary=preload("res://scripts/loot/current523_item_grade.gd").color_info(rec)
			if not original.ok or seen.has(original.grade_id):continue
			var mp_before:int=w.mp
			await tap(at)
			if not check(win.name_hint!=null and win.name_hint.text==str(rec.name),"specific skill selected"):continue
			var expected: Color=original.color
			check(win.name_hint.get_theme_color("font_color").to_html(false)==expected.to_html(false),"label palette")
			var line: Object=win._line_desc
			if is_instance_valid(line._scene):
				var rgb: Array=line._scene.source_nodes[line.TITLE].get_meta("source_rgba")
				check(rgb.slice(0,3)==[expected.r8,expected.g8,expected.b8],"authored line palette")
			check(w.mp==mp_before,"name inspection never spends")
			seen[original.grade_id]=expected.to_html(false)
			if seen.size()>=3:break
		if seen.size()>=3 or win._scroll<=win._scroll_min:break
		var mid:Vector2=center(win._scroll_area())
		await gesture(mid+Vector2(0,94),mid-Vector2(0,94),0.0,6)
	print("PLAY_GRADE ",seen)
	check(seen.size()>=2,"visible original palette")
	controller.close_skill_window()
	await frames(6)

func support(w: Node,hud: Node) -> void:
	var catalog: Object=w.original_skills.catalog
	w.level=85
	for record: Dictionary in catalog.class_records():
		if record.get("activation")=="active":catalog.learned[str(record.id)]=1
	w._rebuild_skill_record_index()
	w.mp=w._effective_max_mp()
	w.hp=w._effective_max_hp()
	w.skill_cooldowns.clear()
	w.skill_global_cooldown=0.0
	var chosen: Dictionary={}
	for record: Dictionary in catalog.class_records():
		if record.get("mode")!="buff" or not catalog.permitted(record) or not w.original_skills.auto_wants(record): continue
		if not w._quickslot_auto_allowed({"kind":"skill","id":str(record.name)}):continue
		chosen=record
		break
	if not check(not chosen.is_empty(),"available original self buff"):return
	var pos:=empty_visible(w,hud)
	if not check(pos>=0,"vacant slot"):return
	w._on_quickslot_assignment_requested(hud.quickslot_index(pos),"skill",str(chosen.name))
	await frames(6)
	var pt:=center(slot_control(hud,pos))
	var mp:int=w.mp
	await tap(pt)
	print("PLAY_BUFF ",chosen.id," ",mp," ",w.mp," ",w.active_skill_buffs.has(chosen.name))
	check(w.active_skill_buffs.has(chosen.name) and w.pending_attack.is_empty(),"manual village buff")
	var paid:int=w.mp
	await tap(pt)
	check(w.mp==paid,"cooldown respected")
	w.active_skill_buffs.erase(chosen.name)
	w.skill_cooldowns.clear()
	w.skill_global_cooldown=0.0
	w.mp=w._effective_max_mp()
	await gesture(pt,pt+Vector2(0,L.AUTO_DISTANCE+20),0.0,5)
	w._run_auto_buff_quickslots(1.0)
	check(w.active_skill_buffs.has(chosen.name) and w.pending_attack.is_empty(),"automatic village buff")
	hud.quickslot_edit_requested.emit("clear",hud.quickslot_index(pos),-1)
	await frames(4)
