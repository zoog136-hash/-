extends SceneTree
## 복수 이동 of the PVP북 (ai_users/pvp_revenge.gd) on actual Main at 2000x897
## with real touches: the question, 취소, the paid move next to the opponent for
## 10, 20 and 30 다이아, the refused fourth try, the 12-hour edge, a clock set
## back, every refusal without a cost, a failed write, two taps at once, an
## opponent who is not on the field, and the written save after a real restart.
## Without the original pack: the count and the time of the records only.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const STATE=preload("res://scripts/ai_users/ai_user_state.gd")
const REVENGE=preload("res://scripts/ai_users/pvp_revenge.gd")
const BOOK=preload("res://scripts/ui/original_ui/source_main_pvp_book_window.gd")
const ROWS=preload("res://scripts/resources/current523_definition_rows.gd")
const LOADING=preload("res://scripts/boot/dungeon_loading.gd")
const OPTIONS=preload("res://scripts/maps/current523_aden_play_options.gd")
const ACCOUNT=preload("res://scripts/characters/account_store.gd")
const BASE=1797973200
const HOURS=43200
const GEM="다이아"
var checks: int=0
var failures: Array[String]=[]
var world: Node
var service: Object
var state: Object
var window: Object
## The files as they are when the game is closed right after the written save:
## {"save","options" (still the old place),"cell","gems","id","at"}.
var _closed: Dictionary={}
var _save_file: String=""
var _save_before: PackedByteArray=[]

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("PVP_REVENGE_FAIL: ",label)
	return ok

func _initialize() -> void:
	_run.call_deferred()

func frames(count: int=4) -> void:
	for i: int in range(count):await process_frame

func _touch(at: Vector2, pressed: bool) -> void:
	var event:=InputEventScreenTouch.new()
	event.position=at
	event.pressed=pressed
	root.push_input(event,true)

func _tap_at(at: Vector2) -> void:
	_touch(at,true)
	await process_frame
	_touch(at,false)
	await frames()

func _middle(area: Control) -> Vector2:
	return area.get_global_transform_with_canvas()*(area.size*0.5)

func _node(scene: Node2D, out: Dictionary, path: String) -> Node2D:
	var located: Dictionary=window._locate(scene,out,path)
	return located.player.source_nodes.get(located.offset) if located.get("ok",false) else null

func _shot(name: String) -> void:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--dir="):
			await frames(12)
			await RenderingServer.frame_post_draw
			var picture: Image=root.get_texture().get_image()
			picture.convert(Image.FORMAT_RGB8)
			picture.save_png(value.trim_prefix("--dir=").path_join(name+".png"))

func _records() -> void:
	var book=STATE.new()
	var rng:=RandomNumberGenerator.new()
	rng.seed=3
	var who: Dictionary=book.create_member(60,rng)
	book.now_override=BASE
	book.on_kill(who.id,STATE.PLAYER,60)
	book.now_override=BASE+600
	book.on_kill(who.id,STATE.PLAYER,60)
	check(book.revenge_targets().map(func(row: Dictionary) -> Array:return [row.at,row.used,row.limit])==[[BASE+600,0,3],[BASE,0,3]],"each death is its own record, newest first: "+str(book.revenge_targets()))
	check(STATE.revenge_costs()==[10,20,30],"10, 20, 30")
	var plain: String=JSON.stringify(book.export_state())
	check(not plain.contains(STATE.REVENGE_USED),"an unused record is saved as before")
	STATE.set_revenge_used(book.revenge_record(who.id,BASE),2)
	check(book.revenge_targets()[0].used==0 and book.revenge_targets()[1].used==2,"the count belongs to one record")
	var saved: Dictionary=JSON.parse_string(JSON.stringify(book.export_state()))
	for damaged: Array in [[2,2],[2.0,2],["1",1],[-4,0],[99,3],[null,0],[[1],0],["x",0],[{},0]]:
		saved.pvp_book[0][STATE.REVENGE_USED]=damaged[0]
		var loaded=STATE.new()
		loaded.now_override=BASE+700
		loaded.import_state(saved)
		var row: Dictionary=loaded.revenge_targets()[1]
		check(row.used==damaged[1] and row.at==BASE and loaded.state.pvp_book.size()==2,"saved count %s is read as %d" % [str(damaged[0]),damaged[1]])
	var old=STATE.new()
	old.now_override=BASE+700
	old.import_state(JSON.parse_string(plain))
	check(old.revenge_targets().size()==2 and old.revenge_targets()[1].used==0,"an old save opens with unused records")
	for edge: Array in [[BASE+HOURS-1,true],[BASE+HOURS,false],[BASE-1,false],[BASE,true]]:
		book.now_override=edge[0]
		check(not book.revenge_record(who.id,BASE).is_empty()==edge[1],"the record at %+d s" % (edge[0]-BASE))
	book.now_override=BASE+600+HOURS
	check(book.revenge_targets().is_empty() and book.pvp_records().size()==2,"after 12 hours the row goes, the 기록 stays")

