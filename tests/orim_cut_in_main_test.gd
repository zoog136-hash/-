extends "res://tests/orim_run_hud_main_test.gd"
## The hero's cut-in 15 seconds into a 오림의 흔적 run (source_orim_cut_in) on
## actual Main with the original pack at 2000x897: its rows, scenes and pictures
## against the raw tables, once per run at 405 seconds left with the clock and
## touches going on, under the card choice, not again after a load, the entry
## notice instead of it without the picture or with a wrong one, and nothing left
## behind when the run or the game ends in the decoding or in the clip.
## Without the pack: a file that is not the original gives no picture.
## -- --capture-dir=<dir> saves screenshots (never commit them).
const CUT_IN=preload("res://scripts/ui/original_ui/source_orim_cut_in.gd")
const HERO_NAMES: Dictionary={2:"Kaspa",12:"Balthazar",22:"Melchior",32:"Sema",43:"Xeon",53:"Mave"}
const FORGED="user://cut_in_forged"

class Overlay extends Node:
	func _init() -> void:
		process_mode=Node.PROCESS_MODE_ALWAYS
		add_to_group("twilight_loading")

class TouchCount extends Node:
	var touches: int=0
	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:touches+=1

func run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	root.size=Vector2i(2000,897)
	forge()
	var job:=await decoded(FORGED,Rect2i(2,465,1200,158))
	ck(job.banner==null,"a file of the original's size with other bytes gives no picture")
	ck(CUT_IN.line_of([],2).is_empty(),"no row, no cut-in")
	if PRESENCE.definitions():
		w=load("res://Main.tscn").instantiate()
		root.add_child(w);current_scene=w
		w.save_timer=-100000
		await frames()
		if ck(QA.enter_game(w),"actual Main enters"):
			h=w.hud;play=w.dungeon_play
			await QA.wait_for_aden_source(self,w)
			controller=h.original_main_ui_controller
			w.level=85;w.gold=5000000;w.ain_service.blessing=200
			if ck(w.current523_aden_source_active() and w.source_dungeons.load_configured().get("ok",false),"original field and dungeon data"):
				pack_ran=true
				await session()
		# The game ends while the worker still decodes.
		play=null;h=null;controller=null
		w.queue_free();w=null
		for i: int in 3:await process_frame
		ORIM.release()
	DirAccess.remove_absolute(FORGED.path_join(CUT_IN.ATLAS))
	print("ORIM_CUT_IN_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},pack_ran,"the hero's cut-in on actual Main")))
	quit(0 if failures.is_empty() else 1)

func forge() -> void:
	DirAccess.make_dir_recursive_absolute(FORGED.path_join(CUT_IN.ATLAS).get_base_dir())
	var bytes:=PackedByteArray()
	bytes.resize(CUT_IN.ATLAS_BYTES)
	var file:=FileAccess.open(FORGED.path_join(CUT_IN.ATLAS),FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()

func decoded(folder: String, region: Rect2i) -> RefCounted:
	var job:=CUT_IN.Job.new()
	job.path=folder.path_join(CUT_IN.ATLAS)
	job.region=region
	job.task=WorkerThreadPool.add_task(CUT_IN._decode.bind(job))
	while not WorkerThreadPool.is_task_completed(job.task):await process_frame
	WorkerThreadPool.wait_for_task_completion(job.task)
	return job

func cut() -> RefCounted:return screen().cut_in

func stage_rows(stage: int) -> Array:return play.rules.stage("orim",stage).messages

func session() -> void:
	rows()
	h.message_label.text=""
	var said: String=CUT_IN.line_of(stage_rows(2),2)[1]
	var logged: int=h.log_history.count(said)
	# What is built on the main thread is built behind the loading screen.
	var covered: Array=[]
	var watch:=func() -> void:
		if covered.is_empty() and screen()!=null and cut().scene!=null:
			var overlay: Node=get_first_node_in_group(LOADING.GROUP)
			covered.append(overlay!=null and overlay.visible)
	play.changed.connect(watch)
	if not await enter_by_touch() or not ck(play.hero_run(),"the stage is entered by touch"):return
	ck(h.message_label.text!=said and h.log_history.count(said)==logged+1,"the log has the words, no notice: the cut-in will say them")
	play.changed.disconnect(watch)
	ck(covered==[true],"it is built while the loading screen covers the field")
	await settle_field()
	if not ck(cut().line==CUT_IN.line_of(stage_rows(2),2),"it is prepared on entering"):return
	await pictures()
	await at_its_second(said)
	await heroes()
	await reduced()
	await loads()
	await next_run()
	if not await boots():return
	await without_picture(said)
	await refused_entry()
	await ends()

## Every row, scene and picture against the raw tables and the atlas's own list.
func rows() -> void:
	var links: Array=[]
	var texts: Dictionary={}
	var longest: Array=["",0,0,0.0]
	var font: FontFile=controller._pack.font({"path":"Font/font_B.ttf","resourceType":0})
	for stage: int in play.orim_model().stages:
		for character: int in HERO_NAMES:
			var line: Array=CUT_IN.line_of(stage_rows(stage),character)
			if line.is_empty():continue
			links.append([stage,character])
			var effect: Dictionary=SOURCE.row("ScreenEffect",line[2])
			var view: Array=SOURCE.related("AssetView","AssetId",int(effect.EffectAssetId))
			var file: String=str(CUT_IN.SCENES[line[2]][0])
			if line[0]!=405 or line[1]!=ORIM.entry_line(stage_rows(stage),character) or str(effect.AnimationName)!=CUT_IN.CLIP or bool(effect.isLoop) or view.size()!=1 or str(view[0].FilePath)!=file.get_file() or file.get_file()!="CutScene_OrimHero_%s.csb" % HERO_NAMES[character]:texts[[stage,character]]=[line,effect,view]
			var wide: float=font.get_string_size(line[1],HORIZONTAL_ALIGNMENT_LEFT,-1,38).x
			if wide>longest[3]:longest=[line[1],stage,character,wide]
	ck(links.size()==120 and texts.is_empty(),"20 stages x 6 heroes: one row each, at 405, its scene and words as in the tables: %d %s" % [links.size(),str(texts).left(400)])
	var raw: int=0
	for link: Dictionary in SOURCE.rows("OrimsTrailStageMessage"):
		if int(SOURCE.row("OrimsTrailMessageType",int(SOURCE.row("OrimsTrailMessage",int(link.MessageID)).MessageTypeID)).GroupID)==CUT_IN.GROUP:raw+=1
	ck(raw==120,"the table has no other row of the group: %d" % raw)
	evidence["longest"]=longest

## The six banners: cut from the installed atlas at its own frames, and the
## conversion of the original (channel*(alpha+1))>>8.
func pictures() -> void:
	var path: String=cut()._atlas_path()
	if not ck(path!="","the installed pack has the atlas"):return
	var list: String=FileAccess.get_file_as_string(path.get_basename()+".plist")
	var page:=Image.load_from_file(path)
	for effect: int in CUT_IN.SCENES:
		var region: Rect2i=CUT_IN.SCENES[effect][3]
		var name: String=str(CUT_IN.SCENES[effect][0]).get_file().replace("CutScene_OrimHero_","CutScene_Orim").replace(".csb",".png")
		var at: int=list.find("<key>"+name+"</key>")
		var entry: String=list.substr(at,900)
		var job: RefCounted=await decoded(path.trim_suffix(CUT_IN.ATLAS),region)
		if not ck(at>0 and entry.find("{{%d,%d},{%d,%d}}" % [region.position.x,region.position.y,region.size.x,region.size.y])>0 and job.banner!=null and job.banner.get_size()==region.size,"%s stands at %s in the atlas" % [name,region]):continue
		var wrong: int=0
		for y: int in range(0,158,7):
			for x: int in range(0,1200,13):
				var from: Color=page.get_pixel(region.position.x+x,region.position.y+y)
				var to: Color=job.banner.get_pixel(x,y)
				var share: int=from.a8+1
				if to.a8!=from.a8 or to.r8!=(from.r8*share)>>8 or to.g8!=(from.g8*share)>>8 or to.b8!=(from.b8*share)>>8:wrong+=1
		ck(wrong==0,"%s keeps the original's pixels: %d differ" % [name,wrong])

func prepared() -> bool:
	var until: int=Time.get_ticks_msec()+60000
	while Time.get_ticks_msec()<until and cut()._job!=null:await process_frame
	return cut()._ready

## Another try at the same run's screen, `second` seconds in.
func remount(second: float) -> void:
	quiet(second)
	screen()._run=""
	play.changed.emit()

func banner_texture() -> Texture2D:
	var sprite: Sprite2D=cut().scene.source_nodes[CUT_IN.SCENES[cut().line[2]][2]].get_meta("source_sprite")
	return sprite.texture

func until_shown() -> bool:
	var until: int=Time.get_ticks_msec()+60000
	while Time.get_ticks_msec()<until and not cut().is_playing():
		await process_frame
		still_field()
		if not (hero().offer as Array).is_empty():hero().offer=[];hero().pending=0
	return cut().is_playing()

func gone(kept: Array) -> bool:
	for i: int in 600:
		if kept.all(func(item: WeakRef) -> bool:return item.get_ref()==null):return true
		await process_frame
	return false

func kept() -> Array:
	return [weakref(cut().scene),weakref(banner_texture())] if cut().scene!=null else []

func at_its_second(said: String) -> void:
	still_field()
	if play.orim_played>13.0:remount(12.0)
	else:quiet(12.0)
	if not ck(await prepared(),"the picture is ready before its second"):return
	evidence["worker_ms"]=snappedf(cut().worker_usec/1000.0,0.1)
	var scene: Node2D=cut().scene
	ck(not scene.visible,"nothing is seen before")
	var texture: Texture2D=banner_texture()
	evidence["picture_bytes"]=texture.get_width()*texture.get_height()*4
	ck(texture.get_size()==Vector2(1200,158),"one banner is held, not its atlas: "+str(texture.get_size()))
	texture=null
	var counter:=TouchCount.new()
	root.add_child(counter)
	var middle: Vector2=controller._coordinates.get_global_transform_with_canvas()*Vector2(600,-515)
	await touch_at(middle)
	var before: int=counter.touches
	quiet(13.5)
	var early: bool=false
	var until: int=Time.get_ticks_msec()+60000
	while Time.get_ticks_msec()<until and not scene.visible:
		early=early or play.orim_played>=16.5
		await process_frame
	var held: Array=kept()
	var started: int=Time.get_ticks_msec()
	var second: float=play.orim_played
	ck(cut().is_playing() and second>=15.0 and not early,"it comes with 405 seconds left: %.2f" % second)
	ck(scene.playback_status().clip==CUT_IN.CLIP and words(node_in(scene,_names(scene),"Text_Desc"))==said,"with the original clip and words: "+said)
	ck(scene.source_member=="UI/CsbFile/CutScene_OrimHero_Kaspa.csb" and absf(design(scene).x-600.0)<0.01 and absf(design(scene).y-337.5)<0.01,"in the middle of the screen: "+str(design(scene)))
	ck(scene.z_index>screen()._talk.bands[TALK.LEFT].scene.z_index and TALK.depth(scene)>TALK.depth(w.field_minimap) and scene.z_index<140,"over the talk bands and the minimap, under the windows")
	ck(scene.find_children("*","Control",true,false).all(func(part: Control) -> bool:return part.mouse_filter==Control.MOUSE_FILTER_IGNORE),"no part of it takes a touch")
	await touch_at(middle)
	ck(before>0 and counter.touches==before*2,"a touch goes through to the field: %d, %d" % [before,counter.touches])
	counter.free()
	# A level-up in the meantime: the choice lies over it.
	hero().offer=[group_of("대시"),group_of("라이트닝"),group_of("최대 HP")];hero().pending=1
	play.changed.emit()
	ck(window().is_open() and window()._scene.z_index>scene.z_index,"the card choice opens over it")
	hero().offer=[];hero().pending=0
	play.changed.emit()
	scene=null
	while Time.get_ticks_msec()-started<60000 and cut().scene!=null:await process_frame
	ck(cut().scene==null and cut()._pack!=null and play.orim_played>second+0.5,"it ends by itself, the run goes on meanwhile: %.2f to %.2f" % [second,play.orim_played])
	ck(await gone(held),"scene and picture are freed")
	ck(cut().said[1]==said and cut().line.is_empty(),"said once")
	quiet(18.0)
	for i: int in 10:
		play.changed.emit()
		await process_frame
	ck(cut().scene==null,"and not again")

## Each hero's own scene and picture, and the longest words of all.
func heroes() -> void:
	var character: int=int(hero().character)
	var stage: int=int(play.state.active.stage_id)
	var seen_scenes: Dictionary={}
	var cost: Dictionary={"mount_ms":[],"free_ms":[]}
	for id: int in HERO_NAMES.keys()+[int(evidence.longest[2])]:
		var long: bool=seen_scenes.size()==HERO_NAMES.size()
		hero().character=id
		play.state.active.stage_id=int(evidence.longest[1]) if long else stage
		# Its own cost, the rest of the screen already there.
		remount(5.0)
		if not ck(await prepared(),"%s is ready" % HERO_NAMES[id]):continue
		cut()._pack_effect=0
		var started: int=Time.get_ticks_usec()
		cut().mount(screen()._wide,controller._coordinates,screen()._part,stage_rows(int(play.state.active.stage_id)),id,415,false,w.field_minimap,h)
		cost.mount_ms.append(snappedf((Time.get_ticks_usec()-started)/1000.0,0.1))
		if not ck(await prepared(),"%s is ready again" % HERO_NAMES[id]):continue
		quiet(15.0)
		if not ck(cut().is_playing(),"%s is shown" % HERO_NAMES[id]):continue
		var scene: Node2D=cut().scene
		scene.stop()
		var label: String="%s_%s" % [HERO_NAMES[id],"long" if long else "stage"]
		for frame: float in [15.0,65.0,118.0] if id==2 else [65.0]:
			scene.seek_frame(frame)
			await frames()
			await capture("cut_%s_%03d" % [label,int(frame)])
		scene.seek_frame(65.0)
		ck(pictured(scene.source_nodes[CUT_IN.SCENES[cut().line[2]][2]]) and words(node_in(scene,_names(scene),"Text_Desc"))==CUT_IN.line_of(stage_rows(int(play.state.active.stage_id)),id)[1],"%s has his banner and words" % HERO_NAMES[id])
		seen_scenes[scene.source_member]=true
		if long:
			ck(words(node_in(scene,_names(scene),"Text_Desc"))==evidence.longest[0],"the longest words: "+str(evidence.longest[0]))
			for frame: float in [25.0,CUT_IN.STILL]:
				scene.seek_frame(frame)
				await frames()
				await capture("cut_%s_%03d" % [label,int(frame)])
			var right: float=design(node_in(scene,_names(scene),"Text_Desc")).x+evidence.longest[3]*0.5
			ck(right<=1200.0,"the still picture has all of the longest words on a 16:9 screen: %.0f" % right)
			# 설정 > 화면 > 전체 화면: the whole 2000x897.
			var aspect: int=root.content_scale_aspect
			root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
			for frame: float in [25.0,65.0]:
				scene.seek_frame(frame)
				await frames()
				await capture("cut_%s_wide_%03d" % [label,int(frame)])
			root.content_scale_aspect=aspect
			await frames()
		var held: Array=kept()
		started=Time.get_ticks_usec()
		cut().close()
		cost.free_ms.append(snappedf((Time.get_ticks_usec()-started)/1000.0,0.1))
		scene=null
		ck(await gone(held),"%s is freed" % HERO_NAMES[id])
	ck(seen_scenes.size()==6,"six heroes, six scenes")
	var page: RefCounted=await decoded(cut()._atlas_path().trim_suffix(CUT_IN.ATLAS),Rect2i(2,465,1200,158))
	var upload: int=Time.get_ticks_usec()
	var texture:=ImageTexture.create_from_image(page.banner)
	cost["upload_ms"]=snappedf((Time.get_ticks_usec()-upload)/1000.0,0.01)
	texture=null
	evidence["main_thread"]=cost
	hero().character=character
	play.state.active.stage_id=stage

func reduced() -> void:
	var setting: bool=bool(w.presentation_settings.get("reduced_motion",false))
	w.presentation_settings["reduced_motion"]=true
	remount(5.0)
	if ck(await prepared(),"ready with reduced motion"):
		quiet(15.0)
		var started: int=Time.get_ticks_msec()
		var status: Dictionary=cut().scene.playback_status()
		ck(cut().is_playing() and not status.playing and is_equal_approx(status.frame,CUT_IN.STILL),"it stands still at frame 107, before the flash: "+str(status))
		while Time.get_ticks_msec()-started<60000 and cut().scene!=null:await process_frame
		ck(cut().scene==null and Time.get_ticks_msec()-started>=1000,"for the clip's time, then it goes: %d ms" % (Time.get_ticks_msec()-started))
	w.presentation_settings["reduced_motion"]=setting

## A run that is loaded: before its second it comes, from then on it does not.
func loads() -> void:
	for entry: Array in [[10,true],[15,false],[16,false]]:
		quiet(float(entry[0]))
		var saved: Dictionary=JSON.parse_string(JSON.stringify(play.snapshot()))
		saved.active.played=entry[0]
		ck(play.restore(saved),"a save %d seconds in loads" % entry[0])
		h.message_label.text=""
		for i: int in 3:await process_frame
		screen()._run=""
		play.changed.emit()
		ck((cut().scene!=null)==entry[1] and h.message_label.text=="","loaded %d seconds in: %s" % [entry[0],"it is still to come" if entry[1] else "it is not played again"])
	# A save from before the played seconds were kept.
	quiet(200.0)
	var older: Dictionary=JSON.parse_string(JSON.stringify(play.snapshot()))
	older.active.erase("played")
	older.active.started=int(Time.get_unix_time_from_system())-9000
	older.active.last=older.active.started
	ck(play.restore(older),"an older save loads")
	await frames()
	ck(screen().is_open() and play.hero_run(),"and its run goes on")
	ck(not JSON.stringify(play.snapshot()).contains("cut"),"nothing of the cut-in is saved")

func enter_again() -> bool:
	if play.hero_run():
		ck(play.stop().get("ok",false),"left")
		await settled("")
	play.state.attempts.clear()
	h.message_label.text=""
	return await fresh()

## The next run after one that went on past the second: the clock of the run
## before has no say in it.
func next_run() -> void:
	quiet(200.0)
	if not await enter_again():return
	ck(cut().line==CUT_IN.line_of(stage_rows(2),int(hero().character)) and h.message_label.text!=cut().line[1],"the next run has its own cut-in: "+str(cut().line))
	ck(screen()._talk.lines.size()==TALK.lines_of(stage_rows(2),int(hero().character)).size(),"and all of its lines: %d" % screen()._talk.lines.size())

## The phone's start: the save is loaded under the paused loading overlay, where
## the run's screen is built before its clock has run.
func boots() -> bool:
	for entry: Array in [[10,true],[200,false]]:
		quiet(float(entry[0]))
		play.state.active.played=entry[0]
		if not ck(w._save_game(true)==OK,"saved %d seconds in" % entry[0]):return false
		w._finish_background_save(true)
		play=null;h=null;controller=null
		w.queue_free()
		for i: int in 6:await process_frame
		var overlay:=Overlay.new()
		root.add_child(overlay)
		await process_frame
		paused=true
		w=load("res://Main.tscn").instantiate()
		root.add_child(w);current_scene=w
		var until: int=Time.get_ticks_msec()+300000
		while Time.get_ticks_msec()<until and not w._boot_loading_finished:await process_frame
		h=w.hud;play=w.dungeon_play;controller=h.original_main_ui_controller
		if not ck(w._boot_overlay_active and play.hero_run() and play.orim_clock_id=="","Main starts under the loading overlay with the run %d seconds in, its clock not yet set" % entry[0]):return false
		var armed: bool=screen()!=null and screen().is_open() and cut().scene!=null
		overlay.queue_free()
		paused=false
		w.save_timer=-100000
		await QA.wait_for_aden_source(self,w)
		var shown: bool=false
		until=Time.get_ticks_msec()+60000
		while Time.get_ticks_msec()<until and play.orim_played<float(entry[0])+1.5:
			await process_frame
			still_field()
			if not (hero().offer as Array).is_empty():hero().offer=[];hero().pending=0
			shown=shown or cut().is_playing()
		if not ck(play.orim_played>=float(entry[0])+1.5 and screen().is_open(),"the run goes on: %.1f" % play.orim_played):return false
		var heard: Array=screen()._talk.said.map(func(line: Array) -> int:return int(line[0]))
		ck(heard.all(func(left: int) -> bool:return left<=420-int(entry[0])),"no line of the seconds before it is said again: "+str(heard))
		if not entry[1]:
			ck(not armed and not shown and cut().scene==null and cut().said.is_empty(),"started %d seconds in: it is not played again" % entry[0])
			continue
		ck(armed and not shown,"started %d seconds in: it is still to come" % entry[0])
		if ck(await prepared(),"its picture is ready"):
			quiet(15.0)
			ck(cut().is_playing(),"and it comes at its second")
			cut().close()
	return ck(w.source_dungeons.load_configured().get("ok",false),"the dungeon data again")

func without_picture(said: String) -> void:
	# No file: the notice at once, as ever.
	cut().originals=FORGED.path_join("none")
	var logged: int=h.log_history.count(said)
	if not await enter_again():return
	ck(h.message_label.text==said and h.log_history.count(said)==logged+1 and cut().scene==null and screen().is_open(),"without the atlas: the notice and the log, the rest of the screen as ever")
	quiet(14.8)
	for i: int in 200:
		await process_frame
		if play.orim_played>16.0:break
	ck(cut().scene==null and not cut().is_playing(),"and nothing at its second")
	# Another file of the same size: the notice once the worker has read it.
	cut().originals=FORGED
	if not await enter_again():return
	var until: int=Time.get_ticks_msec()+60000
	while Time.get_ticks_msec()<until and cut()._job!=null:await process_frame
	ck(h.message_label.text==said and h.log_history.count(said)==logged+2 and cut().scene==null and screen().is_open(),"with a wrong picture: the notice and the log as well")
	cut().originals=""

func refused_entry() -> void:
	ck(play.stop().get("ok",false),"left")
	await settled("")
	play.state.attempts.clear()
	h.message_label.text=""
	w.portal_cooldown=0.0;w.ain_service.blessing=200
	w.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary)->Error:return ERR_CANT_CREATE
	var begun: Dictionary=await w.run_map_loading(play.begin_loading.bind("orim",2),"오림")
	w.equipment_collections.test_save_writer=Callable()
	ck(not begun.get("ok",false) and not play.hero_run() and cut().scene==null and cut()._job==null,"an entry whose save fails prepares nothing: "+str(begun.get("reason","")))
	await frames()

## The run ends in the decoding and in the clip.
func ends() -> void:
	for how: String in ["leaving","death","clear"]:
		for playing: bool in [false,true]:
			if not await enter_again():return
			remount(5.0)
			if not ck(cut()._job!=null,"it decodes"):return
			var held: Array=[weakref(cut()._job),weakref(cut().scene)]
			if playing:
				if not ck(await prepared(),"ready"):return
				quiet(15.0)
				ck(cut().is_playing(),"in the clip")
				held=held+kept()
			match how:
				"leaving":ck(play.stop().get("ok",false),"left by 도전 포기")
				"death":play.finish_orim(false,int(Time.get_unix_time_from_system()))
				"clear":play.finish_orim(true,int(Time.get_unix_time_from_system()))
			await settled({"leaving":"","death":"","clear":"cleared"}[how])
			ck(cut().scene==null and cut()._job==null and await gone(held),"%s in the %s frees scene, picture and work" % [how,"clip" if playing else "decoding"])
			if how!="leaving":await leave_result()
	if not await enter_again():return
	remount(5.0)
	ck(cut()._job!=null,"the game ends while it decodes")
