extends RefCounted
class_name TwilightCardDrawFusion

# TWILIGHT's user-selected, locally configured rules. All values are on a
# 10,000-point scale so grades are never reweighted by the card population.
const CATEGORIES: Array[String] = ["변신", "마법인형", "성물"]
const GRADES: Array[String] = ["일반", "고급", "희귀", "영웅", "전설", "신화", "유일"]
const CONFIRM_GRADES: Array[String] = ["영웅", "전설", "신화", "유일"]
const DRAW_ORDER: Array[String] = ["고급", "희귀", "영웅", "전설"]
const DRAW_WEIGHTS: Dictionary = {"고급": 9359, "희귀": 550, "영웅": 90, "전설": 1}
const FUSION_NEXT: Dictionary = {
	"일반": "고급", "고급": "희귀", "희귀": "영웅",
	"영웅": "전설", "전설": "신화", "신화": "유일"
}
const FUSION_WEIGHTS: Dictionary = {
	"일반": 3500, "고급": 1700, "희귀": 1200,
	"영웅": 1100, "전설": 1100, "신화": 10000
}
const FUSION_MATERIALS: Dictionary = {
	"일반": 4, "고급": 4, "희귀": 4,
	"영웅": 4, "전설": 2, "신화": 4
}
# BuffCardRuleMergeView decks 1/2/98, grades 3/4/5: RewardFailPoint 20,
# OnFailReward true. Grades 1/2/32 have no fail reward in the original.
const PITY_LIMIT: int = 20
const ORIGINAL_POINT_GRADES: Array[String] = ["희귀", "영웅", "전설"]
const PACK_SIZE: int = 11

var preserved_unmapped_collection: Dictionary = {}
var source_merge_blocked: Dictionary = {}
## Quest-issued card rows only: quest_reserved_spare() reads them to hold
## those spare copies back from material use. Other grants keep no history
## (user decision 2026-12-08, "기록 다 삭제"); ownership is `owned`/`spare` and
## each grant path guards its own duplicate payout.
var source_card_receipts: Array = []
const KEPT_RECEIPT_ORIGIN := "quest_current523"
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var pools: Dictionary = {} # category -> grade -> [{id, record}, ...]
var known_ids: Dictionary = {} # category -> id -> grade
var owned: Dictionary = {} # category -> id -> true (permanently unlocked)
# Positive provenance only: no backfill from owned, spares or older receipts.
var pending_acquisition_confirmation: Dictionary = {} # category -> id -> true
var spare: Dictionary = {} # category -> id -> duplicate count (consumable)
var pity: Dictionary = {} # category -> source grade -> accumulated failure points
## Persist the lanes that have used complete source rules. Without the pack,
## a previously activated lane may not fall into the legacy auto reward.
var original_point_lanes: Dictionary = {} # category -> source grade -> true

func _init() -> void:
	rng.randomize()

static func card_id(record: Dictionary) -> String:
	var source_id: String = str(record.get("sourceId", "")).strip_edges()
	if not source_id.is_empty():
		return "source:" + source_id
	var name_value: String = str(record.get("name", "")).strip_edges()
	if name_value.is_empty():
		return ""
	# Older records lacking sourceId use a deterministic, namespaced fallback.
	return "fallback:" + str(record.get("grade", "")) + ":" + name_value + ":" + str(record.get("type", ""))

## [list, length] of each card list the engine was configured from.
var _configured_lists: Array = []

static func same_lists(before: Array, now: Array) -> bool:
	if before.size() != now.size() or before.is_empty(): return false
	for at: int in before.size():
		if not is_same(before[at][0], now[at][0]) or before[at][1] != now[at][1]: return false
	return true

static func _card_lists(catalog: Dictionary) -> Array:
	var lists: Array = []
	for category: String in CATEGORIES:
		var list: Variant = catalog.get(category, [])
		lists.append([list, list.size() if list is Array else 0])
	return lists

