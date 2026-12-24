extends RefCounted
## Explicit optional TWILIGHT gameplay, using source declarations and current fields.
signal changed
const RETIRED_ITEMS = preload("res://scripts/loot/retired_enhancement_items523.gd")
const ECONOMY = preload("res://scripts/dungeons/dungeon_economy.gd")
const CLOCK = preload("res://scripts/quests/quest_service.gd")
const ORIM = preload("res://scripts/orim523/orim523.gd")
const ORIM_RUN = preload("res://scripts/orim523/orim523_run.gd")
const ORIM_VIEW = preload("res://scripts/orim523/orim523_actor_view.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
## Own: kill records of an Orim run are saved at most this often (the user's
## 10-second batching of non-critical saves); boss/finish/claim save at once.
const ORIM_SAVE_MSEC := 10000
var world: Node
var rules: RefCounted
var state: Dictionary = empty_state()
var save_blocked := false
var problem := ""
var pending: Dictionary = {}
var actors: Dictionary = {}
var template: Dictionary = {}
var tick_clock := 0.0
var placement_blocked := false
var orim_clock_ms := 0.0
var orim_ready: Dictionary = {}
var orim_casters: Array = []
var orim_casters_key := ""
var orim_dirty := false
var orim_last_save_ms := 0
var orim_travel_note := ""
var orim_visual_misses: Dictionary = {}
var orim_return_note := ""

func orim_model() -> Dictionary:
	return ORIM.installed()

func orim_state() -> Dictionary:
	var run: Dictionary=state.active
	return run.orim if not run.is_empty() and run.get("kind","")=="orim" and run.get("orim") is Dictionary else {}

static func defaults() -> Dictionary:
	return {"enabled":true,"entry_currency":174,"entry_cost":10,"attempts":1,"duration":420,"live_limit":16,"group_size":1,"care":"timeout","replacement":true,"preserve_items":true,"carry_bonus":true,"zero_cap":86400,"ungrouped_time":3600,"speed_percent":25,"pearl_percent":10,"token_chance":10,"reroll_currency":4,"reroll_percent":10,"specific_daily":true,"holy_ain":900,"heal_percent":20,"boss_hp_multiplier":1,"hard_multiplier":1,"group_time_scale":1,"recharger_price":100000}

static func empty_state() -> Dictionary:
	return {"schema":1,"revision":0,"settings":defaults(),"next":1,"day":0,"active":{},"pools":{},"attempts":{},"receipts":{},"holy_awarded":false,"synergy_granted":{},"default_on_v2":true,"special_travel_v1":true}

func configure(owner: Node, source: RefCounted) -> void:
	world=owner;rules=source

func valid(value: Variant) -> String:
	if not value is Dictionary or value.get("schema") != 1: return "던전 실행 저장 버전 오류"
	for key: String in ["next","day"]:
		if not world.DUNGEON_RUNS.whole(value.get(key),1 if key=="next" else 0): return "던전 실행 번호 오류"
	if not world.DUNGEON_RUNS.whole(value.get("revision",0)):return "던전 저장 번호 오류"
	for key: String in ["settings","active","pools","attempts","receipts"]:
		if not value.get(key) is Dictionary or value[key].size()>10000:return "던전 실행 장부 오류"
	var cfg: Dictionary=value.settings
	for key: String in ["enabled","replacement","preserve_items","carry_bonus","specific_daily"]:
		if not cfg.get(key) is bool:return "던전 자체 설정 오류"
	for range_row: Array in [["entry_cost",0,100000000],["attempts",1,10],["duration",10,3600],["live_limit",1,32],["group_size",1,10],["zero_cap",0,604800],["ungrouped_time",1,604800],["speed_percent",0,100],["pearl_percent",0,100],["token_chance",0,100]]:
		if not world.DUNGEON_RUNS.whole(cfg.get(range_row[0]),int(range_row[1]),int(range_row[2])):return "던전 자체 수치 오류"
	if not world.DUNGEON_RUNS.whole(cfg.get("entry_currency"),1,174) or int(cfg.entry_currency) not in [1,4,174] or cfg.get("care") not in ["timeout","always","off"]:return "던전 자체 규칙 오류"
	if not world.DUNGEON_RUNS.whole(cfg.get("reroll_currency"),1,174) or int(cfg.reroll_currency) not in [1,4,174] or not world.DUNGEON_RUNS.whole(cfg.get("reroll_percent"),0,100):return "재선택 자체 설정 오류"
	if not world.DUNGEON_RUNS.whole(cfg.get("holy_ain"),0,999999) or not world.DUNGEON_RUNS.whole(cfg.get("heal_percent"),0,100):return "자체 회복 수치 오류"
	for key: String in ["boss_hp_multiplier","hard_multiplier","group_time_scale"]:
		if not world.DUNGEON_RUNS.whole(cfg.get(key),1,100):return "자체 배율 오류"
	if not world.DUNGEON_RUNS.whole(cfg.get("recharger_price"),0,100000000):return "자체 충전석 가격 오류"
	for key: Variant in value.pools:
		var p: Variant=value.pools[key]
		if not key is String or not p is Dictionary:return "던전 시간 풀 오류"
		for field: String in ["period","base","bonus"]:
			if not world.DUNGEON_RUNS.whole(p.get(field),0,9000000000000000):return "던전 잔여시간 오류"
	for key: Variant in value.attempts:
		if not key is String or not world.DUNGEON_RUNS.whole(value.attempts[key],0,10):return "던전 도전 횟수 오류"
	for key: Variant in value.receipts:
		var receipt: Variant=value.receipts[key]
		if not key is String or not receipt is Dictionary or not receipt.get("rows") is Array or receipt.rows.size()>100:return "던전 보상 영수증 오류"
		for r: Variant in receipt.rows:
			if not r is Dictionary or not world.DUNGEON_RUNS.whole(r.get("ID"),1) or not world.DUNGEON_RUNS.whole(r.get("Amount"),1):return "던전 보상 행 오류"
	if not value.get("holy_awarded",false) is bool:return "성수 사용 기록 오류"
	var granted: Variant=value.get("synergy_granted",{})
	if not granted is Dictionary or granted.size()>10000:return "오림 시너지 보상 기록 오류"
	for key: Variant in granted:
		if not key is String or not key.is_valid_int() or not granted[key] is bool or granted[key]!=true:return "오림 시너지 보상 기록 오류"
	var run: Dictionary=value.active
	if not run.is_empty():
		if run.get("kind") not in ["orim","special"] or not run.get("id") is String or not run.get("map_id") is String or run.get("status") not in ["active","cleared","failed"]:return "던전 실행 상태 오류"
		for k: String in ["stage_id","started","last","duration","seed","cursor","remaining_count"]:
			if not world.DUNGEON_RUNS.whole(run.get(k),0,9000000000000000):return "던전 진행 수치 오류"
		if not run.get("buffs") is Dictionary or not run.get("groups") is Array or not run.get("events") is Dictionary or run.events.size()>10000 or not run.get("rewards") is Array or not run.get("issued",{}) is Dictionary:return "던전 진행 기록 오류"
		if run.kind=="orim" and rules.stage("orim",int(run.stage_id)).is_empty():return "오림 원본 자료 누락"
		if run.kind=="special" and not rules.special_by_id.has(int(run.stage_id)):return "특수던전 자료 누락"
		if run.kind=="special":
			var expected: Array=[]
			for group: Dictionary in rules.special_by_id[int(run.stage_id)].destinations[0].place.time_groups:expected.append(int(group.row.ID))
			if expected.is_empty():expected=[-int(run.stage_id)]
			if JSON.parse_string(JSON.stringify(expected))!=JSON.parse_string(JSON.stringify(run.groups)):return "특수던전 시간 그룹 원본 불일치"
			for group_id: int in expected:
				if not value.pools.has(str(group_id)):return "특수던전 시간 풀 누락"
		if run.kind=="orim":
			var stage: Dictionary=rules.stage("orim",int(run.stage_id));var known: Dictionary={}
			if not world.DUNGEON_RUNS.whole(run.duration,10,3600) or run.rewards.size()>10:return "오림 시간·보상 한도 오류"
			var wave_rows: Dictionary={}
			for row: Dictionary in stage.spawns:wave_rows[str(int(row.ID))]=row
			if run.get("issued",{}).size()>10000:return "오림 생성 기록 한도 오류"
			for token: Variant in run.get("issued",{}):
				var issued: Variant=run.issued[token]
				if not token is String or token.length()>80 or not issued is Dictionary or not issued.get("row") is Dictionary or not world.DUNGEON_RUNS.whole(issued.get("source_id")):return "오림 생성 기록 손상"
				var row_id:=str(int(issued.row.get("ID",0)))
				if not wave_rows.has(row_id) or JSON.parse_string(JSON.stringify(issued.row))!=JSON.parse_string(JSON.stringify(wave_rows[row_id])):return "오림 생성 계획 원본 불일치"
				for vital: String in ["hp","mp"]:
					if issued.has(vital) and not world.DUNGEON_RUNS.whole(issued[vital],0,9000000000000000):return "오림 개체 생명력 기록 오류"
			for token: Variant in run.events:
				if not token is String or not run.get("issued",{}).has(token) or run.events[token]!=true:return "오림 처치 기록 불일치"
			if run.has("orim") and not ORIM_RUN.valid(orim_model(),run.orim):return "오림 영웅·스킬 기록 오류"
			if run.has("home") and (not run.home is Dictionary or not world.DUNGEON_RUNS.whole(run.home.get("land_id",-1),0) or not run.home.get("cell") is Array):return "오림 귀환 위치 기록 오류"
			if run.status!="active" and (not run.get("success") is bool or not world.DUNGEON_RUNS.whole(run.get("completed_at"),0,9000000000000000)):return "오림 완료 기록 오류"
			for r: Dictionary in stage.normal_rewards+stage.lucky_rewards:known[str(int(r.row.ID))]=r
			for section: Dictionary in stage.sections:
				for r: Dictionary in section.care_rewards:known[str(int(r.row.ID))]=r
			for r: Variant in run.rewards:
				if not r is Dictionary or not r.get("row") is Dictionary:return "오림 보상 형식 오류"
				var key:=str(int(r.row.get("ID",0)))
				if not known.has(key) or JSON.parse_string(JSON.stringify(r))!=JSON.parse_string(JSON.stringify(known[key])):return "오림 보상 원본 불일치"
	return ""

func restore(value: Dictionary) -> bool:
	problem=valid(value);save_blocked=not problem.is_empty()
	if save_blocked:return false
	cleanup();state=value.duplicate(true);pending.clear()
	compact_history(state)
	# Dungeons are on by default now; saves from before that are switched on once.
	if not state.get("default_on_v2",false):state.settings.enabled=true;state["default_on_v2"]=true
	migrate_special_sessions(int(Time.get_unix_time_from_system()))
	# The time between the last save and this load is not dungeon time.
	special_last_tick=0;special_skip=0;special_return_land=-1
	changed.emit();return true

func commit(candidate: Dictionary, changes: Dictionary = {}) -> Dictionary:
	if save_blocked:return {"ok":false,"reason":problem}
	if not pending.is_empty() and candidate!=pending.candidate:return {"ok":false,"reason":"대기 중인 저장을 먼저 재시도하세요."}
	candidate=snapshot(candidate)
	candidate.revision=int(state.get("revision",0))+1
	var error:=valid(candidate)
	if not error.is_empty():problem=error;return {"ok":false,"reason":error}
	var result: Error=world.commit_dungeon_play(candidate,changes)
	if result!=OK:return {"ok":false,"reason":problem if save_blocked else "던전 저장 실패 · 재시도 필요"}
	var refresh: bool=not changes.is_empty() or candidate.active.get("buffs",{})!=state.active.get("buffs",{}) or candidate.active.get("reroll_stat","")!=state.active.get("reroll_stat","")
	state=candidate;problem=""
	if refresh:world._update_hud()
	changed.emit();return {"ok":true}

func snapshot(candidate: Dictionary = {}) -> Dictionary:
	var out: Dictionary=(state if candidate.is_empty() else candidate).duplicate(true)
	if not out.active.is_empty() and out.active.kind=="orim" and out.active.get("id","")==state.active.get("id",""):
		for token: String in actors:
			var actor: Variant=actors[token]
			if is_instance_valid(actor) and not actor.dead and out.active.get("issued",{}).has(token):
				out.active.issued[token].hp=int(actor.hp);out.active.issued[token].mp=int(actor.mp)
	return out

func defer_candidate(candidate: Dictionary, changes: Dictionary) -> void:
	pending={"candidate":candidate,"changes":changes,"base":{"inventory":world.inventory.duplicate(true),"item_instances":world.item_instances.duplicate(true),"gold":world.gold,"experience":world.experience,"hp":world.hp,"mp":world.mp,"blessing":world.ain_service.blessing}}

func pending_changes() -> Dictionary:
	var changes: Dictionary=pending.changes.duplicate(true);var base: Dictionary=pending.base
	if changes.has("inventory"):
		var result: Dictionary=world.inventory.duplicate(true);var names: Dictionary=base.inventory.duplicate(true);names.merge(changes.inventory,true)
		for name: String in names:
			var value: int=int(result.get(name,0))+int(changes.inventory.get(name,0))-int(base.inventory.get(name,0))
			if value<0:return {"blocked":true,"reason":"대기 거래의 소비 수량이 달라졌습니다. 저장 취소 또는 아이템 확인이 필요합니다."}
			if value==0:result.erase(name)
			else:result[name]=value
		changes.inventory=result
	if changes.has("item_instances"):
		var result: Dictionary=world.item_instances.duplicate(true);var ids: Dictionary=base.item_instances.duplicate(true);ids.merge(changes.item_instances,true)
		for id: String in ids:
			var before: Variant=base.item_instances.get(id);var after: Variant=changes.item_instances.get(id)
			if before==after:continue
			if before!=null and (not result.has(id) or result[id]!=before or world._item_locked(str(before.name),id)):return {"blocked":true,"reason":"대기 거래의 실물 개체가 변경/잠금 상태입니다. 저장 취소 또는 확인이 필요합니다."}
			if before==null and result.has(id):return {"blocked":true,"reason":"실물 개체 ID 충돌"}
			if after==null:result.erase(id)
			else:result[id]=after
		changes.item_instances=result
	for key: String in ["gold","experience","hp","mp"]:
		if changes.has(key):changes[key]=int(world.get(key))+int(changes[key])-int(base[key])
	if changes.has("hp"):changes.hp=clampi(int(changes.hp),0,world._effective_max_hp())
	if changes.has("mp"):changes.mp=clampi(int(changes.mp),0,world.max_mp)
	if int(changes.get("gold",0))<0 or int(changes.get("experience",0))<0:return {"blocked":true,"reason":"대기 거래 잔액 부족"}
	if changes.has("ainhasad_state"):
		var ain: Dictionary=world.ain_service.export_state().duplicate(true)
		ain.blessing=clampi(world.ain_service.blessing+int(changes.ainhasad_state.blessing)-int(base.blessing),0,world.ain_service.MAX_BLESSING)
		changes.ainhasad_state=ain
	return changes

func cancel_pending() -> Dictionary:
	if save_blocked:return {"ok":false,"reason":"저장 후보 상태가 불확실하므로 다시 불러오기가 필요합니다."}
	pending.clear();changed.emit();return {"ok":true}

func configure_settings(changes: Dictionary) -> Dictionary:
	if not state.active.is_empty() or not pending.is_empty():return {"ok":false,"reason":"현재 도전과 보상을 먼저 처리하세요."}
	for key: String in changes:
		if not defaults().has(key):return {"ok":false,"reason":"알 수 없는 자체 설정: "+key}
	var next:=state.duplicate(true);next.settings.merge(changes,true)
	return commit(next)

func day(now: int) -> int:
	return maxi(int(state.day),CLOCK.korean_daily_key(now))

func period(group: Dictionary, now: int) -> int:
	var d:=day(now)
	var reset:=str(group.get("reset",{}).get("Name","Daily"))
	if reset=="WeeklyWed":return floori(float(d-6)/7.0)
	if reset=="WeeklyMon":return floori(float(d-4)/7.0)
	if reset=="Monthly":
		var t:=Time.get_datetime_dict_from_unix_time(now+4*3600);return int(t.year)*12+int(t.month)
	return d if reset!="Specific" or state.settings.specific_daily else 0

func pool(group_id: int, now: int) -> Dictionary:
	var key:=str(group_id)
	var group: Dictionary=rules.time_by_id.get(group_id,{})
	var cycle:=period(group,now)
	var base: int=int(group.row.TimeLimit)*int(state.settings.group_time_scale) if not group.is_empty() else int(state.settings.ungrouped_time)
	var p: Dictionary=state.pools.get(key,{"period":cycle,"base":base,"bonus":0}).duplicate(true)
	if cycle>int(p.period) and (state.active.is_empty() or not group_id in state.active.get("groups",[])):
		p={"period":cycle,"base":base,"bonus":int(p.bonus) if state.settings.carry_bonus else 0}
	return p

## Why no time is left in one of these pools ("" = there is some), with when it
## fills again (period(): every reset is at 05:00 Korea time).
const RESET_TEXT: Dictionary={"WeeklyWed":"수요일 05:00","WeeklyMon":"월요일 05:00","Monthly":"매월 1일 05:00"}
func time_block(groups: Array, now: int = -1) -> String:
	if now<0:now=int(Time.get_unix_time_from_system())
	for group_id: int in groups:
		var p:=pool(group_id,now)
		if int(p.base)+int(p.bonus)>0:continue
		var group: Dictionary=rules.time_by_id.get(group_id,{})
		var reset: String=str(group.get("reset",{}).get("Name","Daily"))
		var timed: bool=group.is_empty() or int(group.row.TimeLimit)>0
		var parts: Array[String]=[refusal_text(TIME_REFUSAL_TEXT_ID,"던전 이용 시간을 모두 사용하여 이동할 수 없습니다.").trim_suffix(".") if timed else "던전 이용 시간이 없습니다"]
		if timed and (reset!="Specific" or state.settings.specific_daily):parts.append("%s에 다시 채워집니다" % RESET_TEXT.get(reset,"매일 05:00"))
		if rules.get("recharge_groups") is Dictionary and rules.recharge_groups.has(group_id):parts.append("시간 충전석으로 채울 수 있습니다")
		return " · ".join(parts)
	return ""

## --- Time of a Land, whichever way it is entered ----------------------------
## User decision 2026-12-24 ("추천대로"): like the original LandTimeLimit, which
## belongs to the Land and not to a way in, the hours of the 특수 던전 pools run
## while the player is in one of their Lands, also after 하딘, 아도니스, a stair
## or an AUTO schedule's return, and no way leads in when they are spent.
## Only pools a SpecialDungeon row uses: the towers and world dungeons stay
## always open (user decision "상시오픈으로 바꾸고 종결").
var _timed_generation: int=-1
var _timed_pools: Dictionary={}
var _timed_lands: Dictionary={}

## {"stage_id","groups"} of a Land with such a pool, or {}.
func timed_land(land_id: int) -> Dictionary:
	if DEFINITIONS.not_installed():return {}
	if _timed_generation!=DEFINITIONS.cache_generation():
		_timed_generation=DEFINITIONS.cache_generation();_timed_pools={};_timed_lands={}
	if _timed_lands.has(land_id):return _timed_lands[land_id]
	var groups: Array=_land_pools(land_id)
	var found: Dictionary={}
	if not groups.is_empty():
		if _timed_pools.is_empty():
			var dungeons: Array=DEFINITIONS.rows("SpecialDungeon").duplicate()
			dungeons.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:return int(a.ID)<int(b.ID))
			for dungeon: Dictionary in dungeons:
				for link: Dictionary in DEFINITIONS.related("LandTeleportTerritories","LandTeleportID",int(dungeon.LandTeleportID)):
					var land: int=int(DEFINITIONS.row("Territories",int(link.TerritoryID)).get("LandID",-1))
					var used: Array=_land_pools(land)
					if used.is_empty():continue
					if not _timed_pools.has(str(used)):_timed_pools[str(used)]={"stage_id":int(dungeon.ID),"groups":used}
					if not _timed_pools.has(land):_timed_pools[land]={"stage_id":int(dungeon.ID),"groups":used}
		found=_timed_pools.get(land_id,_timed_pools.get(str(groups),{}))
	_timed_lands[land_id]=found
	return found

