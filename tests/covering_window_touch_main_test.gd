extends "res://tests/restage_keeps_place_main_test.gd"
## A window whose own touch area fills the screen takes the whole touch
## (source_main_hud._collect_window_buttons), on actual Main with the original
## pack at 2000x897: 제작 결과, 강화 결과, 각성 결과, 가챠 제작 결과, 상품 상세, the
## card draw and the 오만의 탑 list, each over the window it opens from.
## - no sampled place belongs to a window below, with the wide screen option at
##   2000x897, 1280x720 and 4:3, and with the normal 16:9 picture;
## - a real touch on each covered button changes nothing below; the upper window
##   stays, or goes on and closes where it does so at any other place;
## - a finger put down before the upper window opens keeps its button;
## - the upper window's own buttons work.
## Without the pack: which window lies on top and which area fills the screen.
const HUD=preload("res://scripts/ui/original_ui/source_main_hud.gd")
const GACHA=preload("res://scripts/crafting/patch523_gacha_craft.gd")
const ISSUE=preload("res://scripts/loot/patch523_item_inventory.gd")
const WIDE: int=Window.CONTENT_SCALE_ASPECT_EXPAND
const NORMAL: int=Window.CONTENT_SCALE_ASPECT_KEEP
## [window, picture, the area the game then draws]
const SCREENS: Array=[[Vector2i(1280,720),WIDE,Vector2(1280,720)],[Vector2i(1024,768),WIDE,Vector2(1280,960)],[Vector2i(2000,897),NORMAL,Vector2(1280,720)],[Vector2i(2000,897),WIDE,Vector2(1605,720)]]

