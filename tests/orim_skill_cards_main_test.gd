extends SceneTree
## 오림의 흔적 level-up cards (source_main_orim_skill_window) with the original
## rows: every one of the 288 skill levels resolves its picture, name, colour and
## a text that fits the card; on actual Main at 2000x897 the cards, the owned
## slots, the 새로고침, 시너지 and 확률 buttons work by touch, the back key closes
## a popup but never the choice, and looking changes nothing. Without the pack
## only the pack-free rules run.
## -- --capture-dir=<dir> saves screenshots (never commit them).
const DOUBLE_TAP=preload("res://tests/support/double_tap.gd")
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const ORIM=preload("res://scripts/orim523/orim523.gd")
const ORIM_CARDS=preload("res://scripts/orim523/orim523_cards.gd")
const RUN=preload("res://scripts/orim523/orim523_run.gd")
const SKILL_RULES=preload("res://scripts/orim523/orim523_skill_rules.gd")
const SLOTS=preload("res://scripts/ui/original_ui/source_orim_skill_slots.gd")
const POPUP=preload("res://scripts/ui/original_ui/source_main_orim_skill_popup.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_orim_skill_window.gd")
const TREE=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const METRICS=preload("res://scripts/ui/original_ui/source_font_metrics.gd")
const WRAP=preload("res://scripts/ui/original_ui/source_text_wrap.gd")
const IMAGES=preload("res://scripts/ui/source523_image_assets.gd")
const FULL="Nd_Skill_Info/Nd_SkillInfo/Label_SkilInfo_Full"
const TYPE_FRAMES="Nd_Skill_Info/Panel_Slot/Common_Slot/Panel/Nd_Type/Skill_"
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var capture_dir: String=""
var ran: bool=false
var w: Node
var ui: Node
var play: RefCounted
var model: Dictionary={}

func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	run.call_deferred()

func ck(ok: bool, note: String) -> bool:
	checks+=1
	if not ok:
		failures.append(note)
		printerr("ORIM_SKILL_CARDS_FAIL: ",note)
	return ok

func frames(count: int=3) -> void:
	for i: int in count:await process_frame

