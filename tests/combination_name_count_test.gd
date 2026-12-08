extends SceneTree
## Combination requirement candidates count physical copies per name once
## per evaluation (requirements.gd name_counts) instead of once per eligible
## instance. The result must equal the former per-instance recount for any
## bag, including unnamed rows, String/StringName equality and
## non-Dictionary rows. Synthetic data only.
##   godot --headless --path <repo> --script res://tests/combination_name_count_test.gd
const REQUIREMENTS = preload("res://scripts/combinations/requirements.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("COMBINATION_NAME_COUNT_FAIL: ", label)

func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 523
	var names: Array = ["검", &"검", "활", "방패", null]
	for round: int in 200:
		var instances: Dictionary = {}
		for i: int in rng.randi_range(0, 40):
			if rng.randf() < 0.05:
				instances[str(i)] = "broken"
				continue
			var row: Dictionary = {"level": rng.randi_range(0, 9)}
			var name_value: Variant = names[rng.randi_range(0, names.size() - 1)]
			if name_value != null: row["name"] = name_value
			instances[str(i)] = row
		var counts: Dictionary = REQUIREMENTS.name_counts(instances)
		for probe: Variant in ["검", "활", "방패", "7", "없음", ""]:
			var name_value: String = str(probe)
			var old_count: int = 0
			for item: Variant in instances.values():
				if item is Dictionary and item.get("name", "") == name_value: old_count += 1
			if int(counts.get(name_value, 0)) != old_count:
				check(false, "round %d name %s: %d != %d" % [round, name_value, int(counts.get(name_value, 0)), old_count])
	check(true, "200 random bags counted")
	# The candidate path gives the same answer with and without a shared count.
	var requirements = REQUIREMENTS.new()
	requirements.configure({}, {"아이템": []}, {"distinct_equipment_per_slot": true, "legacy_exact_catalog_bridge": true})
	var bag: Dictionary = {"1": {"name": "검", "level": 5, "record": {"sourceId": "m508:item:11", "source_item_class_id": 11, "source": "lineagem_patch523"}},
		"2": {"name": "검", "level": 7, "record": {"sourceId": "m508:item:11", "source_item_class_id": 11, "source": "lineagem_patch523"}},
		"3": {"name": "활", "level": 9, "record": {"sourceId": "m508:item:12", "source_item_class_id": 12, "source": "lineagem_patch523"}}}
	var req: Dictionary = {"kind": 1, "class_id": 11, "min_enchant": 6, "name": "검", "target": {}}
	for inventory: Dictionary in [{"검": 2, "활": 1}, {"검": 1, "활": 1}]:
		var alone: Dictionary = requirements.candidate(req, {}, inventory, bag, {}, {})
		var shared: Dictionary = requirements.candidate(req, {}, inventory, bag, {}, {}, REQUIREMENTS.name_counts(bag))
		check(alone == shared, "shared counts give the same candidate: " + str(alone))
	check(requirements.candidate(req, {}, {"검": 2}, bag, {}, {}).get("instance_id") == "2", "the +7 copy meets +6 with both copies counted")
	check(not requirements.candidate(req, {}, {"검": 1}, bag, {}, {}).get("ok", true), "more physical copies than the bag count still refuse")
	print("COMBINATION_NAME_COUNT_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
