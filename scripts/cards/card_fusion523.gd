extends "res://scripts/card_draw_fusion.gd"
## The world's card engine: ownership, packs and saves are the base class; the
## result pool and the material of a fusion follow the original 523 rows here.
## - BuffCard.IsNoMergeOut (record "source_merge_out_disabled") is the exact
##   opposite of BuffCardSourceView.IsMergeOut on every 변신, 마법인형 and 성물
##   card: such a card does not come OUT of a fusion, on success or on failure.
## - No original table or text bars a card as material, so every spare copy is
##   material. A copy held for a quest (quest_reserved_spare) stays held.
## Packs draw from `pools` as before. Chances, material counts, the even draw
## inside a grade and the fail points are the base class's.
## A file of its own: startup bakes on the phone hash card_draw_fusion.gd.

## category -> grade -> [{id, record}, ...]: what a fusion can give.
var fusion_pools: Dictionary = {}
var _fusing: bool = false

## A card that waits for its pack pool (source_draw_pool_pending) comes out of a
## fusion only when its original row says so.
static func fusion_result(record: Dictionary) -> bool:
	return record.get("source_merge_out_disabled", record.get("source_draw_pool_pending", false)) != true

func configure(catalog: Dictionary) -> void:
	super.configure(catalog)
	fusion_pools = {}
	for category: String in CATEGORIES:
		var grade_pools: Dictionary = {}
		for grade: String in GRADES: grade_pools[grade] = []
		var seen: Dictionary = {}
		var cards: Variant = catalog.get(category, [])
		if cards is Array:
			for record: Variant in cards:
				if not record is Dictionary: continue
				var identity: String = card_id(record)
				if identity.is_empty() or seen.has(identity): continue
				seen[identity] = true
				if grade_pools.has(record.get("grade")) and fusion_result(record): grade_pools[record.grade].append({"id":identity, "record":record})
		fusion_pools[category] = grade_pools

func configure_like(live: Variant, catalog: Dictionary) -> void:
	super.configure_like(live, catalog)
	if live is Object and live.get_script() == get_script() and is_same(pools, live.pools): fusion_pools = live.fusion_pools

func fusion_pool(category: String, grade: String) -> Array:
	return fusion_pools.get(category, {}).get(grade, [])

## identity -> the spare copies of `category` that a fusion may spend.
static func free_spares(spares: Dictionary, receipts: Array, category: String) -> Dictionary:
	var result: Dictionary = {}
	var held: Dictionary = {"source_card_receipts":receipts}
	for identity: String in spares:
		var count: int = int(spares[identity])
		if count > 0 and not receipts.is_empty(): count -= quest_reserved_spare(held, category, identity)
		if count > 0: result[identity] = count
	return result

## The material of `grade` in catalog order: identity -> copies.
func _materials(category: String, grade: String) -> Dictionary:
	var result: Dictionary = {}
	var free: Dictionary = free_spares(spare[category], source_card_receipts, category)
	if free.is_empty(): return result
	var known: Dictionary = known_ids[category]
	for identity: String in known:
		if known[identity] == grade and free.has(identity) and owned[category].get(identity, false) == true: result[identity] = free[identity]
	return result

func spare_count(category: String, grade: String) -> int:
	if not CATEGORIES.has(category) or not GRADES.has(grade): return 0
	var total: int = 0
	for count: int in _materials(category, grade).values(): total += count
	return total

func _valid_fusion_selection(category: String, grade: String, material_ids: Array[String], required: int) -> bool:
	if material_ids.size() != required or not CATEGORIES.has(category): return false
	var left: Dictionary = _materials(category, grade)
	for identity: String in material_ids:
		left[identity] = int(left.get(identity, 0)) - 1
		if left[identity] < 0: return false
	return true

func _sample_card(category: String, grade: String) -> Dictionary:
	if not _fusing: return super._sample_card(category, grade)
	var cards: Array = fusion_pool(category, grade)
	return cards[rng.randi_range(0, cards.size() - 1)] if not cards.is_empty() else {}

func fuse(category: String, grade: String, original_points: bool = false, selection: Array[String] = []) -> Dictionary:
	if not CATEGORIES.has(category) or not FUSION_NEXT.has(grade): return super.fuse(category, grade, original_points, selection)
	if fusion_pool(category, grade).is_empty() or fusion_pool(category, FUSION_NEXT[grade]).is_empty():
		return {"ok":false, "error":"합성 재료 또는 결과 등급 카드가 없습니다"}
	var chosen: Array[String] = selection.duplicate()
	var required: int = int(FUSION_MATERIALS[grade])
	if selection.is_empty():
		var copies: Dictionary = _materials(category, grade)
		for identity: String in copies:
			for copy: int in mini(copies[identity], required - chosen.size()): chosen.append(identity)
			if chosen.size() >= required: break
		if chosen.size() < required: return {"ok":false, "error":"%s 중복 카드 %d장이 필요합니다" % [grade, required]}
	_fusing = true
	var result: Dictionary = super.fuse(category, grade, original_points, chosen)
	_fusing = false
	return result
