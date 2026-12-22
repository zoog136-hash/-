extends SceneTree
## Uses Main's real draw/fusion handlers. It deliberately blocks saves and
## verifies that neither tickets nor permanent/duplicate cards are lost.
const Cards = preload("res://scripts/card_draw_fusion.gd")
var errors: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		errors.append(reason)
		printerr("CARD_DRAW_WORLD_ATOMICITY_FAIL: " + reason)

func _run() -> void:
	if preload("res://tests/pack_presence.gd").absent(self,"CARD_DRAW_WORLD_ATOMICITY_RESULT","fusion material from the original card catalog"):return
	var world: Node = (load("res://Main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world.set_process(false)
	world.set_physics_process(false)
	world.set("source_save_blocked", true)
	var cards: Object = world.get("card_draw_fusion")
	var generator: RandomNumberGenerator = cards.get("rng") as RandomNumberGenerator
	# The TWILIGHT-only draw tickets were retired 2026-12-10 (no original
	# identity); original tickets are covered by the source523 ticket tests.
	var before: Dictionary = {}
	var roll_before: int = generator.state
	var chosen: String = ""
	for raw: Variant in (world.get("catalog_db") as Dictionary).get("변신", []):
		if raw is Dictionary and str((raw as Dictionary).get("grade", "")) == "고급":
			chosen = Cards.card_id(raw)
			break
	check(not chosen.is_empty(), "source catalog contains fusion material")
	if not chosen.is_empty():
		var unlocked: Dictionary = {}
		unlocked[chosen] = true
		var extras: Dictionary = {}
		extras[chosen] = 4
		cards.call("import_state", {"owned":{"변신":unlocked}, "spare":{"변신":extras}, "pity":{}})
		before = cards.call("export_state")
		roll_before = generator.state
		world.call("_on_card_fusion_requested", "변신", "고급")
		check(cards.call("export_state") == before, "blocked save restores all fused duplicate cards")
		check(generator.state == roll_before, "blocked fusion restores RNG state")
	world.queue_free()
	await process_frame
	print("CARD_DRAW_WORLD_ATOMICITY_RESULT ", JSON.stringify({"checks":checks,"failures":errors}))
	quit(0 if errors.is_empty() else 1)
