extends SceneTree
## Real Main + original pack: worn 523 gear with the original death stat
## (ItemBonus BonusType 3103, KarmaDeath) reduces the experience lost on a
## real death. 523 items are projected as "m523:item:<ItemClass ID>" with the
## name "<original> · 원본#<ID>"; the death rules matched only plain numeric IDs,
## so every 523 item gave 0 and the player lost the full amount.
## - three real items give the sum of their original values;
## - each worn item counts once (two slots, same physical item), carried gear
##   gives nothing, the existing cap (ConstantData 52691) still applies;
## - an old plain-number item still counts;
## - every catalogued death-stat item resolves in each bless state the game
##   creates (1/2/3) and after a save round trip;
## - the same death (level, experience, place) loses less with the gear on;
## - the original popup shows 손실 방어 and the reduced loss;
## - item loss stays off: with the roll forced, nothing is selected or lost.
## The 1% per point and the caps are the existing local policy, unchanged.
## Without the pack it reports a skip.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const FRESH = preload("res://tests/support/fresh_start.gd")
const NamedTree = preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const DeathPopup = preload("res://scripts/ui/original_ui/source_main_death_popup.gd")
const OPEN_MSEC: int = 180000
const LEVEL: int = 60
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var aside: Dictionary = {}
var ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("DEATH_STAT_NATIVE_FAIL ", label)
	return ok

func frames(count: int = 3) -> void:
	for i: int in count: await process_frame

func number(sid: String) -> String:
	return sid.trim_prefix("m523:item:") if sid.begins_with("m523:item:") else ""

func node_of(popup: RefCounted, suffix: String) -> Node:
	var located: Dictionary = NamedTree.locate(popup.scene(), popup.last_result.out, suffix)
	return located.player.source_nodes.get(located.offset) if located.get("ok", false) else null

func shown(popup: RefCounted, suffix: String) -> bool:
	var node: Node = node_of(popup, suffix)
	return node is CanvasItem and (node as CanvasItem).is_visible_in_tree()

func text_of(popup: RefCounted, suffix: String) -> String:
	var node: Node = node_of(popup, suffix)
	if node == null or not node.has_meta("source_text"): return ""
	return str(node.get_meta("source_text").original_options.get("text", ""))

