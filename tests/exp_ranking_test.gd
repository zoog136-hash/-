extends SceneTree
## 랭킹 rules without the original pack (scripts/ai_users/exp_ranking.gd and its
## hooks in ai_user_state) over a small rank table: the order, the 05:01 KST
## refresh, days away, a clock set back, cumulative bonuses, the marks, class
## boards, the save and its damaged forms, users who are gone, and the cost.
const STATE=preload("res://scripts/ai_users/ai_user_state.gd")
const RANKING=preload("res://scripts/ai_users/exp_ranking.gd")
const RANK_WEIGHT=preload("res://scripts/ai_users/rank_weight523.gd")
const REGEN_WEIGHT=preload("res://scripts/loot/regen_weight523.gd")
const STAT_EFFECTS=preload("res://scripts/progression/stat_effects523.gd")
const PASSIVE_ITEMS=preload("res://scripts/loot/patch523_passive_items.gd")
const SAVE_TEXT=preload("res://scripts/save/save_json.gd")
## Thursday 2026-12-24 05:01 KST.
const TURN=1798056060
const DAY=86400
const TABLES={"count":100,
	"server":[
		{"id":34,"max":100,"slot":0,"class_id":1,"name":"랭크 1단계","on":1,"off":2,"values":{"strFlat":1},"lines":["STR +1"],"unapplied":[]},
		{"id":44,"max":100,"slot":0,"class_id":2,"name":"랭크 1단계","on":3,"off":4,"values":{"dexFlat":1},"lines":["DEX +1"],"unapplied":[]},
		{"id":24,"max":60,"slot":1,"class_id":0,"name":"랭크 2단계","on":5,"off":6,"values":{"pvp_damage_reduction":2},"lines":["PVP 대미지 리덕션 +2"],"unapplied":[]},
		{"id":14,"max":30,"slot":2,"class_id":0,"name":"랭크 3단계","on":7,"off":8,"values":{"hpmp_regen_over_weight":1,"pvp_melee_damage":2},"lines":["무게 50%","PVP +2"],"unapplied":[]},
		{"id":4,"max":10,"slot":3,"class_id":0,"name":"랭크 4단계","on":9,"off":10,"values":{"attack_over_weight":1,"hp_flat":100},"lines":["무게 82%","Max HP +100"],"unapplied":[]}],
	"classes":{1:[
		{"id":314,"max":10,"slot":0,"class_id":1,"name":"클래스 랭크 1단계","on":1,"off":2,"values":{"strFlat":1},"lines":["STR +1"],"unapplied":[]},
		{"id":284,"max":3,"slot":1,"class_id":0,"name":"클래스 랭크 2단계","on":5,"off":6,"values":{"pvp_damage_reduction":2},"lines":["PVP 대미지 리덕션 +2"],"unapplied":[]}]},
	"buffs":[{"max":10,"id":288,"row":{"ID":288},"name":"랭크 4단계"},{"max":30,"id":285,"row":{"ID":285},"name":"랭크 3단계"},{"max":60,"id":282,"row":{"ID":282},"name":"랭크 2단계"},{"max":100,"id":279,"row":{"ID":279},"name":"랭크 1단계"}],
	"class_buff":{"max":0,"id":52684,"row":{"ID":52684},"name":"클래스 랭크"}}
var checks: int=0
var failures: Array[String]=[]
var _wrong: int=0

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("EXP_RANKING_FAIL: ",label)

func _initialize() -> void:
	_run.call_deferred()

## 24 AI users ai1 (level 90) .. ai24 (67) and the 76 of the ranking, all below
## them, every one a knight; the player has no place of his own yet.
func _state(at: int=TURN-3600) -> Object:
	var state=STATE.new()
	state.exp_ranking.tables=TABLES
	state.now_override=at
	state.player_level=50
	var rng:=RandomNumberGenerator.new()
	rng.seed=3
	for i: int in range(24):
		var who: Dictionary=state.create_member(60,rng)
		who.merge({"level":90-i,"exp":0,"class_id":"knight","clan":""},true)
	state.rank_users.ensure(state)
	var n: int=0
	for who: Dictionary in state.rank_users.users.values():
		n+=1
		who.merge({"level":60-n/4,"class_id":"knight","clan":""},true)
	return state