## A loaded save holds the ids as floats.
static func _same_pools(a: Array, b: Array) -> bool:
	return not a.is_empty() and a.map(func(id: Variant) -> int:return int(id))==b.map(func(id: Variant) -> int:return int(id))

static func _land_pools(land_id: int) -> Array:
	return DEFINITIONS.related("LandTimeLimit","LandID",land_id).map(func(row: Dictionary) -> int:return int(row.LandTimeLimitGroupID))

## The refusal arrival_refusal() shows as it stands.
static var last_land_refusal: String=""

## Why `land_id` cannot be entered now for its hours ("" when it can).
func land_refusal(land_id: int, now: int=-1) -> String:
	var timed: Dictionary=timed_land(land_id)
	if timed.is_empty() or save_blocked or not state.settings.enabled:return ""
	# From floor to floor of the same dungeon the running hour decides.
	if state.active.get("kind","")=="special" and _same_pools(state.active.groups,timed.groups):return ""
	var refusal: String=ORIM_BUSY_TEXT if state.active.get("kind","")=="orim" else time_block(timed.groups,now)
	if not refusal.is_empty():
		last_land_refusal=refusal
		_refused_pool=0 if refusal==ORIM_BUSY_TEXT else int(timed.groups[0])
	return refusal

## The pool whose spent hours gave this refusal, or 0.
var _refused_pool: int=0
func refused_pool(reason: String) -> int:
	return _refused_pool if not reason.is_empty() and reason==last_land_refusal else 0

## A Land with a pool the player stands in without a session: its hour runs
## from now. Spent (a saved spot, for one): back to the village.
func _start_land_session(now: int) -> void:
	if special_return_land>=0 or not world.has_method("orim_current_land"):return
	var here: Dictionary=world.orim_current_land()
	if here.is_empty():return
	var timed: Dictionary=timed_land(int(here.land_id))
	if timed.is_empty() or not rules.special_by_id.has(int(timed.stage_id)):return
	if not time_block(timed.groups,now).is_empty():
		_special_return("던전 이용 시간이 모두 소진되어 마을로 귀환합니다.")
		return
	var next:=state.duplicate(true)
	for group_id: int in timed.groups:next.pools[str(group_id)]=pool(group_id,now)
	next.active=_fresh_run("special",int(timed.stage_id),now,timed.groups.duplicate())
	next.active.land=int(here.land_id)
	next.active.home={}
	next.next=int(next.next)+1;next.day=day(now)
	if commit(next).get("ok",false):special_last_tick=now;special_skip=0;special_note=""

const ORIM_BUSY_TEXT: String="오림의 흔적 도전 또는 보상 수령을 먼저 마쳐 주세요."
func _fresh_run(kind: String, identifier: int, now: int, groups: Array) -> Dictionary:
	var rng:=RandomNumberGenerator.new();rng.randomize()
	return {"kind":kind,"id":kind+":"+str(int(state.next)),"stage_id":identifier,"map_id":world.active_map_id,"status":"active","started":now,"last":now,"duration":int(state.settings.duration) if kind=="orim" else 0,"seed":rng.randi_range(1,2000000000),"cursor":0,"remaining_count":0,"groups":groups,"buffs":{},"events":{},"rewards":[],"issued":{},"rerolls":0,"reroll_stat":""}

## Hours can be charged while they run, too: the seconds not yet booked are taken
## at the next accounting step.
func charge_refusal() -> String:
	return "" if state.active.get("kind","")=="special" and state.settings.enabled and not save_blocked and pending.is_empty() else check_idle()

func check_idle() -> String:
	if not state.settings.enabled:return "자체 던전 실행을 켜 주세요."
	if save_blocked:return problem
	if not pending.is_empty():return "실패한 저장 재시도를 먼저 처리하세요."
	if state.active.get("kind","")=="orim":return ORIM_BUSY_TEXT
	if not state.active.is_empty():return "현재 실행 또는 보상 수령을 먼저 처리하세요."
	if not world.source_dungeon_runs.state.active.is_empty() and world.source_dungeon_runs.state.active.status in ["active","cleared"]:return "시련탑 도전을 먼저 처리하세요."
	return ""

func payment(currency: int, amount: int) -> Dictionary:
	if amount==0:return {"ok":true}
	if currency==1:return {"ok":world.gold>=amount,"gold":world.gold-amount,"reason":"아데나 부족"}
	return ECONOMY.payment(world,currency,amount)

var _begin_loading_busy: bool = false

func begin(kind: String, identifier: int, now: int = -1, character_id: int = 0) -> Dictionary:
	if _begin_loading_busy: return {"ok":false,"reason":"던전 이동을 준비하고 있습니다."}
	return call("_begin_impl",kind,identifier,now,character_id,false)

func begin_loading(kind: String, identifier: int, now: int = -1, character_id: int = 0) -> Dictionary:
	if _begin_loading_busy: return {"ok":false,"reason":"던전 이동을 준비하고 있습니다."}
	_begin_loading_busy=true
	var result: Dictionary=await _begin_impl(kind,identifier,now,character_id,true)
	_begin_loading_busy=false
	return result

