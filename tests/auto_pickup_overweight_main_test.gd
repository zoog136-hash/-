extends "res://tests/hud_pickup_nearby_test.gd"
## A drop the carrying limit refuses to AUTO is left on the floor until the bag
## has room for it. AUTO used to try the same drop again every second: 38 walks
## back to one gem in a 100 s hunt. Actual Main, real floor records and pickup
## handlers on a small open grid. With the pack both items are proven original
## drops and the real acquisition weighs them; without it a stand-in applies
## the same weight rule to fixture items.
const HEAVY: int = 3702 # [재료] 보석, original weight 100
const LIGHT: Array[int] = [887, 35201, 32422]

## The source acquisition's weight rule for the fixture items (no pack).
class Acquire extends RefCounted:
	var _busy: bool = false
	var refusals: int = 0
	func collect(world: Node, _view: Button, pending: Dictionary) -> Dictionary:
		var bag: Dictionary = world.inventory.duplicate()
		var key: String = str(pending.item_name)
		bag[key] = int(bag.get(key, 0)) + 1
		var carried: int = world.carried_weight.total(bag, world.item_weight_index)
		if carried <= world._carrying_capacity() * world.carried_weight.scale: return {"handled":false}
		refusals += 1
		return {"handled":true, "ok":false, "reason":"기존 소지 무게 한도 초과", "weight_units":carried - int(world._inventory_weight_units())}

