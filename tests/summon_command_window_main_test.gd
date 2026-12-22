extends "res://tests/skill_material_engraved_main_test.gd"
## 소환수 명령 창 (source_main_summon_command_window) on actual Main: a learned
## 서먼 가디언 is really cast, then every order of summon_service.command() is
## given by touch on the original Set_T_Cen_TargetLayout_Summon buttons.
## Without a summon, and for 공격 without a living target, the existing refusal
## is shown and nothing changes. The panel lies clear of the original skill
## detail and the quick slots. Without the pack the window must decline.
## Screens: -- --capture-dir=<dir>
const WINDOW := preload("res://scripts/ui/original_ui/source_main_summon_command_window.gd")
const POSITIONS := preload("res://tests/active_source_test_positions.gd")
var capture_dir: String = ""
var window: RefCounted

func run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="): capture_dir = arg.trim_prefix("--capture-dir=")
	snapshot_user("user://")
	root.size = Vector2i(2000,897)
	for full: String in user_files:
		if full.get_file().begins_with("twilight_v20_save"): DirAccess.remove_absolute(full)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if check(QA.enter_game(world,"마법사"),"normal Main entry"):
		await frames(10)
		var ctl: Variant = world.hud.get("original_main_ui_controller")
		pack_mode = is_instance_valid(ctl) and ctl.get("_pack") != null and not WINDOW.read_record().is_empty()
		window = WINDOW.new()
		if pack_mode: await _orders(ctl)
		else:
			var refused: Dictionary = window.open(null,root,world,world.hud)
			check(not refused.ok and not refused.handled and not window.is_open(), "no pack: the window declines")
		window.close()
	print("SUMMON_COMMAND_WINDOW_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"metrics":metrics}, pack_mode, "original summon order buttons")))
	world.queue_free()
	await frames(2)
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func _capture(label: String) -> void:
	if capture_dir.is_empty(): return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(capture_dir)
	root.get_texture().get_image().save_png(capture_dir.path_join(label+".png"))

func _press(order: String) -> void:
	world.hud.message_label.text = ""
	await tap(button_point(window._marks[order].button))

func _refused() -> bool:
	return str(world.hud.message_label.text) == "소환수 또는 공격 대상 없음"

func _covered(order: String) -> bool:
	var mark: Dictionary = window._marks[order]
	return (mark.player.source_nodes[mark.block] as CanvasItem).visible

func _ringed() -> Array:
	return window._marks.keys().filter(func(order: String) -> bool: return window._marks[order].ring.is_visible_in_tree())

## The ring and the walking picture sit on their own buttons.
func _centred(order: String) -> bool:
	var ring: Vector2 = window._marks[order].ring.get_global_transform_with_canvas().origin
	return ring.distance_to(button_point(window._marks[order].button)) < 2.0

## Screen rectangle of everything `node` takes touches on.
func _touch_rect(node: Node) -> Rect2:
	var result := Rect2()
	for control: Node in node.find_children("*","Control",true,false):
		if not control.is_visible_in_tree() or control.mouse_filter != Control.MOUSE_FILTER_STOP: continue
		var rect: Rect2 = control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO,control.size)
		result = rect if not result.has_area() else result.merge(rect)
	return result

func _texts(node: Node) -> Array:
	var result: Array = []
	for child: Node in node.find_children("*","Node2D",true,false):
		if child.has_meta("source_text") and child.is_visible_in_tree(): result.append(str(child.get_meta("source_text").original_options.text))
	return result

func _settle() -> void:
	# Btn_On runs 41 frames at 60/s.
	for step: int in 240:
		await process_frame
		if not window._scene._playing: break
	await frames(4)

func _cast(guardian: Dictionary) -> void:
	world._clear_combat_actions()
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0
	world.hp = world._effective_max_hp()
	world.max_mp = maxi(world.max_mp,999); world.mp = 999
	var items: Dictionary = service.catalog.resolve(guardian).get("items",{})
	for item: String in items: world.inventory[item] = int(items[item])*10
	check(world._cast_job_skill(str(guardian.name)),"서먼 가디언 is cast")

