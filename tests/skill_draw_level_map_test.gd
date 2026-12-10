extends SceneTree
## Work taken out of a level up, a skill card draw and running across the map,
## with the same results:
## - skill_catalog.record_for asks the official roster only on a miss;
## - the original learning inputs that stay fixed for the definitions, skill
##   pack and class (the bindings file read and compared, row checks, limit set)
##   are kept per skill id and dropped when any of those change;
## - skill_card523.skill_key keeps card -> skill per definitions generation and
##   skill pack (not before the pack's profiles are in);
## - a nested scene built inside another scene skips its own whole-tree opacity
##   cascade (the enclosing build cascades once);
## - the field renderer reads the ground ahead along the actor's motion.
##   godot --headless --path <repo> --script res://tests/skill_draw_level_map_test.gd
const SKILL_CATALOG = preload("res://scripts/skills/skill_catalog.gd")
const RENDERER = preload("res://scripts/maps/current523_aden_play_renderer.gd")
const SPRITE_SCENE = preload("res://scripts/ui/original_ui/sprite_scene.gd")
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("SKILL_DRAW_LEVEL_MAP_FAIL: " + label)

class FakeWorld extends Node:
	var job_class: String = "기사"
	var level: int = 10

class CountingCatalog extends "res://scripts/skills/skill_catalog.gd":
	var uncached: int = 0
	func _learning_static_uncached(record: Dictionary) -> Dictionary:
		uncached += 1
		return {"message":"stub " + str(record.get("id", ""))}

