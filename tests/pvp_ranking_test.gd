extends SceneTree
## PVP 랭킹 rules without the original pack (scripts/ai_users/pvp_ranking.gd
## and its hook ai_user_state.on_kill) over a small rank table: scores, the
## record rules, 도움 order, one sort per refresh, the Wednesday 05:00 KST
## boundary, weeks away, the save and its damaged forms, the start score of
## every level band, the gap correction, the extra score, ties, and the AI
## users of the ranking only (rank_users.gd): growth of a 24-user save, names,
## damaged entries, one damaged value of the 24, levels, and the off-field step
## with its frame cost.
const STATE=preload("res://scripts/ai_users/ai_user_state.gd")
const RANKING=preload("res://scripts/ai_users/pvp_ranking.gd")
const DEATH=preload("res://scripts/death/runtime.gd")
## Wednesday 2026-12-23 05:00 KST.
const WEDNESDAY=1797969600
const SAVE_TEXT=preload("res://scripts/save/save_json.gd")
var _wrong: int=0
const TABLES={"refresh_seconds":300,"count":100,"bands":[
	{"min":1,"max":1,"buff_id":10911,"row":{"ID":10911},"name":"랭커 버프 1","values":{"pvp_damage_reduction":5,"free_exp_restoration":3},"lines":["크리티컬 10%","리덕션 +5","무료복구 +3"],"unapplied":["크리티컬 10%"]},
	{"min":2,"max":100,"buff_id":10921,"row":{"ID":10921},"name":"랭커 버프 2","values":{"pvp_damage_reduction":4},"lines":["리덕션 +4"],"unapplied":[]}]}
var checks: int=0
var failures: Array[String]=[]

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("PVP_RANKING_FAIL: ",label)

func _initialize() -> void:
	_run.call_deferred()

func _state(count: int=5, at: int=WEDNESDAY+3600) -> Object:
	var state=STATE.new()
	state.ranking.tables=TABLES
	state.now_override=at
	var rng:=RandomNumberGenerator.new()
	rng.seed=3
	for i: int in range(count):
		var who: Dictionary=state.create_member(60,rng)
		who.clan=""
	return state

func _fight(state: Object, a: String, b: String) -> void:
	state.on_attack(a,b)
	state.on_attack(b,a)

func _kill(state: Object, a: String, b: String, level: int=60) -> Dictionary:
	_fight(state,a,b)
	return state.on_kill(a,b,level)

func _rules() -> void:
	var state: Object=_state()
	check(_kill(state,"player","ai1",44).gains.is_empty() and state.pvp_records().is_empty(),"a victim below level 45 gives no record and no score")
	check(state.has_grudge("ai1","player"),"the grudge of an unrecorded kill stays")
	check(int(_kill(state,"player","ai1").gains.get("player",0))==10 and state.ranking.score("player")==10,"처치 +10")
	check(_kill(state,"player","ai1").gains.is_empty() and state.pvp_records().size()==1,"the same victim within 5 minutes is not recorded")
	state.now_override+=299
	check(_kill(state,"ai2","ai1").gains.is_empty(),"the 5 minutes count per victim, whoever kills")
	state.now_override+=1
	check(int(_kill(state,"ai2","ai1").gains.get("ai2",0))==10,"after 5 minutes the victim counts again")
	state.now_override+=600
	var before: int=state.ranking.score("player")
	check(state.on_kill("player","ai3",60).gains.is_empty() and state.ranking.score("player")==before and state.pvp_records().size()==2,"without mutual combat a kill is recorded but gives no score")
	state.now_override+=600
	state.on_attack("player","ai3")
	check(state.on_kill("player","ai3",60).gains.is_empty(),"one side attacking is not mutual combat")
	state.now_override+=600
	_fight(state,"player","ai3")
	state.now_override+=int(STATE.rule("purple","duration_seconds",30.0))+1
	check(state.on_kill("player","ai3",60).gains.is_empty(),"an ended fight is not mutual combat")
	state.state.roster.ai4.clan="crimson"
	state.state.roster.ai5.clan="silver"
	check(int(state.on_kill("ai4","ai5",60).gains.get("ai4",0))==10,"mutual enemy clans need no counterattack")
	state.now_override+=600
	check(state.on_kill("player","ai4",60).gains.is_empty(),"a clan hostile to the player alone is not a mutual enemy")
	state.now_override+=600
	state.state.declared["crimson"]=state.now()
	check(int(state.on_kill("player","ai4",60).gains.get("player",0))>=10,"a declared war is mutual")
	state.now_override+=600
	state.state.roster.ai2.clan=STATE.PLAYER_CLAN
	var records: int=state.pvp_records().size()
	check(_kill(state,"player","ai2").gains.is_empty() and state.pvp_records().size()==records,"the own clan is neither recorded nor scored")
	check(state.on_kill("monster","player",60).gains.is_empty(),"a monster kill is not PvP")

