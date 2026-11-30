extends SceneTree
## receipt_valid() reuses a verdict only for an equal receipt (deep ==) of the
## same physical ID and definition-cache generation, and only while the pinned
## original is open; nested (parent) proofs are never served from the memo.
## The ownership check records its stages for the phone performance log.
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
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
	var source: String = FileAccess.get_file_as_string("res://scripts/loot/current523_native_stack.gd")
	check(source.contains("if depth != 0: return _receipt_valid_uncached(receipt,uid,depth,definitions)"), "nested parent proofs bypass the memo")
	check(source.contains("if hit is Array and hit[0] == receipt:"), "reuse requires an exactly equal receipt")
	for marker: String in ["save.own_inputs", "save.own_proofs", "save.own_ledger", "save.own_merges", "save.own_partitions"]:
		check(source.contains("\"" + marker + "\""), "stage " + marker + " recorded")
	print("RECEIPT_VERDICT_MEMO_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
