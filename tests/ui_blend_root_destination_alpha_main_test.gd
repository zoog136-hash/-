extends SceneTree
## Original UI blends reading destination alpha (GL factors 772 DST_ALPHA and
## 774 DST_COLOR) on the opaque root window read it as 1, as the original
## Cocos framebuffer holds it under opaque UI (source_blend.for_target).
## Pack-free:
## - the exact material of every 772/774 pair is unchanged (same object,
##   same shader code) and its opaque-root twin differs by exactly the line
##   `destination.a = 1.0;`; other pairs have no twin;
## - an item in a SubViewport (transparent or not) or on a transparent root
##   keeps the exact material object; on the opaque root it takes the twin.
## Actual Main with the private UI pack (--source523-pack) and a GL display
## (xvfb-run): for each window that draws such blends (제작 결과, the HUD's
## attack pad, 성물 뽑기 결과, 강화 결과) the frame is drawn with the twin and
## with the copied alpha (opaque_root_destination_alpha_one false: the build
## before this change), World name cards shown and hidden:
## - 제작 결과: the World name cards no longer show through the window
##   (Sp_Light_13 772:771 over a name card under the title);
## - every window: pixels that differ between the two builds are pixels the
##   World name cards change under the previous build (the only places the
##   copied alpha is below 1) and nowhere else.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const BLEND=preload("res://scripts/ui/original_ui/source_blend.gd")
const DESTINATION_COPY=preload("res://scripts/ui/original_ui/source_destination_copy.gd")
const ENCHANT_RESULT=preload("res://scripts/ui/original_ui/source_main_enchant_result_window.gd")
const NAME_GROUP:="source_name_cards"
const DELTA: float=12.0/255.0
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var world: Node

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("UI_BLEND_ROOT_ALPHA_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int) -> void:
	for i: int in range(count):await process_frame

func texture() -> Texture2D:
	var image:=Image.create(8,8,false,Image.FORMAT_RGBA8)
	image.fill(Color(1,0.5,0.25,0.5))
	return ImageTexture.create_from_image(image)

func pack_free() -> void:
	var tex: Texture2D=texture()
	var pairs: Array=[]
	for pair: String in BLEND.PAIRS:
		var base: ShaderMaterial=BLEND.material(tex,pair)
		if base==null:continue
		check(BLEND.material(tex,pair)==base,"%s: the exact material is the shared cached one" % pair)
		var probe:=Sprite2D.new()
		probe.texture=tex
		probe.material=base
		root.add_child(probe)
		DESTINATION_COPY.match_target(probe)
		var reads: bool=BLEND.reads_destination_alpha(pair)
		if not BLEND.screen_copy_available:
			check(probe.material==base,"%s: without the screen copy the fixed blend stays" % pair)
		elif reads:
			pairs.append(pair)
			var twin: ShaderMaterial=probe.material
			check(twin!=base and twin.shader.code==base.shader.code.replace(BLEND.DESTINATION_SAMPLE,BLEND.DESTINATION_SAMPLE+"    destination.a = 1.0;\n"),"%s: the opaque-root twin only reads destination alpha as 1" % pair)
			check(twin.get_shader_parameter("source_pma")==base.get_shader_parameter("source_pma"),"%s: the twin keeps source_pma" % pair)
		else:
			check(probe.material==base,"%s: a pair without destination alpha keeps its material" % pair)
		probe.queue_free()
		# SubViewports keep the exact material, transparent or not.
		for transparent: bool in [true,false]:
			var view:=SubViewport.new()
			view.size=Vector2i(16,16)
			view.transparent_bg=transparent
			root.add_child(view)
			var sprite:=Sprite2D.new()
			sprite.texture=tex
			sprite.material=base
			view.add_child(sprite)
			DESTINATION_COPY.match_target(sprite)
			check(sprite.material==base and (sprite.material as ShaderMaterial).shader==base.shader,"%s: a SubViewport (transparent %s) keeps the exact material" % [pair,str(transparent)])
			view.queue_free()
	# A transparent root keeps the copied alpha too.
	var tex_pair: String="772:771"
	var exact: ShaderMaterial=BLEND.material(tex,tex_pair)
	var item:=Sprite2D.new()
	item.texture=tex
	item.material=exact
	root.add_child(item)
	var was: bool=root.transparent_bg
	root.transparent_bg=true
	DESTINATION_COPY.match_target(item)
	check(item.material==exact,"a transparent root keeps the exact material")
	root.transparent_bg=false
	DESTINATION_COPY.match_target(item)
	check(BLEND.screen_copy_available==false or item.material!=exact,"the opaque root takes the twin")
	root.transparent_bg=was
	DESTINATION_COPY.match_target(item)
	check(item.material==BLEND.for_target(exact,item),"the item follows its target back")
	item.queue_free()
	evidence["destination_alpha_pairs"]=pairs
	await frames(2)

func shot() -> Image:
	await RenderingServer.frame_post_draw
	var image: Image=root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image

## Items under `node` drawing a 772/774 exact blend (or its twin).
static func destination_alpha_items(node: Node) -> int:
	var count: int=0
	for child: Node in node.find_children("*","CanvasItem",true,false):
		var material: Material=(child as CanvasItem).material
		if material is ShaderMaterial and BLEND.reads_destination_alpha(str(material.get_meta(BLEND.PAIR_META,""))) and (child as CanvasItem).is_visible_in_tree():count+=1
	return count

## World-canvas text leaves alpha 0 under its glyphs on some GL drivers and not
## on others, and which name card stands under the title changes with the event
## NPCs. One World item that always leaves alpha 0 stands there instead.
func put_alpha_hole(host: Node) -> bool:
	if host==null:return false
	for item: Node in host.find_children("*","CanvasItem",true,false):
		var material: Material=(item as CanvasItem).material
		if not material is ShaderMaterial or not BLEND.reads_destination_alpha(str(material.get_meta(BLEND.PAIR_META,""))) or not (item as CanvasItem).is_visible_in_tree() or not item.has_method("get_rect"):continue
		var hole:=ColorRect.new()
		hole.name="AlphaZeroName"
		hole.size=Vector2(80,16)
		hole.z_index=RenderingServer.CANVAS_ITEM_Z_MAX
		hole.add_to_group(NAME_GROUP)
		var shader:=Shader.new()
		shader.code="shader_type canvas_item;\nrender_mode blend_disabled, unshaded;\nvoid fragment(){COLOR=vec4(1.0,1.0,1.0,0.0);}"
		hole.material=ShaderMaterial.new()
		hole.material.shader=shader
		world.add_child(hole)
		var at: Vector2=(item as CanvasItem).get_global_transform_with_canvas()*(item.get_rect() as Rect2).get_center()
		hole.global_position=hole.get_canvas_transform().affine_inverse()*at-hole.size*0.5
		return true
	return false

var _hidden_names: Array[CanvasItem]=[]
func set_names(shown: bool) -> void:
	if not shown:
		for node: Node in get_nodes_in_group(NAME_GROUP):
			if node is CanvasItem and (node as CanvasItem).visible:
				(node as CanvasItem).visible=false
				_hidden_names.append(node)
		return
	for item: CanvasItem in _hidden_names:
		if is_instance_valid(item):item.visible=true
	_hidden_names.clear()

static func differs(p: Color, q: Color) -> bool:
	return absf(p.r-q.r)>DELTA or absf(p.g-q.g)>DELTA or absf(p.b-q.b)>DELTA

## Pixels where `a` and `b` differ while `a` and `again` (the same build,
## drawn again) agree; `outside_name_cards` counts those that do not change
## when the World name cards are hidden under the previous build
## (`names` / `no_names`), i.e. that World text alpha does not reach.
static func build_diff(a: Image, again: Image, b: Image, names: Image, no_names: Image) -> Dictionary:
	var changed: int=0
	var outside: int=0
	var unsteady: int=0
	for y: int in range(a.get_height()):
		for x: int in range(a.get_width()):
			var p: Color=a.get_pixel(x,y)
			if differs(p,again.get_pixel(x,y)):
				unsteady+=1
				continue
			if not differs(p,b.get_pixel(x,y)):continue
			changed+=1
			if not differs(names.get_pixel(x,y),no_names.get_pixel(x,y)):outside+=1
	return {"changed":changed,"outside_name_cards":outside,"unsteady_excluded":unsteady}

static func count_diff(a: Image, again: Image, b: Image) -> int:
	var changed: int=0
	for y: int in range(a.get_height()):
		for x: int in range(a.get_width()):
			var p: Color=a.get_pixel(x,y)
			if not differs(p,again.get_pixel(x,y)) and differs(p,b.get_pixel(x,y)):changed+=1
	return changed

## The frame frozen (tree paused, the window, HUD and World not processing)
## and drawn with both builds, name cards shown and hidden.
func measure(name: String, host: Node, full_screen: bool) -> Dictionary:
	var frozen: Array=[]
	for node: Node in [world,world.hud,host]:
		if node!=null and is_instance_valid(node):
			frozen.append([node,node.process_mode])
			node.process_mode=Node.PROCESS_MODE_DISABLED
	paused=true
	await frames(2)
	var shots: Dictionary={}
	for step: Array in [[true,true,"a"],[false,true,"b"],[true,true,"again"],[false,false,"b_hidden"],[true,false,"a_hidden"],[false,true,"b_again"]]:
		BLEND.opaque_root_destination_alpha_one=step[0]
		set_names(step[1])
		await process_frame
		shots[step[2]]=await shot()
	set_names(true)
	BLEND.opaque_root_destination_alpha_one=true
	paused=false
	for pair: Array in frozen:
		if is_instance_valid(pair[0]):(pair[0] as Node).process_mode=pair[1]
	var row: Dictionary={"destination_alpha_items":destination_alpha_items(host) if host!=null else 0,
		"builds":build_diff(shots.a,shots.again,shots.b,shots.b,shots.b_hidden)}
	if full_screen:
		row["name_cards_show_through_before"]=count_diff(shots.b,shots.b_again,shots.b_hidden)
		row["name_cards_show_through_after"]=count_diff(shots.a,shots.again,shots.a_hidden)
	evidence[name]=row
	check(int(row.builds.outside_name_cards)==0,"%s: the builds differ only on World name cards (%s)" % [name,str(row.builds)])
	return row

func finish(mounted: bool) -> void:
	var result: Dictionary={"checks":checks,"failures":failures,"mounted":mounted,"evidence":evidence}
	result=PRESENCE.partial(result,mounted,"original windows on actual Main")
	if mounted:result=PRESENCE.partial(result,DisplayServer.get_name()!="headless","GL pixel comparison","a GL display (xvfb-run)")
	print("UI_BLEND_ROOT_ALPHA_RESULT ",JSON.stringify(result))
	if is_instance_valid(world):world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	await pack_free()
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world),"actual Main entry")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	world.max_hp=999999;world.hp=999999
	world.death_recovery.state=world.death_recovery.fresh()
	var hud: Node=world.hud
	var controller: Object=hud.get("original_main_ui_controller")
	var mounted: bool=controller!=null and controller.has_method("feature_window_available") and controller.feature_window_available("craft_result")
	if not mounted or DisplayServer.get_name()=="headless":
		await finish(mounted)
		return
	await frames(60)
	# The HUD alone (attack pad Hud_AttackPad).
	await measure("hud",hud,false)
	# 제작 결과.
	controller.try_open_feature_window("craft_result",[{"name":"체력 회복제","quantity":3,"batch":3,"label":"","item_class_id":233}])
	var craft: Object=controller.feature_window("craft_result")
	await frames(240)
	check(put_alpha_hole(craft._scene if craft!=null else null),"제작 결과: a World item with alpha 0 stands under the title's light")
	var row: Dictionary=await measure("craft_result",craft._scene if craft!=null else null,true)
	check(int(row.get("name_cards_show_through_before",0))>0,"제작 결과: name cards showed through before (%d px)" % int(row.get("name_cards_show_through_before",0)))
	check(int(row.get("name_cards_show_through_after",-1))==0,"제작 결과: no name card shows through (%d px)" % int(row.get("name_cards_show_through_after",-1)))
	controller.close_feature_windows("")
	await frames(3)
	# 성물 뽑기 결과 (BM_Gacha).
	var rows: Array=[]
	for record: Dictionary in world.catalog_db.get("성물",[]):
		rows.append({"id":preload("res://scripts/card_draw_fusion.gd").card_id(record),"name":str(record.get("name","")),"grade":str(record.get("grade",""))})
		if rows.size()>=11:break
	if controller.feature_window_available("card_gacha_result") and rows.size()==11:
		seed(1868)
		hud.present_card_reveal("성물",{"ok":true,"category":"성물","results":rows,"count":rows.size(),"message":"상점 뽑기"},false)
		await frames(240)
		var gacha: Object=controller.feature_window("card_gacha_result")
		await measure("card_gacha_result",gacha._scene if gacha!=null and gacha.is_open() else null,true)
		controller.close_feature_windows("")
		await frames(3)
	else:
		evidence["card_gacha_result"]="unavailable"
	# 강화 결과 (Enchant_Result).
	var screen: RefCounted=ENCHANT_RESULT.new()
	var configured: Dictionary=screen.configure(controller._pack,hud)
	var opened: Dictionary=screen.open(controller._coordinates,{"kind":"success","outcome":"success","text":"강화 성공","title":"체력 회복제","record":{},"from":0,"to":1,"rows":func() -> Array: return []},{}) if configured.get("ok",false) else configured
	if opened.get("ok",false):
		await frames(40)
		await measure("enchant_result",screen._scene,false)
		screen.close()
	else:
		evidence["enchant_result"]="unavailable: "+str(opened).left(200)
	await frames(3)
	await finish(true)