## A cold place is prepared first (travel_map_point): until the move has ended.
func _settle() -> void:
	await frames(4)
	var from: int=Time.get_ticks_msec()
	while service.revenge._busy and Time.get_ticks_msec()-from<60000:await process_frame
	await frames(4)

## --- On Main ---------------------------------------------------------------------

func _gems() -> int:
	return int(world.inventory.get(GEM,0))

func _sha() -> String:
	return FileAccess.get_sha256(world.save_path())

func _box() -> Control:
	for child: Node in world.hud.get_node("Root").get_children():
		if child.name=="TwilightConfirmation" and not child.is_queued_for_deletion():return child
	return null

func _body() -> String:
	return "\n".join(_box()._body_label.source_lines) if _box()!=null else ""

## The mounted 복수 row of the death at `at`.
func _row(at: int) -> Node2D:
	for key: String in window._scrolls:
		if key.contains("PVPBook_Tab_Revenge"):
			for node: Node2D in window._scrolls[key].mounted.values():
				if int(node.get_meta("pvp_book_row").target.entry.at)==at:return node
	return null

func _button(at: int) -> Object:
	var row: Node2D=_row(at)
	return _node(row,row.get_meta("pvp_book_row").out,"Panel/Btn_Revenge").get_meta("source_button") if row!=null else null

func _title(at: int) -> String:
	return "\n".join(_button(at)._title.source_lines) if _button(at)!=null else ""

func _tap_row(at: int) -> void:
	world.hud.message_label.text=""
	await _tap_at(_middle(_button(at)._input_area))

func _said() -> String:
	return str(world.hud.message_label.text)

## A quiet field: nobody walks or strikes between two touches. The second of two
## quick taps on 확인 reaches the ground when the move was ready at once and its
## window is gone: the player would still walk there during the next checks.
func _still() -> void:
	world.player.clear_click_path()
	world.monsters_root.process_mode=Node.PROCESS_MODE_DISABLED
	world.hp=world._effective_max_hp()

## A place of the field where a 복수 may lead (기란 콜로세움 beside the start
## village holds every teleport).
func _spot(near: Vector2) -> Vector2:
	for reach: float in [900.0,1500.0,4000.0]:
		for i: int in range(10):
			var at: Vector2=service.field_point(near,300.0,reach)
			if at.is_finite() and service.revenge._open(at,REVENGE.COME_BANS) and service.revenge._beside(at).is_finite():return at
	return Vector2.INF

func _place(id: String, near: Vector2) -> Variant:
	var at: Vector2=_spot(near)
	return service.spawn_member(id,at,at) if at.is_finite() else null

func _all() -> Array:
	return [world.player.global_position,_gems(),state.revenge_targets().map(func(row: Dictionary) -> int:return row.used),_sha(),world.gold]

func _book(id: String) -> int:
	state.now_override+=400
	state.on_kill(id,STATE.PLAYER,60)
	window._tick()
	return state.now()

