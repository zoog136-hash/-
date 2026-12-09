extends "res://tests/eva_auto_potion523_main_test.gd"

const UNIQUE := 356301
const ORDINARY := 355213
const UNIQUE_WEAPON := 356291
const CONTRADICTORY_TEST_CHARGE := 276903
const TEST_CHARGE := 210454
const HOLY_WATER := 226618
const EFFECTS = preload("res://scripts/loot/source523_item_effects.gd")
const PACK_INPUT = preload("res://tests/pack_profile.gd")
const LAYOUT = preload("res://scripts/ui/reference_layout.gd")
const VISIBLE_SLOT := 7

var reference := ""
var receipt: Dictionary = {}
var evidence: Dictionary = {}

func run() -> void:
	check(STACK.profile({"source_item_class_id": UNIQUE}).is_empty(), "an ID alone cannot activate the reusable scroll")
	check(EFFECTS.ain({"source_item_class_id": CONTRADICTORY_TEST_CHARGE}).is_empty(), "an ID alone cannot establish a charge")
	# Pack launch: the pinned definitions are installed, so the Main part runs.
	var runtime: bool = PACK_INPUT.mode("--runtime" in OS.get_cmdline_user_args())
	if runtime:
		var ready := check(OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/"), "disposable profile") \
			and check(SOURCE.identity().get("source_sha256") == SOURCE.SOURCE_SHA, "pinned original definitions")
		var resume := "--retained-stock" in OS.get_cmdline_user_args()
		ready = ready and check(FileAccess.file_exists(ACCOUNT.DEFAULT_PATH) == resume, "requested fresh or seeded fixture")
		root.size = Vector2i(1280, 574)
		if ready and await start_main():
			await _exercise(resume)
		if is_instance_valid(world):
			world.queue_free()
			await process_frame
	ACCOUNT.session.clear()
	print("NATIVE_UNIQUE_GROWTH_SCROLL_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, runtime, "unique growth scroll on actual Main", "-- --runtime")))
	quit(0 if failures.is_empty() else 1)

func bag_use(item: String) -> bool:
	hud.pointer_transfer.reset_tap_history()
	hud.original_main_ui_controller.close_item_tooltip()
	return await super.bag_use(item)

func _exercise(resume: bool) -> void:
	if not check(is_instance_valid(hud.original_main_ui_controller), "original UI49 Main controller"): return
	world.level = 80
	world.self_mode_enabled = false
	world.ain_service.auto_recharge = false
	var native: Dictionary = world.source_item_definition(UNIQUE).get("native_record", {})
	var profile: Dictionary = STACK.profile(native)
	var spec: Dictionary = profile.get("spec", {})
	var finite: Dictionary = STACK.profile(world.source_item_definition(ORDINARY).get("native_record", {}))
	if not check(profile.get("kind") == "buff" and profile.get("reusable", false)
		and spec.get("buff_class_id") == 93993 and spec.get("duration_seconds") == 1800
		and spec.get("consume_delay_ms") == 500 and spec.get("consume_effect_sprite_id") == 751
		and spec.get("typed_effects") == {"xp":3, "source_manual_blessing_charge_pct":5},
		"the complete original 1800s buff and 500ms reuse are bound to the reusable item"): return
	check(finite.get("kind") == "buff" and not finite.get("reusable", false)
		and finite.get("spec", {}).get("typed_effects") == spec.typed_effects, "same original buff as the finite growth scroll")
	check(STACK.profile(world.source_item_definition(UNIQUE_WEAPON).get("native_record", {})).is_empty(), "separate unique weapon variant stays on its own eligibility rules")
	if resume:
		reference = ref_for(UNIQUE)
		var held: Dictionary = STACK.proof(world, reference.get_slice("@@@", 1))
		if not check(held.get("receipt", {}).get("origin", {}).get("kind") == "qa_growth_followup_old_receipt",
			"loads the receipt actually written while the prior code treated it as storage"): return
		evidence["previous_receipt"] = true
	else:
		if not _grant(UNIQUE, 1): return
		reference = ref_for(UNIQUE)
	var uid: String = reference.get_slice("@@@", 1)
	if not check(not uid.is_empty() and quantity(reference) == 1, "one selected original physical scroll"): return
	receipt = STACK.proof(world, uid).get("receipt", {}).duplicate(true)
	var initial_xp: float = world._active_item_buff_total("xp")
	var initial_charge: int = world._amount_with_ainhasad_charge_bonuses(100)
	var before: String = FileAccess.get_sha256(world.save_path())
	world.quest_service.save_blocked = true
	if not await bag_use(reference): return
	world.quest_service.save_blocked = false
	check(_buff().is_empty() and _same_stock() and FileAccess.get_sha256(world.save_path()) == before,
		"protected save refuses the actual bag action without changes")
	if not await bag_use(reference): return
	check(_buff().get("remaining") == 1800 and world._active_item_buff_total("xp") == initial_xp + 3
		and world._amount_with_ainhasad_charge_bonuses(100) == initial_charge + 5 and _same_stock(),
		"bag action applies both verified effects and retains the receipt")
	if not await _bind(reference, VISIBLE_SLOT): return
	await _pull(VISIBLE_SLOT, 1.0)
	var slot: int = hud.quickslot_index(VISIBLE_SLOT)
	if not check(world.quickslots[slot].get("auto", false), "short downward drag enables AUTO on the physical scroll"): return
	_buff().remaining = 0.05
	await _poll()
	check(is_equal_approx(float(_buff().get("remaining", -1)), 0.05) and _same_stock(), "a live effect cannot be refreshed")
	world._tick_item_buffs(0.06)
	await _poll()
	check(_buff().is_empty() and world.item_use_cooldowns.get("m523:item:356301", 0.0) > 0 and _same_stock(),
		"expiry alone does not bypass the original reuse delay")
	world._set_item_locked(reference, true)
	world._tick_item_buffs(0.5)
	await _poll()
	check(_buff().is_empty() and _same_stock(), "expired unlocked-rule check still preserves a locked scroll")
	world._set_item_locked(reference, false)
	await _poll()
	check(_buff().get("remaining") == 1800 and _same_stock(), "AUTO reapplies the same buff without using up the item")
	if not check(world._save_game(true) == OK, "ordinary play save persists the reused effect and slot"): return
	world._load_game(true)
	await process_frame
	check(_buff().get("duration") == 1800 and world.quickslots[slot].get("auto", false) and _same_stock(),
		"reload restores the exact item, buff and AUTO choice")
	await _settle_slots()
	await _pull(VISIBLE_SLOT, -1.0)
	world._tick_item_buffs(1801.0)
	await _poll()
	check(not world.quickslots[slot].get("auto", true) and _buff().is_empty() and _same_stock(),
		"AUTO off preserves the item after expiry")
	await _controls()

func _grant(id: int, amount: int) -> bool:
	var row: Dictionary = world.source_item_definition(id).get("native_record", {})
	if not check(not row.is_empty(), "verified original row #%d" % id): return false
	return check(INV.commit(world, [{"item_class_id":id, "amount":amount, "bless_raw":1, "enchant":0}],
		{"kind":"qa_unique_growth_scroll"}), "exact physical fixture #%d: %s" % [id, hud.message_label.text])

func _buff() -> Dictionary:
	return world.active_item_buffs.get(reference.get_slice("@@@", 0), {})

func _same_stock() -> bool:
	var held: Dictionary = STACK.proof(world, reference.get_slice("@@@", 1))
	return held.get("remaining") == 1 and held.get("used") == 0 and held.get("receipt") == receipt

func _drag(point: Vector2, delta: Vector2) -> void:
	var input := InputEventScreenDrag.new()
	input.index = 6
	input.position = point
	input.relative = delta
	root.push_input(input, true)

func _bind(item: String, visible: int) -> bool:
	hud.original_main_ui_controller.close_item_tooltip()
	hud.lineage_inventory_ui.disarm_item_action()
	hud.pointer_transfer.reset_tap_history()
	await process_frame
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	var control: Control = view._hits.get(item, {}).get("control")
	var slot: Control = hud.original_quickslot_control(visible)
	if not check(hud.original_inventory_is_open() and is_instance_valid(control) and is_instance_valid(slot)
		and view.hit_at(center(control)).get("reference") == item, "physical bag row and destination are visible"): return false
	var from: Vector2 = center(control)
	var to: Vector2 = center(slot)
	touch(from, true)
	var captured: bool = hud.pointer_transfer.source.get("source_native", false) and hud.pointer_transfer.source.get("id") == item
	await create_timer(LAYOUT.TOUCH_HOLD_SECONDS + 0.08).timeout
	var last := from
	for step: int in range(1, 5):
		var point: Vector2 = from.lerp(to, float(step) / 4.0)
		_drag(point, point - last)
		last = point
		await process_frame
	touch(to, false)
	await _settle_slots()
	var hit: Dictionary = hud.original_quickslot_hit_at(center(hud.original_quickslot_control(visible)))
	var bound: Dictionary = world.quickslots[hud.quickslot_index(visible)]
	evidence["drag"] = {"capture":captured, "assigned":bound.get("instance_id") == item.get_slice("@@@", 1),
		"native":hit.get("source_native", false)}
	if not check(hit.get("source_native", false) and hit.get("entry", {}).get("instance_id") == item.get_slice("@@@", 1),
		"bag drag binds the exact physical ID on the original quickslot"): return false
	hud.toggle_inventory()
	await process_frame
	return true

func _settle_slots() -> void:
	for frame: int in range(4):
		await process_frame

func _pull(visible: int, direction: float) -> void:
	var point: Vector2 = center(hud.original_quickslot_control(visible))
	var delta := Vector2(0, direction * (LAYOUT.AUTO_PULL_DISTANCE + 2.0))
	touch(point, true)
	await process_frame
	_drag(point + delta, delta)
	await process_frame
	touch(point + delta, false)
	await _settle_slots()

func _poll() -> void:
	await process_frame
	poll()

func _controls() -> void:
	if not _grant(ORDINARY, 2) or not _grant(HOLY_WATER, 2): return
	var ordinary := ref_for(ORDINARY)
	if not await bag_use(ordinary): return
	check(quantity(ordinary) == 1 and _same_stock(), "the finite scroll still costs one and the reusable one remains independent")
	hud.refresh_inventory(world.inventory)
	var before: String = FileAccess.get_sha256(world.save_path())
	for id: int in [CONTRADICTORY_TEST_CHARGE, TEST_CHARGE]:
		var definition: Dictionary = world.source_item_definition(id)
		var record: Dictionary = definition.get("native_record", {})
		check(not record.is_empty() and STACK.storage_exclusion(definition.get("original_item", {})) == "source_test_name_marker",
			"the original ItemClass explicitly marks #%d as a test row" % id)
		check(EFFECTS.ain(record).is_empty() and STACK.profile(record).is_empty()
			and world._quickslot_auto_item_spec(str(record.get("name", "")), record).is_empty(),
			"exact charge ownership and AUTO both reject test row #%d" % id)
		check(not INV.quote_grant(world, {"item_class_id":id, "amount":1, "bless_raw":1, "enchant":0}).get("ok", false)
			and FileAccess.get_sha256(world.save_path()) == before, "the normal supplier refuses test stock #%d without writing" % id)
	var water := ref_for(HOLY_WATER)
	check(not world._quickslot_auto_allowed({"kind":"item","id":water.get_slice("@@@", 0), "instance_id":water.get_slice("@@@", 1)}),
		"EXP charge stays manual")
	world.ain_service.blessing = 0
	var exact: Dictionary = EFFECTS.ain(STACK.proof(world, water.get_slice("@@@", 1)).get("record", {}))
	var exp_gain: int = EFFECTS.twilight_experience(EFFECTS.source_experience(exact, world.level))
	world.experience = 0
	world.exp_need = maxi(world.exp_need, exp_gain + 1)
	if not await bag_use(water): return
	check(exp_gain > 0 and quantity(water) == 1 and world.experience == exp_gain and world.ain_service.blessing > 0,
		"actual Holy Water bag use retains its original EXP, charge and one-unit debit")
	world.experience = world.exp_need - 1
	var level_before: int = world.level
	var points_before: int = world.stat_points
	var full_before: int = world.hud_publish_counts.full
	if not await bag_use(water): return
	var physical_id: String = water.get_slice("@@@", 1)
	check(world.level == level_before + 1 and world.stat_points == points_before + 1 and world.experience == exp_gain - 1,
		"Holy Water at the level boundary applies the exact EXP and stat point")
	check(world.hud_publish_counts.full == full_before + 1 and hud.character_state.get("level") == world.level
		and not hud.character_state.get("item_instances", {}).has(physical_id) and not world.item_instances.has(physical_id),
		"one HUD publish reflects the new level and the last physical unit leaving the bag")
	world._load_game(true)
	check(world.level == level_before + 1 and world.experience == exp_gain - 1 and not world.item_instances.has(physical_id),
		"the new level and last debit survive reload")