func run() -> void:
	if not PRESENCE.definitions():
		finish(null); return
	root.size = Vector2i(1280, 720)
	aside = FRESH.set_aside()
	check(not aside.has("error"), "the profile's earlier save is set aside: %s" % str(aside.get("error", "")))
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000
	if not check(QA.enter_game(world), "actual Main enters"): finish(world); return
	var started: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < OPEN_MSEC and not (world.current523_aden_source_active() and is_instance_valid(world.hud.get("original_main_ui_controller"))):
		await process_frame
	if not check(world.current523_aden_source_active(), "the original map opens"): finish(world); return
	check(FRESH.start_problem(world).is_empty(), "starts with a new living character in the start village: %s" % FRESH.start_problem(world))
	world.set_process(false)
	world.player.set_physics_process(false)
	for actor: Node in get_nodes_in_group("monsters"): actor.set_physics_process(false); actor.set_process(false)
	if world.get("field_population") != null: world.field_population.set_process(false)
	var service: Object = world.death_recovery
	var source: Object = service.source
	if not check(source.ready, "the original death rules are loaded"): finish(world); return
	ran = true
	for id: String in world.item_instances: world.item_instances[id].locked = true
	# Three worn 523 items with the original death stat, each in its own slot.
	var worn: Array = []
	var carried_stat: Dictionary = {}
	for record: Dictionary in world.catalog_db.get("아이템", []):
		var item_name: String = str(record.get("name", ""))
		var id: String = number(str(record.get("sourceId", "")))
		if id.is_empty() or world._enhancement_kind_for_record(record).is_empty() or int(world.catalog_item_variant_count.get(item_name, 0)) != 1: continue
		var value: int = int(source.item_death_stats.get(id, 0))
		if value <= 0: continue
		if worn.size() < 3 and not worn.any(func(e: Dictionary) -> bool: return e.slot == str(record.get("slot", ""))):
			worn.append({"name":item_name, "id":id, "value":value, "slot":str(record.get("slot", "")), "record":record})
		elif carried_stat.is_empty(): carried_stat = {"name":item_name, "id":id, "value":value, "record":record}
		if worn.size() == 3 and not carried_stat.is_empty(): break
	evidence["worn"] = worn.map(func(e: Dictionary) -> Array: return [e.name, e.id, e.value])
	if not check(worn.size() == 3 and not carried_stat.is_empty(), "three worn and one carried 523 item with the original death stat"): finish(world); return
	var expected: int = 0
	for e: Dictionary in worn: expected += int(e.value)
	check(service.death_stats().value == 0, "nothing worn: no death stat")
	var serial: int = 940001
	for e: Dictionary in worn:
		world.inventory[e.name] = 1
		world.item_instances[str(serial)] = {"name":e.name, "record":e.record.duplicate(true), "level":0, "locked":true}
		world.equipped_items["death_stat_" + str(serial)] = {"name":e.name, "instance_id":str(serial)}
		e["instance"] = str(serial)
		serial += 1
	var stats: Dictionary = service.death_stats()
	evidence["stats"] = stats
	check(int(stats.value) == expected and is_equal_approx(float(stats.exp_reduction), float(expected) * float(service.policy.death_stat_exp_reduction_percent_per_point)),
		"the three worn items give their original death stats %d: %s" % [expected, JSON.stringify(stats)])
	# The same physical item in a second slot counts once.
	world.equipped_items["death_stat_second_slot"] = {"name":worn[0].name, "instance_id":worn[0].instance}
	check(int(service.death_stats().value) == expected, "a worn item referenced by two slots counts once")
	world.equipped_items.erase("death_stat_second_slot")
	# Carried, not worn: nothing.
	world.inventory[carried_stat.name] = 1
	world.item_instances[str(serial)] = {"name":carried_stat.name, "record":carried_stat.record.duplicate(true), "level":0, "locked":true}
	serial += 1
	check(int(service.death_stats().value) == expected, "carried gear with a death stat gives nothing until it is worn")
	# The existing cap still applies.
	var cap: int = source.constant(52691, int(service.policy.death_stat_custom_cap))
	var kept: int = int(source.item_death_stats[worn[0].id])
	source.item_death_stats[worn[0].id] = cap + 10
	check(int(service.death_stats().value) == cap, "the summed death stat stays capped at %d" % cap)
	source.item_death_stats[worn[0].id] = kept
	# An old plain-number item (original ID and name) still counts.
	var plain_id: String = ""
	for id: String in source.item_death_stats:
		if int(source.item_death_stats[id]) > 0 and not source.item(id).is_empty() and not str(source.item_names.get(id, ["", ""])[1]).is_empty():
			plain_id = id; break
	if check(not plain_id.is_empty(), "an original item with a death stat for the plain-number form"):
		var plain_name: String = str(source.item_names[plain_id][1])
		var plain: Dictionary = {"name":plain_name, "sourceId":plain_id, "slot":"ring"}
		check(source.death_stat_item_id(plain, plain_id) == plain_id and source.matches_item(plain, plain_id), "the plain-number form keeps its old match")
		check(source.death_stat_item_id({"name":"unrelated · 원본#" + worn[0].id, "source_display_name":"unrelated", "sourceId":"m523:item:" + worn[0].id}, "m523:item:" + worn[0].id).is_empty(), "the 523 form still needs the original name")
		check(source.death_stat_item_id(worn[0].record, "m523:item:" + worn[0].id + "x").is_empty() and source.death_stat_item_id(worn[0].record, "m523:item:0" + worn[0].id).is_empty(), "only the exact form m523:item:<digits> is read")
	# Every original item with a death stat that the game can give the player
	# (a catalog row), in each bless state the game creates and after a save
	# round trip, resolves to its own ItemClass ID.
	var forms: int = 0
	var unresolved: Array = []
	var catalogued: int = 0
	for id: String in source.item_death_stats:
		var record: Dictionary = world._catalog_item_from_source_id("m523:item:" + id)
		if record.is_empty(): continue
		catalogued += 1
		for bless: int in [1, 2, 3]:
			var variant: Dictionary = DROPS.variant_item(record, bless)
			for form: Variant in [variant, JSON.parse_string(JSON.stringify(variant))]:
				forms += 1
				if source.death_stat_item_id(form, str(form.get("sourceId", ""))) != id: unresolved.append([id, bless, str(form.get("name", ""))])
	evidence["forms"] = {"death_stat_rows":source.item_death_stats.size(), "catalogued":catalogued, "forms":forms, "unresolved":unresolved}
	check(catalogued > 0 and unresolved.is_empty(), "every catalogued death-stat item resolves in every bless state and after a save: %d of %d forms, unresolved %s" % [forms - unresolved.size(), forms, JSON.stringify(unresolved.slice(0, 10))])
	# Item loss stays off: forced roll, droppable carried gear.
	var droppable: Dictionary = {}
	for record: Dictionary in world.catalog_db.get("아이템", []):
		var item_name: String = str(record.get("name", ""))
		var row: Dictionary = source.item(number(str(record.get("sourceId", ""))))
		if world._enhancement_kind_for_record(record).is_empty() or int(world.catalog_item_variant_count.get(item_name, 0)) != 1 or world.inventory.has(item_name) or row.is_empty() or not bool(row.get("IsDroppable", false)) or bool(row.get("TestItem", false)): continue
		droppable = record; break
	if check(not droppable.is_empty(), "a droppable carried 523 item"):
		world.inventory[str(droppable.name)] = 1
		world.item_instances[str(serial)] = {"name":str(droppable.name), "record":droppable.duplicate(true), "level":0}
		serial += 1
	world.next_item_instance_id = serial
	service.item_loss_override = 100.0
	check(service._select_loss(0.0).is_empty(), "item loss stays off: a forced roll selects nothing")
	# A real death with the gear, and the same death without it.
	var danger: Vector2 = await _danger(world, service)
	if not check(danger.is_finite(), "an unsafe walkable spot"): finish(world); return
	service.popup_delay_override = 0.0
	var with_gear: Dictionary = await _die(world, service, danger)
	var controller: Variant = world.hud.get("original_main_ui_controller")
	if is_instance_valid(controller) and service._original_popup_available():
		if check(controller.death_popup_is_open(), "the original death popup opens"):
			var popup: RefCounted = controller.death_popup()
			check(shown(popup, "Desc/Txt_Defrnse") and text_of(popup, "Desc/Txt_Defrnse") == DeathPopup.TEXT_DEFENSE % float(expected), "the popup shows 손실 방어 %s" % text_of(popup, "Desc/Txt_Defrnse"))
			check(shown(popup, "Desc/Text_After") and text_of(popup, "Desc/Text_After/Text_Result") == DeathPopup._loss_text(int(with_gear.exp), world.exp_need), "the popup shows the reduced loss: %s" % text_of(popup, "Desc/Text_After/Text_Result"))
	else: check(false, "the original death popup is available with the pack")
	check(service.resurrect().get("ok", false), "revival after the first death")
	await frames()
	for e: Dictionary in worn: world.equipped_items.erase("death_stat_" + e.instance)
	check(int(service.death_stats().value) == 0, "gear taken off: no death stat")
	var without_gear: Dictionary = await _die(world, service, danger)
	evidence["deaths"] = {"with":with_gear, "without":without_gear}
	check(int(without_gear.exp) > 0 and int(with_gear.get("exp_base", -1)) == int(without_gear.exp) and int(with_gear.exp) < int(without_gear.exp),
		"the same death loses less with the gear on: %d instead of %d" % [int(with_gear.exp), int(without_gear.exp)])
	check(is_equal_approx(float(with_gear.get("death_stat_policy", {}).get("exp_reduction", 0.0)), float(expected)), "the death record keeps the %d%% reduction" % expected)
	check(with_gear.get("item", {}).is_empty() and without_gear.get("item", {}).is_empty() and int(world.inventory.get(str(droppable.get("name", "")), 0)) == 1, "no item is lost at either death")
	finish(world)

