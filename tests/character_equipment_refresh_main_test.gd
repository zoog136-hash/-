extends "res://tests/character_equipped_tap_detail_main_test.gd"
## Separate, blank profile. Use installed 523/UI52 and the normal Main entry.
const SLOTS=preload("res://scripts/ui/original_ui/source_main_character_equipment_bindings.gd")
const VIEW=preload("res://scripts/ui/original_ui/source_main_character_view.gd")

func run() -> void:
	if not "--source523-pack=" in " ".join(OS.get_cmdline_user_args()):
		print("EQUIP_REFRESH_RESULT ",JSON.stringify({"checks":0,"failures":[],"skipped":true,"skip_reason":"needs the original character window and gear"}))
		quit()
		return
	if OS.get_environment("XDG_DATA_HOME").is_empty() or FileAccess.file_exists("user://twilight_v20_save.json"):
		quit(2)
		return
	root.size=Vector2i(2408,1080)
	w=load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene=w
	w.set_process(false)
	w.save_timer=-100000
	check(QA.enter_game(w,"기사"),"Main entry")
	hud=w.hud
	w.field_population.set_process(false)
	w.player.set_physics_process(false)
	w._clear_monsters()
	w._clear_drops()
	w.level=85
	await frames(18)
	if check(is_instance_valid(hud.original_main_ui_controller),"original HUD"):await probe(hud.original_main_ui_controller)
	w.queue_free()
	await frames()
	print("EQUIP_REFRESH_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func enhance_shown(view: RefCounted, slot: String) -> String:
	var node: Node2D=view._live_slots[slot].slot.source_nodes.get(SLOTS.AMOUNT)
	return str(node.get_meta("source_text").original_options.text) if node!=null and node.visible else ""

## 1SET holds a +8 weapon, 2SET a +3 one: the open page follows the SET buttons.
func _switch_sets(view: RefCounted, first: String) -> void:
	check(w.switch_equipment_set(1).get("ok",false),"2SET opens with the worn weapon")
	w._unequip_item_reference(first)
	var second: String=await equip_weapon()
	if not check(not second.is_empty() and second!=first,"another weapon is worn"):return
	w.item_instances[second.get_slice("@@@",1)]["level"]=3
	w.mark_ownership_changed()
	w._update_hud()
	check(enhance_shown(view,"weapon")=="+3","2SET shows its own weapon's +3: "+enhance_shown(view,"weapon"))
	for turn: Array in [[0,"+8",first],[1,"+3",second],[0,"+8",first]]:
		var pressed: Dictionary=view._equipment_set_requested(turn[0])
		check(pressed.get("ok",false) and w.equipped_items.weapon.instance_id==turn[2].get_slice("@@@",1) and enhance_shown(view,"weapon")==turn[1],"%dSET shows %s: %s" % [turn[0]+1,turn[1],enhance_shown(view,"weapon")])

func probe(controller: Node) -> void:
	var ref:=await equip_weapon()
	if not check(not ref.is_empty(),"physical weapon"):return
	controller.close_inventory()
	controller.close_item_tooltip()
	hud._close_workspace()
	await frames()
	var field=w.field_map
	if field!=null and field.is_safe(w.player.global_position):
		var pack: String=""
		for arg in args():
			if arg.begins_with("--source523-pack="):pack=arg.trim_prefix("--source523-pack=")
		for origin in field._source_chunks:
			var member: String=field._source_chunks[origin]
			if not FileAccess.file_exists(pack.path_join("maps/originals/Map/Aden").path_join(member.get_file())):continue
			var p=field.coordinates.to_world(Vector2(origin)+Vector2(32,32))
			var offer=field.nearest_clear_point(p,24,func(pt):
				return not field.is_safe(pt) and field.point_clear(pt+Vector2(14,0),4.0))
			if offer.ok:
				w.player.global_position=offer.position
				w.player.clear_click_path()
				# As every jump of the game: a gliding camera shows places without a map,
				# and the original field closes there.
				w.player.camera.reset_smoothing()
				w.player.camera.force_update_scroll()
				break
	check(field!=null and not field.is_safe(w.player.global_position),"walkable field outside village")
	w.player.set_auto_enabled(true)
	hud.open_character()
	await frames(32)
	if not check(controller.character_is_open(),"character opens"):return
	var view: RefCounted=controller._character_view
	var slot:=button_for(view._scene,"activate",["weapon"])
	if not check(is_instance_valid(slot),"occupied weapon slot"):return
	await tap(center(slot))
	if not check(controller.item_tooltip_is_open() and controller.item_tooltip().reference==ref,"physical detail"):return
	var target: TwilightMonster=load("res://scenes/Monster.tscn").instantiate()
	w.monsters_root.add_child(target)
	target.setup({"name":"UI refresh","hp":900000,"ac":0},w.player,w,null)
	target.set_physics_process(false)
	target.global_position=w.player.global_position+Vector2(14,0)
	target.melee_accuracy=2000
	target.player_hit.connect(w._on_player_hit)
	w.hp=1000
	var initial_hp: int=w.hp
	var start_root: int=view._scene.get_instance_id()
	var detail_id: int=controller.item_tooltip()._scene.get_instance_id()
	var changes:=0
	var restarts:=0
	var root_id:=start_root
	var attacks:=0
	var least_alpha:=1.0
	for i in 3:
		w.auto_target=target
		w.selected_monster=target
		w._auto_target_refresh_ms=Time.get_ticks_msec()+10000
		w.auto_attack_timer=0.0
		w._run_auto_hunt()
		if not w.pending_attack.is_empty():
			w.player.attack_strike.emit(w.pending_attack.id)
			w.player.cancel_attack()
			attacks+=1
		w.rng.seed=70+i
		target.player_hit.emit(target,35,"melee")
		w.active_item_buffs["equipment_test"]={"remaining":2.0,"attack_speed":1}
		w._publish_timed_buff_hud()
		w._tick_item_buffs(3.0)
		w._update_hud()
		if view._scene.get_instance_id()!=root_id: changes+=1
		root_id=view._scene.get_instance_id()
		if view._scene.playback_status().playing:restarts+=1
		var n: Node=view._scene.project_player([VIEW.PROJECT]).player.source_nodes[22036]
		while n is CanvasItem:
			least_alpha=minf(least_alpha,n.get_meta("source_rgba",[0,0,0,255])[3]/255.0)
			n=n.get_parent()
		await frames(4)
	evidence={"attacks":attacks,"incoming":initial_hp-w.hp,"root_replacements":changes,"restarts":restarts,"min_alpha":least_alpha,"hits":target.damage_hit_count}
	check(w.player.auto_enabled and attacks>0 and target.damage_hit_count>0 and w.hp<initial_hp,"AUTO and incoming damage")
	check(changes==0 and restarts==0 and least_alpha>0.99,"no panel replacement, fade or animation replay")
	check(controller.item_tooltip_is_open() and controller.item_tooltip().reference==ref and controller.item_tooltip()._scene.get_instance_id()==detail_id,"same detail")
	check(is_instance_valid(slot),"same weapon input")
	w.player.set_auto_enabled(false)
	controller.close_item_tooltip()
	await frames()
	# The initial press belongs to the old lock state. Release after the
	# item's action changes must not trigger either action.
	var point:=center(button_for(view._scene,"activate",["weapon"]))
	touch(point,true)
	await process_frame
	w._set_item_locked(ref,true)
	touch(point,false)
	await frames()
	check(w.ui_preferences.item_locks.has(ref) and not controller.item_tooltip_is_open() and view._scene.get_instance_id()==start_root,"lock change preserves panel, cancels stale press")
	w._set_item_locked(ref,false)
	await frames()
	await tap(center(button_for(view._scene,"activate",["weapon"])))
	var use:=tooltip_button("ToolTip_Button/Repair_On/Button")
	if not check(is_instance_valid(use),"unequip action"):return
	await tap(center(use))
	await frames()
	check(w.equipped_items.get("weapon",{}).is_empty() and button_for(view._scene,"activate",["weapon"])==null,"weapon slot empties")
	check(view._scene.get_instance_id()==start_root,"unequip retains root")
	var sibling:=button_for(view._scene,"empty_slot",["helmet","Slot_Helmet"])
	w._equip_reference_in_slot(ref,"weapon")
	await frames()
	check(is_instance_valid(button_for(view._scene,"activate",["weapon"])) and is_instance_valid(sibling) and view._scene.get_instance_id()==start_root,"re-equip changes only the weapon")
	# The worn item's +N on the original gold Text_Amount, only in its slot.
	var id: String=ref.get_slice("@@@",1)
	var worn_slot: Node2D=view._live_slots.weapon.slot
	var helmet_text: Node=view._live_slots.helmet.slot.source_nodes[SLOTS.AMOUNT]
	check(int(w.item_instances[id].get("level",0))==0 and enhance_shown(view,"weapon")=="" and enhance_shown(view,"helmet")=="","+0 and an empty slot show no number")
	for level: int in [7,10,0,8]:
		w.item_instances[id]["level"]=level
		w.mark_ownership_changed()
		w._update_hud()
		check(enhance_shown(view,"weapon")==("+%d" % level if level>0 else ""),"an open page follows +%d: %s" % [level,enhance_shown(view,"weapon")])
	check(view._live_slots.weapon.slot==worn_slot and view._live_slots.helmet.slot.source_nodes[SLOTS.AMOUNT]==helmet_text and not helmet_text.visible and view._scene.get_instance_id()==start_root,"only the weapon's number changed")
	w._unequip_item_reference(ref)
	w._update_hud()
	check(enhance_shown(view,"weapon")=="","an emptied slot drops the number")
	w._equip_reference_in_slot(ref,"weapon")
	w._update_hud()
	check(enhance_shown(view,"weapon")=="+8","and shows it again when worn")
	await _switch_sets(view,ref)
	controller.close_character()
	hud.open_character()
	check(enhance_shown(view,"weapon")=="+8","a reopened window shows it at once")
	# Read as it opens: the entrance is 12 frames of the original clip, over
	# within three slow frames.
	check(controller.character_is_open() and view._scene.get_instance_id()!=start_root and view._scene.playback_status().playing,"real reopen plays entrance")
	var first: float=view._scene.playback_status().frame
	await create_timer(1.0,true,false,true).timeout
	await frames(2)
	var ended: Dictionary=view._scene.playback_status()
	check(controller.character_is_open() and not ended.playing and ended.frame>first,"the entrance runs to its end once: %s -> %s" % [first,ended.frame])