## Configures a scratch engine for the same catalog as `live` without walking
## thousands of cards again: the grade pools and known ids are only read after
## configure(). Anything else is configured in full.
func configure_like(live: Variant, catalog: Dictionary) -> void:
	if not live is Object or live.get_script() != get_script() or not same_lists(live._configured_lists, _card_lists(catalog)):
		configure(catalog)
		return
	configure({})
	pools = live.pools
	known_ids = live.known_ids
	source_merge_blocked = live.source_merge_blocked
	_configured_lists = live._configured_lists

func configure(catalog: Dictionary) -> void:
	_configured_lists = _card_lists(catalog)
	source_card_receipts.clear()
	pending_acquisition_confirmation.clear()
	preserved_unmapped_collection.clear()
	# New tables: a scratch engine may still share the former ones.
	source_merge_blocked = {}
	pools = {}
	known_ids = {}
	owned.clear()
	spare.clear()
	pity.clear()
	original_point_lanes.clear()
	for category: String in CATEGORIES:
		var grade_pools: Dictionary = {}
		for grade: String in GRADES:
			grade_pools[grade] = []
		var identities: Dictionary = {}
		var raw_category: Variant = catalog.get(category, [])
		if raw_category is Array:
			for raw: Variant in raw_category as Array:
				if not (raw is Dictionary):
					continue
				var record: Dictionary = raw as Dictionary
				var grade: String = str(record.get("grade", ""))
				var identity: String = card_id(record)
				if identity.is_empty() or identities.has(identity):
					continue
				identities[identity] = grade
				if bool(record.get("source_merge_out_disabled", false)): source_merge_blocked[category + ":" + identity] = true
				# Register new source identities without guessing original gacha pools.
				if bool(record.get("source_draw_pool_pending",false)):continue
				# Source special/event definitions remain addressable without inventing fusion tiers.
				if not GRADES.has(grade): continue
				var grade_cards: Array = grade_pools[grade] as Array
				grade_cards.append({"id": identity, "record": record})
		pools[category] = grade_pools
		known_ids[category] = identities
		owned[category] = {}
		spare[category] = {}
		pity[category] = {"희귀": 0, "영웅": 0}

# Debug-playtest seeding: the canonical catalog is the source of truth, not
# a hand-maintained list. Existing duplicates are never reduced or compounded.
# The world only calls this in the isolated, explicitly gated playtest save.
func grant_full_collection_for_playtest(minimum_spare: int = 10) -> Dictionary:
	var guaranteed_spare: int = clampi(minimum_spare, 0, 1000000)
	var category_counts: Dictionary = {}
	for category: String in CATEGORIES:
		var unlocked: Dictionary = owned[category] as Dictionary
		var duplicates: Dictionary = spare[category] as Dictionary
		var identities: Dictionary = known_ids[category] as Dictionary
		for identity: String in identities:
			unlocked[identity] = true
			if guaranteed_spare > 0:
				duplicates[identity] = maxi(guaranteed_spare, int(duplicates.get(identity, 0)))
		category_counts[category] = identities.size()
	return category_counts

func can_draw(category: String) -> bool:
	if not CATEGORIES.has(category):
		return false
	var grade_pools: Dictionary = pools.get(category, {}) as Dictionary
	for grade: String in DRAW_ORDER:
		var cards: Array = grade_pools.get(grade, []) as Array
		if cards.is_empty():
			return false # Never silently redistribute an unavailable rarity.
	return true

func _roll_draw_grade() -> String:
	var roll: int = rng.randi_range(0, 9999)
	var upper: int = 0
	for grade: String in DRAW_ORDER:
		upper += int(DRAW_WEIGHTS[grade])
		if roll < upper:
			return grade
	return "" # The weights must total 10,000; a bad table fails closed.

func _sample_card(category: String, grade: String) -> Dictionary:
	var grade_pools: Dictionary = pools.get(category, {}) as Dictionary
	var cards: Array = grade_pools.get(grade, []) as Array
	if cards.is_empty():
		return {}
	return cards[rng.randi_range(0, cards.size() - 1)] as Dictionary

