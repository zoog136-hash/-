extends SceneTree
## Per-window content counts on the existing bounded window traces
## (source_action_timing.contents, called by source_main_window_kit after a
## window build): ui.trace.window.<n>.<screen>.<action>.nodes / textures /
## texture_kb next to at_us / duration_us, exported by the performance report
## like the other ui.trace counters. Diagnostics only.
## Pack-free: a fixture tree counts every node once and each distinct
## texture once (RGBA8-equivalent kB); nothing is added without a kept trace
## or with the logger off; the tree is not changed.
## Actual Main with the private UI pack (--source523-pack): real original
## windows (제작, 제작 결과, 성물 뽑기 결과) record their counts, matching a walk of
## the built window, and the walk's own time is reported.
const HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const TRACE=preload("res://scripts/ui/original_ui/source_action_timing.gd")
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const DIR:="user://window_content_counts_test"
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("WINDOW_CONTENT_COUNTS_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int) -> void:
	for i: int in range(count):await process_frame

func texture(width: int, height: int) -> Texture2D:
	return ImageTexture.create_from_image(Image.create(width,height,false,Image.FORMAT_RGBA8))

static func walk(scene: Node) -> Dictionary:
	var nodes: int=0
	var seen: Dictionary={}
	var texels: int=0
	for node: Node in [scene]+scene.find_children("*","",true,false):
		nodes+=1
		var t: Variant=node.get("texture") if (node is Sprite2D or node is TextureRect or node is NinePatchRect) else null
		if t is Texture2D and not seen.has((t as Texture2D).get_instance_id()):
			seen[(t as Texture2D).get_instance_id()]=true
			texels+=(t as Texture2D).get_width()*(t as Texture2D).get_height()
	return {"nodes":nodes,"textures":seen.size(),"texture_kb":texels*4/1024}

func fixture() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	HITCH.reset_for_test(DIR)
	var owner:=preload("res://scripts/ui/original_ui/source_main_craft_result_window.gd").new()
	var t: int=maxi(1,HITCH.now()-4000)
	HITCH.frame_at_for_test(t)
	var shared: Texture2D=texture(64,32)
	var scene:=Node2D.new()
	var a:=Sprite2D.new();a.texture=shared;scene.add_child(a)
	var b:=Sprite2D.new();b.texture=shared;a.add_child(b)
	var rect:=TextureRect.new();rect.texture=texture(16,16);scene.add_child(rect)
	var patch:=NinePatchRect.new();patch.texture=texture(128,128);scene.add_child(patch)
	scene.add_child(Node2D.new())
	var before: String=str(walk(scene))
	var prefix: String=TRACE.window(owner,false)
	TRACE.finish(prefix)
	TRACE.contents(prefix,scene)
	var counts: Dictionary=HITCH._counters
	check(prefix=="ui.trace.window.1.craft_result.open.","the window trace is kept: "+prefix)
	check(int(counts.get(prefix+"nodes",-1))==6,"six nodes counted once each: "+str(counts.get(prefix+"nodes")))
	check(int(counts.get(prefix+"textures",-1))==3,"a shared texture counts once (3 distinct)")
	check(int(counts.get(prefix+"texture_kb",-1))==(64*32+16*16+128*128)*4/1024,"texture_kb is the RGBA8-equivalent size of the distinct textures")
	check(str(walk(scene))==before,"the tree is unchanged")
	# Nothing without a kept trace.
	var size: int=counts.size()
	TRACE.contents("",scene)
	TRACE.contents("ui.trace.window.9.craft_result.open.",scene)
	check(HITCH._counters.size()==size,"no counts without a kept trace")
	HITCH.enabled=false
	check(TRACE.window(owner,false).is_empty(),"the disabled logger keeps no trace")
	HITCH.enabled=true
	scene.free()

func real_main() -> bool:
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world),"actual Main entry")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	var controller: Object=world.hud.get("original_main_ui_controller")
	if controller==null or not controller.has_method("feature_window_available") or not controller.feature_window_available("craft_result"):
		world.queue_free()
		return false
	await frames(30)
	HITCH.reset_for_test(DIR)
	HITCH.enabled=true
	var windows: Dictionary={}
	for key: String in ["production","craft_result","card_gacha_result"]:
		HITCH.frame_at_for_test(maxi(1,HITCH.now()-1000))
		if key=="production":
			controller.try_open_production_window(world)
		elif key=="craft_result":
			controller.try_open_feature_window("craft_result",[{"name":"체력 회복제","quantity":3,"batch":3,"label":"","item_class_id":233}])
		else:
			var rows: Array=[]
			for record: Dictionary in world.catalog_db.get("성물",[]):
				rows.append({"id":preload("res://scripts/card_draw_fusion.gd").card_id(record),"name":str(record.get("name","")),"grade":str(record.get("grade",""))})
				if rows.size()>=11:break
			world.hud.present_card_reveal("성물",{"ok":true,"category":"성물","results":rows,"count":rows.size(),"message":"상점 뽑기"},false)
		var window: Object=controller.production_window() if key=="production" else controller.feature_window(key)
		var screen: String={"production":"production","craft_result":"craft_result","card_gacha_result":"card_gacha"}[key]
		var found: String=""
		for counter: Variant in HITCH._counters:
			if str(counter).begins_with("ui.trace.window.") and str(counter).contains("."+screen+".") and str(counter).ends_with(".nodes"):found=str(counter).trim_suffix("nodes")
		var row: Dictionary={"prefix":found}
		if check(not found.is_empty() and window!=null and window.is_open(),"%s records its counts" % key):
			for field: String in ["nodes","textures","texture_kb","duration_us"]:row[field]=int(HITCH._counters.get(found+field,-1))
			var started: int=Time.get_ticks_usec()
			var walked: Dictionary=walk(window._scene)
			row["walk_us"]=Time.get_ticks_usec()-started
			row["walk"]=walked
			check(int(row.nodes)==int(walked.nodes) and int(row.textures)==int(walked.textures) and int(row.texture_kb)==int(walked.texture_kb),"%s counts match the built window: %s" % [key,str(row)])
			check(int(row.nodes)>0 and int(row.textures)>0,"%s has nodes and textures" % key)
		windows[key]=row
		if key=="production":window.close()
		controller.close_feature_windows("")
		await frames(3)
	evidence["windows"]=windows
	world.queue_free()
	await process_frame
	return true

func run() -> void:
	fixture()
	var mounted: bool=false
	if PRESENCE.definitions():mounted=await real_main()
	var result: Dictionary={"checks":checks,"failures":failures,"evidence":evidence,"mounted":mounted}
	result=PRESENCE.partial(result,mounted,"original windows on actual Main")
	print("WINDOW_CONTENT_COUNTS_RESULT ",JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