func _second(state: Object, share: float=0.5, class_id: int=1) -> bool:
	state.tick(1.0)
	return state.exp_ranking_due and state.publish_exp_ranking(class_id,share)

func _daily() -> void:
	var date: Dictionary=Time.get_datetime_dict_from_unix_time(TURN+9*3600)
	check([date.day,date.hour,date.minute]==[24,5,1],"the refresh time is 05:01 in Korea")
	var state: Object=_state()
	var ranking: Object=state.exp_ranking
	check(not _second(state) and ranking.order.is_empty() and ranking.rank("player")==0 and ranking.day>=0,"before the first refresh nobody has a rank")
	check(ranking.next_refresh(state.now())==TURN and ranking.next_refresh(TURN)==TURN+DAY,"the next refresh")
	state.now_override=TURN-1
	check(not _second(state),"not one second early")
	state.now_override=TURN
	check(_second(state) and ranking.order.size()==100,"05:01 ranks a hundred of the 101")
	check(ranking.rank("ai1")==1 and ranking.rank("ai24")==24 and ranking.rank("player")>24,"by level: "+str(ranking.rank("player")))
	var version: int=ranking.version
	state.player_level=99
	for i: int in range(30):
		state.now_override+=2800
		check(not _second(state) and ranking.version==version,"the order stands still in between")
	state.now_override=TURN+DAY
	check(_second(state) and ranking.rank("player")==1 and ranking.rank_before("player")>24 and ranking.rank_before("ai1")==1 and ranking.rank("ai1")==2,"the next day the player is first, with the ranks before")
	version=ranking.version
	state.now_override=TURN+DAY*9+77
	check(_second(state) and ranking.version==version+1 and not _second(state) and ranking.version==version+1,"eight days away are one refresh")
	# The clock goes back, and forth on the same day.
	state.now_override-=DAY*5
	for i: int in range(5):check(not _second(state) and ranking.version==version+1,"a clock set back refreshes nothing")
	state.now_override+=3600
	check(not _second(state),"nor later that day")
	state.now_override=ranking.next_refresh(state.now())
	check(_second(state) and not _second(state) and ranking.version==version+2,"the next 05:01 of the present clock refreshes once")
	var lone=STATE.new()
	lone.exp_ranking.tables=TABLES
	lone.now_override=TURN-10
	lone.tick(1.0)
	lone.now_override=TURN+10
	lone.tick(1.0)
	check(lone.exp_ranking_due and not lone.publish_exp_ranking(1,0.0) and lone.exp_ranking.order.is_empty(),"without AI users the refresh waits")
	lone.tick(1.0)
	check(lone.exp_ranking_due,"and stays due")

func _order() -> void:
	var state: Object=_state(TURN)
	state.player_level=90
	state.state.roster.ai2.level=90
	state.state.roster.ai2.exp=STATE.exp_need(90)*3/4
	state.state.roster.ai3.level=90
	state.exp_ranking.day=0
	check(_second(state,0.5) and state.exp_ranking.board().slice(0,4)==["ai2","player","ai1","ai3"],"equal levels: the share of the next level, then the id: "+str(state.exp_ranking.board().slice(0,4)))
	state.state.roster.ai3.level=91
	state.now_override+=DAY
	_second(state,0.5)
	state.state.roster.ai3.level=90
	state.now_override+=DAY
	_second(state,0.5)
	check(state.exp_ranking.rank("ai3")==3 and state.exp_ranking.rank("ai1")==4,"an exact tie keeps the previous order")
	var share: float=state.rank_users.exp_share("r5")
	var other: Object=_state(TURN)
	other.import_state(JSON.parse_string(JSON.stringify(state.export_state())))
	check(share>=0.0 and share<1.0 and other.rank_users.exp_share("r5")==share and state.rank_users.users.keys().any(func(id: String) -> bool:return state.rank_users.exp_share(id)!=share),"a ranking user's share is his own and the same after a load")

