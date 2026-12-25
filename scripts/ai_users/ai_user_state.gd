extends RefCounted
## TWILIGHT AI 유저: 명단, 성향(선악), 보라색 이름, PK, 원한, 혈맹 적대 관계.
##
## 사용자 결정 2026-12-07: "AI 유저 1~5단계 순차 진행 · 원본처럼 PvP ·
## 경험치만 떨굼 · 적대 구현". 원본 리니지 PvP 규칙을 로컬 수치로 근사합니다
## (data/ai_users/ai_user_rules.json, docs/ai_users.md):
##  - 성향 -32768~32767. 500 이상 선(파란 이름), -500 이하 악(붉은 이름).
##  - 무고한 대상(악·보라가 아니고 전쟁 상대도 아님)을 먼저 공격하면 보라색 이름.
##  - 무고한 대상을 죽이면 성향이 떨어져 붉은 이름, PK 횟수 증가.
##  - 공격당하거나 죽은 쪽은 상대에게 원한을 가집니다(보복 대상).
##  - 플레이어가 혈맹원을 죽이면 그 혈맹 전체가 일정 시간 플레이어에게 적대.
##  - 플레이어는 AI 혈맹에 적대를 선포·해제할 수 있습니다(혈맹 전쟁).
## 상태는 순수 데이터이며 저장 키 SAVE_KEY 로 보존합니다. 보라색 시간은
## 런타임 전용입니다(저장하지 않음).
const SAVE_KEY := "ai_users"
const SCHEMA := 1
const RULES_PATH := "res://data/ai_users/ai_user_rules.json"
const PLAYER := "player"
## Roster clan of AI users who joined the player's own clan (clan523).
const PLAYER_CLAN := "player_clan"
const RANKING := preload("res://scripts/ai_users/pvp_ranking.gd")
const RANKING_KEY := "pvp_rank"
const EXP_RANKING := preload("res://scripts/ai_users/exp_ranking.gd")
const EXP_RANKING_KEY := "exp_rank"
const RANK_USERS := preload("res://scripts/ai_users/rank_users.gd")
const RANK_USERS_KEY := "rank_users"
const MESSAGES := preload("res://scripts/ai_users/pvp_message_settings.gd")

static var _rules: Dictionary = {}

var state: Dictionary = {}
## Runtime only: actor id -> remaining purple seconds.
var purple: Dictionary = {}
## Runtime only: "attacker>victim" -> unix time of the last attack.
var fights: Dictionary = {}
## When the player last attacked an AI user or was attacked by one.
var player_fight_at: int = 0
## Runtime only: victim -> {attacker: [damage, unix time of the last hit]}.
var damage: Dictionary = {}
var ranking := RANKING.new()
## The 랭킹 window: experience, once a day.
var exp_ranking := EXP_RANKING.new()
## Set when the daily refresh is due (ai_user_service takes it).
var exp_ranking_due: bool = false
## The last refresh changed the player's own bonuses.
var exp_ranking_changed: bool = false
## AI users who exist only in the PVP 랭킹 (never in state.roster).
var rank_users := RANK_USERS.new()
## Set by ai_user_service: the player's level for the start score.
var player_level: int = 1
var _ranking_clock: float = 0.0
## Set when the weekly boundary changed the held ranks (ai_user_service reads it).
var ranking_changed: bool = false
## Tests may pin the wall clock (unix seconds).
var now_override: int = -1

static func rules() -> Dictionary:
	if _rules.is_empty():
		var text: String = FileAccess.get_file_as_string(RULES_PATH)
		var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
		_rules = parsed as Dictionary if parsed is Dictionary else {}
	return _rules

static func rule(section: String, key: String, fallback: Variant) -> Variant:
	var part: Variant = rules().get(section, {})
	return (part as Dictionary).get(key, fallback) if part is Dictionary else fallback

func _init() -> void:
	reset()

func reset() -> void:
	state = {"schema":SCHEMA,"next_id":1,"roster":{},"player":{"alignment":0,"pk":0,"pvp_kills":0,"pvp_deaths":0},
		"grudges":{},"declared":{},"clan_grudges":{},
		# 혈맹(clan523_society.gd): pending join requests id -> unix time, rejoin
		# blocks id -> unix time, today's joins, allied AI clans clan -> time.
		"requests":{},"left":{},"joins":{"day":-1,"count":0},"allies":{},"next_request_at":0,
		# PvP 도감 (original PVPBook 기록 tab): the player's kills of and deaths
		# to AI users, newest last, at most BOOK_LIMIT (TWILIGHT storage bound;
		# the original record count limit is not in the tables).
		"pvp_book":[]}
	purple.clear()
	fights.clear()
	player_fight_at = 0
	damage.clear()
	ranking.rules = rules().get("ranking", {})
	ranking.reset()
	exp_ranking.rules = rules().get("exp_ranking", {})
	exp_ranking.reset()
	exp_ranking_due = false
	ranking.exp_ranking = exp_ranking
	rank_users.reset()

