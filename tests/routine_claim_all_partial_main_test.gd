extends SceneTree
## 일과 미션 모두 받기 pays every mission it can (user decision 2026-12-23):
## the original 퀘스트 window's 미션 tab on actual Main with the pack.
## Three real 일간 missions are receivable; one of them cannot be saved. The
## batch claim is refused; each mission is then received on its own: the two
## others pay once, the refused one stays open with its reason, a second
## 모두 받기 pays nothing, and once its save works it pays once.
## Fixtures (not original values): the three missions' progress set to their
## goal; the save of one mission's claim fails (an injected writer error).
## 2998 and 3108 are PartyDungeonComplete missions, not counted; the daily 2918
## counts any dungeon entry (user decision 2026-12-24) but the supplier refuses
## its own reward (TestItem 113882 드래곤의 사파이어), so the three are the
## others and the refusal is the claim's own save failure. Then a dungeon entry
## completes all seven: 일간 미션 달성 7/7 pays its blessing once, 2918 keeps
## its reward. Headless: the 모두 받기 button's activation;
## with a display, a tap on it.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const SRC=preload("res://scripts/routine523/routine523_source.gd")
const SAVE_WRITER=preload("res://scripts/skills/save_writer.gd")
const SAVE_JSON=preload("res://scripts/save/save_json.gd")
const TYPE: int=4
const PARTY_DUNGEON: int=2918
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var world: Node
var hud: Node
var refused_id: int=0
var writes: int=0
var refused_writes: int=0

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ROUTINE_CLAIM_ALL_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int=6) -> void:
	for i: int in count:await process_frame

func writer(path: String, data: Dictionary) -> Error:
	var claimed: Variant=data.get("routine523",{}).get("claimed",{})
	if refused_id>0 and claimed is Dictionary and (claimed as Dictionary).has(str(refused_id)):
		refused_writes+=1
		return ERR_CANT_CREATE
	writes+=1
	return SAVE_WRITER.write_text(path,SAVE_JSON.stringify(data))

func claim_button(node: Node) -> Object:
	if node.has_meta("source_button"):
		var source: Variant=node.get_meta("source_button")
		if is_instance_valid(source) and source._activation.is_valid() and str(source._activation.get_method())=="_claim_all":return source
	for child: Node in node.get_children():
		var found: Object=claim_button(child)
		if found!=null:return found
	return null

func press_claim_all() -> Dictionary:
	var page: RefCounted=hud.original_main_ui_controller._quest_window._routine_page
	var source: Object=claim_button(hud)
	if not check(source!=null,"모두 받기 is on the 미션 tab"):return {}
	if DisplayServer.get_name()=="headless":source._activation.call()
	else:
		var area: Control=source._input_area
		var at: Vector2=area.get_global_transform_with_canvas()*(area.size*.5)
		for down: bool in [true,false]:
			var event:=InputEventScreenTouch.new();event.index=0;event.pressed=down;event.position=at
			root.push_input(event,true)
			await process_frame
	await frames(8)
	return page.last_claim.duplicate(true)