func run() -> void:
	# The loading screen does this for the game.
	quit_on_go_back=false
	rules()
	if PRESENCE.definitions():
		root.size=Vector2i(2000,897)
		w=load("res://Main.tscn").instantiate()
		root.add_child(w)
		current_scene=w
		await frames()
		if ck(QA.enter_game(w),"actual Main enters"):
			w.save_timer=-100000
			w.set_process(false)
			w.player.set_physics_process(false)
			await QA.wait_for_aden_source(self,w)
			await main_flow()
		ui=null
		play=null
		w.queue_free()
		await frames()
	model={}
	ORIM.release()
	print("ORIM_SKILL_CARDS_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},ran,"original skill cards on actual Main")))
	quit(0 if failures.is_empty() else 1)

## --- Pack-free ------------------------------------------------------------------

func rules() -> void:
	ck(ORIM_CARDS.title("파이어 볼(Lv 0)")=="파이어 볼" and ORIM_CARDS.title("테라 스톰 (lv 5)")=="테라 스톰" and ORIM_CARDS.title("비(비)")=="비(비)","the name leaves its level to the level label")
	ck(SLOTS.level_text(0,false)=="Lv.0" and SLOTS.level_text(5,true)=="Lv.Max","level captions")
	ck(SLOTS.frame_of("Attack",false)=="Attack" and SLOTS.frame_of("Utility",true)=="Max" and SLOTS.frame_of("Synergy",true)=="Max_Synergy" and SLOTS.frame_of("Other",false).is_empty(),"one frame per type, gold at the last level")
	ck(POPUP.share_text(100.0/3.0)=="33.33333%" and POPUP.share_text(100.0/37.0)=="2.70270%" and POPUP.share_text(100.0)=="100.00000%" and POPUP.share_text(12.5)=="12.50000%","shares are rounded down at the fifth decimal")
	var small: Dictionary={"groups":{},"casts":{1:[{"spell":10}],2:[{"spell":11}]},"spells":{10:{"id":10,"effect_desc":0},11:{"id":11,"effect_desc":0}},"max_count":{"Attack":2,"Synergy":1},
		"synergies":[{"id":1,"result":3,"requires":[{"group":1,"min_level":1},{"group":2,"min_level":0}]}]}
	for gid: int in [1,2,3]:small.groups[gid]={"type":"Synergy" if gid==3 else "Attack","max_level":1,"levels":{0:{"name":"가(Lv 0)","cast_group":1,"hidden":false},1:{"name":"나(Lv 1)","cast_group":1,"hidden":false}}}
	var idle: Dictionary={"summon":[],"clear":"","procs":[],"also":[],"next":0,"passive":false,"stun":false,"hold":false,"invulnerable":false,"plate_ms":0.0,"chain":0}
	for key: String in ["damage","heal","drain","slow","attack_slow","poison","speed","reduction","reduction_pct","kill_heal","scale","dash"]:idle[key]=0.0
	small[SKILL_RULES.ADDED]={10:idle.merged({"damage":5.0},true),11:idle}
	# A skill without an effect built is not drawn, so it has no chance to show.
	small.groups[4]={"type":"Attack","max_level":0,"levels":{0:{"name":"다(Lv 0)","cast_group":2,"hidden":false}}}
	var orim: Dictionary={"spells":{"1":0},"offer":[]}
	var cells: Array=POPUP.chance_cells(small,orim)
	ck(cells.map(func(cell: Dictionary) -> Array:return [cell.group,cell.level,cell.view.title,cell.view.max])==[[1,1,"나",true],[2,0,"가",false]] and cells.all(func(cell: Dictionary) -> bool:return is_equal_approx(cell.percent,50.0)),"the chances are the draw's own candidates in equal shares")
	ck(not POPUP.synergy_rows(small,orim)[0].ready and not POPUP.synergy_rows(small,{"spells":{"1":0,"2":0}})[0].ready and POPUP.synergy_rows(small,{"spells":{"1":1,"2":0}})[0].ready,"a combination lights up once every requirement is met")
	var pictures: Dictionary={}
	var group: Dictionary=SLOTS.group_spec([{"type":"Attack","level":1,"view":{"max":true,"spell":7}}],pictures)
	ck(pictures.values()==[7] and group["Panel_Orim_SkillSet_C/Nd_Skill_Off"]=={"visible":true} and group["Orim_SkillSlot_A_Attack/Panel/Nd_Skill_01/Panel_Slot/Orim_SkillSlot/Panel_OrimSlot/Nd_Skill_Max"]=={"visible":true},"an owned skill takes the first slot of its type; the synergy slot stays locked")
	# A card without a view still binds with its own name and text.
	var spec: Dictionary={}
	WINDOW.new()._card_spec("Panel_Orim_01/",{"group":1,"name":"이름","type":"Attack","desc":"설명","level":0},{"skills":[]},spec,{})
	ck(spec["Panel_Orim_01/"+FULL].text=="설명" and spec["Panel_Orim_01/Sp_New"]=={"visible":true},"a new card is marked NEW")

## --- Every original level ---------------------------------------------------------

func all_levels(pack: RefCounted) -> void:
	var font: FontFile=pack.font({"path":"Font/font_B.ttf","resourceType":0})
	var found: int=0
	var longest: int=0
	var bad: Array[String]=[]
	for gid: int in model.groups:
		for level: int in model.groups[gid].levels:
			var view: Dictionary=ORIM_CARDS.view(model,gid,level)
			var name: String=str(model.groups[gid].levels[level].name)
			var picture: Dictionary=IMAGES.resolve_consumer("SpellClass",int(view.spell),"IconID")
			var text: Dictionary=WRAP.lines(font,str(view.effect),15,160.0)
			var count: int=(text.get("lines",[]) as Array).size()
			longest=maxi(longest,count)
			if picture.get("ok",false) and picture.texture!=null and str(view.effect).begins_with("[") and text.get("ok",false) \
					and count*METRICS.line_height(font,15)+(count-1)*2.0<=130.0 and (view.color as Array).size()==3 \
					and not str(view.title).to_lower().contains("lv") and METRICS.width(font,str(view.title),20)<=185.0 and view.max==(level==5):found+=1
			else:bad.append("%d/%d %s" % [gid,level,name])
	evidence["levels"]=found
	evidence["longest_text_lines"]=longest
	ck(found==288 and bad.is_empty(),"288 levels have a picture, a colour, a name and a text that fit the card: "+str(bad.slice(0,6)))

## --- Actual Main ------------------------------------------------------------------

func window() -> RefCounted:
	return ui._orim_skill_window

func node_at(owner_scene: Node2D, out: Dictionary, suffix: String) -> Node2D:
	var found: Dictionary=TREE.locate(owner_scene,out,suffix)
	return found.player.source_nodes[found.offset] if found.get("ok",false) else null

func at(suffix: String) -> Node2D:
	return node_at(window()._scene,window()._out,suffix)

func shown(suffix: String) -> bool:
	var node: Node2D=at(suffix)
	return node!=null and node.is_visible_in_tree()

func text(node: Node2D) -> String:
	return str(node.get_meta("source_text").original_options.text) if node!=null and node.has_meta("source_text") else "(none)"

func pictured(node: Node2D) -> bool:
	return node!=null and node.is_visible_in_tree() and node.has_meta("source_sprite") and node.get_meta("source_sprite").texture!=null

func touch(node: Node2D, note: String) -> bool:
	var area: Control=node.get_meta("source_button")._input_area if node!=null and node.has_meta("source_button") else null
	if not ck(is_instance_valid(area) and area.is_visible_in_tree(),note+" is on screen"):return false
	var point: Vector2=area.get_global_transform_with_canvas()*(area.size*0.5)
	if not ck(root.get_visible_rect().has_point(point),note+" is inside the screen"):return false
	await touch_point(point)
	return true

func touch_point(point: Vector2) -> void:
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=2;event.pressed=pressed;event.position=point
		root.push_input(event,true)
		await process_frame
	await frames()

func back() -> void:
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	root.go_back_requested.emit()
	await frames()

func settle() -> void:
	for i: int in 900:
		if window().is_open() and window()._scene.playback_status().clip=="Fx_Loop":return
		await process_frame

func capture(label: String) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(capture_dir)
	root.get_texture().get_image().save_png(capture_dir.path_join(label+".png"))

## Offers exactly these groups with these owned skills, as a level-up would.
func offer(spells: Dictionary, cards: Array) -> void:
	var orim: Dictionary=play.state.active.orim
	window().close()
	orim.spells=spells
	orim.offer=cards
	orim.pending=1
	var started: int=Time.get_ticks_usec()
	play.changed.emit()
	evidence["show_ms"]=snappedf((Time.get_ticks_usec()-started)/1000.0,0.1)
	await settle()

func lit(set_path: String, count: int) -> int:
	var found: int=0
	for index: int in count:
		var slot: String="Orim_SkillSlot_%s/Nd_Skill%s/Panel_Slot/Orim_SkillSlot/Panel_OrimSlot/Nd_Skill_" % [set_path,"" if count==1 else "_%02d" % (index+1)]
		for name: String in SLOTS.FRAMES:
			if shown(slot+name):found+=1
	return found

func group_of(name: String) -> int:
	for gid: int in model.groups:
		if str(model.groups[gid].name)==name:return gid
	return -1

func check_card(index: int, gid: int, level: int, type: String) -> void:
	var key: String=WINDOW.CARDS[index]+"/"
	var view: Dictionary=ORIM_CARDS.view(model,gid,level)
	var note: String="card %d %s Lv.%d" % [index+1,view.title,level]
	ck(text(at(key+"Nd_Skill_Info/Label_SkillName"))==view.title and (at(key+"Nd_Skill_Info/Label_SkillName").get_meta("source_rgba") as Array).slice(0,3)==view.color,note+": name and its colour")
	ck(shown(key+FULL) and text(at(key+FULL))==view.effect and not shown(key+"Nd_Skill_Info/Nd_SkillInfo/Label_SkilInfo_Basic"),note+": effect text in Full, Basic hidden")
	var label: String="Label_Level_Synergy" if type=="Synergy" else "Label_Level"
	ck(shown(key+"Nd_Skill_Info/"+label) and text(at(key+"Nd_Skill_Info/"+label))==("Lv.Max" if level==5 else "Lv.%d" % level),note+": level")
	ck(pictured(at(key+WINDOW.SLOT_PATH+"/Panel/"+SLOTS.PICTURE)),note+": picture")
	var frame: String=SLOTS.frame_of(type,level==5)
	ck(SLOTS.FRAMES.all(func(name: String) -> bool:return shown(key+TYPE_FRAMES+name)==(name==frame)),note+": only the frame "+frame)
	ck(["Attack","Utility","Reward","Synergy"].all(func(name: String) -> bool:return shown(key+"Nd_Type/Nd_"+name)==(name==type)),note+": type mark")
	ck(shown(key+"Sp_New")==(level==0),note+": NEW only on a skill not owned")

func main_flow() -> void:
	ui=w.hud.original_main_ui_controller
	play=w.dungeon_play
	w.level=85
	w.gold=5000000
	w.inventory["다이아"]=100000
	w.ain_service.blessing=200
	if not ck(is_instance_valid(ui) and w.source_dungeons.load_configured().get("ok",false),"original UI and dungeon tables"):return
	var begun: Dictionary=await play.begin_loading("orim",2,-1,2)
	if not ck(begun.get("ok",false),"a run starts: "+str(begun.get("reason",""))):return
	ran=true
	model=play.orim_model()
	all_levels(ui._pack)
	await level_up()
	await cards()
	await popups()
	await unseen_buttons()
	await reroll()
	await choose()

## A kill that levels the hero: the cards, not the old notice over them.
func level_up() -> void:
	var orim: Dictionary=play.state.active.orim
	var row: Dictionary={}
	for candidate: Dictionary in play.timeline(2):
		if row.is_empty() and int(candidate.get("NpcClassID",0))>0 and play.rules.orim_actor_types.get(int(candidate.NpcClassID),"")=="Monster":row=candidate
	var npc: int=int(row.get("NpcClassID",0))
	if npc==0:
		for candidate: Dictionary in play.timeline(2):
			if row.is_empty() and int(candidate.get("NpcGroupID",0))>0:row=candidate
		npc=int((play.rules.orim_groups.get(int(row.NpcGroupID),[]) as Array)[0])
	orim.exp=int(RUN.curve(model,false)[1])-1
	if not ck(play.spawn_actor(row,npc,"card-test"),"an 오림 monster stands"):return
	var actor: Node=play.actors["card-test"]
	var before: int=w.hud.log_history.size()
	actor.dead=true
	play.monster_died(actor,int(play.state.active.started)+20)
	ck(window()!=null and window().is_open() and int(orim.level)==2 and (orim.offer as Array).size()==3,"the kill opens the original card choice")
	ck(not str(w.hud.message_label.text).contains("스킬 선택") and w.hud.log_history.slice(before).all(func(line: String) -> bool:return not line.contains("스킬 선택")),"no own notice over the cards")
	var spells: Dictionary=orim.spells.duplicate()
	await touch(at("Panel_Orim_01/Btn_Choice"),"an unseen card's button")
	ck(orim.spells==spells and window().is_open(),"a card is not taken before its clip shows it")
	ck(window()._scene.playback_status().clip=="Fx_On","the authored opening clip plays")
	await capture("00_opening")
	await settle()
	ck(window()._scene.playback_status().loop and window()._scene.playback_status().clip=="Fx_Loop","then its loop")
	loop_tracks()

## The loop applies only the tracks that move in it; every node still looks as
## with all of them.
func loop_tracks() -> void:
	var scene: Node2D=window()._scene
	var total: int=(scene.source_tree.action.timeLines as Array).size()
	var skipped: Dictionary=scene._unshown_tracks.duplicate()
	evidence["nodes"]=scene.find_children("*","",true,false).size()
	evidence["loop_tracks"]=[total-skipped.size(),total]
	var pictures: Array=[]
	for whole: bool in [false,true]:
		if whole:scene._unshown_tracks.clear()
		for frame: float in [95.0,120.0,155.0,200.0,229.0]:
			scene.seek_frame(frame)
			pictures.append(look(scene))
	scene._unshown_tracks=skipped
	ck(total-skipped.size()<=20 and pictures.slice(0,5)==pictures.slice(5),"the loop skips %d of %d tracks and looks the same" % [skipped.size(),total])

func look(scene: Node2D) -> Array:
	var found: Array=[]
	for node: Node2D in scene.source_nodes.values():
		if node.is_visible_in_tree():found.append([node.transform,node.get_meta("source_rgba") if node.has_meta("source_rgba") else [],node.visible])
	return found

func cards() -> void:
	var fire: int=group_of("파이어 볼")
	var hp: int=group_of("최대 HP")
	var lightning: int=group_of("라이트닝")
	var synergy: int=int(model.synergies[0].result)
	var needs: Array=model.synergies[0].requires
	var held: Dictionary={}
	for need: Dictionary in needs:held[str(int(need.group))]=0
	if not ck([fire,hp,lightning,group_of("대시"),group_of("보스 피해량 증가"),group_of("올마이티"),group_of("공허 균열"),group_of("고스트 바디")].all(func(gid: int) -> bool:return gid>0),"named groups"):return
	held.merge({str(fire):2})
	await offer(held.duplicate(),[fire,hp,synergy])
	check_card(0,fire,3,"Attack")
	check_card(1,hp,0,"Utility") if not held.has(str(hp)) else check_card(1,hp,1,"Utility")
	check_card(2,synergy,0,"Synergy")
	await capture("01_attack_utility_synergy")
	var owned: Dictionary={str(lightning):4,str(fire):5,str(synergy):4,str(hp):4}
	await offer(owned,[lightning,synergy,hp])
	check_card(0,lightning,5,"Attack")
	check_card(1,synergy,5,"Synergy")
	check_card(2,hp,5,"Utility")
	await capture("02_max_cards")
	var attack: String="Orim_SkillSlot_A_Attack/Panel/Nd_Skill_%02d/Panel_Slot/Orim_SkillSlot/Panel_OrimSlot/"
	ck(pictured(at((attack % 1)+SLOTS.PICTURE)) and shown((attack % 1)+"Nd_Skill_Attack") and text(at((attack % 1)+"Nd_Skill_Attack/Label_Level"))=="Lv.4","owned attack slot 1: picture, frame, Lv.4")
	ck(shown((attack % 2)+"Nd_Skill_Max") and not shown((attack % 2)+"Nd_Skill_Attack") and not pictured(at((attack % 3)+SLOTS.PICTURE)),"the maxed skill has the gold slot; a free slot stays empty")
	var sets: Array=[["A_Attack/Panel",5],["B_Utility/Panel_Orim_SkillSet_B",3],["C_Synergy/Panel_Orim_SkillSet_C",1]]
	ck(sets.map(func(entry: Array) -> int:return lit(entry[0],entry[1]))==[2,1,1],"each owned skill lights one slot of its own set, no other")
	var bound: Dictionary=SLOTS.group_spec(play.orim_status().skills,{})
	bound.merge(SLOTS.slot_spec("Panel_Orim_01/"+WINDOW.SLOT_PATH,"Attack",5,true,false))
	ck(bound.keys().all(func(suffix: String) -> bool:return TREE.matches(window()._out,suffix).size()==(0 if bound[suffix].get("exclude",false) else 1)),"every bound name is one authored node; the unused variants are left out")
	ck(shown("Panel_Orim_SkillSet_C/Nd_Skill") and not shown("Panel_Orim_SkillSet_C/Nd_Skill_Off"),"the owned synergy replaces its lock")
	await offer({str(lightning):0,str(fire):0},[group_of("대시"),group_of("보스 피해량 증가"),group_of("올마이티")])
	check_card(0,group_of("대시"),0,"Utility")
	check_card(1,group_of("보스 피해량 증가"),0,"Utility")
	check_card(2,group_of("올마이티"),0,"Synergy")
	ck(shown("Panel_Orim_SkillSet_C/Nd_Skill_Off"),"no synergy: its slot is locked")
	await capture("03_long_text")
	await offer({str(group_of("공허 균열")):4,str(group_of("고스트 바디")):4,str(fire):0},[group_of("공허 균열"),group_of("고스트 바디"),group_of("아이스 이럽션")])
	await capture("04_wrapped_text")
	# 움직임 줄이기: the same cards at rest, no clip.
	var settings: Dictionary=w.presentation_settings
	var reduced: Variant=settings.get("reduced_motion",false)
	settings["reduced_motion"]=true
	window().close()
	play.changed.emit()
	await frames()
	ck(window().is_open() and not window()._scene.playback_status().playing and WINDOW.SHOWN_AT.keys().all(func(part: String) -> bool:return window()._part_shown(part)) and shown("Panel_Orim_01/Btn_Choice") and not shown("Nd_Orim_Skill/Nd_Flash"),"reduced motion rests on the shown cards")
	settings["reduced_motion"]=reduced

func popup() -> RefCounted:
	return window()._popup

func popups() -> void:
	var orim: Dictionary=play.state.active.orim
	var held: Dictionary={str(group_of("파이어 볼")):1}
	for need: Dictionary in model.synergies[0].requires:held[str(int(need.group))]=3
	await offer(held,[group_of("파이어 볼"),group_of("대시"),int(model.synergies[0].result)])
	# The run's save is kept as it is while the popups are looked at.
	var snapshot: String=JSON.stringify(play.state)
	var file: PackedByteArray=FileAccess.get_file_as_bytes(w.save_path())
	if not await touch(at("Panel_SlotGroup/Btn_SynergySystem"),"the synergy magnifier"):return
	if not ck(popup()!=null and popup().is_open() and popup().member==POPUP.SYNERGY and popup().rows.size()==7,"시너지 스킬 조합 opens with its 7 rows: "+str(popup().last_result if popup()!=null else {})):return
	ck(text(node_at(popup()._scene,popup()._out,"Label_Dsc"))==POPUP.SYNERGY_NOTE and popup().rows.all(func(row: Dictionary) -> bool:return row.needs.size()==4),"the original sentence and four requirements each")
	ck(popup().rows.map(func(row: Dictionary) -> bool:return row.ready).count(true)==1 and popup().rows[0].ready,"only the combination whose four skills are owned is ready")
	await frames(30)
	await capture("05_synergy")
	# The cards below take no press while a popup is up.
	var choice: Control=at("Panel_Orim_01/Btn_Choice").get_meta("source_button")._input_area
	await touch_point(choice.get_global_transform_with_canvas()*(choice.size*0.5))
	ck(popup().is_open() and JSON.stringify(play.state)==snapshot,"a press through the popup chooses nothing")
	await drag_list("ListView_Skill","the synergy list")
	await capture("06_synergy_end")
	await back()
	ck(not popup().is_open() and window().is_open(),"back closes the popup, not the choice")
	await back()
	ck(window().is_open() and not preload("res://scripts/ui/back_key.gd").quit_prompt_is_open(w.hud),"back never closes the choice")
	await touch(at("Panel_SlotGroup/Btn_SynergySystem"),"the synergy magnifier")
	await frames(30)
	await touch(node_at(popup()._scene,popup()._out,"Btn_Close"),"the synergy popup's X")
	ck(not popup().is_open() and window().is_open(),"the authored X closes it")
	if not await touch(at("Nd_Probability/Btn_Probability"),"the 확률 mark"):return
	var pool: Array=RUN.candidates(model,orim)
	var drawn: Array=[]
	for line: Array in popup().rows:
		if line[0].has("caption"):drawn.append({"caption":line[0].caption,"cells":[]})
		else:drawn.back().cells.append_array(line)
	if not ck(popup().is_open() and popup().member==POPUP.CHANCE,"스킬 등장 확률 opens: "+str(popup().last_result)):return
	if not ck(drawn.map(func(part: Dictionary) -> String:return part.caption)==[POPUP.CAPTIONS[false],POPUP.CAPTIONS[true]],"both draws stand under their captions"):return
	var list: Node2D=node_at(popup()._scene,popup()._out,"ListView")
	var captions: Array=popup()._scene.find_children("*","",true,false).filter(func(node: Node) -> bool:return node is Node2D and text(node) in POPUP.CAPTIONS.values() and node.is_visible_in_tree())
	# A right-aligned label ends at its box's right edge; the list's origin is its middle.
	ck(not captions.is_empty() and captions.all(func(node: Node2D) -> bool:
		var options: Dictionary=node.get_meta("source_text").original_options
		var right: float=(list.get_global_transform_with_canvas().affine_inverse()*node.get_global_transform_with_canvas()).origin.x+float(options.widgetOptions.size[0])
		return right-METRICS.width(ui._pack.font({"path":"Font/font_B.ttf","resourceType":0}),text(node),int(options.fontSize))>=-float(list.get_meta("source_size")[0])*0.5),"no caption is cut at the list's left edge")
	var cells: Array=drawn[0].cells
	ck(cells.map(func(cell: Dictionary) -> int:return cell.group)==pool and cells.all(func(cell: Dictionary) -> bool:return is_equal_approx(cell.percent,100.0/pool.size())),"it lists exactly the %d candidates of the draw" % pool.size())
	var again: Array=drawn[1].cells
	var secret: Array=again.filter(func(cell: Dictionary) -> bool:return cell.hidden)
	ck(again.map(func(cell: Dictionary) -> int:return cell.group)==RUN.refresh_candidates(model,orim)+RUN.hidden_candidates(model,orim) and again.all(func(cell: Dictionary) -> bool:return cell.type!="Synergy") \
		and is_equal_approx(again.reduce(func(sum: float, cell: Dictionary) -> float:return sum+float(cell.percent),0.0),100.0) \
		and is_equal_approx(secret.reduce(func(sum: float, cell: Dictionary) -> float:return sum+float(cell.percent),0.0),5.0 if not secret.is_empty() else 0.0),"a refresh: no synergy, the %d hidden skills share 5%%" % secret.size())
	evidence["hidden"]=secret.size()
	evidence["candidates"]=pool.size()
	ck(not shown("Nd_SlotGroup"),"nothing lies under the popup's notice")
	await capture("07_chances")
	await touch(node_at(popup()._scene,popup()._out,"Btn_Confirm"),"확 인")
	ck(not popup().is_open() and window().is_open() and shown("Nd_SlotGroup"),"확 인 closes it; the owned slots are back")
	ck(JSON.stringify(play.state)==snapshot and FileAccess.get_file_as_bytes(w.save_path())==file,"looking changes neither the run nor the save")
	# A run's first levels: nearly every skill is a candidate.
	await offer({str(group_of("파이어 볼")):0},[group_of("파이어 볼"),group_of("대시"),group_of("최대 HP")])
	await touch(at("Nd_Probability/Btn_Probability"),"the 확률 mark")
	await drag_list("ListView","the chance list")
	await capture("08_chances_end")
	await back()
	ck(not popup().is_open() and window().is_open(),"back closes the chances, not the choice")

func drag_list(suffix: String, note: String) -> void:
	var key: String=""
	for entry: String in popup()._scrolls:
		if entry.ends_with("/"+suffix):key=entry
	if not ck(not key.is_empty() and float(popup()._scrolls[key].min)<0.0,note+" is longer than its view"):return
	var list: Node2D=node_at(popup()._scene,popup()._out,suffix)
	var size: Array=list.get_meta("source_size")
	var from: Vector2=list.get_global_transform_with_canvas()*Vector2(0.0,-float(size[1])*0.3)
	var press:=InputEventScreenTouch.new()
	press.index=2;press.pressed=true;press.position=from
	root.push_input(press,true)
	await process_frame
	for i: int in 60:
		var move:=InputEventScreenDrag.new()
		move.index=2;move.relative=Vector2(0,-30);move.position=from+Vector2(0,-30*(i%8+1))
		root.push_input(move,true)
		await process_frame
	var release:=InputEventScreenTouch.new()
	release.index=2;release.pressed=false;release.position=from+Vector2(0,-200)
	root.push_input(release,true)
	await frames()
	var view: Dictionary=popup()._scrolls[key]
	ck(is_equal_approx(float(view.value),float(view.min)),note+" scrolls to its end by a finger: %s/%s" % [view.value,view.min])

## The authored keys of one track of a node: [frame, value] in order.
func authored_keys(node: Node2D, property: String) -> Array:
	var scene: Node2D=window()._scene
	for timeline: Dictionary in scene.source_tree.action.timeLines:
		if timeline.property!=property or scene._tags.get(int(timeline.actionTag))!=node:continue
		return (timeline.frames as Array).map(func(raw: Dictionary) -> Array:
			var key: Dictionary=scene._frame_value(raw)
			return [float(key.frameIndex),key.value if property=="Alpha" else key.scale])
	return []

## A blind press during a clip neither pays nor opens a popup: each button
## answers from the frame its authored fade ends.
func unseen_buttons() -> void:
	var fire: int=group_of("파이어 볼")
	await offer({str(fire):0},[group_of("대시"),group_of("라이트닝"),fire])
	var scene: Node2D=window()._scene
	for part: String in ["Nd_Refresh","Nd_SlotGroup","Nd_Probability"]:
		var fade: Array=authored_keys(at(part),"Alpha")
		ck(fade.size()>1 and fade[-1]==[WINDOW.SHOWN_AT[part]["Fx_On"],255.0] and fade[-2][1]==0.0,part+" is opaque from its last Alpha key")
	for card: String in WINDOW.CARDS:
		var turn: Array=authored_keys(at(card),"Scale")
		for clip: String in ["Fx_On","Fx_Refresh"]:
			var end: int=turn.map(func(key: Array) -> float:return key[0]).find(WINDOW.SHOWN_AT["ListView"][clip])
			ck(end>0 and turn[end][1]==[1.0,1.0] and turn[end-1][1]!=[1.0,1.0] and (end==turn.size()-1 or turn[end+1][0]>=235.0),card+" has turned over at the key of "+clip)
	var parts: Dictionary={"Nd_Refresh/Btn_Refresh":"Nd_Refresh","Panel_SlotGroup/Btn_SynergySystem":"Nd_SlotGroup","Nd_Probability/Btn_Probability":"Nd_Probability"}
	scene.play("Fx_On")
	scene.set_process(false)
	var snapshot: String=JSON.stringify(play.state)
	var diamonds: int=int(w.inventory["다이아"])
	for suffix: String in parts:
		for frame: float in [54.0,float(WINDOW.SHOWN_AT[parts[suffix]]["Fx_On"])-1.0]:
			scene.seek_frame(frame)
			await preload("res://tests/support/touch_calm.gd").wait(self)
			await touch(at(suffix),"%s at frame %d" % [suffix,frame])
			ck(window()._scene==scene and not popup().is_open() and int(w.inventory["다이아"])==diamonds and JSON.stringify(play.state)==snapshot,"%s does nothing at frame %d" % [suffix,frame])
			if popup().is_open():await back()
			if window()._scene!=scene:return
	for suffix: String in ["Panel_SlotGroup/Btn_SynergySystem","Nd_Probability/Btn_Probability"]:
		scene.seek_frame(90.0)
		await preload("res://tests/support/touch_calm.gd").wait(self)
		await touch(at(suffix),suffix+" once shown")
		ck(popup().is_open(),suffix+" opens at frame 90")
		await back()
	scene.seek_frame(73.0)
	await preload("res://tests/support/touch_calm.gd").wait(self)
	await touch(at("Nd_Refresh/Btn_Refresh"),"새로고침 once shown")
	ck(int(play.state.active.rerolls)==1 and int(w.inventory["다이아"])==diamonds-10,"새로고침 pays from frame 73")
	# A second blind press while the new cards still turn pays nothing.
	scene=window()._scene
	scene.set_process(false)
	scene.seek_frame(251.0)
	await touch(at("Nd_Refresh/Btn_Refresh"),"새로고침 over turning cards")
	ck(scene.playback_status().clip=="Fx_Refresh" and int(play.state.active.rerolls)==1 and int(w.inventory["다이아"])==diamonds-10,"no second payment before the new cards are seen")
	scene.set_process(true)
	# Two quick taps at the paid 새로고침 while they turn: shown, nothing paid.
	await preload("res://tests/support/touch_calm.gd").wait(self)
	scene.play("Fx_Refresh")
	var pay: Control=at("Nd_Refresh/Btn_Refresh").get_meta("source_button")._input_area
	var skipped: Dictionary=await DOUBLE_TAP.skip(self,w,window(),pay.get_global_transform_with_canvas()*(pay.size*0.5))
	ck(DOUBLE_TAP.good(skipped) and window()._scene==scene and scene.playback_status().clip=="Fx_Loop" and int(play.state.active.rerolls)==1 and int(w.inventory["다이아"])==diamonds-10,"two quick taps turn the cards at once and pay nothing: "+str(skipped))
	await preload("res://tests/support/touch_calm.gd").wait(self)
	play.state.active.rerolls=0

func reroll() -> void:
	var fire: int=group_of("파이어 볼")
	await offer({str(fire):0},[group_of("대시"),group_of("라이트닝"),fire])
	var before: int=int(w.inventory["다이아"])
	ck(text(at("Btn_Refresh/Normal/Label"))=="새로고침 (10)" and text(at("Nd_Pay/Text_Price"))=="10" and shown("Nd_Refresh/Nd_Pay"),"새로고침 with the rerolls left and its price")
	await touch(at("Nd_Refresh/Btn_Refresh"),"새로고침")
	ck(int(play.state.active.rerolls)==1 and int(w.inventory["다이아"])==before-10,"one reroll for 10 다이아")
	ck(window().is_open() and window()._scene.playback_status().clip=="Fx_Refresh" and text(at("Btn_Refresh/Normal/Label"))=="새로고침 (9)","the authored refresh clip plays; nine are left")
	await frames(6)
	await capture("09_refresh")
	await settle()
	play.state.active.rerolls=10
	await offer({str(fire):0},[group_of("대시"),group_of("라이트닝"),fire])
	ck(shown("Btn_Refresh/Disabled/Label") and text(at("Btn_Refresh/Disabled/Label"))=="새로고침 (0)" and not shown("Nd_Refresh/Nd_Pay"),"none left: the authored disabled button")
	await capture("10_refresh_used_up")

func choose() -> void:
	var orim: Dictionary=play.state.active.orim
	var fire: int=group_of("파이어 볼")
	orim.pending=2
	await touch(at("Panel_Orim_03/Btn_Choice"),"결 정 of the third card")
	# Each save commits a copy of the run.
	orim=play.state.active.orim
	ck(int(orim.spells[str(fire)])==1 and window().is_open() and (orim.offer as Array).size()==3,"the pick levels the skill and the next choice follows")
	ck(not str(w.hud.message_label.text).contains("스킬 습득"),"no notice over the next choice")
	await settle()
	var last: int=int(orim.offer[0])
	await touch(at("Panel_Orim_01/Btn_Choice"),"결 정 of the first card")
	orim=play.state.active.orim
	ck(orim.spells.has(str(last)) and int(orim.pending)==0 and not window().is_open(),"the last pick closes the choice")
	var saved: Variant=JSON.parse_string(JSON.stringify(play.state))
	ck(play.restore(saved) and play.orim_status().skills.size()==orim.spells.size(),"the run loads again with its skills")
	play.finish_orim(false,int(Time.get_unix_time_from_system()))
	await frames(30)
