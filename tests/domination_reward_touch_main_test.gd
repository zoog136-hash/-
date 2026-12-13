extends "res://tests/field_ui52_main_test.gd"
## Installed UI52 and 523 data only. Run with a disposable empty XDG_DATA_HOME.
## No reward method calls or synthetic control signals.
func run() -> void:
	if OS.get_environment("XDG_DATA_HOME").is_empty() or FileAccess.file_exists("user://twilight_v20_save.json"):
		quit(2)
		return
	root.size=Vector2i(2408,1080)
	var w=load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene=w
	w.set_process(false)
	w.save_timer=-100000
	if check(QA.enter_game(w),"isolated Main"):
		await frames()
		w.player.set_physics_process(false)
		w.field_population.set_process(false)
		w.player.auto_enabled=false
		w._clear_monsters()
		await QA.wait_for_aden_source(self,w)
		await frames(8)
		var ui=w.hud.original_main_ui_controller
		if check(is_instance_valid(ui),"installed original UI"):
			await inspect_reward(w,ui)
	print("DOMINATION_REWARD_TOUCH_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	w.queue_free()
	await frames(3)
	quit(0 if failures.is_empty() else 1)

func inspect_reward(w: Node,ui: Node) -> void:
	if not await click(ui._menu_scene,"open_menu"):return
	var tile:Control=w.hud.workspace.find_child("MenuTile_domination_stone",true,false)
	if not check(is_instance_valid(tile),"domination menu"):return
	w.hud.menu_scroll_view.ensure_control_visible(tile)
	await frames(4)
	await tap(center(tile))
	if not check(ui.domination_window_is_open(),"original stone window"):return
	var view=ui._domination_window
	if not await click(view._scene,"_select_tab",["quest"]):return
	if not check(view._tab=="quest","quest tab selected"):return
	var before:=JSON.stringify([w.gold,w.inventory,w.item_instances])
	var record:Dictionary=w._catalog_item_from_source_id("m523:item:323853")
	for attempt in 2:
		if not await click(view._scene,"_reward_info",[323853]):return
		if not check(ui.item_tooltip_is_open(),"original reward tooltip on tap"):return
		check(ui.item_tooltip().reference==record.get("name","m523:item:323853"),"selected fragment identity")
		if not await click(view._scene,"_reward_info",[323853]):return
		check(not ui.item_tooltip_is_open(),"dismiss on repeated tap")
		check(view.is_open() and view._tab=="quest","stay on the quest")
		check(before==JSON.stringify([w.gold,w.inventory,w.item_instances]),"no grant or charge")
