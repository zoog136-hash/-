extends SceneTree
## PVP 메시지 설정, the detail of a PvP record and the 조롱 on actual Main at
## 2000x897 with real touches: the settings opened, changed, cancelled and saved,
## the messages after a real kill and a real death, the detail of a kill, a
## death and an old record, 복수 from the detail, a 조롱 paid, refused, with a
## failed save and pressed twice, the back key, missing scenes and a restart.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const STATE=preload("res://scripts/ai_users/ai_user_state.gd")
const FLAGS=preload("res://scripts/boot/build_flags.gd")
const SETTINGS=preload("res://scripts/ai_users/pvp_message_settings.gd")
const MESSAGES=preload("res://scripts/ai_users/pvp_messages.gd")
const SOURCE=preload("res://scripts/ai_users/pvp_message_source523.gd")
const NOTICE=preload("res://scripts/ui/original_ui/source_pvp_notice.gd")
const BOOK=preload("res://scripts/ui/original_ui/source_main_pvp_book_window.gd")
const OPTION=preload("res://scripts/ui/original_ui/source_main_pvp_message_option.gd")
const OPPONENT=preload("res://scripts/ui/original_ui/source_main_pvp_opponent_popup.gd")
const ROWS=preload("res://scripts/resources/current523_definition_rows.gd")
const ACCOUNT=preload("res://scripts/characters/account_store.gd")
const BASE=1797973200
const GEM="다이아"
var checks: int=0
var failures: Array[String]=[]
var world: Node
var service: Object
var state: Object
var window: Object
var _save_file: String=""
var _save_before: PackedByteArray=[]

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("PVP_MESSAGES_MAIN_FAIL: ",label)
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
	var located: Dictionary=BOOK._locate(scene,out,path)
	return located.player.source_nodes.get(located.offset) if located.get("ok",false) else null

func _shot(name: String, wait: int=12) -> void:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--dir="):
			await frames(wait)
			await RenderingServer.frame_post_draw
			var picture: Image=root.get_texture().get_image()
			picture.convert(Image.FORMAT_RGB8)
			picture.save_png(value.trim_prefix("--dir=").path_join(name+".png"))

## --- Original rows --------------------------------------------------------------

func _tables() -> void:
	# Two of the tables are read by no code: from the original archive itself.
	var archive:=ZIPReader.new()
	if not check(archive.open(ROWS.archive_path())==OK,"the original tables"):return
	var raw: Dictionary={}
	for table: String in ["EmoticonTypeClassLink","Emoticon"]:raw[table]=JSON.parse_string(archive.read_file("content/%s.json" % table).get_string_from_utf8().trim_prefix("\ufeff")).rows
	archive.close()
	var animations: Dictionary={}
	for row: Dictionary in raw.Emoticon:animations[int(row.ID)]=int(row.SpriteAnimationID)
	var links: Dictionary={}
	for link: Dictionary in raw.EmoticonTypeClassLink:
		var key: Vector2i=Vector2i(int(link.ClassID),int(link.GenderId))
		links.get_or_add(key,{})[int(link.EmoticonTypeID)]=int(link.EmoticonID)
	var pictures: int=0
	for key: Vector2i in links:
		var offered: Dictionary={}
		for choice: Dictionary in SOURCE.emoticons(key.x,key.y):
			offered[choice.type]=choice.emoticon
			var animation: int=int(animations[choice.emoticon])
			check(choice.files.size()==ROWS.related("SpriteAnimationAsset","SpriteAnimationID",animation).size() and is_equal_approx(choice.delay,int(ROWS.row("SpriteAnimation",animation).Delay)/1000.0),"frames and delay of emoticon %d" % choice.emoticon)
			var picture: Dictionary=SOURCE.picture(choice.files[0])
			if picture.get("ok",false) and picture.texture.get_size()==Vector2(64,64):pictures+=1
			else:check(false,"no 64x64 picture "+choice.files[0])
		check(offered==links[key] and SOURCE.LINKS[key].size()==offered.size(),"class %d, gender %d: %s" % [key.x,key.y,str(offered)])
	check(links.size()==SOURCE.LINKS.size() and pictures==raw.EmoticonTypeClassLink.size(),"%d class and gender pairs, %d first pictures" % [links.size(),pictures])
	check(SOURCE.emoticons(142,2).is_empty() and SOURCE.emoticons(1,0).is_empty(),"nothing is borrowed for a class without its own")
	for row: Dictionary in ROWS.rows("PVPBook"):
		if row.Name in ["Mockery","GlobalMockery"]:check(SOURCE.cost(row.Name=="GlobalMockery")=={"adena":int(row.AdenaCost),"gems":int(row.GemCost)},"the price of "+row.Name)
	check(SOURCE.cost(false)=={"adena":2500,"gems":0} and SOURCE.cost(true)=={"adena":0,"gems":100},"2500 아데나 and 100 다이아")
	check(int(ROWS.row("ConstantData",51304).Value)==SETTINGS.LINE_MAX and ROWS.row("ConstantData",51304).Name=="PvpMessageMaxLength" and ROWS.row("ConstantData",262).Name=="PVPEffectDuration" and SOURCE.seconds()==float(ROWS.row("ConstantData",262).Value),"length and seconds")
	for entry: Array in [MESSAGES.FAILED,MESSAGES.LATE,MESSAGES.NO_ADENA,MESSAGES.NO_GEMS,MESSAGES.UNABLE]:
		check(str(ROWS.row(MESSAGES.ERRORS,entry[0]).get("Description","")).replace("\r\n","\n")==entry[1],"the original text %d" % entry[0])
	for entry: Array in [MESSAGES.ASK_NORMAL,SOURCE.WIN,SOURCE.LOSS,OPTION.PROMPT,MESSAGES.NO_TEXT,OPPONENT.NONE,[13411,"처치"],[13421,"도움"],[20573,"상대방 조롱"],[42094,"(상대이름), "],[43644,"%param%(이)(가)"],[43654,"%param%(을)(를) 처치하였습니다."],[12951,"추가 대응 가능 시간: {0}"],[12961,"추가 대응 시간 만료"],[43442,"추가 손실 {0:.1f}%"]]:
		check(str(ROWS.row("UITextData_Korean",entry[0]).get("Description","")).strip_edges()==str(entry[1]).strip_edges(),"the original text %d: %s" % [entry[0],str(ROWS.row("UITextData_Korean",entry[0]).get("Description",""))])

	var notice: Dictionary=BOOK.Scene._node_at_offset(world.hud.original_main_ui_controller._pack.scene("UI/PVPBook/PVPBook_Popup_Mockery.csb").nodeTree,ASK_NODE).options
	check(notice.text==MESSAGES.ASK_GLOBAL and MESSAGES.question(true,100).replace("\n"," ").begins_with(notice.text),"the scene's own words about a 전체 조롱: "+str(notice.text))

