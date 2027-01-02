extends RefCounted
## 혈맹 레이드 (user request 2026-12-08, scope "혈맹 레이드").
## Original 523 rows:
##  - ClanRaidClass: Name, Cost × CostItemClassID (차원의 열쇠 8102), MinClanLevel,
##    IsEnabled; rows with a ServerLimitsetID (할파스 legacy/reboot) are server
##    events and stay closed.
##  - ClanBossRaidView (same ID): TimeLimit (3600 s), DescId = the boss's
##    NpcClass.DescId ("[혈맹레이드]BOSS_…" row): HP, MP, AC, MR, Sprite and
##    its NpcAttack dice.
##  - ClanRaidRankReward (ClanRaidClassID, Rank ≤ ClanPolicies ClanRaidRankMax 3)
##    -> Reward -> [엠블럼] item; ClanPolicies ClanPartyMaxSize (15) members join.
##  - ClanRaidRankGrade (MinPercent 0 = 등급 S) -> ClanRaidRankGradeReward ->
##    Reward -> the raid's "토벌 상자 (S)" item. The second reward row of each
##    grade is a RewardType 198 ClanCollectionItem, which has no owner here.
## TWILIGHT approximations (docs/clan523_missing_rules.md 6장):
##  - No raid map/portal is loaded: the boss appears next to the player on the
##    current hunting field and the clan's AI members (up to ClanPartyMaxSize)
##    come to fight it.
##  - The ranking is between the server's clans; the local clan is the only
##    one, so a clear inside TimeLimit earns the Rank 1 reward and the grade S
##    box at once. The original mails both every Monday 05:05 and starts the
##    raids again at 05:10 (UIStaticTextData_Korean CLANRAID_ALL\LABEL_EVENT,
##    HELPPOPUP_CLANRAID\ND\ND_REWARD\LABEL_1).
##  - Each raid is cleared once a week by one of the account's characters
##    (user decision 2026-12-25, clan523_raid_account.gd); a raid that failed
##    or was given up can be started again for its keys. So the emblem and the
##    box come once a week per raid as well.
##  - The original HP is sized for a 50-member clan: AI members hit it for
##    max HP / clan_society.raid_member_hits_to_kill each.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const Clan = preload("res://scripts/clan523/clan523.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const ORIM_VIEW = preload("res://scripts/orim523/orim523_actor_view.gd")
const ACCOUNT = preload("res://scripts/clan523/clan523_raid_account.gd")
const RETRY_MSEC := 30000
## The raids start again on Monday 05:10: ClanRaidPolicy
## Clanraid_Open_Block_After_Reset (600 s) after the 05:00 day boundary. The
## texts name no time zone; the game's own KST days are used.
const WEEK_DELAY := 600
static var _definition: Dictionary = {}
static var _attempted_at: int = -RETRY_MSEC

static func reset_cache() -> void:
	_definition = {}; _attempted_at = -RETRY_MSEC

static func use_definition(value: Dictionary) -> void:
	_definition = value.duplicate(true); _attempted_at = Time.get_ticks_msec()

static func definition() -> Dictionary:
	if _definition.get("ok", false): return _definition
	var now_msec: int = Time.get_ticks_msec()
	if not _definition.is_empty() and now_msec - _attempted_at < RETRY_MSEC: return _definition
	_attempted_at = now_msec
	_definition = {"ok":false,"problem":"원본523 정의 ZIP 미설치: " + SOURCE.problem()} if SOURCE.identity().is_empty() else build(SOURCE)
	return _definition

static func _policy(src: Variant, name: String) -> int:
	for row: Dictionary in src.rows("ClanPolicies"):
		if str(row.get("Name","")) == name and Clan._integer(row.get("Value")): return int(row.Value)
	return -1