func _bonuses() -> void:
	var state: Object=_state(TURN)
	var ranking: Object=state.exp_ranking
	ranking.day=0
	# [level, server rank, values, buff ids]; every other user is a knight.
	for want: Array in [[99,1,{"strFlat":2,"pvp_damage_reduction":4,"hpmp_regen_over_weight":1,"pvp_melee_damage":2,"attack_over_weight":1,"hp_flat":100},["exp_rank_288","exp_rank_52684"]],
			[80,11,{"strFlat":1,"pvp_damage_reduction":2,"hpmp_regen_over_weight":1,"pvp_melee_damage":2},["exp_rank_285"]],
			[58,0,{},[]],[40,0,{},[]]]:
		state.player_level=want[0]
		state.now_override+=DAY
		check(_second(state,0.999),"a day passes")
		var place: int=ranking.rank("player")
		if want[1]==11:check(place==11,"level 80 with the larger share stands eleventh: "+str(place))
		if want[0]>=80:check(ranking.bonuses("player").values==want[2] and ranking.player_rows().keys()==want[3],"rank %d adds up its slots: %s" % [place,str(ranking.bonuses("player").values)])
		elif place>0:
			var limit: int=60 if place<=60 else 100
			check(place>30 and ranking.bonuses("player").values==({"strFlat":1,"pvp_damage_reduction":2} if limit==60 else {"strFlat":1}) and ranking.player_rows().keys()==["exp_rank_%d" % (282 if limit==60 else 279)],"rank %d: %s" % [place,str(ranking.bonuses("player").values)])
		else:check(ranking.bonuses("player").values.is_empty() and ranking.player_rows().is_empty() and ranking.buff_value("player","strFlat")==0,"outside the hundred nothing is held")
	check(ranking.rank("player")==0,"level 40 is the 101st")
	check(state.ranking.buff_value("ai1","pvp_damage_reduction")==4 and state.ranking.buff_value("ai20","pvp_damage_reduction")==2,"the AI users' own values through the one owner")
	check(RANKING.shown_lines(ranking.bonuses("ai1").server)[-2]=="무게 82%" and RANKING.shown_lines([{"lines":["다른 혜택"],"unapplied":["다른 혜택"]}])[0]=="다른 혜택 (적용되지 않음)","only a bonus without a receiver says so")
	# Only a change of the player's own bonuses asks for new stats.
	for step: Array in [[99,true],[98,false],[80,true],[79,false],[40,true],[40,false]]:
		state.player_level=step[0]
		state.now_override+=DAY
		_second(state,0.999)
		check(state.exp_ranking_changed==step[1],"level %d changes the bonuses: %s" % step)
	# Another class: his class board, its main stat, and no double place.
	state.player_level=99
	state.now_override+=DAY
	_second(state,0.5,2)
	check(ranking.class_of("player")==2 and ranking.rank("player",true)==1 and ranking.board(2)==["player"] and not ranking.board(1).has("player") and ranking.rank("ai1",true)==1 and ranking.buff_value("player","dexFlat")==1 and ranking.buff_value("player","strFlat")==0,"a class change moves him to the other board")
	check(ranking.slots("player",true)==[{},{},{},{}] and ranking.slots("ai1",true)[2].is_empty() and not ranking.slots("ai1",false)[3].is_empty(),"the slots of a row")
	check(ranking.rank_before("player",true)==0 or ranking.rank_before("player")>0,"the marks survive it")