func _begin_impl(kind: String, identifier: int, now: int, character_id: int, loading: bool) -> Dictionary:
	if now<0:now=int(Time.get_unix_time_from_system())
	var error:=check_idle()
	if not error.is_empty():return {"ok":false,"reason":error}
	var entry: Dictionary=rules.stage("orim",identifier) if kind=="orim" else rules.special_by_id.get(identifier,{})
	if entry.is_empty():return {"ok":false,"reason":"원본 정의 없음"}
	var level_refusal:=_level_refusal(entry)
	if not level_refusal.is_empty():return {"ok":false,"reason":level_refusal}
	var next:=state.duplicate(true);var cost: Dictionary;var groups: Array=[]
	var orim_run: Dictionary={}
	var orim_stage: Dictionary={}
	var orim_home: Dictionary={}
	if kind=="orim":
		if not rules.ensure_orim() or rules.orim_actor_types.is_empty():return {"ok":false,"reason":"원본 523 오림 NPC 정의(OrimsTrailNpc/NpcClass)를 읽지 못했습니다."}
		var model: Dictionary=orim_model()
		if not bool(model.get("ok",false)):return {"ok":false,"reason":"오림의 흔적 원본 표: "+str(model.get("problem",""))}
		var heroes: Array=ORIM_RUN.selectable(model)
		if character_id<=0 and not heroes.is_empty():character_id=int(heroes[0].id)
		orim_run=ORIM_RUN.start(model,character_id)
		if orim_run.is_empty():return {"ok":false,"reason":"선택할 수 없는 오림 영웅입니다."}
		orim_stage=model.stages.get(identifier,{})
		if world.has_method("orim_current_land"):orim_home=world.orim_current_land()
		if orim_home.is_empty():
			choose_template() # Visual fallback only; Orim NPCs use their original sprites.
			if not placement_point().is_finite():return {"ok":false,"reason":"현재 지역의 검증된 배치 공간이 필요합니다. 입장 비용을 보존했습니다."}
		var budget: String=("hard:" if bool(entry.stage.IsHard) else "normal:")+str(day(now))
		if int(next.attempts.get(budget,0))>=int(state.settings.attempts):return {"ok":false,"reason":"오늘 이 모드 도전 횟수 소진"}
		cost=payment(int(state.settings.entry_currency),int(state.settings.entry_cost))
		var used: int=int(next.attempts.get(budget,0))+1
		# Only today's count per mode is read; older days are dropped.
		_drop_other_days(next.attempts,budget);next.attempts[budget]=used
	else:
		# Every refusal comes before anything is charged (user report
		# 2026-11-22 "던전 입장 안 됨, 시간만 지나감").
		var blocked: String=special_block(entry)
		if not blocked.is_empty():return {"ok":false,"reason":blocked}
		var currency:=int(entry.teleport.CurrencyID)
		cost=payment(currency,int(entry.teleport.TeleportCost)) if currency in [1,4,174] else consume_source(int(entry.currency.sources[0].ClassID),int(entry.teleport.TeleportCost))
		for g: Dictionary in entry.destinations[0].place.time_groups:groups.append(int(g.row.ID))
		if groups.is_empty():groups=[-identifier] # Clearly own ungrouped-session pool.
		var spent: String=time_block(groups,now)
		if not spent.is_empty():return {"ok":false,"reason":spent}
		for group_id: int in groups:next.pools[str(group_id)]=pool(group_id,now)
	if not cost.get("ok",false):return cost
	cost.erase("ok");cost.erase("reason")
	next.active=_fresh_run(kind,identifier,now,groups)
	if kind=="orim":next.active.orim=orim_run
	next.next=int(next.next)+1;next.day=day(now)
	if kind=="special":
		if loading: return await _special_enter_impl(next,cost,entry,now,true)
		return call("_special_enter_impl",next,cost,entry,now,false)
	if not orim_home.is_empty():
		if loading: return await _enter_orim_source(next,cost,orim_stage,orim_home,true)
		return call("_enter_orim_source",next,cost,orim_stage,orim_home,false)
	var result:=commit(next,cost)
	if result.get("ok",false):
		_reset_orim_clock()
		orim_travel_note="523 원문 필드가 아님 · 현재 지역"
		result["travel"]=false
	return result

## --- 특수 던전 (시간 던전): real entry into the original Land -----------------
## The original SpecialDungeon row is a LandTeleport: its cost is paid and the
## player is moved into one of its LandTeleportTerritories boxes (the Land of
## the dungeon). The Land's LandTimeLimit groups drain only while the player is
## inside that Land; leaving it ends the session, and an empty pool or 나가기
## sends the player back to the village (기란 마을, the game's start village).
## Earlier builds started the session on the current field without any move
## (time drained while the player never entered): see migrate_special_sessions.
## Seconds of one accounting step: a gap longer than this (app paused, game
## closed, a long hitch) is not charged.
const SPECIAL_MAX_STEP := 5
## The session is saved at most this often while inside (the 10-second
## batching of non-critical saves); leaving / exhaustion save at once.
const SPECIAL_SAVE_SECONDS := 10
var special_last_tick := 0
var special_skip := 0
var special_note := ""
## Land a closed session still has to leave (the return was refused, e.g.
## while stunned): retried every accounting step until out of that Land.
var special_return_land := -1

## The original sentence of a refused entry: ErrorMessage ProtocolID 1803,
## ErrorCode 4 (level) and 6 (time) -> UIErrorTextData_Korean. The fallback is
## the same sentence for a missing row.
const DEFINITIONS=preload("res://scripts/resources/current523_definition_rows.gd")
const LEVEL_REFUSAL_TEXT_ID: int=4671
const TIME_REFUSAL_TEXT_ID: int=4691
static func refusal_text(id: int, fallback: String) -> String:
	var text: String=str(DEFINITIONS.row("UIErrorTextData_Korean",id).get("Description","")).strip_edges()
	return text if not text.is_empty() else fallback

func _level_refusal(entry: Dictionary) -> String:
	var minimum:=0;var maximum:=0
	for requirement: Dictionary in entry.get("prerequisites",entry.get("place",{}).get("attributes",[])):
		if requirement.type=="MinLevel":minimum=maxi(minimum,int(requirement.row.Value))
		if requirement.type=="MaxLevel":maximum=int(requirement.row.Value)
	if world.level<minimum:return refusal_text(LEVEL_REFUSAL_TEXT_ID,"캐릭터 레벨이 낮아 입장할 수 없습니다.")
	return "이 던전은 %d레벨까지 입장할 수 있습니다." % maximum if maximum>0 and world.level>maximum else ""

## Why a special dungeon card is refused now, apart from its time (time_block)
## and its cost ("" when it is not): asked before the confirmation. begin()
## judges again.
func special_refusal(entry: Dictionary) -> String:
	for reason: String in [check_idle(),_level_refusal(entry)]:
		if not reason.is_empty():return reason
	return special_block(entry)

## "" when a special dungeon row can be entered now (apart from the level,
## the time pool and the cost, which begin() judges), else the reason.
func special_block(entry: Dictionary) -> String:
	if world.has_method("source_travel_landing_readiness"):
		return special_preview_blocks([entry])[0]
	return _special_block_from(special_lands(entry), {})

## One preview per batch of newly visible cards. Discard it before returning to
## input processing, so opening the confirmation and entering both recheck.
func special_preview_blocks(entries: Array[Dictionary]) -> Array[String]:
	if world.has_method("source_travel_landing_readiness"):
		return _special_landing_blocks(entries)
	var destinations: Array[Array] = []
	var unique_lands: Array[int] = []
	for entry: Dictionary in entries:
		var lands: Array = special_lands(entry)
		destinations.append(lands)
		for land_id: int in lands:
			if not unique_lands.has(land_id): unique_lands.append(land_id)
	var checked: Dictionary = {}
	if not unique_lands.is_empty() and world.has_method("dungeon523_preview_land_readiness"):
		checked = world.dungeon523_preview_land_readiness(unique_lands)
	var blocks: Array[String] = []
	for lands: Array in destinations:
		blocks.append(_special_block_from(lands, checked))
	return blocks

func _special_landing_blocks(entries: Array[Dictionary]) -> Array[String]:
	var destinations: Array[Dictionary] = []
	var end_indices := PackedInt32Array()
	for entry: Dictionary in entries:
		for box: Dictionary in entry.get("destinations", []):
			var t: Dictionary = box.place.territory
			destinations.append({"land":int(t.LandID), "bounds":[t.StartX, t.StartY, t.EndX, t.EndY]})
		end_indices.append(destinations.size())
	var reasons: Array[String] = world.call("source_travel_landing_readiness", destinations)
	var blocks: Array[String] = []
	var start: int = 0
	for end: int in end_indices:
		var reason: String = reasons[start] if start < end else "입장 지역 정보가 없어 입장할 수 없습니다."
		for i: int in range(start, end):
			if reasons[i].is_empty():
				reason = ""
				break
		blocks.append(reason)
		start = end
	return blocks

func _special_block_from(lands: Array, checked: Dictionary) -> String:
	if lands.is_empty():return "입장 지역 정보가 없어 입장할 수 없습니다."
	if not world.has_method("dungeon523_land_ready"):return "원본 지도에서만 입장할 수 있습니다."
	var first_problem: String = ""
	for land_id: int in lands:
		var reason: String = checked[land_id] if checked.has(land_id) else world.dungeon523_land_ready(land_id)
		if reason.is_empty(): return ""
		if first_problem.is_empty(): first_problem = reason
	return first_problem

## The original Lands of a special dungeon's LandTeleportTerritories boxes.
static func special_lands(entry: Dictionary) -> Array:
	var out: Array=[]
	for d: Dictionary in entry.get("destinations",[]):
		var land_id: int=int(d.get("place",{}).get("land",{}).get("ID",d.get("place",{}).get("territory",{}).get("LandID",0)))
		if land_id>0 and not land_id in out:out.append(land_id)
	return out

func _special_enter_impl(next: Dictionary, cost: Dictionary, entry: Dictionary, now: int, loading: bool) -> Dictionary:
	var home: Dictionary=world.orim_current_land() if world.has_method("orim_current_land") else {}
	var changes: Dictionary={}
	for key: String in cost:
		if key not in ["gold","inventory","item_instances"]:return {"ok":false,"reason":"이 입장 재화는 아직 사용할 수 없습니다."}
		changes[key]=cost[key]
	var boxes: Array=entry.destinations.duplicate()
	boxes.shuffle() # The original server picks one of the declared boxes.
	var last_reason: String="입장할 수 없습니다."
	var loading_started: int=Time.get_ticks_msec()
	for d: Dictionary in boxes:
		var t: Dictionary=d.place.territory
		var land_id: int=int(t.LandID)
		var candidate: Dictionary=next.duplicate(true)
		candidate.active.land=land_id
		candidate.active.home=home
		candidate.active.last=now
		candidate=snapshot(candidate)
		candidate.revision=int(state.get("revision",0))+1
		var error:=valid(candidate)
		if not error.is_empty():return {"ok":false,"reason":error}
		var save: Dictionary=changes.duplicate(true)
		save["source_dungeon_play"]=candidate
		var moved: Dictionary
		if loading: moved=await world.dungeon523_enter_land_loading(land_id,[int(t.StartX),int(t.StartY),int(t.EndX),int(t.EndY)],save)
		else: moved=world.dungeon523_enter_land(land_id,[int(t.StartX),int(t.StartY),int(t.EndX),int(t.EndY)],save)
		if moved.get("ok",false):
			state=candidate;problem=""
			if changes.has("inventory"):world.inventory=changes.inventory
			if changes.has("item_instances"):world.item_instances=changes.item_instances;world._invalidate_equipment_static()
			special_last_tick=now;special_skip=0;special_note="";special_return_land=-1
			if loading:
				# Exclude the loading interval from the first live tick, too.
				special_skip=int((Time.get_ticks_msec()-loading_started)/1000)
				special_last_tick=now+special_skip
			world._update_hud();changed.emit()
			return {"ok":true,"travel":true,"land_id":land_id}
		if moved.get("uncertain",false):
			save_blocked=true;problem="던전 입장 저장 결과가 확정되지 않았습니다. 저장을 다시 불러오세요."
			return {"ok":false,"reason":problem}
		last_reason=str(moved.get("reason",last_reason))
	return {"ok":false,"reason":"던전으로 이동하지 못해 입장하지 않았습니다. 비용과 시간은 차감되지 않았습니다. ("+last_reason+")"}

## Leaves the dungeon Land for the village (나가기 / time over). The session
## is already closed by the caller.
func _special_return(message: String) -> void:
	call("_special_return_impl", message, false)

func _special_return_impl(message: String, loading: bool) -> Dictionary:
	special_note=message
	if not world.has_method("dungeon523_return_to_village"):
		return {"ok": false, "reason": "원본 지도에서 귀환할 수 없습니다."}
	var here: Dictionary=world.orim_current_land() if world.has_method("orim_current_land") else {}
	var moved: Dictionary
	if loading: moved = await world.dungeon523_return_to_village_loading()
	else: moved = world.dungeon523_return_to_village()
	if moved.get("ok",false):
		special_return_land=-1;world.hud.show_message(message)
	else:
		if special_return_land<0:world.hud.show_message(message)
		special_return_land=int(here.get("land_id",-1))
	return moved

func _retry_special_return() -> void:
	var here: Dictionary=world.orim_current_land() if world.has_method("orim_current_land") else {}
	if here.is_empty() or int(here.land_id)!=special_return_land:special_return_land=-1;return
	_special_return(special_note)

## Before 2026-11-22 a special session never moved the player and drained its
## pools on the current field, also while the game was closed. Such a session
## is closed and the base time of the current period is given back (the bonus
## time from 충전석 cannot be told apart from a real use and is kept as is).
func migrate_special_sessions(now: int) -> bool:
	if bool(state.get("special_travel_v1",false)):return false
	var run: Dictionary=state.active
	if not run.is_empty() and run.get("kind","")=="special" and not run.has("land"):state.active={}
	for key: String in state.pools:
		var group_id: int=int(key)
		var group: Dictionary=rules.time_by_id.get(group_id,{})
		var full: int=int(group.row.TimeLimit)*int(state.settings.group_time_scale) if not group.is_empty() else int(state.settings.ungrouped_time)
		var p: Dictionary=state.pools[key]
		if int(p.period)==period(group,now) and int(p.base)<full:p.base=full
	state["special_travel_v1"]=true
	return true

