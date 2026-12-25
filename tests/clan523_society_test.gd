extends SceneTree
## 혈맹원 · 가입 신청 · 직위 · 적대 · 동맹 · 혈맹 레이드 (clan523_society.gd,
## clan523_raid.gd; user request 2026-12-08). Synthetic rows always run:
## the ClanPolicies limits, ClanMemberRank ranks, join / reject / expel /
## rejoin wait, rank limits, enemy withdraw wait, alliances and the relation
## changes they make, AI applicants, the raid definition join (ClanRaidClass ->
## ClanBossRaidView -> NpcClass.DescId -> NpcAttack, ClanRaidRankReward) and
## save round trip. With the original ZIP installed the real tables are read.
const SOCIETY = preload("res://scripts/clan523/clan523_society.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const RAID = preload("res://scripts/clan523/clan523_raid.gd")
const STATE = preload("res://scripts/ai_users/ai_user_state.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const CLAN = preload("res://scripts/clan523/clan523.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("CLAN523_SOCIETY_FAIL: ", label)
	return condition

func _initialize() -> void: call_deferred("run")

class Rows extends RefCounted:
	var tables: Dictionary = {}
	func rows(table: String) -> Array: return tables.get(table, [])
	func related(table: String, field: String, id: int) -> Array:
		var out: Array = []
		for row: Dictionary in tables.get(table, []):
			if typeof(row.get(field)) in [TYPE_INT, TYPE_FLOAT] and int(row[field]) == id: out.append(row)
		return out

## The clan523 calls the society reads.
class OpenField extends PlayableField:
	var town: Rect2 = Rect2(0, 0, 400, 400)
	func _init() -> void:
		bounds = Rect2(0, 0, 4000, 4000)
		data = {"map_id":"clan_society_test","map_name":"혈맹 시험 필드","monster_spawn":[]}
	func walkable(p: Vector2) -> bool: return bounds.has_point(p)
	func point_clear(_p: Vector2, _padding: float = 24.0) -> bool: return true
	func is_safe(p: Vector2) -> bool: return town.has_point(p)
	func line_clear(_from: Vector2, _to: Vector2) -> bool: return true
	func path(_from: Vector2, to: Vector2) -> PackedVector2Array: return PackedVector2Array([to])
	func region_at(p: Vector2) -> Dictionary: return {"id":"town" if town.has_point(p) else "field","type":"safe" if town.has_point(p) else "combat"}

class FakeClan extends RefCounted:
	var state: Dictionary = {"name":"테스트"}
	func has_clan() -> bool: return not state.is_empty()
	func level() -> int: return 12

func synthetic() -> Rows:
	var src := Rows.new()
	src.tables = {
		"ClanPolicies":[{"Name":"JoinLevelCondition","Value":30.0},{"Name":"MaxMemberCount","Value":4.0},{"Name":"MaxEnterMemberCount","Value":3.0},
			{"Name":"MaxTodayJoinMemberCount","Value":50.0},{"Name":"RejoinDuration","Value":1440.0},{"Name":"MaxEnemyClanCount","Value":2.0},
			{"Name":"MaxAllyClanCount","Value":30.0},{"Name":"EnemyDiplomacyDeleteTimeLimit","Value":86400.0},
			{"Name":"ClanRaidRankMax","Value":3.0},{"Name":"ClanPartyMaxSize","Value":15.0}],
		"ClanMemberRankType":[{"ID":1.0,"Name":"Owner","DescID":1.0},{"ID":2.0,"Name":"Sergeant","DescID":2.0},{"ID":3.0,"Name":"PrivateFirstClass","DescID":3.0},
			{"ID":4.0,"Name":"Corporal","DescID":4.0},{"ID":6.0,"Name":"Private","DescID":6.0}],
		"ClanMemberRank":[{"ID":1.0,"ClanMemberRankTypeID":1.0,"MemberCount":1.0,"Priority":1.0},{"ID":2.0,"ClanMemberRankTypeID":2.0,"MemberCount":1.0,"Priority":2.0},
			{"ID":3.0,"ClanMemberRankTypeID":3.0,"MemberCount":0.0,"Priority":3.0},{"ID":4.0,"ClanMemberRankTypeID":4.0,"MemberCount":0.0,"Priority":-1.0}],
		"DescData_Korean":[{"ID":1.0,"Description":"군주"},{"ID":2.0,"Description":"수호"},{"ID":3.0,"Description":"일반"},{"ID":4.0,"Description":"정예"},
			{"ID":6.0,"Description":"수련"},{"ID":500.0,"Description":"지옥의 교도관"},{"ID":600.0,"Description":"차원의 열쇠"},{"ID":700.0,"Description":"[엠블럼] 지옥의 정복자"}],
		"ClanRaidClass":[{"ID":1.0,"Name":"지옥의 교도관","Cost":1.0,"MinClanLevel":10.0,"BossRaidID":282.0,"CostItemClassID":8102.0,"GradeDesc":"일반","ViewOrder":1.0,"ServerLimitsetID":0.0,"IsEnabled":true},
			{"ID":151.0,"Name":"[레거시] 암흑룡 할파스","Cost":1.0,"MinClanLevel":1.0,"CostItemClassID":344701.0,"GradeDesc":"신화","ViewOrder":1.0,"ServerLimitsetID":772.0,"IsEnabled":true},
			{"ID":9.0,"Name":"꺼진 레이드","Cost":1.0,"MinClanLevel":1.0,"CostItemClassID":8102.0,"ViewOrder":9.0,"ServerLimitsetID":0.0,"IsEnabled":false}],
		"ClanBossRaidView":[{"ID":1.0,"DescId":500.0,"TimeLimit":3600.0},{"ID":151.0,"DescId":501.0,"TimeLimit":3600.0}],
		"NpcClass":[{"ID":44733.0,"Name":"[혈맹레이드]BOSS_지옥의 교도관","DescId":500.0,"HP":200000.0,"MP":6423.0,"AC":-82.0,"MR":80.0,"Exp":0.0,"TestNPC":false},
			{"ID":44783.0,"Name":"[혈맹레이드][지옥의교도관]지옥의 구울","DescId":500.0,"HP":100.0,"TestNPC":false}],
		"NpcAttack":[{"NpcClassID":44733.0,"IsSpell":true,"DiceCount":9.0,"DiceSpots":9.0,"DiceBonus":9.0},{"NpcClassID":44733.0,"IsSpell":false,"DiceCount":4.0,"DiceSpots":10.0,"DiceBonus":20.0}],
		"NpcSpawnPackNpcClassView":[{"NpcClassID":44733.0,"NpcLevel":75.0}],
		"ItemClass":[{"ID":8102.0,"DescID":600.0},{"ID":373553.0,"DescID":700.0}],
		"ClanRaidRankReward":[{"ID":38.0,"ClanRaidClassID":1.0,"Rank":1.0,"RewardID":436208.0},{"ID":48.0,"ClanRaidClassID":1.0,"Rank":4.0,"RewardID":436218.0}],
		"Reward":[{"ID":436208.0,"RewardTypeID":2.0,"RewardClassID":373553.0,"Amount":1.0,"ItemBlessCodeID":1.0}],
		"RewardType":[{"ID":2.0,"Name":"Item"}],
	}
	return src

func run() -> void:
	var src: Rows = synthetic()
	var data: Dictionary = SOCIETY.build(src)
	if check(data.get("ok", false), "synthetic society rows build: " + str(data.get("problem",""))):
		var names: Array = data.ranks.map(func(rank: Dictionary) -> String: return str(rank.name))
		check(names == ["군주","수호","일반"], "ranks with Priority > 0 in priority order (정예 -1, 수련 not in ClanMemberRank): " + str(names))
		check(int(data.owner_rank) == 1 and int(data.join_rank) == 3, "owner = Owner, a new member gets the last rank (일반)")
		check(int(data.policies.MaxMemberCount) == 4 and int(data.policies.RejoinDuration) == 1440, "ClanPolicies limits read")
	var missing: Rows = synthetic()
	missing.tables.ClanPolicies = missing.tables.ClanPolicies.filter(func(row: Dictionary) -> bool: return row.Name != "MaxMemberCount")
	check(not SOCIETY.build(missing).get("ok", true), "a missing policy leaves the society unavailable")
	SOCIETY.use_rules(data)
	membership()
	diplomacy()
	raid_rules(src)
	raid_recovery(src)
	if not SOURCE.identity().is_empty():
		original_tables()
		await main_world()
	else:
		await synthetic_world(src)
		print("CLAN523_SOCIETY_NOTE synthetic Main route tested, original ZIP not installed")
	SOCIETY.reset_cache()
	RAID.reset_cache()
	print("CLAN523_SOCIETY_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures}, not SOURCE.identity().is_empty(), "original clan tables and Main world")))
	quit(0 if failures.is_empty() else 1)

func _member(ai, id: String, level: int, clan: String = "") -> void:
	ai.state.roster[id] = {"id":id,"name":"유저" + id,"class_id":"knight","level":level,"exp":0,"alignment":100,"clan":clan,
		"personality":"defender","gear":1.0,"pk":0,"kills":0,"deaths":0,"potions":30}

func membership() -> void:
	var ai = STATE.new()
	ai.now_override = 1_800_000_000
	var clan := FakeClan.new()
	var society = SOCIETY.new(clan, ai)
	_member(ai, "a", 45); _member(ai, "b", 29); _member(ai, "c", 50); _member(ai, "d", 60); _member(ai, "e", 40, "wind")
	check(society.add_request("a") and ai.state.requests.has("a"), "a Lv.45 user can ask to join")
	check(not society.add_request("b"), "JoinLevelCondition 30 refuses Lv.29")
	check(not society.add_request("e"), "a member of another clan can not ask")
	var accepted: Dictionary = society.accept("a")
	check(accepted.ok and ai.member("a").clan == STATE.PLAYER_CLAN and int(ai.member("a").rank) == 3, "accept: joins as 일반 (" + str(accepted.reason) + ")")
	check(ai.relation(STATE.PLAYER, "a", 50, STATE.PLAYER_CLAN) == "friendly" and ai.relation("a", STATE.PLAYER, 50, STATE.PLAYER_CLAN) == "friendly", "a clan member and the player are friendly")
	check(society.set_rank("a", 2).ok and int(ai.member("a").rank) == 2, "rank change to 수호")
	society.add_request("c"); society.accept("c")
	check(not society.set_rank("c", 2).ok, "수호 MemberCount 1 is full")
	var day: int = CLAN.day_key(ai.now())
	check(society.attending(day - 1) == 0 and society.attending(day) == 2 and society.attending(day + 1) == 2, "AI members attend from the day they join")
	check(not society.set_rank("c", 1).ok, "군주 can not be given")
	check(society.add_request("d") and society.member_count() == 3, "two members + 군주")
	society.accept("d")
	_member(ai, "f", 70)
	check(society.member_count() == 4 and not society.add_request("f"), "MaxMemberCount 4 (군주 included) is full")
	var expelled: Dictionary = society.expel("d")
	check(expelled.ok and ai.member("d").clan == "" and society.rejoin_wait("d") == 1440 * 60, "expel: RejoinDuration 1440 minutes")
	check(not society.add_request("d"), "an expelled user waits before asking again")
	ai.now_override += 1440 * 60 + 1
	check(society.add_request("d"), "after one day the user may ask again")
	check(society.reject("d").ok and not ai.state.requests.has("d"), "reject clears the request")
	# Save round trip keeps members, ranks, requests and waits.
	society.add_request("f") # full clan: refused, nothing recorded
	_member(ai, "g", 33)
	society.expel("c")
	society.add_request("g")
	var copy = STATE.new()
	copy.now_override = ai.now_override
	copy.import_state(JSON.parse_string(JSON.stringify(ai.export_state())))
	check(copy.member("a").clan == STATE.PLAYER_CLAN and int(copy.member("a").rank) == 2, "save keeps a member and its rank")
	check(copy.state.requests.has("g") and copy.state.left.has("c"), "save keeps requests and rejoin waits")
	# Without a clan nobody stays a member.
	clan.state = {}
	society.reconcile()
	check(ai.clan_members().is_empty() and ai.state.requests.is_empty(), "no clan: members and requests are cleared")
	# Applicants: an AI user is picked (or created) to ask.
	clan.state = {"name":"테스트"}
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var fresh = STATE.new()
	fresh.now_override = 1_800_000_000
	var applicant: String = SOCIETY.new(clan, fresh).generate_applicant(25, rng)
	check(not applicant.is_empty() and fresh.state.requests.has(applicant) and int(fresh.member(applicant).level) >= 30 and fresh.member(applicant).clan == "", "an applicant is created at the join level without a clan")

func diplomacy() -> void:
	var ai = STATE.new()
	ai.now_override = 1_800_000_000
	var clan := FakeClan.new()
	var society = SOCIETY.new(clan, ai)
	_member(ai, "w", 40, "wind"); _member(ai, "s", 40, "silver"); _member(ai, "m", 40, STATE.PLAYER_CLAN)
	check(society.declare_enemy("wind").ok and ai.at_war(STATE.PLAYER, "w"), "declare enemy")
	check(ai.at_war("m", "w"), "the player's clan members fight a declared enemy clan")
	check(not society.withdraw_enemy("wind").ok, "EnemyDiplomacyDeleteTimeLimit: no withdraw within a day")
	check(society.declare_enemy("shadow").ok and not society.declare_enemy("crimson").ok, "MaxEnemyClanCount 2")
	ai.now_override += 86400
	check(society.withdraw_enemy("wind").ok and not ai.at_war(STATE.PLAYER, "w"), "withdraw after a day")
	check(not society.propose_ally("shadow").ok, "an enemy clan can not become an ally")
	check(not society.propose_ally("crimson").ok, "a clan hostile to the player refuses")
	var allied: Dictionary = society.propose_ally("silver")
	check(allied.ok and ai.allied("silver"), "a justice clan accepts an alliance")
	check(ai.relation(STATE.PLAYER, "s", 50, STATE.PLAYER_CLAN) == "friendly" and ai.relation("s", STATE.PLAYER, 50, STATE.PLAYER_CLAN) == "friendly", "allies are friendly both ways")
	check(not society.declare_enemy("silver").ok, "an ally can not be declared enemy")
	check(society.break_ally("silver").ok and not ai.allied("silver"), "break the alliance")
	# Without a clan the old free AI-user toggle still works.
	clan.state = {}
	ai.declare_war("wind", false)
	check(society.declare_enemy("wind").ok and society.withdraw_enemy("wind").ok, "no clan: enemy toggle is immediate (AI 유저 창)")
	check(not society.propose_ally("wind").ok, "no clan: no alliance")
	var old = STATE.new()
	old.import_state({"declared":{"wind":true},"roster":{}})
	check(old.declared("wind") and int(old.state.declared.wind) == 1, "an old save's declared=true still reads as declared")

func raid_rules(src: Rows) -> void:
	var data: Dictionary = RAID.build(src)
	if not check(data.get("ok", false), "synthetic raid rows build: " + str(data.get("problem",""))): return
	check(data.raids.size() == 2 and int(data.party) == 15 and int(data.rank_max) == 3, "enabled raids only; ClanPartyMaxSize, ClanRaidRankMax")
	var raid: Dictionary = data.raids[0] if int(data.raids[0].id) == 1 else data.raids[1]
	check(str(raid.held).is_empty() and int(raid.time_limit) == 3600 and int(raid.cost) == 1 and str(raid.cost_name) == "차원의 열쇠", "ClanRaidClass + ClanBossRaidView TimeLimit + key name")
	check(int(raid.boss.npc_id) == 44733 and int(raid.boss.hp) == 200000 and int(raid.boss.ac) == -82 and int(raid.boss.level) == 75, "boss = BOSS NpcClass with the view's DescId (HP, AC, spawn level)")
	check(raid.boss.attack.get("IsSpell") == false and int(raid.boss.attack.DiceCount) == 4, "boss melee attack = first non-spell NpcAttack")
	check(raid.rewards.size() == 1 and str(raid.rewards[0].name) == "[엠블럼] 지옥의 정복자" and int(raid.rewards[0].rank) == 1, "rank rewards up to ClanRaidRankMax")
	var legacy: Dictionary = data.raids[0] if int(data.raids[0].id) == 151 else data.raids[1]
	check(not str(legacy.held).is_empty(), "a ServerLimitset raid stays closed")

class RewardHost extends Node:
	var clan523=CLAN.new()
	var clan_raid_account=preload("res://scripts/clan523/clan523_raid_account.gd").new()
	var inventory: Dictionary={}
	var item_instances: Dictionary={}
	var gold: int=100
	var hud: Node=null
	var save_error: int=OK
	func _save_game(_quiet: bool,_overrides: Dictionary={}) -> int:return save_error

class RewardOwner extends RefCounted:
	var world: Node
	var state=STATE.new()
	func _note(_kind: String,_message_text: String) -> void:pass
	func _message(_text: String) -> void:pass
	func hunting_field() -> bool:return false

class RetryRaid:
	extends "res://scripts/clan523/clan523_raid.gd"
	var available: bool=false
	func _stage_reward(_id: int,top: Dictionary) -> Dictionary:
		if not available:return {"ok":false,"error":"fixture blocked"}
		var bag: Dictionary=world().inventory.duplicate()
		bag["reward"]=int(bag.get("reward",0))+int(top.amount)
		return {"ok":true,"overrides":{"inventory":bag}}

func raid_recovery(src: Rows) -> void:
	RAID.use_definition(RAID.build(src))
	var host:=RewardHost.new()
	var owner:=RewardOwner.new()
	owner.world=host
	owner.state.now_override=110
	var raid:=RetryRaid.new(owner)
	var clan=host.clan523
	clan.import_state({"schema":1,"name":"황혼","created_at":1,"experience":1,"day":1,"week":1,"donations":{},"day_points":{},"week_points":0,"weekly_claimed":[],"raid":{"active":{"id":1,"started":100,"deadline":120}}})
	var shared=host.clan_raid_account
	shared.begin(1,100,120)
	host.save_error=ERR_CANT_CREATE
	check(not raid._finish(true,"").ok and not raid.abandon().ok,"failed result save cannot be replaced by abandon")
	check(shared.weeks.is_empty() and shared.run=={"id":1,"started":100,"deadline":120},"nor does it count as this week's clear")
	owner.state.now_override=130
	host.save_error=OK
	raid.tick(1.0)
	var key: String=RAID.reward_key(RAID.raid_row(1))
	check(raid.active().is_empty() and raid.record().get("best",{}).get("1")==10 and raid.record().get("pending_rewards",{}).get(key)==1,"retry after deadline keeps the original clear and pending reward")
	check(shared.run.is_empty() and shared.weeks=={"1":RAID.week_key(110)} and raid.cleared_this_week(1),"and counts it once for the account")
	var saved: Dictionary=JSON.parse_string(JSON.stringify(clan.export_state()))
	clan.import_state(saved)
	check(not raid.claim_reward(1).ok and host.inventory.is_empty(),"reload keeps the unpaid reward while unavailable")
	var malformed: Dictionary=saved.duplicate(true)
	malformed.raid.pending_rewards[key]=2
	check(not CLAN.validate(malformed).is_empty(),"cannot owe more rewards than clears")
	raid.available=true
	var top: Dictionary=RAID.raid_row(1).rewards[0]
	top.amount=2
	check(not raid.claim_reward(1).ok,"a changed source reward cannot replace a saved one")
	top.amount=1
	host.save_error=ERR_CANT_CREATE
	check(not raid.claim_reward(1).ok and host.inventory.is_empty() and raid.record().pending_rewards.has(key),"failed claim save rolls back the grant and count")
	host.save_error=OK
	check(raid.claim_reward(1).ok and host.inventory.get("reward")==1 and not raid.claim_reward(1).ok,"claim succeeds exactly once")
	# Two characters' raids at once exist only in an older save: the second
	# clear of the week pays nothing.
	clan.state.raid.active={"id":1,"started":125,"deadline":180}
	raid._finish(true,"")
	check(raid.active().is_empty() and int(raid.record().clears["1"])==1 and host.inventory.get("reward")==1,"a second clear of the week counts for nothing")
	shared.import_state({"weeks":{"1":-4,"x":3,"32":7.0},"run":{"id":1}})
	check(shared.weeks=={"32":7} and shared.run.is_empty(),"a damaged shared record keeps only its sound parts")
	shared.import_state({})
	check(not raid.cleared_this_week(1),"a save without the record has no clear")
	clan.state.raid.active={"id":1,"started":130,"deadline":180}
	host.save_error=ERR_CANT_CREATE
	raid._finish(true,"")
	var other: Dictionary=clan.export_state()
	other.name="다른 혈맹"
	clan.import_state(other)
	host.save_error=OK
	raid.tick(1.0)
	check(not raid.active().is_empty() and host.inventory.get("reward")==1,"retry cannot cross a save switch with matching timestamps")
	host.free()
	RAID.reset_cache()

func _clan_tap(panel: Node, target: String, cancel: bool=false) -> void:
	for frame: int in 3:await process_frame
	var button: Button=panel.find_child(target,true,false)
	if not check(button!=null and button.is_visible_in_tree() and not button.disabled,"available "+target):return
	panel.scroll_host.ensure_control_visible(button)
	await process_frame
	var point: Vector2=button.get_global_transform_with_canvas()*(button.size*0.5)
	for down: bool in [true,false]:
		var touch:=InputEventScreenTouch.new()
		touch.index=6
		touch.position=point
		touch.pressed=down
		touch.canceled=cancel and not down
		root.push_input(touch,true)
		await process_frame

func synthetic_world(src: Rows) -> void:
	root.size=Vector2i(1280,720)
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer=-100000
	check(QA.enter_game(world),"actual Main entry for the clan menu with fixture rows")
	CLAN.use_definition({"ok":true,"levels":[{"level":1,"cumulative":4000}],"max_level":1,"buffs":{},"benefits":{1:{"text":"혜택"}}})
	RAID.use_definition(RAID.build(src))
	world.clan523.import_state({"schema":1,"name":"황혼","created_at":1,"experience":1,"day":1,"week":1,"donations":{},"day_points":{},"week_points":0,"weekly_claimed":[]})
	var service=world.ai_users
	service.state.reset()
	_member(service.state,"a",45)
	check(service.society().add_request("a"),"pending application in Main")
	var window=preload("res://scripts/ui/original_ui/source_main_clan_window.gd").new()
	window._hud=weakref(world.hud)
	window._world=weakref(world)
	var spec: Dictionary=window._info_spec(world,CLAN.definition(),world.clan523.snapshot(world))
	var panel_name: String="Clan_Tab_Join_Info/"
	check(spec[panel_name+"Nd_Info/Nd_Info/Text_Member_1"].text=="1/%d" % int(service.society().rules().policies.MaxMemberCount),"founder counts once")
	check(spec[panel_name+"Nd_Attendance/Label_Today"].text=="오늘 0명" and spec[panel_name+"Nd_Attendance/Label_Yesterday"].text=="어제 0명","nobody attended yet")
	var panel: Dictionary={"options":{"widgetOptions":{"name":"Panel_Request_Join"}},"children":[]}
	for variant_name: String in ["On","Off"]:
		panel.children.append({"classname":"Button","options":{"widgetOptions":{"name":"Btn_Request_"+variant_name}}})
	var tab: Dictionary=window.management_tab(panel,"requests",window._manage,true)
	check(tab["Panel_Request_Join/Sp_New"].visible,"pending tab badge")
	tab["Panel_Request_Join/Btn_Request_Off"].activate.call()
	await process_frame
	var body: Node=world.hud.workspace.find_child("ClanManagePanel",true,false)
	if check(body!=null,"the authored request action opens management"):
		var accept: Button=body.find_child("ClanAccept_a",true,false)
		if check(accept!=null and not accept.disabled,"join request on the correct tab"):
			await _clan_tap(body,"ClanAccept_a",true)
			check(service.state.state.requests.size()==1,"cancelled join press keeps pending request")
			await _clan_tap(body,"ClanAccept_a")
		await process_frame
		spec=window._info_spec(world,CLAN.definition(),world.clan523.snapshot(world))
		check(spec[panel_name+"Nd_Info/Nd_Info/Text_Member_1"].text=="2/%d" % int(service.society().rules().policies.MaxMemberCount),"accepted member appears on the original information page")
		check(spec[panel_name+"Nd_Attendance/Label_Today"].text=="오늘 1명","and counts as attending today")
		await _clan_tap(body,"ClanSection_members")
		await process_frame
		var rank: Button=body.find_child("ClanRank_a",true,false)
		if check(rank!=null,"member tab exposes the rank action"):await _clan_tap(body,"ClanRank_a")
		check(int(service.state.member("a").get("rank",0))==2,"promote from the clan menu")
		await _clan_tap(body,"ClanSection_diplomacy")
		check(body.find_child("ClanEnemy_wind",true,false)!=null,"diplomacy actions")
		await _clan_tap(body,"ClanSection_raids")
		check(body.find_child("ClanRaidStart_1",true,false)!=null,"raid requirements and actions")
		await _clan_tap(body,"ClanSection_benefits")
		check(body.find_child("ClanBenefit_1",true,false)!=null,"scrollable level benefits")
		world.hud._close_workspace()
		await process_frame
		world.hud.open_clan_manage523("members")
		await process_frame
		check(int(service.state.member("a").get("rank",0))==2 and world.hud.workspace.find_child("ClanExpel_a",true,false)!=null,"reopen preserves the same member and promotion")
	world.queue_free()
	await process_frame
	CLAN.reset_cache()

func original_tables() -> void:
	SOCIETY.reset_cache()
	var data: Dictionary = SOCIETY.rules()
	if check(data.get("ok", false), "original society rows: " + str(data.get("problem",""))):
		var names: Array = data.ranks.map(func(rank: Dictionary) -> String: return str(rank.name))
		check(names == ["군주","수호","일반"], "original ranks 군주 · 수호 · 일반: " + str(names))
		check(int(data.policies.MaxMemberCount) == 50 and int(data.policies.JoinLevelCondition) == 30 and int(data.policies.MaxEnemyClanCount) == 120 and int(data.policies.MaxAllyClanCount) == 30, "original ClanPolicies 50 / 30 / 120 / 30")
		check(int(data.ranks[1].limit) == 5, "original 수호 MemberCount 5")
	RAID.reset_cache()
	var raids: Dictionary = RAID.definition()
	if check(raids.get("ok", false), "original raid rows: " + str(raids.get("problem",""))):
		var open: Array = raids.raids.filter(func(raid: Dictionary) -> bool: return str(raid.held).is_empty())
		var names: Array = open.map(func(raid: Dictionary) -> String: return str(raid.name))
		check(open.size() == 7, "seven playable clan raids: " + str(names))
		check(names.has("지옥의 교도관") and names.has("아크모") and names.has("헬 발록"), "교도관 · 아크모 · 헬 발록 present")
		for raid: Dictionary in open:
			check(int(raid.boss.hp) > 0 and int(raid.time_limit) == 3600 and raid.rewards.size() == 3, "%s: boss HP, TimeLimit 3600, 3 rank rewards" % str(raid.name))

## The actual Main world (original ZIP installed): an AI applicant, the 혈맹
## 관리 window's accept / rank / enemy / ally buttons, and a clan raid started
## with a real 차원의 열쇠 stack: the key is debited, the original boss appears,
## the clan member fights it, the kill clears the raid and a timeout fails it.
func main_world() -> void:
	SOCIETY.reset_cache()
	CLAN.reset_cache()
	var world: TwilightWorld = (load("res://Main.tscn") as PackedScene).instantiate() as TwilightWorld
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000.0
	check(QA.enter_game(world), "actual Main class confirmation")
	# With the original pack Main opens the 523 field deferred after entry;
	# a fixture field swapped in first made that open fail (pack run
	# 48417219584: "복귀할 지도와 캐릭터를 확인하지 못했습니다") and its population
	# read the fixture. Let it finish before replacing the field.
	await QA.wait_for_aden_source(self, world)
	# The checks below drive the clan on a fixture field: close the 523 session
	# that just opened, as ai_users_test does, so the fixture is the only field.
	# Open, its village (a safe zone since 6fd700e2, #1527) held the raid start
	# ("마을(안전 지역)에서는 시작할 수 없습니다").
	if world.current523_aden_play_active: world.close_current523_aden_play(false)
	var save_file: String = world.save_path()
	var save_existed: bool = FileAccess.file_exists(save_file)
	var save_bytes: PackedByteArray = FileAccess.get_file_as_bytes(save_file) if save_existed else PackedByteArray()
	world.player.set_physics_process(false)
	world.level = 40; world.gold = 10_000_000
	var created: Dictionary = world.clan523.create(world, "레이드시험")
	check(created.get("ok", false), "found the clan: " + str(created.get("reason","")))
	var service = world.ai_users
	var field := OpenField.new()
	world.field_map = field
	world.player.global_position = Vector2(1600, 1600)
	world.rng.seed = 99
	service.state.reset()
	service.state.now_override = 1_800_000_000
	service.on_map_changed()
	# A wall-clock join request.
	service.state.state.next_request_at = 1
	service._society_clock = 0.0
	service._society_tick(0.1)
	var pending: Array = service.state.state.requests.keys()
	check(pending.size() == 1, "an AI user asks to join the player's clan")
	var hud: Node = world.hud
	hud.call("_navigate", "clan_manage523")
	await process_frame
	check(hud.workspace.find_child("ClanManagePanel", true, false) != null and str(hud.active_section) == "clan_manage523", "the menu opens the 혈맹 관리 window")
	var id: String = str(pending[0]) if not pending.is_empty() else ""
	var accept: Button = hud.workspace.find_child("ClanAccept_" + id, true, false) as Button
	if check(accept != null and not accept.disabled, "the request has an accept button"):
		accept.pressed.emit()
		await process_frame
	check(service.state.member(id).get("clan","") == STATE.PLAYER_CLAN, "accepted: a clan member")
	var rank: Button = hud.workspace.find_child("ClanRank_" + id, true, false) as Button
	if check(rank != null, "a member has a rank button"):
		rank.pressed.emit()
		await process_frame
	check(int(service.state.member(id).get("rank",0)) == 2, "the rank button promotes 일반 to 수호")
	var enemy: Button = hud.workspace.find_child("ClanEnemy_wind", true, false) as Button
	if enemy != null: enemy.pressed.emit()
	await process_frame
	var question: Control = hud.get_node_or_null("Root/TwilightConfirmation")
	if check(question != null and not service.state.declared("wind"), "적대 선포 asks before the day-long war"): question.call("_accept")
	await process_frame
	var withdraw: Button = hud.workspace.find_child("ClanWithdraw_wind", true, false) as Button
	check(service.state.declared("wind") and withdraw != null and withdraw.disabled, "enemy declared; withdraw waits a day")
	var ally: Button = hud.workspace.find_child("ClanAlly_silver", true, false) as Button
	if ally != null: ally.pressed.emit()
	await process_frame
	check(service.state.allied("silver"), "the ally button makes an alliance")
	# Clan raid: clan level 10 and two real 차원의 열쇠.
	var levels: Array = CLAN.definition().levels
	world.clan523.state.experience = int(levels[8].cumulative)
	check(world.clan523.level() >= 10, "clan level 10 for 지옥의 교도관")
	var base: Dictionary = {"gold":int(world.gold),"inventory":world.inventory.duplicate(true),"item_instances":world.item_instances.duplicate(true)}
	var staged: Dictionary = CLAN._stage_item(world, base, 8102, 2, 1, {"kind":"clan523_society_test"})
	if check(staged.get("ok", false), "stage two original keys: " + str(staged.get("error",""))):
		check(world._save_game(true, staged.overrides) == OK, "save the keys")
		world.inventory = staged.overrides.inventory; world.item_instances = staged.overrides.item_instances
	check(RAID.key_count(world, 8102) == 2, "the bag holds 2 차원의 열쇠")
	var started: Dictionary = service.raid.start(1)
	check(started.get("ok", false), "start 지옥의 교도관: " + str(started.get("reason","")))
	check(RAID.key_count(world, 8102) == 1, "one key is debited (Cost 1)")
	var boss: TwilightMonster = service.raid.target()
	if check(boss != null and boss.get_parent() == world.monsters_root, "the raid boss is on the field"):
		# NpcClass 44733: HP 200000, AC -82. #1820 (11e6ef34, 2026-12-16, 보스 체력
		# 조정) halves a boss's HP in the TWILIGHT hunt balance
		# (monster.apply_hunt_balance); the raid applies it like any boss.
		check(boss.max_hp == (200000 >> 1) and boss.armor_class == -82 and boss.is_boss, "original NpcClass HP (with the #1820 boss balance) / AC: %d / %d" % [boss.max_hp, boss.armor_class])
		var member: Variant = service.actors.get(id)
		check(member != null and member.global_position.distance_to(boss.global_position) < 900.0, "the clan member comes to the raid")
		if member != null:
			var foe: Dictionary = service.choose_foe(member)
			check(foe.get("node") == boss, "the clan member fights the raid boss")
			var hp: int = boss.hp
			service._strike_monster(member, boss)
			check(boss.hp == hp or hp - boss.hp <= int(ceil(200000.0 / 900.0 * 2.0 * 1.5 / 0.3)), "a member hit is a clan share of the boss HP")
		boss.take_damage(boss.hp + 10, false, "")
		for _i: int in range(5): await process_frame
	var raid_state: Dictionary = world.clan523.state.get("raid", {})
	check(not raid_state.has("active") and int(raid_state.get("clears",{}).get("1",0)) == 1, "the kill clears the raid")
	check(service.events.any(func(event: Dictionary) -> bool: return str(event.text).contains("성공")), "the clear is reported")
	var again: Dictionary = service.raid.start(1)
	check(not again.get("ok", true) and str(again.reason).contains("05:10") and RAID.key_count(world, 8102) == 1, "cleared this week: refused, and the second key stays")
	service.state.now_override += 7 * 86400
	again = service.raid.start(1)
	check(again.get("ok", false) and RAID.key_count(world, 8102) == 0, "a week later the second key starts another raid")
	service.state.now_override += 3601
	service.raid._clock = 0.0
	service.raid.tick(0.1)
	check(not world.clan523.state.get("raid",{}).has("active") and service.raid.target() == null, "TimeLimit 3600: the raid fails and the boss leaves")
	check(not service.raid.start(1).get("ok", true), "no key: no raid")
	service.clear_actors()
	world.queue_free()
	await process_frame
	if save_existed:
		var restore := FileAccess.open(save_file, FileAccess.WRITE)
		if restore != null: restore.store_buffer(save_bytes); restore.close()
	elif FileAccess.file_exists(save_file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file) if save_file.begins_with("user://") else save_file)
