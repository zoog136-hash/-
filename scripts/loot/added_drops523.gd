extends RefCounted
## Drops of an original item whose only original owners never appear.
## 오만의 탑 정상 이동 주문서 (160413): its two NpcItemDropView rows belong to
## "[지배의 탑 정상] 제니스 퀸/시어 - 임시 봉인" (64633, 64643), which no spawn pack
## holds, and no craft, shop or box gives it. So nobody could go up. User
## decision 2026-12-24: the ordinary monsters of 오만의 탑 10층 that drop the 10층
## scroll drop it too, as every floor's monsters drop the next floor's scroll.
## TWILIGHT approximation. The item, its blessing and its chance group are the
## original row's; only the monster differs.
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const SUMMIT_SCROLL: int = 160413
const SUMMIT_OWNER: int = 64633
const SUMMIT_NPCS: Array[int] = [53653, 53663, 53673, 53683, 54333]

## Items added to the drops of `npc_id`.
static func items_of(npc_id: int) -> Array[int]:
	var items: Array[int] = []
	if npc_id in SUMMIT_NPCS: items.append(SUMMIT_SCROLL)
	return items

static func npcs_of(item_id: int) -> Array[int]:
	return SUMMIT_NPCS if item_id == SUMMIT_SCROLL else ([] as Array[int])

## The candidate groups of a death with the added items, as the original
## owner's own row resolves them. `groups` itself is shared and not changed.
static func extend(groups: Dictionary, identity: Dictionary, catalog: Dictionary) -> Dictionary:
	var added: Array[int] = items_of(int(identity.get("source_npc_id", -1)))
	if groups.is_empty() or added.is_empty(): return groups
	var kept: Dictionary = DROPS.diagnostics
	var original: Dictionary = DROPS.candidates_for_roll(DROPS.substitute_identity(identity, SUMMIT_OWNER), catalog, true)
	DROPS.diagnostics = kept
	var out: Dictionary = groups.duplicate(false)
	for item_id: int in added:
		var key: String = str(item_id)
		if not out.has(key) and original.has(key): out[key] = original[key]
	return out