## Original Land entry commits the fee, daily attempt and return point with
## the same arrival save. No session starts while the map is being prepared.
func _enter_orim_source(candidate: Dictionary, cost: Dictionary, stage: Dictionary, home: Dictionary, loading: bool) -> Dictionary:
	if stage.is_empty(): return {"ok":false,"reason":"오림 원본 도착 지역을 확인할 수 없습니다."}
	var land_id: int=int(stage.land_id)
	candidate.active.home=home
	candidate.active.land=land_id
	candidate.revision=int(state.get("revision",0))+1
	var error: String=valid(candidate)
	if not error.is_empty(): return {"ok":false,"reason":error}
	var save: Dictionary=cost.duplicate()
	save["source_dungeon_play"]=candidate
	var entry: Dictionary = rules.stage("orim",int(candidate.active.stage_id))
	var entry_line: String = ORIM.entry_line(entry.get("messages",[]),int(candidate.active.orim.character))
	var t: Dictionary=stage.territory
	var bounds: Array=[int(t.StartX),int(t.StartY),int(t.EndX),int(t.EndY)]
	var moved: Dictionary
	if loading: moved=await world.orim_enter_land_loading(land_id,bounds,save)
	else: moved=world.orim_enter_land(land_id,bounds,save)
	if moved.get("uncertain",false) or (moved.get("ok",false) and not moved.get("saved",false)):
		save_blocked=true
		problem="오림 입장 저장 결과가 확정되지 않았습니다. 저장을 다시 불러오세요."
		return {"ok":false,"reason":problem}
	if not moved.get("ok",false):
		return {"ok":false,"reason":"오림에 입장하지 못했습니다. 비용과 도전 횟수는 차감되지 않았습니다. ("+str(moved.get("reason",""))+")"}
	state=candidate
	problem=""
	if cost.has("inventory"):world.inventory=cost.inventory
	if cost.has("ainhasad_state"):world.ain_service.blessing=int(cost.ainhasad_state.blessing)
	_reset_orim_clock()
	orim_travel_note=str(stage.land_name)
	world._update_hud()
	changed.emit()
	if not entry_line.is_empty():
		world.hud.append_log(entry_line)
		world.hud.show_message(entry_line)
	return {"ok":true,"travel":true,"land_id":land_id}

func _orim_return() -> void:
	call("_orim_return_impl", false)

func _orim_return_impl(loading: bool) -> void:
	var home: Dictionary=state.active.get("home",{}) if not state.active.is_empty() else {}
	if home.is_empty() or not world.has_method("orim_enter_land"):return
	var here: Dictionary=world.orim_current_land()
	if here.is_empty() or int(here.land_id)==int(home.land_id):return
	if not timed_land(int(home.land_id)).is_empty():
		# Started inside a 특수 던전: a finished run would stand there uncounted.
		var back: Dictionary
		if loading: back = await world.dungeon523_return_to_village_loading()
		else: back = world.dungeon523_return_to_village()
		orim_return_note="귀환 완료" if back.get("ok",false) else "귀환 실패: "+str(back.get("reason",""))
		return
	var c: Array=home.cell
	var bounds := [maxi(0,int(c[0])-3),maxi(0,int(c[1])-3),int(c[0])+3,int(c[1])+3]
	var moved: Dictionary
	if loading: moved = await world.orim_enter_land_loading(int(home.land_id), bounds)
	else: moved = world.orim_enter_land(int(home.land_id), bounds)
	orim_return_note="귀환 완료" if moved.get("ok",false) else "귀환 실패: "+str(moved.get("reason",""))
	if not moved.get("ok",false):world.hud.show_message("오림 출발 지점 귀환 실패 · 아덴 귀환을 사용하세요 ("+str(moved.get("reason",""))+")")

func _reset_orim_clock() -> void:
	orim_clock_ms=0.0;orim_ready.clear();orim_casters.clear();orim_casters_key="";orim_dirty=false;orim_last_save_ms=Time.get_ticks_msec()

func consume_source(item_id: int, amount: int) -> Dictionary:
	var inventory: Dictionary=world.inventory.duplicate(true);var instances: Dictionary=world.item_instances.duplicate(true);var selected: Array[String]=[];var name: String=""
	for id: String in instances:
		var record: Variant=instances[id].get("record",{})
		if record is Dictionary and record.get("source_snapshot","")=="current523" and record.get("source","")=="lineagem_current523" and record.get("sourceId","")=="m523:item:"+str(item_id) and int(record.get("source_item_class_id",0))==item_id:
			if name.is_empty():name=str(instances[id].name)
			if instances[id].name==name and not world._item_locked(name,id):selected.append(id)
	if selected.size()<amount or ECONOMY.count(inventory.get(name,0))<amount:return {"ok":false,"reason":"원본 ID가 확인된 실물 아이템 부족"}
	selected.sort()
	for i: int in range(amount):instances.erase(selected[i])
	inventory[name]=int(inventory[name])-amount
	if int(inventory[name])==0:inventory.erase(name)
	return {"ok":true,"inventory":inventory,"item_instances":instances}

## consume=false: the caller already debited the stone (bag use of an original physical
## stack, current523_native_stack.use_time_recharge); only the pool is charged.
func recharge(item_id: int, now: int = -1, consume: bool = true) -> Dictionary:
	if now<0:now=int(Time.get_unix_time_from_system())
	var error:=charge_refusal()
	if not error.is_empty():return {"ok":false,"reason":error}
	var item: Dictionary=rules.recharge_by_item.get(item_id,{})
	if item.is_empty() or bool(item.item.row.TestItem) or world.level<int(item.item.row.LevelLimitMin) or (int(item.item.row.LevelLimitMax)>0 and world.level>int(item.item.row.LevelLimitMax)):return {"ok":false,"reason":"충전석 종류·레벨 조건 불충족"}
	if RETIRED_ITEMS.item(item_id) or RETIRED_ITEMS.display_name(str(item.item.name)):return {"ok":false,"reason":RETIRED_ITEMS.REASON}
	if not state.settings.preserve_items and expired(item.item,now):return {"ok":false,"reason":"원본 날짜 기준 만료 아이템"}
	var id:=int(item.group_id);var p:=pool(id,now);var cap:=int(rules.time_by_id[id].row.MaxRechargeTime)*int(state.settings.group_time_scale)
	if cap==0:cap=int(state.settings.zero_cap)
	if int(p.bonus)+3600>cap:return {"ok":false,"reason":"별도 충전시간 상한 초과 · 아이템 보존"}
	var changes: Dictionary={"ok":true}
	if consume:
		changes=consume_source(item_id,1)
		if not changes.get("ok",false):changes=consume_own_recharger(item_id)
		if not changes.get("ok",false):return changes
	changes.erase("ok");p.bonus=int(p.bonus)+3600
	var next:=state.duplicate(true);next.pools[str(id)]=p;next.day=day(now)
	return commit(next,changes)

func expired(item: Dictionary, now: int) -> bool:
	for deletion: Dictionary in item.get("deletion",[]):
		if deletion.get("date") is Dictionary:
			var d: Dictionary=deletion.date
			var iso: String="%04d-%02d-%02dT%02d:%02d:00" % [int(d.Year),int(d.Month),int(d.Day),int(d.Hour),int(d.Minute)]
			if now>=Time.get_unix_time_from_datetime_string(iso)-9*3600:return true
	return false

func choose_template() -> bool:
	if not template.is_empty():return true
	for child: Node in world.monsters_root.get_children():
		if child is TwilightMonster and not child.dead:
			var records: Dictionary=world.field_population.records
			if records.has(child.monster_name):template=records[child.monster_name].duplicate(true);return true
	# An original Orim Land has no resident monsters: borrow the first known
	# field record's visual (visual only; stats come from the Orim NpcClass).
	for record: Variant in world.field_population.records.values():
		if record is Dictionary and record.has("name"):template=record.duplicate(true);return true
	for record: Dictionary in world.monster_db:
		if not bool(record.get("catalog_only",false)) and record.has("name"):template=record.duplicate(true);return true
	return false

func tick(delta: float, now: int = -1) -> void:
	if not orim_state().is_empty() and state.active.status=="active" and pending.is_empty():_orim_cast(delta)
	_orim_hero_visual(delta)
	tick_clock+=delta
	if tick_clock<0.5:return
	tick_clock=0
	if now<0:now=int(Time.get_unix_time_from_system())
	if not pending.is_empty():
		var changes:=pending_changes()
		if changes.get("blocked",false):problem=str(changes.reason);return
		var previous_run: Dictionary = state.active
		var save_started := FRAME_HITCH.now()
		var done:=commit(pending.candidate,changes)
		FRAME_HITCH.detail("dungeon.save_retry", save_started)
		if done.get("ok",false):
			pending.clear()
			var finished_orim: bool = (previous_run.get("kind","") == "orim"
				and previous_run.get("status","") == "active"
				and state.active.get("id","") == previous_run.id
				and state.active.get("status","") in ["cleared","failed"])
			if finished_orim:
				_after_orim_finish_saved()
			elif state.active.is_empty() or state.active.status!="active":cleanup()
			if changes.has("experience"):world._check_level_up();world._request_deferred_save()
		return
	if special_return_land>=0 and state.active.is_empty():
		var return_started := FRAME_HITCH.now()
		_retry_special_return()
		FRAME_HITCH.detail("dungeon.return_retry", return_started)
	if state.active.is_empty() and not save_blocked and state.settings.enabled:_start_land_session(now)
	if state.active.is_empty() or state.active.status!="active":return
	var run: Dictionary=state.active
	if run.kind=="special":
		_tick_special(run,now);changed.emit();return
	if str(run.map_id)!=world.active_map_id:
		var leave_started := FRAME_HITCH.now()
		stop(now)
		FRAME_HITCH.detail("dungeon.leave_map", leave_started)
		return
	if run.has("land") and world.has_method("orim_current_land"):
		var here: Dictionary=world.orim_current_land()
		if not here.is_empty() and int(here.land_id)!=int(run.land):
			var leave_started := FRAME_HITCH.now()
			stop(now,false)
			FRAME_HITCH.detail("dungeon.leave_land", leave_started)
			return
	if orim_dirty and Time.get_ticks_msec()-orim_last_save_ms>=ORIM_SAVE_MSEC:
		var save_started := FRAME_HITCH.now()
		_orim_flush()
		FRAME_HITCH.detail("dungeon.orim_checkpoint", save_started)
	if now>=int(run.started)+int(run.duration):
		var finish_started := FRAME_HITCH.now()
		finish_orim(false,now)
		FRAME_HITCH.detail("dungeon.orim_timeout", finish_started)
		return
	spawn_due(now)
	changed.emit()

## One accounting step inside the dungeon Land: a gap since the previous
## step longer than SPECIAL_MAX_STEP (pause, closed game) is skipped; outside
## the Land the session ends without returning (the player already left).
func _tick_special(run: Dictionary, now: int) -> void:
	var gap: int=now-special_last_tick if special_last_tick>0 else now-int(run.last)
	if gap>SPECIAL_MAX_STEP or gap<0:special_skip+=maxi(0,gap)
	special_last_tick=now
	var here: Dictionary=world.orim_current_land() if world.has_method("orim_current_land") else {}
	if not here.is_empty() and int(here.land_id)!=int(run.get("land",-1)) and _same_pools(timed_land(int(here.land_id)).get("groups",[]),run.groups):
		# Another floor of the same dungeon: the hour runs on.
		run=run.duplicate();run.land=int(here.land_id)
		state=state.duplicate();state.active=run
	if here.is_empty() or int(here.land_id)!=int(run.get("land",-1)):
		account_special(now,true);special_note="던전에서 나왔습니다.";return
	var result: Dictionary=account_special(now)
	if result.get("exhausted",false):
		var return_started := FRAME_HITCH.now()
		_special_return("던전 이용 시간이 모두 소진되어 마을로 귀환합니다.")
		FRAME_HITCH.detail("dungeon.special_return", return_started)

## Seconds left in a special session (the smallest of its pools).
func special_left(now: int = -1) -> int:
	if now<0:now=int(Time.get_unix_time_from_system())
	var run: Dictionary=state.active
	if run.is_empty() or run.get("kind","")!="special":return 0
	var left:=2147483647
	for id: int in run.groups:
		var p: Dictionary=state.pools[str(id)];left=mini(left,maxi(0,int(p.base)+int(p.bonus)-maxi(0,now-int(run.last)-special_skip)))
	return left

func account_special(now: int, stop: bool = false) -> Dictionary:
	var active: Dictionary=state.active
	if active.is_empty() or active.kind!="special":return {"ok":false,"reason":"시간 세션 없음"}
	var elapsed:=maxi(0,now-int(active.last)-special_skip)
	# Do not clone the entire ledger (including unrelated rewards)
	# on each half-second poll. An already-empty pool still commits immediately.
	var exhausted:=false
	for id: int in active.groups:
		var pool_state: Dictionary=state.pools[str(id)]
		if elapsed>=int(pool_state.base)+int(pool_state.bonus):
			exhausted=true
			break
	if not (elapsed>=SPECIAL_SAVE_SECONDS or stop or exhausted):return {"ok":true}
	# Stage just the changed dictionaries; commit() deep-copies the complete
	# candidate before validation and disk write. Live state stays untouched.
	var next:=state.duplicate()
	var run: Dictionary=active.duplicate()
	next.active=run
	next.pools=state.pools.duplicate()
	for id: int in run.groups:
		var p: Dictionary=state.pools[str(id)].duplicate()
		next.pools[str(id)]=p
		var drain:=mini(elapsed,int(p.base)+int(p.bonus));var from_base:=mini(drain,int(p.base))
		p.base=int(p.base)-from_base;p.bonus=int(p.bonus)-(drain-from_base)
	run.last=maxi(now,int(run.last))
	if stop or exhausted:next.active={}
	var save_started := FRAME_HITCH.now()
	var result:=commit(next)
	FRAME_HITCH.detail("dungeon.special_exhausted" if exhausted else ("dungeon.special_stop" if stop else "dungeon.special_checkpoint"), save_started)
	if result.get("ok",false):special_skip=0
	result["exhausted"]=exhausted and result.get("ok",false)
	return result

