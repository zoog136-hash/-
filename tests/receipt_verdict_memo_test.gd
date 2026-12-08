extends SceneTree
## receipt_valid() reuses a verdict only for an equal receipt (deep ==) of the
## same physical ID and definition-cache generation, and only while the pinned
## original is open; nested (parent) proofs are never served from the memo.
## The ownership check records its stages for the phone performance log.
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RECEIPT_VERDICT_MEMO_FAIL: ", label)

func _initialize() -> void:
	var receipt: Dictionary = {"schema": 1, "issued_physical_id": "u1", "item_class_id": 233, "granted_quantity": 5, "bless_raw": 1, "origin": {"kind": "test"}}
	var first: bool = STACK.receipt_valid(receipt, "u1")
	var memo_ran: bool = not SOURCE.identity().is_empty()
	if SOURCE.identity().is_empty():
		check(STACK._receipt_memo.is_empty(), "no verdict is kept while the pinned original is closed")
	else:
		var hits: int = STACK.receipt_memo_hits
		check(STACK.receipt_valid(receipt.duplicate(true), "u1") == first and STACK.receipt_memo_hits == hits + 1, "an equal receipt reuses the verdict")
		var changed: Dictionary = receipt.duplicate(true); changed.granted_quantity = 6
		STACK.receipt_valid(changed, "u1")
		check(STACK.receipt_memo_hits == hits + 1, "a different receipt is proved again")
		SOURCE.reset()
		STACK.receipt_valid(receipt, "u1")
		check(STACK.receipt_memo_hits == hits + 1, "a new definition generation proves again")
		_completed_use()
	var source: String = FileAccess.get_file_as_string("res://scripts/loot/current523_native_stack.gd")
	check(source.contains("if depth != 0: return _receipt_valid_uncached(receipt,uid,depth,definitions)"), "nested parent proofs bypass the memo")
	check(source.contains("if hit is Array and hit[0] == receipt:"), "reuse requires an exactly equal receipt")
	for marker: String in ["save.own_inputs", "save.own_proofs", "save.own_ledger", "save.own_merges", "save.own_partitions"]:
		check(source.contains("\"" + marker + "\""), "stage " + marker + " recorded")
	print("RECEIPT_VERDICT_MEMO_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures}, memo_ran, "receipt verdict reuse under the pinned original definitions")))
	quit(0 if failures.is_empty() else 1)

func _completed_use() -> void:
	var receipt: Dictionary = {"schema":1,"issued_physical_id":"u2","item_class_id":233,"granted_quantity":5,
		"bless_raw":1,"origin":{"kind":"owned_quantity_grant"},FIELDS.MARK:true,"source_item_class_id":233}
	var row: Dictionary = STACK.ledger_row({"receipt":receipt},5,0)
	var state: Dictionary = {STACK.USES:{"u2":row}}
	check(STACK.state_error({}, {}, state).is_empty() and STACK._receipt_memo.get("u2",[]).size()==4,
		"an exact closed row shares the verified receipt memo")
	check(STACK.state_error({}, {}, state.duplicate(true)).is_empty(), "an exact copied closed journal still validates")
	row.used_quantity = 4
	check(not STACK.state_error({}, {}, state).is_empty(), "an in-place used-count change fails validation")
	row.used_quantity = 5
	row.receipt.issued_physical_id = "u3"
	check(not STACK.state_error({}, {}, state).is_empty(), "a same-size receipt replacement fails validation")
	row.receipt.issued_physical_id = "u2"
	check(STACK.state_error({}, {}, state).is_empty(), "restoring the original journal allows a retry")
	check(not STACK.state_error({}, {"u2":{"name":"legacy slot","level":0}}, state).is_empty(),
		"a physical ID cannot be reused while a completed receipt owns it")
	row.used_quantity = 4
	row.transferred_quantity = 1
	check(not STACK.state_error({}, {}, state).is_empty(), "a transfer without a partition event still fails validation")
	var child: Dictionary = receipt.duplicate(true)
	child.schema = 2
	child.issued_physical_id = "u4"
	child.granted_quantity = 2
	child.origin = {"kind":"owned_quantity_partition","partition_id":"abcd1234abcd1234abcd1234abcd1234",
		"parent_physical_id":"u2","parent_receipt":receipt}
	var orphan: Dictionary = {STACK.USES:{"u4":STACK.ledger_row({"receipt":child},2,0)}}
	check(not STACK.state_error({}, {}, orphan).is_empty() and not STACK.state_error({}, {}, orphan).is_empty(),
		"a spent partition child still needs its event when the receipt is cached")