static func build(src: Variant) -> Dictionary:
	var rank_max: int = _policy(src, "ClanRaidRankMax")
	var party: int = _policy(src, "ClanPartyMaxSize")
	if rank_max < 1 or party < 1: return {"ok":false,"problem":"ClanPolicies ClanRaidRankMax·ClanPartyMaxSize 없음"}
	var raids: Array = []
	for row: Dictionary in src.rows("ClanRaidClass"):
		if row.get("IsEnabled") != true or not Clan._integer(row.get("ID")): continue
		var id: int = int(row.ID)
		var entry: Dictionary = {"id":id,"name":str(row.get("Name","")),"grade":str(row.get("GradeDesc","")),"cost":int(row.get("Cost",0)),
			"cost_item":int(row.get("CostItemClassID",0)),"min_level":int(row.get("MinClanLevel",0)),"order":int(row.get("ViewOrder",0)),
			"held":"","rewards":[]}
		entry.cost_name = Clan._text(src, int(Clan._one(src,"ItemClass",int(entry.cost_item)).get("DescID",0)))
		if int(row.get("ServerLimitsetID",0)) != 0: entry.held = "서버 이벤트 레이드 (ServerLimitset %d)" % int(row.ServerLimitsetID)
		var view: Dictionary = Clan._one(src, "ClanBossRaidView", id)
		entry.time_limit = int(view.get("TimeLimit",0))
		var desc: int = int(view.get("DescId",0))
		var boss: Dictionary = {}
		for npc: Dictionary in src.related("NpcClass","DescId",desc):
			var npc_name: String = str(npc.get("Name",""))
			if npc_name.contains("BOSS") and npc_name.contains("레이드") and npc.get("TestNPC") == false: boss = npc
		if entry.held.is_empty() and (boss.is_empty() or entry.time_limit <= 0): entry.held = "보스 NpcClass·제한 시간 확인 실패"
		if not boss.is_empty():
			var display: String = Clan._text(src, desc)
			entry.boss = {"npc_id":int(boss.ID),"name":display if not display.is_empty() else str(entry.name),"hp":maxi(1,int(boss.get("HP",1))),
				"mp":maxi(0,int(boss.get("MP",0))),"ac":int(boss.get("AC",0)),"mr":int(boss.get("MR",0)),"exp":maxi(0,int(boss.get("Exp",0))),"attack":{}}
			for attack: Dictionary in src.related("NpcAttack","NpcClassID",int(boss.ID)):
				if attack.get("IsSpell") != true and entry.boss.attack.is_empty(): entry.boss.attack = attack.duplicate(true)
			var level: int = 0
			for spawn: Dictionary in src.related("NpcSpawnPackNpcClassView","NpcClassID",int(boss.ID)): level = maxi(level, int(spawn.get("NpcLevel",0)))
			entry.boss.level = level if level > 0 else 70
		for reward_row: Dictionary in src.related("ClanRaidRankReward","ClanRaidClassID",id):
			if int(reward_row.get("Rank",0)) < 1 or int(reward_row.Rank) > rank_max: continue
			var reward: Dictionary = _reward(src, int(reward_row.get("RewardID",0)))
			reward.rank = int(reward_row.Rank)
			entry.rewards.append(reward)
		entry.rewards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.rank) < int(b.rank))
		entry.grade_box = _grade_box(src, id)
		raids.append(entry)
	if raids.is_empty(): return {"ok":false,"problem":"ClanRaidClass 행 없음"}
	raids.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.order) < int(b.order) or (int(a.order) == int(b.order) and int(a.id) < int(b.id)))
	return {"ok":true,"raids":raids,"rank_max":rank_max,"party":party}

static func _reward(src: Variant, reward_id: int) -> Dictionary:
	var reward: Dictionary = Clan._one(src, "Reward", reward_id)
	var kind: String = str(Clan._one(src,"RewardType",int(reward.get("RewardTypeID",0))).get("Name",""))
	return {"reward_id":reward_id,"kind":kind,"class_id":int(reward.get("RewardClassID",0)),"amount":int(reward.get("Amount",0)),"bless":int(reward.get("ItemBlessCodeID",1)),
		"name":Clan._text(src,int(Clan._one(src,"ItemClass",int(reward.get("RewardClassID",0))).get("DescID",0))) if kind == "Item" else ""}