func _points() -> void:
	var state: Object=_state(6)
	_kill(state,"ai1","ai2")
	_kill(state,"ai1","ai3")
	check(state.ranking.rank("ai1")==0,"no rank before the first refresh")
	state.refresh_ranking()
	check(state.ranking.rank("ai1")==1 and state.ranking.sorts==1,"the refresh ranks the scores")
	# ai1 (rank 1, 20 points) dies with four other attackers.
	state.now_override+=600
	for id: String in ["ai2","ai3","ai4","ai5","player"]:_fight(state,id,"ai1")
	for hit: Array in [["ai2",50],["ai3",90],["player",50],["ai4",10],["ai5",300]]:state.add_damage("ai1",hit[0],hit[1])
	var gains: Dictionary=state.on_kill("ai5","ai1",60).gains
	check(gains=={"ai5":20,"ai3":6,"ai2":4,"player":2,"ai1":-20},"a ranked victim: 처치 10+10, 도움 3+3/2+2/1+1 by damage, a tie to the earlier attacker, the loss stops at 0: "+str(gains))
	check(state.ranking.score("ai1")==0 and not gains.has("ai4"),"only three 도움 score")
	check(state.pvp_totals("player").assists==1 and str(state.pvp_records()[0].kind)=="help","the player's 도움 is counted and recorded")
	check(state.damage.is_empty(),"the damage list ends with the death")
	# The original rule, off here: what the victim holds is shared.
	state=_state(3)
	state.ranking.rules=state.ranking.rules.duplicate(true)
	state.ranking.rules.twilight.merge({"start_scores":[[1,12]],"zero_score_victim_gives_nothing":true},true)
	for id: String in ["ai1","ai3"]:
		_fight(state,id,"ai2")
		state.add_damage("ai2",id,10)
	gains=state.on_kill("ai1","ai2",60).gains
	check(gains=={"ai1":10,"ai3":2,"ai2":-12},"the victim's points are shared 처치 first: "+str(gains))
	state.now_override+=600
	check(_kill(state,"ai1","ai2").gains.is_empty(),"a victim at 0 gives nothing once the rule is on")

func _refresh() -> void:
	var state: Object=_state(5,WEDNESDAY+300*20)
	for i: int in range(4):_kill(state,"player","ai%d" % (i+1))
	check(state.ranking.sorts==0,"a kill never sorts")
	for i: int in range(20):
		state.refresh_ranking()
		state.now_override+=10
	check(state.ranking.sorts==1,"one sort in the first interval")
	_kill(state,"ai5","player")
	state.refresh_ranking()
	check(state.ranking.sorts==1 and state.ranking.rank("ai5")==0 and state.ranking.score("ai5")>0,"the score is live, the order waits")
	state.now_override=WEDNESDAY+300*21
	state.refresh_ranking()
	check(state.ranking.sorts==2 and state.ranking.rank("ai5")>0,"the next interval sorts again")
	state.now_override+=3000
	state.refresh_ranking()
	check(state.ranking.sorts==2,"an unchanged ranking is not sorted")
	check(state.ranking.refresh_left(WEDNESDAY+1)==299 and state.ranking.refresh_left(WEDNESDAY)==300,"time to the next refresh")
	var order: Object=_state(4)
	for pair: Array in [["ai3","ai1"],["ai2","ai4"]]:
		_kill(order,pair[0],pair[1])
		order.now_override+=1
	order.refresh_ranking()
	check(order.ranking.rank("ai3")==1 and order.ranking.rank("ai2")==2,"equal scores: who reached it first")