func _setup() -> void:
	service=world.ai_users
	state=service.state
	world.rng.seed=11
	service.clear_actors()
	state.reset()
	var rng:=RandomNumberGenerator.new()
	rng.seed=5
	for i: int in range(24):state.create_member(60,rng)
	for id: String in state.state.roster:state.state.roster[id].clan=""
	state.now_override=BASE
	world.level=60
	world.inventory[GEM]=1000
	service._populate_pending=false
	service._populated=true
	service.respawn_clock=-1000000.0
	# No clan step: the player has no clan, so it would end the test's membership.
	service._society_clock=1000000.0
	_still()

## Opens the PVP북 on its 복수 요청 tab.
func _open_tab() -> bool:
	world.hud.open_pvp_book()
	await frames()
	window=world.hud.original_main_ui_controller.feature_window("pvp_book")
	if not check(window!=null and window.is_open(),"the PVP북 opens"):return false
	var tab: Node2D=_node(window._scene,window._out,BOOK.A+"Nd_TabMenu/Btn_PvpHelp_Off")
	await _tap_at(_middle(tab.get_meta("source_button")._input_area))
	return check(window.tab=="revenge","the 복수 요청 tab")

## On arrival the player sees the field and his opponent, like after every other
## teleport window; the count is in the row when the book is opened again.
func _arrived(at: int, used: int) -> bool:
	check(not window.is_open() and world.hud.workspace.visible==false,"the PVP북 closes on arrival")
	check(_said()=="텔레포트에 성공했습니다.","the notice: "+_said())
	if window.is_open():return false
	if used==1:await _shot("3_arrived")
	return await _open_tab() and check(_title(at)=="복수 %d/3" % used,"the row shows the count: "+_title(at))

func _moves() -> void:
	var ids: Array=state.state.roster.keys()
	var id: String=ids[0]
	var actor: Variant=_place(id,world.player.global_position)
	if not check(actor!=null,"the killer stands on the field"):return
	state.on_kill(id,STATE.PLAYER,60)
	var at: int=state.now()
	state.now_override+=60
	check(world._save_game_durable(true)==OK,"a save to compare with")
	if not await _open_tab():return
	if not check(_row(at)!=null,"the death is on the 복수 요청 tab"):return
	check(_title(at)=="복수 0/3","an unused record: "+_title(at))
	await _shot("1_tab")
	var name: String=str(state.member(id).name)
	var before: Array=_all()
	await _tap_row(at)
	if not check(_box()!=null,"복수 asks first: "+_said()):return
	check(_body()=="[%s]의 주변으로 이동하시겠습니까?\n비용 : 다이아 10\n복수 횟수 0 / 3" % name,"the question, the name, the cost: "+_body())
	await _shot("2_question")
	await _tap_at(_middle(_box().cancel_button))
	check(_box()==null and _all()==before,"취소 changes nothing")
	for used: int in range(3):
		if used>0:
			actor.global_position=_spot(actor.global_position)
			if not check(actor.global_position.is_finite(),"another place for him"):return
		var gems: int=_gems()
		await _tap_row(at)
		if not check(_box()!=null and _body().contains("다이아 %d\n복수 횟수 %d / 3" % [[10,20,30][used],used]),"question %d: %s" % [used+1,_body()+_said()]):return
		await _tap_at(_middle(_box().confirm_button))
		await _settle()
		var gap: float=world.player.global_position.distance_to(actor.global_position)
		check(_gems()==gems-[10,20,30][used] and gap<140.0 and gap>20.0,"use %d: paid %d, %.0f from him" % [used+1,gems-_gems(),gap])
		check(world.field_map.line_clear(world.player.global_position,actor.global_position),"with a straight way to him")
		var saved: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
		var cell: Array=world.orim_current_land().cell
		var cursor: Array=saved.character_source_cursor.source_position
		check(int(saved.inventory.get(GEM,0))==_gems() and int(saved.ai_users.pvp_book[-1].get(STATE.REVENGE_USED,0))==used+1 and int(cursor[0])==cell[0] and int(cursor[1])==cell[1],"price, count and place are in the one written save: "+str([saved.inventory.get(GEM),cursor,cell]))
		_still()
		if not await _arrived(at,used+1):return
		if used==0:await _shot("3_used")
	before=_all()
	await _tap_row(at)
	check(_box()==null and _said()==REVENGE.words(REVENGE.REFUSED) and _all()==before,"the fourth try is refused: "+_said())
	await _shot("4_fourth")
	# Two taps at once ask once; two on 확인 pay once.
	var scene: Node=window._scene
	at=_book(id)
	actor.global_position=_spot(actor.global_position)
	check(window._scene==scene and _title(at)=="복수 0/3","a new death has its own count in the mounted list")
	var spot: Vector2=_middle(_button(at)._input_area)
	for i: int in range(2):
		_touch(spot,true)
		_touch(spot,false)
	await frames()
	var boxes: Array=world.hud.get_node("Root").get_children().filter(func(node: Node) -> bool:return node.has_method("dismiss") and not node.is_queued_for_deletion())
	check(boxes.size()==1,"two taps open one question: "+str(boxes.size()))
	var gems: int=_gems()
	if _box()!=null:
		spot=_middle(_box().confirm_button)
		for i: int in range(2):
			_touch(spot,true)
			_touch(spot,false)
		await _settle()
	check(_gems()==gems-10 and state.revenge_used(state.revenge_record(id,at))==1,"two taps on 확인 pay once: %d" % (gems-_gems()))
	if _box()!=null:_box().dismiss()
	_still()
	await _arrived(at,1)