## The item of the raid's first grade (MinPercent 0), {} when the rows do not
## name exactly one.
static func _grade_box(src: Variant, raid_id: int) -> Dictionary:
	var box: Dictionary = {}
	for grade: Dictionary in src.related("ClanRaidRankGrade","ClanRaidClassID",raid_id):
		if int(grade.get("MinPercent",-1)) != 0: continue
		for row: Dictionary in src.related("ClanRaidRankGradeReward","ClanRaidRankGradeID",int(grade.ID)):
			var reward: Dictionary = _reward(src, int(row.get("RewardID",0)))
			if reward.kind != "Item": continue
			if not box.is_empty(): return {}
			box = reward
	return box

static func raid_row(raid_id: int) -> Dictionary:
	for raid: Dictionary in definition().get("raids", []):
		if int(raid.id) == raid_id: return raid
	return {}

# ------------------------------------------------------------------ runtime

## The owning ai_user_service, held weakly: the service owns this raid, and
## a strong reference back would be a RefCounted cycle that never frees
## (engine "resources still in use at exit").
var _owner: WeakRef = null
var service: Object:
	get: return _owner.get_ref() if _owner != null else null
var boss: TwilightMonster = null
var _clock: float = 0.0
# A failed save must not turn a completed fight into a fresh boss or a timeout.
# Match the actual run object, never a time/id pair shared by another save.
var _retry_run: Dictionary={}
var _retry_result: Dictionary={}

func _init(owner_service: Object = null) -> void:
	_owner = weakref(owner_service) if owner_service != null else null

func world() -> Node:
	return service.world if service != null else null

func clan() -> Object:
	var w: Node = world()
	return w.get("clan523") if w != null else null

## The record all characters of the account share (clan523_raid_account.gd).
func account() -> ACCOUNT:
	var w: Node = world()
	return w.get("clan_raid_account") as ACCOUNT if w != null else null

func now() -> int:
	return service.state.now()

func record() -> Dictionary:
	var c: Object = clan()
	if c == null or not c.has_clan(): return {}
	var value: Variant = c.state.get("raid", {})
	return value if value is Dictionary else {}

func active() -> Dictionary:
	var value: Variant = record().get("active", {})
	return value if value is Dictionary else {}

func boss_alive() -> bool:
	return is_instance_valid(boss) and not boss.dead and boss.get_parent() != null

## Raid boss the clan's AI members should fight (null when none).
func target() -> TwilightMonster:
	return boss if boss_alive() else null

## Physical original stacks of one ItemClass in the bag (unlocked, normal bless).
static func key_stacks(w: Node, item_class_id: int) -> Array:
	var found: Array = []
	if w == null: return found
	var ids: Array = w.item_instances.keys()
	ids.sort()
	for uid: Variant in ids:
		var entry: Variant = w.item_instances.get(uid)
		if not entry is Dictionary or not entry.has(STACK.RECEIPT): continue
		var owned: Dictionary = STACK.proof(w, str(uid))
		if owned.is_empty() or STACK.whole(owned.record.get("source_item_class_id")) != item_class_id or int(owned.record.get("source_bless_raw",1)) != 1: continue
		if w._item_locked(str(entry.get("name","")), str(uid)) or w._item_locked(str(entry.get("name",""))): continue
		found.append({"uid":str(uid),"owned":owned})
	return found

static func key_count(w: Node, item_class_id: int) -> int:
	var total: int = 0
	for stack: Dictionary in key_stacks(w, item_class_id): total += int(stack.owned.remaining)
	return total

func quote(raid_id: int) -> Dictionary:
	return _quote(raid_id,{})

