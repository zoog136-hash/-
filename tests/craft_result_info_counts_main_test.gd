extends SceneTree
## The original 523 제작 결과 window shows its Nd_Info counts (대성공 / 성공 /
## 실패 N회) as the layout's own clips bring them in (Production_Result.csb
## animationList and timeline):
## - Fx_Fade_Active 5-50: the opening flash; Fx_Text_01..03 at alpha 0;
## - Fx_Font_Active 205-237: Fx_Text_01 / 02 / 03 alpha 0 -> 255 at
##   207-217 / 215-227 / 225-238, each with its Fx_LineGlow sweep;
## - Fx_Loop 55-200: all three at 255, repeating.
## Actual Main with the private UI pack (--source523-pack):
## 1. the real flow: the 제작 window crafts and its saved crafting_log entry
##    opens the result; the clips play Fade -> Font -> Loop; after them the
##    three counts are drawn and their values are that entry's counts;
## 2. a 대성공 and a 지급 없음 (실패) result show their own counts;
## 3. reduced motion enters Fx_Loop's first frame: the counts are shown at
##    once, no flash.
## With a GL display (xvfb-run) the Nd_Info pixels are compared shown /
## hidden once the clips have played.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PRODUCTION=preload("res://scripts/ui/original_ui/source_main_production_window.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_craft_result_window.gd")
const P="Production_Result_Layout/Nd_Info/"
const LABELS: Array[String]=["대성공","성공","실패"]
## Frames for Fade (45) + Font (32) at 60 fps, with margin.
const CLIP_WAIT: int=420
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var world: Node
var controller: Object

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("CRAFT_RESULT_INFO_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int) -> void:
	for i: int in range(count):await process_frame

func node_at(window: Object, suffix: String) -> Node2D:
	var located: Dictionary=window._locate(window._scene,window._out,suffix)
	if not located.get("ok",false):return null
	return located.player.source_nodes.get(located.offset) as Node2D

func text_of(node: Node) -> String:
	if node==null:return ""
	for child: Node in [node]+node.find_children("*","",true,false):
		if child.has_meta("source_text"):return str(child.get_meta("source_text").original_options.text)
	return ""

## {alpha: [3], labels: [3], values: [3], drawn: [3]} of Nd_Info now.
func info(window: Object) -> Dictionary:
	var found: Dictionary={"alpha":[],"labels":[],"values":[],"drawn":[]}
	for index: int in range(3):
		var fx: Node2D=node_at(window,P+"Fx_Text_%02d" % (index+1))
		# The layout timeline's own Alpha (Cocos opacity, 0..255) of Fx_Text_0N.
		found.alpha.append(snappedf(float((fx.get_meta("source_rgba",[0,0,0,-255]) as Array)[3])/255.0,0.01) if fx!=null else -1.0)
		found.drawn.append(fx!=null and fx.is_visible_in_tree())
		found.labels.append(text_of(node_at(window,P+"Fx_Text_%02d/Text_Info_%d" % [index+1,index+1])))
		found.values.append(text_of(node_at(window,P+"Fx_Text_%02d/Text_Info_%d_Value" % [index+1,index+1])))
	return found

static func expected_values(counts: Dictionary) -> Array:
	var values: Array=[]
	for label: String in LABELS:values.append("%d회" % int(counts.get(label,0)))
	return values

func shown(found: Dictionary) -> bool:
	for index: int in range(3):
		if not bool(found.drawn[index]) or float(found.alpha[index])<0.99:return false
	return true

## The clips the window played (empty on a build without them).
static func clips(window: Object) -> Array:
	var played: Variant=window.get("info_clips")
	return (played as Array).duplicate() if played is Array else []

func wait_clips(window: Object) -> void:
	var waited: int=0
	while waited<CLIP_WAIT and not (clips(window).size()>=3 and str(clips(window)[-1])=="Fx_Loop"):
		await process_frame
		waited+=1
	evidence["frames_to_loop"]=waited

func finish(mounted: bool) -> void:
	var result: Dictionary={"checks":checks,"failures":failures,"mounted":mounted,"evidence":evidence}
	result=PRESENCE.partial(result,mounted,"original 제작 결과 window")
	if mounted:result=PRESENCE.partial(result,DisplayServer.get_name()!="headless","GL pixel comparison","a GL display (xvfb-run)")
	print("CRAFT_RESULT_INFO_RESULT ",JSON.stringify(result))
	if is_instance_valid(world):world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func shot() -> Image:
	await RenderingServer.frame_post_draw
	var image: Image=root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image

## Changed pixels around Nd_Info with it shown and hidden (window frozen).
func info_pixels(window: Object) -> int:
	var nd: Node2D=node_at(window,"Production_Result_Layout/Nd_Info")
	if nd==null:return -1
	var scene: Node2D=window._scene
	var mode: int=scene.process_mode
	scene.process_mode=Node.PROCESS_MODE_DISABLED
	var a: Image=await shot()
	nd.hide()
	var b: Image=await shot()
	nd.show()
	scene.process_mode=mode
	var origin: Vector2=nd.get_global_transform_with_canvas().origin*Vector2(a.get_size())/root.get_visible_rect().size
	var count: int=0
	var delta: float=24.0/255.0
	for y: int in range(maxi(0,int(origin.y)-20),mini(a.get_height(),int(origin.y)+120)):
		for x: int in range(maxi(0,int(origin.x)-20),mini(a.get_width(),int(origin.x)+220)):
			var p: Color=a.get_pixel(x,y)
			var q: Color=b.get_pixel(x,y)
			if absf(p.r-q.r)>delta or absf(p.g-q.g)>delta or absf(p.b-q.b)>delta:count+=1
	return count

func run() -> void:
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
	# 1. The real flow.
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
	await frames(1)
	var window: Object=controller.feature_window("craft_result")
	if not check(window!=null and window.is_open(),"the craft opens the result window"):
		await finish(true)
		return
	var entry: Dictionary=(world.crafting_log as Array)[-1]
	var counts: Dictionary=WINDOW.counts(PRODUCTION.craft_result(world,entry))
	evidence["craft"]={"recipe":str(entry.get("recipe_id","")),"output":str(entry.get("output","")),"quantity":int(entry.get("quantity",0)),"counts":counts}
	var opening: Dictionary=info(window)
	evidence["opening"]=opening
	check(clips(window)==["Fx_Fade_Active"],"the result opens with Fx_Fade_Active: %s" % str(clips(window)))
	check(float(opening.alpha.max())<=0.01,"the counts are transparent during the flash: %s" % str(opening.alpha))
	await wait_clips(window)
	evidence["clips"]=clips(window)
	check(clips(window)==["Fx_Fade_Active","Fx_Font_Active","Fx_Loop"],"Fade -> Font -> Loop: %s" % str(clips(window)))
	var layout: Variant=window.get("_layout")
	var status: Dictionary=(layout as Node2D).call("playback_status") if is_instance_valid(layout) and layout is Node2D else {}
	check(str(status.get("clip",""))=="Fx_Loop" and bool(status.get("loop",false)),"Fx_Loop repeats: %s" % str(status))
	await frames(10)
	var settled: Dictionary=info(window)
	evidence["settled"]=settled
	check(shown(settled),"the three counts are drawn at full alpha: %s" % str(settled.alpha))
	check(settled.labels==LABELS,"the authored labels: %s" % str(settled.labels))
	check(settled.values==expected_values(counts),"the counts are the saved craft's: %s vs %s" % [str(settled.values),str(expected_values(counts))])
	for index: int in range(3):
		var glow: Node2D=node_at(window,P+["Fx_LineGlow","Fx_LineGlow_1","Fx_LineGlow_1_0"][index])
		check(glow!=null,"Fx_LineGlow sweep %d is mounted" % index)
	if DisplayServer.get_name()!="headless":
		var px: int=await info_pixels(window)
		evidence["info_pixels"]=px
		check(px>200,"Nd_Info draws its counts (%d px)" % px)
	controller.close_feature_windows("")
	await frames(3)
	# 2. 대성공 and 실패 results.
	for craft: Dictionary in [{"name":"체력 회복제","quantity":1,"batch":1,"label":"대성공","item_class_id":233},{"name":"지급 없음","quantity":0,"batch":1,"label":"실패","item_class_id":0}]:
		controller.try_open_feature_window("craft_result",[craft])
		window=controller.feature_window("craft_result")
		await wait_clips(window)
		await frames(10)
		var found: Dictionary=info(window)
		evidence[str(craft.label)]=found
		check(shown(found) and found.values==expected_values(WINDOW.counts(craft)),"%s shows %s: %s" % [str(craft.label),str(expected_values(WINDOW.counts(craft))),str(found)])
		controller.close_feature_windows("")
		await frames(3)
	# 3. Reduced motion.
	var settings: Dictionary=world.presentation_settings
	var before: Variant=settings.get("reduced_motion",false)
	settings["reduced_motion"]=true
	controller.try_open_feature_window("craft_result",[{"name":"체력 회복제","quantity":2,"batch":2,"label":"","item_class_id":233}])
	window=controller.feature_window("craft_result")
	await frames(2)
	var reduced: Dictionary=info(window)
	evidence["reduced"]={"clips":clips(window),"info":reduced}
	check(clips(window)==["Fx_Loop@55"] and shown(reduced) and reduced.values==["0회","2회","0회"],"reduced motion shows the counts at once: %s %s" % [str(clips(window)),str(reduced)])
	settings["reduced_motion"]=before
	controller.close_feature_windows("")
	await finish(true)