func now() -> int:
	return now_override if now_override >= 0 else int(Time.get_unix_time_from_system())

# ---------------------------------------------------------------- persistence

func export_state() -> Dictionary:
	_prune_expired()
	var saved: Dictionary = state.duplicate(true)
	var ranked: Dictionary = ranking.export_state()
	if not ranked.is_empty(): saved[RANKING_KEY] = ranked
	var levels: Dictionary = exp_ranking.export_state()
	if not levels.is_empty(): saved[EXP_RANKING_KEY] = levels
	var others: Dictionary = rank_users.export_state()
	if not others.is_empty(): saved[RANK_USERS_KEY] = others
	return saved

## A number of the save, or `fallback` for a damaged value (int(null) would stop
## the whole import with a script error).
static func _number(value: Variant, fallback: float) -> float:
	if value is String and (value as String).is_valid_float(): value = (value as String).to_float()
	return float(value) if typeof(value) in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL] and is_finite(float(value)) else fallback

## Accepts an older save without the key (fresh state) and repairs damaged
## fields instead of failing the whole save.
func import_state(raw: Variant) -> void:
	reset()
	if not raw is Dictionary or (raw as Dictionary).is_empty(): return
	var data: Dictionary = raw as Dictionary
	state.next_id = maxi(1, int(_number(data.get("next_id"), 1)))
	var roster: Variant = data.get("roster", {})
	if roster is Dictionary:
		for key: Variant in roster:
			var entry: Variant = roster[key]
			if entry is Dictionary and entry.get("name") is String and not str(entry.name).is_empty():
				var clean: Dictionary = _clean_member(entry as Dictionary)
				clean.id = str(key)
				state.roster[str(key)] = clean
	var player_value: Variant = data.get("player", {})
	if player_value is Dictionary:
		for field: String in ["pk","pvp_kills","pvp_deaths"]:
			state.player[field] = int(_number((player_value as Dictionary).get(field), 0))
		state.player.alignment = saved_alignment(data)
		var assists: int = int(_number((player_value as Dictionary).get("pvp_assists"), 0))
		if assists > 0: state.player["pvp_assists"] = assists
	for field: String in ["grudges","declared","clan_grudges","requests","left","allies"]:
		var value: Variant = data.get(field, {})
		if value is Dictionary:
			for key: Variant in value:
				# declared: true (before clan523_society) or the declaration time.
				var item: Variant = (value as Dictionary)[key]
				state[field][str(key)] = int(item) if typeof(item) in [TYPE_INT, TYPE_FLOAT] else (1 if item == true else 0)
	var joins: Variant = data.get("joins", {})
	if joins is Dictionary: state.joins = {"day":int(_number((joins as Dictionary).get("day"),-1)),"count":maxi(0,int(_number((joins as Dictionary).get("count"),0)))}
	state.next_request_at = maxi(0, int(_number(data.get("next_request_at"), 0)))
	var book: Variant = data.get("pvp_book", [])
	if book is Array:
		for raw_entry: Variant in book:
			if raw_entry is Dictionary and str((raw_entry as Dictionary).get("kind","")) in ["kill","death","help"] and not str((raw_entry as Dictionary).get("id","")).is_empty():
				var entry: Dictionary = raw_entry
				state.pvp_book.append({"at":maxi(0,int(_number(entry.get("at"),0))),"kind":str(entry.kind),"id":str(entry.id),"name":str(entry.get("name","")),
					"class_id":str(entry.get("class_id","")),"level":clampi(int(_number(entry.get("level"),1)),1,99),"clan":str(entry.get("clan",""))})
				var detail: Dictionary = MESSAGES.detail(entry.get(MESSAGES.DETAIL))
				if not detail.is_empty(): state.pvp_book[-1][MESSAGES.DETAIL] = detail
				if str(entry.kind) == "death": set_revenge_used(state.pvp_book[-1], revenge_used(entry))
		while state.pvp_book.size() > BOOK_LIMIT: state.pvp_book.pop_front()
	set_message_settings(data.get(MESSAGES.KEY))
	for key: Variant in state.requests.keys():
		if not state.roster.has(key): state.requests.erase(key)
	rank_users.import_state(data.get(RANK_USERS_KEY), self)
	var everyone: Dictionary = rank_users.users.merged(state.roster)
	ranking.import_state(data.get(RANKING_KEY), everyone)
	exp_ranking.import_state(data.get(EXP_RANKING_KEY), everyone)
	ranking_changed = ranking.advance(now())
	_prune_expired()