func _quote(raid_id: int, counts: Dictionary) -> Dictionary:
	if service!=null and service.get("siege")!=null and service.has_method("battle") and (service.battle()!=null or service.siege_running()):return {"ok":false,"reason":"공성전 진행 중입니다"}
	var data: Dictionary = definition()
	if not data.get("ok", false): return {"ok":false,"reason":str(data.get("problem",""))}
	var c: Object = clan()
	if c == null or not c.has_clan(): return {"ok":false,"reason":"혈맹이 없습니다"}
	var raid: Dictionary = raid_row(raid_id)
	if raid.is_empty(): return {"ok":false,"reason":"레이드 없음"}
	if not str(raid.held).is_empty(): return {"ok":false,"reason":str(raid.held)}
	if not active().is_empty(): return {"ok":false,"reason":"이미 혈맹 레이드가 진행 중입니다"}
	var shared: ACCOUNT = account()
	if shared != null:
		if cleared_this_week(raid_id): return {"ok":false,"cleared":true,"reason":cleared_text(raid_id)}
		var left: int = shared.running_left(now())
		if left > 0: return {"ok":false,"busy":true,"reason":"%s · 남은 시간 %s" % [_error_text(30908,"계정 내 레이드에 도전중인 캐릭터가 있어서 입장할 수 없습니다."),_clock_text(left)]}
	if int(c.level()) < int(raid.min_level): return {"ok":false,"reason":"혈맹 레벨 %d 필요 · 현재 %d" % [int(raid.min_level), int(c.level())]}
	var w: Node = world()
	if w == null or not service.hunting_field(): return {"ok":false,"reason":"사냥터에서만 시작할 수 있습니다"}
	if w.field_map.is_safe(w.player.global_position): return {"ok":false,"reason":"마을(안전 지역)에서는 시작할 수 없습니다"}
	var cost_id: int=int(raid.cost_item)
	if not counts.has(cost_id):counts[cost_id]=key_count(w,cost_id)
	var have: int=int(counts[cost_id])
	if have < int(raid.cost): return {"ok":false,"reason":"%s %d개 필요 · 보유 %d" % [str(raid.cost_name), int(raid.cost), have]}
	return {"ok":true,"raid":raid,"have":have}

## Pays the keys, saves the active raid and summons the boss.
func start(raid_id: int) -> Dictionary:
	var checked: Dictionary = quote(raid_id)
	if not checked.ok: return checked
	var raid: Dictionary = checked.raid
	var w: Node = world()
	if STACK.busy: return {"ok":false,"reason":"원본 아이템 저장 처리 중"}
	var requests: Array = []
	var need: int = int(raid.cost)
	for stack: Dictionary in key_stacks(w, int(raid.cost_item)):
		if need <= 0: break
		var owned: Dictionary = stack.owned
		var take: int = mini(need, int(owned.remaining))
		requests.append({"physical_id":str(stack.uid),"quantity":take,"expected_quantity":owned.remaining,"expected_remaining":int(owned.remaining) - take,"source_native_stack_receipt":owned.receipt.duplicate(true)})
		need -= take
	if need > 0: return {"ok":false,"reason":"%s 부족" % str(raid.cost_name)}
	var debit: Dictionary = STACK.stage_debit(w, requests)
	if not debit.get("ok", false): return {"ok":false,"reason":str(debit.get("reason","열쇠 차감 확인 실패"))}
	var c: Object = clan()
	var previous: Dictionary = c.state.duplicate(true)
	var next_record: Dictionary = record().duplicate(true)
	next_record.active = {"id":raid_id,"started":now(),"deadline":now() + int(raid.time_limit)}
	c.state["raid"] = next_record
	var shared: ACCOUNT = account()
	var shared_before: Dictionary = shared.export_state() if shared != null else {}
	if shared != null: shared.begin(raid_id, int(next_record.active.started), int(next_record.active.deadline))
	if w._save_game(true, debit.overrides) != OK:
		c.state = previous
		if shared != null: shared.import_state(shared_before)
		return {"ok":false,"reason":"저장 실패 · 열쇠 보존"}
	w.inventory = debit.overrides.inventory
	w.item_instances = debit.overrides.item_instances
	if debit.overrides.has("consumable_state"): w.consumable_service.import_state(debit.overrides.consumable_state)
	if w.hud != null and w.hud.has_method("refresh_inventory"): w.hud.refresh_inventory(w.inventory)
	if not spawn_boss(): return {"ok":true,"reason":"혈맹 레이드 시작 · 보스 소환 위치를 찾는 중"}
	var helpers: int = service.call_raid_helpers(int(definition().party) - 1, boss.global_position)
	return {"ok":true,"reason":"혈맹 레이드 '%s' 시작 · 제한 %d분 · 혈맹원 %d명 합류" % [str(raid.name), int(raid.time_limit) / 60, helpers]}

