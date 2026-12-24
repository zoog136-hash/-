extends "res://tests/orim523_rules_main_test.gd"
## The original screen of a running 오림의 흔적 (source_orim_run_hud) on actual
## Main with the original pack at 2000x897: entered by touch, the level bar, the
## time, the portrait and HP, the nine skill slots, the token clip and the
## minimap marks are the authored ones and written only on a change; what does
## nothing in the run is not drawn and takes no touch; every way a run ends
## brings the HUD back as it was, with the quick slots and settings untouched.
## The seconds before the cards of a 새로고침 answer are really played with the
## boss at the hero's side: nothing moves and nothing hurts him.
## Without the pack: the plain panel's place and the pack-free rules.
## -- --capture-dir=<dir> saves screenshots (never commit them).
const RUN_HUD=preload("res://scripts/ui/original_ui/source_orim_run_hud.gd")
const TOP=preload("res://scripts/ui/original_ui/source_orim_top_bar.gd")
const MARKS=preload("res://scripts/ui/original_ui/source_orim_map_marks.gd")
const TALK=preload("res://scripts/ui/original_ui/source_orim_talk.gd")
const PICTURES=preload("res://scripts/ui/original_ui/source_orim_pictures.gd")
const SKILL_SLOTS=preload("res://scripts/ui/original_ui/source_orim_skill_slots.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_orim_skill_window.gd")
const VITALS=preload("res://scripts/ui/original_ui/source_main_vitals_bindings.gd")
const ATTACK="Orim_SkillSlot_A_Attack/Panel/Nd_Skill_%02d/Panel_Slot/Orim_SkillSlot/Panel_OrimSlot/"
const PAD_GROUPS: Dictionary={"attack":31376,"auto":28976,"target":24496,"self":22476}
var evidence: Dictionary={}
var capture_dir: String=""
var used_slots: int=0

