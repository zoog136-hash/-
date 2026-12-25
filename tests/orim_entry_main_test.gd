extends "res://tests/skill_merge_probability_main_test.gd"
## 오림의 흔적 entry page on actual Main, by touch at 2000x897: the chapter
## backgrounds and their slide, the original hero popup (four heroes and the 히든 card, story,
## 확인 / 취소, back key), the 준비 강화 chosen before the entry and paid with it
## in one save, the button's fee and count, 도전 불가 with sentence 52002, and
## the same page where the phone's pack lacks a picture. Without the pack only
## the entry rules run.
## -- --capture-dir=<dir> saves screenshots (never commit them).
const DUNGEON=preload("res://scripts/ui/original_ui/source_main_dungeon_window.gd")
const HERO=preload("res://scripts/ui/original_ui/source_main_orim_character_window.gd")
const ENTRY=preload("res://scripts/orim523/orim523_entry.gd")
const PLAY=preload("res://scripts/dungeons/dungeon_play_service.gd")
const IMAGES=preload("res://scripts/ui/source523_image_assets.gd")
const TREE=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const LOADING=preload("res://scripts/boot/dungeon_loading.gd")
const P: String=DUNGEON.P_ORIM
const I: String=P+"Nd_OrimInfo_All/"
const BG: String=P+DUNGEON.P_CHAPTER_PAGE
const CHALLENGE: String=I+"Nd_Challenge/Btn_Challenge"
const HARD: String=I+"Nd_Challenge_Hard/Btn_Challenge_Hard"
const CARD_ON: String=I+"Nd_CardInfo/Nd_CardOn/"
const FIRST_STAGE: int=2

## The installed images without the `missing` files (the published phone pack).
class PhoneImages extends "res://scripts/resources/source523_image_pack.gd":
	var missing: Array[String]=[]
	func like(installed: RefCounted) -> void:
		for property: Dictionary in installed.get_property_list():
			if int(property.usage)&PROPERTY_USAGE_SCRIPT_VARIABLE:set(property.name,installed.get(property.name))
	func resolve_asset(asset_id: int, expected_type: int=-1, declared_path: String="") -> Dictionary:
		if declared_path.get_file() in missing:return {"ok":false,"status":"missing","error":"missing","texture":null,"provenance":{}}
		return super.resolve_asset(asset_id,expected_type,declared_path)

class RuleAin extends RefCounted:
	var blessing: int=50
	func export_state() -> Dictionary:return {"blessing":blessing}

class RuleWorld extends Node:
	var gold: int=600000
	var level: int=85
	var inventory: Dictionary={"다이아":30}
	var item_instances: Dictionary={}
	var ain_service:=RuleAin.new()
	func _find_catalog_item_record(_name: String) -> Dictionary:return {"slot":"currency"}

class RuleData extends RefCounted:
	var data: Dictionary={"declarations":{"OrimsTrailBuff":[{"BuffClassID":71672,"CurrencyID":1,"CurrencyCost":200000},{"BuffClassID":71682,"CurrencyID":1,"CurrencyCost":300000},{"BuffClassID":72362,"CurrencyID":4,"CurrencyCost":20}]}}
	func stage(_kind: String, id: int) -> Dictionary:
		return {"stage":{"ID":id,"IsHard":id>100},"place":{"attributes":[{"type":"MinLevel","row":{"Value":80}}]}} if id>0 else {}

func ck(ok: bool, note: String) -> bool:
	checks+=1
	if not ok:
		failures.append(note)
		printerr("ORIM_ENTRY_FAIL: ",note)
	return ok

