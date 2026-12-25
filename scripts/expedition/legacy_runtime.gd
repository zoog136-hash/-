extends RefCounted

## Bounded local execution, not a claim about the original server protocol.
## Legacy version1 save validation and shared source departure guards.
const KEY = "expedition523_local"
const SOURCE = preload("res://scripts/expedition/source_catalog.gd")
const CARDS = preload("res://scripts/card_draw_fusion.gd")
const MAX_INTEGER = 9007199254740000
const DECK_NAMES: Dictionary = {1:"변신",2:"마법인형",98:"성물"}
var world: Node
var state: Dictionary = fresh()
var namespace_present: bool = false
var save_blocked: bool = false
var fraction: float = 0.0
var busy: bool = false

static func fresh() -> Dictionary:
	return {"version": 1, "source_sha256": SOURCE.SOURCE_SHA256, "revision": 0, "jobs": [], "attempts": {}}

static func integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value))

func validate(value: Variant) -> String:
	if not value is Dictionary or not integer(value.get("version")) or value.get("version") != 1 or value.get("source_sha256") != SOURCE.SOURCE_SHA256:
		return "탐험 저장 형식·원본 버전 오류"
	if not integer(value.get("revision")) or value.revision < 0 or value.revision >= MAX_INTEGER or not value.get("jobs") is Array or not value.get("attempts") is Dictionary:
		return "탐험 저장 진행 형식 오류"
	if value.jobs.size() > 15:
		return "탐험 동시 기록 범위 오류"
	var seen := {}
	var cards := {}
	var spots := {}
	var counts := {}
	for job in value.jobs:
		if not job is Dictionary:
			return "탐험 기록 형식 오류"
		for field in ["id", "spot_id", "group_id", "deck_id", "cost", "duration", "remaining", "completion_reward_id"]:
			if not integer(job.get(field)) or job[field] < 0 or job[field] >= MAX_INTEGER:
				return "탐험 기록 정수 오류"
		if job.id < 1 or job.id > value.revision or job.spot_id < 1 or job.group_id < 1 or int(job.duration) != 28800 or job.remaining > job.duration or int(job.deck_id) not in [2, 98] or job.cost < 1 or job.completion_reward_id < 1:
			return "탐험 기록 범위 오류"
		if not job.get("identity") is String or not job.identity.begins_with("source:m508:%d:" % int(job.deck_id)) or job.get("status") not in ["running", "awaiting_outcome"]:
			return "탐험 카드·상태 오류"
		var parts: PackedStringArray = job.identity.split(":")
		if parts.size() != 4 or not parts[3].is_valid_int() or int(parts[3]) < 1 or str(int(parts[3])) != parts[3]:
			return "탐험 카드 ID 정규형 오류"
		if (job.status == "awaiting_outcome") != (job.remaining == 0):
			return "탐험 시간·상태 불일치"
		if seen.has(job.id) or cards.has(job.identity) or spots.has(job.spot_id):
			return "탐험 기록 중복"
		seen[job.id] = true
		cards[job.identity] = true
		spots[job.spot_id] = true
		var deck := str(int(job.deck_id))
		counts[deck] = int(counts.get(deck, 0)) + 1
	for deck in value.attempts:
		if deck not in ["2", "98"] or not integer(value.attempts[deck]) or value.attempts[deck] < int(counts.get(deck, 0)) or value.attempts[deck] > 15:
			return "탐험 횟수 기록 오류"
	for deck in counts:
		if int(counts[deck]) > 5 or not value.attempts.has(deck):
			return "탐험 동시·횟수 기록 오류"
	return ""

func check_load(data: Dictionary) -> String:
	return validate(data[KEY]) if data.has(KEY) else ""

func restore(data: Dictionary) -> void:
	namespace_present = data.has(KEY)
	state = data.get(KEY, fresh()).duplicate(true)
	save_blocked = false
	busy = false
	fraction = 0.0

func export_state() -> Dictionary:
	return state.duplicate(true)

func _fail(message: String) -> Dictionary:
	return {"ok": false, "error": message}

func _constant(catalog: RefCounted, name: String) -> int:
	for row: Dictionary in catalog.rows("ConstantData"):
		if row.Name == name:
			return int(row.Value)
	return 0

func reserved(identity: String) -> bool:
	for job: Dictionary in state.jobs:
		if identity in job.get("member_ids",[job.identity]): return true
	return false

func inspect_for_start(spot_id:int,identities:Array)->Dictionary:
	return world.inspect_expedition(spot_id,identities)