func spawn_boss() -> bool:
	var run: Dictionary = active()
	var raid: Dictionary = raid_row(int(run.get("id",0)))
	var w: Node = world()
	if raid.is_empty() or not raid.has("boss") or w == null or not service.hunting_field(): return false
	var point: Vector2 = service.field_point(w.player.global_position, 140.0, 320.0)
	if not point.is_finite(): return false
	var spec: Dictionary = raid.boss
	var monster: TwilightMonster = w.MONSTER_SCENE.instantiate()
	monster.position = w.monsters_root.to_local(point)
	w.monsters_root.add_child(monster)
	var view: Node = ORIM_VIEW.new()
	if not view.configure_orim(int(spec.npc_id)):
		view.free(); view = null
	var data: Dictionary = {"name":str(spec.name),"source":"clan523_raid","lv":int(spec.level),"hp":int(spec.hp),"atk":8,"def":0,"ac":int(spec.ac),"mr":int(spec.mr),
		"drop":[],"exp":0,"gold":0,"attack_type":"melee","visual_height":96}
	data["ai"] = {"aggressive":true}
	monster.setup(data, w.player, w, null if view != null else w._monster_texture(data))
	monster.set_meta("summoned", true)
	monster.set_meta("clan523_raid", int(raid.id))
	monster.set_meta("declared_npc", int(spec.npc_id))
	if view != null:
		monster.source_m_view = view; monster.add_child(view); monster.sprite.hide()
		monster.motion.profile.death_duration = maxf(monster.motion.profile.death_duration, view.duration("death"))
		if monster.has_node("GroundShadow"): monster.get_node("GroundShadow").hide()
	monster.max_hp = int(spec.hp); monster.hp = monster.max_hp
	monster.max_mp = int(spec.mp); monster.mp = monster.max_mp
	monster.armor_class = int(spec.ac); monster.magic_resistance = int(spec.mr)
	var attack: Dictionary = spec.get("attack", {})
	if not attack.is_empty():
		monster.attack_power = maxi(1, int(round(float(attack.get("DiceCount",0)) * (float(attack.get("DiceSpots",0)) + 1.0) / 2.0 + float(attack.get("DiceBonus",0)))))
	monster.hp_bar.max_value = monster.max_hp; monster.hp_bar.value = monster.hp
	monster.is_boss = true
	monster.adopt_declared_npc(int(spec.npc_id))
	monster.local_power = true
	monster.apply_hunt_balance()
	preload("res://scripts/maps/source_body_profile.gd").apply(monster, w.field_map is RemakePlayableField)
	monster.name_label.text = "[혈맹 레이드] " + str(spec.name)
	monster._attach_boss_overhead(int(spec.npc_id))
	monster.died.connect(w._on_monster_died)
	monster.died.connect(_boss_died)
	monster.player_hit.connect(w._on_player_hit)
	monster.selected.connect(w._select_monster)
	boss = monster
	return true

func _boss_died(monster: TwilightMonster) -> void:
	if monster != boss: return
	var run: Dictionary = active()
	boss = null
	if run.is_empty(): return
	if now() > int(run.deadline): _finish(false, "제한 시간 초과"); return
	_finish(true, "")

# Re-read the original rank-one row on every claim. A changed reward never
# substitutes for a pending one, and no grant payload is read from the save.
static func _top(raid: Dictionary) -> Dictionary:
	var top: Dictionary={}
	for row: Dictionary in raid.get("rewards",[]):
		if int(row.rank)!=1:continue
		if not top.is_empty():return {}
		top=row
	return top if _payable(top) else {}

static func _payable(reward: Dictionary) -> bool:
	return reward.get("kind")=="Item" and int(reward.get("reward_id",0))>0 and int(reward.get("class_id",0))>0 and int(reward.get("amount",0))>0 and int(reward.get("bless",0)) in [1,2,3]

## What a clear pays: the rank 1 emblem and, once a week, the grade S box.
static func clear_rewards(raid: Dictionary) -> Array:
	return [_top(raid),raid.get("grade_box",{})].filter(_payable)

static func reward_key(raid: Dictionary) -> String:
	var top: Dictionary=_top(raid)
	return "" if top.is_empty() else _pending_key(raid,top)