func _clean_member(raw: Dictionary) -> Dictionary:
	var member: Dictionary = {
		"name":str(raw.get("name","")),"class_id":str(raw.get("class_id","knight")),
		"level":clampi(int(_number(raw.get("level"),player_level)),1,99),"exp":maxi(0,int(_number(raw.get("exp"),0))),
		"alignment":_clamp_alignment(int(_number(raw.get("alignment"),0))),"clan":str(raw.get("clan","")),
		"personality":str(raw.get("personality","defender")),"gear":clampf(_number(raw.get("gear"),1.0),0.5,2.0),
		"pk":maxi(0,int(_number(raw.get("pk"),0))),"kills":maxi(0,int(_number(raw.get("kills"),0))),"deaths":maxi(0,int(_number(raw.get("deaths"),0))),
		"potions":maxi(0,int(_number(raw.get("potions"),30)))}
	if int(_number(raw.get("assists"),0)) > 0: member["assists"] = int(_number(raw.assists,0))
	if member.clan == PLAYER_CLAN:
		member["rank"] = int(_number(raw.get("rank"),0))
		member["joined_at"] = maxi(0,int(_number(raw.get("joined_at"),0)))
	return member

## PVP 메시지 설정 of this character; the key is absent while it is the default.
func message_settings() -> Dictionary:
	return MESSAGES.clean(state.get(MESSAGES.KEY), rules().get("pvp_messages", {}))

func set_message_settings(value: Variant) -> void:
	var kept: Dictionary = MESSAGES.stored(value, rules().get("pvp_messages", {}))
	if kept.is_empty(): state.erase(MESSAGES.KEY)
	else: state[MESSAGES.KEY] = kept

func _prune_expired() -> void:
	var t: int = now()
	for field: String in ["grudges","clan_grudges","left"]:
		var table: Dictionary = state[field]
		for key: Variant in table.keys():
			if int(table[key]) <= t: table.erase(key)

# ---------------------------------------------------------------- roster

static func class_record(class_id: String) -> Dictionary:
	for raw: Variant in rules().get("classes", []):
		if raw is Dictionary and str(raw.get("id","")) == class_id: return raw
	var classes: Array = rules().get("classes", [])
	return classes[0] if not classes.is_empty() else {"id":"knight","name":"기사","attack_type":"melee","range":70.0,"interval":1.0,"hp_scale":1.0,"damage_scale":1.0,"color":"8a9bb8"}

static func clan_record(clan_id: String) -> Dictionary:
	for raw: Variant in rules().get("clans", []):
		if raw is Dictionary and str(raw.get("id","")) == clan_id: return raw
	return {}

func member(id: String) -> Dictionary:
	return state.roster.get(id, rank_users.users.get(id, {}))

## Builds new roster members until the roster has `size` entries. Levels
## follow the player's level (+- level_spread).
func ensure_roster(size: int, player_level: int, rng: RandomNumberGenerator) -> void:
	var guard: int = 0
	while state.roster.size() < size and guard < size * 4:
		guard += 1
		create_member(player_level, rng)

func create_member(player_level: int, rng: RandomNumberGenerator) -> Dictionary:
	var r: Dictionary = rules()
	var spread: int = int(rule("population","level_spread",6))
	var classes: Array = r.get("classes", [])
	var clans: Array = r.get("clans", [])
	var personalities: Array = r.get("personalities", ["defender"])
	var id: String = "ai%d" % int(state.next_id)
	state.next_id = int(state.next_id) + 1
	var clan: String = ""
	if not clans.is_empty() and rng.randf() < 0.8:
		clan = str(clans[rng.randi_range(0, clans.size()-1)].get("id",""))
	var personality: String = str(personalities[rng.randi_range(0, personalities.size()-1)]) if not personalities.is_empty() else "defender"
	var disposition: String = str(clan_record(clan).get("disposition",""))
	if disposition in ["pker","justice"] and rng.randf() < 0.6: personality = disposition
	var entry: Dictionary = {
		"name":_unique_name(rng),"class_id":str(classes[rng.randi_range(0, classes.size()-1)].get("id","knight")) if not classes.is_empty() else "knight",
		"level":clampi(player_level + rng.randi_range(-spread, spread), 1, 99),"exp":0,
		"alignment":rng.randi_range(-200, 3000) if personality != "pker" else rng.randi_range(-3000, -600),
		"clan":clan,"personality":personality,"gear":snappedf(rng.randf_range(0.8, 1.25), 0.01),
		"pk":0 if personality != "pker" else rng.randi_range(1, 6),"kills":0,"deaths":0,"potions":30}
	entry.id = id
	state.roster[id] = entry
	return entry