## Nd_Global/Label_Notice.
const ASK_NODE=1212
## --- On Main ---------------------------------------------------------------------

func _gems() -> int:
	return int(world.inventory.get(GEM,0))

func _said() -> String:
	return str(world.hud.message_label.text)

func _saved() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))

func _box() -> Control:
	for child: Node in world.hud.get_node("Root").get_children():
		if child.name=="TwilightConfirmation" and not child.is_queued_for_deletion():return child
	return null

func _boxes() -> int:
	return world.hud.get_node("Root").get_children().filter(func(child: Node) -> bool:return child.name.begins_with("TwilightConfirmation") and not child.is_queued_for_deletion()).size()

func _words(box: Control) -> String:
	return "\n".join(box._body_label.source_lines)

## `times` touches on 확인 without a frame between them.
func _confirm(times: int) -> void:
	world.hud.message_label.text=""
	var spot: Vector2=_middle(_box().confirm_button)
	for i: int in range(times):
		_touch(spot,true)
		_touch(spot,false)
	await frames()

func _still() -> void:
	world.monsters_root.process_mode=Node.PROCESS_MODE_DISABLED
	world.hp=world._effective_max_hp()

func _setup() -> void:
	service=world.ai_users
	state=service.state
	world.rng.seed=11
	service.clear_actors()
	state.reset()
	var rng:=RandomNumberGenerator.new()
	rng.seed=5
	for i: int in range(24):state.create_member(60,rng)
	for id: String in state.state.roster:
		state.state.roster[id].clan=""
		state.state.roster[id].exp=int(STATE.exp_need(int(state.state.roster[id].level))*0.5)
	state.now_override=BASE
	world.level=60
	world.experience=int(world.exp_need*0.6)
	world.source_gender_id=1
	world.inventory[GEM]=1000
	world.gold=100000
	service._populate_pending=false
	service._populated=true
	service.respawn_clock=-1000000.0
	service._society_clock=1000000.0
	_still()

func _open_book() -> bool:
	if window==null or not window.is_open():
		world.hud.open_pvp_book()
		await frames()
	window=world.hud.original_main_ui_controller.feature_window("pvp_book")
	return check(window!=null and window.is_open(),"the PVP북 opens")

func _press(sheet: Object, path: String) -> void:
	var node: Node2D=_node(sheet._scene,sheet._out,path)
	if not check(node!=null and node.is_visible_in_tree(),"on the screen: "+path):return
	world.hud.message_label.text=""
	await _tap_at(_middle((node.get_meta("source_button") if node.has_meta("source_button") else node.get_meta("source_checkbox"))._input_area))

func _shown(sheet: Object, path: String) -> bool:
	var node: Node2D=_node(sheet._scene,sheet._out,path)
	return node!=null and node.is_visible_in_tree()

func _text(scene: Node2D, out: Dictionary, path: String) -> String:
	var node: Node2D=_node(scene,out,path)
	return "\n".join(node.get_meta("source_text").source_lines) if node!=null and node.is_visible_in_tree() else "<none>"

## The state at the end of the original clip Common_Popup_on.
func _full(sheet: Object, layout: String) -> bool:
	var node: Node2D=_node(sheet._scene,sheet._out,layout)
	return node!=null and node.scale.is_equal_approx(Vector2.ONE) and is_equal_approx(node.get_meta("source_rgba")[3],255.0)

func _type(kind: int, text: String) -> void:
	var editor: LineEdit=window._option.editors[kind]
	await _tap_at(_middle(editor))
	check(editor.has_focus(),"a touch on field %d takes the keyboard" % (kind+1))
	editor.clear()
	for index: int in text.length():
		var key:=InputEventKey.new()
		key.pressed=true
		key.unicode=text.unicode_at(index)
		root.push_input(key,true)
	await frames(1)

const P=OPTION.P
const LEFT=P+"Panel_Left/Panel_Set_%d/Emoticon_%d/Panel/Emoticon_%s"

func _open_option() -> bool:
	await _press(window,BOOK.A+"Btn_Message")
	return check(window._option!=null and window._option.is_open(),"PVP 메시지 설정 opens")