func _weeks() -> void:
	check(RANKING.week_end(WEDNESDAY-1)==WEDNESDAY and RANKING.week_end(WEDNESDAY)==WEDNESDAY+RANKING.WEEK_SECONDS,"the week turns on Wednesday 05:00 KST")
	var date: Dictionary=Time.get_datetime_dict_from_unix_time(WEDNESDAY+9*3600)
	check(int(date.weekday)==Time.WEEKDAY_WEDNESDAY and int(date.hour)==5 and int(date.minute)==0,"the fixture is a Wednesday 05:00 KST")
	var state: Object=_state(4,WEDNESDAY-600)
	_kill(state,"player","ai1")
	_kill(state,"player","ai4")
	_kill(state,"player","ai2")
	_kill(state,"ai3","player")
	check(state.ranking.buff_value("player","pvp_damage_reduction")==0 and state.ranking.player_effect(state.now()).is_empty(),"no buff in the scoring week")
	var saved: Dictionary=JSON.parse_string(JSON.stringify(state.export_state()))
	state.now_override=WEDNESDAY
	state.tick(1.0)
	check(state.ranking_changed and state.ranking.held_rank("player")==1 and state.ranking.held_rank("ai3")==2,"the boundary freezes the ranks: "+str(state.ranking.held))
	check(state.ranking.score("player")==0 and state.ranking.order.is_empty(),"the scores start again")
	check(state.ranking.buff_value("player","pvp_damage_reduction")==5 and state.ranking.buff_value("ai3","pvp_damage_reduction")==4 and state.ranking.buff_value("ai1","pvp_damage_reduction")==0,"the band of the frozen rank")
	var effect: Dictionary=state.ranking.player_effect(state.now())
	check(effect.remaining==float(RANKING.WEEK_SECONDS) and str(effect.desc).contains("크리티컬 10% (적용되지 않음)") and not str(effect.desc).contains("리덕션 +5 (적용"),"the effect names what is not applied: "+str(effect))
	var frozen: Dictionary=JSON.parse_string(JSON.stringify(state.export_state()))
	state.now_override=WEDNESDAY+RANKING.WEEK_SECONDS
	state.tick(1.0)
	check(state.ranking.held.is_empty() and state.ranking.buff_value("player","pvp_damage_reduction")==0,"a week without scores ends the buff")
	for away: Array in [[saved,WEDNESDAY+10,1,"one boundary while away gives last week's rank"],[saved,WEDNESDAY+RANKING.WEEK_SECONDS+10,0,"two boundaries while away: expired"],
			[frozen,WEDNESDAY+3*86400,1,"the buff survives a restart in its week"],[frozen,WEDNESDAY+RANKING.WEEK_SECONDS,0,"the buff ends at the next boundary"]]:
		var later: Object=_state(0,away[1])
		later.import_state(away[0])
		check(later.ranking.held_rank("player")==away[2],away[3])
	var back: Object=_state(0,WEDNESDAY-RANKING.WEEK_SECONDS)
	back.import_state(frozen)
	back.tick(1.0)
	check(back.ranking.held.is_empty() and back.ranking.week==RANKING.week_of(back.now()),"a clock set back ends the buff and does not stick")

func _saves() -> void:
	var state: Object=_state(4)
	check(not state.export_state().has(STATE.RANKING_KEY),"no key before the first score")
	_kill(state,"player","ai1")
	var data: Dictionary=JSON.parse_string(JSON.stringify(state.export_state()))
	var again: Object=_state(0)
	again.import_state(data)
	check(again.ranking.score("player")==10 and _kill(again,"player","ai1").gains.is_empty(),"scores and the 5 minutes survive the save")
	again.refresh_ranking()
	check(again.ranking.rank("player")==1,"the order is rebuilt after loading")
	var old: Dictionary=data.duplicate(true)
	old.erase(STATE.RANKING_KEY)
	again.import_state(old)
	check(again.ranking.scores.is_empty() and again.state.roster.size()==4,"an older save starts with an empty ranking")
	for broken: Variant in [7,[],"x",{},{"v":2,"week":1,"scores":{},"deaths":{},"held":{"week":1,"ids":[]}},
			{"v":1,"week":1,"scores":{"player":[-5,1]},"deaths":{},"held":{"week":1,"ids":[]}},
			{"v":1,"week":1,"scores":{"player":["a",1]},"deaths":{},"held":{"week":1,"ids":[]}},
			{"v":1,"week":1,"scores":{},"deaths":{"player":null},"held":{"week":1,"ids":[]}},
			{"v":1,"week":1,"scores":{},"deaths":{},"held":{"week":1,"ids":["player","player"]}},
			{"v":1,"week":1.5,"scores":{},"deaths":{},"held":{"week":1,"ids":["nobody"]}}]:
		var damaged: Dictionary=data.duplicate(true)
		damaged[STATE.RANKING_KEY]=broken
		again.import_state(damaged)
		check(again.ranking.scores.is_empty() and again.ranking.held.is_empty() and again.state.roster.size()==4,"damaged ranking starts empty, the roster stays: "+str(broken))
	var without: Object=_state(2)
	without.rank_users.ensure(without)
	without.ranking.tables={}
	without.ranking.rules={}
	without.rank_users.tick(without,{})
	check(without.rank_users.steps==0,"without the original rows no off-field step")
	without.ranking.tables={}
	without.ranking.rules={}
	check(_kill(without,"player","ai1",20).gains.is_empty() and without.pvp_records().size()==1 and without.ranking.scores.is_empty(),"without the original rows the record works as before")

class FakeUsers extends RefCounted:
	var state: Object

class RankWorld extends Node:
	var ai_users:=FakeUsers.new()

