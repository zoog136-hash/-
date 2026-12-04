extends SceneTree
const SNAP = preload("res://scripts/save/owned_snapshot.gd")
const TRIM = preload("res://scripts/loot/save_provenance_trim.gd")
const ACCOUNT = preload("res://scripts/characters/account_store.gd")
var failures: Array[String] = []
var checks: int = 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)
func _initialize() -> void:
	var live: Dictionary = {"nested":[{"count":1}],"typed":[1,1.0],"bytes":PackedByteArray([1,2])}
	var exported: Dictionary = live.duplicate(true)
	var data: Dictionary = {"exported":exported,"live":live,"unknown":{"nested":[2]},"array":[live],"number":1,"packed":PackedByteArray([3,4])}
	var expected: Dictionary = data.duplicate(true)
	var frozen: Dictionary = SNAP.freeze(data,{"exported":exported})
	check(var_to_bytes(frozen)==var_to_bytes(expected),"exact typed snapshot equals prior deep-copy path")
	check(is_same(frozen.exported,exported),"fresh isolated export transferred")
	check(not is_same(frozen.live,live),"live root copied")
	check(not is_same(frozen.live.nested,live.nested),"nested live state copied")
	live.nested[0].count=9;live.bytes[0]=9;data.unknown.nested[0]=9;data.packed[0]=9
	check(var_to_bytes(frozen)==var_to_bytes(expected),"live and unknown nested edits cannot alter snapshot")
	var replaced: Dictionary = {"exported":{"nested":[{"count":3}]}}
	var second: Dictionary = SNAP.freeze(replaced,{"exported":exported})
	replaced.exported.nested[0].count=7
	check(second.exported.nested[0].count==3,"trimmed or transaction replacement conservatively copied")
	var none: Dictionary = SNAP.freeze(data,{})
	check(var_to_bytes(none)==var_to_bytes(data.duplicate(true)),"caller with no owned roots retains old contract")
	var floor: Array = [{"physical_item":{"data":{"source_m_drop_proof":{"discard":true},"record":{"nested":[1]}}}}]
	var detached: Dictionary = {}
	var captured: Variant = SNAP.capture(detached,"ground_drops",floor.duplicate(true))
	var payload: Dictionary = TRIM.for_file({"ground_drops":captured},detached)
	var handoff: Dictionary = SNAP.freeze(payload,detached)
	check(not is_same(payload.ground_drops,captured) and is_same(handoff.ground_drops,payload.ground_drops),"trimmed detached array transfers to the worker")
	floor[0].physical_item.data.record.nested[0]=8
	var frozen_entry: Dictionary = handoff.ground_drops[0].physical_item.data
	check(frozen_entry.record.nested==[1] and not frozen_entry.has("source_m_drop_proof"),"the trimmed worker snapshot stays independent of live floor records")
	var unrelated: Dictionary = {"ground_drops":captured}
	var borrowed: Dictionary = TRIM.for_file({"ground_drops":floor},unrelated)
	check(not is_same(SNAP.freeze(borrowed,unrelated).ground_drops,borrowed.ground_drops),"trimming a replacement live root does not establish ownership")
	var proofs: Dictionary = {"source_native_stack_uses":{"u1":{"used_quantity":1,"remaining_quantity":3}}}
	var job: Dictionary = SNAP.freeze({"consumable_state":proofs},{})
	var copied: Dictionary = ACCOUNT.shared_fields(job)
	var transferred: Dictionary = ACCOUNT._writer_shared_fields(job,true)
	check(var_to_bytes(copied)==var_to_bytes(transferred),"the shared account journal's serialized values are identical")
	check(is_same(transferred.consumable_state.source_native_stack_uses,job.consumable_state.source_native_stack_uses)
		and not is_same(copied.consumable_state.source_native_stack_uses,job.consumable_state.source_native_stack_uses),
		"only the frozen worker graph can hand over the same journal")
	proofs.source_native_stack_uses.u1.used_quantity=9
	check(transferred.consumable_state.source_native_stack_uses.u1.used_quantity==1,"a live mutation cannot change the worker's journal")
	closed_consumables()
	print("SAVE_OWNED_SNAPSHOT_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func closed_consumables() -> void:
	var uses: Dictionary = {}
	for index: int in TRIM.MIN_CACHED_USES:
		var uid := str(index)
		uses[uid] = {"receipt":{"schema":1,"issued_physical_id":uid,"item_class_id":233,
			"source_item_class_id":233,"granted_quantity":5,"bless_raw":1,"origin":{"kind":TRIM.GRANT_KIND},
			TRIM.NATIVE_FIELDS.MARK:true},"used_quantity":5,"remaining_quantity":0}
	uses["3"] = JSON.parse_string(JSON.stringify(uses["3"], "", true, true))
	var state := {TRIM.USES:uses,"source_ground_acquisitions":{"retired":{}},"elixirs_used":3}
	var memo: Dictionary = {}
	var cold := TRIM.consumable_snapshot(state, memo)
	check(cold == TRIM.consumables(state) and memo.is_empty(), "the cold snapshot preserves the original file form")
	memo["closed_rows"] = TRIM.closed_uses_from_written_snapshot(cold)
	var warm := TRIM.consumable_snapshot(state, memo)
	var closed: Dictionary = warm[TRIM.USES]["0"]
	check(warm == cold and not is_same(warm[TRIM.USES],cold[TRIM.USES]), "a new worker gets a private ledger container")
	check(is_same(closed, cold[TRIM.USES]["0"]) and not is_same(closed, uses["0"])
		and closed.is_read_only() and closed.receipt.is_read_only() and closed.receipt.origin.is_read_only(),
		"only a detached, deeply read-only closed row is shared")
	check(is_same(warm[TRIM.USES]["3"],cold[TRIM.USES]["3"]), "closed receipts loaded with JSON numbers also reuse the detached row")
	uses["0"].used_quantity = 5.0
	uses["1"].receipt.origin = {"kind":"legacy_floor", "discarded_detail":{"id":"legacy"}}
	uses["2"].used_quantity = 4
	uses["2"].remaining_quantity = 1
	var changed := TRIM.consumable_snapshot(state, memo)
	check(JSON.stringify(changed, "", true, true) == JSON.stringify(TRIM.consumables(state), "", true, true),
		"numeric type, legacy origin trimming, and a reopened balance serialize exactly")
	check(not is_same(changed[TRIM.USES]["0"], closed) and not is_same(changed[TRIM.USES]["2"],warm[TRIM.USES]["2"]),
		"a changed row cannot use a stale closed snapshot")
	uses["2"].receipt.origin["untrusted"] = true
	check(not changed[TRIM.USES]["2"].receipt.origin.has("untrusted") and warm[TRIM.USES]["2"].remaining_quantity == 0,
		"subsequent live changes cannot alter a previous worker's output")
	var small := TRIM.consumable_snapshot({TRIM.USES:{"2":uses["2"]}},memo)
	check(memo.is_empty() and small == TRIM.consumables({TRIM.USES:{"2":uses["2"]}}),
		"a smaller or replaced ledger releases the previous cache")