func _receive(category: String, entry: Dictionary, track_confirmation: bool = true) -> Dictionary:
	var identity: String = str(entry.get("id", ""))
	var record: Dictionary = entry.get("record", {}) as Dictionary
	var unlocked: Dictionary = owned[category] as Dictionary
	var extras: Dictionary = spare[category] as Dictionary
	var is_new: bool = not unlocked.has(identity)
	if is_new:
		unlocked[identity] = true
		if track_confirmation:
			mark_acquisition_confirmation(pending_acquisition_confirmation,category,identity,str(known_ids.get(category,{}).get(identity,"")),int(record.get("source_card_id",0)))
	else:
		extras[identity] = int(extras.get(identity, 0)) + 1
	return {
		"id": identity, "name": str(record.get("name", "")),
		"grade": str(record.get("grade", "")), "new": is_new
	}

func receive_source_card(category:String,record:Dictionary,receipt:Dictionary)->Dictionary:
	var identity:String=card_id(record)
	if not CATEGORIES.has(category) or record.get("source") not in ["lineagem_base508","lineagem_patch523"] or int(receipt.get("card_id",-1))!=int(record.get("source_card_id",-2)) or str(known_ids.get(category,{}).get(identity,""))!=str(record.get("grade","")):
		return {"ok":false,"error":"지급할 원본 카드 ID가 등록되지 않았습니다"}
	if int(spare.get(category,{}).get(identity,0))>=1000000:return {"ok":false,"error":"중복 카드 저장 한도"}
	var track_confirmation: bool = not bool(receipt.get("cannot_swap", false)) and not bool(receipt.get("buff_card_cannot_swap", false)) and receipt.get("approximation") != "TWILIGHT_BAG_TEST_CARD_REWARD"
	var result:Dictionary=_receive(category,{"id":identity,"record":record},track_confirmation)
	if receipt.get("origin")==KEPT_RECEIPT_ORIGIN:
		var proof:Dictionary=receipt.duplicate(true);proof.category=category;proof.identity=identity
		source_card_receipts.append(proof)
	return {"ok":true,"category":category,"results":[result]}

## A normal draw mutates only this deck's ownership, duplicate counts and
## positive confirmation IDs. The durable save still exports the whole state;
## the rollback point does not copy receipts, pity or unaffected decks.
func draw_checkpoint(category: String) -> Dictionary:
	var had_confirmation: bool = pending_acquisition_confirmation.has(category)
	return {"owned":owned[category].duplicate(), "spare":spare[category].duplicate(),
		"had_confirmation":had_confirmation,
		"confirmation":pending_acquisition_confirmation[category].duplicate() if had_confirmation else {},
		"rng":rng.state}

func restore_draw_checkpoint(category: String, checkpoint: Dictionary) -> void:
	owned[category] = checkpoint.owned
	spare[category] = checkpoint.spare
	if checkpoint.had_confirmation:
		pending_acquisition_confirmation[category] = checkpoint.confirmation
	else:
		pending_acquisition_confirmation.erase(category)
	rng.state = checkpoint.rng

func draw_pack(category: String) -> Dictionary:
	return draw_cards(category, PACK_SIZE)

func draw_cards(category: String, count: int) -> Dictionary:
	# Valid counts are exactly the supported ticket sizes; validation precedes mutation.
	if count != 1 and count != PACK_SIZE:
		return {"ok": false, "error": "지원하지 않는 뽑기권 수량"}
	if not can_draw(category):
		return {"ok": false, "error": "추첨할 등급 카드가 부족합니다"}
	var results: Array = []
	for _index: int in range(count):
		var grade: String = _roll_draw_grade()
		var card: Dictionary = _sample_card(category, grade)
		if card.is_empty():
			return {"ok": false, "error": "등급 카드 추첨 실패"}
		results.append(_receive(category, card))
	return {"ok": true, "category": category, "results": results}

# Total displayed copies include the permanently unlocked card as well as
# spendable duplicates. Exported owned/spare schema is unchanged.
func total_count(category: String, identity: String) -> int:
	if not CATEGORIES.has(category):
		return 0
	if not (known_ids.get(category, {}) as Dictionary).has(identity):
		return 0
	var permanent: Dictionary = owned.get(category, {}) as Dictionary
	var duplicates: Dictionary = spare.get(category, {}) as Dictionary
	return (1 if permanent.has(identity) else 0) + maxi(0, int(duplicates.get(identity, 0)))