func _free_recovery() -> void:
	var service=DEATH.new()
	var host:=RankWorld.new()
	host.ai_users.state=_state(1)
	service.world=host
	service.test_clock=func() -> int: return WEDNESDAY+7200
	service.state.free_day=service._day(WEDNESDAY+7200)
	service.state.free_used=2
	check(service.free_limit()==2 and service.free_remaining()==0,"without a ranker buff the two free recoveries stay")
	host.ai_users.state.ranking.held={"player":1}
	check(service.free_limit()==5 and service.free_remaining()==3,"경험치 일일 무료복구 +3")
	service.state["free_bonus_used"]=1
	check(service.free_remaining()==2,"a used bonus recovery counts")
	check(service.validate(service.state).is_empty(),"the optional key passes the existing save check: "+service.validate(service.state))
	service.state.free_day-=1
	check(service.free_remaining()==5,"a new day restores all")
	host.free()

func _start_scores() -> void:
	for want: Array in [[1,0],[69,0],[70,200],[75,200],[76,500],[80,500],[81,900],[85,900],[86,1500],[90,1500],[91,1500],[99,1500]]:
		var state: Object=_state(3)
		for id: String in ["ai1","ai2"]:state.state.roster[id].level=want[0]
		state.player_level=want[0]
		check(state.ranking.score("ai1")==0,"no score before the first record of the week")
		_kill(state,"ai1","ai2",maxi(45,want[0]))
		check(state.ranking.score("ai1")==want[1]+10 and state.ranking.score("ai2")==maxi(0,want[1]-10),"level %d starts at %d: %s" % [want[0],want[1],str(state.ranking.scores)])
		_fight(state,"player","ai3")
		_fight(state,"ai1","ai3")
		state.add_damage("ai3","player",5)
		state.on_kill("ai1","ai3",60)
		check(state.ranking.score("player")==want[1]+3,"the player's 도움 starts at the same band: %d" % want[0])
	# Once a week: a level up keeps the week's score, the next week starts anew.
	var state: Object=_state(3)
	state.state.roster.ai1.level=75
	_kill(state,"ai1","ai2")
	state.state.roster.ai1.level=86
	state.now_override+=600
	_kill(state,"ai1","ai2")
	check(state.ranking.score("ai1")<=220,"a level up inside the week gives no new start score: %d" % state.ranking.score("ai1"))
	state.now_override=WEDNESDAY+RANKING.WEEK_SECONDS+10
	state.tick(1.0)
	check(state.ranking.score("ai1")==0 and state.ranking.held_rank("ai1")==1,"the boundary clears the score and keeps the rank")
	_kill(state,"ai2","ai1",86)
	check(state.ranking.score("ai1")==1480,"the first death of the new week starts at 1500 and loses the corrected 20: %d" % state.ranking.score("ai1"))

func _correction() -> void:
	var ranking: Object=_state(0).ranking
	for want: Array in [[0,0,10],[100,0,11],[0,100,9],[49,0,10],[50,0,11],[0,50,10],[0,51,9],[1000,0,20],[949,0,19],[950,0,20],[1500,0,20],[1000000,0,20],[0,849,2],[0,900,1],[0,1000,1],[0,1000000,1]]:
		check(ranking.kill_points(want[1],want[0])==want[2],"victim %d, killer %d: +%d, got %d" % [want[0],want[1],want[2],ranking.kill_points(want[1],want[0])])
	var state: Object=_state(2)
	state.state.roster.ai1.level=86
	var gains: Dictionary=_kill(state,"ai1","ai2").gains
	check(gains=={"ai1":1} and state.ranking.score("ai1")==1501 and state.ranking.score("ai2")==0,"a victim under 70 at 0 still gives the corrected score and loses nothing: "+str(gains))
	state.now_override+=600
	gains=_kill(state,"ai2","ai1").gains
	check(gains=={"ai2":20,"ai1":-20},"the weak killer of a strong victim: "+str(gains))

func _ranked(count: int) -> Object:
	var state: Object=_state(count+2)
	state.ranking.advance(state.now())
	for i: int in range(count):state.ranking._write("ai%d" % (i+1),1000-i)
	state.refresh_ranking()
	return state

func _extra_and_repeat() -> void:
	for want: Array in [[1,10],[10,10],[11,0],[12,0]]:
		var state: Object=_ranked(12)
		var victim: String="ai%d" % want[0]
		check(state.ranking.rank(victim)==want[0],"the victim's rank")
		_fight(state,"ai13",victim)
		state.add_damage(victim,"ai13",5)
		check(int(_kill(state,"player",victim).gains.player)==20+want[1] and state.ranking.score("ai13")==(6 if want[1]>0 else 3),"rank %d: extra %d, once" % want)
	# The same victim: once per 5 minutes, also when the clock is set back.
	var state: Object=_state(3)
	var start: int=state.now()
	check(not _kill(state,"player","ai1").gains.is_empty(),"the first kill scores")
	for i: int in range(20):_kill(state,"player","ai1")
	check(state.ranking.score("player")==10,"repeated kills give nothing")
	for back: int in [-1,-299,-300,-301,-86400,-604800]:
		state.now_override=start+back
		check(_kill(state,"player","ai1").gains.is_empty(),"clock set back by %d: no new score" % -back)
	state.now_override+=299
	check(_kill(state,"player","ai1").gains.is_empty(),"the 5 minutes start again after the clock went back")
	state.now_override+=1
	check(not _kill(state,"player","ai1").gains.is_empty(),"and then the victim counts")

