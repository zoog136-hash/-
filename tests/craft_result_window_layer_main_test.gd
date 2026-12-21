extends SceneTree
## The original 523 제작 결과 window (ProductionResultScene) is drawn over the
## whole 제작 window (Production_Main) it opens on, as its own scene in the
## client. Actual Main with the private UI pack (--source523-pack), the real
## flow: the 제작 window crafts (source_main_production_window
## _craft_confirmed), the 제작 중 bar ends and the result opens over the still
## open 제작 window.
## - every drawn node of the 제작 window has a lower effective z than the
##   result window (authored zOrder is a sibling order in Cocos; the category
##   labels 전체 / 무기 / ... carry zOrder 1 and were drawn over the result);
## - the item information popup the result row opens
##   (source_main_item_tooltip Z_INDEX) stays above every node of the result;
## - with a GL display (xvfb-run) the drawn colours with the 제작 window shown
##   and hidden are the same: nothing of it shows through the result's opaque
##   Img_BG (FullFrameUI_BG01, 1600 x 675) during the opening flash and after.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const RESULT=preload("res://scripts/ui/original_ui/source_main_craft_result_window.gd")
const TOOLTIP=preload("res://scripts/ui/original_ui/source_main_item_tooltip.gd")
## A pixel counts as changed when one RGB channel moves more than this.
const CHANNEL_DELTA: float=24.0/255.0
## Changed pixels allowed between the two shots (moving world under the
## result's blended title light; the overlapped category labels alone
## changed several thousand).
const CHANGED_LIMIT: int=300
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var world: Node
var controller: Object

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("CRAFT_RESULT_LAYER_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int) -> void:
	for i: int in range(count):await process_frame

## z of `item` as drawn: its own z plus every relative ancestor's, up to the
## first absolute z or the canvas layer.
static func effective_z(item: CanvasItem) -> int:
	var total: int=0
	var node: Node=item
	while node is CanvasItem:
		var ci: CanvasItem=node
		total+=ci.z_index
		if not ci.z_as_relative:break
		node=node.get_parent()
	return total

static func drawn_z(scene: Node2D) -> Dictionary:
	var low: int=effective_z(scene)
	var high: int=low
	var top: String=""
	for node: Node in scene.find_children("*","CanvasItem",true,false):
		var ci: CanvasItem=node
		if not ci.is_visible_in_tree():continue
		var z: int=effective_z(ci)
		low=mini(low,z)
		if z>high:
			high=z
			top=str(scene.get_path_to(ci))
	return {"low":low,"high":high,"top":top.right(120)}

func shot() -> Image:
	await RenderingServer.frame_post_draw
	var image: Image=root.get_texture().get_image()
	# The screen shows colour only; the render target's alpha is not drawn.
	image.convert(Image.FORMAT_RGB8)
	return image

static func changed(a: Image, b: Image) -> int:
	var count: int=0
	for y: int in range(0,a.get_height(),2):
		for x: int in range(0,a.get_width(),2):
			var p: Color=a.get_pixel(x,y)
			var q: Color=b.get_pixel(x,y)
			if absf(p.r-q.r)>CHANNEL_DELTA or absf(p.g-q.g)>CHANNEL_DELTA or absf(p.b-q.b)>CHANNEL_DELTA:count+=1
	return count*4

## Pixels the 제작 window adds over the result at this moment (both scenes
## and the world frozen between the two shots).
func shows_through(production: Node2D, result_scene: Node2D) -> int:
	var modes: Array=[world.process_mode,production.process_mode,result_scene.process_mode]
	world.process_mode=Node.PROCESS_MODE_DISABLED
	production.process_mode=Node.PROCESS_MODE_DISABLED
	result_scene.process_mode=Node.PROCESS_MODE_DISABLED
	var shown: Image=await shot()
	production.hide()
	var hidden: Image=await shot()
	production.show()
	world.process_mode=modes[0]
	production.process_mode=modes[1]
	result_scene.process_mode=modes[2]
	return changed(shown,hidden)

func finish(mounted: bool) -> void:
	var result: Dictionary={"checks":checks,"failures":failures,"mounted":mounted,"evidence":evidence}
	result=PRESENCE.partial(result,mounted,"original 제작 / 제작 결과 windows")
	if mounted:result=PRESENCE.partial(result,DisplayServer.get_name()!="headless","GL pixel comparison","a GL display (xvfb-run)")
	print("CRAFT_RESULT_LAYER_RESULT ",JSON.stringify(result))
	if is_instance_valid(world):world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	check(RESULT.Z>150 and RESULT.Z<TOOLTIP.Z_INDEX,"the result window sits between the 제작 window (150) and the item popup (%d)" % TOOLTIP.Z_INDEX)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world),"actual Main entry")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	world.max_hp=999999;world.hp=999999
	world.death_recovery.state=world.death_recovery.fresh()
	for slot: Variant in world.quickslots:
		if slot is Dictionary:(slot as Dictionary)["auto"]=false
	controller=world.hud.original_main_ui_controller
	var opened: Dictionary=controller.try_open_production_window(world) if controller!=null and controller.has_method("try_open_production_window") else {}
	await frames(3)
	var w: Object=controller.production_window() if controller!=null and controller.has_method("production_window") else null
	if w==null or not opened.get("ok",false) or w.selected().is_empty():
		await finish(false)
		return
	var quote: Dictionary=world._craft_quote(w.selected(),1)
	for row: Dictionary in w._material_rows(world,quote):
		var name: String=str(row.get("item",""))
		if not name.is_empty():world.inventory[name]=int(world.inventory.get(name,0))+int(row.get("required",1))+5
	world.gold=int(world.gold)+10000000
	world.mark_ownership_changed()
	world._update_hud()
	await frames(3)
	w._craft_confirmed(1,w.selected(),1)
	var waited: int=0
	while w.progress_active() and waited<900:
		await process_frame
		waited+=1
	await frames(2)
	var window: Object=controller.feature_window("craft_result")
	var open: bool=window!=null and window.is_open()
	if not check(open and w.is_open(),"the result opens over the still open 제작 window"):
		await finish(true)
		return
	var production: Node2D=w._scene
	var result_scene: Node2D=window._scene
	var below: Dictionary=drawn_z(production)
	var above: Dictionary=drawn_z(result_scene)
	evidence["production_z"]=below
	evidence["result_z"]=above
	evidence["same_parent"]=production.get_parent()==result_scene.get_parent()
	check(production.get_parent()==result_scene.get_parent(),"both windows share the original window host")
	check(above.low>below.high,"every drawn 제작 node is below the result (제작 up to %d at %s, result from %d)" % [below.high,below.top,above.low])
	# The row's own item information popup (Production_Slot/Btn).
	var item_id: int=int(window.result.get("item_class_id",0))
	evidence["item_class_id"]=item_id
	if check(item_id>0,"the result row names its original item"):
		window._open_item_info(item_id)
		await frames(3)
		var popup: Variant=controller.item_tooltip() if controller.has_method("item_tooltip") else null
		var popup_scene: Variant=popup.get("_scene") if popup!=null else null
		if check(controller.item_tooltip_is_open() and popup_scene is Node2D,"the result row opens the item information popup"):
			var info: Dictionary=drawn_z(popup_scene)
			evidence["item_popup_z"]=info
			check(info.low>above.high,"the item popup stays above the result (popup from %d, result up to %d)" % [info.low,above.high])
		controller.close_item_tooltip()
		await frames(2)
	if DisplayServer.get_name()!="headless":
		# During the opening flash (Fx_Fade_Active) and once it has ended.
		var flash: int=await shows_through(production,result_scene)
		await frames(240)
		var settled: int=await shows_through(production,result_scene)
		evidence["changed_pixels"]={"flash":flash,"settled":settled}
		check(flash<=CHANGED_LIMIT,"nothing of the 제작 window shows through the opening flash (%d px)" % flash)
		check(settled<=CHANGED_LIMIT,"nothing of the 제작 window shows through the result (%d px)" % settled)
	await finish(true)
