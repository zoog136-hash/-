extends RefCounted
## NpcItemDropView also lists 희귀 제작 비법서 #754 and twelve reward boxes
## (상급 오시리스의 보물상자 #120682, 월드 보스 상자 #111254 ...). They never
## dropped: patch523_monster_drops keeps an item out while anything below it is
## a declared test item, also one possible reward inside the box or the recipe
## book. Such a reward is left out on its own when the box is opened
## (approx_dropped_test_rewards) or the book is used (patch523_gacha_craft
## _drawable), so it is no reason to keep the item itself out.
##
## The item's static verdict is kept once per item in the drop owner's memo;
## this removes those findings from it before the first binding. An item that is
## itself excluded, a missing reference and every other condition still block.
## A retired item keeps its whole verdict: without it, an "(이벤트)" box that
## never had a place in the draw would take one as an empty slot
## (patch523_monster_drops retired_drop_slots) and lower the other drops.
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const RETIRED = preload("res://scripts/loot/retired_runtime_items523.gd")
const CHECKED: String = "reward_rows_checked"
const REWARD_PATHS: Array[String] = [".bag.entities[", ".gacha_craft.groups["]

static func _reward_row(evidence: Dictionary) -> bool:
	if evidence.get("reason") != "source_child_declared_exclusion": return false
	for part: String in REWARD_PATHS:
		if str(evidence.get("path", "")).contains(part): return true
	return false

## The verdict without the findings about single rewards.
static func admission(verdict: Dictionary) -> Dictionary:
	if verdict.get("reason") != "unsupported_source_item_condition": return verdict
	var kept: Array = verdict.evidence.filter(func(row: Dictionary) -> bool: return not _reward_row(row))
	if kept.size() == verdict.evidence.size(): return verdict
	return {} if kept.is_empty() else verdict.merged({"evidence":kept}, true)

## Once per membership document; a kill of a known kind costs one lookup.
static func prepare(identity: Dictionary) -> void:
	if not DROPS.native(identity) or identity.get("current_source_admitted") != true: return
	var document: Dictionary = DROPS._current_documents.get(str(int(identity.source_npc_id)), {})
	if document.is_empty():
		var started: int = FRAME_HITCH.now()
		document = DROPS._current_source_document(identity)
		FRAME_HITCH.detail("drop.membership", started)
	if document.is_empty() or document.has(CHECKED): return
	for id: String in document.source_item_references:
		var detail: Dictionary = document.source_item_references[id]
		if detail.is_empty() or detail.get("excluded", false) or RETIRED.DISPLAY_IDS.item(int(id)): continue
		DROPS._document_item_condition(document, id, detail)
		var memo: Dictionary = document._static_item_conditions[id]
		if memo.has(CHECKED): continue
		memo["admission"] = admission(memo.admission)
		memo[CHECKED] = true
	document[CHECKED] = true

static func candidates_for_roll(identity: Dictionary, catalog: Dictionary, defer_variant_records: bool = true) -> Dictionary:
	prepare(identity)
	var groups: Dictionary = DROPS.candidates_for_roll(identity, catalog, defer_variant_records)
	if DROPS.membership_builds != _released_builds:
		_released_builds = DROPS.membership_builds
		release_evicted()
	return groups

## Membership builds seen by the last release_evicted(): only a build can push
## an older document out of the bounded document cache.
static var _released_builds: int = -1

## Kept rolls whose membership document the bounded cache (DOCUMENT_CACHE_LIMIT)
## has already let go. The drop owner never answers from one (it compares the
## cached document itself), but each held that document with all its item
## entries, so up to 256 of them stayed resident while the player moved from
## field to field. Returns the number released.
static func release_evicted() -> int:
	var released: int = 0
	for key: Variant in DROPS._roll_memo.keys():
		var document: Dictionary = DROPS._roll_memo[key].document
		var resident: bool = false
		for npc: Variant in document.get("npcs", {}):
			if is_same(DROPS._current_documents.get(npc), document): resident = true
		if resident: continue
		DROPS._roll_memo.erase(key)
		released += 1
	if released > 0: FRAME_HITCH.count("drop.roll_released", released)
	return released