func _danger(world: Node, service: Object) -> Vector2:
	var origin: Vector2 = world.player.global_position
	for radius: int in range(0, 3072, 192):
		for step: int in range(8):
			var point: Vector2 = origin + Vector2.from_angle(TAU * float(step) / 8.0) * float(radius)
			if not world._is_walkable_world(point): continue
			world.player.global_position = point
			if not bool(service.death_policy().exempt):
				world.player.global_position = origin
				return point
	world.player.global_position = origin
	return Vector2.INF

## The same death: level, experience and place.
func _die(world: Node, service: Object, at: Vector2) -> Dictionary:
	world.level = LEVEL
	world.exp_need = world.EXP_PROGRESSION.table_requirement(LEVEL)
	world.experience = int(world.exp_need / 2)
	world.player.global_position = at
	var before: int = world.experience
	world.hp = 1
	world._on_player_poison_tick(2)
	await frames()
	var entry: Dictionary = service.state.records[-1].duplicate(true) if not service.state.records.is_empty() else {}
	check(service.blocked() and before - world.experience == int(entry.get("exp", -1)), "the death is saved with its experience loss")
	return entry

func finish(world: Variant) -> void:
	if world is Node and is_instance_valid(world): (world as Node).queue_free()
	await process_frame
	FRESH.restore(aside)
	print("DEATH_STAT_NATIVE_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, ran, "worn 523 death stats on actual Main")))
	quit(0 if failures.is_empty() else 1)