class FakeWorld extends Node:
	var ai_users: Object
	var original_skills: Variant=null
	var equipment_effects: Dictionary={}
	var weight: int=60
	func _inventory_total_weight() -> int:return weight
	func _carrying_capacity() -> int:return 100
	var ui_preferences: Dictionary={}
	var source_item_regen_elapsed: float=0.0
	var hud: Object=self
	var hp: int=10
	var mp: int=10
	func _effective_max_hp() -> int:return 100
	func _effective_max_mp() -> int:return 100
	func append_log(_text: String) -> void:pass
	func _refresh_combat_hud() -> void:pass
	func _request_deferred_save() -> void:pass

class FakeService extends RefCounted:
	var state: Object

func _weight() -> void:
	var world:=FakeWorld.new()
	world.equipment_effects={"source_item_passives":{"RegenHP":5}}
	PASSIVE_ITEMS.tick(world,30.0)
	check(not RANK_WEIGHT.keeps_recovery(world) and not STAT_EFFECTS.weight_permits(world,{}) and REGEN_WEIGHT.stopped(world) and world.hp==10,"half the weight stops recovery")
	var state: Object=_state(TURN)
	state.exp_ranking.day=0
	state.player_level=99
	world.ai_users=FakeService.new()
	world.ai_users.state=state
	check(not STAT_EFFECTS.weight_permits(world,{}),"also without a rank")
	_second(state)
	PASSIVE_ITEMS.tick(world,30.0)
	check(RANK_WEIGHT.keeps_recovery(world) and STAT_EFFECTS.weight_permits(world,{}) and not REGEN_WEIGHT.stopped(world) and world.hp==15,"not for the first thirty, in all three weight rules")
	world.ai_users=null
	world.free()

func _saves() -> void:
	var state: Object=_state(TURN-60)
	check(not state.export_state().has(STATE.EXP_RANKING_KEY),"nothing is saved before the ranking is seen")
	state.tick(1.0)
	check(state.export_state()[STATE.EXP_RANKING_KEY].rows.is_empty(),"the first day is saved without a rank")
	state.now_override=TURN+5
	state.player_level=75
	_second(state)
	state.now_override+=DAY
	state.player_level=85
	_second(state)
	var ranking: Object=state.exp_ranking
	var first: Dictionary=state.export_state()
	var second: Dictionary=state.export_state()
	check(is_same(first.exp_rank.rows,ranking.order) and is_same(second.exp_rank.rows,first.exp_rank.rows) and first.exp_rank.rows.is_read_only() and first.exp_rank.prev.is_read_only(),"a save shares the order")
	var text: Dictionary=JSON.parse_string(JSON.stringify(first))
	var again: Object=_state(state.now())
	again.import_state(text)
	check(again.exp_ranking.order==ranking.order and again.exp_ranking.before==ranking.before and again.exp_ranking.day==ranking.day and again.exp_ranking.bonuses("player")==ranking.bonuses("player"),"and loads as it was")
	check(not _second(again),"a load on the same day does not refresh")
	# Several days away.
	again.import_state(text)
	again.now_override+=DAY*4
	check(_second(again) and not _second(again),"days away: one refresh after the load")
	# Old and damaged saves.
	var broken: Dictionary=text.duplicate(true)
	broken.erase(STATE.EXP_RANKING_KEY)
	again.import_state(broken)
	check(again.exp_ranking.order.is_empty() and again.exp_ranking.day<0 and again.state.roster.size()==24,"an old save opens without a rank")
	for value: Variant in [null,7,"x",[],{},{"v":2},{"v":1,"day":"x"},{"v":1,"day":-4,"rows":{},"prev":3},{"v":1,"day":1.5,"rows":[1,[],["ai1"],["ai1","x"],["nobody",1],[4,1]]}]:
		broken[STATE.EXP_RANKING_KEY]=value
		again.import_state(JSON.parse_string(JSON.stringify(broken)))
		check(again.exp_ranking.board().is_empty() and again.exp_ranking.day<0 and again.exp_ranking.buff_value("player","strFlat")==0 and again.state.roster.size()==24 and again.rank_users.users.size()==76,"damaged: "+str(value))
		check(not _second(again),"and it starts with the present day")
	broken=text.duplicate(true)
	broken.exp_rank.rows[2]="?"
	broken.exp_rank.rows[5]=broken.exp_rank.rows[4]
	broken.exp_rank.rows[6][1]=-1
	broken.exp_rank.prev="?"
	again.import_state(broken)
	check(again.exp_ranking.board().size()==97 and again.exp_ranking.rank("ai2")==ranking.rank("ai2") and again.exp_ranking.rank("ai20")==ranking.rank("ai20") and again.exp_ranking.rank_before("ai2")==0,"damaged entries leave their own places empty")
	broken=text.duplicate(true)
	broken.roster.erase("ai4")
	broken.rank_users.list.erase("r9")
	again.import_state(broken)
	check(again.exp_ranking.rank("ai4")==0 and again.exp_ranking.rank("ai5")==ranking.rank("ai5") and not again.exp_ranking.board().has("ai4") and again.rank_users.users.size()==76,"a user who is gone leaves his place empty")
	again.now_override+=DAY
	check(_second(again) and again.exp_ranking.order.size()==100 and not again.exp_ranking.ranks.has("ai4") and again.exp_ranking.board().size()==100,"until the next refresh")
	# Another character's save after this one.
	again.reset()
	check(again.exp_ranking.order.is_empty() and again.exp_ranking.day<0 and not again.exp_ranking_due and again.exp_ranking.player_rows().is_empty(),"another character starts with his own ranking")