func _options() -> void:
	if not await _open_book():return
	await _shot("1_book")
	var from: int=Time.get_ticks_usec()
	window._open_option()
	print("PVP_MESSAGES_OPTION_OPEN_US first ",Time.get_ticks_usec()-from)
	window._option._cancel()
	await frames()
	from=Time.get_ticks_usec()
	window._open_option()
	print("PVP_MESSAGES_OPTION_OPEN_US again ",Time.get_ticks_usec()-from)
	window._option._cancel()
	await frames()
	if not await _open_option():return
	var option: Object=window._option
	check(option.draft==state.message_settings() and option._choices.size()==4,"the defaults and four own emoticons: "+str(option.draft))
	check(_shown(option,LEFT % [1,4,"On"]) and _shown(option,LEFT % [2,3,"On"]) and _shown(option,LEFT % [3,1,"On"]) and _shown(option,LEFT % [1,1,"Off"]),"미소, 슬픔, 화남 are marked")
	check(_shown(option,P+"Panel_Bottom/Btn_Emoticon_On") and _shown(option,P+"Panel_Bottom/Btn_Message_Off") and not _shown(option,P+"Panel_Disabled_Pvp"),"이모티콘 출력 on, 메시지 출력 off")
	check(_full(option,"PVPBook_Popup_MessageOption_Layout"),"the popup stands at its full size and brightness")
	await _shot("2_option_default")
	# What lies behind takes no touch: the window's 닫기 and a tab.
	await _tap_at(_middle(_node(window._scene,window._out,BOOK.A+"Nd_TabMenu/Btn_PvpHelp_Off").get_meta("source_button")._input_area))
	await _tap_at(_middle(_node(window._scene,window._out,BOOK.A+"Nd_TopMenu/Btn_Close").get_meta("source_button")._input_area))
	check(window.is_open() and window.tab=="record" and option.is_open(),"a touch behind the popup does nothing")
	# A draft that is cancelled.
	await _press(option,LEFT % [1,2,"Off"])
	await _press(option,P+"Panel_Right/Btn_Effect2_Off")
	await _press(option,P+"CheckBox")
	check(option.draft.em[0]==4 and option.draft.effect==2 and not option.draft.pvp and _shown(option,P+"Panel_Disabled_Pvp"),"the draft: "+str(option.draft))
	await _press(option,LEFT % [2,1,"Off"])
	check(option.draft.em[1]==5,"a switched-off row takes no choice")
	await _shot("3_option_off")
	await _press(option,P+"Btn_No")
	check(not option.is_open() and state.message_settings()==SETTINGS.defaults(STATE.rules().pvp_messages) and not state.state.has(SETTINGS.KEY),"취소 drops it")
	# 메시지 출력 without a text is asked for; then everything is saved.
	if not await _open_option():return
	await _press(option,LEFT % [1,2,"Off"])
	await _press(option,LEFT % [3,4,"Off"])
	await _press(option,P+"Panel_Right/Btn_Effect3_Off")
	await _press(option,P+"Panel_Bottom/Btn_Message_Off")
	await _press(option,P+"Btn_Ok")
	check(option.is_open() and _said()==SOURCE.words(42104,""),"an empty message is asked for: "+_said())
	await _type(0,"잘 가시게")
	await _type(1,"다음엔 이긴다")
	# While a field has the keyboard the popup's buttons still answer.
	await _press(option,P+"Btn_Ok")
	check(option.is_open() and _said()==SOURCE.words(42104,""),"the 조롱 text is still missing: "+_said())
	await _type(2,"가나다라마바사아자차카타파하거너더러")
	check(option.editors[2].text.length()==16,"at most 16 characters: "+option.editors[2].text)
	# A character the original font lacks goes alone, wherever it stands.
	for typed: Array in [["안녕漢","안녕"],["안😀녕 é하","안녕 하"],["😀",""],["ㅋㅋ ~♥★!","ㅋㅋ ~♥★!"]]:
		await _type(2,typed[0])
		check(option.editors[2].text==typed[1] and option.editors[2].has_focus() and option.editors[2].caret_column==str(typed[1]).length(),"'%s' leaves '%s': '%s'" % [typed[0],typed[1],option.editors[2].text])
	# 천지인: a letter on the way to a syllable stays until the field is left.
	await _type(2,"가\u119e")
	check(option.editors[2].text=="가\u119e","a letter being composed stays")
	option.editors[2].release_focus()
	check(option.editors[2].text=="가","and goes when the field is left")
	await _type(2,"겨우 정도인가")
	option.editors[2].caret_column=3
	for letter: String in ["그","漢"," "]:
		var key:=InputEventKey.new()
		key.pressed=true
		key.unicode=letter.unicode_at(0)
		root.push_input(key,true)
		await frames(1)
	check(option.editors[2].text=="겨우 그 정도인가" and option.editors[2].caret_column==5,"the caret stays in its place: "+option.editors[2].text)
	await _shot("4_option_text")
	await _press(option,P+"Btn_Ok")
	var wanted: Dictionary={"pvp":true,"taunt":true,"emote":true,"text":true,"effect":3,"em":[4,5,6],"msg":["잘 가시게","다음엔 이긴다","겨우 그 정도인가"]}
	check(not option.is_open() and state.message_settings()==wanted,"확인 keeps it: "+str(state.message_settings()))
	check(world._save_game_durable(true)==OK and _saved().ai_users.has(SETTINGS.KEY),"and the save has it")
	if not await _open_option():return
	check(option.draft==wanted and option.editors[0].text=="잘 가시게" and _shown(option,LEFT % [1,2,"On"]),"it opens again as saved")
	# The back key: the field, then the popup, then the window.
	option.editors[0].grab_focus()
	world.hud.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames()
	check(option.is_open() and not option.editors[0].has_focus(),"back leaves the field first")
	world.hud.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames()
	check(not option.is_open() and window.is_open(),"then it closes the popup")
	world.hud.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames()
	check(not window.is_open(),"then the PVP북")

func _spot(near: Vector2) -> Vector2:
	for reach: float in [900.0,1500.0,4000.0]:
		for i: int in range(10):
			var at: Vector2=service.field_point(near,300.0,reach)
			if at.is_finite() and service.revenge._open(at,service.revenge.COME_BANS):
				var beside: Vector2=service.revenge._beside(at)
				if beside.is_finite():return at
	return Vector2.INF

func _opponent(id: String) -> Variant:
	var at: Vector2=_spot(world.player.global_position)
	if not at.is_finite():return null
	var actor: Variant=service.spawn_member(id,at,at)
	if actor!=null:world.player.global_position=service.revenge._beside(at)
	return actor

func _notices() -> Array:
	return world.get_children().filter(func(node: Node) -> bool:return node.name.begins_with("PvpMessage") and not node.is_queued_for_deletion())

func _bubble(who: Node) -> String:
	var notice: Variant=who.get_meta(NOTICE.META) if who.has_meta(NOTICE.META) else null
	if not is_instance_valid(notice) or notice.bubble==null:return ""
	return "\n".join(notice.bubble.source_nodes[NOTICE.TEXT_NODE].get_meta("source_text").source_lines)

func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout

## A real kill and a real death on the field.
func _fights() -> void:
	var ids: Array=state.state.roster.keys()
	var id: String=ids[0]
	var actor: Variant=_opponent(id)
	if not check(actor!=null,"an opponent stands on the field"):return
	check(_notices().is_empty(),"nothing exists while no message shows")
	state.on_attack(id,STATE.PLAYER)
	var name: String=str(state.member(id).name)
	var health: int=actor.hp
	var before: Array=[state.state.grudges.duplicate(),state.purple.duplicate()]
	var from: int=Time.get_ticks_usec()
	var hits: int=0
	while not actor.dead and hits<500:
		if actor.hp<=60:from=Time.get_ticks_usec()
		actor.take_damage(60+actor.pvp_reduction+actor.damage_reduction)
		hits+=1
	print("PVP_MESSAGES_KILL_US ",Time.get_ticks_usec()-from)
	var record: Dictionary=state.state.pvp_book[-1]
	var points: int=state.ranking.score(STATE.PLAYER)-state.ranking.start_score(60)
	check(record.kind=="kill" and record.detail.a==[[STATE.PLAYER,health,points]] and record.detail.x==50 and points>0,"%d damage in %d hits, the score and 5 %%: %s" % [health,hits,str(record.detail)])
	check(_bubble(world.player)=="잘 가시게" and _bubble(actor)==SOURCE.words(42074,""),"both speak over their heads: %s / %s" % [_bubble(world.player),_bubble(actor)])
	check(not actor.get_meta(NOTICE.META)._area().grow(-1.0).intersects(world.player.get_meta(NOTICE.META)._area()),"side by side, neither message covers the other")
	var log_lines: Array=world.hud.log_history.slice(-4)
	check(log_lines.has(world.character_display_name+": 잘 가시게") and log_lines.has(name+": 반드시 복수하겠다!"),"and in the log: "+str(log_lines))
	await _shot("5_kill")
	from=Time.get_ticks_usec()
	NOTICE.say(world,actor,service.messages.message(id,1))
	print("PVP_MESSAGES_SHOW_US ",Time.get_ticks_usec()-from)
	NOTICE._kept_for=0
	from=Time.get_ticks_usec()
	service.messages.on_kill(actor,id)
	print("PVP_MESSAGES_ON_KILL_US with the record ",Time.get_ticks_usec()-from)
	from=Time.get_ticks_usec()
	service.messages.on_kill(actor,id)
	print("PVP_MESSAGES_ON_KILL_US again ",Time.get_ticks_usec()-from)
	NOTICE._kept_for=0
	from=Time.get_ticks_usec()
	NOTICE._records(NOTICE._pack_of(world))
	print("PVP_MESSAGES_BUBBLE_RECORD_US ",Time.get_ticks_usec()-from)
	var mine: Node2D=world.player.get_meta(NOTICE.META)
	var seen: Dictionary={}
	for i: int in range(8):
		await _wait(0.1)
		if is_instance_valid(mine) and mine._sprite.texture!=null:seen[mine._frame]=true
	check(seen.size()>1,"the emoticon moves: frames %s" % str(seen.keys()))
	await _wait(3.2)
	check(_notices().is_empty(),"after three seconds they are gone: %d" % _notices().size())
	# The death.
	state.now_override+=400
	id=ids[1]
	actor=_opponent(id)
	if not check(actor!=null,"another opponent"):return
	world.death_recovery.popup_delay_override=0.3
	state.on_attack(STATE.PLAYER,id)
	world.hp=mini(world.hp,400)
	health=world.hp
	var tries: int=0
	# A disabled monsters_root hides the player from every attacker.
	world.monsters_root.process_mode=Node.PROCESS_MODE_INHERIT
	while world.hp>0 and tries<2000:
		service._strike_player(actor,"melee")
		tries+=1
	world.monsters_root.process_mode=Node.PROCESS_MODE_DISABLED
	if not check(world.hp<=0 and world.death_recovery.blocked(),"the player falls: "+str([tries,world.hp,service._player_available(actor),actor.attack_power,actor.pvp_damage,world.death_recovery.pending.size(),world.save_error if world.get("save_error")!=null else ""])):return
	record=state.state.pvp_book[-1]
	var entry: Dictionary=world.death_recovery._entry(str(world.death_recovery.state.dead_id))
	check(record.kind=="death" and record.detail.a[0][0]==id and record.detail.a[0][1]>=health and record.detail.a[0][1]<=health+tries and record.detail.x==roundi(1000.0*entry.exp/world.exp_need) and record.detail.x>0,"the death keeps %d hp and the lost experience: %s" % [health,str(record)])
	check(_bubble(world.player)=="다음엔 이긴다","the player's own 패배 message: "+_bubble(world.player))
	# The session's first death reads the popup's files meanwhile: its delay, and
	# on a busy machine a bounded time more.
	var fell: int=Time.get_ticks_msec()
	while not world.hud.original_main_ui_controller.death_popup_is_open() and Time.get_ticks_msec()-fell<15000:await process_frame
	await _wait(0.3)
	print("PVP_MESSAGES_POPUP_OPEN_MS ",Time.get_ticks_msec()-fell-300)
	var popup: Object=world.hud.original_main_ui_controller.death_popup()
	if check(popup!=null and popup.is_open(),"the 사망 popup opens"):
		var shown: Dictionary=popup.last_result
		var fixed: Dictionary=MESSAGES.ai_choice(id)
		check(shown.message=={"emoticons":2,"effect":true} and shown.model.message.effect==fixed.effect,"with the killer's message, both emoticons and his effect: "+str(shown.message))
		check(_text(popup._scene,shown.out,"Restart/Panel_Effct/Panel_On/Label_Message")==SOURCE.words(42064,""),"너에게 안식을 주마!")
		await _shot("6_death")
	check(world.death_recovery.resurrect().get("ok",false),"and back to life")
	await frames(8)
	world.death_recovery.popup_delay_override=-1.0
	_still()
	# A monster's kill has no message panel.
	check(world.death_recovery.pvp_killer.is_empty() and service.messages.killer_message("").is_empty(),"no killer, no message")
	# With the switches off nothing is said.
	var kept: Dictionary=state.message_settings()
	state.set_message_settings(kept.merged({"pvp":false},true))
	check(service.messages.message(STATE.PLAYER,0).is_empty() and service.messages.message(STATE.PLAYER,1).is_empty() and not service.messages.message(STATE.PLAYER,2).is_empty(),"the first switch covers win and loss")
	state.set_message_settings(kept.merged({"taunt":false},true))
	check(not service.messages.message(STATE.PLAYER,0).is_empty() and service.messages.message(STATE.PLAYER,2).is_empty(),"the second the 조롱")
	state.set_message_settings(kept.merged({"emote":false,"text":false},true))
	check(service.messages.message(STATE.PLAYER,0).is_empty(),"both outputs off")
	state.set_message_settings(kept)
	await _wait(3.2)