func _ties() -> void:
	# Within one second, and against the order of the ids and of the clock.
	var state: Object=_state(8)
	for pair: Array in [["ai7","ai1"],["ai3","ai2"],["ai5","ai4"]]:
		_kill(state,pair[0],pair[1])
	state.now_override-=100
	_kill(state,"ai6","ai8")
	var saved: Dictionary=JSON.parse_string(JSON.stringify(state.export_state()))
	for turn: int in range(2):
		state.now_override+=300
		state.refresh_ranking()
		check(state.ranking.order.map(func(entry: Array) -> String:return entry[0])==["ai7","ai3","ai5","ai6"],"equal scores: who reached it first, also after loading: "+str(state.ranking.order))
		state=_state(0,state.now())
		state.import_state(saved)
	# The one who comes back to the same score reached it later.
	_kill(state,"ai1","ai7")
	state.now_override+=600
	_kill(state,"ai7","ai2")
	state.refresh_ranking()
	check(state.ranking.score("ai7")==10 and state.ranking.rank("ai7")>state.ranking.rank("ai6"),"a score reached again ranks behind: "+str(state.ranking.order))

func _all_names(state: Object) -> Array:
	return state.state.roster.values().map(func(entry: Dictionary) -> String:return entry.name)+state.rank_users.users.values().map(func(entry: Dictionary) -> String:return entry.name)

func _unique(names: Array) -> bool:
	var seen: Dictionary={}
	for text: String in names:seen[text]=true
	return seen.size()==names.size()

func _population() -> void:
	# A save of the version with 24 AI users, with records of every kind.
	var state: Object=_state(24)
	state.player_level=60
	state.state.roster.ai3.merge({"clan":STATE.PLAYER_CLAN,"rank":3,"joined_at":77,"kills":12,"deaths":4,"exp":321},true)
	_kill(state,"player","ai1")
	state.state.declared["wind"]=5
	var old: Dictionary=JSON.parse_string(JSON.stringify(state.export_state()))
	check(not old.has(STATE.RANK_USERS_KEY),"the fixture has 24 AI users only")
	var loaded: Object=_state(0)
	loaded.player_level=60
	loaded.import_state(old)
	check(JSON.stringify(loaded.state.roster)==JSON.stringify(state.state.roster) and loaded.state.next_id==state.state.next_id,"the old 24 keep id, name, level, clan and records")
	check(loaded.rank_users.users.size()==76 and loaded.state.roster.size()==24,"the population is 100: "+str(loaded.rank_users.users.size()))
	check(loaded.pvp_records()==state.pvp_records() and loaded.ranking.score("player")==10 and loaded.state.declared==state.state.declared,"book, score and declarations are kept")
	var names: Array=_all_names(loaded)
	check(_unique(names) and names.size()==100,"100 different names")
	var plain: Array=STATE.rules().name_syllables
	var styled: bool=true
	for text: String in STATE.rules().ranking.off_field.names:
		styled=styled and text.length() in [2,3]
		for letter: String in text:styled=styled and letter in plain
	check(styled and STATE.rules().ranking.off_field.names.size()>=76 and _unique(STATE.rules().ranking.off_field.names),"the listed names use the syllables and lengths of the existing ones")
	for entry: Dictionary in loaded.rank_users.users.values():
		if absi(int(entry.level)-60)>6:check(false,"levels follow the player")
	var first: Dictionary=loaded.export_state()
	var second: Object=_state(0)
	second.import_state(JSON.parse_string(JSON.stringify(first)))
	check(second.rank_users.users==loaded.rank_users.users and second.state==loaded.state and second.ranking.scores==loaded.ranking.scores,"a second load changes nothing")
	# An AI user made later never takes a ranking user's name.
	for i: int in range(30):second.create_member(60,second.rank_users._rng)
	check(_unique(_all_names(second)),"later AI users get other names")
	# Lists that read the roster see the same people as before.
	check(second.state.roster.size()==54 and not second.state.roster.has("r1") and second.clan_members()==["ai3"],"ranking users are not in the roster")
	check(str(second.member("r1").name)==str(loaded.rank_users.users.r1.name) and second.pvp_totals("r1")=={"kills":0,"deaths":0,"assists":0},"the ranking window can read them")
	# Every listed name already taken: new ones are still found.
	var crowded: Object=_state(0)
	for text: String in STATE.rules().ranking.off_field.names:crowded.state.roster["x"+text]={"name":text}
	crowded.rank_users.ensure(crowded)
	check(crowded.rank_users.users.size()==76 and _unique(_all_names(crowded)),"names taken by an old save are not used twice")

