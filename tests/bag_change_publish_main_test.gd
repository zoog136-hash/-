extends SceneTree
## After a transaction that changed only items that are not worn, the HUD keeps
## the stats of its last full publish (world.publish_bag_change_hud). Actual
## Main: for each change, everything the HUD holds and shows must be what a
## full publish of the same state gives, from the first publish after the
## change; whatever can move a stat must still take the full publish.
const QA = preload("res://tests/qa_class_selection.gd")
const BAG := 60
var checks: int = 0
var failures: Array[String] = []
var world: Node

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("BAG_CHANGE_PUBLISH_FAIL: ", label)
	return ok

func item(index: int) -> Dictionary:
	return {"name": "시험 물건 %d" % index, "level": index % 3, "element": "", "record": {"name": "시험 물건 %d" % index, "slot": "ring", "type": "반지", "atk": index}}

## State and every text on screen (also in hidden panels), by node path.
func shown() -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in world.hud.character_state: out["state." + str(key)] = JSON.stringify(world.hud.character_state[key], "", true, true)
	if world.hud.get("hp_bar") != null: out["hp_bar"] = [world.hud.hp_bar.value, world.hud.hp_bar.max_value]
	out["player"] = JSON.stringify(world.hud.get("_player_values"))
	var nodes: Array = [world.hud]
	while not nodes.is_empty():
		var node: Node = nodes.pop_back()
		nodes.append_array(node.get_children())
		if node is Label or node is Button or node is RichTextLabel or node is LineEdit: out[str(world.hud.get_path_to(node))] = [node.text, node.visible]
	if is_instance_valid(world.title_badge): out["title"] = [world.title_badge.text, world.title_badge.visible]
	return out

func differences(a: Dictionary, b: Dictionary) -> Array:
	var out: Array = []
	for key: Variant in a:
		if not b.has(key) or a[key] != b[key]: out.append(key)
	for key: Variant in b:
		if not a.has(key): out.append(key)
	return out

## Makes `change` on a staged copy, publishes it, and compares with a full
## publish of the same state. `light`: which publish it has to be.
func publish(label: String, light: bool, change: Callable) -> void:
	world._update_hud()
	var staged: Dictionary = world.item_instances.duplicate(true)
	var bag: Dictionary = world.inventory.duplicate(true)
	change.call(staged, bag)
	world.item_instances = staged
	world.inventory = bag
	world.mark_ownership_changed()
	var full: int = world.hud_publish_counts.full
	var stats: int = world.hud_publish_counts.stat_snapshots
	world.publish_bag_change_hud()
	check((world.hud_publish_counts.full == full) == light, "%s takes the %s publish" % [label, "bag" if light else "full"])
	check((world.hud_publish_counts.stat_snapshots == stats) == light, "%s: stats derived again only by the full one" % label)
	var first: Dictionary = shown()
	check(first["state.item_instances"] == JSON.stringify(world.item_instances, "", true, true), label + ": the shown bag is the new one at once")
	world._update_hud()
	var again: Array = differences(first, shown())
	check(again.is_empty(), "%s: same as a full publish (differs: %s)" % [label, str(again.slice(0, 8))])

func remove(uid: String) -> Callable:
	return func(staged: Dictionary, bag: Dictionary) -> void:
		bag.erase(staged[uid].name)
		staged.erase(uid)

func bag_changes() -> void:
	publish("a sold item", true, remove("bag-3"))
	publish("money received", true, func(staged: Dictionary, bag: Dictionary) -> void:
		remove("bag-4").call(staged, bag)
		world.gold += 12345)
	publish("an enhanced bag item", true, func(staged: Dictionary, _bag: Dictionary) -> void: staged["bag-5"].level = 7)
	publish("a changed bag record", true, func(staged: Dictionary, _bag: Dictionary) -> void: staged["bag-6"].record.atk = 900)
	publish("a new item", true, func(staged: Dictionary, bag: Dictionary) -> void:
		staged["bag-new"] = item(300)
		bag["시험 물건 300"] = 1)
	publish("a used stack", true, func(_staged: Dictionary, bag: Dictionary) -> void: bag["시험 재료"] = 4)
	publish("hp and mp", true, func(_staged: Dictionary, _bag: Dictionary) -> void:
		world.hp = maxi(1, world.hp - 3)
		world.mp = maxi(0, world.mp - 2))
	publish("a new lock", true, func(_staged: Dictionary, _bag: Dictionary) -> void: world.ui_preferences["item_locks"] = {"bag-7": true})
	world.hud.toggle_inventory()
	publish("an open bag", true, remove("bag-8"))
	world.hud.toggle_inventory()