## Taps the row of the record at `at` in the 기록 tab.
func _open_record(at: int) -> bool:
	if not await _open_book():return false
	for key: String in window._scrolls:
		if not key.contains("PVPBook_Tab_Record"):continue
		for row: Node2D in window._scrolls[key].mounted.values():
			if int(row.get_meta("pvp_book_row").target.entry.at)!=at:continue
			world.hud.message_label.text=""
			await _tap_at(_middle(_node(row,row.get_meta("pvp_book_row").out,"Panel/Button").get_meta("source_button")._input_area))
			return check(window._opponent!=null and window._opponent.is_open() and int(window._opponent.record.at)==at,"the row opens its detail")
	return check(false,"the record of %d is listed" % at)

const O=OPPONENT.O
const ACT=OPPONENT.ACTION

func _attackers() -> Array:
	var info: Object=window._opponent
	var list: Dictionary=info._list(info._scene,info._out,O+"Nd_Attacker/ListView_0")
	return list.content.get_children().map(func(row: Node) -> Array:
		return [1220,856,516,180].map(func(offset: int) -> String:return "\n".join(row.source_nodes[offset].get_meta("source_text").source_lines)))

func _details() -> void:
	var ids: Array=state.state.roster.keys()
	var me: String=world.character_display_name
	var kill: Dictionary=state.state.pvp_book[0].duplicate(true)
	var death: Dictionary=state.state.pvp_book[1].duplicate(true)
	# An old record, a 도움 and a name with glyphs the original font lacks.
	var old: Dictionary={"at":BASE-500,"kind":"kill","id":ids[3],"name":"Zoé漢","class_id":"elf","level":60,"clan":""}
	state.state.pvp_book.push_front(old)
	state.state.pvp_book.push_front({"at":BASE-900,"kind":"help","id":ids[4],"name":str(state.member(ids[4]).name),"class_id":"elf","level":60,"clan":"","detail":{"a":[["gone",900,10],[STATE.PLAYER,70,3]],"x":0}})
	state.now_override=int(death.at)+60
	var from: int=Time.get_ticks_usec()
	if not await _open_record(int(kill.at)):return
	var info: Object=window._opponent
	check(_attackers()==[["처치",me,str(kill.detail.a[0][1]),str(kill.detail.a[0][2])]],"the attacker of the kill: "+str(_attackers()))
	check(_text(info._scene,info._out,O+"Nd_Loser/Label_Attacker_0")==kill.name and _text(info._scene,info._out,O+"Nd_Loser/Desc/Text_Volume_1")=="-5.0%","the loser and his loss: "+_text(info._scene,info._out,O+"Nd_Loser/Desc/Text_Volume_1"))
	check(_text(info._scene,info._out,ACT+"Label_Attacker_0_0_0")=="추가 대응 가능 시간: 11시간 52분 20초","the time left: "+_text(info._scene,info._out,ACT+"Label_Attacker_0_0_0"))
	check(_shown(info,ACT+"Btn_Ridicule/Normal") and _shown(info,ACT+"Btn_Revenge/Disabled") and _shown(info,ACT+"Btn_RevengeHelp/Disabled") and _shown(info,ACT+"Btn_Clan_Enemy/Disabled") and _node(info._scene,info._out,ACT+"Btn_Wanted")==null,"a kill can be mocked, not avenged")
	check(_full(info,"PVPBook_Popup_OpponentInfo_Layout"),"so does the detail")
	await _shot("7_kill_record")
	state.now_override+=1
	info.tick()
	check(_text(info._scene,info._out,ACT+"Label_Attacker_0_0_0").ends_with("19초"),"the clock runs")
	await _press(info,ACT+"Btn_Revenge")
	check(_box()==null and info.is_open(),"the disabled 복수 does nothing")
	world.hud.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames()
	check(not info.is_open() and window.is_open(),"back closes the detail, not the PVP북")
	from=Time.get_ticks_usec()
	window._record_tap(kill)
	print("PVP_MESSAGES_DETAIL_OPEN_US ",Time.get_ticks_usec()-from)
	info._close_tap()
	await frames()
	if not await _open_record(int(old.at)):return
	check(_attackers()==[["처치",me,"-","-"]] and _text(info._scene,info._out,O+"Nd_Loser/Desc/Text_Volume_1")=="-" and _text(info._scene,info._out,O+"Nd_Loser/Label_Attacker_0")=="Zoé漢","an old record shows '-': "+str(_attackers()))
	await _shot("8_old_record")
	var name_label: Node2D=_node(info._scene,info._out,O+"Nd_Loser/Label_Attacker_0").get_meta("source_text")
	var baseline: float=name_label.position.y+float(name_label.line_placements()[0].y)
	check(name_label.original_font==NOTICE.NAME_FONT and baseline<-2.0 and baseline>-name_label.original_size.y,"a name in the game's own font stands in its box: %.1f" % baseline)
	await _press(info,O+"Btn_Close")
	check(not info.is_open(),"확인 closes it")
	if not await _open_record(BASE-900):return
	check(_attackers()==[["처치","-","900","10"],["도움",me,"70","3"]] and _text(info._scene,info._out,O+"Nd_Loser/Desc/Text_Volume_1")=="-0.0%" and not _shown(info,ACT+"Label_Attacker_0_0_0") and _shown(info,ACT+"Btn_Ridicule/Disabled"),"a 도움, its killer gone from the roster: "+str(_attackers()))
	await _press(info,O+"Btn_Close")
	if not await _open_record(int(death.at)):return
	var killer: String=str(state.member(str(death.id)).name)
	check(_attackers()[0][1]==killer and _attackers()[0][2]==str(death.detail.a[0][1]) and _text(info._scene,info._out,O+"Nd_Loser/Label_Attacker_0")==me,"the death: "+str(_attackers()))
	check(_shown(info,ACT+"Btn_Revenge/Normal") and _shown(info,ACT+"Btn_Ridicule/Disabled") and _text(info._scene,info._out,ACT+"Btn_Revenge/Normal/Label_Volume")=="10" and _text(info._scene,info._out,ACT+"Btn_Revenge/Normal/Label_Count")=="0/3","복수 for 10, 0/3")
	await _shot("9_death_record")
	# 복수 is the action of the 복수 요청 tab: its question, its price, its count.
	await _press(info,ACT+"Btn_Revenge")
	if not check(_box()!=null and "\n".join(_box()._body_label.source_lines)=="[%s]의 주변으로 이동하시겠습니까?\n비용 : 다이아 10\n복수 횟수 0 / 3" % killer,"it asks as the tab does: "+_said()):return
	await _shot("10_revenge")
	await _tap_at(_middle(_box().cancel_button))
	check(_gems()==1000 and info.is_open(),"취소 costs nothing")
	world.inventory[GEM]=9
	await _press(info,ACT+"Btn_Revenge")
	check(_box()==null and _said()==service.revenge.words(service.revenge.NO_GEMS),"the same refusal: "+_said())
	world.inventory[GEM]=1000
	await _press(info,ACT+"Btn_Revenge")
	if check(_box()!=null,"asked again: "+_said()):
		await _tap_at(_middle(_box().confirm_button))
		var since: int=Time.get_ticks_msec()
		while service.revenge._busy and Time.get_ticks_msec()-since<60000:await process_frame
		await frames(6)
		check(_gems()==990 and state.revenge_used(state.revenge_record(str(death.id),int(death.at)))==1 and not window.is_open() and not info.is_open(),"paid once, moved, everything closed: %d" % _gems())
		_still()
	if not await _open_record(int(death.at)):return
	check(_text(info._scene,info._out,ACT+"Btn_Revenge/Normal/Label_Volume")=="20" and _text(info._scene,info._out,ACT+"Btn_Revenge/Normal/Label_Count")=="1/3","then 20 and 1/3")
	var now: int=state.now_override
	state.now_override=int(death.at)+43200
	info.tick()
	check(_shown(info,ACT+"Btn_Revenge/Disabled") and _text(info._scene,info._out,ACT+"Label_Attacker_0_0_0")==SOURCE.words(12961,""),"after 12 hours both are over")
	state.now_override=now
	info.tick()
	await _press(info,O+"Btn_Close")

