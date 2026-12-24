extends SceneTree
## Each packed ServerLimit set is unpacked once per server: the answers equal
## the rows' own, another server is asked separately, and a caller's own rows
## (a fixture Array) are read every time.
const INPUT = preload("res://scripts/shop/source523_shop_input.gd")
const RUNTIME = preload("res://scripts/shop/source523_shop_runtime.gd")
const PROFILE = preload("res://scripts/loot/current523_server_profile.gd")
var checks: int = 0
var failures: Array[String] = []

class Counting extends INPUT:
	var unpacked: int = 0
	func _join_row(table: String, position: int) -> Dictionary:
		unpacked += 1
		return super(table, position)

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SHOP_SERVER_SET_MEMO_FAIL: ", label)

func _initialize() -> void:
	var rows: Array = []
	for world_no: int in 40: rows.append({"ID":world_no, "ServerLimitSetID":7 if world_no < 30 else 8, "WorldNo":world_no, "ServiceRegionCode":"KR"})
	var input := Counting.new()
	var packed := PackedByteArray()
	var offsets := PackedInt32Array([0])
	for row: Dictionary in rows:
		packed.append_array(var_to_bytes(row))
		offsets.append(packed.size())
	input._join_bytes = {"ServerLimit":packed}
	input._join_offsets = {"ServerLimit":offsets}
	input._links = {"ServerLimit":{"7":PackedInt32Array(range(30)), "8":PackedInt32Array(range(30, 40))}}
	var runtime := RUNTIME.new()
	runtime.catalog = input
	for turn: int in 3:
		for set_id: int in [7, 8, 9]:
			for server: Array in [["KR", 3], ["KR", 33], ["TW", 3]]:
				var own: Array = rows.filter(func(row: Dictionary) -> bool: return row.ServerLimitSetID == set_id)
				check(runtime._server_set_allows(set_id, server[0], server[1]) == PROFILE.rows_allow(own, server[0], server[1]), "set %d on %s %d" % [set_id, server[0], server[1]])
	check(input.unpacked == (30 + 10) * 3, "each set unpacked once per server: %d rows" % input.unpacked)
	var plain := INPUT.new()
	var own_rows: Array = [{"WorldNo":1, "ServiceRegionCode":"KR"}]
	plain._links = {"ServerLimit":{"7":own_rows}}
	runtime.catalog = plain
	check(not runtime._server_set_allows(7, "KR", 2), "a fixture's rows are read")
	own_rows.append({"WorldNo":2, "ServiceRegionCode":"KR"})
	check(runtime._server_set_allows(7, "KR", 2), "and read again after they change")
	var other := Counting.new()
	other._join_bytes = input._join_bytes
	other._join_offsets = input._join_offsets
	other._links = {"ServerLimit":{"7":PackedInt32Array(range(30, 40))}}
	runtime.catalog = other
	check(runtime._server_set_allows(7, "KR", 33) and not runtime._server_set_allows(7, "KR", 3), "another table is read again")
	print("SHOP_SERVER_SET_MEMO_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