func _worker() -> void:
	var state: Object=_state(TURN)
	state.exp_ranking.day=0
	_second(state)
	state.now_override+=DAY
	_second(state)
	var data: Dictionary={"ai_users":state.export_state(),"level":80}
	var plain: String=JSON.stringify(data,"",true,true)
	var worker:=Thread.new()
	worker.start(func() -> void:
		for i: int in range(300):
			if SAVE_TEXT.stringify(data)!=plain:_wrong+=1)
	var here: int=0
	for i: int in range(300):
		if JSON.stringify(data,"",true,true)!=plain:here+=1
	worker.wait_to_finish()
	check(_wrong==0 and here==0 and data.ai_users.exp_rank.rows.is_read_only(),"the save worker and the main thread write the same bytes: %d %d" % [_wrong,here])
	var bytes: int=JSON.stringify(data.ai_users.exp_rank).length()
	check(bytes<8000,"the ranking adds %d bytes" % bytes)

func _cost() -> void:
	var state: Object=_state(TURN)
	state.exp_ranking.day=0
	state.tick(1.0)
	var from: int=Time.get_ticks_usec()
	state.publish_exp_ranking(1,0.5)
	var daily: int=Time.get_ticks_usec()-from
	from=Time.get_ticks_usec()
	for i: int in range(1000):state.exp_ranking.due(state.now_override)
	var second: float=(Time.get_ticks_usec()-from)/1000.0
	from=Time.get_ticks_usec()
	for i: int in range(1000):state.ranking.buff_value("player","strFlat")
	var read: float=(Time.get_ticks_usec()-from)/1000.0
	from=Time.get_ticks_usec()
	for i: int in range(1000):state.exp_ranking.export_state()
	var saved: float=(Time.get_ticks_usec()-from)/1000.0
	print("EXP_RANKING_COST ",JSON.stringify({"daily_us":daily,"due_us":second,"buff_value_us":read,"export_us":saved,"save_bytes":JSON.stringify(state.exp_ranking.export_state()).length()}))
	check(daily<20000 and second<50.0 and read<50.0 and saved<50.0,"the daily step and the reads stay small")

func _run() -> void:
	_daily()
	_order()
	_bonuses()
	_weight()
	_saves()
	_worker()
	_cost()
	# Without any table nothing ranks and nothing is saved.
	var state: Object=_state(TURN)
	state.exp_ranking.tables={}
	if not state.exp_ranking.available():
		state.tick(1.0)
		check(not state.exp_ranking_due and not state.export_state().has(STATE.EXP_RANKING_KEY),"without the original rows there is no ranking")
	print("EXP_RANKING_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