## Everything a 조롱 must leave alone but the price: purse, book, grudges, the
## player's score (the others go on fighting off the field) and 전적, the file.
func _mock_all() -> Array:
	var book: Array=state.state.pvp_book.duplicate(true)
	return [world.gold,_gems(),book,state.state.grudges.duplicate(),state.ranking.score(STATE.PLAYER),state.state.player.duplicate(),FileAccess.get_sha256(world.save_path())]

func _changed(before: Array) -> Array:
	var now: Array=_mock_all()
	return [window._opponent.mockery_is_open(),window._opponent.is_open()]+range(before.size()).filter(func(i: int) -> bool:return before[i]!=now[i]).map(func(i: int) -> Array:return [i,before[i],now[i]] if i!=2 else [i])

func _open_mockery(at: int) -> bool:
	if window==null or not window.is_open() or not window._opponent.is_open():
		if not await _open_record(at):return false
	await _press(window._opponent,ACT+"Btn_Ridicule")
	return check(window._opponent.mockery_is_open(),"상대방 조롱 opens: "+_said())

func _mock_press(path: String) -> void:
	var popup: Object=window._opponent._mockery
	world.hud.message_label.text=""
	await _tap_at(_middle(_node(popup._popup,popup._popup_out,path).get_meta("source_button")._input_area))

