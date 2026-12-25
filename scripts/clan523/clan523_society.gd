extends RefCounted
## 혈맹원 · 가입 신청 · 직위 · 적대 · 동맹 (user request 2026-12-08 "혈맹 시스템도
## 원본처럼 제작해", chosen scope: 가입·혈맹원·직위, 적대·동맹, 혈맹 레이드).
## The other members of the player's clan are TWILIGHT AI users
## (scripts/ai_users); every limit comes from the original 523 tables:
##  - ClanPolicies JoinLevelCondition (30), MaxMemberCount (50, the 군주
##    included), MaxEnterMemberCount (50 pending requests), MaxTodayJoinMemberCount
##    (50 joins per game day), RejoinDuration (1440), MaxEnemyClanCount (120),
##    MaxAllyClanCount (30), EnemyDiplomacyDeleteTimeLimit (86400).
##  - ClanMemberRank + ClanMemberRankType: the ranks with Priority > 0 are
##    군주 (Owner, 1명), 수호 (Sergeant, 5명), 일반 (PrivateFirstClass, MemberCount
##    0 = no limit). A new member gets the last of them (일반).
## TWILIGHT interpretations (docs/clan523_missing_rules.md 6장):
##  - RejoinDuration / EnemyDiplomacyDeleteTimeLimit have no unit (UnitId 0):
##    1440 = minutes of a day, 86400 = seconds of a day (both one day).
##  - EnemyDiplomacyDeleteTimeLimit = a declared enemy can be withdrawn one day
##    after the declaration.
##  - Who applies and which AI clan accepts an alliance are AI behaviour,
##    not table rules: data/ai_users/ai_user_rules.json "clan_society".
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const Clan = preload("res://scripts/clan523/clan523.gd")
const STATE = preload("res://scripts/ai_users/ai_user_state.gd")
const POLICY_NAMES: Array[String] = ["JoinLevelCondition","MaxMemberCount","MaxEnterMemberCount","MaxTodayJoinMemberCount",
	"RejoinDuration","MaxEnemyClanCount","MaxAllyClanCount","EnemyDiplomacyDeleteTimeLimit"]
const RETRY_MSEC := 30000
static var _rules: Dictionary = {}
static var _attempted_at: int = -RETRY_MSEC

static func reset_cache() -> void:
	_rules = {}; _attempted_at = -RETRY_MSEC

static func use_rules(value: Dictionary) -> void:
	_rules = value.duplicate(true); _attempted_at = Time.get_ticks_msec()

static func rules() -> Dictionary:
	if _rules.get("ok", false): return _rules
	var now_msec: int = Time.get_ticks_msec()
	if not _rules.is_empty() and now_msec - _attempted_at < RETRY_MSEC: return _rules
	_attempted_at = now_msec
	_rules = {"ok":false,"problem":"원본523 정의 ZIP 미설치: " + SOURCE.problem()} if SOURCE.identity().is_empty() else build(SOURCE)
	return _rules

static func build(src: Variant) -> Dictionary:
	var policies: Dictionary = {}
	for row: Dictionary in src.rows("ClanPolicies"):
		var name: String = str(row.get("Name",""))
		if name in POLICY_NAMES and Clan._integer(row.get("Value")): policies[name] = int(row.Value)
	for name: String in POLICY_NAMES:
		if not policies.has(name): return {"ok":false,"problem":"ClanPolicies %s 없음" % name}
	var types: Dictionary = {}
	for row: Dictionary in src.rows("ClanMemberRankType"):
		if Clan._integer(row.get("ID")): types[int(row.ID)] = {"key":str(row.get("Name","")),"name":Clan._text(src, int(row.get("DescID",0)))}
	var ranks: Array = []
	for row: Dictionary in src.rows("ClanMemberRank"):
		if not Clan._integer(row.get("Priority")) or int(row.Priority) <= 0: continue
		var type_id: int = int(row.get("ClanMemberRankTypeID",0))
		var type: Dictionary = types.get(type_id, {})
		if type.is_empty() or str(type.name).is_empty(): return {"ok":false,"problem":"ClanMemberRank #%d 직위 이름 없음" % int(row.get("ID",0))}
		ranks.append({"id":type_id,"key":str(type.key),"name":str(type.name),"limit":int(row.get("MemberCount",0)),"priority":int(row.Priority)})
	ranks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.priority) < int(b.priority))
	if ranks.size() < 2 or str(ranks[0].key) != "Owner": return {"ok":false,"problem":"ClanMemberRank 군주·혈맹원 직위 확인 실패"}
	return {"ok":true,"policies":policies,"ranks":ranks,"owner_rank":int(ranks[0].id),"join_rank":int(ranks[-1].id)}