func run() -> void:
	rules()
	if not DEF.not_installed():
		snapshot_user("user://")
		for full: String in user_files:
			if full.get_file().begins_with("twilight_v20_save"):DirAccess.remove_absolute(full)
		await main_flow()
		if is_instance_valid(w):
			if window!=null:hud._close_workspace()
			await process_frame
			window=null
			hud=null
			w.queue_free()
			for frame: int in 3:await process_frame
		restore_user("user://")
	print("ORIM_ENTRY_MAIN_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},ran,"오림의 흔적 entry page on actual Main")))
	quit(0 if failures.is_empty() else 1)

func rules() -> void:
	var play:=PLAY.new()
	var host:=RuleWorld.new()
	play.world=host
	play.rules=RuleData.new()
	ck(play.orim_entry_costs()=={174:10} and play.orim_entry_costs([71672,71682,72362])=={174:10,1:500000,4:20},"the fee and the chosen buffs add up by currency")
	ck(play.orim_entry_costs([1]).is_empty(),"an unknown buff is no payment")
	var paid: Dictionary=play._payments(play.orim_entry_costs([71672,71682,72362]))
	ck(paid.get("ok",false) and paid.gold==100000 and paid.ainhasad_state.blessing==40 and paid.inventory=={"다이아":10} and host.gold==600000 and host.inventory=={"다이아":30},"one change set for all three currencies, nothing taken yet: "+str(paid))
	host.gold=499999
	ck(not play._payments(play.orim_entry_costs([71672,71682])).get("ok",true),"one short part refuses the whole payment")
	var now: int=1790000000
	var open: Dictionary=play.orim_entry_status(FIRST_STAGE,now)
	ck(open=={"limit":1,"used":0,"left":1,"extra":0,"currency":174,"cost":10,"reason":""},"an unused day: "+str(open))
	# Entries of the former count per mode, made earlier the same day.
	var today: int=play.day(now)
	play.state.attempts={"normal:%d" % today:1,"hard:%d" % (today-1):1}
	var used: Dictionary=play.orim_entry_status(101,now)
	ck([used.left,used.limit,used.extra,used.reason]==[0,1,1,""],"a normal try used today is hard mode's too; one can be charged: "+str(used))
	play.state.attempts={"normal:%d" % today:1,"hard:%d" % today:1}
	used=play.orim_entry_status(FIRST_STAGE,now)
	ck([used.left,used.extra,used.reason]==[0,0,ENTRY.text(52002)],"both modes used today are the day's two tries: "+str(used))
	play.state.attempts={"orim:%d" % today:1,"orim_extra:%d" % today:1}
	ck(play.orim_entry_status(101,now).left==1 and play.orim_entry_status(101,now+86400).limit==1,"a charged try is there today and gone tomorrow")
	play.state.attempts["orim:%d" % today]=2
	ck(play.orim_entry_status(101,now).reason==ENTRY.text(52002),"then the day is used up")
	play.state.attempts={}
	host.level=79
	ck(play.orim_entry_status(101,now).reason==ENTRY.text(51992,"80"),"a low level says 51992")
	ck(play.orim_entry_status(0,now).is_empty(),"no stage, no quote")
	host.free()
	# The original draw of the 히든 캐릭터 card.
	ck(ENTRY.HIDDEN_AS_ONE_CARD,"four heroes and the drawn card (user decision 2026-12-24)")
	var model: Dictionary={"characters":[{"id":2,"probability":175},{"id":12,"probability":175},{"id":22,"probability":175},{"id":32,"probability":175},{"id":43,"probability":150},{"id":53,"probability":150}]}
	var rng:=RandomNumberGenerator.new()
	rng.seed=7
	var seen: Dictionary={}
	for i: int in 4000:
		var id: int=ENTRY.hero_of(model,ENTRY.DRAW_ID,rng)
		seen[id]=int(seen.get(id,0))+1
	ck(seen.size()==6 and absf(seen[2]/4000.0-0.175)<0.03 and absf(seen[43]/4000.0-0.15)<0.03 and ENTRY.hero_of(model,12,rng)==12,"the drawn card follows Probability: "+str(seen))
	ck(ENTRY.hero_of({},ENTRY.DRAW_ID,rng)==0,"no model, no hero")
	for untrue: String in ["2026","이벤트","서버 통합"]:ck(not ENTRY.notice(1).contains(untrue),"the notice leaves out "+untrue)
	ck(ENTRY.notice(1).split("\n").size()==4 and ENTRY.notice(1).contains("새로 고침 시, 정해진 확률에 따라 숨겨진 스킬") and ENTRY.text(52042)=="오림의 흔적에 도전하시겠습니까?","four rules and the client's question")
	ck(ENTRY.notice(1).contains("하루 기본 1회, 추가 1회 도전 가능하며"),"the client's own line about the tries")
	ck(DUNGEON.cost_text({174:10,1:500000,4:20})=="아인하사드 10 · 아데나 500,000 · 다이아 20" and DUNGEON.cost_text({174:10,1:5},{174:10})=="아데나 5","costs by name")

## --- Main -------------------------------------------------------------------------

func node_of(suffix: String) -> Node2D:
	var located: Dictionary=TREE.locate(window._scene,window.node_keys(),suffix)
	return located.player.source_nodes.get(located.offset) if located.get("ok",false) else null

func said(suffix: String) -> String:
	return text(node_of(suffix))

func pressed(suffix: String) -> bool:
	var node: Node2D=node_of(suffix)
	var area: Control=node.get_meta("source_button")._input_area if node!=null and node.has_meta("source_button") else null
	if not ck(is_instance_valid(area) and area.is_visible_in_tree(),"visible control "+suffix):return false
	await touch(centre(area))
	return true

## The original file on a picture node, "" while it shows none.
func picture_of(suffix: String) -> String:
	var node: Node2D=node_of(suffix)
	return str(node.get_meta("source523_original_asset")) if node!=null and node.visible and node.has_meta("source523_original_asset") else ""

func card_node(i: int, suffix: String) -> Node2D:
	var chooser: RefCounted=window._characters
	var located: Dictionary=chooser._locate(chooser._card_scenes[i],chooser._card_outs[i],suffix)
	return located.player.source_nodes[located.offset] if located.get("ok",false) else null

func card_point(i: int, suffix: String) -> Vector2:
	return centre(card_node(i,suffix).get_meta("source_button")._input_area)

func swipe(from: Vector2, by: Vector2) -> void:
	for step: int in 12:
		var event: InputEvent
		if step in [0,11]:
			event=InputEventScreenTouch.new()
			event.pressed=step==0
			event.position=from if step==0 else from+by
		else:
			event=InputEventScreenDrag.new()
			event.relative=by/10.0
			event.position=from+by*float(step)/10.0
		event.index=3
		root.push_input(event,true)
		await process_frame
	await process_frame

func settle(frames: int) -> void:
	for frame: int in frames:await process_frame

func dialog() -> Control:
	return hud.get_node("Root").get_node_or_null("TwilightConfirmation")

func open_page() -> bool:
	hud._open_source_dungeons("orim",0,"source_dungeons","던전")
	await settle(3)
	window=hud.original_main_ui_controller.dungeon_window()
	return ck(window!=null and window.is_open() and window.tab=="orim","the original 오림의 흔적 page")

func main_flow() -> void:
	root.size=Vector2i(2000,897)
	w=load("res://Main.tscn").instantiate()
	root.add_child(w)
	w.save_timer=-100000
	if not ck(QA.enter_game(w,"마법사"),"actual mage Main"):return
	await process_frame
	quiet_field()
	hud=w.hud
	if not is_instance_valid(hud.original_main_ui_controller):return
	await QA.wait_for_aden_source(self,w)
	# The World's clock refills 아인하사드 in town: the purse must stand still.
	w.set_process(false)
	w.level=85
	w.gold=1000000
	w.ain_service.blessing=50
	w.inventory["다이아"]=100
	if not ck(w._save_game(true)==OK,"a first save"):return
	if not await open_page():return
	ran=true
	await chapters()
	await heroes()
	await phone_pack()
	await prepare_and_enter()
	await used_up()

func chapters() -> void:
	ck(said(P+"Label_Notice")==ENTRY.notice(1) and node_of(P+"Label_Notice").is_visible_in_tree(),"the rules notice shows")
	ck(said(CHALLENGE+"/Nd_Normal/Text_Challenge")=="도전 (1/1)" and said(CHALLENGE+"/Nd_Normal/Text_Challenge_Num")=="10" and node_of(CHALLENGE+"/Nd_Normal/Sp_Icon_A0").is_visible_in_tree(),"the button: 아인하사드 picture, 10, 도전 (1/1)")
	ck(said(I+"Text_Reason").is_empty() and not node_of(CHALLENGE+"/Nd_Disable").visible,"nothing refuses")
	# 장 1's story is one line in the tables: it must not run under 도전.
	await pressed(P+"Nd_Chapter/Nd_ChapterStory/Btn_Story_Off")
	var told: String=said(P+"Nd_Chapter/Nd_ChapterStory/Nd_Story/Label_Story")
	ck(window.story_open and told.split("\n").size()==3 and told.replace("\n"," ")==str(w.dungeon_play.orim_chapter_story(1).text).strip_edges(),"the chapter story is broken into lines, whole: "+told)
	await settle(40)
	await capture("chapter_story")
	await pressed(P+"Nd_Chapter/Nd_ChapterStory/Btn_Story_On")
	ck(not window.story_open,"and closes")
	ck(picture_of(BG+"Sp_ChapterImg01").contains("Img_Orim_Chapter01.png"),"chapter 1's background: "+picture_of(BG+"Sp_ChapterImg01").left(200))
	await settle(60)
	await capture("ch01")
	for chapter: int in range(2,11):
		if not await pressed(P+"Nd_Chapter/Btn_NextChapter"):return
		ck(window._chapter()==chapter and picture_of(BG+"Sp_ChapterImg01").contains("Img_Orim_Chapter%02d.png" % (chapter-1)) and picture_of(BG+"Sp_ChapterImg02").contains("Img_Orim_Chapter%02d.png" % chapter),"chapter %d slides in over chapter %d" % [chapter,chapter-1])
		if chapter==2:await capture("ch02_slide")
		if chapter in [2,3,10]:
			await settle(40)
			await capture("ch%02d" % chapter)
	await pressed(P+"Nd_Chapter/Btn_BeforeChapter")
	ck(window._chapter()==9 and picture_of(BG+"Sp_ChapterImg01").contains("Chapter09") and picture_of(BG+"Sp_ChapterImg02").contains("Chapter10"),"이전 장 slides back")
	window.refresh()
	ck(picture_of(BG+"Sp_ChapterImg01").contains("Chapter09") and picture_of(BG+"Sp_ChapterImg02").is_empty(),"a rebuilt page rests on its chapter")
	for i: int in 8:await pressed(P+"Nd_Chapter/Btn_BeforeChapter")
	ck(window._chapter()==1,"back on chapter 1")

func heroes() -> void:
	await pressed(CHALLENGE)
	ck(dialog()==null and shown()==str(DEF.row("UITextData_Korean",51982).Description),"no hero: "+shown())
	if not await pressed(I+"Nd_CardInfo/Nd_CardOff/Panel_Card/Btn_Plus"):return
	var chooser: RefCounted=window._characters
	if not ck(chooser!=null and chooser.is_open() and chooser.cards.size()==5,"five cards in the original popup"):return
	ck(chooser.last_result.filled.pictures==20,"every card has its picture and skill picture on both sides: "+str(chooser.last_result))
	var names: Array=chooser.cards.map(func(card: Dictionary) -> String:return str(card.name))
	ck(names==["불의 카스파","땅의 발터자르","물의 메르키오르","바람의 세마",str(DEF.row("UIOrimsTrailCharacter",ENTRY.HIDDEN_ROW).Name)],"the original list that can be chosen: "+str(names))
	await settle(100)
	await capture("heroes")
	ck(chooser.chosen==0 and not yes_part("/Normal") and yes_part("/Disabled"),"확인 waits for a card")
	await touch(centre(area_of(chooser,HERO.YES)))
	ck(chooser.is_open() and window.hero==-1,"확인 without a card chooses nothing")
	await touch(card_point(1,"Btn_Normal"))
	ck(chooser.chosen==12 and card_node(1,"Btn_Select").visible and not card_node(1,"Btn_Normal").visible and yes_part("/Normal"),"a touch marks 발터자르")
	await touch(card_point(2,"Btn_Normal"))
	ck(chooser.chosen==22 and card_node(1,"Btn_Normal").visible and not card_node(1,"Btn_Select").visible,"another touch moves the mark")
	await settle(40)
	await capture("heroes_selected")
	await touch(card_point(0,"Panel_Orim/Btn_Story"))
	ck(chooser.story==2 and chooser.chosen==22,"카스파's story opens without choosing him")
	await settle(20)
	await capture("story")
	await swipe(Vector2(1000,520),Vector2(0,-200))
	ck(chooser.story_is_open(),"a drag on the story does not close it")
	evidence["story_scroll"]=[chooser._story_view.get("min"),chooser._story_view.get("value")]
	await back_key()
	ck(not chooser.story_is_open() and chooser.is_open() and window.is_open(),"back closes only the story")
	await touch(card_point(4,"Panel_Orim/Btn_Story"))
	ck(chooser.story==ENTRY.DRAW_ID,"the 히든 캐릭터 story")
	await settle(20)
	await capture("story_hidden")
	await swipe(Vector2(1000,520),Vector2(0,-400))
	await capture("story_hidden_end")
	ck(is_equal_approx(chooser._story_view.value,chooser._story_view.min),"the story scrolls to its end")
	await touch(Vector2(200,450))
	ck(not chooser.story_is_open() and chooser.is_open(),"a touch beside the story closes it")
	# The page under the popup rebuilds while it is open; the popup keeps the touches.
	window.refresh()
	await touch(card_point(4,"Btn_Normal"))
	ck(chooser.chosen==ENTRY.DRAW_ID and window.hero==-1 and card_node(4,"Btn_Select/Nd_Card/Sp_RandomMark").visible,"the drawn card marked over a rebuilt page")
	await back_key()
	ck(not chooser.is_open() and window.is_open() and window.hero==-1,"back leaves the popup without a hero")
	await pressed(I+"Nd_CardInfo/Nd_CardOff/Panel_Card/Btn_Plus")
	await touch(card_point(3,"Btn_Normal"))
	await press(chooser,HERO.YES)
	ck(not chooser.is_open() and window.hero==3 and said(CARD_ON+"Text_Card_Name")=="바람의 세마" and said(CARD_ON+"Text_SkillInfo")=="[윈드 커터]","확인 takes 세마 with the starting skill")
	ck(node_of(CARD_ON+"Text_Card_Name").get_meta("source_rgba").slice(0,3)==[0xa3,0xa3,0xa3] and picture_of(DUNGEON.P_HERO).contains("Img_Orim_Character04_Sema.png"),"the ColorID colour and the picture")
	await settle(20)
	await capture("hero_sema")
	await pressed(CARD_ON+"Panel_Card/Btn_Clear")
	ck(chooser.is_open() and chooser.chosen==32,"the card's arrow opens the popup on the same hero")
	await press(chooser,"Nd_OrimCharacter/Btn_Cancel")
	ck(not chooser.is_open() and window.hero==3,"취소 keeps the hero")

func yes_part(part: String) -> bool:
	var chooser: RefCounted=window._characters
	var located: Dictionary=chooser._locate(chooser._scene,chooser._out,HERO.YES+part)
	return located.player.source_nodes[located.offset].visible

## The published phone pack: chapters 1 and 2 and 카스파 only.
func phone_pack() -> void:
	var installed: RefCounted=IMAGES._pack
	var phone:=PhoneImages.new()
	phone.like(installed)
	for i: int in range(3,11):phone.missing.append("Img_Orim_Chapter%02d.png" % i)
	for file: String in ["Img_Orim_Character02_Balthazar.png","Img_Orim_Character03_Melchior.png","Img_Orim_Character04_Sema.png","Img_Orim_Character05_Random.png"]:phone.missing.append(file)
	IMAGES._pack=phone
	window.refresh()
	ck(window.last_result.get("ok",false) and picture_of(DUNGEON.P_HERO).is_empty() and said(CARD_ON+"Text_Card_Name")=="바람의 세마","only the missing picture stays out")
	await pressed(P+"Nd_Chapter/Btn_NextChapter")
	await pressed(P+"Nd_Chapter/Btn_NextChapter")
	ck(window._chapter()==3 and picture_of(BG+"Sp_ChapterImg01").contains("Chapter02") and picture_of(BG+"Sp_ChapterImg02").is_empty(),"chapter 3 opens without a background")
	await settle(40)
	await capture("phone_ch03")
	await pressed(CARD_ON+"Panel_Card/Btn_Clear")
	ck(window._characters.is_open() and window._characters.last_result.filled.pictures==12,"카스파's picture and every skill picture: "+str(window._characters.last_result.filled))
	await settle(100)
	await capture("phone_heroes")
	await press(window._characters,"Nd_OrimCharacter/Btn_Cancel")
	# Without those three too, the main UI atlases still hold them.
	for file: String in ["Img_Orim_Chapter01.png","Img_Orim_Chapter02.png","Img_Orim_Character01_Kaspa.png"]:phone.missing.append(file)
	await pressed(P+"Nd_Chapter/Btn_BeforeChapter")
	ck(picture_of(BG+"Sp_ChapterImg01").contains("Atlas_Orim_Traces1"),"chapter 2 from the main UI atlas: "+picture_of(BG+"Sp_ChapterImg01").left(160))
	await settle(40)
	await capture("phone_ch02_atlas")
	await pressed(P+"Nd_Chapter/Btn_BeforeChapter")
	IMAGES._pack=installed
	window.refresh()

func buff_press(i: int) -> void:
	var content: Node2D=window._list_content(window._scene,window.node_keys(),I+"Nd_Info/Nd_Buff/ListView")
	for node: Node in content.get_child(i).find_children("*","Node2D",true,false):
		if not node.has_meta("source_button"):continue
		var area: Control=node.get_meta("source_button")._input_area
		if is_instance_valid(area) and area.is_visible_in_tree():
			await touch(centre(area))
			return
	ck(false,"buff cell %d has a button" % i)

func purse() -> Array:
	return [w.gold,w.ain_service.blessing,int(w.inventory.get("다이아",0)),FileAccess.get_sha256(w.save_path())]

## Until the loading cover is gone and the run is (or is no longer) active.
func travel(running: bool) -> void:
	for frame: int in 1800:
		await process_frame
		if w.dungeon_play.state.active.is_empty()!=running and get_first_node_in_group(LOADING.GROUP)==null:break
	await settle(5)

## A run given up shows the original result screen first.
func leave_result() -> void:
	var controller: Node=hud.original_main_ui_controller
	for frame: int in 1800:
		await process_frame
		# The world stands still in this test.
		w.dungeon_play.frame(0.0)
		if controller.orim_result_is_open() and controller._orim_result_window.can_go_on():break
	ck(controller.orim_result_is_open() and not controller._orim_result_window.result.success,"the run given up is shown as failed")
	await touch(Vector2(200,600))
	await settle(3)
	ck(not controller.orim_result_is_open(),"a touch closes it")

func prepare_and_enter() -> void:
	var start: Array=purse()
	await buff_press(0)
	await buff_press(1)
	ck(shown().contains("아데나 300,000"),"a chosen buff names its price: "+shown())
	await buff_press(3)
	await buff_press(1)
	ck(window.prepared==([71672,72362] as Array[int]) and purse()==start,"choosing and leaving out buffs pays nothing: "+str(window.prepared))
	await settle(20)
	await capture("prepared")
	await pressed(CHALLENGE)
	var box: Control=dialog()
	if not ck(box!=null,"the confirmation"):return
	await capture("confirm")
	var asked: String="\n".join(box._pages)
	ck(box._pages.size()==1 and asked.begins_with("오림의 흔적에 도전하시겠습니까?") and asked.contains("아인하사드 10") and asked.contains("아데나 200,000") and asked.contains("다이아 20") and asked.contains("바람의 세마"),"one box with the client's question and the whole price: "+asked)
	await touch(centre(box.cancel_button))
	ck(dialog()==null and purse()==start and window.is_open() and window.prepared.size()==2,"취소 pays nothing and keeps the choice")
	var play: RefCounted=w.dungeon_play
	# A part that cannot be paid refuses the whole entry.
	w.gold=100
	var short: Dictionary=play.begin("orim",FIRST_STAGE,-1,32,[71672])
	ck(not short.ok and w.ain_service.blessing==50 and play.state.active.is_empty() and play.state.attempts.is_empty(),"a missing buff price refuses the entry whole: "+str([short,w.ain_service.blessing,play.state.active.size(),play.state.attempts]))
	w.gold=start[0]
	await pressed(CHALLENGE)
	await touch(centre(dialog().confirm_button))
	await travel(true)
	# 사용자 결정 2026-12-24: a dungeon entry is one 일간 "파티 던전 성공" (2918) and
	# no other mission; the refused entry above was none.
	ck([w.routines.progress(2918),w.routines.progress(2998),w.routines.progress(3108)]==[1,0,0] and w.routines.receivable(2918),"the entry achieves the daily party dungeon mission only")
	ck(w.routines.contract().by_type[4].size()==7 and w.routines.contract().by_type[4].all(func(id: int) -> bool:return (w.routines.mission(id).reasons as Array).is_empty()),"all seven daily missions can be achieved")
	var run: Dictionary=play.state.active
	if not ck(run.get("kind","")=="orim" and int(run.get("orim",{}).get("character",0))==32 and int(run.get("stage_id",0))==FIRST_STAGE,"the run started: "+shown()):return
	ck(w.gold==start[0]-200000 and w.ain_service.blessing==start[1]-10 and int(w.inventory["다이아"])==start[2]-20,"the fee and both buffs are paid once: "+str(purse()))
	ck(run.buffs=={"71672":true,"72362":true} and play.modifier("move_speed")>0.0 and window.prepared.is_empty(),"the run has its buffs from the start")
	var saved: Variant=JSON.parse_string(FileAccess.get_file_as_string(w.save_path()))
	ck(saved is Dictionary and saved.source_dungeon_play.active.buffs=={"71672":true,"72362":true} and int(saved.gold)==w.gold and int(saved.ainhasad_state.blessing)==40 and int(saved.inventory["다이아"])==80 and saved.source_dungeon_play.attempts.values()==[1.0],"one save holds the entry, the buffs and the payment")
	# A run the build before this one saved has no chosen buffs.
	var old: Dictionary=saved.source_dungeon_play.duplicate(true)
	old.active.buffs={}
	ck(play.valid(old).is_empty(),"an active run of the earlier build is still valid: "+play.valid(old))
	# Inside the run the page buys at once, as before.
	if not await open_page():return
	await buff_press(1)
	ck(play.state.active.buffs.has("71682") and w.gold==start[0]-500000,"inside a run a buff is bought at once: "+shown())
	ck(said(CHALLENGE+"/Nd_Normal/Text_Challenge")=="도전 종료" and not node_of(CHALLENGE+"/Nd_Normal/Text_Challenge_Num").visible,"the button ends the run")
	await pressed(CHALLENGE)
	box=dialog()
	if not ck(box!=null and "\n".join(box._pages)=="오림의 흔적 진행을 포기하시겠습니까?","the client's give-up question"):return
	await capture("give_up")
	await touch(centre(box.confirm_button))
	await travel(false)
	ck(play.state.active.is_empty(),"the run is over")
	await leave_result()

## The free try is used: one more is charged after a question, for either mode,
## and entered with the drawn card. Then the day is used up.
func used_up() -> void:
	if not window.is_open() and not await open_page():return
	window.refresh()
	var play: RefCounted=w.dungeon_play
	var reason: String=str(DEF.row("UITextData_Korean",52002).Description)
	var gems: int=int(w.inventory["다이아"])
	ck(said(CHALLENGE+"/Nd_Normal/Text_Challenge")=="도전 (0/1)" and said(I+"Text_Reason").is_empty() and not node_of(CHALLENGE+"/Nd_Normal/Text_Challenge_Num").visible,"no free try left, one can be charged")
	await pressed(CHALLENGE)
	var box: Control=dialog()
	if not ck(box!=null,"the charge asks first"):return
	var asked: String="\n".join(box._pages)
	ck(asked.begins_with(str(DEF.row("UITextData_Korean",52052).Description)) and asked.contains("다이아 50"),"the client's question and the price: "+asked)
	await capture("charge")
	await touch(centre(box.cancel_button))
	ck(int(w.inventory["다이아"])==gems and play.orim_entry_status(FIRST_STAGE).left==0,"취소 charges nothing")
	w.inventory["다이아"]=49
	await pressed(CHALLENGE)
	await touch(centre(dialog().confirm_button))
	await settle(5)
	ck(int(w.inventory["다이아"])==49 and play.orim_entry_status(FIRST_STAGE).left==0,"too few 다이아 charge nothing: "+shown())
	w.inventory["다이아"]=gems
	await pressed(CHALLENGE)
	await touch(centre(dialog().confirm_button))
	await settle(5)
	var saved: Variant=JSON.parse_string(FileAccess.get_file_as_string(w.save_path()))
	ck(int(w.inventory["다이아"])==gems-50 and int(saved.inventory["다이아"])==gems-50 and int(saved.source_dungeon_play.attempts.get("orim_extra:%d" % play.day(int(Time.get_unix_time_from_system())),0))==1,"50 다이아 and the try in one save")
	ck(said(CHALLENGE+"/Nd_Normal/Text_Challenge")=="도전 (1/2)" and not play.buy_orim_try().ok,"one try again, no second charge")
	await pressed(I+"Nd_CheckBox/Btn_Off")
	ck(window.hard and said(HARD+"/Nd_Normal/Text_Challenge")=="도전 (1/2)","하드 모드 shares it")
	await settle(60)
	await capture("hard")
	window.hero=4
	window.refresh()
	await pressed(HARD)
	await touch(centre(dialog().confirm_button))
	await travel(true)
	ck(int(play.state.active.get("orim",{}).get("character",0)) in [2,12,22,32,43,53] and play.state.active.get("status","")=="active","the drawn card starts one of the six: "+str(play.state.active.get("orim",{}).get("character")))
	if not await open_page():return
	await pressed(HARD if window.hard else CHALLENGE)
	await touch(centre(dialog().confirm_button))
	await travel(false)
	await leave_result()
	if not window.is_open() and not await open_page():return
	if window.hard:await pressed(I+"Nd_CheckBox/Btn_On")
	window.refresh()
	ck(node_of(CHALLENGE+"/Nd_Disable").is_visible_in_tree() and not node_of(CHALLENGE+"/Nd_Normal").visible and said(CHALLENGE+"/Nd_Disable/Text_Dis")=="도전 불가" and said(I+"Text_Reason")==reason,"used up: 도전 불가 and "+said(I+"Text_Reason"))
	await settle(60)
	await capture("used_up")
	hud.message_label.text=""
	await pressed(CHALLENGE)
	ck(dialog()==null and shown()==reason,"a touch repeats the reason: "+shown())
	var again: Dictionary=w.dungeon_play.begin("orim",FIRST_STAGE,-1,2)
	ck(not again.ok and again.reason==reason,"begin says the same")
	play.state.attempts.clear()
	w.level=60
	window.refresh()
	ck(said(I+"Text_Reason")=="레벨 80 이상의 캐릭터만 입장 가능합니다.","a low level names the client's sentence")
	w.level=85