func _orders(ctl: Node) -> void:
	var parent: Node = ctl._coordinates
	service = world.original_skills
	var summons: Object = service.summons
	world.set_process(false)
	world.player.set_physics_process(false)
	world.player.set_auto_enabled(false)
	world._clear_monsters()
	world.level = 90; world.max_hp = 5000
	var arena: Vector2 = POSITIONS.combat(world,[Vector2(30,0),Vector2(10,0)])
	if not check(arena.is_finite(),"combat ground"): return
	world.player.global_position = arena
	var guardian: Dictionary = service.catalog.record_for("서먼 가디언")
	world.inventory[str(guardian.book_name)] = 1
	if not check(service.catalog.learn(str(guardian.id)),"서먼 가디언 is learned from its book"): return
	await frames(30)
	# --- no summon: every button is covered and refuses.
	var t0: int = Time.get_ticks_usec()
	var opened: Dictionary = window.open(ctl._pack,parent,world,world.hud)
	metrics["open_ms"] = snappedf((Time.get_ticks_usec()-t0)/1000.0,0.1)
	if not check(opened.ok and opened.handled and window.is_open() and not opened.active,"the original scene opens without a summon: "+str(opened)): return
	metrics["nodes"] = window._scene.find_children("*","",true,false).size()
	await _settle()
	await _capture("1_no_summon")
	for order: String in window._marks:
		await _press(order)
		check(_refused() and _covered(order) and not summons.active(),"without a summon "+order+" is refused")
	check(_ringed().is_empty(),"no order is marked without a summon")
	# --- a cast summon while the panel stays open.
	world.selected_monster = null
	_cast(guardian)
	if not check(summons.active(),"the guardian stands in the world"): return
	for wait: int in 120:
		await process_frame
		if _ringed() == ["guard"]: break
	check(_ringed() == ["guard"] and not _covered("guard") and _covered("attack"),"the panel follows the new summon: guard marked, 공격 covered without a target")
	check(window._marks.keys().all(_centred),"each ring lies on its own button")
	var texts: Array = _texts(window._scene)
	for text: String in ["공격","방어","휴식","해제","따라오기","서먼 가디언",str(world.character_display_name)]:
		check(text in texts,"the panel shows "+text+": "+str(texts))
	await _press("attack")
	check(_refused() and summons.order == "guard","공격 without a target is refused and keeps the order")
	for order: String in ["follow","stay","guard"]:
		await _press(order)
		check(summons.order == order and _ringed() == [order] and str(world.hud.message_label.text).is_empty(),"touch gives "+order)
	var dummy: Node = MONSTER.instantiate()
	world.monsters_root.add_child(dummy)
	dummy.setup({"name":"소환 명령 검증 NPC","hp":1000000,"lv":1,"ac":0,"mr":0,"atk":1},world.player,world,null)
	dummy.global_position = arena+Vector2(30,0)
	dummy.set_physics_process(false)
	world.selected_monster = dummy
	await _press("attack")
	check(summons.order == "attack" and _ringed() == ["attack"] and not _covered("attack") and summons.choose_target() == dummy,"공격 sends it at the selected monster")
	await _capture("2_attack")
	await _press("follow")
	dummy.dead = true
	await _press("attack")
	check(_refused() and summons.order == "follow","a dead target is refused")
	dummy.dead = false
	# --- beside the original skill detail and the quick slots.
	var skill_window: Dictionary = ctl.try_open_skill_window()
	if check(skill_window.get("ok",false) and ctl.show_original_skill_detail(guardian),"the original skill detail opens"):
		await _settle()
		await frames(20)
		var panel: Rect2 = _touch_rect(window._scene)
		var detail: Rect2 = _touch_rect(ctl.skill_window()._detail._scene)
		metrics["panel"] = str(panel); metrics["detail"] = str(detail)
		check(panel.has_area() and detail.has_area() and panel.end.x < detail.position.x and root.get_visible_rect().encloses(panel),"the panel lies left of the detail")
		for index: int in world.hud.v20_quickslot_buttons.size():
			var slot: Control = world.hud.original_quickslot_control(index)
			if slot != null: check(not panel.intersects(slot.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,slot.size)),"quick slot %d stays free" % index)
		await _capture("3_with_detail")
		await _press("stay")
		check(summons.order == "stay" and ctl.skill_window().detail_is_open(),"an order leaves the detail open")
		ctl.skill_window().close_detail()
		ctl.close_skill_window()
	# --- a freed target, then 소환 해제.
	dummy.free()
	await _press("attack")
	check(_refused() and summons.order == "stay","a removed target is refused")
	await _press("dismiss")
	check(not summons.active() and window.is_open() and _ringed().is_empty() and _covered("dismiss"),"해제 dismisses the summon")
	await _press("dismiss")
	check(_refused(),"a second 해제 is refused")
	window.close()
	check(not window.is_open(),"close removes the panel")
	await _capture("4_closed")