func timeline(stage_id: int) -> Array:
	var rows: Array=rules.waves(stage_id)
	rows.sort_custom(func(a: Dictionary,b: Dictionary)->bool:return int(a.Second)<int(b.Second) or (int(a.Second)==int(b.Second) and int(a.ID)<int(b.ID)))
	return rows

func spawn_due(now: int) -> void:
	if not rules.ensure_orim():return
	if not choose_template() and state.active.get("orim",{}).is_empty():return
	for token: String in actors.keys():
		if not is_instance_valid(actors[token]) or actors[token].is_queued_for_deletion():actors.erase(token)
	var run: Dictionary=state.active;var rows:=timeline(int(run.stage_id));var elapsed:=maxi(0,now-int(run.started))
	var source_elapsed:=float(elapsed)*420.0/maxf(1,float(run.duration))
	var spawned:=0
	for token: String in run.get("issued",{}):
		if actors.size()>=int(state.settings.live_limit):break
		if not run.events.has(token) and not actors.has(token):
			var issued: Dictionary=run.issued[token]
			if not spawn_actor(issued.row,int(issued.source_id),token):break
	while int(run.cursor)<rows.size() and actors.size()<int(state.settings.live_limit) and spawned<8:
		var row: Dictionary=rows[int(run.cursor)]
		if float(row.Second)>source_elapsed or int(row.Second)>420:break
		if rules.orim_actor_types.get(int(row.NpcClassID),"")=="Boss":run.cursor=int(run.cursor)+1;run.remaining_count=0;continue
		var remaining:=int(run.remaining_count)
		if remaining==0:remaining=int(row.Count)* (int(state.settings.group_size) if int(row.NpcGroupID)!=0 else 1)
		var source_id:=int(row.NpcClassID)
		if source_id==0:
			var members: Array=rules.orim_groups.get(int(row.NpcGroupID),[])
			if not members.is_empty():source_id=int(members[(remaining-1)%members.size()])
		var token: String=str(int(row.ID))+":"+str(remaining)
		if not run.events.has(token):
			if not spawn_actor(row,source_id,token):break
		remaining-=1;spawned+=1
		run.remaining_count=remaining
		if remaining<=0:run.cursor=int(run.cursor)+1
	# Priority final-boss slot cannot be starved by the capped local wave queue.
	for row: Dictionary in rows:
		if rules.orim_actor_types.get(int(row.NpcClassID),"")=="Boss" and float(row.Second)<=source_elapsed:
			var token:=str(int(row.ID))+":boss"
			if not run.events.has(token) and not actors.has(token):spawn_actor(row,int(row.NpcClassID),token)

func placement_point(row: Dictionary = {}) -> Vector2:
	var origin: Vector2=world.player.global_position
	if not origin.is_finite():return Vector2.INF
	# On the original Orim Land a spawn row's TerritoriesID box is used.
	if not state.active.is_empty() and state.active.has("land") and int(row.get("TerritoriesID",0))!=0:
		var box: Dictionary=preload("res://scripts/resources/current523_definition_rows.gd").row("Territories",int(row.TerritoriesID))
		var coords: Variant=world.field_map.get("coordinates") if world.field_map!=null else null
		if not box.is_empty() and coords!=null and int(box.get("LandID",-1))==int(state.active.land):
			for attempt: int in range(32):
				var cell:=Vector2(world.rng.randi_range(int(box.StartX),int(box.EndX)),world.rng.randi_range(int(box.StartY),int(box.EndY)))
				var point: Vector2=coords.to_world(cell)
				if world._is_walkable_world(point):return point
	# Own arena sampling uses the current verified field's existing geometry.
	# No M523 coordinate, landing or collision data is inferred or modified.
	for attempt: int in range(64):
		var point: Vector2=origin+Vector2.from_angle(world.rng.randf()*TAU)*world.rng.randf_range(80.0,450.0)
		if not world._is_walkable_world(point):continue
		var separated:=true
		for actor: Variant in actors.values():
			if is_instance_valid(actor) and actor.global_position.distance_squared_to(point)<784.0:separated=false;break
		if not separated:continue
		if world.field_map.has_method("path") and world.field_map.path(origin,point).is_empty():continue
		return point
	return Vector2.INF

func spawn_actor(row: Dictionary, source_id: int, token: String) -> bool:
	if actors.has(token):return true
	var point:=placement_point(row)
	if not point.is_finite():placement_blocked=true;return false
	placement_blocked=false
	var saved_actor: Dictionary=state.active.issued.get(token,{})
	var monster: TwilightMonster=world.MONSTER_SCENE.instantiate()
	monster.position=world.monsters_root.to_local(point)
	world.monsters_root.add_child(monster)
	var role: String=rules.orim_actor_types.get(source_id,"Monster")
	# Original pixels: the Orim NpcClass.Sprite from the 523 source bank. Only
	# without it the older adaptation borrows a current-field visual.
	var view: Node=null
	if not state.active.get("orim",{}).is_empty():
		view=ORIM_VIEW.new()
		if not view.configure_orim(source_id):
			orim_visual_misses[source_id]=str(view.selection_status.get("reason",""));view.free();view=null
	var record: Dictionary={"name":str(rules.orim_actor_defs.get(source_id,{}).get("name","오림")) if view!=null else str(template.get("name","오림")),"source":"orim523_spawn" if view!=null else "twilight_dungeon_visual_adapter","lv":maxi(1,int(row.Level)),"hp":1,"atk":8,"def":0,"ac":-1,"mr":0,"drop":[],"exp":0,"gold":0,"attack_type":"melee","visual_height":64}
	if view==null:
		for visual_key: String in ["sourceId","visual","visual_height","animation_profile"]:
			if template.has(visual_key):record[visual_key]=template[visual_key]
	record["ai"]={"aggressive":role in ["Monster","MiddleBoss","Boss"]}
	monster.setup(record,world.player,world,null if view!=null else world._monster_texture(record));monster.set_meta("summoned",true)
	if view!=null:
		monster.source_m_view=view;monster.add_child(view);monster.sprite.hide()
		monster.motion.profile.death_duration=maxf(monster.motion.profile.death_duration,view.duration("death"))
		if monster.has_node("GroundShadow"):monster.get_node("GroundShadow").hide()
	var factor: int=int(state.settings.hard_multiplier) if bool(rules.stage("orim",int(state.active.stage_id)).stage.IsHard) else 1
	var definition: Dictionary=rules.orim_actor_defs.get(source_id,{})
	if not definition.is_empty():
		monster.max_hp=maxi(1,int(definition.row.HP));monster.max_mp=maxi(0,int(definition.row.MP));monster.mp=monster.max_mp
		monster.armor_class=int(definition.row.AC);monster.magic_resistance=int(definition.row.MR)
		monster.attack_power=0
		for attack: Dictionary in definition.attacks:
			if not attack.IsSpell:
				monster.attack_power=maxi(0,int(round(float(attack.DiceCount)*(float(attack.DiceSpots)+1.0)/2.0+float(attack.DiceBonus))));monster.set_meta("dungeon_play_attack",attack.duplicate(true));break
	monster.max_hp*=factor*(int(state.settings.boss_hp_multiplier) if role=="Boss" else 1);monster.hp=monster.max_hp;monster.hp_bar.max_value=monster.max_hp;monster.hp_bar.value=monster.hp
	monster.attack_power*=factor;monster.is_boss=role in ["MiddleBoss","Boss"]
	if role in ["Monster","MiddleBoss","Boss"]: monster.apply_hunt_balance()
	preload("res://scripts/maps/source_body_profile.gd").apply(monster,world.field_map is RemakePlayableField)
	monster.hp=clampi(int(saved_actor.get("hp",monster.max_hp)),1,monster.max_hp);monster.mp=clampi(int(saved_actor.get("mp",monster.max_mp)),0,monster.max_mp);monster.hp_bar.value=monster.hp
	monster.set_meta("dungeon_play_run",str(state.active.id));monster.set_meta("dungeon_play_token",token)
	state.active.issued[token]={"row":row.duplicate(true),"source_id":source_id,"hp":monster.hp,"mp":monster.mp}
	monster.set_meta("dungeon_play_role",role);monster.set_meta("declared_npc",source_id)
	monster.name_label.text=str(definition.get("name","오림"))+("" if view!=null else " · 자체 외형")
	if monster.is_boss: monster._attach_boss_overhead(source_id)
	monster.died.connect(world._on_monster_died);monster.player_hit.connect(actor_hit)
	actors[token]=monster
	return true

func actor_hit(actor: TwilightMonster, _display_damage: int, kind: String) -> void:
	if state.active.is_empty() or state.active.kind!="orim" or state.active.status!="active" or actor.get_meta("dungeon_play_run","")!=state.active.id:return
	if actor.get_meta("dungeon_play_role","") not in ["Monster","MiddleBoss","Boss"] or not actor.has_meta("dungeon_play_attack"):return
	var attack: Dictionary=actor.get_meta("dungeon_play_attack");var damage:=actor.hunt_physical_roll(roll_attack(attack,world.rng))
	if bool(rules.stage("orim",int(state.active.stage_id)).stage.IsHard):damage*=int(state.settings.hard_multiplier)
	var orim: Dictionary=orim_state()
	if not orim.is_empty():
		# The hero (OrimsTrailCharacter.Hp) takes the NpcAttack dice, not the player.
		orim.hero_hp=maxi(0,int(orim.hero_hp)-maxi(0,damage));orim_dirty=true
		if world.has_method("show_combat_number"):world.show_combat_number(world.player.global_position+Vector2(0,-70),str(maxi(0,damage)),Color(1.0,0.45,0.4))
		if int(orim.hero_hp)<=0:finish_orim(false,int(Time.get_unix_time_from_system()))
		changed.emit();return
	world._on_player_hit(actor,maxi(0,damage),kind)

static func roll_attack(attack: Dictionary, rng: RandomNumberGenerator) -> int:
	var damage:=int(attack.DiceBonus)
	for die: int in range(int(attack.DiceCount)):
		if int(attack.DiceSpots)>0:damage+=rng.randi_range(1,int(attack.DiceSpots))
	return damage

func monster_died(monster: TwilightMonster, now: int = -1) -> void:
	if now<0:now=int(Time.get_unix_time_from_system())
	var run: Dictionary=state.active
	if run.is_empty() or run.kind!="orim" or run.status!="active" or monster.get_meta("dungeon_play_run","")!=run.id:return
	if not monster.dead or monster.get_parent()!=world.monsters_root:return
	var token: String=monster.get_meta("dungeon_play_token","")
	if run.events.has(token) or not pending.is_empty():return
	actors.erase(token)
	monster.call_deferred("queue_free")
	if monster.get_meta("dungeon_play_role","")=="Boss":
		finish_orim(now<int(run.started)+int(run.duration),now,token)
		return
	var orim: Dictionary=orim_state()
	if not orim.is_empty():
		# Kill records are kept in memory and saved with the next batch.
		run.events[token]=true
		var gained:=ORIM_RUN.gain(orim_model(),orim,ORIM_RUN.npc_exp(orim_model(),int(monster.get_meta("declared_npc",0))),bool(rules.stage("orim",int(run.stage_id)).stage.IsHard))
		if int(orim.pending)>0 and (orim.offer as Array).is_empty():_orim_offer()
		if gained>0:world.hud.show_message("오림 레벨 %d · 스킬 선택" % int(orim.level))
		orim_dirty=true;changed.emit()
	else:
		var next:=state.duplicate(true);next.active.events[token]=true
		var saved:=commit(next)
		if not saved.get("ok",false):defer_candidate(next,{});return
	if now>=int(run.started)+int(run.duration):finish_orim(false,now);return
	var role: String=monster.get_meta("dungeon_play_role","")
	if role in ["HealingSphere","LastHealingSphere"] and not orim.is_empty():
		orim.hero_hp=mini(int(orim.hero_max),int(orim.hero_hp)+int(round(float(orim.hero_max)*float(state.settings.heal_percent)/100.0)))
	elif role in ["HealingSphere","LastHealingSphere"]:
		var heal: Dictionary={"hp":mini(world._effective_max_hp(),world.hp+int(round(world._effective_max_hp()*float(state.settings.heal_percent)/100.0)))}
		var healed:=commit(state.duplicate(true),heal)
		if not healed.get("ok",false):defer_candidate(state.duplicate(true),heal)
	else:
		var rng:=RandomNumberGenerator.new();rng.seed=int(run.seed)+token.hash()
		var chance:=float(state.settings.token_chance)*(1.1 if run.buffs.has("72362") else 1.0)
		if rng.randf()*100.0<chance:
			var name: String="TWILIGHT · 오림의 증표"
			world.ground_loot.spawn(name,monster.global_position,1,"",{"item_record":local_item(name,226862,1)})

