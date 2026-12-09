extends SceneTree
## TJ coupons held from before their removal (사용자 결정 2026-12-08 "쿠폰 자체를
## 삭제해", docs/TJ_COUPON_REMOVAL.md) leave the bag once on load
## (tj_coupon_items523.gd) after a single save backup; other removed items
## and ordinary items stay. Without the pinned 523 tables only the membership
## rules run. user:// belongs to the test's isolated profile.
const REMOVED = preload("res://scripts/loot/removed_items523.gd")
const RUNTIME = preload("res://scripts/loot/retired_runtime_items523.gd")
const COUPONS = preload("res://scripts/loot/tj_coupon_items523.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
## PlayerValueReturn coupons (card fusion retry, item return, awakening retry).
const TJ: Array[int] = [119382, 244582, 365384]
## Removed but not a coupon (option-awakening ticket, deleted event item) and
## an ordinary item.
const OTHER_REMOVED: Array[int] = [321078, 34032, 167314, 162282, 144153, 163013]
const ORDINARY := 196231
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("TJ_COUPON_ITEMS_FAIL: ", label)
	return condition

func _initialize() -> void: call_deferred("run")

func rules() -> void:
	check(REMOVED.TJ_COUPON_IDS.size() == 197 and REMOVED.GROUP_COUNTS.get("tj_coupon") == 197, "197 TJ coupon items (196 PlayerValueReturn + the viewer)")
	for id: int in TJ:
		check(REMOVED.tj_coupon(id) and REMOVED.tj_coupon(float(id)) and RUNTIME.item(id), "#%d is a removed TJ coupon" % id)
	for id: int in OTHER_REMOVED:
		check(RUNTIME.item(id) and not REMOVED.tj_coupon(id), "#%d is removed but stays in a bag (not a coupon)" % id)
	check(not REMOVED.tj_coupon(ORDINARY) and not REMOVED.tj_coupon("119382") and not REMOVED.tj_coupon(119382.5), "an ordinary item, a string and a fraction are no coupon")

func name_of(world: Node, id: int) -> String:
	return str(world._catalog_item_from_source_id("m523:item:" + str(id)).get("name", ""))

func runtime() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	if not check(QA.enter_game(world), "actual Main map entry"): return
	await process_frame
	world.field_population.set_process(false); world.player.set_physics_process(false)
	# Coupons with a bag record (some rows only exist as event rewards).
	var coupons: Array[String] = []
	for id: Variant in REMOVED.TJ_COUPON_IDS:
		var name: String = name_of(world, int(id))
		if not name.is_empty() and coupons.size() < 3: coupons.append(name)
	if not check(coupons.size() == 3, "three TJ coupons have a bag record (%d)" % coupons.size()): return
	var others: Array[String] = []
	for id: int in OTHER_REMOVED + [ORDINARY]:
		var name: String = name_of(world, id)
		if not name.is_empty(): others.append(name)
	check(others.size() >= 2 and not name_of(world, ORDINARY).is_empty(), "a non-coupon removed item and an ordinary item have bag records (%d)" % others.size())
	# A coupon whose catalog record is gone is still found by the ID its held
	# name carries (the removed items lose their records with the seed rebuild).
	var bare_id: int = 0
	for id: Variant in REMOVED.TJ_COUPON_IDS:
		if name_of(world, int(id)).is_empty(): bare_id = int(id); break
	var unrecorded: String = "옛 TJ 쿠폰 · 원본#%d" % bare_id
	if check(bare_id > 0 and world._find_catalog_item_record(unrecorded).is_empty(), "a TJ coupon ID without a catalog record exists (#%d)" % bare_id): coupons.append(unrecorded)
	# The old save form: plain name balances, one coupon locked and on a quick slot.
	for name: String in coupons + others: world.inventory[name] = 3
	world._sync_item_instances()
	world.ui_preferences["item_locks"] = {coupons[0]: true}
	world.quickslots[0] = {"kind":"item","id":coupons[1]}
	check(world._save_game(true) == OK, "old-form save with held coupons written")
	var before: String = FileAccess.get_sha256(world.save_path())
	var expected: Array[String] = coupons.duplicate()
	expected.sort()
	check(COUPONS.held_names(world) == expected, "only the coupons are found in the bag")
	var outcome: Dictionary = COUPONS.run(world)
	evidence["first"] = {"deleted":outcome.deleted, "kept":outcome.kept}
	check(int(outcome.deleted) == 3 * coupons.size() and outcome.kept.is_empty(), "every held coupon unit is deleted (%s)" % str(outcome))
	for name: String in coupons:
		check(not world.inventory.has(name) and not world.item_instances.values().any(func(e: Variant) -> bool: return e is Dictionary and e.get("name") == name), "%s left the bag and its physical units" % name)
	for name: String in others:
		check(int(world.inventory.get(name, 0)) == 3, "%s stays" % name)
	check(not world.ui_preferences.get("item_locks", {}).has(coupons[0]) and world.quickslots[0] is Dictionary and world.quickslots[0].is_empty(), "the coupon's lock and quick slot are cleared")
	var backup: String = world.save_path() + COUPONS.BACKUP_SUFFIX + before
	check(outcome.backup == backup and FileAccess.file_exists(backup) and FileAccess.get_sha256(backup) == before, "the save as it was is kept once as the backup")
	world._load_game(true)
	check(not coupons.any(func(n: String) -> bool: return world.inventory.has(n)) and others.all(func(n: String) -> bool: return int(world.inventory.get(n, 0)) == 3), "the deletion is durable across a reload")
	var again: Dictionary = COUPONS.run(world)
	check(int(again.deleted) == 0 and again.kept.is_empty() and str(again.backup).is_empty(), "a second run finds nothing and takes no new backup")
	world.queue_free()
	await process_frame

func run() -> void:
	rules()
	if not SOURCE.not_installed(): await runtime()
	print("TJ_COUPON_ITEMS_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed(), "held TJ coupons deleted on actual Main")))
	quit(0 if failures.is_empty() else 1)