func category_totals(category: String) -> Dictionary:
	if not CATEGORIES.has(category):
		return {"unique": 0, "total": 0, "spare": 0}
	var permanent: Dictionary = owned.get(category, {}) as Dictionary
	var duplicates: Dictionary = spare.get(category, {}) as Dictionary
	var duplicate_count: int = 0
	for identity: String in permanent:
		duplicate_count += maxi(0, int(duplicates.get(identity, 0)))
	return {"unique": permanent.size(), "total": permanent.size() + duplicate_count, "spare": duplicate_count}

func spare_count(category: String, grade: String) -> int:
	if not CATEGORIES.has(category) or not GRADES.has(grade):
		return 0
	var identities: Dictionary = known_ids[category] as Dictionary
	var extras: Dictionary = spare[category] as Dictionary
	var count: int = 0
	for identity: String in identities:
		if str(identities[identity]) == grade and not source_merge_blocked.has(category + ":" + identity):
			count += maxi(0, int(extras.get(identity, 0)))
	return count

func original_points_active(category:String,grade:String)->bool:
	return original_point_lanes.get(category,{}).get(grade,false)==true

func credit_original_points(category:String,grade:String)->bool:
	if not CATEGORIES.has(category) or not ORIGINAL_POINT_GRADES.has(grade):return false
	var counter:Dictionary=pity[category]
	var count:int=int(counter.get(grade,0))
	if count<0 or count==0x7fffffffffffffff:return false
	if not original_point_lanes.has(category):original_point_lanes[category]={}
	original_point_lanes[category][grade]=true
	counter[grade]=count+1
	return true

func can_claim_original_points(category:String,grade:String)->bool:
	return original_points_active(category,grade) and int(pity.get(category,{}).get(grade,0))>=PITY_LIMIT

func claim_original_points(category:String,grade:String)->bool:
	if not can_claim_original_points(category,grade):return false
	pity[category][grade]-=PITY_LIMIT
	return true

func _valid_fusion_selection(category: String, grade: String, material_ids: Array[String], required: int) -> bool:
	if material_ids.size() != required or not CATEGORIES.has(category): return false
	var eligible: Dictionary = {}
	for card: Dictionary in pools[category].get(grade, []):
		if not source_merge_blocked.has(category + ":" + str(card.id)): eligible[card.id] = true
	var used: Dictionary = {}
	for identity: String in material_ids:
		if not eligible.has(identity) or owned[category].get(identity, false) != true: return false
		used[identity] = int(used.get(identity, 0)) + 1
		if int(used[identity]) > int(spare[category].get(identity, 0)): return false
	return true