func run() -> void:
	snapshot_user("user://")
	root.size = Vector2i(2000, 897)
	var world: TwilightWorld = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	await frames(10)
	var ran: bool = false
	if check(QA.enter_game(world, "기사"), "real Main entry"):
		await QA.wait_for_aden_source(self, world)
		if world.current523_aden_play_active: world.close_current523_aden_play(false)
		ran = _overweight(world)
	world.queue_free()
	await frames(4)
	restore_user("user://")
	print("AUTO_PICKUP_OVERWEIGHT_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, ran, "proven original drops weighed by the real acquisition")))
	quit(0 if failures.is_empty() else 1)

func _drop(world: TwilightWorld, entry: Dictionary, at: Vector2) -> String:
	var view: Button = world._spawn_ground_drop(str(entry.item_name), at, 1, "", entry.metadata)
	if not check(view != null, "drop placed: " + str(entry.item_name)): return ""
	view.set("visible_since", Time.get_ticks_msec() - 900)
	return str(view.get_meta("id"))

## AUTO pickup ticks over `seconds`; returns how often it made a drop its target.
func _auto(world: TwilightWorld, seconds: float) -> int:
	var visits: int = 0
	var loot: TwilightLootPickupController = world.loot_pickup
	for step: int in roundi(seconds / 0.1):
		loot.tick(0.1)
		var refusals: int = loot.blocked.values().filter(func(until: float) -> bool: return until == loot.clock + loot.REFUSED_RETRY).size()
		loot.run_auto()
		visits += int(loot.blocked.values().filter(func(until: float) -> bool: return until == loot.clock + loot.REFUSED_RETRY).size() > refusals)
	return visits

func _overweight(world: TwilightWorld) -> bool:
	world.set_process(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	world._clear_monsters()
	world._clear_drops()
	world.field_map = null
	world.astar = AStarGrid2D.new()
	world.astar.region = Rect2i(0, 0, 12, 12)
	world.astar.cell_size = Vector2.ONE * world.tile_size
	world.astar.update()
	world.ground_loot.activate("m523_land_918273")
	var origin: Vector2 = world._cell_to_world(Vector2i(5, 5))
	world.player.global_position = origin
	world.player.movement_locked = false
	world.player.auto_enabled = true
	var original: bool = not DEF.not_installed()
	var heavy: Dictionary = {}
	var light: Dictionary = {}
	if original:
		heavy = proven_entry(HEAVY)
		for id: int in LIGHT:
			light = proven_entry(id)
			if not light.is_empty(): break
		if not check(not heavy.is_empty() and not light.is_empty(), "the original pack proves both drops"): return true
		heavy["metadata"] = D.ground_metadata(heavy)
		light["metadata"] = D.ground_metadata(light)
	else:
		world.source_ground_acquisitions = Acquire.new()
		for row: Array in [["overweight fixture", 40], ["light fixture", 2]]:
			world.item_weight_index[row[0]] = row[1]
			var entry: Dictionary = {"item_name":row[0], "metadata":{"item_record":{"name":row[0], "grade":"일반", "slot":"material"}}}
			if row[1] == 40: heavy = entry
			else: light = entry
	var index: Dictionary = world.item_weight_index
	var scale: int = world.carried_weight.scale
	var heavy_units: int = world.carried_weight.unit(str(heavy.item_name), index)
	var light_units: int = world.carried_weight.unit(str(light.item_name), index)
	evidence["units"] = {"heavy":heavy_units, "light":light_units, "scale":scale, "original":original}
	if not check(heavy_units > light_units and light_units >= 0, "the first drop is the heavier one %s" % str(evidence.units)): return original
	# Fill the bag until the light drop fits and the heavy one does not.
	const BALLAST := "무게 시험 짐"
	index[BALLAST] = 1
	var each: int = world.carried_weight.unit(BALLAST, index)
	world.inventory[BALLAST] = 0
	@warning_ignore("integer_division")
	world.inventory[BALLAST] = (world._pickup_weight_room() - light_units) / each
	var room: int = world._pickup_weight_room()
	if not check(room >= light_units and room < heavy_units, "only the light drop fits (room %d)" % room): return original
	var loot: TwilightLootPickupController = world.loot_pickup
	var had: int = int(world.inventory.get(heavy.item_name, 0))
	var id: String = _drop(world, heavy, origin)
	if id.is_empty(): return original
	var visits: int = _auto(world, 20.0)
	evidence["visits_in_20_s"] = visits
	check(visits == 1, "AUTO tries the drop it cannot carry once in 20 s, not every second (%d)" % visits)
	check(world.ground_loot.records.has(id) and int(world.inventory.get(heavy.item_name, 0)) == had, "the refused drop stays on the floor, whole")
	check(str(world.hud.message_label.text).contains("무게"), "the refusal names the weight: " + str(world.hud.message_label.text))
	evidence["message"] = str(world.hud.message_label.text)
	# A drop that fits is still picked up.
	var light_had: int = int(world.inventory.get(light.item_name, 0))
	var light_id: String = _drop(world, light, origin)
	_auto(world, 2.0)
	check(not world.ground_loot.records.has(light_id) and int(world.inventory.get(light.item_name, 0)) == light_had + 1, "a lighter new drop is still collected")
	# By hand the refused drop is tried again and answers with the refusal.
	world.player.auto_enabled = false
	loot.tick(REFUSED_WAIT)
	world.hud.message_label.text = ""
	loot.request_nearby()
	check(str(world.hud.message_label.text).contains("무게") and world.ground_loot.records.has(id), "the pickup button still tries it and shows the refusal")
	loot.cancel()
	_button_goes_on(world, light, id, origin)
	# Room again: AUTO comes back for it.
	world.player.auto_enabled = true
	@warning_ignore("integer_division")
	world.inventory[BALLAST] = int(world.inventory[BALLAST]) - heavy_units / each - 1
	_auto(world, 3.0)
	check(not world.ground_loot.records.has(id) and int(world.inventory.get(heavy.item_name, 0)) == had + 1, "with room again AUTO collects it")
	_auto(world, 1.5)
	check(loot.too_heavy.is_empty(), "a collected drop is forgotten")
	# Above the limit, a drop AUTO has not tried is not held back by the list.
	world.inventory[BALLAST] = int(world.inventory[BALLAST]) + 100000
	loot.too_heavy["gone"] = 1
	var fresh: String = _drop(world, light, origin)
	check(world._pickup_weight_room() < 0 and loot._ranked_candidates(true, 8).has(fresh), "only refused drops are held back")
	loot.map_changed()
	check(loot.too_heavy.is_empty(), "a map change forgets the refusals")
	_said_once(world, light, origin)
	_blessing_named(world, light, origin, original)
	_beside_a_wall(world, light)
	return original

## The pickup button with the heavy drop nearest: the others are collected, the
## heavy one stays, and a press that finds nothing else says why.
func _button_goes_on(world: TwilightWorld, light: Dictionary, heavy_id: String, at: Vector2) -> void:
	var loot: TwilightLootPickupController = world.loot_pickup
	var index: Dictionary = world.item_weight_index
	# The light drop fits three times.
	var short: int = 3 * world.carried_weight.unit(str(light.item_name), index) - world._pickup_weight_room()
	world.inventory["무게 시험 짐"] = int(world.inventory["무게 시험 짐"]) - ceili(maxf(0.0, short) / world.carried_weight.unit("무게 시험 짐", index))
	if not check(world._pickup_weight_room() < world.carried_weight.unit(str(world.ground_loot.records[heavy_id].item_name), index), "the heavy drop still does not fit"): return
	for remembered: bool in [false, true]:
		# The first time nobody has tried the heavy drop yet.
		if not remembered: loot.too_heavy.clear()
		var near: Array[String] = []
		for step: int in [1, 2] if not remembered else [1]: near.append(_drop(world, light, at + Vector2(38 * step, 0)))
		loot.tick(REFUSED_WAIT)
		loot.request_nearby()
		for step: int in 100:
			if loot.mode != "manual": break
			world.player.global_position = loot._destination(loot.target_id)
			loot.tick(0.1)
		check(near.all(func(id: String) -> bool: return not world.ground_loot.records.has(id)) and world.ground_loot.records.has(heavy_id), "the button collects what can be carried past the heavy drop (remembered %s)" % remembered)
		world.player.global_position = at
	loot.tick(REFUSED_WAIT)
	world.hud.message_label.text = ""
	loot.request_nearby()
	check(str(world.hud.message_label.text).contains("무게") and loot.mode == "idle", "only the heavy drop left: the button says so")

## A blessed or cursed item is named as the bag names it.
func _blessing_named(world: TwilightWorld, light: Dictionary, at: Vector2, original: bool) -> void:
	for row: Array in [["blessed", " · 축복", "축복받은 "], ["cursed", " · 저주", "저주받은 "]]:
		var plain: String = "축복 시험 주문서"
		var record: Dictionary = {"name":plain + row[1], "source_display_name":plain, "grade":"일반", "slot":"consumable", "bless_state":row[0]}
		world._clear_drops()
		world._event_log_lines.clear()
		var kept: Variant = world.source_ground_acquisitions
		world.source_ground_acquisitions = Allow.new()
		var view: Button = world._spawn_ground_drop(record.name, at, 1, "", {"item_record":record})
		if check(view != null, "a %s item on the floor" % row[0]):
			view.set("visible_since", Time.get_ticks_msec() - 900)
			world.loot_pickup.cancel()
			world.player.auto_enabled = false
			world.player.global_position = at
			world.loot_pickup.tick(REFUSED_WAIT)
			world.loot_pickup.request_nearby()
			check(world.ground_loot.records.is_empty() and world._event_log_lines.any(func(line: String) -> bool: return line.begins_with(row[2] + plain)), "picked up as '%s': %s" % [row[2] + plain, world._event_log_lines])
		world.source_ground_acquisitions = kept
		if not original: continue
		# 무기 마법 주문서, whose three kinds have one original name.
		var scroll: Dictionary = D.variant_item(D.definition_id("137").get("native_record", {}), 2 if row[0] == "blessed" else 3)
		var shown: String = str(world.ground_loot._source_ground_request(scroll).display_name)
		check(shown == row[2] + "무기 마법 주문서", "floor name: " + shown)
		check(str(world.ground_loot._source_ground_request(D.variant_item(D.definition_id("137").native_record, 1)).display_name) == "무기 마법 주문서", "the plain one keeps its name")
	world._clear_drops()

class Allow extends RefCounted:
	var _busy: bool = false
	func collect(_world: Node, _view: Button, _pending: Dictionary) -> Dictionary: return {"handled":false}

## A monster dead beside a wall leaves its drops where it can see them.
func _beside_a_wall(world: TwilightWorld, light: Dictionary) -> void:
	world._clear_drops()
	for y: int in 12: world.astar.set_point_solid(Vector2i(7, y), y != 0)
	var corpse: Vector2 = world._cell_to_world(Vector2i(6, 6)) + Vector2(world.tile_size * 0.4, 0)
	var behind: int = 0
	for index: int in 12:
		var id: String = _drop(world, light, corpse)
		if not id.is_empty() and not world._has_line_of_sight_world(corpse, world.loot_pickup._destination(id)): behind += 1
	check(behind == 0, "12 drops beside a wall: %d lie behind it" % behind)
	world._clear_drops()

## Refuses every drop for `reason`.
class Refuse extends RefCounted:
	var _busy: bool = false
	var reason: String = "첫 사유"
	var asked: int = 0
	func collect(_world: Node, _view: Button, _pending: Dictionary) -> Dictionary:
		asked += 1
		return {"handled":true, "ok":false, "reason":reason}

## AUTO goes on asking for a refused drop, and says so once for each reason.
func _said_once(world: TwilightWorld, entry: Dictionary, at: Vector2) -> void:
	world._clear_drops()
	var refuse := Refuse.new()
	var kept: Variant = world.source_ground_acquisitions
	world.source_ground_acquisitions = refuse
	var label: Label = world.hud.message_label
	var id: String = _drop(world, entry, at)
	for reason: String in ["첫 사유", "다른 사유"]:
		refuse.reason = reason
		var before: int = refuse.asked
		var shown: int = 0
		for step: int in 100:
			label.text = ""
			_auto(world, 0.1)
			shown += int(label.text == reason)
		check(refuse.asked - before >= 5 and shown == 1, "%s: asked %d times in 10 s, said %d" % [reason, refuse.asked - before, shown])
	world.player.auto_enabled = false
	for press: int in 2:
		world.loot_pickup.tick(REFUSED_WAIT)
		label.text = ""
		world.loot_pickup.request_nearby()
		check(label.text == refuse.reason, "a press by hand is always answered")
	world.loot_pickup.cancel()
	world._clear_drops()
	world.loot_pickup.tick(1.0)
	check(world.loot_pickup._said.is_empty() and not id.is_empty(), "a drop that is gone is forgotten")
	world.source_ground_acquisitions = kept

const REFUSED_WAIT: float = 1.5
