extends "res://tests/expedition_storage_touch_main_test.gd"
## 코인 단지 of 마법인형 탐험 (#116032) and 성물 제단 (#268982) by real touches on
## actual Main: taken from the original storage, tapped in the original bag until
## they open, the quantity keypad, and a reload.
const MARKER="COIN_POT_TOUCH_RESULT"
const TOP_MENU=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const POPUP=preload("res://scripts/ui/original_ui/source_main_drop_popup.gd")
const POTS={"116032:1:0":"마법인형 제작 코인","268982:1:0":"성물 제작 코인"}

func _initialize()->void:
	if PRESENCE.absent(self,MARKER,"coin pots touched on actual Main"):return
	super()

func run()->void:
	if FileAccess.file_exists("user://twilight_v20_save.json"):
		printerr("COIN_POT_TOUCH_FAIL a profile without a save is required")
		quit(2)
		return
	root.size=Vector2i(2048,919)
	w=load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene=w
	w.set_process(false)
	w.save_timer=-100000
	if check(QA.enter_game(w),"Main"):
		w.player.set_physics_process(false)
		w.field_population.set_process(false)
		w._clear_monsters()
		await QA.wait_for_aden_source(self,w)
		await frames()
		await pots()
	print(MARKER," ",JSON.stringify({"checks":checks,"failures":failures}))
	w.queue_free()
	await frames(3)
	quit(0 if failures.is_empty() else 1)

func held(name: String)->int:
	return int(w.inventory.get(name,0))

func open_bag()->bool:
	if w.hud.original_inventory_is_open():return true
	var node: Variant=w.hud.original_main_ui_controller._menu_scene.source_nodes.get(TOP_MENU.INVENTORY)
	if not check(is_instance_valid(node) and node.has_meta("source_button"),"bag button"):return false
	await tap(center(node.get_meta("source_button")._input_area))
	await frames(3)
	return check(w.hud.original_inventory_is_open(),"the bag opens")

## The first tap selects the slot, the second one uses it.
func use(name: String)->bool:
	w.item_use_cooldowns.clear()
	for step: int in 2:
		var slot: Control=null
		var hits: Dictionary=w.hud.original_main_ui_controller._inventory_view._hits
		for key: String in hits:
			if key==name or key.begins_with(name+"@@@"):slot=hits[key].get("control")
		if not check(is_instance_valid(slot) and slot.is_visible_in_tree(),"slot of %s (tap %d): %s"%[name,step+1,hits.keys()]):return false
		await tap(center(slot))
		await frames(3)
	return true

func pots()->void:
	var rt: RefCounted=w.expedition_local
	rt.state.storage={}
	rt.state.storage_order=POTS.keys()
	for key: String in POTS:rt.state.storage[key]=3
	if not check(w._save_game(true)==OK,"found pots are saved"):return
	var view: Variant=await open_storage_view(w.hud.original_main_ui_controller,w.hud)
	if not is_instance_valid(view) or not await click(view._scene,"_storage") or not check(view.popup=="storage","original storage"):return
	if not await click(view._scene,"_take_storage"):return
	check(rt.state.storage.is_empty(),"모두 받기 takes both kinds: %s"%[rt.state.storage])
	w.hud._close_workspace()
	await frames()
	for key: String in POTS:
		var coin: String=POTS[key]
		var old: String=rt.inventory_name(key)
		var name: String=str(w.source_item_record(int(key.get_slice(":",0))).name)
		if not check(held(old)==3,"in the bag: "+old) or not await open_bag() or not await use(old):return
		check(held(old)==0 and held(name)==3,"the first use makes it the item: "+str(w.hud.message_label.text))
		var coins: int=held(coin)
		if not await use(name):return
		var popup: RefCounted=w.hud.original_main_ui_controller.drop_confirm_popup()
		if check(popup!=null and popup.is_open(),"the quantity keypad of three pots"):
			for part: String in ["Btn_Max","Btn_Select"]:
				var found: Dictionary=POPUP.NamedTree.locate(popup._scene,popup._out,part)
				if not check(found.get("ok",false),"keypad "+part):return
				await tap(center(found.player.source_nodes[found.offset].get_meta("source_button")._input_area))
				await frames(3)
		await frames(12)
		check(held(name)==0 and held(coin)>=coins+9,"three pots give their coins: %d -> %d (%s)"%[coins,held(coin),w.hud.message_label.text])
		coins=held(coin)
		w._load_game(true)
		await frames()
		check(held(name)==0 and held(old)==0 and held(coin)==coins,"read back: %d"%held(coin))
