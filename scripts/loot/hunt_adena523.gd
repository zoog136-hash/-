extends RefCounted
## Hunting adena for original 523 NPCs (user decision 2026-12-10).
## The original tables only say WHICH NPCs drop adena (NpcItemDropView rows
## for ItemClass 26); there is no amount column. TWILIGHT uses one rule from
## data/config/hunt_adena523.json: max(minimum, per_level * level),
## times boss_multiplier for bosses. NpcClass has no level column: the level
## is the monster's level, i.e. the original spawn NpcLevel
## (NpcSpawnPackNpcClassView) where the spawn supplies one, the same level the
## kill-experience rule uses. The caller applies the existing
## blessing, equipment and growth multipliers to this base.
const POLICY_PATH := "res://data/config/hunt_adena523.json"
const DROPS := preload("res://scripts/loot/patch523_monster_drops.gd")
static var _policy: Dictionary = {}

static func policy() -> Dictionary:
	if _policy.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(POLICY_PATH))
		if parsed is Dictionary: _policy = parsed
	return _policy

## Base amount from the rule alone (the PR example table uses this).
static func rule_amount(level: int, boss: bool) -> int:
	var rule: Dictionary = policy()
	if rule.is_empty() or level < 1: return 0
	var amount: int = maxi(int(rule.get("minimum", 1)), int(rule.get("per_level", 0)) * level)
	return amount * (maxi(1, int(rule.get("boss_multiplier", 1))) if boss else 1)

## True when the NPC's original drop rows list adena without a quest condition.
static func lists_adena(identity: Dictionary) -> bool:
	if not DROPS.native(identity): return false
	var document: Dictionary = DROPS._current_source_document(identity)
	var adena: int = int(policy().get("adena_item_class_id", 26))
	for row: Variant in document.get("drops", {}).get(str(int(identity.get("source_npc_id", -1))), []):
		if row is Dictionary and int(row.get("ItemClassID", 0)) == adena and int(row.get("RequiredQuestID", -1)) == 0: return true
	return false

## Base kill adena for an original NPC: 0 unless its original rows list adena.
static func base_amount(identity: Dictionary, level: int, boss: bool) -> int:
	if not lists_adena(identity): return 0
	return rule_amount(level, boss)

## The ground roll of ItemClass 26 (always one coin) is replaced by the kill
## amount above, so an earned adena entry is not spawned as well.
static func is_adena_drop(entry: Dictionary) -> bool:
	return DROPS.currency_identity_name(entry.get("item_record", {})) == "아데나"