## A refusal says `words` and changes nothing; what differs is named.
func _kept(before: Array, words: String, label: String) -> void:
	check(_said()==words,"%s says why: %s" % [label,_said()])
	var now: Array=_all()
	for i: int in range(before.size()):
		check(now[i]==before[i],"%s keeps the %s: %s -> %s (%d ms)" % [label,["place","다이아","used counts","save file","adena"][i],str(before[i]),str(now[i]),Time.get_ticks_msec()])

## One refusal: at the tap, and again when it comes true behind the question.
func _refused(label: String, at: int, words: String, make: Callable, undo: Callable, late: bool=true, early: bool=true) -> void:
	await frames(1)
	var before: Array=[]
	if early:
		make.call()
		before=_all()
		await _tap_row(at)
		check(_box()==null,label+" asks nothing")
		_kept(before,words,label)
		if _box()!=null:_box().dismiss()
		undo.call()
	if not late:return
	await _tap_row(at)
	if not check(_box()!=null,label+", then possible again: "+_said()):return
	make.call()
	before=_all()
	world.hud.message_label.text=""
	await _tap_at(_middle(_box().confirm_button))
	await _settle()
	_kept(before,words,label+" behind the question")
	undo.call()

func _refusals() -> void:
	var id: String=state.state.roster.keys()[0]
	var at: int=_book(id)
	var actor: Variant=service.actors[id]
	var w: Node=world
	var no: String=REVENGE.words(REVENGE.REFUSED)
	var away: String=REVENGE.words(REVENGE.AWAY)
	for entry: Array in [REVENGE.REFUSED,REVENGE.RESTRICTED,REVENGE.AWAY,REVENGE.NO_GEMS,REVENGE.UNREACHABLE,REVENGE.SAME_CLAN,REVENGE.BUSY,REVENGE.FAILED,REVENGE.ARRIVED]:
		check(str(ROWS.row(REVENGE.ERRORS,entry[0]).get("Description","")).replace("\r\n","\n")==entry[1],"the original text %d" % entry[0])
	await _refused("9 다이아",at,REVENGE.words(REVENGE.NO_GEMS),func() -> void:w.inventory[GEM]=9,func() -> void:w.inventory[GEM]=1000)
	await _refused("no 다이아",at,REVENGE.words(REVENGE.NO_GEMS),func() -> void:w.inventory.erase(GEM),func() -> void:w.inventory[GEM]=1000,false)
	var clan: Variant=w.clan523.state.duplicate(true)
	await _refused("a member of the own clan",at,REVENGE.words(REVENGE.SAME_CLAN),func() -> void:state.member(id).clan=STATE.PLAYER_CLAN,func() -> void:state.member(id).clan="")
	w.clan523.state=clan
	await _refused("a dead opponent",at,away,func() -> void:actor.dead=true,func() -> void:actor.dead=false)
	await _refused("an opponent on his way home",at,away,func() -> void:actor.retreating=true,func() -> void:actor.retreating=false)
	await _refused("AI users switched off",at,away,func() -> void:w.ui_preferences[service.SETTING_ENABLED]=false,func() -> void:w.ui_preferences[service.SETTING_ENABLED]=true)
	await _refused("a dead player",at,no,func() -> void:w.hp=0,func() -> void:w.hp=w._effective_max_hp())
	await _refused("a held player",at,no,func() -> void:w.player.movement_locked=true,func() -> void:w.player.movement_locked=false)
	var runs: Object=w.dungeon_play
	var idle: Dictionary=runs.state.active
	await _refused("an Orim run",at,no,func() -> void:runs.state.active={"kind":"orim","status":"cleared","map_id":"-","id":"orim:0"},func() -> void:runs.state.active=idle)
	var tower: Dictionary=w.source_dungeon_runs.state.active
	await _refused("a dungeon run",at,no,func() -> void:w.source_dungeon_runs.state.active={"status":"active"},func() -> void:w.source_dungeon_runs.state.active=tower,false)
	var land: int=int(w.orim_current_land().land_id)
	var timed: Dictionary=runs._timed_lands.get(land,{})
	await _refused("a Land with a dungeon's hours",at,no,func() -> void:runs._timed_lands[land]={"stage_id":1,"groups":[1]},func() -> void:runs._timed_lands[land]=timed,false)
	service.siege.run={"stage":"gate"}
	check(service.revenge.quote(id,at).get("reason")==no,"a siege around the player")
	service.siege.run={}
	# The ground of a running siege: Kent's lies in this Land, the others have their own.
	var ground: Rect2i=service.war.zone()
	var free: Vector2=Vector2.INF
	for y: int in range(ground.position.y,ground.end.y,4):
		for x: int in range(ground.position.x,ground.end.x,4):
			var spot: Vector2=w._aden_play_controller().source_cell_point(Vector2i(x,y))
			if not free.is_finite() and service.revenge._open(spot,REVENGE.COME_BANS):free=spot
	if check(free.is_finite() and service.wars.size()>=3,"open ground round 켄트 성 outside a siege"):
		for castle: Object in service.wars:
			castle.state.war={"test":1}
			check(service.revenge._open(free,REVENGE.COME_BANS)==(castle.castle!=service.war.castle),"a siege of castle %d closes its own ground only" % castle.castle)
			castle.state.war={}
	var home: Vector2=actor.global_position
	# Who fights the player is not brought back near him (_relocate_far_users).
	actor.foe_kind="player"
	var castle: Vector2=w._aden_play_controller().source_cell_point(Vector2i(33140,32770))
	await _refused("an opponent on castle ground",at,REVENGE.words(REVENGE.RESTRICTED),func() -> void:actor.global_position=castle,func() -> void:actor.global_position=home)
	var outside: Vector2=w.field_map.bounds.position-Vector2(5000,5000)
	await _refused("a place without a way",at,REVENGE.words(REVENGE.UNREACHABLE),func() -> void:actor.global_position=outside,func() -> void:actor.global_position=home)
	# Another move is being prepared: the tree waits, so the call is asked directly.
	var other:=Node.new()
	other.add_to_group(LOADING.GROUP)
	root.add_child(other)
	var before: Array=_all()
	check(service.revenge.quote(id,at).get("reason")==REVENGE.words(REVENGE.BUSY),"a move that is being prepared")
	var result: Dictionary=await service.revenge.use(id,at,10)
	check(not result.ok and _all()==before,"nothing is paid beside it")
	other.free()
	result=await service.revenge.use(id,at,20)
	check(not result.ok and _all()==before,"another price than the one shown is refused")
	# The clock.
	await _refused("a clock set back",at,no,func() -> void:state.now_override-=500,func() -> void:state.now_override+=500,true,false)
	state.now_override-=500
	check(service.revenge.quote(id,at).get("reason")==no,"and at the tap")
	state.now_override+=500
	window._tick()
	await frames()
	var now: int=state.now()
	state.now_override=at+HOURS-1
	check(service.revenge.quote(id,at).ok,"the last second of the 12 hours")
	state.now_override=at+HOURS
	check(service.revenge.quote(id,at).get("reason")==no,"12 hours are over")
	window._tick()
	await frames()
	check(_row(at)==null,"and the open window drops the row")
	state.now_override=now
	window._tick()
	await frames()
	# A write that fails.
	var writer:=func(_path: String,_data: Dictionary) -> Error:return ERR_FILE_CANT_WRITE
	var lost: int=w.quest_service.get("save_blocked")
	check(w._save_game_durable(true)==OK,"the record is on disk")
	await _tap_row(at)
	if check(_box()!=null,"the question before a failed save: "+_said()):
		w.equipment_collections.test_save_writer=writer
		before=_all()
		await _tap_at(_middle(_box().confirm_button))
		await _settle()
		w.equipment_collections.test_save_writer=Callable()
		check(_said()==REVENGE.words(REVENGE.FAILED) and _all()==before and int(w.quest_service.save_blocked)==lost,"a failed save moves and costs nothing: "+_said())
		check(JSON.parse_string(FileAccess.get_file_as_string(w.save_path())).ai_users.pvp_book[-1].get(STATE.REVENGE_USED,0)==0,"the file has no use either")
	# The next try after it works, with the save worker busy.
	w.background_transactions_enabled=true
	w.background_save_enabled=true
	w._save_game(true,{},{},false,true)
	check(w.background_save_pending(),"the worker is writing")
	result=await service.revenge.use(id,at,10)
	check(result.ok and not w.background_save_pending() and JSON.parse_string(FileAccess.get_file_as_string(w.save_path())).ai_users.pvp_book[-1].get(STATE.REVENGE_USED,0)==1,"the move waits for the worker and is on disk when it is shown: "+str(result))
	w.background_transactions_enabled=false
	w.background_save_enabled=false
	# A count that changes while the book is open is written into its row.
	var scene: Node=window._scene
	window._tick()
	await frames()
	check(window.is_open() and window._scene==scene and _title(at)=="복수 1/3","the mounted row shows the count: "+_title(at))
	_still()