func _damaged_users() -> void:
	var state: Object=_state(24)
	state.rank_users.ensure(state)
	state.ranking.advance(state.now())
	state.ranking._write("r5",300)
	state.now_override=WEDNESDAY+7200
	state.refresh_ranking()
	var data: Dictionary=JSON.parse_string(JSON.stringify(state.export_state()))
	var good: Dictionary=data[STATE.RANK_USERS_KEY]
	for broken: Variant in [7,"x",[],{},{"v":2,"at":1,"list":good.list},{"v":1,"at":1,"list":[]},{"v":1,"at":null,"list":good.list},{"v":NAN,"list":{}}]:
		var damaged: Dictionary=data.duplicate(true)
		damaged[STATE.RANK_USERS_KEY]=broken
		var again: Object=_state(0)
		again.import_state(damaged)
		check(JSON.stringify(again.state.roster)==JSON.stringify(state.state.roster) and again.rank_users.users.size()==76 and _unique(_all_names(again)) and again.ranking.score("r5")==300,"damaged ranking users are made again, the 24 and the scores stay: "+str(broken).left(40))
	var one: Dictionary=data.duplicate(true)
	var list: Dictionary=one[STATE.RANK_USERS_KEY].list
	list.r1=null
	list.r2=["","knight",60,"",0,0]
	list.r3=["새이름","none",60,"",0,0]
	list.r4=[good.list.r6[0],"knight",60,"",0,0]
	list.r7[2]=1000
	list.r8[3]="없는혈맹"
	list.r9[4]=-5
	list["r77"]=["남는이름","knight",60,"",0,0]
	list["ai1"]=["가짜","knight",60,"",0,0]
	var again: Object=_state(0)
	again.import_state(one)
	var users: Dictionary=again.rank_users.users
	check(users.size()==76 and _unique(_all_names(again)) and not users.has("r77") and not users.has("ai1"),"only the damaged entries are made again")
	check(users.r7.level==99 and users.r8.clan=="" and users.r9.kills==0 and users.r10==state.rank_users.users.r10,"values are kept in range, good entries as they were")

## One damaged value of the 24 costs that value, never the ranking.
func _damaged_member() -> void:
	var state: Object=_state(24,WEDNESDAY-600)
	state.player_level=60
	state.rank_users.ensure(state)
	for id: String in ["ai1","ai2"]:_kill(state,"player",id)
	_fight(state,"ai7","ai3")
	state.on_kill("ai7","ai3",60)
	for id: String in ["r1","r2"]:state.ranking._write(id,300)
	state.now_override=WEDNESDAY+10
	state.tick(1.0)
	check(state.ranking.held.has("ai7") and state.ranking.held_rank("player")==3,"the fixture holds ranks of every kind: "+str(state.ranking.held))
	_kill(state,"player","ai5")
	var data: Dictionary=JSON.parse_string(JSON.stringify(state.export_state()))
	for key: String in ["gear","level","alignment","exp","pk","kills","deaths","potions","class_id","clan","personality","assists","name",""]:
		for value: Variant in [null,[],{},"x"]:
			var damaged: Dictionary=data.duplicate(true)
			if key.is_empty():damaged.roster.ai7=value
			else:damaged.roster.ai7[key]=value
			var again: Object=_state(0,WEDNESDAY+20)
			again.player_level=60
			again.import_state(damaged)
			var dropped: bool=key.is_empty() or key=="name" and not value is String
			check(again.state.roster.size()==(23 if dropped else 24) and again.rank_users.users==state.rank_users.users,"the others stay: ai7.%s=%s" % [key,str(value)])
			check(again.ranking.held_rank("player")==3 and again.ranking.held_rank("r2")==2 and again.ranking.held.has("ai7")!=dropped and again.ranking.score("player")==10,"held ranks and scores stay: ai7.%s=%s" % [key,str(value)])
			var twice: Object=_state(0,WEDNESDAY+20)
			twice.player_level=60
			twice.import_state(JSON.parse_string(JSON.stringify(again.export_state())))
			check(twice.ranking.held==again.ranking.held and twice.state==again.state,"and through the next save: ai7.%s=%s" % [key,str(value)])
	for key: String in ["next_id","next_request_at"]:data[key]=null
	data.player={"alignment":null,"pk":null,"pvp_kills":7,"pvp_deaths":[],"pvp_assists":null}
	data.joins={"day":null,"count":null}
	data.pvp_book[0].merge({"at":null,"level":null},true)
	var again: Object=_state(0,WEDNESDAY+20)
	again.import_state(data)
	check(again.state.player.pvp_kills==7 and again.state.player.pk==0 and again.pvp_records().size()==3 and again.ranking.held_rank("player")==3,"damaged player, joins and book values fall back alone")