func finish_orim(success: bool, now: int, event_token: String = "") -> Dictionary:
	var next:=state.duplicate(true);var run: Dictionary=next.active
	if run.is_empty() or run.kind!="orim":return {"ok":false,"reason":"오림 실행 없음"}
	if not event_token.is_empty():run.events[event_token]=true
	var stage: Dictionary=rules.stage("orim",int(run.stage_id));var left:=maxi(0,int(run.started)+int(run.duration)-now)
	var rows: Array=[]
	if success:rows=stage.normal_rewards.duplicate(true)
	var section: Dictionary={}
	# Own rule: at a shared endpoint select the interval with the higher minimum.
	for s: Dictionary in stage.sections:
		if left>=int(s.row.MinRemainTimeSecond) and left<=int(s.row.MaxRemainTimeSecond) and (section.is_empty() or int(s.row.MinRemainTimeSecond)>int(section.row.MinRemainTimeSecond)):section=s
	var rng:=RandomNumberGenerator.new();rng.seed=int(run.seed)
	if not section.is_empty():
		if state.settings.care=="always" or (not success and state.settings.care=="timeout"):rows.append_array(section.care_rewards.duplicate(true))
		if success:
			var candidates: Array=stage.lucky_rewards.duplicate(true)
			for draw: int in range(rng.randi_range(int(section.row.MinLuckyRewardCount),int(section.row.MaxLuckyRewardCount))):
				var total:=0
				for r: Dictionary in candidates:total+=int(r.link.Weight)
				if total<=0:break
				var choice:=rng.randi_range(1,total)
				for i: int in range(candidates.size()):
					choice-=int(candidates[i].link.Weight)
					if choice<=0:
						rows.append(candidates[i].duplicate(true))
						if not state.settings.replacement:candidates.remove_at(i)
						break
	run.status="cleared" if not rows.is_empty() else "failed";run.rewards=rows;run.success=success;run.completed_at=now
	var result:=commit(next)
	if result.get("ok",false):_after_orim_finish_saved()
	else:defer_candidate(next,{})
	return result

func _after_orim_finish_saved() -> void:
	cleanup()
	orim_dirty = false
	orim_last_save_ms = Time.get_ticks_msec()
	if state.active.has("home"): call_deferred("_return_finished_orim",str(state.active.id))

func _return_finished_orim(run_id: String) -> void:
	if not is_instance_valid(world) or state.active.get("id","") != run_id: return
	if state.active.get("status","") not in ["cleared","failed"]: return
	if int(world.orim_current_land().get("land_id",-1)) == int(state.active.get("land",0)): _orim_return()

func claim() -> Dictionary:
	if state.active.is_empty() or state.active.status!="cleared":return {"ok":false,"reason":"수령할 보상 없음"}
	var next:=state.duplicate(true);var run: Dictionary=next.active
	var changes:=reward_plan_original(run.rewards) if run.has("orim") else reward_plan(run.rewards)
	if not changes.get("ok",false):return changes
	changes.erase("ok")
	var granted: Array=changes.get("granted",[]);var withheld: Array=changes.get("withheld",[])
	changes.erase("granted");changes.erase("withheld")
	# Settled in the same commit that empties `active`; no receipt is kept.
	next.active={}
	_orim_return()
	var result:=commit(next,changes)
	if result.get("ok",false) and run.has("orim"):
		result.reason="획득 "+(", ".join(granted) if not granted.is_empty() else "없음")+(" · 미지급 "+", ".join(withheld) if not withheld.is_empty() else "")
		result.granted=granted;result.withheld=withheld
	elif result.get("ok",false) and not withheld.is_empty():
		result.reason="미지급 "+", ".join(withheld)
		result.withheld=withheld
	return result

## Original reward rows (Reward.RewardClassID/Amount/ItemBlessCodeID) as the
## original 523 items through the shared 523 item supplier; an item the game
## has no owner for is withheld and named, never replaced.
func reward_plan_original(rows: Array) -> Dictionary:
	var overrides: Dictionary={"inventory":world.inventory.duplicate(true),"item_instances":world.item_instances.duplicate(true),"gold":int(world.gold)}
	var granted: Array=[];var withheld: Array=[]
	for reward: Dictionary in rows:
		var row: Dictionary=reward.row;var id:=int(row.RewardClassID);var amount:=int(row.Amount);var bless:=int(row.get("ItemBlessCodeID",1))
		var name: String=str(reward.get("item",{}).get("name",str(id)))
		if str(reward.get("type",""))!="Item" or amount<1:withheld.append("%s (%s 보상)" % [name,str(reward.get("type",""))]);continue
		if RETIRED_ITEMS.item(id) or RETIRED_ITEMS.display_name(name):withheld.append("%s (%s)" % [name,RETIRED_ITEMS.REASON]);continue
		# The run's own drops of this item wait in the bag under the local name;
		# they join the original stack here, in the same save.
		var local_name: String="TWILIGHT · "+name+(" (축복)" if bless==2 else "")
		var dropped: int=int(overrides.inventory.get(local_name,0)) if not world._item_locked(local_name) else 0
		var staged:=stage_original_item(world,overrides,id,amount+dropped,bless,{"kind":"orim523_reward","reward_id":int(row.ID)})
		if staged.get("ok",false) and dropped>0:staged.overrides.inventory.erase(local_name)
		if staged.get("ok",false):overrides=staged.overrides;granted.append("%s %d" % [name,amount]);continue
		# No 523 owner for this item yet: the existing TWILIGHT dungeon item for
		# the same reward row (named "TWILIGHT · …"), never a new image/item.
		var local:=reward_plan([reward]) if reward.has("item") else {"ok":false}
		if local.get("ok",false):
			for key: String in ["inventory","item_instances"]:
				var before: Dictionary=world.get(key)
				for k: String in local[key]:
					if not before.has(k) or before[k]!=local[key][k]:
						if key=="inventory":overrides.inventory[k]=int(overrides.inventory.get(k,0))+int(local.inventory[k])-int(before.get(k,0))
						else:overrides.item_instances[k]=local.item_instances[k]
			granted.append("%s %d (523 소유자 없음 → 기존 TWILIGHT 대응 아이템)" % [name,amount])
		else:withheld.append("%s %d (%s)" % [name,amount,str(staged.get("error",""))])
	return {"ok":true,"inventory":overrides.inventory,"item_instances":overrides.item_instances,"gold":overrides.gold,"granted":granted,"withheld":withheld}

static func stage_original_item(owner: Object, overrides: Dictionary, item_class_id: int, amount: int, bless: int, origin: Dictionary) -> Dictionary:
	if RETIRED_ITEMS.item(item_class_id):return {"ok":false,"error":RETIRED_ITEMS.REASON}
	var D: Script=preload("res://scripts/loot/patch523_monster_drops.gd")
	var summary: Dictionary=D.definition_id(str(item_class_id))
	if bless==1 and not summary.is_empty():
		var wallet: String=D.currency_identity_name(summary.get("native_record",{}))
		if not wallet.is_empty() and wallet!="아데나" and wallet in preload("res://scripts/loot/currency_drops.gd").CURRENCY_NAMES:
			var next: Dictionary=overrides.duplicate(true)
			next.inventory[wallet]=int(next.inventory.get(wallet,0))+amount
			return {"ok":true,"overrides":next}
	var staged: Dictionary=preload("res://scripts/loot/patch523_stage_view.gd").stage_one(owner,overrides.inventory,overrides.item_instances,int(overrides.gold),item_class_id,amount,bless,origin)
	if not staged.get("ok",false):return {"ok":false,"error":str(staged.get("error",""))}
	return {"ok":true,"overrides":staged.overrides}

func buy_buff(buff_id: int) -> Dictionary:
	if state.active.is_empty() or state.active.kind!="orim" or state.active.status!="active":return {"ok":false,"reason":"준비 강화는 오림 던전에 들어간 뒤 구매할 수 있습니다"}
	if state.active.buffs.has(str(buff_id)):return {"ok":false,"reason":"이미 구매한 강화"}
	for buff: Dictionary in rules.data.declarations.OrimsTrailBuff:
		if int(buff.BuffClassID)!=buff_id:continue
		var cost:=payment(int(buff.CurrencyID),int(buff.CurrencyCost))
		if not cost.get("ok",false):return cost
		cost.erase("ok");cost.erase("reason")
		var next:=state.duplicate(true);next.active.buffs[str(buff_id)]=true
		return commit(next,cost)
	return {"ok":false,"reason":"준비 강화 원본 없음"}

func reroll() -> Dictionary:
	if state.active.is_empty() or state.active.kind!="orim" or state.active.status!="active":return {"ok":false,"reason":"실행 중에만 자체 능력 재선택 가능"}
	var count:=int(state.active.get("rerolls",0))+1;var amount: int=-1
	for row: Dictionary in rules.data.declarations.OrimsTrailRerollCurrencyCost:
		if int(row.RerollCount)==count:amount=int(row.Cost)
	if amount<0:return {"ok":false,"reason":"원본 재선택 횟수 상한"}
	if not orim_state().is_empty() and (orim_state().offer as Array).is_empty():return {"ok":false,"reason":"다시 고를 스킬 카드가 없습니다"}
	var cost:=payment(int(state.settings.reroll_currency),amount)
	if not cost.get("ok",false):return cost
	cost.erase("ok");cost.erase("reason")
	var next:=state.duplicate(true);var rng:=RandomNumberGenerator.new();rng.seed=int(next.active.seed)+count
	if next.active.has("orim"):
		# OrimsTrailRerollCurrencyCost: the Nth reroll of the shown skill cards.
		next.active.rerolls=count;ORIM_RUN.offer(orim_model(),next.active.orim,rng)
		return commit(next,cost)
	next.active.rerolls=count;next.active.reroll_stat=["move_speed","attack_speed","boss_damage"][rng.randi_range(0,2)]
	return commit(next,cost)

func modifier(stat: String) -> float:
	if state.active.is_empty() or state.active.kind!="orim" or state.active.status!="active":return 0.0
	var result:=0.0
	if state.active.has("orim"):
		# Original BuffClass bonuses: bought preparation buffs + owned skills.
		var own: Dictionary=ORIM_RUN.effects(orim_model(),state.active.orim)
		var bought: Dictionary=ORIM_RUN.buff_effects(orim_model(),state.active.buffs)
		return float(own.get(stat,0.0))+float(bought.get(stat,0.0))
	if stat in ["move_speed","attack_speed"]:
		for key: String in state.active.buffs:
			if key in ["71672","71682"]:result+=float(state.settings.speed_percent)
			if key=="71692":result+=float(state.settings.pearl_percent)
	if state.active.get("reroll_stat","")==stat:result+=float(state.settings.reroll_percent)
	return result

func reward_plan(rows: Array) -> Dictionary:
	var inventory: Dictionary=world.inventory.duplicate(true);var instances: Dictionary=world.item_instances.duplicate(true)
	var withheld: Array[String]=[]
	for reward: Dictionary in rows:
		var row: Dictionary=reward.row;var id:=int(row.RewardClassID);var bless:=int(row.ItemBlessCodeID)
		if reward.type!="Item" or ECONOMY.count(row.Amount)<1:return {"ok":false,"reason":"지원하지 않는 보상"}
		if RETIRED_ITEMS.previously_excluded(id):return {"ok":false,"reason":RETIRED_ITEMS.REASON}
		if RETIRED_ITEMS.DISPLAY_IDS.item(id) or RETIRED_ITEMS.display_name(str(reward.item.name)):
			withheld.append("%s (%s)" % [str(reward.item.name),RETIRED_ITEMS.REASON]);continue
		if not state.settings.preserve_items and expired(reward.item,int(Time.get_unix_time_from_system())):continue
		var name: String=ECONOMY.ITEM_NAMES[id] if id in [3631,3252,3242,246058] else "TWILIGHT · "+str(reward.item.name)+(" (축복)" if bless==2 else "")
		if ECONOMY.count(inventory.get(name,0))<0:return {"ok":false,"reason":"기존 수량 오류"}
		inventory[name]=int(inventory.get(name,0))+int(row.Amount)
		if id not in [3631,3252,3242,246058]:
			var record:=local_item(name,id,bless)
			for i: int in range(int(row.Amount)):
				if id==226862:break # stackable own token, not a physical consumable.
				var physical: String="dungeon:"+Crypto.new().generate_random_bytes(16).hex_encode()
				instances[physical]={"name":name,"level":0,"element":"","element_level":0,"record":record}
	return {"ok":true,"inventory":inventory,"item_instances":instances,"withheld":withheld}

func original_item(item_id: int) -> Dictionary:
	for stage: Dictionary in rules.data.get("orim",[]):
		for reward: Dictionary in stage.normal_rewards+stage.lucky_rewards:
			if int(reward.row.RewardClassID)==item_id:return reward.item
	return {}

static func local_item(name: String, source_id: int, bless: int) -> Dictionary:
	return {"name":name,"type":"재료","slot":"material","grade":"일반","weight":0,"stackable":true,"droppable":false,"sellable":false,"source":"twilight_dungeon_adaptation","declared_source_item":source_id,"declared_bless":bless}

func install_items() -> void:
	var seen: Dictionary={}
	for stage: Dictionary in rules.data.get("orim",[]):
		for reward: Dictionary in stage.normal_rewards+stage.lucky_rewards:
			var id:=int(reward.row.RewardClassID);var bless:=int(reward.row.ItemBlessCodeID)
			if RETIRED_ITEMS.item(id) or RETIRED_ITEMS.display_name(str(reward.item.name)):continue
			if id in [3631,3252,3242,246058]:continue
			var name: String="TWILIGHT · "+str(reward.item.name)+(" (축복)" if bless==2 else "")
			if seen.has(name):continue
			seen[name]=true
			if world._find_catalog_item_record(name).is_empty():world.item_db.append(local_item(name,id,bless))

func own_physical(name: String, declared_id: int) -> String:
	for id: String in world.item_instances:
		var physical: Dictionary=world.item_instances[id];var record: Variant=physical.get("record",{})
		if physical.get("name","")==name and record is Dictionary and record.get("source","")=="twilight_dungeon_adaptation" and int(record.get("declared_source_item",0))==declared_id and not world._item_locked(name,id):return id
	return ""

