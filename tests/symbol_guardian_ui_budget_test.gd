extends SceneTree
## 문양 / 수호성 original windows on the actual Main with the original 523
## pack (-- --source523-pack=<dir>) and a realistic save: open, tab switches,
## actions. Records per-step milliseconds (synchronous call + the following
## frame) and FRAME_HITCH details, and checks that tab switches, slot popups
## and revisits update the mounted window in place (no full rebuild), with
## the same result as a full rebuild. Without the pack only the pack-free
## checks run. Run in a disposable profile.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const FRAME_HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const KIT=preload("res://scripts/ui/original_ui/source_main_window_kit.gd")
const WINDOW_PREWARM=preload("res://scripts/ui/original_ui/source_window_prewarm.gd")
var checks: int=0
var failures: Array[String]=[]
var steps: Array=[]
var last_counts: Dictionary={}
var pack_checks: bool=false

class AcceptHud extends Node:
	## Accepts every confirmation at once (the HUD review is measured separately).
	var real: Node
	var original_main_ui_controller: Node
	func confirm_source_action(_title: String, _body: String, _action: String, callback: Callable, _original_only: bool=false) -> Control:
		callback.call(1)
		return Control.new()
	func confirm_action(_title: String, _body: String, _action: String, callback: Callable, _maximum: int=0) -> Control:
		callback.call(1)
		return null
	func show_message(text: String) -> void:
		real.show_message(text)

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("SYMBOL_GUARDIAN_UI_BUDGET_FAIL: ",label)
	return ok

func frames(count: int=2) -> void:
	for i: int in range(count):await process_frame

## % opens the original popup with this stage's ranges; it takes every press,
## and its X closes only itself.
func _probability_popup_checks(window: RefCounted, controller: Node) -> void:
	var popup: Node2D=window.probability_scene()
	if not check(popup!=null,"% opens the original 문양 강화 확률 popup"):return
	var stage: int=int(window._runtime().progress(window.selected).stage)
	var ranges: Dictionary=window._probability_popup.ranges
	var texts: Array=popup.find_children("*","Node2D",true,false).filter(func(n: Node) -> bool:return n.has_meta("source_text") and n.is_visible_in_tree()) \
		.map(func(n: Node) -> String:return str(n.get_meta("source_text").original_options.text))
	print("SYMBOL_PROBABILITY ",JSON.stringify({"stage":stage,"ranges":ranges,"texts":texts}))
	for step: int in ranges:
		var span: String="%s%% ~ %s%%" % ranges[step].map(func(value: int) -> String:return String.num(value/10000.0).trim_suffix(".0"))
		check(texts.any(func(t: String) -> bool:return t.contains("+%d" % step) and t.ends_with(span)),"the +%d range of stage %d is drawn: %s" % [step,stage,texts])
	var areas: Array=[]
	controller._collect_native_buttons(popup,areas)
	if not check(areas.size()==1,"the popup has only its X: "+str(areas.size())):return
	await frames(3)
	var area: Control=areas[0]._input_area
	var at: Vector2=area.get_global_transform_with_canvas()*(area.size*0.5)
	for point: Vector2 in [Vector2(300,60),at]:
		for pressed: bool in [true,false]:
			var event:=InputEventScreenTouch.new()
			event.position=point
			event.pressed=pressed
			root.push_input(event,true)
			await process_frame
		await frames(3)
		if point!=at:check(window.is_open() and window.probability_scene()!=null,"a press outside changes nothing")
	check(window.is_open() and window.probability_scene()==null,"the X closes only the popup")

## Times `call` (sync) and the next frame (deferred work, frees).
func measure(label: String, call: Callable) -> Variant:
	await process_frame
	var before: Dictionary=FRAME_HITCH._details.duplicate(true)
	var started: int=Time.get_ticks_usec()
	var result: Variant=call.call()
	var sync: int=Time.get_ticks_usec()-started
	var details: Array=[]
	for key: String in FRAME_HITCH._details:
		var used: int=int(FRAME_HITCH._details[key][0])-int(before.get(key,[0])[0])
		if used>=1000:details.append([key,used/1000,int(FRAME_HITCH._details[key][1])-int(before.get(key,[0,0])[1])])
	last_counts={}
	for key: String in FRAME_HITCH._details:
		var count: int=int(FRAME_HITCH._details[key][1])-int(before.get(key,[0,0])[1])
		if count>0:last_counts[key]=count
	details.sort_custom(func(a: Array, b: Array) -> bool:return a[1]>b[1])
	await process_frame
	var after: int=Time.get_ticks_usec()-started-sync
	steps.append({"step":label,"sync_ms":snappedf(sync/1000.0,0.01),"next_frame_ms":snappedf(after/1000.0,0.01),"counts":last_counts})
	print("STEP %-36s sync %8.2f ms  next %7.2f ms  %s" % [label,sync/1000.0,after/1000.0,str(details.slice(0,18))])
	return result