## Ranking users saved far below the player (made before the level was known).
func _low_levels() -> void:
	var state: Object=_state(24)
	state.player_level=1
	state.rank_users.ensure(state)
	state.ranking.advance(state.now())
	state.ranking._write("r4",50)
	state.rank_users.users.r2.level=70
	state.rank_users.users.r3.level=69
	var again: Object=_state(0)
	again.player_level=82
	again.import_state(JSON.parse_string(JSON.stringify(state.export_state())))
	var users: Dictionary=again.rank_users.users
	var fits: bool=true
	for id: String in users:fits=fits and (id=="r2" or absi(int(users[id].level)-82)<=6) and users[id].name==state.rank_users.users[id].name and users[id].class_id==state.rank_users.users[id].class_id
	check(users.size()==76 and fits and users.r2.level==70 and again.ranking.score("r4")==50,"they join the player's range, one within twice the range keeps climbing")
	again.player_level=30
	var kept: Object=_state(0)
	kept.player_level=30
	kept.import_state(JSON.parse_string(JSON.stringify(again.export_state())))
	check(kept.rank_users.users==users,"nobody loses levels")

## A fight nobody saw never takes the player's kill away.
func _unseen_deaths() -> void:
	var state: Object=_state(5)
	check(state.off_field_kill("ai2","ai1") and not state.off_field_kill("ai3","ai1"),"one off-field death in 5 minutes")
	var before: int=state.ranking.score("player")
	check(int(_kill(state,"player","ai1").gains.get("player",0))>=10 and state.ranking.score("player")>before and state.pvp_records().size()==1,"the player's kill right after it scores and is recorded")
	check(_kill(state,"player","ai1").gains.is_empty() and state.pvp_records().size()==1,"the same victim again within 5 minutes does not")
	_kill(state,"player","ai4")
	check(not state.off_field_kill("ai2","ai4"),"a death on the field still holds the off-field fights back")
	state.now_override+=299
	check(not state.off_field_kill("ai3","ai1"),"until the 5 minutes are over")
	state.now_override+=1
	check(state.off_field_kill("ai3","ai1"),"then they count again")

## A save makes only the changed parts again and shares the rest, read-only.
func _shared_save() -> void:
	var state: Object=_state(24)
	state.player_level=80
	for id: String in state.state.roster:state.state.roster[id].level=80
	state.rank_users.ensure(state)
	# Their clans and levels are random: one clan never fights itself, and a
	# level that is 79 already is no change.
	for user: Dictionary in state.rank_users.users.values():
		user.clan=""
		user.level=80
	for i: int in range(1,40):
		state.now_override+=301
		state.off_field_kill("r%d" % i,"r%d" % (i+1))
	var first: Dictionary=state.export_state()
	var second: Dictionary=state.export_state()
	check(is_same(first.rank_users.list,second.rank_users.list) and is_same(first.pvp_rank.scores,second.pvp_rank.scores) and is_same(first.pvp_rank.held.ids,second.pvp_rank.held.ids),"nothing changed, nothing is made again")
	var text: String=JSON.stringify(first)
	state.now_override+=301
	check(state.off_field_kill("r50","r51"),"one more fight")
	state.rank_users.users.r60.level=79
	var third: Dictionary=state.export_state()
	var changed: Array=third.rank_users.list.keys().filter(func(id: String) -> bool:return not is_same(third.rank_users.list[id],first.rank_users.list[id]))
	check(changed==["r50","r51","r60"] and int(third.rank_users.list.r60[2])==79 and third.pvp_rank.scores.has("r50"),"only the changed users are made again: "+str(changed))
	check(JSON.stringify(first)==text,"an earlier save keeps its values")
	var again: Object=_state(0)
	again.now_override=state.now_override
	again.player_level=80
	again.import_state(JSON.parse_string(JSON.stringify(third)))
	check(again.rank_users.users==state.rank_users.users and again.ranking.scores==state.ranking.scores and again.ranking.deaths==state.ranking.deaths,"and loads as it was")
	state.now_override+=RANKING.WEEK_SECONDS
	state.tick(1.0)
	var week: Dictionary=state.export_state()
	check(week.pvp_rank.scores.is_empty() and week.pvp_rank.held.ids.size()==state.ranking.held.size() and not state.ranking.held.is_empty(),"the weekly change is in the next save")

