extends SceneTree
const CRAFT = preload("res://scripts/crafting/local_crafting.gd")
const LOOT = preload("res://scripts/loot_drop.gd")
var bad: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		bad.append(message)
		printerr("CRAFT_FAIL: " + message)

func _run() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/game_db_v17.json"))
	_check(parsed is Dictionary, "actual TWILIGHT DB parses")
	if not (parsed is Dictionary):
		quit(1)
		return
	var catalog: Dictionary = LOOT.build_catalog((parsed as Dictionary).get("아이템", []))
	# Policy 2026-12-08 ("원본대로, 자체 데이터 경로 없음"): the former starter
	# recipes (HP 물약 -> 강력 HP 물약 -> 축복받은 HP 물약) issued TWILIGHT-only
	# bare names and are removed. Every recipe id, including the two former
	# ones, is refused and nothing is consumed or granted; a caller-made quote
	# cannot issue an item either. (Before: both recipes crafted and granted.)
	_check(CRAFT.RECIPES.is_empty(), "no TWILIGHT-own local recipes remain")
	var weights: Dictionary = {"HP 물약":1,"강력 HP 물약":2,"축복받은 HP 물약":3}
	var inventory: Dictionary = {"HP 물약":10,"강력 HP 물약":3,"축복받은 HP 물약":0}
	var before: Dictionary = inventory.duplicate(true)
	for id: String in ["hp_mid","hp_blessed","__forged__"]:
		for amount: int in [-1,0,1,2,51]:
			_check(not bool(CRAFT.quote(id,amount,inventory,100000,catalog,weights,0,9999).get("ok",false)), "recipe refused: %s x%d" % [id,amount])
	var forged: Dictionary = {"ok":true,"output":"강력 HP 물약","output_count":2,"gold":240,"materials":{"HP 물약":3},"batch":2}
	var output: Dictionary = CRAFT.execute(forged,inventory,500)
	_check(not bool(output.get("ok",false)), "a caller-made quote grants nothing")
	_check(inventory == before, "no material consumed and no item granted: " + str(inventory))
	var map_value: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/npc_service_field.json"))
	_check(map_value is Dictionary, "Aden map preserved")
	if map_value is Dictionary:
		var artisan: bool = false
		for row: Variant in (map_value as Dictionary).get("npc_spawn", []):
			if row is Dictionary:
				var npc: Dictionary = row as Dictionary
				if str(npc.get("id","")) == "craft_artisan":
					artisan = str(npc.get("role","")) == "craft"
		_check(artisan, "in-world craft artisan exists")
	if bad.is_empty():
		print("CRAFT_OK: no TWILIGHT-own recipes; former and forged recipes refused without consuming or granting; artisan NPC")
		quit(0)
	else:
		print("CRAFT_FAILED: %d" % bad.size())
		quit(1)