static func _pending_key(raid: Dictionary, reward: Dictionary) -> String:
	return "%d/%d/%d/%d/%d" % [int(raid.id),int(reward.reward_id),int(reward.class_id),int(reward.amount),int(reward.bless)]

## Day number of the Monday whose raid week holds this time.
static func week_key(unix_time: int) -> int:
	var day: int=Clan.day_key(unix_time-WEEK_DELAY)
	return day-posmod(day+3,7) # day 0 (1970-01-01) is a Thursday

## The moment (unix time) the raid week after this one starts.
static func next_week_at(unix_time: int) -> int:
	return _week_at(week_key(unix_time)+7)

## The moment a raid week starts. A day number starts at 05:00 Korea time, 4
## hours before its UTC midnight.
static func _week_at(week: int) -> int:
	return week*86400-4*3600+WEEK_DELAY

## This account has cleared the raid in the current raid week.
func cleared_this_week(raid_id: int) -> bool:
	var shared: ACCOUNT=account()
	return shared!=null and shared.cleared(raid_id,week_key(now()))

## The original refusal, with the moment the raid opens again: the week after
## the clear, also when the clock was ahead at the clear.
func cleared_text(raid_id: int) -> String:
	var week: int=maxi(week_key(now()),int(account().weeks.get(str(raid_id),0)))
	var opens: Dictionary=Time.get_datetime_dict_from_unix_time(_week_at(week+7)+9*3600)
	return "%s · %d월 %d일(월) %02d:%02d 초기화" % [_error_text(15693,"이미 클리어한 레이드입니다. 다음 주에 다시 이용해주세요."),int(opens.month),int(opens.day),int(opens.hour),int(opens.minute)]

static func _error_text(id: int, fallback: String) -> String:
	var text: String=str(SOURCE.row("UIErrorTextData_Korean",id).get("Description","")).strip_edges()
	return text if not text.is_empty() else fallback

## This week's box of the raid is given or owed. raid.box_weeks keeps the week
## of the last box; a clock set back stays before it and gives no other.
func _box_taken(raid: Dictionary, at: int) -> bool:
	return int(record().get("box_weeks",{}).get(str(int(raid.id)),-1))>=week_key(at)

func _box_notice(raid: Dictionary, at: int) -> String:
	var box: Dictionary=raid.get("grade_box",{})
	if not _payable(box) or not _box_taken(raid,at):return ""
	if int(record().get("pending_rewards",{}).get(_pending_key(raid,box),0))>0:return "이번 주 S등급 보상은 수령 대기 중입니다"
	return "이번 주 S등급 보상은 이미 받았습니다"

func _pending_count(raid: Dictionary) -> int:
	var pending: Dictionary=record().get("pending_rewards",{})
	var count: int=0
	for reward: Dictionary in clear_rewards(raid):count+=int(pending.get(_pending_key(raid,reward),0))
	return count

func _stage_reward(raid_id: int, top: Dictionary) -> Dictionary:
	var w: Node=world()
	return _stage_over({"gold":int(w.gold),"inventory":w.inventory.duplicate(true),"item_instances":w.item_instances.duplicate(true)},raid_id,top)

func _stage_over(base: Dictionary, raid_id: int, top: Dictionary) -> Dictionary:
	return Clan._stage_item(world(),base,int(top.class_id),int(top.amount),int(top.bless),{"kind":"clan523_raid","raid_id":raid_id,"reward_id":int(top.reward_id)})

func claim_reward(raid_id: int) -> Dictionary:
	var c: Object=clan()
	var w: Node=world()
	var raid: Dictionary=raid_row(raid_id)
	var rewards: Array=clear_rewards(raid)
	if c==null or w==null or rewards.is_empty() or not c.has_clan() or not Clan.validate(c.state).is_empty():
		return {"ok":false,"reason":"혈맹 레이드 보상 정보 확인 필요"}
	# One item a claim: the first waiting reward that can be given now.
	var top: Dictionary={}
	var key: String=""
	var count: int=0
	var staged: Dictionary={"error":"대기 중인 보상이 없습니다"}
	for reward: Dictionary in rewards:
		var waiting: int=int(record().get("pending_rewards",{}).get(_pending_key(raid,reward),0))
		if waiting<1:continue
		top=reward;key=_pending_key(raid,reward);count=waiting
		staged=_stage_reward(raid_id,reward)
		if staged.get("ok",false):break
	if not staged.get("ok",false):return {"ok":false,"reason":str(staged.get("error","보상 지급 대기"))}
	var next: Dictionary=c.export_state()
	var pending: Dictionary=next.raid.pending_rewards
	if count==1:pending.erase(key)
	else:pending[key]=count-1
	if pending.is_empty():next.raid.erase("pending_rewards")
	var result: Dictionary=c._commit(w,next,staged.overrides,"혈맹 레이드 보상 · %s %d" % [str(top.name),int(top.amount)])
	if result.ok and w.hud!=null and w.hud.has_method("refresh_inventory"):w.hud.refresh_inventory(w.inventory)
	return result