static func rank_record(rank_id: int) -> Dictionary:
	for rank: Dictionary in rules().get("ranks", []):
		if int(rank.id) == rank_id: return rank
	return {}

static func society_rule(key: String, fallback: Variant) -> Variant:
	return STATE.rule("clan_society", key, fallback)

# ------------------------------------------------------------------ queries

## clan523 instance + ai_user_state instance.
var clan: Object
var ai: Object

func _init(clan_value: Object = null, ai_value: Object = null) -> void:
	clan = clan_value
	ai = ai_value

func now() -> int:
	return ai.now()

func has_clan() -> bool:
	return clan != null and clan.has_clan()

func _ready() -> String:
	var data: Dictionary = rules()
	if not data.get("ok", false): return str(data.get("problem",""))
	if not has_clan(): return "혈맹이 없습니다"
	return ""

func members() -> Array[String]:
	return ai.clan_members()

## Members + the 군주 (the player).
func member_count() -> int:
	return members().size() + 1

## AI members that attended on game day `day`: all that had joined by then.
func attending(day: int) -> int:
	var count: int = 0
	for id: String in members():
		if Clan.day_key(int(ai.member(id).get("joined_at",0))) <= day: count += 1
	return count

func rank_count(rank_id: int) -> int:
	var count: int = 0
	for id: String in members():
		if int(ai.member(id).get("rank",0)) == rank_id: count += 1
	return count

func requests() -> Array[String]:
	var ids: Array[String] = []
	for id: String in ai.state.requests: ids.append(str(id))
	ids.sort_custom(func(a: String, b: String) -> bool: return int(ai.state.requests[a]) < int(ai.state.requests[b]))
	return ids

func _today_joins() -> int:
	var joins: Dictionary = ai.state.joins
	return int(joins.get("count",0)) if int(joins.get("day",-1)) == Clan.day_key(now()) else 0

func rejoin_wait(id: String) -> int:
	return maxi(0, int(ai.state.left.get(id, 0)) - now())

## Why `id` can not join now ("" when it can).
func join_problem(id: String) -> String:
	var problem: String = _ready()
	if not problem.is_empty(): return problem
	var policies: Dictionary = rules().policies
	var entry: Dictionary = ai.member(id)
	if entry.is_empty(): return "신청자 없음"
	if str(entry.get("clan","")) == STATE.PLAYER_CLAN: return "이미 혈맹원입니다"
	if not str(entry.get("clan","")).is_empty(): return "다른 혈맹 소속"
	if int(entry.get("level",1)) < int(policies.JoinLevelCondition): return "가입은 %d레벨 이상" % int(policies.JoinLevelCondition)
	if rejoin_wait(id) > 0: return "재가입 대기 %s" % duration_text(rejoin_wait(id))
	if member_count() >= int(policies.MaxMemberCount): return "혈맹원 %d/%d명 가득" % [member_count(), int(policies.MaxMemberCount)]
	if _today_joins() >= int(policies.MaxTodayJoinMemberCount): return "오늘 가입 %d명 한도" % int(policies.MaxTodayJoinMemberCount)
	return ""

static func duration_text(seconds: int) -> String:
	if seconds >= 3600: return "%d시간 %d분" % [seconds / 3600, (seconds % 3600) / 60]
	if seconds >= 60: return "%d분" % (seconds / 60)
	return "%d초" % seconds

# ------------------------------------------------------------------ join requests

## Pending requests are capped by MaxEnterMemberCount.
func can_receive_request() -> bool:
	return _ready().is_empty() and ai.state.requests.size() < int(rules().policies.MaxEnterMemberCount)

## An AI user asks to join (applicant chosen by the service). Returns true
## when the request was recorded.
func add_request(id: String) -> bool:
	if not can_receive_request() or ai.state.requests.has(id): return false
	if not join_problem(id).is_empty(): return false
	ai.state.requests[id] = now()
	return true

func accept(id: String) -> Dictionary:
	if not ai.state.requests.has(id): return {"ok":false,"reason":"가입 신청 없음"}
	var problem: String = join_problem(id)
	if not problem.is_empty(): return {"ok":false,"reason":problem}
	var entry: Dictionary = ai.state.roster[id]
	entry.clan = STATE.PLAYER_CLAN
	entry.rank = int(rules().join_rank)
	entry.joined_at = now()
	ai.state.requests.erase(id)
	var day: int = Clan.day_key(now())
	ai.state.joins = {"day":day,"count":_today_joins() + 1}
	return {"ok":true,"reason":"%s 님이 혈맹에 가입했습니다 (%s)" % [str(entry.name), str(rank_record(int(entry.rank)).get("name",""))]}