## Sync ms of the last measured step.
func last_ms() -> float:
	return float(steps[-1].sync_ms)

## Re-renders the shown window with a full build and compares what it fills
## with what the in-place update left (same page, rows, clips).
func parity(window: RefCounted, label: String) -> void:
	var shown: String=JSON.stringify(window.last_result.get("filled",{}),"",true)
	var full: Dictionary=await measure(label+".full_rebuild",func() -> Dictionary:return window._stage())
	check(full.get("ok",false),label+" full rebuild")
	var rebuilt: String=JSON.stringify(window.last_result.get("filled",{}),"",true)
	check(shown==rebuilt,label+" in-place result equals a full rebuild: "+shown.left(300)+" vs "+rebuilt.left(300))

func _pure_checks() -> void:
	var target:=Node.new()
	var a: Callable=Callable(target,"queue_free").bind("x",1)
	var b: Callable=Callable(target,"queue_free").bind("x",2)
	check(KIT._same_unbound({"N":{"activate":a,"text":"1"}},{"N":{"activate":a,"text":"2"}}),"bound text changes are in-place updates")
	check(not KIT._same_unbound({"N":{"activate":a}},{"N":{"activate":b}}),"different bound arguments are a different binding")
	check(not KIT._same_unbound({"N":{"text":"1"}},{"N":{"visible":true}}),"a changed key set is not an in-place update")
	check(not KIT._same_unbound({"N":{"text":"1"}},{"N":{"text":"1"},"M":{"text":"1"}}),"an added binding is not an in-place update")
	check(not KIT._same_unbound({"N":{"exclude":true}},{"N":{"exclude":false}}),"structural changes are not in-place updates")
	target.free()

func run() -> void:
	root.size=Vector2i(1280,720)
	_pure_checks()
	pack_checks=Array(OS.get_cmdline_user_args()).any(func(arg: String) -> bool:return arg.begins_with("--source523-pack="))
	if not pack_checks:
		print("SYMBOL_GUARDIAN_UI_BUDGET_NOTE pack checks skipped (no --source523-pack)")
		_finish()
		return
	if not check(not FileAccess.file_exists("user://twilight_v20_save.json"),"disposable Main profile"):
		_finish()
		return
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.set_process(false)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world.save_timer=-100000
	if not check(QA.enter_game(world,"기사"),"normal Main startup"):
		_finish()
		return
	await frames(6)
	var hud: Node=world.hud
	var controller: Node=hud.original_main_ui_controller
	if not check(is_instance_valid(controller),"original UI pack bound: "+str(hud.original_main_ui_bind_problem)):
		_finish()
		return
	_realistic_save(world)
	check(world._save_game(true)==OK,"realistic save written")
	await frames(4)
	await _symbol(world,hud,controller)
	await _guardian(world,hud,controller)
	hud._close_workspace()
	world.queue_free()
	await frames(4)
	_finish()

func _realistic_save(world: Node) -> void:
	var growth: RefCounted=world.growth
	growth.state.points=5000000
	var stages: Dictionary={"eva":12,"paagrio":7,"maphr":4,"sayha":0,"grankain":0,"einhasad":0,"shilen":0}
	for id: String in stages:
		if stages[id]>0:growth.state.emblems[id]={"stage":stages[id],"attempts":mini(stages[id],19),"spent":stages[id]*1000,"guaranteed":false,"absolute":0}
	world.inventory["수호석"]=5000
	world.inventory["축복의 열쇠"]=20
	# Open the first few slots of the first star (prerequisites first).
	var group: Dictionary=growth.config.guardians[0]
	var opened: int=0
	for row: Dictionary in group.nodes:
		if opened>=6:break
		if (row.get("prerequisites",[]) as Array).all(func(p: Variant) -> bool:return str(p) in growth.state.nodes):
			growth.state.nodes.append(str(row.id))
			opened+=1
	growth._rebuild()