## The killer is one of the 19 who are not on the field.
func _absent() -> void:
	var ids: Array=state.state.roster.keys()
	service.clear_actors()
	service._populated=true
	for i: int in range(5):_place(ids[1+i],world.player.global_position)
	check(service.actors.size()==5,"five users on the field: "+str(service.actors.size()))
	var killer: String=ids[10]
	var at: int=_book(killer)
	var from: int=Time.get_ticks_usec()
	var offer: Dictionary=service.revenge.quote(killer,at)
	print("PVP_REVENGE_ABSENT_US ",Time.get_ticks_usec()-from," ",str(offer).left(300))
	if not check(offer.ok and offer.spawn,"he can be met: "+str(offer)):return
	var gems: int=_gems()
	await _tap_row(at)
	if not check(_box()!=null,"the question for him: "+_said()):return
	check(service.actors.size()==5 and not service.actors.has(killer),"the question places nobody")
	_closed={"options":FileAccess.get_file_as_bytes(OPTIONS.PATH),"from":world.orim_current_land().cell}
	await _tap_at(_middle(_box().confirm_button))
	await _settle()
	var actor: Variant=service.actors.get(killer)
	if check(is_instance_valid(actor) and service.actors.size()==5,"he took one of the five places: "+str(service.actors.size())):
		check(actor.global_position.distance_to(world.player.global_position)<200.0 and not world.field_map.is_safe(actor.global_position) and _gems()==gems-10,"the player stands beside him: %.0f" % actor.global_position.distance_to(world.player.global_position))
	check(not window.is_open(),"and sees him: the PVP북 is closed")
	_closed.merge({"save":FileAccess.get_file_as_bytes(world.save_path()),"cell":world.orim_current_land().cell,"gems":_gems(),"id":killer,"at":at})
	# How often a record can be used from here and from the restart village.
	var village: Vector2=world._aden_play_controller().source_cell_point(Vector2i(int(world._aden_play_controller().village_source_position()[0]),int(world._aden_play_controller().village_source_position()[1])))
	var here: Vector2=world.player.global_position
	var names: Dictionary={}
	for spot: Vector2 in [here,village]:
		world.player.global_position=spot
		for level: int in [45,52,60,68,75,82,90]:
			for i: int in [11,12,13,14]:
				var other: String=ids[i]
				state.member(other).level=level
				state.now_override+=400
				state.on_kill(other,STATE.PLAYER,60)
				var way: Dictionary=service.revenge.quote(other,state.now())
				if check(way.get("ok",false),"level %d from %s: %s" % [level,str(spot),str(way)]):names[way.ground]=int(names.get(way.ground,0))+1
	world.player.global_position=here
	print("PVP_REVENGE_GROUNDS ",JSON.stringify(names))
	var listed: Array=service.revenge.grounds(60).slice(0,5).map(func(ground: Dictionary) -> String:return "%s %.0f" % [ground.row.name,ground.level])
	print("PVP_REVENGE_GROUNDS_60 ",JSON.stringify(listed))
	_still()

