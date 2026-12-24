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

## Called with a monster's drop identity before its candidates are read, at a
## kill and in the idle warm-up (whose answer the kill reuses); costs one
## lookup for any other monster. The memo changed is the one the monster's own
## membership document holds, which its candidates read next.
static func admit(identity: Dictionary, world: Variant = null) -> bool:
	var npc_id: int = int(identity.get("source_npc_id",-1))
	if not CARDS.has(npc_id): return false
	var id: String = str(CARDS[npc_id])
	var document: Dictionary = DROPS._current_source_document(identity)
	if not document.get("_static_item_conditions",{}).has(id) or document.source_item_references[id].is_empty(): return false
	var memo: Dictionary = document._static_item_conditions[id]
	if not memo.has("admission"): memo.admission = DROPS._current_host_condition_admission(document.source_item_references[id])
	var admission: Dictionary = memo.admission
	if admission.is_empty(): return true
	if admission.get("reason") != "unsupported_source_item_condition": return false
	for proof: Dictionary in admission.get("evidence",[]):
		if proof.get("table") != "BuffCard" or proof.get("field") != "ServerLimitSetID" or not SERVER.allows(world,proof.get("value")).get("ok",false): return false
	memo["admission"] = {}
	return true