## A failed fusion of an original fail-point grade always earns one original
## point; the reward itself is only paid by claim_source_fusion_reward from the
## verified original purchase lane. `_original_points` is kept for callers.
func fuse(category: String, grade: String, _original_points:bool=false, selection: Array[String]=[]) -> Dictionary:
	if not CATEGORIES.has(category) or not FUSION_NEXT.has(grade):
		return {"ok": false, "error": "지원하지 않는 합성입니다"}
	var target_grade: String = str(FUSION_NEXT[grade])
	var grade_pools: Dictionary = pools[category] as Dictionary
	if (grade_pools.get(grade, []) as Array).is_empty() or (grade_pools.get(target_grade, []) as Array).is_empty():
		return {"ok": false, "error": "합성 재료 또는 결과 등급 카드가 없습니다"}
	var required: int = int(FUSION_MATERIALS[grade])
	var material_ids: Array[String] = selection.duplicate()
	var extras: Dictionary = spare[category] as Dictionary
	if selection.is_empty():
		for raw_card: Dictionary in grade_pools[grade]:
			var identity: String = str(raw_card.id)
			if source_merge_blocked.has(category + ":" + identity): continue
			var available: int = maxi(0, int(extras.get(identity, 0)))
			for _count: int in range(mini(available, required - material_ids.size())):
				material_ids.append(identity)
			if material_ids.size() >= required: break
	elif not _valid_fusion_selection(category, grade, selection, required):
		return {"ok":false,"error":"등록한 중복 카드의 종류 또는 수량이 변경되었습니다"}
	if material_ids.size() < required:
		return {"ok": false, "error": "%s 중복 카드 %d장이 필요합니다" % [grade, required]}
	var success: bool = rng.randi_range(0, 9999) < int(FUSION_WEIGHTS[grade])
	var outcome_grade: String = target_grade if success else grade
	var selected: Dictionary = _sample_card(category, outcome_grade)
	if selected.is_empty():
		return {"ok": false, "error": "합성 결과를 추첨할 수 없습니다"}
	# All validation and randomness have completed before materials are spent.
	for identity: String in material_ids:
		var remaining: int = int(extras.get(identity, 0)) - 1
		if remaining <= 0:
			extras.erase(identity)
		else:
			extras[identity] = remaining
	var awarded: Dictionary = _receive(category, selected)
	var bonus: Dictionary = {}
	var counter: Dictionary = pity[category] as Dictionary
	if not success and ORIGINAL_POINT_GRADES.has(grade):
		credit_original_points(category,grade)
	return {
		"ok": true, "category": category, "from_grade": grade,
		"to_grade": outcome_grade, "success": success, "consumed": required,
		"result": awarded, "pity_reward": bonus,
		"pity_progress": int(counter.get(grade, 0))
	}

const MAX_FUSION_BATCH: int = 10

## How many fusions of `grade` the current duplicates can pay for (capped at 10).
func fusion_batch_limit(category: String, grade: String) -> int:
	if not CATEGORIES.has(category) or not FUSION_MATERIALS.has(grade):
		return 0
	var required: int = int(FUSION_MATERIALS[grade])
	if required <= 0:
		return 0
	return mini(MAX_FUSION_BATCH, spare_count(category, grade) / required)

## Runs up to `times` independent fusions (max 10), like a multi-card draw.
## Every fusion uses the same validated single-fusion path. It stops early
## when the duplicates run out; it fails only if not even one fusion ran.
func fuse_many(category: String, grade: String, times: int, original_points:bool=false, selection: Array[String]=[]) -> Dictionary:
	var wanted: int = clampi(times, 1, MAX_FUSION_BATCH)
	var required: int = int(FUSION_MATERIALS.get(grade, 0))
	if not selection.is_empty() and (required <= 0 or not _valid_fusion_selection(category, grade, selection, required * wanted)):
		return {"ok":false,"error":"등록한 중복 카드의 종류 또는 수량이 변경되었습니다"}
	var results: Array = []
	var successes: int = 0
	var consumed: int = 0
	var last: Dictionary = {}
	for attempt: int in range(wanted):
		var material_ids: Array[String] = selection.slice(attempt * required, (attempt+1) * required)
		var single: Dictionary = fuse(category, grade, original_points, material_ids)
		if not bool(single.get("ok", false)):
			if results.is_empty():
				return single
			break
		last = single
		consumed += int(single.get("consumed", 0))
		var succeeded: bool = bool(single.get("success", false))
		if succeeded:
			successes += 1
		var awarded: Dictionary = (single.get("result", {}) as Dictionary).duplicate(true)
		awarded["fusion_success"] = succeeded
		results.append(awarded)
		var bonus: Dictionary = single.get("pity_reward", {}) as Dictionary
		if not bonus.is_empty():
			var extra: Dictionary = bonus.duplicate(true)
			extra["pity_reward"] = true
			extra["fusion_success"] = true
			results.append(extra)
	return {
		"ok": true, "category": category, "from_grade": grade,
		"to_grade": str(FUSION_NEXT.get(grade, grade)), "batch": true,
		"attempts": results.filter(func(entry: Dictionary) -> bool: return not bool(entry.get("pity_reward", false))).size(),
		"success": successes > 0, "success_count": successes, "consumed": consumed,
		"results": results, "result": last.get("result", {}), "pity_reward": {},
		"pity_progress": int(last.get("pity_progress", 0))
	}