func _mockery() -> void:
	const NORMAL="Nd_Normal/Btn_Mockery"
	const ALL="Nd_Global/Btn_GlobalMockery"
	var kill: Dictionary=state.state.pvp_book.filter(func(entry: Dictionary) -> bool:return entry.kind=="kill" and entry.has("detail"))[0]
	var at: int=int(kill.at)
	var me: String=world.character_display_name
	var line: String=MESSAGES.kill_line(me,kill.name)
	check(world._save_game_durable(true)==OK,"a save to compare with")
	if not await _open_mockery(at):return
	var popup: Object=window._opponent._mockery
	check(_text(popup._popup,popup._popup_out,"Nd_Normal/Label_Message")==line and _text(popup._popup,popup._popup_out,"Nd_Global/Label_Message_Chat")==kill.name+", 겨우 그 정도인가","what will be shown: "+_text(popup._popup,popup._popup_out,"Nd_Global/Label_Message_Chat"))
	check(_text(popup._popup,popup._popup_out,NORMAL+"/Normal/Text_Volume")=="2500" and _text(popup._popup,popup._popup_out,ALL+"/Normal/Text_Volume")=="100","both prices")
	await _shot("11_mockery")
	var before: Array=_mock_all()
	await _mock_press("Button")
	check(not window._opponent.mockery_is_open() and window._opponent.is_open() and _mock_all()==before,"취소 leads back to the detail and costs nothing: "+str(_changed(before)))
	# Refusals.
	for refusal: Array in [
			["2499 아데나",NORMAL,MESSAGES.NO_ADENA,func() -> void:world.gold=2499,func() -> void:world.gold=100000],
			["99 다이아",ALL,MESSAGES.NO_GEMS,func() -> void:world.inventory[GEM]=99,func() -> void:world.inventory[GEM]=990],
			["12 hours later",NORMAL,MESSAGES.LATE,func() -> void:state.now_override+=43200,func() -> void:state.now_override-=43200],
			["a dead player",NORMAL,MESSAGES.UNABLE,func() -> void:world.hp=0,func() -> void:world.hp=world._effective_max_hp()],
			["a blocked save",ALL,MESSAGES.UNABLE,func() -> void:world.quest_service.save_blocked=true,func() -> void:world.quest_service.save_blocked=false]]:
		if not window._opponent.mockery_is_open() and not await _open_mockery(at):return
		refusal[3].call()
		popup.tick()
		before=_mock_all()
		if refusal[1]==ALL and refusal[0]=="99 다이아":
			check(_shown_popup(popup,ALL+"/Disabled") and _shown_popup(popup,NORMAL+"/Normal"),"the red price")
			await _shot("12_mockery_poor")
		await _mock_press(refusal[1])
		check(_box()==null and _said()==MESSAGES.words(refusal[2]) and _mock_all()==before and window._opponent.mockery_is_open(),"%s, nothing to confirm: %s" % [refusal[0],_said()])
		refusal[4].call()
		popup.tick()
	# A 전체 조롱 without a chat message is not sold, a normal one is.
	var chosen: Dictionary=state.message_settings()
	for silent: Array in [["the untouched defaults",SETTINGS.defaults(STATE.rules().pvp_messages)],["메시지 출력 off",{"text":false}],["조롱 off",{"taunt":false}],["no 조롱 text",{"msg":["가","나",""]}],["a line the log would rewrite",{"msg":["가","나","TWILIGHT 최고"]}]]:
		var other: Dictionary=chosen.duplicate(true)
		other.merge(silent[1],true)
		state.set_message_settings(other)
		# Only the release screens rewrite a line.
		FLAGS.release_screens_preview=str(other.msg[2]).begins_with("TWILIGHT")
		popup.tick()
		before=_mock_all()
		check(_shown_popup(popup,ALL+"/Disabled") and _shown_popup(popup,NORMAL+"/Normal"),"%s: only the 전체 조롱 is off" % silent[0])
		if silent[0]=="the untouched defaults":await _shot("12_mockery_no_text")
		await _mock_press(ALL)
		check(_box()==null and _said()==SOURCE.words(42104,"") and _mock_all()==before and window._opponent.mockery_is_open(),"%s: refused, nothing paid: %s" % [silent[0],_said()])
		check(not service.messages.mock(kill.id,at,true,100).ok and _mock_all()==before,"%s: nor by a late 확인" % silent[0])
		check(service.messages.quote(kill.id,at,false).ok,"%s: the normal 조롱 needs no text" % silent[0])
	FLAGS.release_screens_preview=false
	state.set_message_settings(chosen)
	popup.tick()
	check(_shown_popup(popup,ALL+"/Normal"),"with its text the 전체 조롱 is offered again")
	# Every 조롱 asks first and names its price.
	const ASKED: Dictionary={NORMAL:"이 메시지를 상대방의 혈맹원과\n친구들에게 보내시겠습니까?\n비용 : 아데나 2500",ALL:"위 메시지 및 채팅 메시지가\n서버 전체에 보입니다.\n비용 : 다이아 100"}
	for button: String in [NORMAL,ALL]:
		before=_mock_all()
		var area: Control=_node(popup._popup,popup._popup_out,button).get_meta("source_button")._input_area
		# A double touch on the button itself: one question, nothing paid.
		for i: int in range(2):
			_touch(_middle(area),true)
			_touch(_middle(area),false)
			await process_frame
		await frames()
		if not check(_boxes()==1 and _words(_box())==ASKED[button] and str(_box()._title_label.source_lines[0])=="상대방 조롱","it asks: "+(_words(_box()) if _box()!=null else "nothing")):return
		var yes: Control=_box().confirm_button
		check(not Rect2(_middle(yes)-yes.get_global_transform_with_canvas().get_scale()*yes.size*0.5,yes.get_global_transform_with_canvas().get_scale()*yes.size).has_point(_middle(area)),"its 확인 is not under the finger that asked")
		check(_mock_all()==before,"asking costs nothing")
		await _shot("13_ask_normal" if button==NORMAL else "14_ask_global")
		# What lies behind the question takes no touch.
		await _mock_press("Button")
		check(_boxes()==1 and window._opponent.mockery_is_open(),"the 조롱 popup waits behind it")
		await _tap_at(_middle(_box().cancel_button))
		check(_box()==null and _mock_all()==before and window._opponent.mockery_is_open(),"취소 costs nothing and leads back")
		await _mock_press(button)
		if not check(_box()!=null,"asked again"):return
		world.hud.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await frames()
		check(_box()==null and _mock_all()==before and window._opponent.mockery_is_open(),"back closes the question alone and costs nothing")
		# What changed while it was open is checked again.
		await _mock_press(button)
		var kept: Array=[world.gold,_gems()]
		world.gold=2499
		world.inventory[GEM]=99
		before=_mock_all()
		await _confirm(1)
		check(_said()==MESSAGES.words(MESSAGES.NO_ADENA if button==NORMAL else MESSAGES.NO_GEMS) and _mock_all()==before and window._opponent.mockery_is_open(),"spent meanwhile: "+_said())
		world.gold=kept[0]
		world.inventory[GEM]=kept[1]
		popup.tick()
		await _mock_press(button)
		state.now_override+=43200
		before=_mock_all()
		await _confirm(1)
		check(_said()==MESSAGES.words(MESSAGES.LATE) and _mock_all()==before,"too late meanwhile: "+_said())
		state.now_override-=43200
		popup.tick()
		# A failed write, pressed twice.
		world.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary) -> Error:return ERR_FILE_CANT_WRITE
		before=_mock_all()
		await _mock_press(button)
		if not check(_box()!=null,"asked before the failed save"):return
		await _confirm(2)
		check(_box()==null and _said()==MESSAGES.words(MESSAGES.FAILED) and _mock_all()==before and not world.quest_service.save_blocked and window._opponent.mockery_is_open(),"a failed save charges nothing: "+_said())
		world.equipment_collections.test_save_writer=Callable()
	check(NOTICE._pack_of(world)!=null and _banner()==null and _notices().is_empty(),"and none of it shows a 조롱")
	# Paid: two touches on 확인 at once pay once.
	before=_mock_all()
	await _mock_press(NORMAL)
	if not check(_box()!=null,"the question"):return
	await _confirm(2)
	var after: Array=_mock_all()
	check(after[0]==before[0]-2500 and after[1]==before[1] and int(_saved().gold)==after[0],"2500 아데나 once, in the written save: %d" % (before[0]-after[0]))
	check(after.slice(2,6)==before.slice(2,6),"no record, grudge or score changed")
	check(_box()==null and not window.is_open() and _banner()!=null and _bubble(world.player)=="겨우 그 정도인가","the field shows the banner and the message: "+_bubble(world.player))
	check(not world.hud.log_history[-1].contains(kill.name+", "),"a normal 조롱 is no chat message")
	await _wait(0.6)
	var banner: Node2D=_banner()
	check(banner!=null and banner.source_nodes[BANNER_LABEL].is_visible_in_tree() and banner.source_nodes[BANNER_LABEL].get_global_transform_with_canvas().origin.x<root.size.x and "\n".join(banner.source_nodes[BANNER_LABEL].get_meta("source_text").source_lines)==line,"the banner says who fell")
	for part: String in ["a","b","c"]:await _shot("15_banner_"+part,2)
	await _wait(3.2)
	check(_banner()==null and _notices().is_empty(),"and then nothing is left")
	# 전체 조롱.
	if not await _open_mockery(at):return
	before=_mock_all()
	await _mock_press(ALL)
	if not check(_box()!=null,"the question"):return
	await _confirm(2)
	after=_mock_all()
	check(after[1]==before[1]-100 and after[0]==before[0] and int(_saved().inventory[GEM])==after[1],"100 다이아 once: %d" % (before[1]-after[1]))
	check(after.slice(2,6)==before.slice(2,6),"and nothing else changed")
	check(world.hud.log_history[-1]=="%s: %s, 겨우 그 정도인가" % [me,kill.name],"with its chat message: "+world.hud.log_history[-1])
	await _wait(3.3)
	# A question that outlives its popup sends nothing.
	if not await _open_mockery(at):return
	before=_mock_all()
	await _mock_press(ALL)
	check(_box()!=null,"the last question")
	window._close_requested()
	await frames()
	if _box()!=null:await _confirm(1)
	check(_box()==null and _mock_all()==before and _banner()==null,"no popup, no 조롱")
	# Back from the 조롱 goes to the detail.
	if not await _open_mockery(at):return
	world.hud.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames()
	check(not window._opponent.mockery_is_open() and window._opponent.is_open(),"back closes the 조롱 first")
	window._close_requested()
	await frames()
	check(not window._opponent.is_open(),"closing the PVP북 takes its popups along")