func _finish(cleared: bool, why: String, completed_at: int = -1) -> Dictionary:
	var run: Dictionary = active()
	var raid: Dictionary = raid_row(int(run.get("id",0)))
	var c: Object = clan()
	var w: Node = world()
	if c == null or w == null or run.is_empty() or (cleared and raid.is_empty()): return {"ok":false}
	if completed_at<0:completed_at=now()
	var shared: ACCOUNT = account()
	var shared_before: Dictionary = shared.export_state() if shared != null else {}
	# Two raids of the account can only run at once in a save from before
	# 2026-12-25: the second clear of the week counts for nothing.
	if cleared and shared != null and shared.cleared(int(raid.id),week_key(completed_at)):
		cleared = false; why = _error_text(30898,"계정 내 해당 레이드의 클리어 기록이 있어 입장할 수 없습니다.")
	var next_record: Dictionary = record().duplicate(true)
	next_record.erase("active")
	var message: String
	var overrides: Dictionary = {}
	if cleared:
		var seconds: int = maxi(0, completed_at - int(run.started))
		var clears: Dictionary = next_record.get("clears", {})
		clears[str(int(raid.id))] = int(clears.get(str(int(raid.id)), 0)) + 1
		next_record.clears = clears
		var best: Dictionary = next_record.get("best", {})
		if not best.has(str(int(raid.id))) or seconds < int(best[str(int(raid.id))]): best[str(int(raid.id))] = seconds
		next_record.best = best
		message = "혈맹 레이드 '%s' 성공 · %s" % [str(raid.get("name","")), _clock_text(seconds)]
		for reward: Dictionary in clear_rewards(raid):
			if not reward.has("rank"):
				var notice: String = _box_notice(raid, completed_at)
				if not notice.is_empty():
					message += " · " + notice
					continue
				var weeks: Dictionary = next_record.get("box_weeks", {})
				weeks[str(int(raid.id))] = week_key(completed_at)
				next_record.box_weeks = weeks
			var staged: Dictionary = _stage_reward(int(raid.id),reward) if overrides.is_empty() else _stage_over(overrides,int(raid.id),reward)
			if staged.get("ok", false):
				overrides = staged.overrides
				message += " · %s %s %d" % ["1위 보상" if reward.has("rank") else "S등급 보상", str(reward.name), int(reward.amount)]
			else:
				var pending: Dictionary=next_record.get("pending_rewards",{})
				var key: String=_pending_key(raid,reward)
				pending[key]=int(pending.get(key,0))+1
				next_record.pending_rewards=pending
				message += " · %s 수령 대기 · 혈맹 레이드에서 다시 받기" % str(reward.name)
	else:
		message = "혈맹 레이드 '%s' 실패 · %s" % [str(raid.get("name","")), why]
	var previous: Dictionary = c.state.duplicate(true)
	c.state["raid"] = next_record
	if shared != null:
		shared.end(run)
		if cleared: shared.weeks[str(int(raid.id))] = week_key(completed_at)
	if w._save_game(true, overrides) != OK:
		c.state = previous
		if shared != null: shared.import_state(shared_before)
		_retry_run=active()
		if _retry_result.is_empty() and w.hud != null:w.hud.show_message("혈맹 레이드 결과 저장 실패 · 다시 시도합니다")
		_retry_result={"cleared":cleared,"why":why,"at":completed_at}
		return {"ok":false}
	_retry_run={}
	_retry_result={}
	if overrides.has("gold"): w.gold = int(overrides.gold)
	if overrides.has("inventory"): w.inventory = overrides.inventory
	if overrides.has("item_instances"): w.item_instances = overrides.item_instances
	if overrides.has("inventory") and w.hud != null and w.hud.has_method("refresh_inventory"): w.hud.refresh_inventory(w.inventory)
	service._note("clan", message)
	service._message(message)
	return {"ok":true,"reason":message}

