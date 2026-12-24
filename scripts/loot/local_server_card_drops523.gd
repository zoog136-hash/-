extends RefCounted
## Boss card drops whose BuffCard row names a server set (ServerLimitSetID)
## that includes this game's own server (KR world 1): 지배자 기르타스 on both
## 기르타스 (NpcItemDropView 2039942 / 1983522) and 망령의 여왕 로웬델 on 로웬델
## (2365644), all set 772. The drop reader refuses every card with a server
## set, because it has no server to check it against; the game's server is
## current523_server_profile. This admits the card where that reader keeps its
## answer for the item (the entry's condition memo), before the boss's roll.
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const SERVER = preload("res://scripts/loot/current523_server_profile.gd")
## NpcClass.ID -> ItemClass.ID.
const CARDS := {64852:160062, 64862:160062, 100942:353254}

## Called for a dead monster's drop identity; costs one lookup for any other.
static func admit(identity: Dictionary, world: Variant = null) -> bool:
	var npc_id: int = int(identity.get("source_npc_id",-1))
	if not CARDS.has(npc_id): return false
	var item_id: int = CARDS[npc_id]
	DROPS.warm_item(item_id)
	var entry: Array = DROPS._known_entry(str(item_id)) if DROPS.has_definition(str(item_id)) else []
	if entry.size() != 3 or not entry[2] is Dictionary or not (entry[2] as Dictionary).has("admission"): return false
	var admission: Dictionary = entry[2].admission
	if admission.is_empty(): return true
	if admission.get("reason") != "unsupported_source_item_condition": return false
	for proof: Dictionary in admission.get("evidence",[]):
		if proof.get("table") != "BuffCard" or proof.get("field") != "ServerLimitSetID" or not SERVER.allows(world,proof.get("value")).get("ok",false): return false
	entry[2]["admission"] = {}
	return true
