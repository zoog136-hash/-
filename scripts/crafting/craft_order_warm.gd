extends RefCounted
## The 제작 window orders its recipes by what can be made now, so its first open
## bound the original definitions of every recipe the bag may pay, in the tap's
## frame (phone 523.2622: craft.recipe_order 756 ms). Those definitions do not
## depend on the bag's amounts: while the full menu is open they are bound a few
## milliseconds per frame. Nothing is answered here; the window asks its own
## quotes. Kept is what that first open would keep anyway.
const CraftTabs=preload("res://scripts/crafting/craft_tabs523.gd")
const MEMORY_PRESSURE=preload("res://scripts/boot/memory_pressure.gd")
const FRAME_HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
## The tab the window opens on first (장비, ItemCraftView MainCategoryID).
const FIRST_CATEGORY: int=1
const FRAME_BUDGET_USEC: int=2000
static var _running: bool=false
static var last_run: Dictionary={}

static func running() -> bool:
	return _running

static func start(world: Node) -> bool:
	if _running or MEMORY_PRESSURE.low or world==null or not world.is_inside_tree() or not world.has_method("production_prepare_recipe"):return false
	if (world.crafting.recipes as Dictionary).is_empty():return false
	_run(weakref(world))
	return true

static func _run(owner: WeakRef) -> void:
	_running=true
	last_run={"asked":0,"prepared":0,"frames":0,"done":false}
	var tree: SceneTree=Engine.get_main_loop()
	# The menu's own frame builds its page.
	await tree.process_frame
	var ids: Array=[]
	var at: int=-1
	while true:
		var world: Node=owner.get_ref()
		if MEMORY_PRESSURE.low or not is_instance_valid(world) or not world.is_inside_tree():break
		var registry: Dictionary=world.crafting.recipes
		var started: int=FRAME_HITCH.now()
		if at<0:
			var views: Dictionary=CraftTabs.view_categories(registry)
			for id: String in views:
				if int(views[id][0])==FIRST_CATEGORY:ids.append(id)
			at=0
		while at<ids.size() and FRAME_HITCH.now()-started<FRAME_BUDGET_USEC:
			last_run.asked+=1
			if world.production_prepare_recipe(ids[at]):last_run.prepared+=1
			at+=1
		FRAME_HITCH.detail("craft.order_warm",started)
		world=null
		if at>=ids.size():
			last_run.done=true
			break
		last_run.frames+=1
		await tree.process_frame
	_running=false
