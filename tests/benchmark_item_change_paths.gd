extends SceneTree
## Per-change cost of the item/HUD/save paths in the real Main with a
## phone-sized bag (run with the original pack, --fixed-fps 60). Each path is
## called after one single-unit count change, as one pickup or potion would,
## and timed directly. Test-only; nothing is saved to disk (validate only).
## Args: --bag=<distinct entries, default 600> --reps=<default 40>
const QA=preload("res://tests/qa_class_selection.gd")
const HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
var world: Node

func _initialize() -> void: call_deferred("run")

func arg(name: String,fallback: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--"+name+"="): return value.split("=",true,1)[1]
	return fallback

func bump(name_value: String) -> void:
	world.mark_ownership_changed()
	world.inventory[name_value]=int(world.inventory.get(name_value,0))+1

func time_path(label: String, reps: int, name_value: String, path: Callable) -> void:
	var samples: PackedFloat64Array=[]
	HITCH.take_window(60)
	for i: int in range(reps):
		bump(name_value)
		var started: int=Time.get_ticks_usec()
		path.call()
		samples.append(float(Time.get_ticks_usec()-started)/1000.0)
		await process_frame
	var sorted:=samples.duplicate();sorted.sort()
	var total:=0.0
	for v: float in samples: total+=v
	var window: Dictionary=HITCH.take_window(60)
	print("CHANGE_PATH ",JSON.stringify({"detail_top":str(window.get("detail_top","")).left(1400),"path":label,"reps":reps,"mean_ms":snappedf(total/reps,0.001),"median_ms":snappedf(sorted[reps/2],0.001),"max_ms":snappedf(sorted[-1],0.001),"bag":world.inventory.size(),"instances":world.item_instances.size()}))

func run() -> void:
	seed(20261208)
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	if not QA.enter_game(world): print("CHANGE_PATH_FAIL enter");quit(1);return
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	for i: int in range(300): await process_frame
	var ids: Array=world.catalog_item_by_source_id.keys()
	ids.sort()
	var want: int=int(arg("bag","600"))
	var step: int=maxi(1,ids.size()/maxi(1,want*3))
	var at:=0
	while at<ids.size() and world.inventory.size()+world.item_instances.size()<want:
		world._grant_playtest_catalog_variant(str(ids[at]),3)
		at+=step
		if at%(step*25)==0: await process_frame
	for i: int in range(60): await process_frame
	var potion: String=world.hud_potion_name()
	var stack: String=potion
	if stack.is_empty():
		for key: Variant in world.inventory.keys():
			if str(key)!="아데나" and world._equipment_slot_base(world._find_catalog_item_record(str(key)))=="": stack=str(key);break
	print("CHANGE_PATH_SETUP ",JSON.stringify({"bag":world.inventory.size(),"instances":world.item_instances.size(),"stack":stack,"potion":potion}))
	var reps: int=int(arg("reps","40"))
	await time_path("merge_native_stacks",reps,stack,func() -> void: world._merge_native_stacks())
	await time_path("refresh_inventory_hud",reps,stack,func() -> void: world._refresh_inventory_hud())
	await time_path("hud_potion_name",reps,stack,func() -> void: world.hud_potion_name())
	await time_path("update_hud",reps,stack,func() -> void: world._update_hud())
	await time_path("save_validate_only",reps,stack,func() -> void: world._save_game(true,{},{},true))
	world.hud.toggle_inventory()
	for i: int in range(30): await process_frame
	await time_path("bag_open_refresh_inventory_hud",reps,stack,func() -> void: world._refresh_inventory_hud())
	await time_path("bag_open_update_hud",reps,stack,func() -> void: world._update_hud())
	print("CHANGE_PATH_DONE")
	world.queue_free();await process_frame
	quit(0)