func _unique_name(rng: RandomNumberGenerator) -> String:
	var syllables: Array = rules().get("name_syllables", ["아","린"])
	var taken: Dictionary = {}
	for group: Dictionary in [state.roster, rank_users.users]:
		for raw: Variant in group.values(): taken[str(raw.get("name",""))] = true
	for _attempt: int in range(64):
		var length: int = rng.randi_range(2, 3)
		var text: String = ""
		for _i: int in range(length): text += str(syllables[rng.randi_range(0, syllables.size()-1)])
		if not taken.has(text): return text
	return "용사%d" % int(state.next_id)

# ---------------------------------------------------------------- alignment

static func _clamp_alignment(value: int) -> int:
	return clampi(value, int(rule("alignment","minimum",-32768)), int(rule("alignment","maximum",32767)))

## The player's alignment in a saved state's SAVE_KEY value, as import_state
## takes it: 0 for an older save without one. Changes nothing.
static func saved_alignment(raw: Variant) -> int:
	var saved: Variant = raw.get("player") if raw is Dictionary else null
	var value: Variant = saved.get("alignment") if saved is Dictionary else null
	return _clamp_alignment(int(value)) if value is int or value is float else 0

func alignment(id: String) -> int:
	if id == PLAYER: return int(state.player.alignment)
	return int(member(id).get("alignment", 0))

func set_alignment(id: String, value: int) -> void:
	if id == PLAYER: state.player.alignment = _clamp_alignment(value)
	elif state.roster.has(id): state.roster[id].alignment = _clamp_alignment(value)

func is_chaotic(id: String) -> bool:
	return alignment(id) <= int(rule("alignment","chaotic_threshold",-500))

func is_lawful(id: String) -> bool:
	return alignment(id) >= int(rule("alignment","lawful_threshold",500))

func is_purple(id: String) -> bool:
	return float(purple.get(id, 0.0)) > 0.0

## "chaotic" | "purple" | "lawful" | "neutral" (name colour class).
func name_state(id: String) -> String:
	if is_purple(id): return "purple"
	if is_chaotic(id): return "chaotic"
	if is_lawful(id): return "lawful"
	return "neutral"

## Original 523 ColorTable values (Color -> ColorTableID): chaotic
## AlignmentMaxChaotic 34 FF0000, purple AlignmentPurple 431 E263EF,
## lawful AlignmentMaxLawful 36 078BFF. Neutral has no row: TWILIGHT 해석
## white (ColorTable 292 ChatColor_Normal ffffff). The client's blend between
## neutral and the Max colours by alignment value is not in the tables; a
## name shows its state's colour.
static func name_color(state_name: String) -> Color:
	match state_name:
		"chaotic": return Color("ff0000")
		"purple": return Color("e263ef")
		"lawful": return Color("078bff")
	return Color("ffffff")

static func alignment_label(value: int) -> String:
	if value <= int(rule("alignment","chaotic_threshold",-500)): return "악(카오틱) %d" % value
	if value >= int(rule("alignment","lawful_threshold",500)): return "선(라우풀) %d" % value
	return "중립 %d" % value

## Alignment for killing an NPC: only monsters with a negative source
## Alignment restore it (원본: 몬스터 사냥으로 성향 회복).
func on_monster_kill(id: String, npc_alignment: int) -> int:
	if npc_alignment >= 0: return 0
	var gain: int = mini(int(rule("alignment","monster_kill_gain_cap",100)), -npc_alignment * int(rule("alignment","monster_kill_gain_per_negative_alignment",1)))
	set_alignment(id, alignment(id) + gain)
	return gain

func tick(delta: float) -> void:
	for key: Variant in purple.keys():
		purple[key] = float(purple[key]) - delta
		if float(purple[key]) <= 0.0: purple.erase(key)
	_ranking_clock += delta
	if _ranking_clock >= 1.0:
		_ranking_clock = 0.0
		refresh_ranking()
		if exp_ranking.due(now()): exp_ranking_due = true

## The weekly boundary and the due sort (once a second, and when the PVP북
## opens). Nothing is read while nobody has a score or a held rank.
func refresh_ranking() -> void:
	if ranking.scores.is_empty() and ranking.held.is_empty(): return
	if not ranking.available(): return
	if ranking.advance(now()): ranking_changed = true
	ranking.refresh(now())

## Original ClassID of the AI users' classes, for the class boards of the 랭킹.
const CLASS_IDS := {"knight":1, "elf":2, "wizard":3, "darkelf":4, "prince":8}

