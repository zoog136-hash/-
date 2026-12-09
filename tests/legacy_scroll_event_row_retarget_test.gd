extends SceneTree
## 523.1433: the bare legacy 순간이동 주문서 (27 in the user's quickslot) was
## migrated to #187978, an "[이벤트]" Potion row without any ItemBonus that
## nothing can use. The stand-in rule now skips such event rows (the usable
## 순간이동 주문서 (각인) #313), and a save that was already migrated moves
## those stacks once (marker event_row_retarget), quickslot included, with the
## loaded file kept as a backup. Pack-only on actual Main (isolated profile).
const MIG = preload("res://scripts/loot/legacy_item_migration523.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); printerr("LEGACY_SCROLL_RETARGET_FAIL ", label)

func _initialize() -> void: call_deferred("run")

func key_of(world: Node, id: int) -> String:
	for key: Variant in world.inventory:
		if str(key).ends_with("원본#%d" % id): return str(key)
	return ""

func run() -> void:
	check(not MIG.no_use_event_row({}), "an empty record is not an event row")
	var ran: bool = await _main()
	print("LEGACY_SCROLL_RETARGET_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures}, ran, "legacy scroll retarget on actual Main with the 523 pack")))
	quit(0 if failures.is_empty() else 1)

func _main() -> bool:
	var world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	QA.enter_game(world)
	for index: int in range(5): await process_frame
	world.set_process(false); world.field_population.set_process(false); world.player.set_physics_process(false)
	var event_row: Dictionary = world._catalog_item_from_source_id("m523:item:187978")
	if event_row.is_empty() or world._catalog_item_from_source_id("m523:item:313").is_empty():
		world.queue_free(); await process_frame
		return false
	check(MIG.no_use_event_row(event_row), "#187978 is an event row without any ItemBonus")
	check(not MIG.no_use_event_row(world._catalog_item_from_source_id("m523:item:313")), "#313 is a usable original scroll")
	# New migrations: the bare legacy name now becomes the usable #313.
	check(MIG.resolve(world, MIG.name_index(world), "순간이동 주문서").get("id") == 313, "the legacy 순간이동 주문서 now resolves to #313")
	# A save already migrated by 523.1433: 27 on #187978, in the quickslot.
	world._grant_playtest_catalog_variant("m523:item:187978", 27)
	var event_key: String = key_of(world, 187978)
	var engraved_key: String = key_of(world, 313)
	var engraved_before: int = int(world.inventory.get(engraved_key, 0))
	check(not event_key.is_empty() and int(world.inventory.get(event_key, 0)) == 27, "fixture holds 27 on the event row")
	var slots: Array = world.quickslots.duplicate(true)
	if slots.is_empty(): slots.resize(1)
	slots[0] = {"kind": "item", "id": event_key}
	world.quickslots = slots
	var marker: Dictionary = MIG.fresh_marker()
	marker.erase(MIG.RETARGET_KEY)
	marker["source_id_twins"] = [{"migrated": [{"from": "순간이동 주문서", "to": event_key, "item_class_id": 187978, "amount": 27, "where": "bag", "rule": "exact_name_source_id"}], "unmatched": []}]
	world.legacy_item_marker = marker
	check(world._save_game(true) == OK, "fixture save")
	var path: String = world.save_path()
	var before_sha: String = FileAccess.get_sha256(path)
	world._load_game(true)
	world.set_process(false); world.field_population.set_process(false)
	engraved_key = key_of(world, 313)
	check(not world.inventory.has(event_key) and key_of(world, 187978).is_empty(), "no stack is left on the event row")
	check(int(world.inventory.get(engraved_key, 0)) == engraved_before + 27, "the 27 scrolls join the usable 순간이동 주문서 (각인)")
	var slot: Variant = world.quickslots[0] if not world.quickslots.is_empty() else {}
	check(slot is Dictionary and str(slot.get("id", "")) == engraved_key, "the quickslot now points at the usable scroll")
	var record: Variant = world.legacy_item_marker.get(MIG.RETARGET_KEY)
	check(record is Dictionary and (record.moved as Array).size() == 1 and int(record.moved[0].amount) == 27 and int(record.moved[0].item_class_id) == 313, "the marker records the one move")
	check(FileAccess.file_exists(path + MIG.BACKUP_SUFFIX + before_sha), "the loaded file is kept as a backup")
	check(world._save_game(true) == OK, "the moved state saves")
	var moved_sha: String = FileAccess.get_sha256(path)
	world._load_game(true)
	world.set_process(false); world.field_population.set_process(false)
	check(int(world.inventory.get(engraved_key, 0)) == engraved_before + 27 and FileAccess.get_sha256(path) == moved_sha, "a second load changes nothing")
	world.queue_free(); await process_frame
	return true
