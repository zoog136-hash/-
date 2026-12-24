extends SceneTree
## With a blend that reads no destination copy (the phone's fixed ones) an
## original emitter draws all its particles as one canvas item (source_particle
## one_item) instead of one sprite and one draw call each. The pixels must be
## those of the sprites: every blend pair with overlapping, turned, scaled and
## empty particles on opaque and transparent targets under a clip, and with the
## pack every panel of the original Fx_Item_Bless at the same seeds. Exact blends keep a sprite and a copy per particle.
## Headless nothing is drawn: only the structure and the node count are checked
## and the marker says that the pixels were not. They are compared on a display in
## the pack run and, without the pack, in source-sp2-compositor.yml.
const PARTICLE=preload("res://scripts/ui/original_ui/source_particle.gd")
const BLEND=preload("res://scripts/ui/original_ui/source_blend.gd")
const FX=preload("res://scripts/ui/original_ui/source_item_bless_fx.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const GLINTS: int=14
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var pixel_comparisons: int=0

class FakePack extends RefCounted:
	var image: Texture2D
	func particle(_options: Dictionary) -> Dictionary:
		return {"ok":true,"member":"synthetic.plist","texture_member":"synthetic.png","texture":image,"values":{"maxParticles":4,"emitterType":0,"particleLifespan":3.0,"duration":-1.0,"startParticleSize":8.0,"finishParticleSize":-1.0,
			"startColorRed":1.0,"startColorGreen":1.0,"startColorBlue":1.0,"startColorAlpha":0.5,"finishColorRed":1.0,"finishColorGreen":1.0,"finishColorBlue":1.0,"finishColorAlpha":0.5}}

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("SOURCE_PARTICLE_ONE_ITEM_FAIL: ",label)
	return ok

func _initialize() -> void:_run.call_deferred()

func _run() -> void:
	var available: bool=BLEND.screen_copy_available
	structure()
	BLEND.screen_copy_available=false
	var drawn: bool=DisplayServer.get_name()!="headless"
	if drawn:await synthetic_pixels()
	var pack: bool=PRESENCE.definitions() and FX.pack()!=null
	if pack:
		if drawn:await original_pixels()
		await cost(drawn)
	PARTICLE.one_item=true
	BLEND.screen_copy_available=available
	print("SOURCE_PARTICLE_ONE_ITEM_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"pixel_comparisons":pixel_comparisons,"evidence":evidence},pack and drawn,"pixels of the original glint","a GL display")))
	quit(0 if failures.is_empty() else 1)

func texture(pma: bool) -> Texture2D:
	var image:=Image.create_empty(16,16,false,Image.FORMAT_RGBA8)
	for y: int in 16:
		for x: int in 16:
			var a: float=float((x*23+y*11)%256)/255.0
			var color:=Color(float(x)/15.0,float(y)/15.0,float((x+y)%16)/15.0,a)
			if pma:color=Color(color.r*a,color.g*a,color.b*a,a)
			image.set_pixel(x,y,color)
	var result:=ImageTexture.create_from_image(image)
	result.set_meta("cocos_premultiplied",pma)
	return result

func emitter(pair: String, pma: bool, parent: Node) -> Node2D:
	var pack:=FakePack.new()
	pack.image=texture(pma)
	var made: Node2D=PARTICLE.new()
	var factors: PackedStringArray=pair.split(":")
	check(made.configure(pack,{"fileNameData":{},"blendFunc":[int(factors[0]),int(factors[1])]},func() -> float:return 0.0).get("ok",false),pair+": the emitter configures")
	parent.add_child(made)
	made.set_process(false)
	return made

func structure() -> void:
	var holder:=Node2D.new()
	root.add_child(holder)
	BLEND.screen_copy_available=false
	var fixed: Node2D=emitter("770:1",false,holder)
	fixed.advance(1.6)
	check(fixed.state.particles.size()==2 and fixed.get_child_count()==0 and fixed.material==BLEND.material(fixed.original_texture,"770:1",true),"a copy-free blend: two particles, no node of their own, the blend on the emitter")
	check(fixed.set_source_blend("770:771") and fixed.material==BLEND.material(fixed.original_texture,"770:771",true) and fixed.get_child_count()==0,"a blend change is drawn with the new blend")
	fixed.hide()
	fixed.state.particles.clear()
	fixed.advance(0.0)
	fixed.show()
	fixed.advance(1.6)
	check(fixed.state.particles.size()>0 and fixed.get_child_count()==0,"hidden and shown again it is still one item")
	BLEND.screen_copy_available=true
	var exact: Node2D=emitter("770:1",false,holder)
	exact.advance(1.6)
	check(exact.material==null and exact._quads.size()==2 and exact._copies.size()==2 and exact.get_child_count()==4,"an exact blend keeps a sprite and a copy per particle")
	BLEND.screen_copy_available=false
	exact.advance(0.1)
	check(exact.material==null and exact._quads.size()==exact.state.particles.size(),"and never mixes both ways")
	holder.free()

func target(transparent: bool, size: Vector2i) -> SubViewport:
	var made:=SubViewport.new()
	made.size=size
	made.transparent_bg=transparent
	made.disable_3d=true
	made.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(made)
	var ground:=ColorRect.new()
	ground.size=Vector2(size)*Vector2(1.0,0.7)
	ground.color=Color(0.17,0.39,0.63,0.57)
	made.add_child(ground)
	return made

## A headless run never draws: frame_post_draw would wait for ever.
func frame(drawn: bool) -> void:
	if drawn:await RenderingServer.frame_post_draw
	else:await process_frame

func pixels(from: SubViewport) -> PackedByteArray:
	var image: Image=from.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	return image.get_data()

func synthetic_pixels() -> void:
	var dice:=RandomNumberGenerator.new()
	dice.seed=523
	var many: Array=[]
	for i: int in range(60):
		many.append({"position":Vector2(dice.randf_range(-50,50),dice.randf_range(-40,40)),"rotation":dice.randf_range(-360,360),"size":0.0 if i%17==0 else dice.randf_range(0.3,44.0),
			"color":Color(dice.randf(),dice.randf(),dice.randf(),0.0 if i%13==0 else dice.randf())})
	var compared: int=0
	for transparent: bool in [false,true]:
		for index: int in BLEND.PAIRS.size():
			var pair: String=BLEND.PAIRS[index]
			var views: Array=[]
			for one: bool in [true,false]:
				var view: SubViewport=target(transparent,Vector2i(120,96))
				var clip:=Control.new()
				clip.clip_contents=true
				clip.position=Vector2(9.0,7.0)
				clip.size=Vector2(90.0,71.0)
				view.add_child(clip)
				PARTICLE.one_item=one
				var made: Node2D=emitter(pair,index%2==1,clip)
				made.position=Vector2(47.3,37.6)
				made.scale=Vector2(1.15,1.15)
				made.modulate=Color(0.9,0.8,1.0,0.85)
				made.state.particles.assign(many)
				made._sync_quads()
				check((made.get_child_count()==0)==one,pair+": each view draws its own way")
				views.append([view,made])
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var new_pixels: PackedByteArray=pixels(views[0][0])
			check(new_pixels==pixels(views[1][0]),"%s, transparent %s: the same pixels as the sprites" % [pair,transparent])
			for row: Array in views:row[1].hide()
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			check(new_pixels!=pixels(views[0][0]),pair+": the particles are really drawn")
			compared+=1
			for row: Array in views:row[0].free()
	evidence["synthetic_comparisons"]=compared
	pixel_comparisons+=compared

## The glint of `panel` at `at` in `view`, with seeded emitters and its clocks
## stopped (entering the tree starts _process, so only then).
func glint(panel: String, one: bool, seed_value: int, view: SubViewport, at: Vector2) -> Array:
	PARTICLE.one_item=one
	var scene: Node2D=FX.build(panel).scene
	scene.position=at
	view.add_child(scene)
	scene.set_process(false)
	var emitters: Array=[]
	for node: Node in scene.find_children("*","",true,false):
		if not node.has_meta("source_particle"):continue
		var made: Node2D=node.get_meta("source_particle")
		made.set_process(false)
		var dice:=RandomNumberGenerator.new()
		dice.seed=seed_value+emitters.size()
		made.state.random_source=func() -> float:return dice.randf_range(-1.0,1.0)
		emitters.append(made)
	return [scene,emitters]

func original_pixels() -> void:
	var compared: int=0
	for panel: String in FX.PANELS:
		var views: Array=[]
		for one: bool in [true,false]:
			var view: SubViewport=target(false,Vector2i(100,100))
			var made: Array=glint(panel,one,41,view,Vector2(50.0,50.0))
			views.append([view,made])
		for frame: int in range(1,241):
			for row: Array in views:
				PARTICLE.one_item=is_same(row,views[0])
				row[1][0].seek_frame(frame)
				for made: Node2D in row[1][1]:made.advance(1.0/60.0)
			if frame not in [3,60,151,240]:continue
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var both: Array=views.map(func(row: Array) -> PackedByteArray:return pixels(row[0]))
			var held: Array=views.map(func(row: Array) -> int:return row[1][1].reduce(func(sum: int, made: Node2D) -> int:return sum+made.state.particles.size(),0))
			check(both[0]==both[1] and held[0]==held[1],"%s frame %d: the same pixels with %s particles" % [panel,frame,str(held)])
			compared+=1
		check(views[0][1][1].all(func(made: Node2D) -> bool:return made.get_child_count()==0) and views[1][1][1].all(func(made: Node2D) -> bool:return made.get_child_count()==2*made._quads.size() and not made._quads.is_empty()),panel+": each view drew its own way")
		for row: Array in views:row[0].free()
	evidence["original_comparisons"]=compared
	pixel_comparisons+=compared

## Fourteen glints, a bag view full of blessed items: nodes, memory, step time.
func cost(drawn: bool) -> void:
	for one: bool in [false,true,false,true]:
		var held: int=OS.get_static_memory_usage()
		var nodes: int=int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		var view: SubViewport=target(false,Vector2i(1000,100))
		var emitters: Array=[]
		for i: int in GLINTS:
			var made: Array=glint("Panel_Fx_Unique",one,100+i,view,Vector2(40.0+68.0*i,50.0))
			emitters.append_array(made[1])
		for step: int in range(300):
			for made: Node2D in emitters:made.advance(1.0/60.0)
		var row: Dictionary={"nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))-nodes,"kb":(OS.get_static_memory_usage()-held)/1024,"particles":emitters.reduce(func(sum: int, made: Node2D) -> int:return sum+made.state.particles.size(),0)}
		await frame(drawn)
		await frame(drawn)
		# One frame of all emitters: the step, and what their items draw, between
		# two marks redrawn just before and after them.
		var marks: Array=[Node2D.new(),Node2D.new()]
		var clock: Dictionary={}
		for index: int in 2:
			view.add_child(marks[index])
			marks[index].draw.connect(func() -> void:clock[index]=Time.get_ticks_usec())
		await frame(drawn)
		var steps: Array=[]
		var draws: Array=[]
		for turn: int in range(120):
			var started: int=Time.get_ticks_usec()
			marks[0].queue_redraw()
			for made: Node2D in emitters:made.advance(1.0/60.0)
			marks[1].queue_redraw()
			steps.append(Time.get_ticks_usec()-started)
			clock.clear()
			await frame(drawn)
			draws.append(int(clock.get(1,0))-int(clock.get(0,0)))
		steps.sort()
		draws.sort()
		row["step_us"]=steps[60]
		if drawn:row["draw_us"]=draws[60]
		if drawn:row["draw_calls"]=RenderingServer.viewport_get_render_info(view.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		evidence[("one_item" if one else "sprites")+("_again" if evidence.has("one_item" if one else "sprites") else "")]=row
		view.free()
		await process_frame
	check(evidence.one_item.nodes<evidence.sprites.nodes,"fewer nodes: %d instead of %d" % [evidence.one_item.nodes,evidence.sprites.nodes])
	if drawn:check(evidence.one_item.draw_calls*3<evidence.sprites.draw_calls,"far fewer draw calls: %d instead of %d" % [evidence.one_item.draw_calls,evidence.sprites.draw_calls])