## The full menu's idle warm-up (what a player passes through before the
## growth windows): every frame while it runs stays light.
func _menu_warm(controller: Node) -> void:
	if "--no-prewarm" in OS.get_cmdline_user_args():return
	var started: int=Time.get_ticks_usec()
	controller.warm_full_menu_pages()
	check(WINDOW_PREWARM.running(),"the menu starts the growth window warm-up")
	var longest: int=0
	var count: int=0
	while WINDOW_PREWARM.running() and count<3000:
		var frame: int=Time.get_ticks_usec()
		await process_frame
		longest=maxi(longest,Time.get_ticks_usec()-frame)
		count+=1
	var run: Dictionary=WINDOW_PREWARM.last_run
	steps.append({"step":"menu.window_prewarm","sync_ms":snappedf((Time.get_ticks_usec()-started)/1000.0,0.01),"next_frame_ms":snappedf(longest/1000.0,0.01),"counts":run})
	print("STEP %-36s total %8.2f ms  longest frame %7.2f ms  %s" % ["menu.window_prewarm",(Time.get_ticks_usec()-started)/1000.0,longest/1000.0,str(run)])
	check(str(run.get("stopped",""))=="done" and int(run.get("textures",0))>0,"the warm-up prepares the window textures: "+str(run))

func _symbol(world: Node, hud: Node, controller: Node) -> void:
	await _menu_warm(controller)
	await measure("symbol.open_cold",func() -> void:hud.open_growth("emblems"))
	if not check(controller.feature_window_is_open("emblems"),"symbol window opened: "+str(controller.feature_window("emblems").last_result if controller.feature_window("emblems")!=null else hud.original_main_ui_status.get("emblems_window"))):return
	var window: RefCounted=controller.feature_window("emblems")
	for id: String in ["paagrio","maphr","sayha","eva"]:
		await measure("symbol.tab_"+id,func() -> Variant:return window._select(id))
		check(window.selected==id and window.last_result.get("ok",false),"symbol tab "+id+" shown")
		check(not last_counts.has("ui.window_root"),"symbol tab "+id+" keeps the mounted window: "+str(last_counts))
	await measure("symbol.tab_paagrio_revisit",func() -> Variant:return window._select("paagrio"))
	check(not last_counts.has("ui.window_root") and not last_counts.has("ui.window_configure"),"symbol tab revisit mounts nothing: "+str(last_counts))
	var revisit: float=last_ms()
	await parity(window,"symbol.tab_paagrio")
	check(revisit<last_ms()*0.75,"symbol tab revisit (%.1f ms) well under a full rebuild (%.1f ms)" % [revisit,last_ms()])
	await measure("symbol.tab_eva_back",func() -> Variant:return window._select("eva"))
	await measure("symbol.probability",func() -> Variant:return window._probability())
	await _probability_popup_checks(window,controller)
	await measure("symbol.review_dialog(real hud)",func() -> Variant:return window._ask("reroll","eva",1))
	_dismiss_review(hud)
	var proxy:=AcceptHud.new()
	proxy.real=hud
	proxy.original_main_ui_controller=controller
	world.add_child(proxy)
	var real_hud: WeakRef=window._hud
	window._hud=weakref(proxy)
	await measure("symbol.reroll",func() -> Variant:return window._ask("reroll","eva",1))
	await measure("symbol.save_emblem",func() -> Variant:return window._ask("save_emblem","eva",1))
	await measure("symbol.enhance_x1",func() -> Variant:return window._ask("enhance","eva",1))
	await measure("symbol.enhance_reveal_finish",func() -> void:window._finish_enhancement(window._scene))
	await measure("symbol.enhance_x5",func() -> Variant:return window._ask("enhance","eva",5))
	await measure("symbol.enhance_reveal_finish5",func() -> void:window._finish_enhancement(window._scene))
	window._hud=real_hud
	proxy.queue_free()
	await measure("symbol.close",func() -> void:hud._close_workspace())
	await measure("symbol.reopen_parked",func() -> void:hud.open_growth("emblems"))
	await measure("symbol.close2",func() -> void:hud._close_workspace())
	await create_timer(2.5).timeout
	await frames(8)
	await measure("symbol.reopen_after_expiry",func() -> void:hud.open_growth("emblems"))
	await _idle_frames("symbol.idle_frame_avg",controller)
	await measure("symbol.close3",func() -> void:hud._close_workspace())