## The game was closed right after the save of the move, before the separate
## place file followed: a real start of Main on those two files.
func _restart() -> void:
	await _shot("5_field")
	var path: String=world.save_path()
	window=null
	service=null
	state=null
	world.queue_free()
	world=null
	await frames(8)
	FileAccess.open(path,FileAccess.WRITE).store_buffer(_closed.save)
	FileAccess.open(OPTIONS.PATH,FileAccess.WRITE).store_buffer(_closed.options)
	# The lobby always gives the game a character session; the place of the
	# character then comes from the save itself.
	ACCOUNT.session={"path":"-","id":"-"}
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	await QA.wait_for_aden_source(self,world)
	ACCOUNT.session={}
	world.save_timer=-100000
	var back: Array=world.orim_current_land().get("cell",[-1,-1])
	var kept: Array=world.ai_users.state.state.pvp_book.filter(func(entry: Dictionary) -> bool:return entry.id==_closed.id and entry.at==_closed.at)
	check(kept.size()==1 and int(kept[0].get(STATE.REVENGE_USED,0))==1 and _gems()==_closed.gems,"the count and the 다이아 come back: "+str([kept,_gems(),_closed.gems]))
	check(absi(int(back[0])-int(_closed.cell[0]))<=1 and absi(int(back[1])-int(_closed.cell[1]))<=1 and back!=_closed.from,"paid and moved: %s, %s, not %s" % [str(_closed.cell),str(back),str(_closed.from)])

func _run() -> void:
	_records()
	if not PRESENCE.definitions():
		print("PVP_REVENGE_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures},false,"복수 이동 on actual Main")))
		quit(0 if failures.is_empty() else 1)
		return
	root.size=Vector2i(2000,897)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world),"actual Main entry")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	_save_file=world.save_path()
	if FileAccess.file_exists(_save_file):_save_before=FileAccess.get_file_as_bytes(_save_file)
	_setup()
	if check(world.hud.original_main_ui_controller!=null,"the original UI is mounted"):
		await _moves()
		if failures.is_empty():await _refusals()
		if failures.is_empty():await _absent()
		if failures.is_empty():await _restart()
	service=null
	state=null
	window=null
	world.queue_free()
	world=null
	await frames()
	if _save_before.is_empty():DirAccess.remove_absolute(_save_file)
	else:FileAccess.open(_save_file,FileAccess.WRITE).store_buffer(_save_before)
	print("PVP_REVENGE_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