## The daily 랭킹 refresh over the population of the PVP 랭킹. The experience
## numbers of the player and the AI users are not comparable: level, then the
## share of the next level's experience. Waits (false) while there is nobody yet.
func publish_exp_ranking(player_class: int, player_share: float) -> bool:
	exp_ranking_due = false
	if state.roster.is_empty() or rank_users.users.is_empty(): return false
	var entries: Array = [[PLAYER, player_class, player_level, clampf(player_share, 0.0, 1.0)]]
	for id: String in state.roster:
		var who: Dictionary = state.roster[id]
		entries.append([id, int(CLASS_IDS.get(who.class_id, 0)), int(who.level), clampf(float(who.exp) / exp_need(int(who.level)), 0.0, 1.0)])
	for id: String in rank_users.users:
		var who: Dictionary = rank_users.users[id]
		entries.append([id, int(CLASS_IDS.get(who.class_id, 0)), int(who.level), rank_users.exp_share(id)])
	exp_ranking_changed = exp_ranking.refresh(now(), entries)
	return true

# ---------------------------------------------------------------- relations

func clan_of(id: String, player_clan: String = "") -> String:
	if id == PLAYER: return player_clan
	return str(member(id).get("clan",""))

func level_of(id: String, player_level: int = 1) -> int:
	if id == PLAYER: return player_level
	return int(member(id).get("level", 1))

## Clans at war: configured AI wars, or a player declaration / clan revenge
## against the player.
func at_war(a: String, b: String) -> bool:
	if a == b: return false
	if a == PLAYER or b == PLAYER:
		var other: String = b if a == PLAYER else a
		var clan: String = clan_of(other)
		if clan.is_empty() or clan == PLAYER_CLAN or allied(clan): return false
		return state.declared.has(clan) or int(state.clan_grudges.get(clan, 0)) > now() \
			or str(clan_record(clan).get("disposition","")) == "hostile_to_player"
	var ca: String = clan_of(a)
	var cb: String = clan_of(b)
	if ca.is_empty() or cb.is_empty() or ca == cb: return false
	# The player's clan members fight the clans the player declared enemy.
	if ca == PLAYER_CLAN or cb == PLAYER_CLAN:
		var foreign: String = cb if ca == PLAYER_CLAN else ca
		return state.declared.has(foreign) and not allied(foreign)
	for pair: Variant in rules().get("clan_wars", []):
		if pair is Array and (pair as Array).size() == 2 and ((pair[0] == ca and pair[1] == cb) or (pair[0] == cb and pair[1] == ca)): return true
	return false

func has_grudge(holder: String, target: String) -> bool:
	return int(state.grudges.get(holder + ">" + target, 0)) > now()

func add_grudge(holder: String, target: String, seconds: float) -> void:
	if holder == target: return
	var key: String = holder + ">" + target
	state.grudges[key] = maxi(int(state.grudges.get(key, 0)), now() + int(seconds))

func clear_grudge(holder: String, target: String) -> void:
	state.grudges.erase(holder + ">" + target)

## Would `a` attack `b` on sight? ("hostile"), never ("friendly"), or only
## in self-defence ("neutral").
func relation(a: String, b: String, player_level: int = 1, player_clan: String = "") -> String:
	if a == b: return "friendly"
	var ca: String = clan_of(a, player_clan)
	var cb: String = clan_of(b, player_clan)
	if not ca.is_empty() and ca == cb: return "friendly"
	if at_war(a, b) or has_grudge(a, b): return "hostile"
	# 동맹: the player (and the player's clan) and an allied clan never attack
	# each other on sight.
	var side_a: bool = a == PLAYER or ca == PLAYER_CLAN
	var side_b: bool = b == PLAYER or cb == PLAYER_CLAN
	if (side_a and allied(cb)) or (side_b and allied(ca)): return "friendly"
	if a == PLAYER: return "neutral" # the player decides; AI relations only steer AI
	var personality: String = str(member(a).get("personality",""))
	if personality == "pker" and level_of(b, player_level) <= level_of(a, player_level) + 3: return "hostile"
	if personality == "justice" and (is_chaotic(b) or is_purple(b)): return "hostile"
	return "neutral"

## An innocent victim gives the attacker a purple name / the killer a PK.
func innocent(attacker: String, victim: String) -> bool:
	return not is_chaotic(victim) and not is_purple(victim) and not at_war(attacker, victim) and not has_grudge(attacker, victim)

