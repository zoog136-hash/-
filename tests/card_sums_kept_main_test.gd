extends SceneTree
## Every hit added up the worn cards, the collections, the growth and the half
## elixir again for each stat it asked for (world.gd _catalog_stat_sum). Now that
## part is kept until one of them changes. Actual Main: after every change the
## kept sum is the one added up anew, and unchanged cards are added up once.
## With the original pack the original cards are worn too.
const QA = preload("res://tests/qa_class_selection.gd")
const KEYS: Array[String] = ["mpFlat", "sp", "weightBonus", "pve_damage_reduction", "pve_damage_reduction_pct", "potionHealFlat", "potionHealPct", "castSpeed", "strFlat", "dexFlat",
	"conFlat", "intFlat", "dthFlat", "atk", "hpFlat", "damage_reduction_ignore", "skillCooldownPct", "pve_melee_hit", "pve_ranged_hit", "pve_magic_hit", "pve_melee_damage", "attackSpeed", "moveSpeed", "def", "mr"]
var checks: int = 0
var failures: Array[String] = []
var world: Node

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("CARD_SUMS_KEPT_FAIL: ", label)

func _initialize() -> void:
	run.call_deferred()

func sums() -> Array:
	return KEYS.map(func(key: String) -> int: return world._catalog_stat_sum(key))

func anew() -> Array:
	world.card_sums_kept = false
	var result: Array = sums()
	world.card_sums_kept = true
	return result

## Outside a scope, in one, and in a second one: always what is added up anew.
func same(label: String) -> Array:
	var fresh: Array = anew()
	var out: Array = [sums()]
	for turn: int in 2:
		world._stat_memo_begin()
		out.append(sums())
		world._stat_memo_end()
	check(out == [fresh, fresh, fresh], "%s: %s, added up anew %s" % [label, str(out), str(fresh)])
	return fresh

func changes() -> void:
	var start: Array = same("the start")
	var built: int = world.card_sum_builds
	for turn: int in 5: same("nothing changed")
	check(world.card_sum_builds == built, "unchanged cards are added up once: %d more" % (world.card_sum_builds - built))
	# Unannounced, as after a save that failed to load: a new table of totals.
	var collected: Dictionary = world.equipment_collections.totals
	world.equipment_collections.totals = {"max_mp:flat":41, "weight_bonus:flat":7}
	check(same("equipment collections") != start, "the equipment collections count")
	world.equipment_collections.totals = collected
	check(same("equipment collections as before") == start, "and no longer")
	var cards: Dictionary = world.card_collections.totals
	world.card_collections.totals = {"sp:flat":3, "potion_heal:flat":5, "max_mp:flat":9}
	world.card_collections.revision += 1
	check(same("card collections") != start, "the card collections count")
	world.card_collections.totals = cards
	world.card_collections.revision += 1
	check(same("card collections as before") == start, "and no longer")
	var growth: Dictionary = world.growth.totals
	world.growth.totals = {"max_mp:flat":13, "potion_flat:flat":2}
	world._invalidate_equipment_static()
	check(same("growth") != start, "the growth counts")
	world.growth.totals = growth
	world._invalidate_equipment_static()
	check(same("growth as before") == start, "and no longer")
	# A pass reward ends by the clock, without any mark: never kept.
	built = world.card_sum_builds
	world.unconfirmed523.totals["max_mp:flat"] = float(world.unconfirmed523.totals.get("max_mp:flat", 0)) + 6.0
	check(same("a pass reward") != start, "a pass reward counts at once")
	world.unconfirmed523.totals["max_mp:flat"] = float(world.unconfirmed523.totals["max_mp:flat"]) - 6.0
	check(same("a pass reward ended") == start and world.card_sum_builds == built, "and ends at once, with nothing added up again")
	var level: int = world.level
	world.level = level + 7
	same("another level")
	world.level = level
	same("the level as before")
	check(world.card_sum_builds == built + 2, "a level is a change: %d" % (world.card_sum_builds - built))
	# Until the half elixir's original is found, each read asks for it again.
	var elixir: Dictionary = world.half_elixir.state
	world.half_elixir.state = elixir.merged({"source_sha256":"0".repeat(64)}, true)
	check(not world._elixir_source_known(), "an original not found yet")
	same("an elixir without its original")
	world.half_elixir.state = elixir
	same("the elixir as before")

## Wears original cards of every deck, owned, then lost, then owned again.
func originals() -> int:
	var worn: int = 0
	var before: Dictionary = world.equipped_catalog.duplicate()
	for category: String in ["변신", "마법인형", "성물"]:
		var tried: int = 0
		for row: Variant in world.catalog_db.get(category, []):
			if not row is Dictionary or row.get("source_snapshot", "") != "patch523": continue
			tried += 1
			if tried % 9 != 0: continue
			if tried > 270: break
			var card: String = world.CARD_DRAW_FUSION.card_id(row)
			var owned: Dictionary = world.card_draw_fusion.owned.get_or_add(category, {})
			owned[card] = true
			world.card_collections.invalidate()
			world.equipped_catalog[category] = row.duplicate(true) # No mark: the entry itself is compared.
			var with_card: Array = same("%s %s" % [category, row.get("name", "")])
			owned.erase(card)
			var without: Array = same("%s %s lost" % [category, row.get("name", "")])
			if with_card != without: worn += 1
			owned[card] = true
			check(same("%s %s owned again" % [category, row.get("name", "")]) == with_card, "%s: the same card gives the same again" % row.get("name", ""))
	world.equipped_catalog = before
	world._invalidate_equipment_static()
	same("the first cards again")
	return worn

func run() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -1e9
	check(QA.enter_game(world), "actual Main started")
	for i: int in 4: await process_frame
	changes()
	var worn: int = originals()
	var installed: bool = not world.CURRENT523_DEFINITION_ROWS.verified_key().is_empty()
	check(worn > 0 or not installed, "original cards gave stats: %d" % worn)
	world.queue_free()
	await process_frame
	print("CARD_SUMS_KEPT_RESULT ", JSON.stringify({"checks":checks, "original_cards":worn, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