func _initialize() -> void:
	# record_for: the same answers in the same order.
	var skills := SKILL_CATALOG.new()
	skills.by_id = {"a": {"id":"a"}, "b": {"id":"b"}}
	skills.by_name = {"에이": "a", "없음": "zz"}
	check(skills.record_for("a") == {"id":"a"}, "record_for: id hit")
	check(skills.record_for("에이") == {"id":"a"}, "record_for: name hit")
	check(skills.record_for("없음") == skills.current_official.record_for("없음"), "record_for: a name whose id is missing falls to the roster")
	check(skills.record_for("nothing") == skills.current_official.record_for("nothing"), "record_for: miss falls to the roster")
	var catalog_source: String = FileAccess.get_file_as_string("res://scripts/skills/skill_catalog.gd")
	check(catalog_source.find("by_id.get(by_name.get(key, \"\"), current_official.record_for(key))") < 0, "record_for no longer evaluates the roster as a default argument")

	# Static learning inputs: memo per id, dropped on class / pack / definitions change.
	var world := FakeWorld.new()
	var counted := CountingCatalog.new()
	counted.world = world
	counted.by_id = {"s1": {"id":"s1"}}
	var first: Dictionary = counted._source_learning_input({"id":"s1"})
	var second: Dictionary = counted._source_learning_input({"id":"s1"})
	check(first == second and first.get("message") == "stub s1", "memoized inputs give the same answer")
	check(counted.uncached == 1, "the fixed inputs are computed once per skill (%d)" % counted.uncached)
	second["message"] = "changed"
	check(counted._source_learning_input({"id":"s1"}).get("message") == "stub s1", "a caller's change does not reach the memo")
	world.job_class = "요정"
	counted._source_learning_input({"id":"s1"})
	check(counted.uncached == 2, "a class change recomputes")
	counted.source523.bindings = counted.source523.bindings.duplicate()
	counted._source_learning_input({"id":"s1"})
	check(counted.uncached == 3, "a new bindings dictionary recomputes")
	counted.by_id = {"s1": {"id":"s1"}}
	counted._source_learning_input({"id":"s1"})
	check(counted.uncached == 4, "a rebuilt id index recomputes")
	check(catalog_source.find("func _learning_static_uncached(") >= 0 and catalog_source.find("FileAccess.get_file_as_string(SOURCE523.BINDINGS_PATH)") > catalog_source.find("func _learning_static_uncached("), "the bindings file is read only in the uncached inputs")
	var limits_at: int = catalog_source.find("for limit: Dictionary in limits:")
	check(limits_at > catalog_source.find("func _source_learning_input("), "the card-dependent limit loop still runs on every call")

	# skill_key memo.
	var card_source: String = FileAccess.get_file_as_string("res://scripts/cards/skill_card523.gd")
	check(card_source.find("func skill_key(card_id: int) -> String:") >= 0 and card_source.find("func _resolve_skill_key(card_id: int) -> String:") > card_source.find("var _skill_keys: Dictionary"), "skill_key is memoized over _resolve_skill_key")
	check(card_source.find("not (pack.get(\"profiles\") as Dictionary).is_empty(): _skill_keys[card_id] = key") >= 0, "an answer before the skill pack's profiles is not kept")

	var cards: RefCounted = preload("res://scripts/cards/skill_card523.gd").new()
	check(cards.may_learn_at(-5, 1, 1), "a card the rows cannot tell about stays a candidate")
	var into_at: int = card_source.find("func _learn_into(")
	var into: String = card_source.substr(into_at, card_source.find("\nfunc ", into_at + 10) - into_at)
	check(into.find("if only.is_empty():") >= 0 and into.find("may_learn_at(card_id, int(native_class), int(world.level))") > into.find("if copies(card_id, from) < 1: continue")
		and into.find("may_learn_at(") < into.find("var key: String = skill_key(card_id)"), "a level up checks the spell's learning rows before resolving the card's skill")
	check(into.find("_spell_skills_learned(card_id, catalog, learned)") >= 0, "a card whose bound skills are all learned is not resolved")
	check(card_source.count("clan_book_spells523.gd\").SPELLS.has(spell)") == 2 and card_source.find("elven_gravity523.gd\").SPELL") >= 0, "source-built 혈맹 상인 book spells and 엘븐 그래비티 books keep the full rule")

	var key_at: int = card_source.find("func _resolve_skill_key(")
	check(card_source.find("var book: int = _book_item_for(card_id)", key_at) > key_at, "a card's skill resolves its own book, not the whole drawer index")
	check(cards._book_item_for(-5) == 0, "a card without tables has no book")
	var whole_at: int = card_source.find("func _book_items() -> Dictionary:")
	check(card_source.find("var card_id: int = _book_card_of(row)", whole_at) > whole_at and card_source.find("if _book_card_of(row) == card_id:") >= 0, "the whole index and the per-card lookup apply the same book check")

	# Nested scene opacity cascade.
	check(SPRITE_SCENE._nested_build_depth == 0, "no nested build outside a scene build")
	var scene_source: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/sprite_scene.gd")
	var inc: int = scene_source.find("_nested_build_depth+=1")
	var conf: int = scene_source.find("var result: Dictionary=nested.configure(", inc)
	var fail_dec: int = scene_source.find("_nested_build_depth-=1", conf)
	var stop_at: int = scene_source.find("nested.stop()", conf)
	var dec: int = scene_source.find("_nested_build_depth-=1", stop_at)
	check(inc >= 0 and conf > inc and fail_dec > conf and fail_dec < stop_at and dec > stop_at, "the nested build is bracketed (configure, seek, stop) and released on rejection")
	check(scene_source.find("if _nested_build_depth==0:_sync_source_display(self,_source_parent_display())") >= 0, "configure cascades only outside a nested build")
	check(scene_source.find("nested._sync_source_display(nested,nested._source_parent_display())") >= 0, "a deferred project mount still cascades its own tree")

	# Read ahead along the motion.
	var screen := Rect2(0, 0, 1000, 600)
	check(RENDERER.read_ahead_rect(screen, Vector2.ZERO) == screen, "standing still reads only the screen")
	var east: Rect2 = RENDERER.read_ahead_rect(screen, Vector2(300, 0))
	check(east == Rect2(0, 0, 1000 + 300 * RENDERER.READ_AHEAD_SECONDS, 600), "moving east reaches 1.2 s ahead (%s)" % str(east))
	var fast: Rect2 = RENDERER.read_ahead_rect(screen, Vector2(-5000, 0))
	check(is_equal_approx(fast.position.x, -RENDERER.READ_AHEAD_MAX) and is_equal_approx(fast.end.x, 1000.0), "a fast run is capped at READ_AHEAD_MAX (%s)" % str(fast))
	check(RENDERER.read_ahead_rect(screen, Vector2(0, 200)).encloses(screen), "the path always holds the screen")
	var renderer_source: String = FileAccess.get_file_as_string("res://scripts/maps/current523_aden_play_renderer.gd")
	check(renderer_source.find("view = view.merge(_read_ahead_path(screen))") >= 0, "atlas requests keep the read-ahead path (finished decodes are not dropped)")
	var ahead_at: int = renderer_source.find("func _read_ahead() -> int:")
	var body: String = renderer_source.substr(ahead_at, renderer_source.find("\nfunc ", ahead_at + 10) - ahead_at)
	check(body.find("if _block_rect(pending).intersects(screen): return 0") >= 0, "read-ahead waits while the screen itself has a pending block")
	check(body.find("READ_AHEAD_DECODE_SLOTS") >= 0 and body.find("MAX_CHUNK_JOBS / 2") >= 0, "read-ahead leaves decode and chunk slots free")
	check(body.find("_request_block_tiles(cell)") >= 0 and body.find("_bake") < 0, "read-ahead only queues reads (no bake)")
	world.free()
	print("SKILL_DRAW_LEVEL_MAP_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
