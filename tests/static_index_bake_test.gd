extends SceneTree
## The skill card static index (build stage / Loading):
## - skill_key and the book lookup answer from the index once it is in place,
##   and fall back to the lazy lookups for cards it does not hold;
## - without definitions or a skill pack the Loading step finishes at once
##   (nothing to index, the lazy lookups stay);
## - the bake key is the verified originals, the reviewed bindings, the
##   index's own scripts and the engine (not the global code key);
## - Loading waits for it at most STATIC_INDEX_LOADING_MSEC and play frames
##   finish the rest with a small budget;
## - the private build seed collects it.
##   godot --headless --path <repo> --script res://tests/static_index_bake_test.gd
const CARDS = preload("res://scripts/cards/skill_card523.gd")
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("STATIC_INDEX_BAKE_FAIL: " + label)

class FakeCatalog extends RefCounted:
	var source523: Variant = null

class FakeSkills extends RefCounted:
	var catalog: FakeCatalog = FakeCatalog.new()

class FakeWorld extends Node:
	var original_skills: Variant = FakeSkills.new()
	var job_class: String = "기사"
	var level: int = 1

func _initialize() -> void:
	var cards: RefCounted = CARDS.new()
	check(cards.prepare_index_step(), "no world: nothing to index")
	var world := FakeWorld.new()
	cards.world = world
	check(cards.prepare_index_step(), "no skill pack: nothing to index, the lazy lookups stay")
	check(not cards.index_ready(), "an index that could not be made is not marked ready")

	cards._index = {7: {"book": 99, "skill": "skill_seven"}}
	cards._index_ready = true
	check(cards.skill_key(7) == "skill_seven", "skill_key answers from the index")
	check(cards._book_item_for(7) == 99, "the book lookup answers from the index")
	check(cards.skill_key(8) == "", "a card outside the index uses the lazy path (no tables here)")
	check(cards._book_item_for(8) == 0, "a book outside the index uses the lazy path (no tables here)")

	var source: String = FileAccess.get_file_as_string("res://scripts/cards/skill_card523.gd")
	var step_at: int = source.find("func prepare_index_step(")
	var step: String = source.substr(step_at, source.find("\nfunc ", step_at + 10) - step_at)
	check(step.find("BAKE.key([INDEX_SCHEMA, SOURCE.verified_key(), bindings_sha, BAKE.code_key(INDEX_CODE), JSON.stringify(Engine.get_version_info())])") >= 0, "the index key: originals, bindings, its own code, engine")
	check(step.find("global_code_key") < 0, "the index is not keyed on every script (an app update would rebuild it on the phone)")
	check(step.find("BAKE.read(INDEX_BAKE, _index_key)") >= 0 and step.find("BAKE.write(INDEX_BAKE, _index_key,") >= 0, "the index is read from and written to the startup bake")
	check(step.find("Time.get_ticks_usec() - started < budget_usec") >= 0, "each step stays within its time budget")
	check(step.find("_resolve_skill_key(card_id)") >= 0 and step.find("_book_item_for(card_id)") >= 0, "the index stores the same answers as the lazy lookups")
	for path: String in ["res://scripts/cards/skill_card523.gd", "res://scripts/loot/patch523_skill_book.gd", "res://scripts/loot/current523_native_item_projection.gd", "res://scripts/shop/source523_cash_packages.gd", "res://scripts/skills/player_skills523.gd"]:
		check((CARDS.INDEX_CODE as Array).has(path), "the index key covers " + path)

	var world_source: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var ready_at: int = world_source.find("func loading_readiness() -> Dictionary:")
	var ready_body: String = world_source.substr(ready_at, world_source.find("\nfunc ", ready_at + 10) - ready_at)
	check(ready_body.find("_prepare_static_indexes_step(12000)") >= 0 and ready_body.find("Time.get_ticks_msec() - _boot_static_indexes_started < STATIC_INDEX_LOADING_MSEC: ready = false") >= 0, "Loading waits for the index, capped")
	check(world_source.find("if _boot_loading_finished and not _boot_static_indexes_done:") >= 0 and world_source.find("_prepare_static_indexes_step(3000)") >= 0, "play frames finish what Loading left with a small budget")
	var MARKET = load("res://scripts/exchange/trade523_market.gd")
	check(MARKET.prepare_index_step(null), "market: no world, nothing to index")
	check(not MARKET.index_ready(), "market: an index that could not be made is not marked ready")
	check(MARKET.has_deadline({"source_delete_time_unresolved": true}) and not MARKET.has_deadline({}), "market: deadline detection")
	var market_source: String = FileAccess.get_file_as_string("res://scripts/exchange/trade523_market.gd")
	var mstep_at: int = market_source.find("static func prepare_index_step(")
	var mstep: String = market_source.substr(mstep_at, market_source.find("\nstatic func ", mstep_at + 10) - mstep_at)
	check(mstep.find("BAKE.key([INDEX_SCHEMA,SOURCE.verified_key(),\",\".join(granted).sha256_text(),BAKE.code_key(INDEX_CODE),JSON.stringify(Engine.get_version_info())])") >= 0, "market index key: originals, the catalog's granted items, its code, engine")
	check(mstep.find("_index_market.item(id)") >= 0 and mstep.find("_index_market._item_name(id)") >= 0, "market index stores what item() and _item_name() give")
	var search_at: int = market_source.find("func search(")
	var search: String = market_source.substr(search_at, market_source.find("\nfunc ", search_at + 10) - search_at)
	check(search.find("if _index_ready:") >= 0 and search.find("if bool(entry[3]):") >= 0 and search.find("D.deadline_problem(info.record,source_clock_offset)") >= 0, "search uses the index and still checks deadlines on the clock")
	check(world_source.find("preload(\"res://scripts/exchange/trade523_market.gd\").prepare_index_step(self, budget_usec)") >= 0, "Loading prepares the market index too")
	var tools: String = FileAccess.get_file_as_string("res://tools/boot/build_startup_bakes.py")
	check(tools.find("\"skill_card523_index\"") >= 0 and tools.find("\"trade523_market_index\"") >= 0, "the private build seed collects both indexes")
	world.free()
	print("STATIC_INDEX_BAKE_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
