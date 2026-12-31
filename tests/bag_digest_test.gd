extends SceneTree
## BAG_DIGEST: a bag fingerprint that hashes each locked record once.
##   godot --headless --path <repo> --script res://tests/bag_digest_test.gd
const DIGEST = preload("res://scripts/loot/bag_digest.gd")
const TRIM = preload("res://scripts/loot/save_provenance_trim.gd")
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("BAG_DIGEST_FAIL: " + label)

func _initialize() -> void:
	var bag: Dictionary = {"1": {"name": "a", "level": 0, "record": {"x": [1, 2], "y": "z"}}, "2": {"name": "b", "level": 1, "record": {"x": [3]}}}
	TRIM.lock_records(bag)
	var first: int = DIGEST.of(bag)
	check(DIGEST.of(bag) == first, "an unchanged bag keeps its digest")
	var copy: Dictionary = bag.duplicate(true)
	TRIM.lock_records(copy)
	check(DIGEST.of(copy) == first, "an equal locked copy has the same digest")
	bag["1"]["level"] = 3
	var leveled: int = DIGEST.of(bag)
	check(leveled != first, "an entry field change changes the digest")
	var replaced: Dictionary = bag["2"].record.duplicate(true)
	replaced["x"] = [4]
	bag["2"]["record"] = replaced
	TRIM.lock_records(bag)
	check(DIGEST.of(bag) != leveled, "a replaced record changes the digest")
	var open_bag: Dictionary = {"1": {"name": "c", "record": {"q": 1}}}
	var before: int = DIGEST.of(open_bag)
	open_bag["1"].record["q"] = 2
	check(DIGEST.of(open_bag) != before, "an unlocked record edited in place is still seen")
	bag["3"] = {"name": "d"}
	check(DIGEST.of(bag) != DIGEST.of({"1": bag["1"], "2": bag["2"]}), "an added entry changes the digest")
	var proof: Dictionary = {"1": {"name": "e", "level": 1, "receipt": {"id": 5, "rows": [{"n": 1}]}, "record": {"x": 1}}}
	TRIM.lock_records(proof)
	var seen: Array = [DIGEST.of(proof)]
	check(DIGEST.of(proof) == seen[0], "a kept entry gives the same digest")
	proof["1"].receipt.rows[0]["n"] = 2
	seen.append(DIGEST.of(proof))
	proof["1"].receipt.rows[0]["n"] = 2.0
	seen.append(DIGEST.of(proof))
	proof["1"].receipt["more"] = true
	seen.append(DIGEST.of(proof))
	proof["1"].erase("level")
	seen.append(DIGEST.of(proof))
	for a: int in seen.size():
		for b: int in a: check(seen[a] != seen[b], "a nested edit in place changes the digest (%d/%d)" % [b, a])
	var fresh: Dictionary = proof.duplicate(true)
	TRIM.lock_records(fresh)
	var held: int = DIGEST.of(proof)
	DIGEST._record_hashes.clear()
	check(DIGEST.of(fresh) == held, "kept and newly computed digests are equal")
	var sources: Array = ["res://scripts/ui/renewal_inventory.gd", "res://scripts/ui/lineage_inventory_ui.gd", "res://scripts/combinations/view.gd"]
	for path: String in sources:
		check(FileAccess.get_file_as_string(path).find("bag_digest.gd\").of(") >= 0, path.get_file() + " fingerprints the bag through BAG_DIGEST")
	# A quote compares only its own target and materials: no whole bag at all.
	var service: String = FileAccess.get_file_as_string("res://scripts/equipment523/service.gd")
	var stamp: String = service.substr(service.find("func _fingerprint("))
	stamp = stamp.left(stamp.find("\nfunc "))
	check(stamp.contains("hash(") and not stamp.contains("world.inventory") and not stamp.contains("hash([world.item_instances") and not stamp.contains("world.item_instances)"), "service.gd fingerprints no whole bag")
	print("BAG_DIGEST_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