## A hit by `attacker` on `victim` (outside a safe zone). Returns true when
## the attacker turned purple.
func on_attack(attacker: String, victim: String) -> bool:
	var turned: bool = false
	if fights.size() > 256: fights.clear()
	fights[attacker + ">" + victim] = now()
	if attacker == PLAYER or victim == PLAYER: player_fight_at = now()
	if innocent(attacker, victim):
		turned = not is_purple(attacker)
		purple[attacker] = float(rule("purple","duration_seconds",30.0))
	elif is_purple(attacker):
		# Ongoing fight keeps the colour (원본: 공격을 계속하면 유지).
		purple[attacker] = maxf(float(purple[attacker]), float(rule("purple","duration_seconds",30.0)))
	add_grudge(victim, attacker, float(rule("grudge","attack_seconds",120.0)))
	return turned

## Damage `attacker` did to `victim` (도움 order). An old fight starts again.
func add_damage(victim: String, attacker: String, amount: int) -> void:
	if victim == attacker or amount <= 0: return
	var taken: Dictionary = damage.get_or_add(victim, {})
	var entry: Array = taken.get(attacker, [0, 0])
	taken[attacker] = [(int(entry[0]) if _in_fight(int(entry[1])) else 0) + amount, now()]

func clear_damage(victim: String) -> void:
	damage.erase(victim)

## A fight lasts as long as the purple name does.
func _in_fight(at: int) -> bool:
	return at > 0 and absi(now() - at) <= int(rule("purple","duration_seconds",30.0))

## PVP 상태. The original does not say how long it lasts: as long as a fight here.
func player_in_pvp() -> bool:
	return _in_fight(player_fight_at)

## 쌍방 적대: both sides are at war. Toward the player's side this needs the
## player's own declaration, not only the other clan's hostility.
func mutual_enemy(a: String, b: String) -> bool:
	if not at_war(a, b): return false
	if a == PLAYER or b == PLAYER: return state.declared.has(clan_of(b if a == PLAYER else a))
	return true

## 상호 전투 중: each attacked the other lately. A mutual enemy counts even
## when the victim never fought back.
func in_mutual_combat(a: String, b: String) -> bool:
	return mutual_enemy(a, b) or (_in_fight(int(fights.get(a + ">" + b, 0))) and _in_fight(int(fights.get(b + ">" + a, 0))))

func same_clan(a: String, b: String) -> bool:
	var clan: String = clan_of(a, PLAYER_CLAN)
	return not clan.is_empty() and clan == clan_of(b, PLAYER_CLAN)

## The other attackers in mutual combat with the victim, most damage first
## (equal damage: the earlier attacker, as the dictionary keeps the order).
func assisters(killer: String, victim: String) -> Array:
	var found: Array = []
	for id: String in damage.get(victim, {}):
		var entry: Array = damage[victim][id]
		if id == killer or not (id == PLAYER or state.roster.has(id)) or not _in_fight(int(entry[1])) \
				or same_clan(id, victim) or not in_mutual_combat(id, victim): continue
		found.append([id, int(entry[0]), found.size()])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1] if a[1] != b[1] else a[2] < b[2])
	return found.slice(0, (ranking.rules.get("assist_scores", []) as Array).size()).map(func(entry: Array) -> String: return entry[0])

## The original PVP기록 rules and the score. Returns {"recorded","gains",
## "helpers"} and "scored" when the score of each attacker is known;
## without the original rows every kill is recorded as before, unscored.
func _rank_kill(killer: String, victim: String, victim_level: int) -> Dictionary:
	if not (killer == PLAYER or state.roster.has(killer)) or not (victim == PLAYER or state.roster.has(victim)) or not ranking.available():
		return {"recorded":true,"gains":{},"helpers":[]}
	if ranking.advance(now()): ranking_changed = true
	if same_clan(killer, victim) or not ranking.count_death(victim, victim_level, now()): return {"recorded":false,"gains":{},"helpers":[]}
	if not in_mutual_combat(killer, victim): return {"recorded":true,"gains":{},"helpers":[],"scored":true}
	var helpers: Array = assisters(killer, victim)
	for id: String in helpers:
		var who: Dictionary = state.player if id == PLAYER else state.roster[id]
		var field: String = "pvp_assists" if id == PLAYER else "assists"
		who[field] = int(who.get(field, 0)) + 1
	for id: String in [killer, victim] + helpers: ranking.enrol(id, victim_level if id == victim else level_of(id, player_level))
	return {"recorded":true,"gains":ranking.award(killer, victim, helpers),"helpers":helpers,"scored":true}

