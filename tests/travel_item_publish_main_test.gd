extends SceneTree
## 이동 아이템: a fixed-destination item only spends itself, so after the
## arrival the bag is published without deriving every stat again (phone
## 523.2576: item.consume_hud 266 ms of a 1,937 ms use).
## Actual Main with the 523 pack: each item moves to its original Land and what
## the HUD then holds is what a full publish gives there. Without the pack
## nothing runs (skipped marker).
const MARK := "TRAVEL_ITEM_PUBLISH_RESULT"
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const EFFECTS = preload("res://scripts/loot/source523_item_effects.gd")
const ORIGIN := {"kind": "twilight_debug_catalog", "initial_level_origin": "twilight_debug_default_zero"}
const WORLD = preload("res://scripts/world.gd")
## 32991 is the item of the phone record (오만의 탑, used from the tower's
## village); the others arrive on Lands with their own rules (NoSpell,
## BlockLoginEnter).
const ITEMS := [32991, 117123, 8381]
const TOWER_VILLAGE: int = 46952
## The 지배 부적 of the floor 32991 goes to: carried, it gives stats there.
const FLOOR_AMULET: int = 122444
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var w: Node

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("TRAVEL_ITEM_PUBLISH_FAIL: ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	if PRESENCE.definitions(): await on_main()
	print(MARK, " ", JSON.stringify(PRESENCE.skipped({"checks": checks, "failures": failures, "evidence": evidence}, evidence.has("moves"), "travel items on actual Main")))
	quit(0 if failures.is_empty() else 1)

## The state the HUD holds, without what a publish may hold in another object.
func shown() -> Dictionary:
	var state: Dictionary = w.hud.character_state.duplicate()
	state["bag"] = w.hud.lineage_inventory_ui.inventory.duplicate()
	return state

func differences(a: Dictionary, b: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for key: Variant in a:
		if not b.has(key) or a[key] != b[key]: out.append("%s: %s / %s" % [key, str(a[key]).left(60), str(b.get(key)).left(60)])
	for key: Variant in b:
		if not a.has(key): out.append("%s only after" % key)
	return out

func reference(id: int) -> String:
	for uid: String in w.item_instances:
		if int(w.item_instances[uid].get("record", {}).get("source_item_class_id", 0)) == id: return str(w.item_instances[uid].name) + "@@@" + uid
	return ""

func land() -> int: return int(w.orim_current_land().get("land_id", -1))

func on_main() -> void:
	w = load("res://Main.tscn").instantiate()
	root.add_child(w); current_scene = w; w.save_timer = -100000
	if not check(QA.enter_game(w, "기사"), "actual Main"): return
	w.set_process(false)
	for i: int in 10: await process_frame
	w.player.set_physics_process(false)
	w.field_population.set_process(false)
	w.level = 85
	if not w.current523_aden_source_active():
		print("TRAVEL_ITEM_PUBLISH: original map not active")
		return
	var moves: Array = []
	for id: int in ITEMS: await move(id, moves, true)
	if check(INV.commit(w, [{"item_class_id": FLOOR_AMULET, "amount": 1, "bless_raw": 1, "enchant": 0}], ORIGIN), "the 지배 부적 is carried"):
		await move(ITEMS[0], moves, false)
		check(w.item_possession523.active(), "the 지배 부적 works on its floor")
	await paid(moves)
	evidence["moves"] = moves
	w.queue_free()
	for i: int in 3: await process_frame

## A journey from the map window takes only its adena: the sheet is not derived
## again on arrival (phone 523.2622: hud.publish_stats 165 ms of a 930 ms frame).
func paid(moves: Array) -> void:
	const AREA := "m523area:10249"
	w.gold = 5000000
	w.portal_cooldown = 0.0
	await create_timer(1.1).timeout
	w._update_hud("test")
	var full: int = w.hud_publish_counts.full
	w.item_possession523._land_ms = -100000
	var from: int = land()
	var gone: Dictionary = w.current523_map_teleport(AREA)
	if not check(gone.get("ok", false) and w.gold < 5000000 and land() == 4, "a paid journey: %s" % str(gone)): return
	moves.append(["paid", from, land(), w.hud_publish_counts.full - full])
	# The 지배 부적 of the tower floor no longer works: that is a change.
	check(w.hud_publish_counts.full == full + 1, "leaving the floor of the 지배 부적: %d full publishes" % (w.hud_publish_counts.full - full))
	w.portal_cooldown = 0.0
	await create_timer(1.1).timeout
	w._update_hud("test")
	full = w.hud_publish_counts.full
	var gold: int = w.gold
	gone = w.current523_map_teleport("m523area:10649")
	if not check(gone.get("ok", false) and w.gold < gold, "another: %s" % str(gone)): return
	check(w.hud_publish_counts.full == full, "takes no full publish: %d" % (w.hud_publish_counts.full - full))
	check(int(w.hud.character_state.gold) == w.gold, "the sheet holds the adena left")
	# An aura of the worn gear that ended since the last full publish.
	w.portal_cooldown = 0.0
	await create_timer(1.1).timeout
	w._update_hud("test")
	full = w.hud_publish_counts.full
	w._published_aura += 1
	check(not w.aura_is_published(), "an aura the sheet does not hold yet")
	w.portal_cooldown = 0.0
	gone = w.current523_map_teleport(AREA)
	if not check(gone.get("ok", false), "a third: %s" % str(gone)): return
	check(w.hud_publish_counts.full == full + 1 and w.aura_is_published(), "is shown on arrival: %d full publishes" % (w.hud_publish_counts.full - full))
	var held: Dictionary = shown()
	w._update_hud("test")
	var other: Array[String] = differences(held, shown())
	check(other.is_empty(), "the HUD holds what a full publish gives: %s" % str(other))

## Uses one item where it may be used. `light`: no stat moves on arrival.
func move(id: int, moves: Array, light: bool) -> void:
	if not check(INV.commit(w, [{"item_class_id": id, "amount": 2, "bless_raw": 1, "enchant": 0}], ORIGIN), "%d is granted" % id): return
	var ref: String = reference(id)
	var contract: Dictionary = EFFECTS.location_teleport(w.item_instances[ref.get_slice("@@@", 1)].record)
	w.portal_cooldown = 0.0
	if not (contract.usable_classes as Array).is_empty():
		var area: Dictionary = EFFECTS.consume_areas(contract.usable_classes).filter(func(row: Dictionary) -> bool: return int(row.land) == TOWER_VILLAGE)[0]
		var cell: Vector2i = area.rect.get_center()
		var entered: Dictionary = w.content523_enter_land(TOWER_VILLAGE, [cell.x - 3, cell.y - 3, cell.x + 3, cell.y + 3], WORLD.ITEM523_SCROLL_ARRIVAL_WAIVE.duplicate())
		if not check(entered.ok, "the village of the tower: %s" % str(entered.reason)): return
		w.portal_cooldown = 0.0
	# What a carried item does on a Land is read again at most twice a second.
	await create_timer(1.1).timeout
	w._update_hud("test")
	var from: int = land()
	var full: int = w.hud_publish_counts.full
	var bag: int = w.hud_publish_counts.bag_changes
	var damage: Variant = w.hud.character_state.get("melee_damage")
	var observed: Dictionary = {}
	w.item_possession523._land_ms = -100000
	var started: int = Time.get_ticks_usec()
	w._on_inventory_item_activated_core(ref, observed)
	var spent: float = (Time.get_ticks_usec() - started) / 1000.0
	if not check(observed.get("used", false) and land() == int(contract.land_id), "%d is used: %s" % [id, str(w.hud.message_label.text)]): return
	moves.append([id, from, land(), snappedf(spent, 0.1)])
	if light: check(w.hud_publish_counts.full == full and w.hud_publish_counts.bag_changes == bag + 1, "%d: only the bag is published" % id)
	else: check(w.hud_publish_counts.full > full and w.hud.character_state.get("melee_damage") != damage, "%d: the stats of the Land are published" % id)
	var held: Dictionary = shown()
	w._update_hud("test")
	var other: Array[String] = differences(held, shown())
	check(other.is_empty(), "%d: the HUD holds what a full publish gives: %s" % [id, str(other)])
	for i: int in 5: await process_frame