func _shown_popup(popup: Object, path: String) -> bool:
	var node: Node2D=_node(popup._popup,popup._popup_out,path)
	return node!=null and node.is_visible_in_tree()

## Label under Fx_Pvp_Provoke_Ally.
const BANNER_LABEL=3024

func _banner() -> Node:
	var node: Node=world.hud.original_main_ui_controller._coordinates.get_node_or_null("PvpMockeryBanner")
	return node if node!=null and not node.is_queued_for_deletion() else null

## Without the popups' scenes the window is as before.
func _missing() -> void:
	if not await _open_book():return
	var scenes: Dictionary=window._pack.manifest.scenes
	var kept: Dictionary={}
	for member: String in [OPTION.MEMBER,OPPONENT.MEMBER,NOTICE.BANNER]:
		kept[member]=scenes[member]
		scenes.erase(member)
	window._stage()
	await frames()
	check(window.is_open() and _node(window._scene,window._out,BOOK.A+"Btn_Message")==null,"no button without its popup")
	var key: String=window._list_keys.record
	var row: Node2D=window._scrolls[key].mounted.values()[0]
	await _tap_at(_middle(_node(row,row.get_meta("pvp_book_row").out,"Panel/Button").get_meta("source_button")._input_area))
	check(window.is_open() and not window._sheet_open(),"a row stays text")
	check(NOTICE.banner(world,"가")==null,"no banner")
	scenes.merge(kept)
	window._close_requested()
	await frames()

func _restart() -> void:
	check(world._save_game_durable(true)==OK,"the last save")
	var wanted: Dictionary=state.message_settings()
	var book: Array=state.state.pvp_book.duplicate(true)
	var purse: Array=[world.gold,_gems()]
	service=null
	state=null
	window=null
	world.queue_free()
	world=null
	await frames(8)
	ACCOUNT.session={"path":"-","id":"-"}
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	await QA.wait_for_aden_source(self,world)
	ACCOUNT.session={}
	world.save_timer=-100000
	var back: Object=world.ai_users.state
	check(back.message_settings()==wanted and back.state.pvp_book==book and [world.gold,_gems()]==purse,"settings, details and purse come back after a restart: "+str(back.message_settings()))

func _run() -> void:
	if not PRESENCE.definitions():
		print("PVP_MESSAGES_MAIN_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures},false,"PVP 메시지 설정 on actual Main")))
		quit(0)
		return
	root.size=Vector2i(2000,897)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world),"actual Main entry")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	_save_file=world.save_path()
	if FileAccess.file_exists(_save_file):_save_before=FileAccess.get_file_as_bytes(_save_file)
	_tables()
	_setup()
	if check(world.hud.original_main_ui_controller!=null,"the original UI is mounted"):
		for part: Callable in [_options,_fights,_details,_mockery,_missing,_restart]:
			if failures.is_empty():await part.call()
	service=null
	state=null
	window=null
	world.queue_free()
	world=null
	await frames()
	if _save_before.is_empty():DirAccess.remove_absolute(_save_file)
	else:FileAccess.open(_save_file,FileAccess.WRITE).store_buffer(_save_before)
	print("PVP_MESSAGES_MAIN_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