func stat_changes() -> void:
	publish("an enhanced worn item", false, func(staged: Dictionary, _bag: Dictionary) -> void: staged["worn-1"].level = 9)
	publish("a changed worn record", false, func(staged: Dictionary, _bag: Dictionary) -> void: staged["worn-1"].record.atk = 77)
	publish("a changed worn option", false, func(staged: Dictionary, _bag: Dictionary) -> void: staged["worn-1"].element = "불")
	publish("another worn entry", false, func(_staged: Dictionary, _bag: Dictionary) -> void:
		world.equipped_items = world.equipped_items.duplicate()
		world.equipped_items["ring1"] = world.equipped_items["ring1"].duplicate(true))
	publish("an item taken off", false, func(_staged: Dictionary, _bag: Dictionary) -> void:
		world.equipped_items = world.equipped_items.duplicate()
		world.equipped_items["ring1"] = {})
	wear()
	# Domination stones of slots 2 and 3 are worn, but not in equipped_items.
	var slots: Array = world.domination_stones.state.slots
	world.domination_stones.state.slots = ["bag-12", ""]
	publish("a worn domination stone changed", false, func(staged: Dictionary, _bag: Dictionary) -> void: staged["bag-12"].level = 8)
	publish("a worn domination stone removed", false, remove("bag-12"))
	world.domination_stones.state.slots = slots
	publish("the last worn arrows leave the bag", false, func(_staged: Dictionary, _bag: Dictionary) -> void:
		world.hud.character_state["weapon_ammo"] = "시험 화살")
	publish("a level", false, func(_staged: Dictionary, _bag: Dictionary) -> void: world.level += 1)
	publish("a stat point", false, func(_staged: Dictionary, _bag: Dictionary) -> void: world.stat_points += 1)
	publish("a pending stat refresh", false, func(_staged: Dictionary, _bag: Dictionary) -> void: world.stat_hud_refresh_pending = true)
	publish("a buff that ended for another of its group", false, func(_staged: Dictionary, _bag: Dictionary) -> void: world._buff_group_changed())
	publish("changed equipment records", false, func(_staged: Dictionary, _bag: Dictionary) -> void: world.equipment_records_dirty = true)
	publish("equipment that was read again after a change", false, func(_staged: Dictionary, _bag: Dictionary) -> void:
		world._invalidate_equipment_static()
		world._effective_max_hp())
	publish("a possession effect", false, func(_staged: Dictionary, _bag: Dictionary) -> void:
		world.item_possession523._carry_totals = {"melee_damage": 3}
		world.item_possession523._carry_ms = Time.get_ticks_msec() + 100000)
	world.item_possession523._carry_ms = -100000
	publish("a held title", false, func(_staged: Dictionary, _bag: Dictionary) -> void:
		world.item_appellation523._active = {"id": 5, "name": "시험 칭호", "priority": 1, "values": {"def": 4}}
		world.item_appellation523._checked_ms = Time.get_ticks_msec() + 100000)
	world.item_appellation523._checked_ms = -100000
	# The weight moves no stat; the 83% limit reads the published weight.
	publish("a bag above the weight limit", true, func(_staged: Dictionary, bag: Dictionary) -> void: bag["시험 재료"] = 90000000)
	check(world.over_attack_weight(), "above the limit from the bag publish")
	publish("and back", true, func(_staged: Dictionary, bag: Dictionary) -> void: bag["시험 재료"] = 4)
	check(not world.over_attack_weight(), "and below it again")
	var selected: Variant = world.combinations.progress.selected_id
	world.combinations.progress.selected_id = 1
	publish("a selected combination without effect, as shown", true, remove("bag-9"))
	publish("a combination that is no longer the shown one", false, func(staged: Dictionary, bag: Dictionary) -> void:
		world._published_combination = 1
		remove("bag-11").call(staged, bag))
	world.combinations.progress.selected_id = selected
	# The bag replaced in place has no "before" to compare the worn items with.
	world._update_hud()
	var full: int = world.hud_publish_counts.full
	world.item_instances["worn-1"].level = 2
	world.publish_bag_change_hud()
	check(world.hud_publish_counts.full == full + 1, "a bag edited in place takes the full publish")
	world.bag_change_publish_enabled = false
	publish("with the switch off", false, remove("bag-10"))
	world.bag_change_publish_enabled = true

## A refused blessing publishes nothing (what a paid one publishes needs the
## original scroll: enhance_results_main_test).
func refused_blessing() -> void:
	world.inventory["축복 부여 주문서 (각인)"] = 5
	world._update_hud()
	var before: Dictionary = world.hud_publish_counts.duplicate()
	world._on_blessing_target_requested("축복 부여 주문서 (각인)", "시험 물건 20@@@없는 장비")
	check(world.hud_publish_counts == before and int(world.inventory["축복 부여 주문서 (각인)"]) == 5, "a refused blessing pays and publishes nothing")

func wear() -> void:
	world.equipped_items = world.equipped_items.duplicate()
	var worn: Dictionary = world.item_instances["worn-1"].record.duplicate(true)
	worn["instance_id"] = "worn-1"
	world.equipped_items["ring1"] = worn
	world._invalidate_equipment_static()

func run() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for index: int in 3: await process_frame
	if not check(QA.enter_game(world), "the class confirmation enters the game"): return finish()
	world.set_process(false)
	var instances: Dictionary = {"worn-1": item(1000)}
	var bag: Dictionary = {"시험 물건 1000": 1, "시험 재료": 5}
	for index: int in BAG:
		instances["bag-%d" % index] = item(index)
		bag["시험 물건 %d" % index] = 1
	world.item_instances = instances
	world.inventory = bag
	world.mark_ownership_changed()
	wear()
	bag_changes()
	stat_changes()
	refused_blessing()
	finish()

func finish() -> void:
	print("BAG_CHANGE_PUBLISH_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	if world != null: world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