func buy_recharger(item_id: int) -> Dictionary:
	var error:=charge_refusal()
	if not error.is_empty():return {"ok":false,"reason":error}
	var charger: Dictionary=rules.recharge_by_item.get(item_id,{})
	if charger.is_empty() or charger.item.row.TestItem:return {"ok":false,"reason":"구입할 충전석 정의 없음"}
	var name: String="TWILIGHT · "+str(charger.item.name)
	if RETIRED_ITEMS.item(item_id) or RETIRED_ITEMS.display_name(str(charger.item.name)):return {"ok":false,"reason":RETIRED_ITEMS.REASON}
	if not state.settings.preserve_items and expired(charger.item,int(Time.get_unix_time_from_system())):return {"ok":false,"reason":"원본 날짜 기준 만료된 충전석 · 자체 상점 구입 거부"}
	var amount:=int(state.settings.recharger_price)
	if world.gold<amount:return {"ok":false,"reason":"자체 상점 아데나 부족"}
	var inventory: Dictionary=world.inventory.duplicate(true);var instances: Dictionary=world.item_instances.duplicate(true)
	inventory[name]=int(inventory.get(name,0))+1
	instances["dungeon:"+Crypto.new().generate_random_bytes(16).hex_encode()]={"name":name,"level":0,"element":"","element_level":0,"record":local_item(name,item_id,1)}
	if world._find_catalog_item_record(name).is_empty():world.item_db.append(local_item(name,item_id,1))
	# No receipt: nothing reads one (사용자 결정 2026-12-08 "기록 다 삭제").
	var next:=state.duplicate(true);next.next=int(next.next)+1
	return commit(next,{"inventory":inventory,"item_instances":instances,"gold":world.gold-amount})

func consume_own_recharger(item_id: int) -> Dictionary:
	var charger: Dictionary=rules.recharge_by_item.get(item_id,{})
	if charger.is_empty():return {"ok":false,"reason":"충전석 없음"}
	var name: String="TWILIGHT · "+str(charger.item.name);var id:=own_physical(name,item_id)
	if id.is_empty() or ECONOMY.count(world.inventory.get(name,0))<1:return {"ok":false,"reason":"원본 확인 충전석 또는 자체 충전석 부족"}
	var inventory: Dictionary=world.inventory.duplicate(true);var instances: Dictionary=world.item_instances.duplicate(true)
	inventory[name]=int(inventory[name])-1;instances.erase(id)
	if int(inventory[name])==0:inventory.erase(name)
	return {"ok":true,"inventory":inventory,"item_instances":instances}

func try_use_item(name: String, requested_id: String = "") -> bool:
	var physical:=own_physical(name,231162)
	if not requested_id.is_empty() and name=="TWILIGHT · "+str(original_item(231162).get("name","")):
		var chosen: Dictionary=world.item_instances.get(requested_id,{})
		var record: Dictionary=chosen.get("record",{})
		if chosen.get("name","")!=name or record.get("source","")!="twilight_dungeon_adaptation" or int(record.get("declared_source_item",0))!=231162 or world._item_locked(name,requested_id):
			world.hud.show_message("선택한 성수 개체를 다시 확인하세요.");return true
		physical=requested_id
	if physical.is_empty():return false
	if not state.settings.preserve_items and expired(original_item(231162),int(Time.get_unix_time_from_system())):world.hud.show_message("원본 날짜 기준 만료된 성수 · 아이템 보존");return true
	if rules.orim_item_effects.is_empty():world.hud.show_message("검증된 보상 효과 자료 필요");return true
	if not pending.is_empty() or save_blocked:world.hud.show_message("던전 저장을 먼저 복구하세요.");return true
	var inventory: Dictionary=world.inventory.duplicate(true);var instances: Dictionary=world.item_instances.duplicate(true)
	if ECONOMY.count(inventory.get(name,0))<1:return true
	inventory[name]=int(inventory[name])-1;instances.erase(physical)
	if int(inventory[name])==0:inventory.erase(name)
	var ain: Dictionary=world.ain_service.export_state().duplicate(true)
	# Own conversion for the source's fixed-point blessing field, clearly exposed.
	ain.blessing=mini(world.ain_service.MAX_BLESSING,int(ain.blessing)+int(state.settings.holy_ain))
	var next:=state.duplicate(true);next.holy_awarded=true;next.next=int(next.next)+1
	var experience_gain:=0
	for effect: Dictionary in rules.orim_item_effects.get(231162,[]):
		if effect.type=="Experience":experience_gain=int(effect.row.Value)
	var changes: Dictionary={"inventory":inventory,"item_instances":instances,"experience":world.experience+experience_gain,"ainhasad_state":ain}
	var result:=commit(next,changes)
	if not result.get("ok",false):defer_candidate(next,changes)
	else:world._check_level_up();world._request_deferred_save()
	world.hud.show_message("TWILIGHT 성수 사용 · EXP %d · 자체 환산 아인 %d" % [experience_gain,int(state.settings.holy_ain)] if result.get("ok",false) else str(result.reason));return true

## Dungeon-play records are kept to the minimum (사용자 결정 2026-12-08 "던전
## 기록도 필요 없으면 전부 삭제해"): the one active run, today's tries per mode,
## one flag for the holy water award (holy_awarded) and each Orim synergy's
## once-per-save grant (synergy_granted). Receipts are no longer written. This
## migrates an old save once: the flags are derived from its receipts, then
## `receipts` is emptied and older days' tries dropped. Malformed input is left
## to validation. Returns the number of rows dropped.
static func compact_history(value: Dictionary) -> int:
	var dropped: int = 0
	var receipts: Variant = value.get("receipts")
	var granted: Variant = value.get("synergy_granted",{})
	if receipts is Dictionary and not (receipts as Dictionary).is_empty() and granted is Dictionary:
		var holy: bool = value.get("holy_awarded") is bool and bool(value.holy_awarded)
		for key: Variant in receipts:
			var receipt: Variant = receipts[key]
			var kind: String = str(receipt.get("kind","")) if receipt is Dictionary else ""
			if kind == "holy": holy = true
			if kind != "orim_synergy": continue
			var id: Variant = receipt.get("combination_id")
			var text: String = str(int(id)) if (id is int or id is float) and is_finite(float(id)) else (str(key).trim_prefix("orim_synergy:") if key is String else "")
			if text.is_valid_int(): granted[str(int(text))] = true
		if holy: value["holy_awarded"] = true
		if not granted.is_empty(): value["synergy_granted"] = granted
		dropped += (receipts as Dictionary).size()
		value["receipts"] = {}
	var attempts: Variant = value.get("attempts")
	if attempts is Dictionary:
		var newest: Dictionary = {}
		for key: Variant in attempts:
			if not _day_key(key): continue
			var mode: String = str(key).substr(0,str(key).rfind(":"))
			newest[mode] = maxi(int(newest.get(mode,-1)),int(str(key).substr(str(key).rfind(":") + 1)))
		for key: Variant in (attempts as Dictionary).keys():
			if not _day_key(key): continue
			if int(str(key).substr(str(key).rfind(":") + 1)) < int(newest[str(key).substr(0,str(key).rfind(":"))]):
				attempts.erase(key); dropped += 1
	return dropped

static func _day_key(key: Variant) -> bool:
	return key is String and str(key).rfind(":") > 0 and str(key).substr(str(key).rfind(":") + 1).is_valid_int()

## Drops the other days' tries of the mode of `budget` ("<mode>:<day>").
static func _drop_other_days(attempts: Dictionary, budget: String) -> void:
	var prefix: String = budget.substr(0,budget.rfind(":") + 1)
	for key: Variant in attempts.keys():
		if key is String and key != budget and str(key).begins_with(prefix) and str(key).substr(prefix.length()).is_valid_int(): attempts.erase(key)

func has_experience_award() -> bool:
	return state.get("holy_awarded") is bool and bool(state.holy_awarded)

func try_enhancement(scroll_name: String, target_reference: String) -> bool:
	var scroll_id:=own_physical(scroll_name,232352)
	if scroll_id.is_empty():return false
	if RETIRED_ITEMS.record(world.item_instances[scroll_id].record):world.hud.show_message(RETIRED_ITEMS.REASON);return true
	if not state.settings.preserve_items and expired(original_item(232352),int(Time.get_unix_time_from_system())):world.hud.show_message("원본 날짜 기준 만료된 주문서 · 아이템 보존");return true
	if not pending.is_empty() or save_blocked:world.hud.show_message("던전 저장 재시도 필요");return true
	if world.hud.has_method("is_enhancement_presenting") and world.hud.is_enhancement_presenting():return true
	var target: Dictionary=world._parse_enhancement_target(target_reference)
	var id: String=str(target.id)
	if id.is_empty():id=world._chosen_instance(str(target.name))
	if not world.item_instances.has(id) or world._item_locked(str(target.name),id):world.hud.show_message("강화할 장신구 개체 또는 잠금을 확인하세요.");return true
	var physical: Dictionary=world.item_instances[id]
	var record: Dictionary=physical.get("record",world._find_catalog_item_record(str(target.name)))
	if record.is_empty():record=world._find_catalog_item_record(str(target.name))
	if RETIRED_ITEMS.record(record):world.hud.show_message(RETIRED_ITEMS.REASON);return true
	if world._enhancement_kind_for_record(record)!="accessory" or int(world.inventory.get(scroll_name,0))<1:return true
	var mode: String="blessed_orim" if int(world.item_instances[scroll_id].record.declared_bless)==2 else "orim"
	var level:=int(physical.level)
	if not world._enhancement_level_allowed("accessory",mode,level):world.hud.show_message("사용 가능한 장신구 강화 단계가 아닙니다.");return true
	var chance: Dictionary=world._enhancement_chance("accessory",level,mode)
	var inventory: Dictionary=world.inventory.duplicate(true);var instances: Dictionary=world.item_instances.duplicate(true)
	inventory[scroll_name]=int(inventory[scroll_name])-1;instances.erase(scroll_id)
	if int(inventory[scroll_name])==0:inventory.erase(scroll_name)
	var roll: float=world.rng.randf()*100.0;var outcome: String="maintain";var after:=level
	if roll<float(chance.success):after=mini(21,level+world._roll_enhancement_gain(mode,level));outcome="success"
	elif roll>=float(chance.success)+float(chance.no_change):after=maxi(0,level-1);outcome="decrease"
	instances[id].level=after
	# No receipt: nothing reads one (사용자 결정 2026-12-08 "기록 다 삭제").
	var next:=state.duplicate(true);next.next=int(next.next)+1
	var changes: Dictionary={"inventory":inventory,"item_instances":instances}
	var result:=commit(next,changes)
	if not result.get("ok",false):defer_candidate(next,changes);world.hud.show_message(str(result.reason))
	else:
		# 오림의 장신구 마법 주문서 is the original group 642, its blessed one 652.
		world._present_enhancement(outcome,str(target.name),level,after,0,{"group":652 if mode=="blessed_orim" else 642},
			("강화 성공! +%d %s" if outcome=="success" else "강화 실패 · +%d %s") % [after,str(target.name)])
	return true

func stop(now: int = -1, return_home: bool = true) -> Dictionary:
	return call("_stop_impl", now, return_home, false)

func stop_loading() -> Dictionary:
	var run: Dictionary = state.active
	if run.is_empty(): return {"ok": true}
	if not world.has_method("run_map_loading") or not world.has_method("orim_current_land"): return stop()
	var here: int = int(world.orim_current_land().get("land_id", -1))
	var moves := false
	if here >= 0:
		if run.kind == "special":
			moves = world.has_method("dungeon523_return_to_village_loading") and here == int(run.get("land", -1))
		else:
			var home: int = int(run.get("home", {}).get("land_id", -1))
			moves = world.has_method("orim_enter_land_loading") and home >= 0 and here != home
	if not moves: return stop()
	return await world.run_map_loading(_stop_impl.bind(-1, true, true), "던전 나가기 준비")

func _stop_impl(now: int, return_home: bool, loading: bool) -> Dictionary:
	if now<0:now=int(Time.get_unix_time_from_system())
	if state.active.is_empty():return {"ok":true}
	if state.active.kind=="special":
		var inside: bool=state.active.has("land") and world.has_method("orim_current_land") and int(world.orim_current_land().get("land_id",-1))==int(state.active.land)
		var closed:=account_special(now,true)
		if closed.get("ok",false) and return_home and inside:
			var message := "던전에서 나와 마을로 귀환합니다."
			if loading:
				var moved := await _special_return_impl(message, true)
				if not moved.get("ok", false):
					return {"ok": false, "closed": true, "reason": "던전 이용 종료 · 마을 귀환 실패: " + str(moved.get("reason", ""))}
			else: _special_return(message)
		return closed
	if return_home:
		if loading: await _orim_return_impl(true)
		else: _orim_return()
	var next:=state.duplicate(true);next.active={}
	var result:=commit(next)
	if result.get("ok",false):cleanup()
	return result