func _dismiss_review(hud: Node) -> void:
	for child: Node in hud.get_node("Root").get_children():
		if child is Control and child.visible and child.name.to_lower().contains("review") or child.name=="TwilightConfirmation":
			child.queue_free()

## Plain frames until `done` (at most 600): their total and longest time.
func _idle_until(done: Callable) -> Dictionary:
	var started: int=Time.get_ticks_usec()
	var longest: int=0
	var count: int=0
	while not done.call() and count<600:
		var frame: int=Time.get_ticks_usec()
		await process_frame
		longest=maxi(longest,Time.get_ticks_usec()-frame)
		count+=1
	return {"ms":snappedf((Time.get_ticks_usec()-started)/1000.0,0.01),"longest":snappedf(longest/1000.0,0.01),"frames":count}

func _idle_frames(label: String, _controller: Node) -> void:
	var total: int=0
	for i: int in range(30):
		var started: int=Time.get_ticks_usec()
		await process_frame
		total+=Time.get_ticks_usec()-started
	steps.append({"step":label,"sync_ms":snappedf(total/30000.0,0.01),"next_frame_ms":0.0})
	print("STEP %-36s avg %8.2f ms" % [label,total/30000.0])

func _guardian(world: Node, hud: Node, controller: Node) -> void:
	await _idle_frames("baseline.idle_frame_avg",controller)
	await measure("guardian.open_cold",func() -> void:hud.open_growth("guardians"))
	if not check(controller.feature_window_is_open("guardians"),"guardian window opened"):return
	var window: RefCounted=controller.feature_window("guardians")
	var growth: RefCounted=world.growth
	var stars: Array=growth.config.guardians.map(func(group: Dictionary) -> String:return str(group.id))
	# A player reads the opened star first: the next tab's graph is built
	# in idle frames meanwhile, and that tab change restores it.
	var idle: Dictionary=await _idle_until(func() -> bool:return window._graph_cache.has(stars[1]))
	steps.append({"step":"guardian.idle_prebuild","sync_ms":idle.ms,"next_frame_ms":idle.longest,"counts":{"frames":idle.frames}})
	print("STEP %-36s total %8.2f ms  longest frame %7.2f ms  frames %d" % ["guardian.idle_prebuild",idle.ms,idle.longest,idle.frames])
	check(window._graph_cache.has(stars[1]),"the next star's graph is prepared while the window is idle")
	await measure("guardian.tab_"+stars[1]+"_prebuilt",func() -> Variant:return window._select(stars[1]))
	check(not last_counts.has("growth.guardian_graph_build") and not last_counts.has("ui.window_root"),"a prepared star shows without building: "+str(last_counts))
	# First visits without idle time, then tab changes back to recently shown stars.
	for star: String in [stars[2],stars[1],stars[0]]:
		await measure("guardian.tab_"+star,func() -> Variant:return window._select(star))
		check(window.selected==star and window.last_result.get("ok",false),"guardian tab "+star+" shown")
		check(not last_counts.has("ui.window_root"),"guardian tab "+star+" keeps the mounted window: "+str(last_counts))
	await measure("guardian.tab_revisit",func() -> Variant:return window._select(stars[1]))
	check(not last_counts.has("growth.guardian_graph_build") and not last_counts.has("ui.window_root"),"guardian tab revisit reuses the star graph: "+str(last_counts))
	await parity(window,"guardian.tab_revisit")
	await measure("guardian.tab_back",func() -> Variant:return window._select(stars[0]))
	var first: Dictionary=growth.config.guardians[0]
	var owned: String=str(growth.state.nodes[0])
	var closed: String=""
	for row: Dictionary in first.nodes:
		if str(row.id) in growth.state.nodes:continue
		if (row.get("prerequisites",[]) as Array).all(func(p: Variant) -> bool:return str(p) in growth.state.nodes):
			closed=str(row.id)
			break
	await measure("guardian.slot_info_owned",func() -> Variant:return window._slot_pressed(owned))
	check(window.info==owned and not last_counts.has("ui.window_root") and not last_counts.has("growth.guardian_graph_build"),"slot popup opens on the mounted window: "+str(last_counts))
	await parity(window,"guardian.slot_info_owned")
	await measure("guardian.slot_info_close",func() -> Variant:return window._close_info())
	check(window.info.is_empty() and not last_counts.has("ui.window_root"),"slot popup closes on the mounted window: "+str(last_counts))
	if not closed.is_empty():
		await measure("guardian.slot_info_closed",func() -> Variant:return window._slot_pressed(closed))
		check(window.info==closed and not last_counts.has("ui.window_root"),"another slot popup opens on the mounted window: "+str(last_counts))
		var proxy:=AcceptHud.new()
		proxy.real=hud
		proxy.original_main_ui_controller=controller
		world.add_child(proxy)
		var real_hud: WeakRef=window._hud
		window._hud=weakref(proxy)
		await measure("guardian.activate+find_open",func() -> Variant:return window._info_ok())
		window._hud=real_hud
		var find: RefCounted=controller.feature_window("guardian_find")
		if check(find!=null and find.is_open(),"activation opens the original card choice"):
			find._hud=weakref(proxy)
			check(str(find._spec().get("SkillTree_RandomOpen_Layout",{}).get("playback_clip",""))=="Fx_Loop","the card panel is mounted for its loop clip only")
			var cards: Array=find.cards_in_play(growth.state)
			await measure("guardian.find_pick_result",func() -> Variant:return find._pick(int(cards[0])))
			check(find.stage=="result","the picked card shows its result")
			check(not last_counts.has("ui.window_root"),"the card result shows on the mounted window: "+str(last_counts))
			check(find._scene.find_child("GuardianFindTouchClose",true,false)!=null,"the result closes on a full-screen touch")
			await parity(find,"guardian.find_result")
			find._hud=real_hud
			await measure("guardian.find_back",func() -> Variant:return find._back())
			check(controller.feature_window_is_open("guardians"),"the result returns to the guardian window")
			# A won card opened the slot while the window was closed: that graph
			# is built from the new state (original_ui_guardian_window_test).
			if not find.won:check(not last_counts.has("growth.guardian_graph_build"),"the unchanged star graph returns without a rebuild: "+str(last_counts))
			await parity(controller.feature_window("guardians"),"guardian.after_find")
		proxy.queue_free()
	await _graph_patch(controller.feature_window("guardians"),growth)
	await _idle_frames("guardian.idle_frame_avg",controller)
	await measure("guardian.close",func() -> void:hud._close_workspace())
	await measure("guardian.reopen",func() -> void:hud.open_growth("guardians"))
	await measure("guardian.close2",func() -> void:hud._close_workspace())

