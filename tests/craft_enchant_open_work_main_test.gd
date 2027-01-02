extends SceneTree
## Work that an opened window repeats or does in the wrong frame (phone
## 523.2622: 제작 창 1,301 ms, 강화 결과 711 ms), on actual Main with the original
## pack:
## - the definitions 제작's first order reads are bound while the full menu is
##   open, and the order is the same one
## - the last 다중 강화 round saves in its frame, its result screen is built in
##   the next one; until then the window takes no touch and no line tells it
## - a round and a repeated result screen read no authored record again
## - an item book opening reads the bag once for its rows and its red dots
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const SUPPLY=preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const TABS=preload("res://scripts/crafting/craft_tabs523.gd")
const HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const PREWARM=preload("res://scripts/ui/original_ui/source_window_prewarm.gd")
const RING: int=656
const SCROLL: int=226992
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var pack_ran: bool=false
var world: Node
var controller: Object

func _initialize() -> void:run.call_deferred()

func ck(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("CRAFT_ENCHANT_WORK_FAIL ",label)
	return ok

func frames(count: int) -> void:
	for i: int in count:await process_frame

## Authored records read while `action` runs.
func reads(action: Callable) -> int:
	HITCH._details.erase("ui.scene_record_read")
	action.call()
	return int(HITCH._details.get("ui.scene_record_read",[0,0])[1])

func supplies() -> bool:
	world.gold=1000000000
	var wanted: Dictionary={}
	for id: String in world.crafting.recipes:
		if not id.begins_with("patch523:"):continue
		for row: Dictionary in world.crafting.recipes[id].get("materials",[]):
			if int(row.get("source_id",0))>0 and not row.get("physical",true) and not row.get("wallet",false) and int(row.quantity)<50:wanted[int(row.source_id)]=true
	var given: int=0
	for id: int in wanted:
		if given<25 and SUPPLY.commit(world,[{"item_class_id":id,"amount":50,"bless_raw":1,"enchant":0}],{"kind":"qa_craft_open_work"}):given+=1
	evidence["materials"]=given
	return ck(given>5,"recipe materials are held: %d" % given) \
		and ck(SUPPLY.commit(world,[{"item_class_id":RING,"amount":8,"bless_raw":1,"enchant":3},{"item_class_id":SCROLL,"amount":60,"bless_raw":1,"enchant":0}],{"kind":"qa_craft_open_work"}),"rings and scrolls are held")

func craft() -> void:
	var rows: Dictionary=TABS.view_categories(world.crafting.recipes,TABS.CommonReader.new())
	TABS._view_memo=[]
	var columns: Dictionary=TABS.view_categories(world.crafting.recipes)
	ck(rows.size()>500 and var_to_str(rows)==var_to_str(columns),"the category columns answer as the rows do: %d, %d" % [rows.size(),columns.size()])
	var rules: Object=world.patch523_equipment
	rules._contract_memo.clear()
	controller.warm_full_menu_pages()
	var waited: int=0
	var held: int=-1
	while waited<600 and held!=rules._contract_memo.size():
		held=rules._contract_memo.size()
		await frames(20)
		waited+=20
	ck(ck_ready_order(),"제작 opens")
	# Only the shown recipe may still bind a choice of its own.
	var bound: int=rules._contract_memo.size()-held
	evidence["contracts"]=[held,bound]
	ck(held>5 and bound<=2,"the menu bound the order's definitions: %d, %d more in the tap" % [held,bound])
	var window: Object=controller.production_window()
	var order: Array=window._item_ids.duplicate()
	window._order_key=[]
	window._ready_key=[]
	ck(order==window._recipes(world),"and the order is the one made afresh")
	controller.close_production_window()
	world.hud._close_workspace()
	await frames(4)

func ck_ready_order() -> bool:
	return controller.try_open_production_window(world).get("ok",false)

func scroll_name() -> String:
	for uid: String in world.item_instances:
		var proof: Dictionary=STACK.proof(world,uid)
		if int(proof.get("record",{}).get("source_item_class_id",0))==SCROLL:return str(proof.record.name)
	return ""

func rounds(window: Object, count: int) -> void:
	window._set_multi(true)
	for row: Dictionary in window._candidates.filter(func(entry: Dictionary) -> bool:return not entry.get("equipped",false)).slice(0,count):window._toggle_pick(str(row.target_id))
	window._set_goal(6)
	world.rng.seed=1000
	await frames(4)
	if not ck(window._multi_requested().get("running",false),"다중 강화 runs"):return
	var turn: int=0
	while window._series!=null and turn<40:
		turn+=1
		var writes: int=world.equipment_collections.save_writes
		var read: int=reads(func() -> void:window._roll_round(int(window._run.token)))
		ck(read==0,"round %d reads no authored record again: %d" % [turn,read])
		ck(world.equipment_collections.save_writes==writes+1,"round %d is saved in its own frame" % turn)
		if window._series!=null:await frames(1)
	ck(window.is_presenting() and not window.result_screen().is_open(),"the last round's frame does not build the result screen")
	ck(window.revealing(),"and its lines wait for it")
	await frames(2)
	ck(window.result_screen().is_open() and window.is_presenting() and window.presentation_problem().is_empty(),"the next frame shows it: "+window.presentation_problem())
	evidence["rounds"]=turn
	ck(turn>1,"more than one round is covered: %d" % turn)
	window.end_presentation()
	await frames(4)

## The result screen that cannot open.
class RefusedScreen extends "res://scripts/ui/original_ui/source_main_enchant_result_window.gd":
	func open(_parent: Node, _outcome: Dictionary, _settings: Dictionary={}) -> Dictionary:return {"ok":false,"code":"refused"}

## The in-window banner that stands in for it ends by itself.
func banner_ends(window: Object, reduced: bool) -> void:
	var label: String="a multi result without its screen%s " % (", reduced motion," if reduced else "")
	var screen: Object=window._screen
	var before: Variant=world.presentation_settings.get("reduced_motion",false)
	world.presentation_settings.reduced_motion=reduced
	window._screen=RefusedScreen.new()
	var started: int=Time.get_ticks_msec()
	ck(window.present("success","시험",{"multi":true,"after_round":true,"outcome":"success","from":1,"to":2,"rows":[]}),label+"is accepted")
	await frames(3)
	ck(window.is_presenting() and not window._presentation.get("screen",false) and window._presentation.get("players",[]).size()==2,label+"shows the banner")
	ck(window._presentation.get("held",false)==reduced,label+"holds it at once only then")
	while window.is_presenting() and Time.get_ticks_msec()-started<9000:await process_frame
	ck(not window.is_presenting() and not is_instance_valid(window._blocker),label+"ends by itself")
	evidence["banner_msec_reduced" if reduced else "banner_msec"]=Time.get_ticks_msec()-started
	window.end_presentation()
	window._screen=screen
	world.presentation_settings.reduced_motion=before
	await frames(4)

func enchant() -> void:
	var scroll: String=scroll_name()
	world.hud.open_enhancement(scroll,world._enhancement_candidates(world._scroll_kind(scroll),world._scroll_mode(scroll),scroll))
	var window: Object=controller.enchant_window()
	if not ck(window!=null and window.is_open() and window.result_screen()!=null,"the original 강화 window opens"):return
	await frames(10)
	await rounds(window,8)
	# The screen was built above; the same six records serve the next one.
	var opened: int=reads(func() -> void:window.present("success","시험",{"multi":true,"outcome":"success","from":1,"to":2,"rows":[]}))
	ck(window.result_screen().is_open() and opened==0,"a repeated result screen reads no authored record again: %d" % opened)
	window.end_presentation()
	await banner_ends(window,false)
	await banner_ends(window,true)
	window.close()
	ck(window.result_screen().get("kept_trees")=={},"nothing of it is kept once the window closes")
	world.hud._close_workspace()
	await frames(4)
	await pictures_again(window,scroll)

func open_enchant(scroll: String) -> void:
	world.hud.open_enhancement(scroll,world._enhancement_candidates(world._scroll_kind(scroll),world._scroll_mode(scroll),scroll))

func warmed() -> bool:
	var waited: int=0
	while PREWARM.running() and waited<1200:
		await process_frame
		waited+=1
	return str(PREWARM.last_run.get("stopped",""))=="done"

## Closed windows give their pictures back after a minute (source_idle_release.gd):
## the next opening prepares the result screen's again, a plain reopen does not.
func pictures_again(window: Object, scroll: String) -> void:
	open_enchant(scroll)
	ck(window.is_open() and await warmed(),"the result screen's pictures are prepared")
	window.close()
	world.hud._close_workspace()
	await frames(4)
	PREWARM.last_run={}
	open_enchant(scroll)
	ck(window.is_open() and PREWARM.last_run.is_empty(),"a reopen prepares nothing twice")
	window.close()
	world.hud._close_workspace()
	await frames(4)
	controller.release_closed_windows()
	open_enchant(scroll)
	ck(window.is_open() and await warmed() and int(PREWARM.last_run.get("textures",0))>0,"pictures given back are prepared again: "+str(PREWARM.last_run))
	window.close()
	world.hud._close_workspace()
	await frames(4)

func book() -> void:
	var owner: Object=world.item_book523
	if not ck(controller.try_open_feature_window("item_book").get("ok",false),"the item book opens"):return
	controller.close_feature_windows("")
	await frames(4)
	# A changed bag, as after hunting.
	ck(SUPPLY.commit(world,[{"item_class_id":RING,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"qa_craft_open_work"}),"one more ring")
	owner.any_registrable()
	owner.mark_registrable_dirty()
	var before: Variant=owner.get("bag_passes")
	var rows: Array=owner.listed_rows("Btn_All")
	var dots: Dictionary=owner.registrable_summary(false).duplicate(true)
	ck(before!=null and int(owner.bag_passes)-int(before)==1,"rows and red dots read the bag once")
	owner.mark_registrable_dirty()
	ck(var_to_str(owner.registrable_summary(false))==var_to_str(dots) and is_same(owner.listed_rows("Btn_All"),rows),"and answer the same as read anew")
	controller.close_feature_windows("")

func run() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.save_timer=-1e9
	if ck(QA.enter_game(world),"actual Main started"):
		world.set_process(false)
		world.player.set_physics_process(false)
		await frames(4)
		controller=world.hud.original_main_ui_controller
		if PRESENCE.definitions() and is_instance_valid(controller):
			await QA.wait_for_aden_source(self,world)
			# The deferred save of a routine count is the phone's, not one per call.
			world.deferred_save_enabled=true
			pack_ran=true
			if supplies():
				await craft()
				await enchant()
				await book()
	world.queue_free()
	await process_frame
	print("CRAFT_ENCHANT_WORK_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},pack_ran,"제작, 강화 and item book windows on actual Main")))
	quit(0 if failures.is_empty() else 1)
