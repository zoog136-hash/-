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
	var _plain523 := source523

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

class SearchFixture extends MARKET:
	var candidates: Dictionary = {}
	var name_reads: Array[int] = []
	var item_reads: Array[int] = []
	var quotes: Array = []
	var used: Dictionary = {}

	func _local_record(id: int) -> Dictionary: return candidates.get(id, {})

	func _item_name(id: int) -> String:
		name_reads.append(id)
		return str(candidates[id].name)

	func item(id: int) -> Dictionary:
		item_reads.append(id)
		return {"name": candidates[id].name, "record": candidates[id], "grade": 4, "max_stack": 1}

	func _stock_view() -> Variant: return used

	func _price_reference(id: int, grade: int) -> Dictionary:
		quotes.append([id, grade])
		return {"unit": 100.0, "basis": "category_grade"}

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
	check_market_search()

	var world_source: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	check(world_source.contains("skill_cards523.load_prepared_index()") and not world_source.contains("STATIC_INDEX_LOADING_MSEC") and not world_source.contains(".build_index_step("), "gameplay and loading never build missing indexes")
	world.free()
	print("STATIC_INDEX_BAKE_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)

func check_market_search() -> void:
	var market := SearchFixture.new()
	market._mapping = {101: 11, 102: 11, 103: 11, 104: 22}
	market._by_category = {11: [101, 102, 103], 22: [104]}
	market._categories = [{"id": 1, "children": [{"id": 11}]}, {"id": 2, "children": [{"id": 22}]}]
	market.candidates = {
		101: {"name": "초월 앨리스"},
		102: {"name": "아덴 장갑"},
		103: {"name": "기간제 앨리스", "source_start_time_raw": 2099010100},
		104: {"name": "다른 탭 앨리스"},
	}
	var direct: Array = market.search(1, " 앨 리 스 ")
	check(direct.size() == 1 and direct[0].item_class_id == 101, "named search includes the selected category's children")
	check(market.name_reads == [101, 102, 103] and market.item_reads == [101, 103], "without a seed only matching names in the requested category need item definitions")
	check(market.quotes == [[101, 4]], "only the admitted item reaches the quote with its proven grade")
	MARKET._index = {}
	for id: int in market.candidates:
		var record: Dictionary = market.candidates[id]
		MARKET._index[id] = [record.name, 4, 1, MARKET.has_deadline(record), MARKET._grant_identity(record)]
	MARKET._index_generation = SOURCE.cache_generation()
	market.name_reads.clear()
	market.item_reads.clear()
	market.quotes.clear()
	check(market.search(1, "앨리스") == direct, "same named result and price with the prepared index")
	check(market.name_reads.is_empty() and market.item_reads == [103] and market.quotes == [[101, 4]], "only the item with a deadline resolves its live definition")
	market.used["local:101"] = 1
	market.candidates[103].source_start_time_raw = 2000010100
	var changed: Array = market.search(1, "앨리스")
	check(changed.size() == 2 and int(changed[0].count) + int(changed[1].count) == 1, "current availability and the source deadline stay live after the build")
	MARKET._index_generation = -1
	MARKET._index = {}