static func _clock_text(seconds: int) -> String:
	return "%d분 %02d초" % [seconds / 60, seconds % 60]

## Gives up the running raid (keys are not returned, as in the original).
func abandon() -> Dictionary:
	if not _retry_result.is_empty() and is_same(_retry_run,active()):return {"ok":false,"reason":"레이드 결과 저장 중"}
	if active().is_empty(): return {"ok":false,"reason":"진행 중인 레이드가 없습니다"}
	_remove_boss()
	return _finish(false, "포기")

func _remove_boss() -> void:
	if is_instance_valid(boss):
		boss.queue_free()
	boss = null

func tick(delta: float) -> void:
	_clock -= delta
	if _clock > 0.0: return
	_clock = 1.0
	var run: Dictionary = active()
	if not _retry_result.is_empty():
		if is_same(run,_retry_run):
			_finish(bool(_retry_result.cleared),str(_retry_result.why),int(_retry_result.at))
			return
		_retry_result={}
		_retry_run={}
	if run.is_empty():
		if is_instance_valid(boss) and not boss.dead: _remove_boss()
		return
	if now() > int(run.deadline):
		_remove_boss()
		_finish(false, "제한 시간 초과")
		return
	# The boss is not saved: after a map change or a restart it returns at
	# full HP while the raid time lasts.
	if not boss_alive() and (boss == null or not is_instance_valid(boss) or boss.get_parent() == null) and service.hunting_field():
		var w: Node = world()
		if w != null and not w.field_map.is_safe(w.player.global_position) and spawn_boss():
			service.call_raid_helpers(int(definition().party) - 1, boss.global_position)

## The one-second status update reads no item receipts or offer lists.
func status() -> Dictionary:
	var run: Dictionary=active()
	var row: Dictionary=raid_row(int(run.get("id",0))) if not run.is_empty() else {}
	return {"active":run,"name":str(row.get("name","")),
		"remaining":maxi(0,int(run.get("deadline",0))-now()) if not run.is_empty() else 0,
		"boss_hp":boss.hp if boss_alive() else 0,"boss_max":boss.max_hp if boss_alive() else 0}

func snapshot() -> Dictionary:
	var data: Dictionary = definition()
	var rows: Array = []
	var w: Node = world()
	var c: Object = clan()
	var counts: Dictionary={}
	for raid: Dictionary in data.get("raids", []):
		var cost_id: int=int(raid.cost_item)
		if not counts.has(cost_id):counts[cost_id]=key_count(w,cost_id) if w!=null else 0
		var q: Dictionary = _quote(int(raid.id),counts) if c != null and c.has_clan() else {"ok":false,"reason":"혈맹이 없습니다"}
		rows.append({"id":int(raid.id),"name":str(raid.name),"grade":str(raid.grade),"min_level":int(raid.min_level),"cost":int(raid.cost),
			"cost_name":str(raid.cost_name),"have":int(counts[cost_id]),"pending":_pending_count(raid),"time_limit":int(raid.get("time_limit",0)),
			"boss_hp":int(raid.get("boss",{}).get("hp",0)),"rewards":raid.rewards,"grade_box":raid.get("grade_box",{}),"cleared":cleared_this_week(int(raid.id)),"box_notice":"" if cleared_this_week(int(raid.id)) else _box_notice(raid,now()),"held":str(raid.held),"ready":q.ok,"reason":str(q.get("reason","")),
			"clears":int(record().get("clears",{}).get(str(int(raid.id)),0)),"best":int(record().get("best",{}).get(str(int(raid.id)),-1))})
	var result: Dictionary=status()
	result.merge({"ok":data.get("ok",false),"problem":str(data.get("problem","")),"raids":rows})
	return result