func reject(id: String) -> Dictionary:
	if not ai.state.requests.has(id): return {"ok":false,"reason":"가입 신청 없음"}
	ai.state.requests.erase(id)
	return {"ok":true,"reason":"%s 님의 가입 신청을 거절했습니다" % str(ai.member(id).get("name",id))}

## 추방: the member leaves; RejoinDuration (minutes) blocks a new join.
func expel(id: String) -> Dictionary:
	var entry: Dictionary = ai.member(id)
	if str(entry.get("clan","")) != STATE.PLAYER_CLAN: return {"ok":false,"reason":"혈맹원이 아닙니다"}
	if not rules().get("ok", false): return {"ok":false,"reason":str(rules().get("problem",""))}
	entry.clan = ""
	entry.erase("rank"); entry.erase("joined_at")
	ai.state.left[id] = now() + int(rules().policies.RejoinDuration) * 60
	return {"ok":true,"reason":"%s 님을 혈맹에서 추방했습니다" % str(entry.name)}

func set_rank(id: String, rank_id: int) -> Dictionary:
	var problem: String = _ready()
	if not problem.is_empty(): return {"ok":false,"reason":problem}
	var entry: Dictionary = ai.member(id)
	if str(entry.get("clan","")) != STATE.PLAYER_CLAN: return {"ok":false,"reason":"혈맹원이 아닙니다"}
	var rank: Dictionary = rank_record(rank_id)
	if rank.is_empty() or rank_id == int(rules().owner_rank): return {"ok":false,"reason":"지정할 수 없는 직위"}
	if int(entry.get("rank",0)) == rank_id: return {"ok":false,"reason":"이미 %s입니다" % str(rank.name)}
	if int(rank.limit) > 0 and rank_count(rank_id) >= int(rank.limit): return {"ok":false,"reason":"%s 직위는 %d명까지" % [str(rank.name), int(rank.limit)]}
	entry.rank = rank_id
	return {"ok":true,"reason":"%s 님의 직위: %s" % [str(entry.name), str(rank.name)]}

## Without a clan (an old save, a failed save) no AI user stays a member.
func reconcile() -> void:
	if has_clan(): return
	for id: String in members():
		var entry: Dictionary = ai.state.roster[id]
		entry.clan = ""
		entry.erase("rank"); entry.erase("joined_at")
	ai.state.requests.clear()

# ------------------------------------------------------------------ 적대 · 동맹

func enemies() -> Array[String]:
	var ids: Array[String] = []
	for key: String in ai.state.declared: ids.append(key)
	return ids

## Seconds until a declared enemy may be withdrawn (0 = now).
func withdraw_wait(clan_id: String) -> int:
	if not has_clan() or not rules().get("ok", false): return 0
	return maxi(0, int(ai.state.declared.get(clan_id, 0)) + int(rules().policies.EnemyDiplomacyDeleteTimeLimit) - now())

func declare_enemy(clan_id: String) -> Dictionary:
	if STATE.clan_record(clan_id).is_empty(): return {"ok":false,"reason":"혈맹 없음"}
	if ai.declared(clan_id): return {"ok":false,"reason":"이미 적대 혈맹입니다"}
	if ai.allied(clan_id): return {"ok":false,"reason":"동맹 혈맹에는 적대를 선포할 수 없습니다 (동맹 해제 먼저)"}
	if has_clan() and rules().get("ok", false) and enemies().size() >= int(rules().policies.MaxEnemyClanCount):
		return {"ok":false,"reason":"적대 혈맹은 %d개까지" % int(rules().policies.MaxEnemyClanCount)}
	ai.declare_war(clan_id, true)
	return {"ok":true,"reason":"%s 혈맹에 적대 선포" % str(STATE.clan_record(clan_id).get("name",clan_id))}

func withdraw_enemy(clan_id: String) -> Dictionary:
	if not ai.declared(clan_id): return {"ok":false,"reason":"적대 혈맹이 아닙니다"}
	var wait: int = withdraw_wait(clan_id)
	if wait > 0: return {"ok":false,"reason":"적대 해제는 선포 1일 후 가능 · %s 남음" % duration_text(wait)}
	ai.declare_war(clan_id, false)
	return {"ok":true,"reason":"%s 혈맹 적대 해제" % str(STATE.clan_record(clan_id).get("name",clan_id))}

