extends SceneTree
## First-use (cold) and repeat cost of the player's UI actions in the real
## Main with the original pack (run with --fixed-fps 60): bag open, original
## feature windows, an owned draw ticket and an owned original box. For each
## action: the synchronous call time, the worst frame of the next frames and
## the frame hitch detail rows of that window. Test-only; the profile is
## written to a temporary user dir by the normal save path.
## Args: --bag=<distinct entries, default 300> --windows=<k1,k2,..>
##   --only=<bag,cards,windows,ticket,fusion,craft,store> --bag_change=<kinds picked up between opens> --fusion_grade=<grade, default 영웅> --fusion_count=<batch, default 1> --tj_history=<n>
##   --ticket=<item class id> --box=<item class id> --repeat=<default 2>
const QA=preload("res://tests/qa_class_selection.gd")
const HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const TICKETS=preload("res://scripts/shop/source523_inventory_tickets.gd")
var world: Node
var rows: Array=[]

func _initialize() -> void: call_deferred("run")

func arg(name: String,fallback: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--"+name+"="): return value.split("=",true,1)[1]
	return fallback

func settle(frames: int) -> void:
	for i: int in range(frames): await process_frame

## Runs `action`, then `frames` frames; prints the call time, the worst frame
## and the top detail rows (ms total, calls) of that window.
func measure(label: String,action: Callable,frames: int=20) -> Dictionary:
	await process_frame
	HITCH.take_window(1)
	var frame_start: int=Time.get_ticks_usec()
	var started: int=Time.get_ticks_usec()
	var result: Variant=action.call()
	var call_ms: float=float(Time.get_ticks_usec()-started)/1000.0
	var worst: float=0.0
	var total: float=0.0
	for i: int in range(frames):
		await process_frame
		var now: int=Time.get_ticks_usec()
		var ms: float=float(now-frame_start)/1000.0
		frame_start=now
		total+=ms
		worst=maxf(worst,ms)
	var details: Array=[]
	for key: String in HITCH._window_details:
		var row: Array=HITCH._window_details[key]
		if int(row[0])>=2000: details.append([key,int(row[0])/1000,int(row[1])])
	details.sort_custom(func(a: Array,b: Array) -> bool: return int(a[1])>int(b[1]))
	var ok: Variant=result.get("ok",result.get("handled")) if result is Dictionary else result
	var row: Dictionary={"label":label,"call_ms":snappedf(call_ms,0.1),"worst_frame_ms":snappedf(worst,0.1),"frames_ms":snappedf(total,0.1),"ok":ok,"details":details.slice(0,24)}
	print("UI_COLD ",JSON.stringify(row))
	rows.append(row)
	return row

func bag_toggle() -> Variant:
	world.hud.toggle_inventory()
	return world.hud.original_inventory_is_open()

func run() -> void:
	seed(20261208)
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	if not QA.enter_game(world): print("UI_COLD_FAIL enter");quit(1);return
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	await settle(300)
	var ids: Array=world.catalog_item_by_source_id.keys()
	ids.sort()
	var want: int=int(arg("bag","300"))
	var step: int=maxi(1,ids.size()/maxi(1,want*3))
	var at:=0
	while at<ids.size() and world.inventory.size()+world.item_instances.size()<want:
		world._grant_playtest_catalog_variant(str(ids[at]),3)
		at+=step
		if at%(step*25)==0: await process_frame
	var ticket_id: int=int(arg("ticket",str(TICKETS.IDS[0])))
	var ticket_name: String=""
	var granted: Dictionary=preload("res://scripts/loot/patch523_item_inventory.gd").stage(world,[{"item_class_id":ticket_id,"amount":4,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	if granted.get("ok",false) and world._save_game(true,granted.overrides)==OK:
		world.inventory=granted.overrides.inventory;world.item_instances=granted.overrides.item_instances
		ticket_name=str(world.source_item_record(ticket_id).name)
	world._update_hud()
	await settle(120)
	var prewarm: String=arg("prewarm","")
	if not prewarm.is_empty():
		var members: Array[String]=[]
		members.assign(prewarm.split(",",false))
		var pack: RefCounted=world.hud.original_main_ui_controller.get("_pack")
		var t0: int=Time.get_ticks_msec()
		var started: bool=preload("res://scripts/ui/original_ui/source_window_prewarm.gd").warm(pack,members)
		var frames: int=0
		while preload("res://scripts/ui/original_ui/source_window_prewarm.gd").running() and frames<3000:
			await process_frame
			frames+=1
		print("UI_COLD_PREWARM ",JSON.stringify({"started":started,"frames":frames,"ms":Time.get_ticks_msec()-t0,"stats":preload("res://scripts/ui/original_ui/source_window_prewarm.gd").last_run}))
		await settle(60)
	print("UI_COLD_SETUP ",JSON.stringify({"bag":world.inventory.size(),"instances":world.item_instances.size(),"ticket":ticket_name}))
	var repeat: int=int(arg("repeat","2"))
	var only: String=arg("only","bag,windows,ticket")
	for i: int in range(repeat if "bag" in only else 0):
		await measure("bag_open#%d" % i,bag_toggle,30)
		await measure("bag_close#%d" % i,bag_toggle,10)
		await settle(30)
		# --bag_change=<n>: n item kinds picked up while the bag is closed (new
		# catalog entries, as from hunting), then the next open is measured.
		var picked: int=int(arg("bag_change","0"))
		for k: int in range(picked):
			if at<ids.size():
				world._grant_playtest_catalog_variant(str(ids[at]),1)
				at+=step
		if picked>0:
			world._update_hud()
			await settle(10)
	var controller: Object=world.hud.original_main_ui_controller
	for i: int in range(repeat if "bag" in only else 0):
		# A full stage with warm caches: the parked view is dropped first.
		var view: Variant=controller.get("_inventory_view")
		if view!=null: view.invalidate_parked_cache()
		await measure("bag_rebuild#%d" % i,bag_toggle,30)
		await measure("bag_close_r#%d" % i,bag_toggle,10)
		await settle(30)
	if "cards" in only:
		for category: String in ["성물","마법인형","변신"]:
			for i: int in range(repeat):
				await measure("cards:%s#%d" % [category,i],func() -> Variant: world.hud.open_catalog(category); return controller.change_window_is_open(),12)
				controller.close_change_window()
				world.hud._close_workspace()
				await settle(30)
	for key: String in (arg("windows","item_book,options,weapon_mastery") if "windows" in only else "").split(",",false):
		for i: int in range(repeat):
			await measure("window:%s#%d" % [key,i],func() -> Variant: return controller.try_open_feature_window(key),30)
			if key=="schedule" and arg("select","")=="1":
				var window: Object=controller.feature_window("schedule")
				for entry: Dictionary in window._entries():
					if int(entry.category.ID)!=window.category:continue
					await measure("schedule_select#%d" % i,func() -> Variant: return window._select(int(entry.schedule.ID)),20)
					break
				await measure("schedule_category#%d" % i,func() -> Variant: return window._category(1 if window.category!=1 else 11),20)
			controller.close_feature_windows("")
			await settle(30)
	if not ticket_name.is_empty() and "ticket" in only:
		for i: int in range(repeat):
			await measure("ticket#%d" % i,func() -> Variant: return world.source_shop.use_inventory_ticket(ticket_name),40)
			controller.close_feature_windows("")
			var stage: Variant=world.hud.card_reveal_stage
			if is_instance_valid(stage) and stage.has_method("close_reveal"): stage.close_reveal()
			await settle(60)
	if "fusion" in only:
		# Test-only playtest collection (in memory, saved only to this run's
		# profile): enough spare cards for each measured fusion.
		world.card_draw_fusion.grant_full_collection_for_playtest(10)
		world._update_hud()
		await settle(60)
		var fusion_grade: String=arg("fusion_grade","영웅")
		# --tj_history=<n>: a long-played TJ coupon failure history (the user's
		# save: 620 entries, 817 KB), grown from a real failure event of this
		# run. Ignored where the TJ coupon service does not exist.
		var tj_target: int=int(arg("tj_history","0"))
		var tj: Variant=world.get("tj_coupons")
		if tj_target>0 and tj is Object:
			var history: Array=tj.core.state.get("history",[])
			for attempt: int in range(20):
				if not history.is_empty():break
				world._on_card_fusion_requested("변신",fusion_grade,10)
				controller.close_feature_windows("")
				var waiting: Variant=world.hud.card_reveal_stage
				if is_instance_valid(waiting) and waiting.has_method("close_reveal"): waiting.close_reveal()
				await settle(30)
				history=tj.core.state.get("history",[])
			if not history.is_empty():
				var sample: Dictionary=history[0]
				while history.size()<tj_target:
					var copy: Dictionary=sample.duplicate(true)
					copy["id"]="failure-bench-%d" % history.size()
					history.append(copy)
				tj.core.state.revision=int(tj.core.state.get("revision",0))+history.size()
			print("UI_COLD_TJ ",JSON.stringify({"history":history.size(),"bytes":JSON.stringify(tj.core.state).length()}))
		for i: int in range(repeat):
			await measure("fusion#%d" % i,func() -> Variant: world._on_card_fusion_requested("변신",fusion_grade,int(arg("fusion_count","1"))); return true,40)
			controller.close_feature_windows("")
			var guard: Variant=world.hud.card_reveal_stage
			if is_instance_valid(guard) and guard.has_method("close_reveal"): guard.close_reveal()
			await settle(60)
	if "craft" in only:
		for i: int in range(repeat):
			await measure("craft#%d" % i,func() -> Variant: return controller.try_open_production_window(world),30)
			if controller.has_method("close_production_window"): controller.close_production_window()
			world.hud._close_workspace()
			await settle(30)
			# --craft_change=1: the bag changes while the window is closed (a
			# material of the shown recipe gained), as after hunting.
			if arg("craft_change","")=="1":
				var shown: Object=controller.production_window()
				for row: Dictionary in shown._material_rows(world,world._craft_quote(shown.selected(),1)):
					if not str(row.get("item","")).is_empty():world.inventory[str(row.item)]=int(world.inventory.get(str(row.item),0))+1+i
				world.mark_ownership_changed()
				world._update_hud()
				await settle(10)
	if "store" in only:
		# The first town merchant placed on the current map (the 잡화상인 a
		# player talks to); its original store window with the full bag grid.
		var merchant: String=""
		var spawns: Variant=world.field_map.data.get("npc_spawn",[]) if world.field_map!=null else []
		for spawn: Variant in spawns:
			if spawn is Dictionary and "shop" in spawn.get("source523_actions",[]):
				merchant=str(spawn.get("id",""))
				break
		print("UI_COLD_STORE ",JSON.stringify({"merchant":merchant}))
		for i: int in range(repeat if not merchant.is_empty() else 0):
			await measure("store#%d" % i,func() -> Variant: world.hud.open_npc_shop(merchant); return world.hud.original_main_ui_status.get("store_window",{}),40)
			world.hud._close_workspace()
			await settle(30)
	print("UI_COLD_DONE ",JSON.stringify({"rows":rows.size()}))
	world.queue_free();await process_frame
	quit(0)