## A fight between two AI users who are not on the field (rank_users.gd): the
## same limits and score, and the 전적; nothing else about them changes. It does
## not start the 5 minutes of a kill on the field: the player cannot know of it.
func off_field_kill(killer: String, victim: String) -> bool:
	if ranking.advance(now()): ranking_changed = true
	if same_clan(killer, victim) or not ranking.count_death(victim, level_of(victim), now(), true): return false
	for id: String in [killer, victim]: ranking.enrol(id, level_of(id))
	ranking.award(killer, victim, [])
	member(killer).kills = int(member(killer).kills) + 1
	member(victim).deaths = int(member(victim).deaths) + 1
	return true

## 전적 of the ranking popup: {"kills","deaths","assists"} (whole life).
func pvp_totals(id: String) -> Dictionary:
	if id == PLAYER: return {"kills":int(state.player.pvp_kills),"deaths":int(state.player.pvp_deaths),"assists":int(state.player.get("pvp_assists",0))}
	var who: Dictionary = member(id)
	return {"kills":int(who.get("kills",0)),"deaths":int(who.get("deaths",0)),"assists":int(who.get("assists",0))}

## A kill. Returns {"innocent":bool,"penalty":int,"gains":{id: PVP points}}.
## `loss` {"x","e"}: the victim's lost experience for the record's 상세.
func on_kill(killer: String, victim: String, victim_level: int, loss: Dictionary = {}) -> Dictionary:
	var was_innocent: bool = innocent(killer, victim)
	var penalty: int = 0
	if was_innocent:
		penalty = int(rule("alignment","innocent_kill_base_penalty",1000)) + victim_level * int(rule("alignment","innocent_kill_penalty_per_victim_level",50))
		set_alignment(killer, mini(alignment(killer), 0) - penalty)
		if killer == PLAYER: state.player.pk = int(state.player.pk) + 1
		elif state.roster.has(killer): state.roster[killer].pk = int(state.roster[killer].pk) + 1
	var ranked: Dictionary = _rank_kill(killer, victim, victim_level)
	if ranked.recorded:
		if killer == PLAYER and state.roster.has(victim): _book("kill", victim, _record_detail(killer, victim, ranked, loss))
		elif victim == PLAYER and state.roster.has(killer): _book("death", killer, _record_detail(killer, victim, ranked, loss))
		elif PLAYER in ranked.helpers: _book("help", victim, _record_detail(killer, victim, ranked, loss))
	clear_damage(victim)
	if killer == PLAYER: state.player.pvp_kills = int(state.player.pvp_kills) + 1
	elif state.roster.has(killer): state.roster[killer].kills = int(state.roster[killer].kills) + 1
	if victim == PLAYER: state.player.pvp_deaths = int(state.player.pvp_deaths) + 1
	elif state.roster.has(victim): state.roster[victim].deaths = int(state.roster[victim].deaths) + 1
	add_grudge(victim, killer, float(rule("grudge","kill_seconds",1800.0)))
	clear_grudge(killer, victim)
	if killer == PLAYER and victim != PLAYER:
		var clan: String = clan_of(victim)
		if not clan.is_empty():
			state.clan_grudges[clan] = maxi(int(state.clan_grudges.get(clan, 0)), now() + int(rule("grudge","clan_kill_seconds",900.0)))
	return {"innocent":was_innocent,"penalty":penalty,"gains":ranked.gains}

## PvP 도감 record of the player against AI user `id` (kind kill / death / help).
const BOOK_LIMIT := 100
func _book(kind: String, id: String, detail: Dictionary = {}) -> void:
	var who: Dictionary = member(id)
	state.pvp_book.append({"at":now(),"kind":kind,"id":id,"name":str(who.get("name","")),"class_id":str(who.get("class_id","")),
		"level":int(who.get("level",1)),"clan":clan_of(id)})
	if not detail.is_empty(): state.pvp_book[-1][MESSAGES.DETAIL] = detail
	while state.pvp_book.size() > BOOK_LIMIT: state.pvp_book.pop_front()

## Who dealt how much and gained what, as this kill computed it (the damage is
## the one the 도움 order uses). -1: not known.
func _record_detail(killer: String, victim: String, ranked: Dictionary, loss: Dictionary) -> Dictionary:
	var taken: Dictionary = damage.get(victim, {})
	var rows: Array = []
	for id: String in [killer] + ranked.helpers:
		rows.append([id, int(taken[id][0]) if taken.has(id) else -1, maxi(0, int(ranked.gains.get(id, 0))) if ranked.get("scored", false) else -1])
	return MESSAGES.detail({"a":rows}.merged(loss))

## PvP 도감 기록, newest first.
func pvp_records() -> Array:
	var result: Array = (state.get("pvp_book", []) as Array).duplicate(true)
	result.reverse()
	return result

## 복수 이동 of a death record: optional key, absent while unused.
const REVENGE_USED := "revenge_used"

