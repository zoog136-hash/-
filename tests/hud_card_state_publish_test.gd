extends SceneTree
## A full HUD publish hands the card ledger to the HUD only when it changed
## (523.1250 phone: hud.publish_cards up to 1.4 s; export_state() deep-copied
## every acquisition receipt and the HUD copied and compared it again on every
## full publish). Checks that:
##   * an unchanged ledger skips the copy, and the HUD state stays equal to
##     card_draw_fusion.export_state();
##   * every kind of change (owned, spare, pity, receipts, pending) still
##     reaches the HUD on the next full publish;
##   * a HUD state replaced by another writer is republished;
##   * the publish_cards stage no longer grows with the receipt count.
##   godot --headless --path <repo> --script res://tests/hud_card_state_publish_test.gd
const QA = preload("res://tests/qa_class_selection.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const RECEIPTS: int = 4000
const RUNS: int = 9
const WARMUP_RUNS: int = 3
const PAIRED_RUNS: int = 21
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("HUD_CARD_STATE_PUBLISH_FAIL: " + label)

func _initialize() -> void: call_deferred("_run")

func _publish_once_ms(world: Node) -> float:
	FRAME_HITCH._details.erase("hud.publish_cards")
	world._update_hud()
	var row: Variant = FRAME_HITCH._details.get("hud.publish_cards")
	return float(row[0]) / 1000.0 if row is Array else 0.0

func _export_once_ms(fusion: TwilightCardDrawFusion) -> float:
	var started: int = Time.get_ticks_usec()
	fusion.export_state()
	return float(Time.get_ticks_usec() - started) / 1000.0

func _median(times: Array) -> float:
	var sorted: Array = times.duplicate()
	sorted.sort()
	return snappedf(sorted[sorted.size() / 2], 0.001)

func _cards_ms(world: Node) -> float:
	var times: Array = []
	for i: int in RUNS:
		times.append(_publish_once_ms(world))
	return _median(times)

## Wall-clock noise on shared CI runners (a stall during one series but not
## the other) made the publish-vs-export comparison flip. Both costs are now
## measured under the same conditions: warm-up runs are discarded, publish and
## export alternate in one loop so a slow stretch hits both, and the cheapest
## run of each (the cost without interruptions) is compared. Medians are
## still reported.
func _paired_ms(world: Node, fusion: TwilightCardDrawFusion) -> Dictionary:
	for i: int in WARMUP_RUNS:
		_publish_once_ms(world)
		_export_once_ms(fusion)
	var publish: Array = []
	var exports: Array = []
	for i: int in PAIRED_RUNS:
		publish.append(_publish_once_ms(world))
		exports.append(_export_once_ms(fusion))
	return {"publish_min": snappedf(publish.min(), 0.001), "export_min": snappedf(exports.min(), 0.001),
		"publish_median": _median(publish), "export_median": _median(exports)}

func _same(world: Node) -> bool:
	return world.hud.card_collection_state == world.card_draw_fusion.export_state()

func _run() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for i: int in 3: await process_frame
	check(QA.enter_game(world), "the class confirmation enters the game")
	world.set_process(false)
	var fusion: TwilightCardDrawFusion = world.card_draw_fusion
	var category: String = str(fusion.owned.keys()[0]) if not fusion.owned.is_empty() else "변신"
	world._update_hud()
	check(_same(world), "the first publish shows the ledger")
	var small_ms: float = _cards_ms(world)
	for i: int in RECEIPTS:
		fusion.source_card_receipts.append({"category": category, "id": "card_%d" % (i % 700), "receipt_id": "r%d" % i,
			"source_sha256": "0123456789abcdef0123456789abcdef", "quantity": 1, "reward_id": i})
	for i: int in 700:
		if not fusion.owned.has(category): fusion.owned[category] = {}
		fusion.owned[category]["card_%d" % i] = true
	world._update_hud()
	check(_same(world), "a grown ledger is published")
	var shown: Dictionary = world.hud.card_collection_state
	var skipped_before: int = int(FRAME_HITCH._counters.get("hud.card_state_unchanged", 0))
	world._update_hud()
	check(is_same(world.hud.card_collection_state, shown) and _same(world), "an unchanged ledger keeps the published HUD state")
	check(int(FRAME_HITCH._counters.get("hud.card_state_unchanged", 0)) == skipped_before + 1, "an unchanged ledger skips the copy")
	# The unchanged publish against the copy the previous publish made every
	# time (it then copied it again in the HUD and compared both), measured
	# under the same load.
	var paired: Dictionary = _paired_ms(world, fusion)
	var big_ms: float = float(paired["publish_min"])
	var export_ms: float = float(paired["export_min"])
	# Every kind of change still reaches the HUD.
	var edits: Array[Callable] = [
		func() -> void: fusion.owned[category]["card_new"] = true,
		func() -> void: fusion.owned[category].erase("card_3"),
		func() -> void:
			if not fusion.spare.has(category): fusion.spare[category] = {}
			fusion.spare[category]["card_5"] = int(fusion.spare[category].get("card_5", 0)) + 1,
		func() -> void:
			if not fusion.pity.has(category): fusion.pity[category] = {}
			fusion.pity[category]["희귀"] = int(fusion.pity[category].get("희귀", 0)) + 3,
		func() -> void: fusion.source_card_receipts[17]["quantity"] = 2,
		func() -> void: fusion.source_card_receipts.append({"receipt_id": "late"}),
		func() -> void: fusion.pending_acquisition_confirmation[category] = {"card_9": true},
	]
	var index: int = 0
	for edit: Callable in edits:
		edit.call()
		world._update_hud()
		check(_same(world), "change %d reaches the HUD" % index)
		index += 1
	# Another writer replaced the HUD state: the next publish restores it.
	world.hud.card_collection_state = {}
	world._update_hud()
	check(_same(world), "a replaced HUD state is published again")
	world.hud.set_card_collection_state({"owned": {}})
	world._update_hud()
	check(_same(world), "a HUD state set by another caller is published again")
	check(big_ms < export_ms * 0.5, "an unchanged %d-receipt ledger costs less than half of one ledger copy (fastest %.3f ms vs export %.3f ms; median %.3f vs %.3f)" % [RECEIPTS, big_ms, export_ms, float(paired["publish_median"]), float(paired["export_median"])])
	print("HUD_CARD_STATE_PUBLISH_RESULT " + JSON.stringify({"checks": checks, "failures": failures,
		"publish_cards_ms": {"small_ledger": small_ms, "receipts_%d" % RECEIPTS: big_ms}, "ledger_export_ms": export_ms,
		"paired_ms": paired}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
