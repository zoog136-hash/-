extends SceneTree
## Compatibility GL differential: a particle quad coloured through
## self_modulate draws the same pixels as the per-colour display material
## (MATERIAL.bind_display) under the exact (screen copy) and Android (fixed)
## blends, and a different colour does not (negative control).
## Run under a real GL display; headless has no pixels and only skips.
const BLEND=preload("res://scripts/ui/original_ui/source_blend.gd")
const MATERIAL=preload("res://scripts/ui/original_ui/source_material.gd")
const COPY=preload("res://scripts/ui/original_ui/source_destination_copy.gd")
var checks:=0
var failures:Array[String]=[]
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures.append(label);printerr("PARTICLE_VERTEX_COLOR_GL_FAIL ",label)
func _initialize()->void:run.call_deferred()
func run()->void:
	if DisplayServer.get_name()=="headless":
		print("PARTICLE_VERTEX_COLOR_GL_RESULT ",JSON.stringify({"checks":0,"failures":[],"skipped":"headless"}))
		quit(0);return
	var bg:=ColorRect.new();bg.color=Color(0.2,0.3,0.5);bg.size=Vector2(400,200);root.add_child(bg)
	var img:=Image.create(32,32,false,Image.FORMAT_RGBA8)
	for y:int in 32:
		for x:int in 32:img.set_pixel(x,y,Color(1,0.9,0.6,float(x)/31.0))
	var tex:=ImageTexture.create_from_image(img)
	var color:=Color8(204,102,255,140)
	var other:=Color8(25,230,51,230)
	var previous:bool=BLEND.screen_copy_available
	for android:bool in [false,true]:
		BLEND.screen_copy_available=not android
		BLEND._cache.clear()
		for pair:String in ["770:1","770:771","1:771"]:
			var nodes:Array=[]
			var tints:Array=[["bind",color],["modulate",color],["modulate",other]]
			for i:int in tints.size():
				var copy:=COPY.new(false);root.add_child(copy)
				var quad:=Sprite2D.new();quad.texture=tex;quad.centered=false;quad.position=Vector2(20+i*100,40)
				quad.material=BLEND.material(tex,pair,true);root.add_child(quad);copy.track(quad);copy._sync_copy()
				if tints[i][0]=="bind":MATERIAL.bind_display(quad,tints[i][1])
				else:quad.self_modulate=tints[i][1]
				nodes.append_array([copy,quad])
			for f:int in 4:await process_frame
			await RenderingServer.frame_post_draw
			var shot:=root.get_texture().get_image()
			var same:=0;var differ:=0;var drawn:=0
			for y:int in 32:
				for x:int in 32:
					var a:=shot.get_pixel(20+x,40+y);var b:=shot.get_pixel(120+x,40+y);var c:=shot.get_pixel(220+x,40+y)
					same=maxi(same,maxi(absi(a.r8-b.r8),maxi(absi(a.g8-b.g8),absi(a.b8-b.b8))))
					differ=maxi(differ,maxi(absi(a.r8-c.r8),maxi(absi(a.g8-c.g8),absi(a.b8-c.b8))))
					if a!=shot.get_pixel(5,5):drawn+=1
			var mode:=("android" if android else "exact")+" "+pair
			check(drawn>500,mode+" draws the quad (%d px)"%drawn)
			check(same==0,mode+" self_modulate equals the display material (max diff %d)"%same)
			check(differ>40,mode+" a different colour differs (max diff %d)"%differ)
			for n:Node in nodes:n.queue_free()
			await process_frame
	BLEND.screen_copy_available=previous
	BLEND._cache.clear()
	print("PARTICLE_VERTEX_COLOR_GL_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