## A slot opened by an action (and closed again): the shown star graph
## replaces only that slot and its lines, as a full build would show them.
func _graph_patch(window: RefCounted, growth: RefCounted) -> void:
	if not check(window!=null and window.is_open(),"guardian window open for the slot update"):return
	var group: Dictionary={}
	for candidate: Dictionary in growth.config.guardians:
		if str(candidate.id)==window.selected:group=candidate
	var target: String=""
	for row: Dictionary in group.get("nodes",[]):
		if str(row.id) not in growth.state.nodes and (row.get("prerequisites",[]) as Array).all(func(p: Variant) -> bool:return str(p) in growth.state.nodes):
			target=str(row.id)
			break
	if not check(not target.is_empty(),"a closed slot to open"):return
	growth.state.nodes.append(target)
	await measure("guardian.slot_opened_patch",func() -> Variant:return window._restage())
	check(not last_counts.has("growth.guardian_graph_build") and last_counts.has("growth.guardian_graph_patch"),"an opened slot updates the graph in place: "+str(last_counts))
	await parity(window,"guardian.slot_opened")
	growth.state.nodes.erase(target)
	await measure("guardian.slot_closed_patch",func() -> Variant:return window._restage())
	check(last_counts.has("growth.guardian_graph_patch") and not last_counts.has("growth.guardian_graph_build"),"a closed slot updates the graph in place: "+str(last_counts))
	await parity(window,"guardian.slot_closed")

func _finish() -> void:
	print("SYMBOL_GUARDIAN_UI_BUDGET_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"steps":steps}, pack_checks, "문양 / 수호성 windows on actual Main")))
	quit(0 if failures.is_empty() else 1)