func assignment_problem(identities: Array) -> String:
	for equipped: Dictionary in world.equipped_catalog.values():
		if CARDS.card_id(equipped) in identities:
			return "현재 소환·장착 중인 카드는 출발할 수 없습니다."
	if str(world.option_awakening.progress.get("native_subslot_identity", "")) in identities:
		return "현재 추가 슬롯에 소환 중인 카드는 출발할 수 없습니다."
	for identity: Variant in identities:
		if reserved(str(identity)):return "이미 사용 중인 카드 또는 장소입니다"
	return ""

func prepare(spot_id: int, identities: Array, _buff_ids: Array = []) -> Dictionary:
	if world == null or busy or save_blocked or not validate(state).is_empty():
		return _fail("지금은 이용할 수 없습니다.")
	if not world.pending_map_save_record.is_empty():
		return _fail("진행 중인 저장 이전을 먼저 완료한 뒤 출발하세요")
	var catalog: RefCounted = world.get_expedition_catalog()
	if not catalog.ready():
		return _fail(catalog.error)
	var inspection: Dictionary = inspect_for_start(spot_id, identities)
	if not inspection.get("static_conditions_met", false):
		return _fail("%s 카드 %d장이 필요합니다 (스킬 각성 5레벨 이상, 장소 등급 조건)" % [DECK_NAMES.get(int(inspection.get("spot",{}).get("BuffCardDeckID",0)),""),int(inspection.get("spot",{}).get("CardCount",1))])
	var spot: Dictionary = inspection.spot
	if identities.size()!=int(spot.CardCount) or (int(spot.CardCount)==1 and int(spot.BuffCardDeckID) not in [2,98]) or (int(spot.CardCount)==4 and int(spot.BuffCardDeckID)!=1) or int(spot.CardCount) not in [1,4]:
		return _fail("이 장소에 필요한 카드의 종류와 수를 확인하세요")
	var assignment := assignment_problem(identities)
	if not assignment.is_empty(): return _fail(assignment)
	if int(spot.ServerLimitsetID)!=0: return _fail("지금은 이용할 수 없는 장소입니다")
	for selected:Dictionary in inspection.cards:
		var card:Dictionary=catalog.record("BuffCard",int(selected.source_id))
		if int(card.ServerLimitSetID)!=0 or int(card.StartDateTimeID)!=0 or int(card.EndDateTimeID)!=0:return _fail("보낼 수 없는 카드입니다")
	if int(spot.ExpeditionCostCurrencyID) != 1 or int(spot.ExpeditionCost) < 1 or int(spot.TimeLimitSecond) != 28800:
		return _fail("지금은 이용할 수 없는 장소입니다")
	if inspection.completion.size() != 1 or int(inspection.completion[0].reward.get("RewardTypeID", 0)) != 2:
		return _fail("지금은 이용할 수 없는 장소입니다")
	var deck := str(int(spot.BuffCardDeckID))
	var prefix:String={1:"Polymorph",2:"MagicDoll",98:"HolyStuff"}.get(int(spot.BuffCardDeckID),"")
	var concurrent := _constant(catalog, prefix+"ExpeditionMaxCount")
	var limit := _constant(catalog, prefix+"ExpeditionDailyLimit")
	if concurrent != 5 or limit != 15:
		return _fail("지금은 이용할 수 없는 장소입니다")
	var count := 0
	for job: Dictionary in state.jobs:
		if int(job.spot_id) == spot_id:
			return _fail("이미 사용 중인 카드 또는 장소입니다")
		if str(int(job.deck_id)) == deck: count += 1
	if count >= concurrent:
		return _fail("%s 카드는 동시에 5곳까지 보낼 수 있습니다 (보상을 받지 않은 곳 포함)" % DECK_NAMES[int(spot.BuffCardDeckID)])
	if attempts_used(deck) >= limit:
		return _fail("%s 카드는 오늘 더 보낼 수 없습니다 (하루 15회)" % DECK_NAMES[int(spot.BuffCardDeckID)])
	if int(world.gold) < int(spot.ExpeditionCost):
		return _fail("아데나가 부족합니다")
	return {"ok": true, "inspection": inspection, "cost": int(spot.ExpeditionCost), "identity": str(inspection.get("representative_identity",identities[0])), "deck": deck}

func _backup_before_first_start() -> bool:
	if namespace_present:
		return true
	var path: String = world.save_path()
	if not FileAccess.file_exists(path):
		return true
	var sha := FileAccess.get_sha256(path)
	var backup := path+".pre-expedition523-"+sha
	if not FileAccess.file_exists(backup) and DirAccess.copy_absolute(path, backup) != OK:
		return false
	return FileAccess.get_sha256(backup) == sha

func jobs_view() -> Array:
	return state.jobs.duplicate(true)

func attempts_used(deck: String) -> int:
	return int(state.attempts.get(deck, 0))