# Some native reward owners mutate a detached save payload rather than this
# instance. They call the same marker helper only in their fresh-unlock branch.
static func mark_acquisition_confirmation(markers: Dictionary, category: String, identity: String, grade: String, source_card_id: int) -> void:
	if source_card_id <= 0 or not CATEGORIES.has(category) or identity.is_empty() or not CONFIRM_GRADES.has(grade): return
	if not markers.has(category): markers[category] = {}
	markers[category][identity] = true

func clear_acquisition_confirmation(category: String, identity: String) -> void:
	if not pending_acquisition_confirmation.has(category): return
	pending_acquisition_confirmation[category].erase(identity)
	if pending_acquisition_confirmation[category].is_empty(): pending_acquisition_confirmation.erase(category)

func export_state() -> Dictionary:
	var result:Dictionary={
		"version": 1,
		"source_card_receipts":source_card_receipts.duplicate(true),
		"owned": owned.duplicate(true),
		"pending_acquisition_confirmation": pending_acquisition_confirmation.duplicate(true),
		"spare": spare.duplicate(true),
		"pity": pity.duplicate(true),
		"preserved_unmapped_collection": preserved_unmapped_collection.duplicate(true)
	}
	if not original_point_lanes.is_empty():result["source_fusion_point_lanes"]=original_point_lanes.duplicate(true)
	return result

func import_state(input: Variant) -> void:
	source_card_receipts.clear()
	original_point_lanes.clear()
	pending_acquisition_confirmation.clear()
	for category: String in CATEGORIES:
		owned[category] = {}
		spare[category] = {}
		pity[category] = {"희귀": 0, "영웅": 0}
	if not (input is Dictionary):
		return
	var state: Dictionary = input as Dictionary
	if state.get("source_card_receipts",[]) is Array:
		for receipt:Variant in state.get("source_card_receipts",[]):
			if not receipt is Dictionary or receipt.get("origin")!=KEPT_RECEIPT_ORIGIN:continue
			var kept:Dictionary=receipt.duplicate(true)
			for field:String in ["item_class_id","card_id","bless","enchant"]:
				if kept.has(field):kept[field]=int(kept[field])
			source_card_receipts.append(kept)
	preserved_unmapped_collection = state.get("preserved_unmapped_collection", {}).duplicate(true)
	var raw_owned: Variant = state.get("owned", {})
	var raw_spare: Variant = state.get("spare", {})
	var raw_pity: Variant = state.get("pity", {})
	var raw_points:Variant=state.get("source_fusion_point_lanes",{})
	if not (raw_owned is Dictionary) or not (raw_spare is Dictionary) or not (raw_pity is Dictionary):
		return
	for category: String in CATEGORIES:
		var saved_owned: Variant = (raw_owned as Dictionary).get(category, {})
		var saved_spare: Variant = (raw_spare as Dictionary).get(category, {})
		var saved_pity: Variant = (raw_pity as Dictionary).get(category, {})
		var unlocked: Dictionary = owned[category] as Dictionary
		var extras: Dictionary = spare[category] as Dictionary
		var known: Dictionary = known_ids[category] as Dictionary
		var preserved: Dictionary = preserved_unmapped_collection.get(category, {"owned":{},"spare":{}})
		for field: String in ["owned", "spare"]:
			var values: Variant = saved_owned if field == "owned" else saved_spare
			if values is Dictionary:
				for identity: String in values:
					if not known.has(identity): preserved[field][identity] = values[identity]
		if not preserved.owned.is_empty() or not preserved.spare.is_empty(): preserved_unmapped_collection[category] = preserved
		if saved_owned is Dictionary:
			for identity: String in known:
				if (saved_owned as Dictionary).get(identity, false) == true:
					unlocked[identity] = true
		if saved_spare is Dictionary:
			for identity: String in unlocked:
				var count: int = clampi(int((saved_spare as Dictionary).get(identity, 0)), 0, 1000000)
				if count > 0:
					extras[identity] = count
		# Restore explicitly preserved new IDs when their optional source pack returns.
		for identity:String in known:
			if not identity.begins_with("source:m523:") or not preserved.owned.get(identity,false):continue
			if not saved_owned is Dictionary or not saved_owned.has(identity):unlocked[identity]=true;extras[identity]=clampi(int(preserved.spare.get(identity,0)),0,1000000)
			preserved.owned.erase(identity);preserved.spare.erase(identity)
		if preserved.owned.is_empty() and preserved.spare.is_empty():preserved_unmapped_collection.erase(category)
		if saved_pity is Dictionary:
			var counter: Dictionary = pity[category] as Dictionary
			var activated:Variant=raw_points.get(category,{}) if raw_points is Dictionary else {}
			for grade:String in ORIGINAL_POINT_GRADES:
				var original:bool=activated is Dictionary and activated.get(grade,false)==true
				if original:
					if not original_point_lanes.has(category):original_point_lanes[category]={}
					original_point_lanes[category][grade]=true
					counter[grade]=maxi(0,int(saved_pity.get(grade,0)))
				elif saved_pity.has(grade):
					# Older local counts are kept below one reward; the next
					# failure activates the original lane.
					counter[grade]=clampi(int(saved_pity.get(grade,0)),0,PITY_LIMIT-1)

	# A temporarily absent optional catalog must not erase a genuine marker.
	var saved_pending: Variant = state.get("pending_acquisition_confirmation", {})
	if saved_pending is Dictionary:
		for category: String in CATEGORIES:
			var markers: Variant = saved_pending.get(category, {})
			if not markers is Dictionary: continue
			var preserved_owned: Dictionary = preserved_unmapped_collection.get(category, {}).get("owned", {})
			for identity: Variant in markers:
				if not identity is String or identity.is_empty() or markers[identity] != true: continue
				var grade: String = str(known_ids[category].get(identity, ""))
				if (owned[category].get(identity, false) == true and CONFIRM_GRADES.has(grade)) or (not known_ids[category].has(identity) and preserved_owned.get(identity, false) == true):
					if not pending_acquisition_confirmation.has(category): pending_acquisition_confirmation[category] = {}
					pending_acquisition_confirmation[category][identity] = true

