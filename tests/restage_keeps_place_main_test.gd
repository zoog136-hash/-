extends "res://tests/orim_result_main_test.gd"
## An open window that is built again keeps its place among the windows
## (source_main_window_kit, source_main_production_window,
## source_main_dungeon_window), on actual Main with the original pack at
## 2000x897, by touch. The HUD hands a touch to the first button in reversed
## tree order and does not ask z: a window rebuilt as the last child took the
## touches of the window over it.
## - 던전: the 오림 help stays closable after the dungeon panel's refresh;
## - 제작: 제작 결과 stays closable after a 컬렉션 registration, whose bag change
##   builds the 제작 window again;
## - a window opened later, or opened again, lies over the others.
## Every point is chosen where a button of the lower window lies under the
## touched one, else the touch would prove nothing.
const HELP_BUTTON: String=PAGE.P_ORIM+"Btn_HelpBox"
const CLOAK: int=305 ## 마법 망토 (각인), a 컬렉션 item
const CLOSING: Array[StringName]=[&"_close_requested",&"close"]

func run() -> void:
	root.size=Vector2i(2000,897)
	# The wide screen option: the whole 2000x897 is drawn.
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
	if PRESENCE.definitions():
		w=load("res://Main.tscn").instantiate()
		root.add_child(w);current_scene=w
		w.save_timer=-100000
		await frames()
		if ck(QA.enter_game(w),"actual Main enters"):
			h=w.hud;play=w.dungeon_play
			await QA.wait_for_aden_source(self,w)
			controller=h.original_main_ui_controller
			w.level=85;w.gold=50000000;w.max_hp=999999;w.hp=999999
			for slot: Variant in w.quickslots:
				if slot is Dictionary:slot["auto"]=false
			if ck(w.current523_aden_source_active() and w.source_dungeons.load_configured().get("ok",false),"original field and dungeon data"):
				pack_ran=true
				await dungeon_help()
				await craft_result()
				await kit_windows()
		play=null;h=null;controller=null
		w.queue_free();w=null
		for i: int in 8:await process_frame
		ORIM.release()
	print("RESTAGE_KEEPS_PLACE_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},pack_ran,"windows rebuilt under an open window on actual Main")))
	quit(0 if failures.is_empty() else 1)

## --- Helpers ----------------------------------------------------------------------

func wait(count: int) -> void:
	for i: int in count:await process_frame

## The scene's buttons, first the one the HUD's router asks first.
func buttons(scene: Node) -> Array:
	var found: Array=[]
	controller._collect_native_buttons(scene,found)
	return found

func first_at(found: Array, point: Vector2) -> Object:
	for button: Object in found:
		if button._input_available() and button._hit_viewport(point):return button
	return null

## A point on the upper window's closing button under which a button of the
## lower window lies that does not close anything.
func covered(upper: Node, lower: Node) -> Dictionary:
	var above: Array=buttons(upper)
	var below: Array=buttons(lower)
	var screen:=Rect2(Vector2.ZERO,root.get_visible_rect().size)
	for button: Object in below:
		if not button._input_available() or button._activation.get_method() in CLOSING:continue
		var under: Control=button._input_area
		for x: int in range(1,8):
			for y: int in range(1,8):
				var point: Vector2=under.get_global_transform_with_canvas()*(under.size*Vector2(x,y)/8.0)
				if not screen.has_point(point) or first_at(below,point)!=button:continue
				var top: Object=first_at(above,point)
				if top!=null and top._activation.get_method() in CLOSING:return {"point":point,"under":str(button._activation.get_method())}
	return {}

func over(upper: Node, lower: Node) -> bool:
	return upper.get_parent()==lower.get_parent() and upper.get_index()>lower.get_index()

## --- 던전 -------------------------------------------------------------------------

## The world asks for this refresh through _refresh_source_dungeon_panel: when
## a run of the trial tower changes, each second while one is active, and after
## a load. The tower is closed in the released game (trial_tower_closed.gd), so
## the call is made here.
func dungeon_help() -> void:
	var page: RefCounted=await page_open()
	if not ck(page!=null and page.is_open(),"the 던전 window"):return
	if not await tap(area(page_node(HELP_BUTTON)),"the 오림 help button"):return
	await wait(3)
	var help: RefCounted=page._help_box
	if not ck(help!=null and help.is_open() and over(help._scene,page._scene),"the help opens over the window"):return
	var before: Node2D=page._scene
	var state: Array=[page.tab,page.index,page.hard,page.hero,page.story_open]
	w._refresh_source_dungeon_panel()
	await wait(4)
	ck(page._scene!=before,"the refresh built the 던전 window again")
	ck(over(help._scene,page._scene),"the help is still over it")
	var spot: Dictionary=covered(help._scene,page._scene)
	evidence["dungeon"]=spot.get("under","")
	if ck(not spot.is_empty(),"a button of the 던전 window lies under the help"):
		await tap_at(spot.point)
		await wait(3)
		ck(not help.is_open(),"a touch closes the help")
		ck(page.is_open() and [page.tab,page.index,page.hard,page.hero,page.story_open]==state,"and presses nothing below: "+str(spot.under))
	help.close()
	h._close_workspace()
	await wait(3)

## --- 제작 -------------------------------------------------------------------------

func production_state(window: RefCounted) -> Array:
	return [window._tab,window._category,window._sub2,window.selected(),window._count,window.is_open()]

## A finger drag over the recipe list.
func drag_list(window: RefCounted, by: float) -> void:
	var from: Vector2=window._item_content.get_parent().get_global_transform_with_canvas()*Vector2(window._item_size.x*0.5,-window._item_size.y*0.5)
	press_screen(from,true)
	await process_frame
	for i: int in 10:
		var event:=InputEventScreenDrag.new()
		event.index=7
		event.position=from+Vector2(0,by*float(i+1)/10.0)
		event.relative=Vector2(0,by/10.0)
		root.push_input(event,true)
		await process_frame
	press_screen(from+Vector2(0,by),false)
	await wait(3)

## Registers one bag item in its collection slot, as its window does.
func register_one() -> bool:
	var book: RefCounted=w.item_book523
	book.prepare()
	for row: Dictionary in book.source.item_rows(CLOAK):
		for card: Dictionary in row.cards:
			for option: Dictionary in card.items:
				if int(option.item_class_id)!=CLOAK or int(option.bless)!=1:continue
				if not SUPPLY.commit(w,[{"item_class_id":CLOAK,"amount":1,"bless_raw":1,"enchant":int(option.enchant)}],{"kind":"qa_shop"}):return false
				w._sync_item_instances();w.mark_ownership_changed()
				return book.quote(str(row.id),str(card.id)).get("ok",false) and book.execute(str(row.id),str(card.id),int(book.state.revision)).get("ok",false)
	return false

## Another bag change is written into the open 제작 window (#2719); the one of a
## 컬렉션 registration builds it again, for every row's collection mark.
func craft_result() -> void:
	var opened: Dictionary=controller.try_open_production_window(w)
	await wait(3)
	var window: RefCounted=controller.production_window()
	if not ck(opened.get("ok",false) and not window.selected().is_empty(),"the 제작 window"):return
	var recipe: String=window.selected()
	for row: Dictionary in window._material_rows(w,w._craft_quote(recipe,1)):
		if not str(row.get("item","")).is_empty():w.inventory[str(row.item)]=int(w.inventory.get(str(row.item),0))+int(row.get("required",1))+5
	w.mark_ownership_changed();w._update_hud()
	await wait(3)
	window._craft_confirmed(1,recipe,1)
	var waited: int=0
	while window.progress_active() and waited<900:
		await process_frame
		waited+=1
	await wait(3)
	var result: RefCounted=controller.feature_window("craft_result")
	if not ck(result!=null and result.is_open() and over(result._scene,window._scene),"제작 결과 opens over it"):return
	# The list is moved before the change (the result covers it for a finger).
	result.close()
	for i: int in 4:await drag_list(window,-220.0)
	controller.try_open_overlay_window("craft_result",[result.result])
	await wait(30)
	ck(over(result._scene,window._scene),"opened again, 제작 결과 lies over it")
	var before: Node2D=window._scene
	var place: float=window._scrolls.items.y
	if not ck(register_one(),"a 컬렉션 slot takes an item from the bag"):return
	h.refresh_inventory(w.inventory)
	await wait(4)
	ck(window._scene!=before,"the bag change built the 제작 window again")
	ck(place<0.0 and is_equal_approx(window._scrolls.items.y,place) and is_equal_approx(window._item_content.position.y,place),"its list stays where the finger left it: %s -> %s" % [place,window._scrolls.items.y])
	ck(over(result._scene,window._scene),"제작 결과 is still over it")
	var spot: Dictionary=covered(result._scene,window._scene)
	evidence["craft"]=spot.get("under","")
	if ck(not spot.is_empty(),"a button of the 제작 window lies under 제작 결과's 확인"):
		var state: Array=production_state(window)
		await tap_at(spot.point)
		await wait(3)
		ck(not result.is_open(),"a touch on 확인 closes 제작 결과")
		ck(not window.is_open() or production_state(window)==state,"and presses nothing below: "+str(spot.under))
	h._close_workspace()
	await wait(3)
	# Kept while closed, it is shown again over a window opened meanwhile.
	controller.try_open_overlay_window("options")
	controller.try_open_production_window(w)
	await wait(3)
	var options: RefCounted=controller.feature_window("options")
	if ck(options!=null and options.is_open() and window.is_open(),"제작 opens again beside another window"):
		ck(over(window._scene,options._scene),"and lies over it")
	h._close_workspace()
	controller.close_feature_windows()
	await wait(3)

## --- Windows of source_main_window_kit --------------------------------------------

func kit_windows() -> void:
	var lower: RefCounted=null
	for key: String in ["titles","guardians"]:
		if controller.try_open_feature_window(key).get("ok",false):
			lower=controller.feature_window(key)
			evidence["kit"]=key
			break
	if not ck(lower!=null and lower.is_open(),"a kit window"):return
	var key: String=evidence.kit
	ck(controller.try_open_overlay_window("options").get("ok",false),"another one over it")
	var upper: RefCounted=controller.feature_window("options")
	await wait(3)
	ck(over(upper._scene,lower._scene),"the window opened later lies over the first")
	var before: Node2D=lower._scene
	lower._stage()
	await wait(3)
	ck(lower._scene!=before and over(upper._scene,lower._scene),"built again, the first stays under it")
	# Opened again, the first goes over the other.
	controller.try_open_overlay_window(key)
	await wait(3)
	ck(over(lower._scene,upper._scene),"opened again, it lies over the other")
	upper.close()
	# Its own help covers the screen.
	lower._help()
	await wait(3)
	var help: RefCounted=lower._help_box
	if ck(help!=null and help.is_open(),"its help opens"):
		lower._stage()
		await wait(3)
		ck(over(help._scene,lower._scene),"the help is over the window built again")
		var spot: Dictionary=covered(help._scene,lower._scene)
		if ck(not spot.is_empty(),"a button of the window lies under the help"):
			await tap_at(spot.point)
			await wait(3)
			ck(not help.is_open() and lower.is_open(),"a touch closes the help alone: "+str(spot.under))
	controller.close_feature_windows()
	await wait(3)