func run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	root.size=Vector2i(2000,897)
	rules()
	w=load("res://Main.tscn").instantiate()
	root.add_child(w);current_scene=w
	w.save_timer=-100000
	# Natural MP recovery stands still: a run must leave his MP exactly as it was.
	w.natural_mp_elapsed=-1.0e9
	await frames()
	if ck(QA.enter_game(w),"actual Main enters"):
		h=w.hud;play=w.dungeon_play
		if PRESENCE.definitions():
			await QA.wait_for_aden_source(self,w)
			controller=h.original_main_ui_controller
			w.level=85;w.gold=5000000;w.inventory["다이아"]=100000;w.ain_service.blessing=200
			if ck(w.current523_aden_source_active() and w.source_dungeons.load_configured().get("ok",false),"original field and dungeon data"):
				pack_ran=true
				await session()
		else:plain_panel()
	play=null;h=null;controller=null
	w.queue_free();w=null
	for i: int in 8:await process_frame
	ORIM.release()
	print("ORIM_RUN_HUD_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},pack_ran,"the original 오림의 흔적 screen on actual Main")))
	quit(0 if failures.is_empty() else 1)

## --- Pack-free --------------------------------------------------------------------

func rules() -> void:
	ck(RUN_HUD.clock_text(420)=="00:07:00" and RUN_HUD.clock_text(61)=="00:01:01" and RUN_HUD.clock_text(-3)=="00:00:00","the time as the authored label writes it")
	ck(RUN_HUD.thousands(7)=="7" and RUN_HUD.thousands(1234)=="1,234" and RUN_HUD.thousands(1234567)=="1,234,567","the token count as the authored label writes it")
	var record: Dictionary=TOP.record()
	var names: Array=(record.nodeTree.children as Array).map(func(node: Dictionary) -> String:return str(node.options.get("nodeOptions",node.options.get("widgetOptions",{})).name))
	ck(names==["Nd_ItemInfo","Nd_Gauge_Orim","Nd_Gauge_Orim_Hard","Label_Title","Label_Level"] and TOP.record()!=null and not is_same(TOP.record(),record),"the top bar's record, a new one each time")

## The panel that stays without the original pack is inside the screen.
func plain_panel() -> void:
	var panel: Control=h.get_node("Orim523Hud")
	panel.show()
	panel.reset_size()
	var place: Rect2=panel.get_global_rect()
	ck(root.get_visible_rect().encloses(place) and absf(place.get_center().x-root.get_visible_rect().get_center().x)<2.0,"the plain panel stands in the middle: "+str(place))
	panel.hide()

## --- Helpers ----------------------------------------------------------------------

func screen() -> RefCounted:return controller._orim_run_hud

func window() -> RefCounted:return controller._orim_skill_window

func node_in(scene: Node2D, out: Dictionary, suffix: String) -> Node2D:
	var found: Dictionary=TREE.locate(scene,out,suffix) if is_instance_valid(scene) else {}
	return found.player.source_nodes[found.offset] if found.get("ok",false) else null

func words(node: Node2D) -> String:
	if node==null:return "(none)"
	if node.has_meta("source_text"):return str(node.get_meta("source_text").original_options.text)
	return str(node.get_meta("source_bitmap_text")._options.text) if node.has_meta("source_bitmap_text") else "(none)"

## Middle of the chat button on the screen, drawn or not.
func chat_place() -> Vector2:
	var button: Control=controller._quickslot_view._chat_button
	return button.get_global_transform_with_canvas()*(button.size*0.5)

func seen(node: Node) -> bool:return is_instance_valid(node) and node.is_visible_in_tree()

func pictured(node: Node2D) -> bool:
	return seen(node) and node.has_meta("source_sprite") and node.get_meta("source_sprite").texture!=null

## In units of the original 1200x675 screen, y down from the top.
func design(node: Node2D) -> Vector2:
	var at: Vector2=controller._coordinates.get_global_transform_with_canvas().affine_inverse()*node.get_global_transform_with_canvas().origin
	return Vector2(at.x,at.y+675.0)

func gauge(node: Node2D) -> float:
	var bar: Node2D=node.get_meta("source_loading_bar")
	return 100.0*bar._sprite.region_rect.size.x/bar._texture.get_width() if bar._sprite.visible else 0.0

func capture(label: String) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(capture_dir)
	root.get_texture().get_image().save_png(capture_dir.path_join(label+".png"))

func group_of(name: String) -> int:
	for gid: int in play.orim_model().groups:
		if str(play.orim_model().groups[gid].name)==name:return gid
	return -1

func still_field() -> void:
	for actor: Variant in play.actors.values():
		if is_instance_valid(actor):actor.set_physics_process(false)

## An empty field at `seconds` with no wave to come and no choice open: what
## the hero's magic kills would open one in the middle of a check.
func quiet(seconds: float) -> void:
	clear_field()
	jump(seconds)
	hero().offer=[];hero().pending=0
	play.changed.emit()

func touch_at(point: Vector2) -> void:
	press_screen(point,true)
	await process_frame
	press_screen(point,false)
	await frames()

## The whole HUD as the player sees and has it: which of its parts are drawn,
## the texts of the gauges, the quick slots and the settings.
func hud_state() -> Dictionary:
	var drawn: Dictionary={}
	var legacy: Array=[h.v20_layer]
	while not legacy.is_empty():
		var node: Node=legacy.pop_back()
		legacy.append_array(node.get_children())
		if node is CanvasItem and not h.v20_layer.get_node("FieldMinimap" if h.v20_layer.has_node("FieldMinimap") else ".").is_ancestor_of(node):drawn[str(h.get_path_to(node))]=[node.visible,node.self_modulate]
	var parts: Dictionary={}
	for part: String in ["_combat_scene","_wallet_scene","_blessing_scene","_char_scene","_exp_scene","_menu_scene","_map_name_scene","_primary_stats_scene"]:
		var scene: Variant=controller.get(part)
		if not is_instance_valid(scene):continue
		var shown: Dictionary={}
		for offset: int in scene.source_nodes:shown[offset]=scene.source_nodes[offset].visible
		parts[part]=[scene.visible,shown]
	return {"drawn":drawn,"parts":parts,"hp":words(controller._char_scene.source_nodes[37172]),"mp":words(controller._char_scene.source_nodes[35528]),
		"slots":seen(controller._quickslot_view._scene),"chat":seen(controller._quickslot_view._chat_button),"entries":JSON.stringify(w.quickslots),"pages":str(w._quickslot_pages()),"log":h.log_label.visible,
		"settings":JSON.stringify(w.presentation_settings)}

## What differs between two states ("" for nothing).
func differences(before: Dictionary, after: Dictionary) -> String:
	var found: Array[String]=[]
	for key: String in before:
		if key in ["drawn","parts"]:continue
		if before[key]!=after[key]:found.append("%s: %s -> %s" % [key,before[key],after[key]])
	for path: String in before.drawn:
		if after.drawn.has(path) and after.drawn[path]!=before.drawn[path]:found.append(path+": "+str(before.drawn[path])+" -> "+str(after.drawn[path]))
	for part: String in before.parts:
		var then: Array=before.parts[part]
		var now: Array=after.parts.get(part,[false,{}])
		if now[0]!=then[0]:found.append("%s: %s -> %s" % [part,then[0],now[0]])
		for offset: int in then[1]:
			# The dot of a new item in the bag and the line of the zone he
			# stands in are news, not the run's.
			if now[1].get(offset)!=then[1][offset] and not (part=="_menu_scene" and offset==31076) and not (part=="_map_name_scene" and offset==13992):found.append("%s %d: %s -> %s" % [part,offset,then[1][offset],now[1].get(offset)])
	return ", ".join(found.slice(0,8))

## --- The run ----------------------------------------------------------------------

func session() -> void:
	h.quickslot_pressed.connect(func(_index: int) -> void:used_slots+=1)
	await frames()
	controller.refresh_combat()
	var before: Dictionary=hud_state()
	if not ck(screen()==null and before.slots and before.chat and before.parts.has("_combat_scene"),"the ordinary HUD first"):return
	await capture("00_before")
	if not await enter_by_touch() or not ck(play.hero_run(),"the stage is entered by touch"):return
	await settle_field()
	await original_screen()
	await hidden_parts()
	await skills_and_level()
	await tokens()
	await talk()
	await map_marks()
	await reroll_wait()
	await portraits()
	await popup()
	ck(play.stop().get("ok",false),"left by 도전 포기")
	await back_home(before,"leaving")
	await touch_at(chat_place())
	ck(h.active_section=="log","the chat button opens the log again: "+h.active_section)
	h._close_workspace()
	await frames()
	ck(h.active_section=="","and it closes")
	await ways_out(before)

func settle_field() -> void:
	for i: int in 200:
		await process_frame
		if not LOADING.busy(w) and screen()!=null and screen().is_open():break
	# The cover fades out.
	for i: int in 40:await process_frame

func original_screen() -> void:
	var hud: RefCounted=screen()
	if not ck(hud!=null and hud.is_open() and controller.orim_run_is_shown(),"the original screen is on: "+(hud.problem if hud!=null else "none")):return
	ck(not h.get_node("Orim523Hud").visible,"the plain panel is gone")
	ck(design(hud._top).distance_to(Vector2(600,5))<0.01 and design(hud._group).distance_to(Vector2(600,640))<0.01,"bar and slots stand where MainScene puts them: %s %s" % [design(hud._top),design(hud._group)])
	ck(words(node_in(hud._top,hud._top_out,"Label_Level"))=="1" and seen(node_in(hud._top,hud._top_out,"Nd_Gauge_Orim/LoadingBar_Orim")) and node_in(hud._top,hud._top_out,"Nd_Gauge_Orim_Hard")==null,"Lv 1 and the normal gauge")
	ck(not seen(node_in(hud._top,hud._top_out,"Nd_ItemInfo")),"no token count before a token")
	var clock: String=words(node_in(hud._time,hud._time_out,"BitmapFontLabel_1"))
	ck(clock in ["00:07:00","00:06:59","00:06:58","00:06:57"] and words(node_in(hud._time,hud._time_out,"Mission_BG/Title"))=="남은시간" and seen(node_in(hud._time,hud._time_out,"Nd_Normal/Sp_Mode_Normal")) and words(node_in(hud._time,hud._time_out,"Mission_BG/Line0")).is_empty(),"남은시간, NORMAL and the time left: "+clock)
	var at: float=design(node_in(hud._time,hud._time_out,"BitmapFontLabel_1")).y
	ck(at>200.0 and at<400.0 and design(hud._time).x<1.0,"the time stands in the left column: %.0f" % at)
	ck(hud.has_portrait() and pictured(node_in(hud._face,_names(hud._face),"Nd_Normal/Sp_Orim")) and not controller._char_scene.source_nodes[VITALS.CLASS_PROJECT].visible,"the hero's portrait stands for the class badge")
	ck(words(controller._char_scene.source_nodes[37172])=="350 / 350" and words(controller._char_scene.source_nodes[35528])=="20 / 20","the gauges show the hero: "+words(controller._char_scene.source_nodes[37172]))
	evidence["nodes"]=[hud._top,hud._group,hud._time,hud._face].map(func(part: Node) -> int:return part.find_children("*","",true,false).size() if is_instance_valid(part) else 0)
	still_field()
	# The clock goes down with the run, written once a second.
	quiet(59.0)
	var top: Node2D=hud._top;var group: Node2D=hud._group
	for i: int in 200:
		await process_frame
		if words(node_in(hud._time,hud._time_out,"BitmapFontLabel_1")).begins_with("00:06:0") or words(node_in(hud._time,hud._time_out,"BitmapFontLabel_1")).begins_with("00:05:5"):break
	var left: int=420-int(play.orim_played)
	ck(absi(_seconds(words(node_in(hud._time,hud._time_out,"BitmapFontLabel_1")))-left)<=1,"it follows the played clock: %s, %d" % [words(node_in(hud._time,hud._time_out,"BitmapFontLabel_1")),left])
	var spent: int=0
	for i: int in 100:
		var started: int=Time.get_ticks_usec()
		play.changed.emit()
		spent+=Time.get_ticks_usec()-started
	evidence["unchanged_update_ms"]=snappedf(spent/100000.0,0.001)
	var info: Dictionary=play.orim_status()
	spent=0
	for i: int in 100:
		var started: int=Time.get_ticks_usec()
		controller.show_orim_run(w,info)
		spent+=Time.get_ticks_usec()-started
	evidence["unchanged_screen_ms"]=snappedf(spent/100000.0,0.001)
	ck(hud._top==top and hud._group==group and spent/100000.0<2.0,"nothing is built again without a change")
	await capture("01_run")

func _seconds(text: String) -> int:
	return int(text.get_slice(":",0))*3600+int(text.get_slice(":",1))*60+int(text.get_slice(":",2))

## The name paths of a mounted scene whose `out` was not kept.
func _names(scene: Node2D) -> Dictionary:
	var out: Dictionary={}
	for offset: int in scene.source_nodes:
		var node: Node=scene.source_nodes[offset]
		var path: String=""
		while node!=null and node!=scene:
			if node.has_meta("original_ui_source"):path="/"+str(node.name)+path
			node=node.get_parent()
		out[path]={"chain":[],"offset":offset}
	return out

func hidden_parts() -> void:
	quiet(30.0)
	var pad: Dictionary=controller._combat_scene.source_nodes
	ck(PAD_GROUPS.values().all(func(offset: int) -> bool:return not pad[offset].visible) and pad[30152].visible,"attack, AUTO, target and SELF are gone, picking up stays")
	ck(not seen(controller._quickslot_view._scene) and not seen(h.v20_layer.get_node("Quickslots")) and not seen(controller._wallet_scene) and not seen(controller._blessing_scene),"quick slots with their page numbers, the purse and the leaf are gone")
	ck(not seen(controller._map_name_scene.source_nodes[11600]) and seen(controller._map_name_scene),"카드 교체 is gone from under the minimap timers, the place name stays")
	ck(not seen(h.v20_potion_button) and h.log_label.self_modulate.a==0.0 and h.log_label.visible,"the potion and the log's text are not drawn; the log's setting is")
	var spots: Array[Vector2]=[]
	for offset: int in [31780,29032,24560,22536]:
		var control: Control=area(pad[offset])
		spots.append(control.get_global_transform_with_canvas()*(control.size*0.5))
	for index: int in 10:
		var control: Control=controller.quickslot_control(index)
		spots.append(control.get_global_transform_with_canvas()*(control.size*0.5))
	ck(not seen(controller._quickslot_view._chat_button),"the chat button is gone with the quick slots")
	spots.append(chat_place())
	var entries: String=JSON.stringify(w.quickslots)
	var self_mode: bool=w.self_mode_enabled
	used_slots=0
	for spot: Vector2 in spots:await touch_at(spot)
	# The slots' own magnifier lies where one of the quick slots was.
	controller.close_probability_popup()
	await frames()
	ck(used_slots==0 and JSON.stringify(w.quickslots)==entries and not w.player.auto_enabled and w.self_mode_enabled==self_mode and h.active_section=="","touching their places does nothing")
	# The stick and the menu stay.
	still_field()
	var stick: Control=h.joystick
	var at: Vector2=stick.get_global_transform_with_canvas()*(stick.size*0.5)
	var start: Vector2=w.player.global_position
	press_screen(at,true,3)
	var drag:=InputEventScreenDrag.new()
	drag.index=3;drag.position=at+Vector2(70,0);drag.relative=Vector2(70,0)
	root.push_input(drag,true)
	for i: int in 40:await process_frame
	press_screen(at+Vector2(70,0),false,3)
	ck(w.player.global_position.distance_to(start)>20.0,"the stick moves the hero")
	await tap(area(controller._menu_scene.source_nodes[31392]),"the bag button")
	for i: int in 120:
		await process_frame
		if controller.inventory_is_open():break
	ck(controller.inventory_is_open(),"the bag opens")
	h.toggle_inventory()
	await frames()
	ck(not controller.inventory_is_open() and h.active_section=="","and closes")
	ck(not seen(controller._quickslot_view._scene),"its refreshes do not bring the quick slots back")
	controller.refresh_quickslots();controller._quickslot_view.close();controller.refresh_quickslots()
	ck(not seen(controller._quickslot_view._scene) and controller._quickslot_view.is_open(),"nor does building them again")

func skills_and_level() -> void:
	var hud: RefCounted=screen()
	quiet(30.0)
	var orim: Dictionary=play.state.active.orim
	var synergy: Dictionary=play.orim_model().synergies[0]
	var fire: int=group_of("파이어 볼")
	orim.spells={str(fire):5,str(group_of("라이트닝")):2,str(group_of("최대 HP")):0,str(int(synergy.result)):1}
	orim.level=12
	var curve: Array=RUN.curve(play.orim_model(),false)
	orim.exp=int(curve[11])+int(0.25*(int(curve[12])-int(curve[11])))
	orim.hero_hp=123
	var old: Node2D=hud._group
	var started: int=Time.get_ticks_usec()
	play.changed.emit()
	evidence["slots_new_skills_ms"]=snappedf((Time.get_ticks_usec()-started)/1000.0,0.1)
	await frames()
	ck(hud._group==old and pictured(node_in(hud._group,hud._group_out,(ATTACK % 1)+SKILL_SLOTS.PICTURE)) and seen(node_in(hud._group,hud._group_out,(ATTACK % 1)+"Nd_Skill_Max")) and words(node_in(hud._group,hud._group_out,(ATTACK % 1)+"Nd_Skill_Max/Label_Level"))=="Lv.Max","the maxed skill has its picture, gold frame and Lv.Max")
	ck(words(node_in(hud._group,hud._group_out,(ATTACK % 2)+"Nd_Skill_Attack/Label_Level"))=="Lv.2" and pictured(node_in(hud._group,hud._group_out,"Orim_SkillSlot_B_Utility/Panel_Orim_SkillSet_B/Nd_Skill_01/Panel_Slot/Orim_SkillSlot/Panel_OrimSlot/"+SKILL_SLOTS.PICTURE)) and seen(node_in(hud._group,hud._group_out,"Panel_Orim_SkillSet_C/Nd_Skill")),"공격, 유틸리티 and 시너지 in their own slots")
	ck(not seen(node_in(hud._group,hud._group_out,"Panel_Orim_SkillSet_C/Nd_Skill_Off")) and not pictured(node_in(hud._group,hud._group_out,(ATTACK % 3)+SKILL_SLOTS.PICTURE)) and not seen(node_in(hud._group,hud._group_out,(ATTACK % 1)+"Nd_Skill_Attack")),"no lock over the 시너지, no picture in a free slot, one frame only")
	# Why the chat button cannot stay: its place is on the second attack slot.
	var second: Node2D=node_in(hud._group,hud._group_out,(ATTACK % 2)+SKILL_SLOTS.PICTURE)
	var slot_picture: Texture2D=second.get_meta("source_sprite").texture
	var offset: Vector2=(second.get_global_transform_with_canvas().affine_inverse()*chat_place()).abs()
	evidence["chat_from_second_slot"]=[str(offset),str(slot_picture.get_size())]
	ck(offset.x<slot_picture.get_width()*0.5 and offset.y<slot_picture.get_height()*0.5,"the chat button's place is on the second attack skill: "+str(evidence.chat_from_second_slot))
	# One more level writes a text, nothing is built.
	var kept: Node2D=hud._group
	orim.spells[str(group_of("라이트닝"))]=3
	started=Time.get_ticks_usec()
	play.changed.emit()
	evidence["slots_level_ms"]=snappedf((Time.get_ticks_usec()-started)/1000.0,0.1)
	ck(hud._group==kept and words(node_in(hud._group,hud._group_out,(ATTACK % 2)+"Nd_Skill_Attack/Label_Level"))=="Lv.3","the next level is written into the same slots")
	ck(words(node_in(hud._top,hud._top_out,"Label_Level"))=="12" and absf(gauge(node_in(hud._top,hud._top_out,"LoadingBar_Orim"))-25.0)<1.0,"Lv 12 at a quarter of its experience: %.1f" % gauge(node_in(hud._top,hud._top_out,"LoadingBar_Orim")))
	ck(words(controller._char_scene.source_nodes[37172]).begins_with("123 / "),"the hero's HP follows: "+words(controller._char_scene.source_nodes[37172]))
	w._update_hud()
	ck(words(controller._char_scene.source_nodes[37172]).begins_with("123 / "),"the character's own HP does not write over it")
	await capture("02_skills")
	# 하드 모드 has its own gauge and title.
	var stage: int=int(play.state.active.stage_id)
	play.state.active.stage_id=111
	hud._run=""
	play.changed.emit()
	ck(seen(node_in(hud._top,hud._top_out,"Nd_Gauge_Orim_Hard/LoadingBar_Orim")) and node_in(hud._top,hud._top_out,"Nd_Gauge_Orim")==null and seen(node_in(hud._time,hud._time_out,"Nd_Hard/Sp_Mode_Hard")),"하드 모드 shows the red gauge and HARD")
	await frames()
	await capture("03_hard")
	play.state.active.stage_id=stage
	hud._run=""
	play.changed.emit()

func tokens() -> void:
	var hud: RefCounted=screen()
	var held: int=int(w.inventory.get(RUN_HUD.TOKEN,0))
	w.inventory[RUN_HUD.TOKEN]=held+1234
	play.changed.emit()
	var status: Dictionary=hud._top.playback_status()
	ck(seen(node_in(hud._top,hud._top_out,"Nd_ItemInfo")) and words(node_in(hud._top,hud._top_out,"Label_TokenOfOrim"))==RUN_HUD.thousands(held+1234) and status.clip==TOP.TOKEN_CLIP and status.playing and not status.loop,"a token shows the count with its clip")
	hud._top.seek_frame(145.0)
	ck(node_in(hud._top,hud._top_out,"Label_TokenOfOrim").scale.x>1.2,"the clip swells the number")
	await capture("04_token")
	for i: int in 120:
		await process_frame
		if not hud._top.playback_status().playing:break
	ck(not hud._top.playback_status().playing and is_equal_approx(node_in(hud._top,hud._top_out,"Label_TokenOfOrim").scale.x,1.0),"once; then the bar rests")
	if held>0:w.inventory[RUN_HUD.TOKEN]=held
	else:w.inventory.erase(RUN_HUD.TOKEN)
	play.changed.emit()

## What hero and boss say: OrimsTrailStageMessage of stage 2 and 카스파.
func talk() -> void:
	var rows: Array=play.rules.stage("orim",2).messages
	var lines: Array=TALK.lines_of(rows,2)
	ck(lines.map(func(line: Array) -> int:return int(line[0]))==[395,210,207,110,107,104] and lines[1][1]==TALK.LEFT and lines[2][1]==TALK.RIGHT and int(lines[2][3])==302542,"the original lines of 1장 and 카스파: "+str(lines))
	var pictures: Dictionary={}
	for type: Dictionary in SOURCE.related("OrimsTrailMessageType","GroupID",12):pictures[int(type.Value)]=PICTURES.ui_image(screen()._pack,int(type.Value)).get("texture") is Texture2D
	ck(pictures.size()==16 and pictures.values().all(func(ok: bool) -> bool:return ok),"every boss has his original picture: "+str(pictures))
	quiet(209.0)
	var talker: RefCounted=screen()._talk
	if not ck(talker!=null and talker.bands.size()==2,"both bands are ready"):return
	var hero_band: Dictionary=talker.bands[TALK.LEFT]
	var boss_band: Dictionary=talker.bands[TALK.RIGHT]
	ck(design(hero_band.scene).distance_to(Vector2(0,175))<0.01 and design(boss_band.scene).distance_to(Vector2(1200,175))<0.01,"they stand where MainScene puts them")
	ck(TALK.depth(boss_band.scene)>TALK.depth(w.field_minimap) and boss_band.scene.z_index<140,"over the minimap, under the card choice")
	for side: String in [TALK.LEFT,TALK.RIGHT]:
		var band: Dictionary=talker.bands[side]
		var line: Array=lines[1 if side==TALK.LEFT else 2]
		var until: int=Time.get_ticks_msec()+15000
		while Time.get_ticks_msec()<until and not (seen(band.scene) and words(node_in(band.scene,band.out,"Label"))==line[2]):
			await process_frame
			if not (hero().offer as Array).is_empty():quiet(play.orim_played)
		ck(seen(band.scene) and band.scene.playback_status().clip==TALK.CLIP and absi(420-int(play.orim_played)-int(line[0]))<=1 and pictured(node_in(band.scene,band.out,"Sp_Kaspa" if side==TALK.LEFT else TALK.BOSS_PICTURE)),"%d seconds left: %s" % [int(line[0]),str(line[2])])
		if not capture_dir.is_empty():
			for i: int in 40:await process_frame
			await capture("05_talk_left" if side==TALK.LEFT else "05_talk_right")
	var end: int=Time.get_ticks_msec()+15000
	while Time.get_ticks_msec()<end and (hero_band.scene.visible or boss_band.scene.visible):await process_frame
	ck(not hero_band.scene.visible and not boss_band.scene.visible and talker.said.map(func(line: Array) -> int:return int(line[0]))==[210,207],"each is said once and goes: "+str(talker.said))

func map_marks() -> void:
	quiet(320.2)
	for i: int in 60:
		await process_frame
		still_field()
		if role_actors("Boss").size()==1:break
	if not ck(role_actors("Boss").size()==1 and role_actors("MiddleBoss").size()==1,"boss and middle boss are out"):return
	var marks: Control=screen()._marks
	ck(marks.get_parent()==w.field_minimap.overlay and marks.pictures.size()==MARKS.MARKS.size()+1 and marks.pictures.values().all(func(picture: Variant) -> bool:return picture!=null),"every mark has its original picture")
	var boss: TwilightMonster=role_actors("Boss")[0]
	boss.global_position=w.player.global_position+Vector2(100,0)
	var far: Vector2=w.player.global_position+Vector2(200000,0)
	for at: Vector2 in [boss.global_position,far]:
		boss.global_position=at
		w.field_minimap._redraw_overlay()
		if DisplayServer.get_name()=="headless":continue
		await RenderingServer.frame_post_draw
		await frames()
		var found: Array=marks.drawn.filter(func(entry: Array) -> bool:return entry[0]=="Boss")
		ck(found.size()==1 and w.field_minimap.area.has_point(found[0][1]) and marks.drawn.size()>=3,"the boss is marked "+("at the edge" if at==far else "at its place")+": "+str(marks.drawn))
		await capture("05_marks_edge" if at==far else "05_marks")
	boss.global_position=w.player.global_position+Vector2(100,0)
	# The timer slots play their authored clips and come to rest seen.
	var timers: RefCounted=h.get_node("Orim523Hud").minimap
	var slot: Node2D=timers.views[1444]
	for i: int in 300:
		await process_frame
		if not slot.playback_status().playing and timers._states.get(1444,[])==["Boss",true]:break
	var status: Dictionary=slot.playback_status()
	ck(status.clip=="Fx_Appearance" and not status.playing and slot.source_nodes[6944].get_meta("source_rgba")[3]==255 and seen(slot.source_nodes[6944]),"the boss's mark plays its arrival and stays lit: "+str(status))

## The cards of a 새로고침 answer from frame 252 of their clip, which starts at
## 235: about 0.3 s after the press. The whole wait is played with the boss beside the
## hero, a wall under it, a summon and a loop of magic running.
func reroll_wait() -> void:
	quiet(320.2)
	play.state.active.rerolls=0
	for i: int in 60:
		await process_frame
		if role_actors("Boss").size()==1:break
	var row: Dictionary=play._orim_stage_plan(2).queue[0]
	for i: int in 6:play.spawn_actor(row,79052,"%d:wait%d" % [int(row.ID),i])
	var fire: int=group_of("파이어 월")
	var summon: int=-1
	for gid: int in play.orim_model().groups:
		if "골렘" in str(play.orim_model().groups[gid].name):summon=gid
	hero().spells={str(group_of("라이트닝")):3,str(fire if fire>0 else group_of("파이어 볼")):3}
	if summon>0:hero().spells[str(summon)]=2
	for index: int in play.actors.size():
		var actor: TwilightMonster=play.actors.values()[index]
		actor.global_position=w.player.global_position+Vector2(56,0).rotated(TAU*index/play.actors.size())
		actor.max_hp=1000000;actor.hp=1000000
		actor.set_physics_process(true)
	hero().hero_max=100000;hero().hero_hp=100000
	# Played freely first: here the hero is really hit and his magic hits.
	var hp: int=int(hero().hero_hp)
	var from: float=play.orim_played
	# A blow may miss, so until both sides have hit, at least 2.5 s.
	var until: int=Time.get_ticks_msec()+60000
	var lost: int=0
	var struck: bool=false
	while play.hero_run() and Time.get_ticks_msec()<until and (play.orim_played-from<2.5 or lost<=0 or not struck):
		await process_frame
		lost=hp-int(hero().hero_hp)
		struck=play.actors.values().any(func(a: Variant) -> bool:return a.hp<1000000)
	ck(lost>0 and struck,"without a choice open he is hit and hits: %d HP in %.1f s" % [lost,play.orim_played-from])
	evidence["free_hp_lost"]=lost
	evidence["summons"]=play.orim_magic.summons.size()
	# The level-up, then the reroll by touch.
	hero().offer=[group_of("대시"),group_of("라이트닝"),group_of("최대 HP")];hero().pending=1
	play.changed.emit()
	if not ck(window().is_open() and not seen(screen()._group),"the choice opens; the run's own slots give way to its"):return
	ck(not h.get_node("Orim523Hud").visible,"no panel over the choice")
	for i: int in 600:
		if window()._scene.playback_status().clip=="Fx_Loop":break
		await process_frame
	var button: Node2D=node_in(window()._scene,window()._out,"Nd_Refresh/Btn_Refresh")
	await tap(area(button),"새로고침")
	var scene: Node2D=window()._scene
	if not ck(scene.playback_status().clip=="Fx_Refresh" and int(play.state.active.rerolls)==1,"the cards turn"):return
	var before: Array=standing()
	var real: float=Time.get_ticks_msec()
	var frames_seen: int=0
	var ignored: int=0
	var spells: String=JSON.stringify(hero().spells)
	while scene.playback_status().clip=="Fx_Refresh" and scene.playback_status().frame<252.0:
		# A finger on a card in the meantime takes nothing.
		if frames_seen==0:
			await tap(area(node_in(scene,window()._out,"Panel_Orim_02/Btn_Choice")),"a turning card")
			ignored+=1
			if window()._scene!=scene:break
		await process_frame
		frames_seen+=1
	evidence["reroll_wait"]={"ms":Time.get_ticks_msec()-real,"frames":frames_seen,"presses":ignored}
	# The clip starts at frame 235: 17 of its 60 frames a second.
	ck(frames_seen>0 and window()._scene==scene and JSON.stringify(hero().spells)==spells,"the wait is really played: "+str(evidence.reroll_wait))
	var after: Array=standing()
	ck(after==before,"clock, hero, monsters, magic and summons stand still, nobody is hurt: %s" % _first_difference(before,after))
	# And on: the choice holds the run just the same until a card is taken.
	while Time.get_ticks_msec()-real<5000.0:await process_frame
	evidence["choice_held_ms"]=Time.get_ticks_msec()-real
	ck(standing()==before,"also the five seconds until a card is taken: "+_first_difference(before,standing()))
	await capture("06_reroll")
	await tap(area(node_in(scene,window()._out,"Panel_Orim_02/Btn_Choice")),"결 정 after the wait")
	await frames()
	ck(not window().is_open() and seen(screen()._group),"the card is taken, the run's slots are back")
	hp=int(hero().hero_hp);from=play.orim_played
	until=Time.get_ticks_msec()+60000
	while int(hero().hero_hp)>=hp and play.hero_run() and Time.get_ticks_msec()<until:await process_frame
	ck(int(hero().hero_hp)<hp and play.orim_played>from,"and the fight goes on")
	clear_field()

## Everything the wait must not change.
func standing() -> Array:
	var magic: RefCounted=play.orim_magic
	return [play.orim_played,int(hero().hero_hp),w.hp,w.player.global_position,
		play.actors.keys(),play.actors.values().map(func(a: Variant) -> Array:return [a.hp,a.global_position,a.dead]),
		magic.summons.map(func(s: Variant) -> Array:return [s.global_position]),
		play.state.active.cursor,play.state.active.events.size()]

func _first_difference(before: Array, after: Array) -> String:
	for index: int in before.size():
		if before[index]!=after[index]:return "%d: %s -> %s" % [index,str(before[index]).left(200),str(after[index]).left(200)]
	return "none"

func portraits() -> void:
	var hud: RefCounted=screen()
	var character: int=int(hero().character)
	var found: Dictionary={}
	for id: int in [2,12,22,32,43,53]:
		hero().character=id
		hud._run=""
		play.changed.emit()
		var row: Dictionary=SOURCE.row("OrimsTrailCharacter",id)
		found[str(row.Name)]=pictured(node_in(hud._face,_names(hud._face),str(row.PortraitNode)+"/Sp_Orim")) and seen(node_in(hud._face,_names(hud._face),str(row.PortraitNode)+"/Sp_Bg"))
		if id in [12,43,53]:
			await frames()
			await capture("07_portrait_%d" % id)
	ck(found.size()==6 and found.values().all(func(ok: bool) -> bool:return ok),"each of the six heroes has his own portrait in his own frame: "+str(found))
	hero().character=character
	# A pack without the complete manifest or a picture: bar and slots stay.
	var whole: RefCounted=hud._wide
	hud._wide=null
	controller.show_orim_run(w,{})
	play.changed.emit()
	ck(hud.is_open() and hud._time==null and not hud.has_portrait() and controller._char_scene.source_nodes[VITALS.CLASS_PROJECT].visible,"without the wider records the level bar and the slots still stand")
	hud._wide=whole
	var pack: RefCounted=hud._pack
	hud.close()
	hud.problem="test"
	play.changed.emit()
	ck(not hud.is_open() and h.get_node("Orim523Hud").visible and h.get_node("Orim523Hud").status.visible and seen(controller._quickslot_view._scene) and controller._combat_scene.source_nodes[31376].visible,"without the original parts the plain panel is the screen and the HUD stays")
	hud.problem=""
	play.changed.emit()
	ck(hud.is_open() and hud._pack==pack and not h.get_node("Orim523Hud").visible,"and the original comes back")

func popup() -> void:
	var hud: RefCounted=screen()
	quiet(30.0)
	var started: int=Time.get_ticks_usec()
	hud.close()
	play.changed.emit()
	evidence["mount_ms"]=snappedf((Time.get_ticks_usec()-started)/1000.0,0.1)
	await frames()
	if not await tap(area(node_in(hud._group,hud._group_out,"Panel_SlotGroup/Btn_SynergySystem")),"the synergy magnifier"):return
	await frames()
	ck(hud.probability_scene()!=null and hud._popup.rows.size()==7 and not seen(hud._group),"시너지 스킬 조합 opens over the run")
	for i: int in 30:await process_frame
	await capture("08_synergy")
	var again: float=play.orim_played
	var until: int=Time.get_ticks_msec()+30000
	while play.orim_played-again<1.2 and Time.get_ticks_msec()<until:
		await process_frame
		still_field()
	ck(not seen(hud._group),"the slots stay under it")
	ck(controller.close_probability_popup() and hud.probability_scene()==null and seen(hud._group),"the back key's path closes it")
	# The own 보스 기술 button and a picked item's box never lie over the choice.
	for i: int in 3:await process_frame
	var tool_button: Node=root.find_child("BossSkillsButton",true,false)
	ck(tool_button==null or not tool_button.visible,"보스 기술 is not drawn in the run")
	w.ground_loot.spawn(RUN_HUD.TOKEN,w.player.global_position+Vector2(60,0),1,"",{"item_record":play.local_item(RUN_HUD.TOKEN,226862,1)})
	await frames()
	ck(not w.ground_loot.views.is_empty(),"an item lies on the ground")
	if not w.ground_loot.views.is_empty():w.loot_pickup.select(w.ground_loot.views.values()[-1])
	var box_was_open: bool=w.loot_pickup.overlay.visible
	hero().offer=[group_of("대시"),group_of("라이트닝"),group_of("최대 HP")];hero().pending=1
	play.changed.emit()
	await frames()
	ck(box_was_open and not w.loot_pickup.overlay.visible and window().is_open(),"a picked item's box closes for the choice")
	var choice: int=window()._scene.z_index
	var under: Array=controller._coordinates.get_children().filter(func(node: Node) -> bool:return node is CanvasItem and node.visible and node!=window()._scene and node.z_index>=choice and node.get("source_member")!="UI/SystemMessage/MessBoxHUDBotLayout.csb")
	ck(under.is_empty() and h.v20_layer.z_index+h.v20_layer.get_parent().z_index<controller._coordinates.z_index+choice,"the Buff strip and the other parts lie under the choice")
	for i: int in 600:
		if window()._scene.playback_status().clip=="Fx_Loop":break
		await process_frame
	await capture("09_choice")
	hero().offer=[];hero().pending=0
	play.changed.emit()

## Every end of a run gives the HUD back exactly.
func back_home(before: Dictionary, how: String) -> void:
	var until: int=Time.get_ticks_msec()+60000
	while Time.get_ticks_msec()<until and (LOADING.busy(w) or play.hero_run()):await process_frame
	await frames()
	w._update_hud()
	controller.refresh_combat()
	for i: int in 5:await process_frame
	ck(not screen().is_open() and not controller.orim_run_is_shown() and not h.get_node("Orim523Hud").visible and screen()._marks==null,how+": the run's screen is gone")
	var apart: String=differences(before,hud_state())
	ck(apart.is_empty(),how+": the HUD is as it was: "+apart)
	# A lost run's screen; a cleared one's is closed where its reward is taken.
	if not play.orim_result.is_empty() and not play.orim_result.success:await leave_result()

func ways_out(before: Dictionary) -> void:
	# Death.
	if not await again():return
	hero().hero_hp=0
	play.finish_orim(false,int(Time.get_unix_time_from_system()))
	await back_home(before,"death")
	await settled("")
	# Time out: 420 seconds survived.
	if not await again():return
	jump(419.8)
	var until: int=Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<until and play.hero_run():await process_frame
	ck(play.state.active.status=="cleared","the time runs out")
	await back_home(before,"time out")
	await settled("cleared")
	await leave_result()
	ck(play.state.active.is_empty(),"its reward is taken")
	# The boss killed.
	if not await again():return
	jump(320.2)
	for i: int in 60:
		await process_frame
		if role_actors("Boss").size()==1:break
	role_actors("Boss")[0].take_hero_damage(999999)
	ck(play.state.active.status=="cleared","the boss falls")
	await back_home(before,"clear")
	await settled("cleared")
	await leave_result()
	ck(play.state.active.is_empty(),"its reward is taken too")
	# Home by the ordinary return while the run lasts.
	if not await again():return
	ck(w.dungeon523_return_to_village().get("ok",false),"the ordinary return works in the run")
	until=Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<until and play.hero_run():await process_frame
	await back_home(before,"returning home")
	# Closing the game in the run and loading: the screen comes with the run ...
	if not await again():return
	hero().hero_hp=77
	var saved: Dictionary=JSON.parse_string(JSON.stringify(play.snapshot()))
	var plain: Dictionary=JSON.parse_string(JSON.stringify(play.snapshot()))
	plain.active={}
	ck(play.restore(plain),"a save without a run loads")
	await back_home(before,"loading a save without a run")
	ck(play.restore(saved),"the save of the run loads")
	await frames()
	ck(screen().is_open() and words(controller._char_scene.source_nodes[37172]).begins_with("77 / ") and not seen(controller._quickslot_view._scene),"the run's screen comes back with it")
	# ... and an original UI bound again in the run takes it over.
	var pack: RefCounted=controller._pack
	var old: Node=controller
	if h.has_method("bind_original_main_ui"):
		ck(h.bind_original_main_ui(pack).get("ok",false),"the HUD is bound again in the run")
		controller=h.original_main_ui_controller
		await frames()
		w._update_hud()
		play.changed.emit()
		await frames()
		ck(controller!=old and screen()!=null and screen().is_open() and not seen(controller._quickslot_view._scene) and not controller._combat_scene.source_nodes[31376].visible,"the new HUD shows the run as well")
	ck(play.stop().get("ok",false),"left once more")
	await back_home(before,"leaving after a load")

func again() -> bool:
	play.state.attempts.clear()
	if not await fresh():return false
	await settle_field()
	return ck(screen().is_open(),"the run's screen is on again")
