extends SceneTree
## Without the private startup seed, play continues through the per-request
## lookup. For a real-data round trip use the private preparation benchmark.
const CARDS = preload("res://scripts/cards/skill_card523.gd")
const MARKET = preload("res://scripts/exchange/trade523_market.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
var checks: int = 0
var failures: Array[String] = []

class FakeProfiles extends RefCounted:
	var profiles: Dictionary = {}
	var active_sha256: String = ""
	var revision: int = 0

class FakeCatalog extends RefCounted:
	var source523 := FakeProfiles.new()

class FakeSkills extends RefCounted:
	var catalog := FakeCatalog.new()

class FakeWorld extends Node:
	var original_skills := FakeSkills.new()
	var job_class: String = "기사"
	var level: int = 1
	var item_calls: int = 0

	func _catalog_item_from_source_id(_source_id: String) -> Dictionary:
		item_calls += 1
		return {}

func check(value: bool, label: String) -> void:
	checks += 1
	if value: return
	failures.append(label)
	printerr("STATIC_INDEX_BAKE_FAIL: " + label)

func _initialize() -> void:
	var cards: RefCounted = CARDS.new()
	check(not cards.load_prepared_index() and cards.build_index_step(12000), "no world leaves the index optional")
	var world := FakeWorld.new()
	cards.world = world
	check(not cards.load_prepared_index() and not cards.index_ready(), "no profiles use the normal lookup")
	check(cards._index_pending.is_empty(), "a missing cache starts no card work")
	var profiles: FakeProfiles = world.original_skills.catalog.source523
	cards._use_index({7: {"book": 99, "skill": "skill_seven", "levels": {3: 20}}, 100: {"book": 0, "skill": "", "levels": null}})
	check(cards.skill_key(7) == "skill_seven" and cards._book_item_for(7) == 99, "prepared answers match card and book ids")
	check(cards.may_learn_at(7, 3, 20) and not cards.may_learn_at(7, 3, 19) and not cards.may_learn_at(7, 2, 20), "the live class and level still decide")
	check(cards.may_learn_at(100, 3, 1), "missing original rule still allows full checks")
	check(cards.skill_key(8).is_empty() and cards._book_item_for(8) == 0 and cards.may_learn_at(8, 1, 1), "missing entries keep the card lookup")
	profiles.revision += 1
	check(not cards.index_ready() and cards.skill_key(7).is_empty(), "another profile revision invalidates the previous answer")
	cards._use_index({})
	SOURCE.reset()
	check(not cards.index_ready(), "a new source generation invalidates the card index")

	check(not MARKET.load_prepared_index(), "a missing market seed is optional")
	check(not MARKET.index_ready() and MARKET._index_pending.is_empty() and world.item_calls == 0, "loading starts no market lookup or build")
	MARKET._index_generation = SOURCE.cache_generation()
	SOURCE.reset()
	check(not MARKET.index_ready(), "a new source generation invalidates the market index")
	var record := {"name": "item", "source": "patch523", "sourceId": "m523:item:1", "grade": "ordinary"}
	var grant: Dictionary = MARKET._grant_identity(record)
	var drops: Script = preload("res://scripts/loot/patch523_monster_drops.gd")
	check(drops.matches(record, grant), "the prepared identity accepts the live catalog record")
	check(not drops.matches(record.merged({"grade": "hero"}, true), grant), "a changed local grant uses the fresh item check")
	check(MARKET.has_deadline({"source_delete_time_unresolved": true}) and not MARKET.has_deadline({}), "deadline detection remains live")

	var world_source: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var builder: String = FileAccess.get_file_as_string("res://tools/boot/benchmark_full_startup.gd")
	check(world_source.contains("skill_cards523.load_prepared_index()") and not world_source.contains("STATIC_INDEX_LOADING_MSEC") and not world_source.contains(".build_index_step("), "gameplay and loading never build missing indexes")
	check(builder.contains("TWILIGHT_BUILD_PREPARED_STARTUP") and builder.count(".build_index_step(") == 2, "the private producer explicitly builds both indexes")
	var private_prep: String = FileAccess.get_file_as_string("res://tools/boot/prepare_private_startup.py")
	for model: String in [CARDS.INDEX_BAKE, MARKET.INDEX_BAKE]:
		check(private_prep.contains('"' + model + '"'), model + " is required in the private seed")
	world.free()
	print("STATIC_INDEX_BAKE_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