## Receipt rows an older save holds that this version no longer keeps
## (world takes one save backup before the first load drops them).
static func dropped_receipts(state: Variant)->int:
	if not state is Dictionary or not state.get("source_card_receipts") is Array:return 0
	return state.source_card_receipts.filter(func(row:Variant)->bool:return not row is Dictionary or row.get("origin")!=KEPT_RECEIPT_ORIGIN).size()

## Preserve only newly quest-issued restricted spare copies against outgoing
## material actions whose source permission is unverified. Prior spares remain
## usable. Native global NoMerge continues to be enforced by existing fusion.
static func quest_reserved_spare(state: Dictionary,category: String,identity: String)->int:
	var total: int=0;var seen: Dictionary={}
	var receipts: Variant=state.get("source_card_receipts",[])
	if not receipts is Array:return 1000000
	for value: Variant in receipts:
		if not value is Dictionary:continue
		var row: Dictionary=value
		if row.get("origin")!="quest_current523" or row.get("category")!=category or row.get("identity")!=identity or row.get("source_sha256")!="d5192c3c735ff95c6b181bf2d4d77448d8b562fdb28dbd43f897fa4eae1f4832" or row.get("item_pack_sha256")!="9cff91f07850257accd3886b5696fd341c4f8e0cd73a2d632a076749c2d5c299":continue
		var token: String=str(row.get("quest_use_token",""))
		if token.length()!=64 or seen.has(token) or row.get("quest_option_feed_hold")!=1:continue
		if row.get("quest_option_feed_policy")!="TWILIGHT_host_hold_until_option_owner_verified":continue
		seen[token]=true;total+=1
	return total
static func outgoing_material_spare(state: Dictionary,category: String,identity: String)->int:
	var categories: Variant=state.get("spare",{})
	if not categories is Dictionary:return 0
	var counts: Variant=categories.get(category,{})
	if not counts is Dictionary:return 0
	return maxi(0,int(counts.get(identity,0))-quest_reserved_spare(state,category,identity))