func run() -> void:
	root.size=Vector2i(2000,897)
	root.content_scale_aspect=WIDE
	await areas()
	if PRESENCE.definitions():
		w=load("res://Main.tscn").instantiate()
		root.add_child(w);current_scene=w
		w.save_timer=-100000
		await frames()
		if ck(QA.enter_game(w),"actual Main enters"):
			h=w.hud;play=w.dungeon_play
			await QA.wait_for_aden_source(self,w)
			controller=h.original_main_ui_controller
			w.level=85;w.gold=100000000;w.max_hp=999999;w.hp=999999
			w.presentation_settings["reduced_motion"]=true
			for slot: Variant in w.quickslots:
				if slot is Dictionary:slot["auto"]=false
			if ck(w.current523_aden_source_active(),"original field data"):
				pack_ran=true
				for part: Callable in [craft,enchant,awakening,gacha_craft,shop,oman]:
					await part.call()
					await shut()
		play=null;h=null;controller=null
		w.queue_free();w=null
		for i: int in 8:await process_frame
		ORIM.release()
	print("COVERING_WINDOW_TOUCH_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},pack_ran,"result windows over their windows on actual Main")))
	quit(0 if failures.is_empty() else 1)

## --- Pack-free --------------------------------------------------------------------

func areas() -> void:
	var screen:=Rect2(0,0,1000,500)
	var holder:=Node2D.new()
	root.add_child(holder)
	var a:=Node2D.new()
	var b:=Node2D.new()
	holder.add_child(a);holder.add_child(b)
	ck(HUD._drawn_over(b,a.z_index,a.get_index()) and not HUD._drawn_over(a,b.z_index,b.get_index()),"of two equal depths the later one lies on top")
	a.z_index=10
	ck(HUD._drawn_over(a,b.z_index,b.get_index()) and not HUD._drawn_over(b,a.z_index,a.get_index()),"a greater depth goes before the place in the tree")
	var area:=Control.new()
	area.position=Vector2(-600,-300);area.size=Vector2(1200,600);area.mouse_filter=Control.MOUSE_FILTER_STOP
	a.position=Vector2(500,250)
	a.add_child(area)
	await process_frame
	ck(HUD._takes_screen_at(a,Vector2(20,20),screen),"an area over the whole screen")
	area.mouse_filter=Control.MOUSE_FILTER_PASS
	ck(not HUD._takes_screen_at(a,Vector2(20,20),screen),"which lets touches through does not count")
	area.mouse_filter=Control.MOUSE_FILTER_STOP
	area.size=Vector2(900,600)
	ck(not HUD._takes_screen_at(a,Vector2(20,20),screen),"nor a smaller one, although it holds the point")
	a.scale=Vector2(2,2)
	ck(HUD._takes_screen_at(a,Vector2(20,20),screen),"measured as drawn")
	a.hide()
	ck(not HUD._takes_screen_at(a,Vector2(20,20),screen),"a hidden window covers nothing")
	a.show()
	var clip:=Control.new()
	clip.clip_contents=true;clip.size=Vector2(100,100)
	a.remove_child(area);a.add_child(clip);clip.add_child(area)
	await process_frame
	ck(not HUD._takes_screen_at(a,Vector2(520,260),screen),"nor an area clipped to a part")
	holder.queue_free()
	await process_frame

## --- Helpers ----------------------------------------------------------------------

func shut() -> void:
	controller.close_feature_windows()
	h._close_workspace()
	await wait(3)

func scene_of(window: Object) -> Node:
	var scene: Variant=window.get("_scene") if window!=null else null
	return scene if is_instance_valid(scene) else null

func question() -> Node:return h.get_node_or_null("Root/TwilightConfirmation")

## The buttons a touch at `point` is offered to, in the HUD's order.
func offered(point: Vector2) -> Array:
	var found: Array=[]
	if controller.has_method("_collect_window_buttons"):controller._collect_window_buttons(point,found)
	else:controller._collect_native_buttons(controller._coordinates,found)
	return found

func window_of(node: Node) -> Node:
	while node!=null and node.get_parent()!=controller._coordinates:node=node.get_parent()
	return node

## Places of the screen owned by a button under `upper`, by its action.
func below(upper: Node, step: int) -> Dictionary:
	var size: Vector2=root.get_visible_rect().size
	var found: Dictionary={}
	for y: int in range(step/2,int(size.y),step):
		for x: int in range(step/2,int(size.x),step):
			var hit: Object=first_at(offered(Vector2(x,y)),Vector2(x,y))
			# The buttons of the HUD itself are switched off under a window
			# (_sync_chrome_input_block), at the press.
			if hit!=null and not upper.is_ancestor_of(hit) and not controller._is_chrome_layer(window_of(hit)):
				var name: String=str(hit._activation.get_method())
				found[name]=int(found.get(name,0))+1
	return found

## One place on each button of `lower` that no button of `upper` covers.
func covered_buttons(upper: Node, lower: Node) -> Array[Dictionary]:
	var above: Array=buttons(upper)
	var under: Array=buttons(lower)
	var screen:=Rect2(Vector2.ZERO,root.get_visible_rect().size)
	var found: Array[Dictionary]=[]
	for button: Object in under:
		if not button._input_available():continue
		var area: Control=button._input_area
		for at: Vector2 in [Vector2(0.5,0.5),Vector2(0.15,0.5),Vector2(0.85,0.5),Vector2(0.5,0.15),Vector2(0.5,0.85)]:
			var point: Vector2=area.get_global_transform_with_canvas()*(area.size*at)
			if screen.has_point(point) and first_at(under,point)==button and first_at(above,point)==null:
				found.append({"point":point,"name":str(button._activation.get_method())+str(button._activation.get_bound_arguments()).left(30)})
				break
	return found

## `open` opens the upper window again when it closed; `state` tells what must
## not change; `stays`: a touch beside its buttons leaves it open.
func check_window(name: String, upper: RefCounted, lower: RefCounted, open: Callable, state: Callable, stays: bool) -> void:
	if not ck(scene_of(upper)!=null and scene_of(lower)!=null and over(scene_of(upper),scene_of(lower)),name+" lies over its window"):return
	var wrong: Dictionary=below(scene_of(upper),20)
	ck(wrong.is_empty(),name+": no place belongs to the window below: "+str(wrong))
	for screen: Array in SCREENS:
		root.size=screen[0]
		root.content_scale_aspect=screen[1]
		await wait(4)
		ck(root.get_visible_rect().size.distance_to(screen[2])<2.0,"the drawn area %s" % str(root.get_visible_rect().size))
		wrong=below(scene_of(upper),40)
		ck(wrong.is_empty(),"%s, drawn %s: %s" % [name,str(screen[2]),str(wrong)])
	var spots: Array[Dictionary]=covered_buttons(scene_of(upper),scene_of(lower))
	evidence[name]=spots.size()
	for spot: Dictionary in spots:
		if scene_of(upper)==null:
			await open.call()
			if not ck(scene_of(upper)!=null,name+" opens again"):return
		await CALM.wait(self)
		var before: Array=[state.call(),lower.get("_scene"),w.gold,JSON.stringify(w.inventory).hash(),question()==null,FileAccess.get_sha256(w.save_path())]
		await tap_at(spot.point)
		await wait(3)
		var after: Array=[state.call(),lower.get("_scene"),w.gold,JSON.stringify(w.inventory).hash(),question()==null,FileAccess.get_sha256(w.save_path())]
		if stays:ck(scene_of(upper)!=null,"%s stays after a touch over %s" % [name,spot.name])
		if not ck(before==after,"%s: nothing below reacts at %s" % [name,spot.name]):
			if question()!=null:question().dismiss()
			# The rest would only follow from the first change.
			return

const CALM=preload("res://tests/support/touch_calm.gd")

## --- The windows ------------------------------------------------------------------

func craft() -> void:
	controller.try_open_production_window(w)
	await wait(3)
	var lower: RefCounted=controller.production_window()
	if not ck(lower!=null and lower.is_open(),"제작 opens"):return
	var outcome: Dictionary={"name":"장검","item_class_id":702,"quantity":1,"batch":1}
	# A finger put down on a tab before the result opens.
	var tab: Object=null
	for button: Object in buttons(lower._scene):
		if button._activation.get_method()==&"_set_tab" and button._input_available() and not lower._tab in button._activation.get_bound_arguments():
			tab=button
			break
	if ck(tab!=null,"another tab"):
		var wanted: String=str(tab._activation.get_bound_arguments()[0])
		var at: Vector2=tab._input_area.get_global_transform_with_canvas()*(tab._input_area.size*0.5)
		await CALM.wait(self)
		press_screen(at,true)
		await process_frame
		ck(controller._native_buttons.captured_button(7)==tab,"the finger holds the tab")
		controller.try_open_overlay_window("craft_result",[outcome])
		await wait(3)
		ck(controller._native_buttons.captured_button(7)==tab,"and keeps it when 제작 결과 opens")
		press_screen(at,false)
		await wait(5)
		ck(lower._tab==wanted and controller.feature_window("craft_result").is_open(),"its release goes to the tab, not to the result")
	else:controller.try_open_overlay_window("craft_result",[outcome])
	var upper: RefCounted=controller.feature_window("craft_result")
	await wait(20)
	var open: Callable=func() -> void:
		controller.try_open_overlay_window("craft_result",[outcome])
		await wait(20)
	await open.call()
	var state: Callable=func() -> Array:return production_state(lower)+[lower._ready_first,JSON.stringify(lower._favorites(w)),controller.acquisition_is_open(),controller.item_tooltip_is_open(),lower.search_is_open()]
	await check_window("제작 결과",upper,lower,open,state,true)
	if scene_of(upper)==null:return
	await CALM.wait(self)
	var ok: Array=buttons(upper._scene).filter(func(button: Object) -> bool:return button._activation.get_method()==&"_close_requested")
	if ck(ok.size()==1,"its 확인"):
		await tap_at(ok[0]._input_area.get_global_transform_with_canvas()*(ok[0]._input_area.size*0.5))
		ck(not upper.is_open(),"확인 closes it")

func enchant() -> void:
	w.inventory={};w.item_instances={}
	w._sync_item_instances()
	ck(ISSUE.commit(w,[{"item_class_id":27,"amount":3,"bless_raw":1,"enchant":0},{"item_class_id":137,"amount":30,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),"swords and scrolls")
	var scroll: String=""
	for uid: String in w.item_instances:
		if int(w.item_instances[uid].get("record",{}).get("source_item_class_id",0))==137:scroll=str(w.item_instances[uid].name)+"@@@"+uid
	w._update_hud()
	w._on_inventory_item_activated(scroll)
	await wait(5)
	var lower: RefCounted=controller.enchant_window()
	if not ck(lower!=null and lower.is_open(),"강화 opens"):return
	var upper: RefCounted=lower.result_screen()
	var open: Callable=func() -> void:
		lower.end_presentation()
		lower.present("success","강화에 성공하였습니다.",{"outcome":"success","level":7,"multi":true})
		await wait(10)
	await open.call()
	var state: Callable=func() -> Array:return [lower._selected,lower._scroll,lower._tab,lower.multi,lower.select_mode,lower.use_all]
	await check_window("강화 결과",upper,lower,open,state,false)

func awakening() -> void:
	w.card_draw_fusion.grant_full_collection_for_playtest(2)
	var id: String=""
	for candidate: String in w.option_awakening.core.catalog.get("변신",{}):
		w._on_option_awakening_open_requested("변신",candidate)
		await wait(5)
		if h.source_option_awakening_is_open():
			id=candidate
			break
	if not ck(not id.is_empty(),"옵션 각성 opens"):return
	var lower: RefCounted=controller.feature_window("option_awakening")
	var card: Dictionary=w.option_awakening.view("변신",id).target_record
	var open: Callable=func() -> void:
		h.present_source_awakening_result(card,{"ok":true,"success":true,"bonus_lines":["명중 +1"]},{"reduced_motion":true})
		await wait(10)
	await open.call()
	var state: Callable=func() -> Array:return [lower._selected.duplicate(),lower._filter,lower._page_index,lower.review_open()]
	await check_window("각성 결과",controller.feature_window("awakening_result"),lower,open,state,false)

func gacha_craft() -> void:
	var lower: RefCounted=null
	for book: int in GACHA.callers():
		if controller.try_open_feature_window("gacha_craft",[book,""]).get("ok",false):
			lower=controller.feature_window("gacha_craft")
			break
	if not ck(lower!=null and lower.is_open(),"가챠 제작 opens"):return
	var rows: Array=range(6).map(func(i: int) -> Dictionary:return {"item_class_id":702,"amount":1,"enchant":0,"row_id":i,"name":"장검"})
	var open: Callable=func() -> void:
		lower._open_result(rows,{"ok":true,"slot":0,"output":rows[0],"candidate":{"group_id":0},"bound_roll":0})
		await wait(10)
	await open.call()
	var state: Callable=func() -> Array:return [lower.registered,lower.listed.size(),lower.book_uid,lower.help_is_open(),controller.item_tooltip_is_open(),lower.last_message]
	await check_window("가챠 제작 결과",lower.result_window,lower,open,state,true)

func shop() -> void:
	h.open_shop()
	await wait(5)
	var lower: RefCounted=controller._shop_window
	if not ck(lower!=null and lower.is_open(),"상점 opens"):return
	var id: int=int(lower.products[0].id)
	var open: Callable=func() -> void:
		lower.open_detail(id)
		await wait(5)
	await open.call()
	var state: Callable=func() -> Array:return [lower.tab,lower.storage,lower.calculator.is_open(),lower._scroll]
	await check_window("상품 상세",lower.detail,lower,open,state,true)
	lower.detail.close()
	# The draw over the shop.
	var view: Dictionary=(w.catalog_db["변신"][0] as Dictionary).duplicate()
	var draw: Callable=func() -> void:
		controller.try_open_overlay_window("card_gacha_result",[[view],"변신"])
		await wait(10)
	await draw.call()
	await check_window("카드 뽑기 결과",controller.feature_window("card_gacha_result"),lower,draw,state,false)

func oman() -> void:
	controller.try_open_teleport_window(w)
	await wait(3)
	var lower: RefCounted=controller._teleport_window
	if not ck(lower!=null and lower.is_open(),"텔레포트 opens"):return
	var open: Callable=func() -> void:
		lower._open_oman()
		await wait(5)
	await open.call()
	var upper: RefCounted=controller.feature_window("oman_tower")
	if scene_of(upper)==null:
		evidence["오만의 탑"]="not offered"
		return
	await check_window("오만의 탑 리스트",upper,lower,open,func() -> String:return lower.selected(),false)
	if scene_of(upper)==null:await open.call()
	await CALM.wait(self)
	await tap_at(Vector2(30,860))
	ck(scene_of(upper)==null and lower.is_open(),"a touch beside the list closes the list alone")
