extends SceneTree
## Season pass daily mission "상점에서 아데나 변신 카드 구매" (Goal type 742
## BuffCardLinmarketBuyAdena, class 1 = the 변신 deck, amount 1) never counted:
## the 상점 sent nothing. Actual Main with the original pack: a 변신 draw paid in
## 아데나 completes it in the same save; another deck, another currency and a
## purchase whose save fails do not; the count survives a reload.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const POLYMORPH_ADENA := 1301
const POLYMORPH_DIAMOND := 1331
const CLOCK := 1798250400
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("PASS_DRAW_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

## Progress of every open pass mission of goal type 742: {token: [class, count]}.
func progress() -> Dictionary:
	var out: Dictionary = {}
	var events: Object = world.unconfirmed523.domains.events
	for token: String in world.unconfirmed523.state.domains.events.get("quest_progress", {}):
		for link: Dictionary in events._quest_goal_links(token.get_slice(":", 1)):
			var goal: Dictionary = events._row("Goal", int(link.GoalID))
			if int(goal.GoalTypeID) == 742: out[token] = [int(goal.GoalClassID), int(world.unconfirmed523.state.domains.events.quest_progress[token].get(str(int(goal.ID)), 0))]
	return out

func close_reveal() -> void:
	if world.hud.is_card_reveal_busy():
		var window: RefCounted = world.hud.original_main_ui_controller.feature_window("card_gacha_result")
		if window != null and window.is_open(): window.close()
		else: world.hud.card_reveal_stage.close_reveal()
		await frames(6)

func buy(id: int) -> Dictionary:
	await close_reveal()
	return world.source_shop.buy(id, 1)

func run() -> void:
	if PRESENCE.definitions():
		root.size = Vector2i(2000, 897)
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		await frames(6)
		if check(QA.enter_game(world), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			world.background_transactions_enabled = false
			pack_ran = true
			world.level = 85
			world.gold = 1000000000
			world.inventory["다이아"] = 500000
			# A day the pass of the original table is open.
			world.unconfirmed523.state.domains.jade_grail.latest_at = CLOCK
			check(world._save_game(true) == OK, "saved")
			await missions()
		world.queue_free()
		await frames()
	print("PASS_ADENA_DRAW_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "pass mission on actual Main")))
	quit(0 if failures.is_empty() else 1)

func missions() -> void:
	check(progress().is_empty(), "nothing counted yet: %s" % progress())
	var bought: Dictionary = await buy(POLYMORPH_DIAMOND)
	check(bought.get("ok", false) and progress().is_empty(), "a 다이아 draw does not count: %s (%s)" % [progress(), str(bought.get("reason", ""))])

	var other: int = 0
	await close_reveal()
	for row: Dictionary in world.source_shop.catalog.rows("MarketPurchase_Korean"):
		var id: int = int(row.ID)
		var quote: Dictionary = world.source_shop.quote(id, 1)
		if quote.get("ok", false) and quote.payment_binding.get("gold", false) and str(quote.get("draw", {}).get("category", "변신")) != "변신": other = id; break
	if check(other > 0, "아데나 draw of another deck is sold"):
		bought = await buy(other)
		evidence["other"] = str(bought.get("name", ""))
		check(bought.get("ok", false) and progress().is_empty() and not world.unconfirmed523.state.event_counters.has("card_buy_adena"), "an 아데나 draw of another deck counts nothing: %s" % str(bought.get("reason", "")))

	var before: Dictionary = world.unconfirmed523.state.duplicate(true)
	var block: String = world.save_path() + ".tmp"
	if FileAccess.file_exists(block): DirAccess.remove_absolute(block)
	check(DirAccess.make_dir_absolute(block) == OK, "the writer is blocked")
	var gold: int = world.gold
	bought = await buy(POLYMORPH_ADENA)
	DirAccess.remove_absolute(block)
	var after: Dictionary = world.unconfirmed523.state.duplicate(true)
	for value: Dictionary in [before, after]: value.domains.jade_grail.erase("latest_at")
	check(not bought.get("ok", true) and world.gold == gold and progress().is_empty() and before == after, "a purchase that was not saved does not count: %s (%s)" % [progress(), str(bought.get("reason", ""))])

	var file: String = FileAccess.get_sha256(world.save_path())
	bought = await buy(POLYMORPH_ADENA)
	var counted: Dictionary = progress()
	evidence["missions"] = counted
	check(bought.get("ok", false) and world.gold < gold and FileAccess.get_sha256(world.save_path()) != file, "아데나 변신 draw bought: %s" % str(bought.get("reason", "")))
	check(not counted.is_empty() and counted.values().all(func(row: Array) -> bool: return row == [1, 1]), "one purchase completes the 변신 mission only: %s" % counted)
	bought = await buy(POLYMORPH_ADENA)
	check(bought.get("ok", false) and progress() == counted, "a second purchase stays at the goal: %s" % progress())

	world._load_game(true)
	await QA.wait_for_aden_source(self, world)
	check(progress() == counted, "the count is in the save: %s" % progress())