## 다이아 of the first, second, ... use; their number is the limit.
static func revenge_costs() -> Array:
	return (rule("revenge","costs",[10, 20, 30]) as Array).map(func(cost: Variant) -> int: return int(cost))

static func revenge_used(record: Dictionary) -> int:
	return clampi(int(_number(record.get(REVENGE_USED), 0)), 0, revenge_costs().size())

static func set_revenge_used(record: Dictionary, used: int) -> void:
	if used > 0: record[REVENGE_USED] = used
	else: record.erase(REVENGE_USED)

## A death can be avenged for 12 hours. One that lies in the future (a clock set
## back) waits until the clock has reached it again.
func _revenge_open(record: Dictionary) -> bool:
	var age: int = now() - int(record.at)
	return str(record.kind) == "death" and age >= 0 and age < int(rule("revenge","window_seconds",43200))

## The player's open death to `id` at `at` in the book itself, or {}.
func revenge_record(id: String, at: int) -> Dictionary:
	for record: Dictionary in state.pvp_book:
		if str(record.id) == id and int(record.at) == at and _revenge_open(record): return record
	return {}

## PvP 도감 복수 대상, newest first: every death of the last 12 hours to an AI
## user ("used" of "limit"), and who else the player holds a grudge against
## (grudge.kill_seconds) without such a record ("limit" 0).
func revenge_targets() -> Array:
	var result: Array = []
	var listed: Dictionary = {}
	for record: Dictionary in state.pvp_book:
		if not state.roster.has(record.id) or not _revenge_open(record): continue
		listed[record.id] = true
		result.append(_revenge_row(str(record.id), int(record.at), revenge_used(record), revenge_costs().size()))
	var t: int = now()
	for key: String in state.grudges:
		var id: String = key.trim_prefix(PLAYER + ">")
		if not key.begins_with(PLAYER + ">") or int(state.grudges[key]) <= t or listed.has(id) or not state.roster.has(id): continue
		var last: Dictionary = {}
		for entry: Dictionary in state.pvp_book:
			if str(entry.id) == id and str(entry.kind) == "death": last = entry
		result.append(_revenge_row(id, int(last.get("at",maxi(0,int(state.grudges[key]) - int(rule("grudge","kill_seconds",1800.0))))), 0, 0))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.at) > int(b.at))
	return result

func _revenge_row(id: String, at: int, used: int, limit: int) -> Dictionary:
	var who: Dictionary = member(id)
	return {"id":id,"name":str(who.get("name","")),"class_id":str(who.get("class_id","")),"level":int(who.get("level",1)),
		"clan":clan_of(id),"until":int(state.grudges.get(PLAYER + ">" + id, 0)),"at":at,"used":used,"limit":limit}

func declare_war(clan: String, enabled: bool) -> bool:
	if clan_record(clan).is_empty(): return false
	if enabled: state.declared[clan] = now()
	else:
		state.declared.erase(clan)
		state.clan_grudges.erase(clan)
	return true

func declared(clan: String) -> bool:
	return state.declared.has(clan)

func allied(clan: String) -> bool:
	return not clan.is_empty() and state.allies.has(clan)

## Roster ids of the AI users in the player's clan.
func clan_members() -> Array[String]:
	var ids: Array[String] = []
	for id: String in state.roster:
		if str(state.roster[id].get("clan","")) == PLAYER_CLAN: ids.append(id)
	ids.sort()
	return ids

# ---------------------------------------------------------------- growth

static func exp_need(level: int) -> int:
	return 100 * level * level

## Returns the levels gained.
func add_exp(id: String, amount: int) -> int:
	if not state.roster.has(id) or amount <= 0: return 0
	var entry: Dictionary = state.roster[id]
	entry.exp = int(entry.exp) + amount
	var gained: int = 0
	while int(entry.level) < 99 and int(entry.exp) >= exp_need(int(entry.level)):
		entry.exp = int(entry.exp) - exp_need(int(entry.level))
		entry.level = int(entry.level) + 1
		gained += 1
	return gained

## PvP rule for AI users too: a death costs experience only (5 % of the
## level's requirement, never a level).
## `extra` percentage points of the level's requirement on top (a killer's 죽음).
func apply_death_exp_loss(id: String, extra: float = 0.0) -> int:
	if not state.roster.has(id): return 0
	var entry: Dictionary = state.roster[id]
	var loss: int = mini(int(entry.exp), int(exp_need(int(entry.level)) * 0.05) + int(floor(exp_need(int(entry.level)) * extra / 100.0 + 0.000001)))
	entry.exp = int(entry.exp) - loss
	return loss
