extends SceneTree
## The PVP 메시지 설정 and the 상세 of a PvP record without the original pack:
## defaults, damaged values, old saves, what a record keeps of a kill, a death
## and a 도움, and that nothing of it touches the fight or the ranking.
const STATE=preload("res://scripts/ai_users/ai_user_state.gd")
const SETTINGS=preload("res://scripts/ai_users/pvp_message_settings.gd")
const MESSAGES=preload("res://scripts/ai_users/pvp_messages.gd")
const SOURCE=preload("res://scripts/ai_users/pvp_message_source523.gd")
const BASE=1797973200
var checks: int=0
var failures: Array[String]=[]

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("PVP_MESSAGES_FAIL: ",label)
	return ok

func _initialize() -> void:
	_settings()
	_damaged()
	_records()
	_texts()
	print("PVP_MESSAGES_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func _state(users: int=0) -> Object:
	var state=STATE.new()
	state.now_override=BASE
	var rng:=RandomNumberGenerator.new()
	rng.seed=5
	for i: int in range(users):state.create_member(60,rng)
	for id: String in state.state.roster:state.state.roster[id].clan=""
	return state

func _settings() -> void:
	var state: Object=_state()
	var first: Dictionary=state.message_settings()
	check(first=={"pvp":true,"taunt":true,"emote":true,"text":false,"effect":1,"em":[6,5,3],"msg":["","",""]},"the defaults: "+str(first))
	check(not state.export_state().has(SETTINGS.KEY),"a default setting adds nothing to the save")
	first.em[0]=4
	first.msg[2]="  조롱\n글  "
	check(state.message_settings().em[0]==6,"a read setting is a copy")
	first.text=true
	state.set_message_settings(first)
	var saved: Dictionary=JSON.parse_string(JSON.stringify(state.export_state()))
	check(saved.has(SETTINGS.KEY),"a changed setting is saved")
	var again: Object=_state()
	again.import_state(saved)
	check(again.message_settings()==state.message_settings() and again.message_settings().msg[2]=="조롱글" and again.message_settings().em==[4,5,3],"and read again: "+str(again.message_settings()))
	saved.erase(SETTINGS.KEY)
	again.import_state(saved)
	check(again.message_settings()==SETTINGS.defaults(STATE.rules().pvp_messages),"a save without it opens with the defaults")
	state.set_message_settings(SETTINGS.defaults(STATE.rules().pvp_messages))
	check(not state.export_state().has(SETTINGS.KEY),"back to the defaults the key goes")
	check(SETTINGS.line("가".repeat(40))=="가".repeat(16) and SETTINGS.line("a\u200b\n\tb\u2028c")=="a\u200bbc" and SETTINGS.line(12)=="","one line of 16 characters")

func _damaged() -> void:
	var rules: Dictionary=STATE.rules().pvp_messages
	var good: Dictionary={"pvp":false,"taunt":false,"emote":false,"text":true,"effect":3,"em":[3,4,6],"msg":["가","나","다"]}
	check(SETTINGS.clean(good,rules)==good,"a whole setting stays")
	var defaults: Dictionary=SETTINGS.defaults(rules)
	for bad: Array in [["pvp",1],["pvp",null],["taunt","true"],["emote",[]],["text",{}],["effect",0],["effect",4],["effect",1.5],["effect","2"],["effect",NAN],["em",null],["em","6"],["msg",7]]:
		var raw: Dictionary=good.duplicate(true)
		raw[bad[0]]=bad[1]
		var expected: Dictionary=good.duplicate(true)
		expected[bad[0]]=defaults[bad[0]]
		check(SETTINGS.clean(raw,rules)==expected,"%s = %s falls back alone" % [bad[0],str(bad[1])])
	var mixed: Dictionary=good.duplicate(true)
	mixed.em=[9,4.0,"x",3]
	mixed.msg=[null,"나"]
	var read: Dictionary=SETTINGS.clean(mixed,rules)
	check(read.em==[6,4,3] and read.msg==["","나",""],"one bad entry falls back alone: "+str(read))
	for raw: Variant in [null,[],"x",3,{}]:check(SETTINGS.clean(raw,rules)==defaults,"%s is no setting" % str(raw))
	# The record's 상세.
	check(SETTINGS.detail({"a":[["player",120.0,12.0],["ai1",5,-3],["ai2",null,4],["",1,1],[3,1,1],["ai3",1],"x"],"x":50.0,"e":0})=={"a":[["player",120,12],["ai1",5,-1],["ai2",-1,4]],"x":50,"e":0},"each number of a detail alone")
	check(SETTINGS.detail({"a":[],"x":-1,"e":"5"})=={} and SETTINGS.detail(null)=={} and SETTINGS.detail({"x":1001})=={},"nothing known stays out")
	var many: Array=[]
	for i: int in range(9):many.append(["ai%d" % i,1,1])
	check(SETTINGS.detail({"a":many}).a.size()==SETTINGS.ATTACKERS_MAX,"at most four rows")

func _fight(state: Object, a: String, b: String) -> void:
	state.on_attack(a,b)
	state.on_attack(b,a)

func _records() -> void:
	var state: Object=_state(4)
	var ids: Array=state.state.roster.keys()
	var player: String=STATE.PLAYER
	_fight(state,player,ids[0])
	state.add_damage(ids[0],player,100)
	state.add_damage(ids[0],player,23)
	var result: Dictionary=state.on_kill(player,ids[0],60,{"x":50})
	var detail: Dictionary=state.state.pvp_book[-1].get("detail",{})
	var points: int=int(result.gains.get(player,0)) if state.ranking.available() else -1
	check(detail=={"a":[[player,123,points]],"x":50},"a kill keeps the damage, the score and the loss: "+str(detail))
	check(state.damage.get(ids[0],{}).is_empty(),"and the fight's damage is cleared as before")
	_fight(state,ids[1],player)
	state.add_damage(player,ids[1],77)
	state.on_kill(ids[1],player,60,{"x":31,"e":12})
	detail=state.state.pvp_book[-1].detail
	check(detail.a[0].slice(0,2)==[ids[1],77] and detail.x==31 and detail.e==12,"a death: "+str(detail))
	state.on_kill(ids[2],player,60)
	if state.ranking.available():check(state.state.pvp_book.size()==2,"no record, no detail within 5 minutes")
	state.now_override+=400
	state.on_kill(ids[2],player,60)
	check(state.state.pvp_book[-1].detail.a[0][1]==-1 and not state.state.pvp_book[-1].detail.has("x"),"unknown stays unknown: "+str(state.state.pvp_book[-1]))
	if state.ranking.available():
		_fight(state,ids[2],ids[3])
		_fight(state,player,ids[3])
		state.add_damage(ids[3],ids[2],500)
		state.add_damage(ids[3],player,60)
		result=state.on_kill(ids[2],ids[3],60,{"x":0})
		var help: Dictionary=state.state.pvp_book[-1]
		check(help.kind=="help" and help.id==ids[3] and help.detail=={"a":[[ids[2],500,int(result.gains[ids[2]])],[player,60,int(result.gains[player])]],"x":0},"a 도움 names the killer first: "+str(help))
	var saved: Variant=JSON.parse_string(JSON.stringify(state.export_state()))
	var again: Object=_state()
	again.now_override=state.now_override
	again.import_state(saved)
	check(again.state.pvp_book==state.state.pvp_book,"the details come back whole")
	saved.pvp_book[0].detail={"a":"x","x":44}
	saved.pvp_book[1].erase("detail")
	again.import_state(saved)
	check(again.state.pvp_book.size()==state.state.pvp_book.size() and again.state.pvp_book[0].detail=={"x":44} and not again.state.pvp_book[1].has("detail"),"a damaged part and an old record open alone")
	# The book stays small: every record full.
	var full: Object=_state(5)
	var who: Array=full.state.roster.keys()
	for i: int in range(120):full._book("kill",who[i%5],{"a":[[player,123456,20],[who[1],123456,3],[who[2],123456,2],[who[3],123456,1]],"x":50,"e":12})
	var with_detail: int=JSON.stringify(full.state.pvp_book).length()
	for record: Dictionary in full.state.pvp_book:record.erase("detail")
	print("PVP_MESSAGES_BYTES ",with_detail," ",JSON.stringify(full.state.pvp_book).length())
	check(full.state.pvp_book.size()==STATE.BOOK_LIMIT and with_detail-JSON.stringify(full.state.pvp_book).length()<16000,"100 full details stay under 16 KB")
	# Same fights with and without settings and detail input: same everything else.
	var plain: Object=_state(4)
	var other: Object=_state(4)
	other.set_message_settings({"text":true,"msg":["가","나","다"],"em":[3,3,4],"effect":2})
	for one: Object in [plain,other]:
		_fight(one,player,ids[0])
		one.add_damage(ids[0],player,10)
		one.on_kill(player,ids[0],60,{} if one==plain else {"x":50})
	other.state.erase(SETTINGS.KEY)
	for one: Object in [plain,other]:one.state.pvp_book[0].erase("detail")
	check(plain.export_state()==other.export_state() and plain.damage==other.damage and plain.purple==other.purple,"messages and details change no fight, grudge or score")
	# A hit costs one dictionary write, as before.
	var from: int=Time.get_ticks_usec()
	for i: int in range(20000):state.add_damage(ids[0],player,5)
	print("PVP_MESSAGES_HIT_US ",(Time.get_ticks_usec()-from)/20000.0)

func _texts() -> void:
	check(MESSAGES.kill_line("아린","레온")=="아린이 레온을 처치하였습니다." and MESSAGES.kill_line("타라","미나")=="타라가 미나를 처치하였습니다.","the kill line reads right: "+MESSAGES.kill_line("아린","레온"))
	check(MESSAGES.chat_name("레온")=="레온, ","the chat prefix")
	check(MESSAGES.ai_choice("ai3")==MESSAGES.ai_choice("ai3"),"an AI user's choice is fixed")
	var seen: Dictionary={}
	for i: int in range(200):seen[MESSAGES.ai_choice("ai%d" % i).effect]=true
	check(seen.size()==3,"and all three effects occur")
	check(SOURCE.max_length()==16 and is_equal_approx(SOURCE.seconds(),3.0),"16 characters, 3 seconds")