## TWILIGHT 근사 (오림 영웅 외형, docs/orim523_missing_rules.md): during an active Orim
## run the chosen hero's original sprite (OrimsTrailCharacter.SpriteID) is drawn over
## the player with the Orim NPC core actions; the player's own sprites are hidden.
## Ends (player look restored) when the run is not active. Switch: ORIM_HERO_VISUAL.
const ORIM_HERO_VISUAL := true
var orim_hero_view: Node = null
var orim_hero_character := 0
var orim_hero_status: Dictionary = {}
func _orim_hero_visual(delta: float) -> void:
	var orim: Dictionary = orim_state()
	var wanted: int = int(orim.get("character",0)) if ORIM_HERO_VISUAL and not orim.is_empty() and str(state.active.get("status",""))=="active" else 0
	var player: Node = world.player if world != null else null
	if wanted != orim_hero_character:
		if is_instance_valid(orim_hero_view): orim_hero_view.queue_free()
		orim_hero_view = null
		orim_hero_character = wanted
		orim_hero_status = {}
		if wanted > 0 and is_instance_valid(player):
			var hero: Dictionary = ORIM_RUN.character(orim_model(),wanted)
			var view: Node = ORIM_VIEW.new()
			if view.configure_hero(wanted,int(hero.get("sprite",0))):
				view.name = "OrimHeroVisual"
				player.add_child(view)
				orim_hero_view = view
				orim_hero_status = {"ok":true,"character":wanted,"sprite":int(hero.get("sprite",0))}
			else:
				orim_hero_status = {"ok":false,"character":wanted,"sprite":int(hero.get("sprite",0)),"reason":str(view.selection_status.get("reason",""))}
				view.free()
	if is_instance_valid(player): player.appearance_override_active = is_instance_valid(orim_hero_view)
	if is_instance_valid(orim_hero_view) and is_instance_valid(player):
		var motion: Variant = player.get("motion")
		if motion != null: orim_hero_view.advance(delta, str(motion.state), int(motion.facing8), int(motion.sequence), bool(motion.active), int(world.hp) <= 0)

func cleanup() -> void:
	for actor: Variant in actors.values():
		if is_instance_valid(actor):actor.queue_free()
	actors.clear();template.clear()

func status_text(now: int = -1) -> String:
	if now<0:now=int(Time.get_unix_time_from_system())
	if state.active.is_empty():return "실행 없음"
	var run: Dictionary=state.active
	if run.kind=="orim" and run.has("orim"):
		var o: Dictionary=orim_status()
		var at2: int=int(run.get("completed_at",now)) if run.status!="active" else now
		return "오림의 흔적 · %s · %s HP %d/%d · 오림 Lv %d (%d/%d) · 스킬 %d · 남은 %d초 · 웨이브 %d · %s" % [str(run.status),str(o.hero),int(o.hp),int(o.max),int(o.level),int(o.exp),int(o.next),(o.skills as Array).size(),maxi(0,int(run.started)+int(run.duration)-at2),int(run.cursor),str(o.land) if not str(o.land).is_empty() else "현재 지역"]
	if run.kind=="orim":
		var at: int=int(run.get("completed_at",now)) if run.status!="active" else now
		var ability: String={"move_speed":"이동속도","attack_speed":"공격속도","boss_damage":"기본공격 보스피해"}.get(str(run.get("reroll_stat","")),"없음")
		return "오림 자체 실행 · %s · 남은 %d초 · 웨이브 %d · 외형 대체 %d · 이동+%d%% 공격+%d%% · 능력 %s%s%s" % [str(run.status),maxi(0,int(run.started)+int(run.duration)-at),int(run.cursor),actors.size(),int(modifier("move_speed")),int(modifier("attack_speed")),ability," · 배치 공간 대기" if placement_blocked else "","" if ability=="없음" else " +%d%%" % int(state.settings.reroll_percent)]
	return "특수 던전 · 남은 시간 %d초" % special_left(now)

# --- 오림의 흔적: hero, skill cards, auto-cast -------------------------------

func _orim_offer() -> void:
	var orim: Dictionary=orim_state()
	if orim.is_empty():return
	var rng:=RandomNumberGenerator.new();rng.seed=int(state.active.seed)+int(orim.level)*7919+int(state.active.get("rerolls",0))
	ORIM_RUN.offer(orim_model(),orim,rng)
	if (orim.offer as Array).is_empty():orim.pending=0

func choose_skill(group_id: int) -> Dictionary:
	var orim: Dictionary=orim_state()
	if orim.is_empty() or state.active.status!="active":return {"ok":false,"reason":"오림 도전 중이 아닙니다"}
	var was_owned: bool=orim.spells.has(str(group_id))
	var result:=ORIM_RUN.choose(orim_model(),orim,group_id)
	if not result.get("ok",false):return result
	if int(orim.pending)>0:_orim_offer()
	orim_casters_key=""
	var synergy: Dictionary=ORIM_RUN.synergy_for(orim_model(),group_id) if not was_owned else {}
	var saved: Dictionary
	if not synergy.is_empty():
		saved=_grant_synergy(synergy)
		result.merge({"synergy":int(synergy.id),"synergy_reward":saved.get("reward",{})},true)
	else:saved=_orim_flush()
	changed.emit()
	if saved.get("ok",false):world._update_hud()
	return result

func _orim_flush() -> Dictionary:
	orim_last_save_ms=Time.get_ticks_msec()
	var next:=state.duplicate(true)
	var result:=commit(next)
	if result.get("ok",false):orim_dirty=false
	else:defer_candidate(next,{})
	return result

func cell_px() -> float:
	var field: Variant=world.field_map
	var coords: Variant=field.get("coordinates") if field!=null else null
	if coords!=null and coords.has_method("to_world"):
		var d: float=(coords.to_world(Vector2(1,0)) as Vector2).distance_to(coords.to_world(Vector2.ZERO))
		if d>1.0 and is_finite(d):return d
	return 32.0

## Each owned skill entry casts on its own CastDelay (minus the owned
## OrimsTrailSpellCastDelayDecreasePercent): SpellDamageBase to the actors in
## TargetAreaRadius around the nearest actor inside CastRange (around the
## hero for Self spells), plus ChainReactionCount more nearest actors.
func _orim_cast(delta: float) -> void:
	var orim: Dictionary=orim_state()
	var key:=JSON.stringify(orim.spells)
	if key!=orim_casters_key:orim_casters=ORIM_RUN.casters(orim_model(),orim);orim_casters_key=key
	orim_clock_ms+=delta*1000.0
	if orim_casters.is_empty() or actors.is_empty():return
	var cell:=cell_px();var origin: Vector2=world.player.global_position
	var boss_bonus: float=float(ORIM_RUN.effects(orim_model(),orim).boss_damage)
	for caster: Dictionary in orim_casters:
		if orim_clock_ms<float(orim_ready.get(caster.key,0.0)):continue
		var spell: Dictionary=caster.spell
		var reach: float=maxf(1.0,float(spell.range))*cell
		var area: float=float(spell.radius)*cell
		var targets: Array=[]
		for actor: Variant in actors.values():
			if is_instance_valid(actor) and not actor.dead and actor.get_meta("dungeon_play_role","") not in ["HealingSphere","LastHealingSphere"]:targets.append(actor)
		if targets.is_empty():return
		targets.sort_custom(func(a: Node2D,b: Node2D)->bool:return a.global_position.distance_squared_to(origin)<b.global_position.distance_squared_to(origin))
		var hit: Array=[]
		if str(spell.targeting)=="Self":
			for actor: Node2D in targets:
				if actor.global_position.distance_to(origin)<=maxf(area,reach):hit.append(actor)
		elif targets[0].global_position.distance_to(origin)<=reach:
			var center: Vector2=targets[0].global_position
			for actor: Node2D in targets:
				if actor==targets[0] or (area>0.0 and actor.global_position.distance_to(center)<=area):hit.append(actor)
			var chain: int=int(spell.effects.get("chain",0))
			for actor: Node2D in targets:
				if chain<=0:break
				if not actor in hit and actor.global_position.distance_to(origin)<=reach:hit.append(actor);chain-=1
		if hit.is_empty():continue
		orim_ready[caster.key]=orim_clock_ms+float(maxi(100,int(caster.cooldown_ms)))
		for actor: Variant in hit:
			if not is_instance_valid(actor) or actor.dead:continue
			var amount: float=float(spell.effects.damage)
			if actor.get_meta("dungeon_play_role","") in ["Boss","MiddleBoss"]:amount*=1.0+boss_bonus/100.0
			actor.take_damage(maxi(1,int(round(amount))),false,"magic")

func orim_status() -> Dictionary:
	var orim: Dictionary=orim_state()
	if orim.is_empty():return {}
	var model:=orim_model();var hero:=ORIM_RUN.character(model,int(orim.character))
	var owned: Array=[]
	for key: Variant in orim.spells:
		var group: Dictionary=model.groups.get(int(str(key)),{})
		owned.append({"group":int(str(key)),"level":int(orim.spells[key]),"name":str(group.get("name","")),"type":str(group.get("type",""))})
	var cards: Array=[]
	for gid: Variant in orim.offer:
		var group: Dictionary=model.groups.get(int(gid),{})
		var next_level: int=int(orim.spells[str(int(gid))])+1 if orim.spells.has(str(int(gid))) else 0
		cards.append({"group":int(gid),"name":str(group.get("levels",{}).get(next_level,{}).get("name",group.get("name",""))),"type":str(group.get("type","")),"desc":str(group.get("desc",""))})
	var curve:=ORIM_RUN.curve(model,bool(model.stages.get(int(state.active.stage_id),{}).get("hard",false)))
	var need: int=int(curve[mini(int(orim.level),curve.size()-1)]) if not curve.is_empty() else 0
	return {"hero":str(hero.get("name","")),"hp":int(orim.hero_hp),"max":int(orim.hero_max),"level":int(orim.level),"exp":int(orim.exp),"next":need,"skills":owned,"cards":cards,"pending":int(orim.pending),"rerolls":int(state.active.get("rerolls",0)),"reroll_cost":ORIM_RUN.reroll_cost(model,int(state.active.get("rerolls",0))+1),"land":orim_travel_note}

## User decision 2026-11-13: a synergy's OrimsTrailSynergySpellCombinationReward
## rows are granted the first time that synergy skill is learned, once per
## save (synergy_granted[<CombinationID>]); never again on a later run.
## The box is the original Reward row's item through the 523 item supplier.
func _grant_synergy(synergy: Dictionary) -> Dictionary:
	var key: String=ORIM_RUN.synergy_grant_key(synergy)
	if state.get("synergy_granted",{}).has(key):
		var kept:=_orim_flush();kept["reward"]={"granted":[],"already":true};return kept
	var overrides: Dictionary={"inventory":world.inventory.duplicate(true),"item_instances":world.item_instances.duplicate(true),"gold":int(world.gold)}
	var granted: Array=[];var withheld: Array=[];var rows: Array=[]
	for reward: Dictionary in synergy.get("reward_rows",[]):
		var row: Dictionary=reward.row
		var label: String="%s %d" % [str(reward.name),int(row.Amount)]
		var staged:=stage_original_item(world,overrides,int(row.RewardClassID),int(row.Amount),int(row.get("ItemBlessCodeID",1)),{"kind":"orim523_synergy_reward","reward_id":int(row.ID),"combination_id":int(synergy.id)})
		if staged.get("ok",false):overrides=staged.overrides;granted.append(label);rows.append(row.duplicate(true))
		else:withheld.append(label+" ("+str(staged.get("error",""))+")")
	if rows.is_empty():
		# Nothing could be issued: no receipt, so a later supplier can still grant it.
		var flushed:=_orim_flush();flushed["reward"]={"granted":[],"withheld":withheld};return flushed
	var next:=state.duplicate(true)
	if not next.get("synergy_granted") is Dictionary:next.synergy_granted={}
	next.synergy_granted[key]=true
	orim_last_save_ms=Time.get_ticks_msec()
	var result:=commit(next,{"inventory":overrides.inventory,"item_instances":overrides.item_instances,"gold":overrides.gold})
	if result.get("ok",false):
		orim_dirty=false
		world.hud.show_message("시너지 보상: "+", ".join(granted))
	else:defer_candidate(next,{"inventory":overrides.inventory,"item_instances":overrides.item_instances,"gold":overrides.gold})
	result["reward"]={"granted":granted,"withheld":withheld}
	return result

## 던전 창 세부 데이터 API (UI 요청 2026-11-16) — scripts/dungeons/dungeon_extras523.gd에 위임.
func _extras() -> Variant:
	return world.get("dungeon_extras523") if world != null else null
func tower_buff_offers(floor_index: int = 0) -> Array:
	return _extras().tower_buff_offers(floor_index) if _extras() != null else []
func tower_buy_buff(buff_id: int) -> Dictionary:
	return _extras().tower_buy_buff(buff_id) if _extras() != null else {"ok":false,"reason":"던전 데이터 소유자 없음","message":""}
func tower_speed_mode() -> Dictionary:
	return _extras().tower_speed_mode() if _extras() != null else {"available":false,"on":false,"multiplier":1.0,"cost":{},"reason":"던전 데이터 소유자 없음"}
func tower_set_speed_mode(on: bool) -> Dictionary:
	return _extras().tower_set_speed_mode(on) if _extras() != null else {"ok":false,"reason":"던전 데이터 소유자 없음"}
func tower_ranking(floor_index: int, hard: bool = false) -> Dictionary:
	return _extras().tower_ranking(floor_index, hard) if _extras() != null else {"rows":[],"mine":{}}
func dungeon_shop(kind: String) -> Dictionary:
	return _extras().dungeon_shop(kind) if _extras() != null else {}
func orim_achievements(chapter: int) -> Array:
	return _extras().orim_achievements(chapter) if _extras() != null else []
func orim_claim_achievement(id: String) -> Dictionary:
	return _extras().orim_claim_achievement(id) if _extras() != null else {"ok":false,"reason":"던전 데이터 소유자 없음","message":""}
func orim_chapter_story(chapter: int) -> Dictionary:
	return _extras().orim_chapter_story(chapter) if _extras() != null else {}

