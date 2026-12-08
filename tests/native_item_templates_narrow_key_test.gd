extends SceneTree
## Standalone (no original): the native item templates (and the player
## profiles, skill-book contracts, monster book and startup weight index) use a narrow producer
## key (current523_bake_producers.gd "native_item_templates") instead of the
## global code key, so an OTA that changes only unrelated scripts keeps the
## phone's templates (item_register no longer rebuilds ~34,700 items). The
## declared inputs must reach no world/HUD/player/monster script, and the
## runtime "is this a monster" checks that used to name the class still hold.
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")
const DEPENDENCIES = preload("res://scripts/resources/current523_bake_dependencies.gd")
const PRODUCERS = preload("res://scripts/resources/current523_bake_producers.gd")
const PROJECTION = preload("res://scripts/loot/current523_native_item_projection.gd")
const SPELLS = preload("res://scripts/crafting/patch523_equipment_spells.gd")
const SKILLS = preload("res://scripts/skills/player_skills523.gd")
const ROOT := "res://scripts/loot/current523_native_item_projection.gd"
const OTHERS := {"player_original_profiles523": "res://scripts/skills/player_skills523.gd", "shop_skill_book_contracts523": "res://scripts/shop/source523_skill_books.gd", "monsterbook523": "res://scripts/monsterbook/monsterbook523.gd", "world_initial_item_weights": "res://scripts/loot/item_weight_index523.gd"}
const RUNTIME_ONLY := ["res://scripts/world.gd", "res://scripts/monster.gd", "res://scripts/player.gd", "res://scripts/ui/renewal_hud.gd", "res://Main.tscn"]
var checks: int = 0
var failures: Array[String] = []

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition: failures.append(label); printerr("NATIVE_TEMPLATES_NARROW_KEY_FAIL: ", label)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var entry: Dictionary = PRODUCERS.PRODUCERS.get(PROJECTION.TEMPLATE_BAKE, {})
	check(entry.get("roots") == [ROOT], "templates are a declared producer rooted at the projection")
	var scan: Dictionary = DEPENDENCIES.closure([ROOT])
	check((scan.unreadable as PackedStringArray).is_empty(), "every input is readable in the editor/tests")
	check(PackedStringArray(entry.get("files", [])) == scan.files, "the shipped file list equals a fresh scan (%d files)" % scan.files.size())
	for path: String in RUNTIME_ONLY:
		check(not (scan.files as PackedStringArray).has(path), "the template inputs do not include " + path)
	check(scan.files.size() < 400, "the inputs are a narrow set, not the whole game (%d)" % scan.files.size())
	# The other producers moved off the global key with it (same rules).
	for producer: String in OTHERS:
		var other_entry: Dictionary = PRODUCERS.PRODUCERS.get(producer, {})
		var other_scan: Dictionary = DEPENDENCIES.closure(other_entry.get("roots", []))
		check(other_entry.get("roots") == [OTHERS[producer]] and PackedStringArray(other_entry.get("files", [])) == other_scan.files, "%s: declared and current (%d files)" % [producer, other_scan.files.size()])
		for path: String in RUNTIME_ONLY:
			check(not (other_scan.files as PackedStringArray).has(path), "%s inputs do not include %s" % [producer, path])
		check(BAKE.producer_code_key(producer).length() == 64 and BAKE.producer_key_reasons.get(producer) == "narrow:verified", producer + " key is narrow")
	var code: String = BAKE.producer_code_key(PROJECTION.TEMPLATE_BAKE)
	check(code.length() == 64 and BAKE.producer_key_reasons.get(PROJECTION.TEMPLATE_BAKE) == "narrow:verified", "the producer code key is narrow (%s)" % str(BAKE.producer_key_reasons.get(PROJECTION.TEMPLATE_BAKE)))
	check(code != BAKE.global_code_key(), "the narrow code key is not the global one")
	# The key composition: verified original + schema + narrow code.
	var expected: String = BAKE.producer_key_from(PROJECTION.TEMPLATE_BAKE, PROJECTION.TEMPLATE_BAKE, PROJECTION.TEMPLATE_SCHEMA, "original-key", code)
	check(expected == BAKE.producer_key(PROJECTION.TEMPLATE_BAKE, PROJECTION.TEMPLATE_BAKE, PROJECTION.TEMPLATE_SCHEMA, "original-key"), "producer_key uses the narrow code")
	# Runtime monster checks keep their meaning without naming the class.
	# Read as text: loading monster.gd alone in a fresh checkout re-enters
	# Monster.tscn while the script is still loading.
	check(FileAccess.get_file_as_string("res://scripts/monster.gd").contains("func is_twilight_monster() -> bool:\n\treturn true"), "monsters carry the marker")
	var other := Node2D.new()
	check(not other.has_method("is_twilight_monster"), "other nodes do not")
	check(not SKILLS.target_allowed({"source523": {"target_kind": "Enemy"}}, null), "target_allowed still refuses a missing target")
	other.free()
	# The weight index rule moved out of world.gd unchanged in behaviour.
	var weights := preload("res://scripts/loot/item_weight_index523.gd")
	var rules := {"type_defaults": {"무기": 7}, "overrides": {"고정": 0}, "source_weight_policy": {}, "original_weight_names": {}}
	var index := {}
	for record: Dictionary in [{"name": "칼", "type": "무기"}, {"name": "고정", "type": "무기"}, {"name": "", "type": "무기"}, {"name": "골드", "slot": "currency", "weight": 0}]:
		check(weights.index_entry(record, rules, index), "weight entry accepted: " + str(record.get("name")))
	check(index.get("고정") == 7 and not index.has("") and index.get("골드") == 0 and index.get("칼") == 7, "weights follow the type default / override / currency rules (%s)" % str(index))
	check(FileAccess.get_file_as_string("res://scripts/world.gd").contains("_weight_code_key()])"), "the world weight bake key uses the narrow producer code")
	print("NATIVE_TEMPLATES_NARROW_KEY_RESULT " + JSON.stringify({"checks": checks, "failures": failures, "files": scan.files.size()}))
	quit(0 if failures.is_empty() else 1)