func main() -> void:
	var routines: Object=world.routines
	if not check(routines.available(),"the original routine tables"):return
	routines.advance()
	var candidates: Array=[]
	for id: int in routines.contract().get("by_type",{}).get(TYPE,[]):
		var m: Dictionary=routines.mission(id)
		if (m.reasons as Array).is_empty() and int(m.type)!=SRC.COMPLETE_TYPE and not routines.claimed(id) and m.has("goal") and id!=PARTY_DUNGEON:candidates.append(id)
	evidence["daily_offered"]=candidates.size()
	if not check(candidates.size()>=3,"three offered 일간 missions: %d" % candidates.size()):return
	var picked: Array=candidates.slice(0,3)
	for id: int in picked:routines.state.progress[str(id)]=int(routines.mission(id).goal.amount)
	check(picked.all(func(id: int) -> bool:return routines.receivable(id)),"the three missions are receivable")
	refused_id=int(picked[1])
	world.equipment_collections.test_save_writer=Callable(self,"writer")
	# Open the original 퀘스트 window on its 미션 tab (일간).
	var controller: Object=hud.original_main_ui_controller
	if not check(controller.can_open_board_mission() and controller._quest_window.prepare_board_mission(TYPE),"the 미션 tab can open"):return
	hud.open_quests()
	await frames(12)
	if not check(controller.quest_window_is_open(),"the original 퀘스트 window is open"):return
	var bag: Dictionary=world.inventory.duplicate(true)
	var result: Dictionary=await press_claim_all()
	var others: Array=[picked[0],picked[2]]
	evidence["first"]={"result":result,"writes":writes,"refused_writes":refused_writes,"message":str(hud.message_label.text)}
	check(result.get("ok",false) and Array(result.get("claimed",[]))==others,"the two others are received: "+str(result))
	check(others.all(func(id: int) -> bool:return routines.claimed(id)) and not routines.claimed(refused_id) and routines.receivable(refused_id),"the refused mission stays open")
	var kept: Array=result.get("kept",[])
	check(kept.size()==1 and int(kept[0].id)==refused_id and str(kept[0].error).contains("저장 실패"),"the refused mission keeps its reason: "+str(kept))
	check(str(hud.message_label.text).contains("2건 수령") and str(hud.message_label.text).contains("1건 보존"),"the notice says what was received and what was kept: "+str(hud.message_label.text))
	check(world.inventory!=bag or not routines.mission(int(others[0])).rewards.is_empty(),"the received missions changed the bag")
	# One save per received mission; the refused batch and mission wrote nothing.
	check(writes==2 and refused_writes==2,"two saves for two received missions (refused: batch + one): %d/%d" % [writes,refused_writes])
	var after: Dictionary=world.inventory.duplicate(true)
	var state: Dictionary=routines.state.duplicate(true)
	var second: Dictionary=await press_claim_all()
	check(not second.get("ok",true) and world.inventory==after and routines.state.claimed==state.claimed,"a second 모두 받기 pays nothing: "+str(second))
	refused_id=0
	var third: Dictionary=await press_claim_all()
	check(third.get("ok",false) and routines.claimed(int(picked[1])) and not routines.receivable(int(picked[1])),"once its save works the kept mission pays once: "+str(third))
	var settled: Dictionary=world.inventory.duplicate(true)
	var fourth: Dictionary=await press_claim_all()
	check(not fourth.get("ok",true) and world.inventory==settled,"nothing is paid twice: "+str(fourth))
	world.equipment_collections.test_save_writer=Callable()
	all_seven(routines)

func all_seven(routines: Object) -> void:
	var complete: int=int(routines.contract().complete_by_type[TYPE])
	var daily: Array=routines.contract().by_type[TYPE]
	for id: int in daily:
		if id!=PARTY_DUNGEON and not routines.claimed(id):routines.state.progress[str(id)]=int(routines.mission(id).goal.amount)
	check(daily.size()==7 and routines.progress(complete)==6 and not routines.receivable(complete),"six of seven without a dungeon entry")
	routines.record("dungeon_enter",{"amount":1})
	var before: int=int(world.ain_service.blessing)
	check(routines.progress(complete)==7 and routines.receivable(complete),"a dungeon entry makes 일간 미션 달성 7/7")
	var paid: Dictionary=routines.claim(complete)
	check(paid.get("ok",false) and int(paid.blessing)==300 and int(world.ain_service.blessing)==before+300 and not routines.claim(complete).get("ok",true),"it pays the table's 300 blessing once: "+str(paid))
	var kept: Dictionary=routines.claim(PARTY_DUNGEON)
	check(not kept.get("ok",true) and routines.receivable(PARTY_DUNGEON),"the party dungeon mission's own reward stays kept: "+str(kept))

func finish(ran: bool) -> void:
	print("ROUTINE_CLAIM_ALL_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":ran,"evidence":evidence},ran,"the original 미션 tab 모두 받기 on actual Main")))
	if is_instance_valid(world):world.queue_free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	if not check(QA.enter_game(world),"actual Main entry"):
		await finish(false)
		return
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	hud=world.hud
	await frames(20)
	if not is_instance_valid(hud.original_main_ui_controller) or not world.routines.available():
		await finish(false)
		return
	await main()
	await finish(true)