## The save worker writes the shared parts while the main thread writes the same
## ones (a full save beside it). JSON.stringify writes into every read-only
## container it reads, so the worker needs copies of its own (save_json.gd);
## without them the engine stops here.
func _shared_with_worker() -> void:
	var state: Object=_state(24)
	state.player_level=80
	state.rank_users.ensure(state)
	state.ranking.advance(state.now())
	for i: int in range(1,60):state.ranking._write("r%d" % i,i*10)
	state.now_override+=RANKING.WEEK_SECONDS
	state.tick(1.0)
	for i: int in range(1,60):state.ranking._write("r%d" % i,i*10)
	var data: Dictionary={"ai_users":state.export_state(),"level":80}
	var ranked: Dictionary=data.ai_users.pvp_rank
	check(ranked.scores.is_read_only() and ranked.held.ids.is_read_only() and ranked.held.ids.size()>=50 and data.ai_users.rank_users.list.is_read_only(),"the save shares the scores, the frozen ranks and the users")
	var plain: String=JSON.stringify(data,"",true,true)
	_wrong=0
	var worker:=Thread.new()
	worker.start(func() -> void:
		for i: int in range(300):
			if SAVE_TEXT.stringify(data)!=plain:_wrong+=1)
	var here: int=0
	for i: int in range(300):
		if JSON.stringify(data,"",true,true)!=plain:here+=1
	worker.wait_to_finish()
	check(_wrong==0 and here==0,"both threads write the same bytes: %d %d" % [_wrong,here])
	check(ranked.scores.is_read_only() and is_same(state.export_state().pvp_rank.scores,ranked.scores),"the shared parts stay as they were")

func _off_field() -> void:
	var state: Object=_state(24)
	state.player_level=80
	for id: String in state.state.roster:state.state.roster[id].level=80
	state.rank_users.ensure(state)
	var before: Dictionary=state.state.roster.duplicate(true)
	var busy: Dictionary={"ai1":null,"ai2":null,"ai3":null,"ai4":null,"ai5":null}
	var users: Object=state.rank_users
	var worst: int=0
	var total: int=0
	var spent: Array=[]
	for frame: int in range(2000):
		var last: int=state.ranking._changes
		var from: int=Time.get_ticks_usec()
		users.tick(state,busy)
		var cost: int=Time.get_ticks_usec()-from
		if users.steps==1 and (state.ranking._changes!=last or frame==0):spent.append(cost)
		worst=maxi(worst,cost)
		total+=cost
	check(users.steps==1 and state.ranking.scores.size()<=20 and state.ranking.scores.size()>=11,"one step, ten fights: "+str(state.ranking.scores.size()))
	check(spent.size()==11,"one fight per frame: "+str(spent))
	spent.sort()
	check(spent[5]<=1000,"a frame of the step costs at most 1 ms: median %d us" % spent[5])
	print("PVP_RANKING_COST ",JSON.stringify({"step_frame_us":spent,"worst_us":worst,"idle_frame_us":snappedf(float(total)/2000.0,0.01)}))
	state.now_override+=299
	for frame: int in range(50):users.tick(state,busy)
	check(users.steps==1,"not before 5 minutes")
	state.now_override-=100000
	for frame: int in range(50):users.tick(state,busy)
	state.now_override+=299
	for frame: int in range(50):users.tick(state,busy)
	check(users.steps==1,"a clock set back gives no extra step")
	for i: int in range(60):
		state.now_override+=300
		for frame: int in range(12):users.tick(state,busy)
	check(users.steps==61,"one step per 5 minutes")
	state.refresh_ranking()
	check(state.ranking.order.size()>=90,"the ranking fills up: "+str(state.ranking.order.size()))
	check(not state.ranking.scores.keys().any(func(id: String) -> bool:return busy.has(id) or id=="player"),"the users on the field and the player are left out")
	var same: bool=true
	for id: String in before:
		for key: String in before[id]:
			if key not in ["kills","deaths"]:same=same and state.state.roster[id][key]==before[id][key]
	check(same and state.state.grudges.is_empty() and state.pvp_records().is_empty() and state.fights.is_empty(),"nothing but score and 전적 of the 24 changes")
	check(state.ranking.scores.values().all(func(entry: Array) -> bool:return entry[0]>=0 and entry[0]<=3000),"no score below 0 and none runs away")
	var lone: Object=_state(24)
	lone.player_level=30
	for id: String in lone.state.roster:lone.state.roster[id].level=30
	lone.rank_users.ensure(lone)
	lone.rank_users.tick(lone,{})
	lone.rank_users.tick(lone,{})
	check(lone.ranking.scores.is_empty(),"below level 45 nobody scores")
	lone.player_level=80
	var low: int=lone.rank_users.users.r1.level
	lone.now_override+=300
	lone.rank_users.tick(lone,{})
	check(lone.rank_users.users.r1.level==low+1 and lone.state.roster.ai1.level==30,"ranking users follow the player's level, the 24 do not change")

func _run() -> void:
	_rules()
	_points()
	_refresh()
	_weeks()
	_saves()
	_free_recovery()
	_start_scores()
	_correction()
	_extra_and_repeat()
	_ties()
	_population()
	_damaged_users()
	_damaged_member()
	_low_levels()
	_unseen_deaths()
	_shared_save()
	_shared_with_worker()
	_off_field()
	print("PVP_RANKING_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