## Would this AI clan accept an alliance now? "" = yes.
func ally_refusal(clan_id: String) -> String:
	var problem: String = _ready()
	if not problem.is_empty(): return problem
	var record: Dictionary = STATE.clan_record(clan_id)
	if record.is_empty(): return "혈맹 없음"
	if ai.allied(clan_id): return "이미 동맹입니다"
	if ai.declared(clan_id): return "적대 혈맹입니다 (적대 해제 먼저)"
	if ai.state.allies.size() >= int(rules().policies.MaxAllyClanCount): return "동맹은 %d개까지" % int(rules().policies.MaxAllyClanCount)
	if int(ai.state.clan_grudges.get(clan_id, 0)) > now(): return "%s 혈맹이 보복 중이라 거절했습니다" % str(record.get("name",""))
	var refusing: Array = society_rule("ally_refusing_dispositions", ["hostile_to_player","pker"])
	if str(record.get("disposition","")) in refusing: return "%s 혈맹이 동맹을 거절했습니다" % str(record.get("name",""))
	return ""

func propose_ally(clan_id: String) -> Dictionary:
	var refusal: String = ally_refusal(clan_id)
	if not refusal.is_empty(): return {"ok":false,"reason":refusal}
	ai.state.allies[clan_id] = now()
	return {"ok":true,"reason":"%s 혈맹과 동맹을 맺었습니다" % str(STATE.clan_record(clan_id).get("name",clan_id))}

func break_ally(clan_id: String) -> Dictionary:
	if not ai.allied(clan_id): return {"ok":false,"reason":"동맹이 아닙니다"}
	ai.state.allies.erase(clan_id)
	return {"ok":true,"reason":"%s 혈맹과 동맹 해제" % str(STATE.clan_record(clan_id).get("name",clan_id))}

# ------------------------------------------------------------------ AI applicants

## Picks (or creates) one AI user who asks to join. Returns its id or "".
func generate_applicant(player_level: int, rng: RandomNumberGenerator) -> String:
	if not can_receive_request(): return ""
	var policies: Dictionary = rules().policies
	var candidates: Array[String] = []
	for id: String in ai.state.roster:
		var entry: Dictionary = ai.state.roster[id]
		if not str(entry.get("clan","")).is_empty() or ai.state.requests.has(id) or ai.is_chaotic(id): continue
		if str(entry.get("personality","")) == "pker" or not join_problem(id).is_empty(): continue
		candidates.append(id)
	if candidates.is_empty():
		var roster_cap: int = int(STATE.rule("population","roster_size",24)) + int(policies.MaxMemberCount) + int(policies.MaxEnterMemberCount)
		if ai.state.roster.size() >= roster_cap: return ""
		var created: Dictionary = ai.create_member(player_level, rng)
		var id: String = str(created.get("id",""))
		if id.is_empty(): return ""
		var entry: Dictionary = ai.state.roster[id]
		entry.clan = ""
		entry.personality = "defender" if rng.randf() < 0.5 else "peaceful"
		entry.alignment = absi(int(entry.alignment))
		entry.level = maxi(int(entry.level), int(policies.JoinLevelCondition))
		candidates.append(id)
	var chosen: String = candidates[rng.randi_range(0, candidates.size() - 1)]
	return chosen if add_request(chosen) else ""

## Rows for the clan management panel.
func snapshot() -> Dictionary:
	var data: Dictionary = rules()
	var rows: Array = []
	for id: String in members():
		var entry: Dictionary = ai.member(id)
		rows.append({"id":id,"name":str(entry.name),"level":int(entry.level),"class":str(STATE.class_record(str(entry.class_id)).get("name","")),
			"rank":int(entry.get("rank",0)),"rank_name":str(rank_record(int(entry.get("rank",0))).get("name","")),"joined_at":int(entry.get("joined_at",0))})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: int = int(rank_record(int(a.rank)).get("priority",99)); var pb: int = int(rank_record(int(b.rank)).get("priority",99))
		return pa < pb or (pa == pb and int(a.level) > int(b.level)))
	var pending: Array = []
	for id: String in requests():
		var entry: Dictionary = ai.member(id)
		pending.append({"id":id,"name":str(entry.get("name","")),"level":int(entry.get("level",1)),"class":str(STATE.class_record(str(entry.get("class_id",""))).get("name","")),
			"at":int(ai.state.requests[id]),"problem":join_problem(id)})
	return {"ok":data.get("ok",false),"problem":str(data.get("problem","")),"has_clan":has_clan(),"members":rows,"requests":pending,
		"member_count":member_count(),"ranks":data.get("ranks",[]),"policies":data.get("policies",{}),"today_joins":_today_joins()}
