extends SceneTree
## User 2026-12-05 "큇슬롯에 모든 아이템 올리가게 하라했는데 여전히 안돼".
## Every row the bag shows can be put on a quick slot and stays there:
##  - a wide sample of the item catalogue (consumables, scrolls, boxes,
##    materials, equipment, ...) is granted through the real test-grant
##    owner; every bag row registers through the HUD assignment signal, the
##    slot resolves to that same held unit with a positive count and survives
##    the load/job sanitizer and a real save/load
##  - a real held touch-drag from the bag onto a bottom quick slot registers
##    each visible row (equipment included)
##  - the original quick bar shows the bag's own picture of the held unit and
##    an item picture it cannot take leaves that slot blank instead of
##    closing both original pages (which made registrations look refused)
## A slot whose item has no use still answers with the existing message.
## Everything this test writes under user:// is put back at the end.
const QA = preload("res://tests/qa_class_selection.gd")
const L = preload("res://scripts/ui/reference_layout.gd")
const SAMPLE := 420
const DRAGS := 40
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var user_files: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("QUICKSLOT_EVERY_BAG_ITEM_FAIL: ", label)
	return condition

func _initialize() -> void: call_deferred("run")

func frames(count: int = 4) -> void:
	for frame: int in range(count): await process_frame

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0; event.position = at; event.pressed = pressed
	root.push_input(event, true)

func held_drag(from: Vector2, to: Vector2) -> void:
	touch(from, true)
	await create_timer(L.TOUCH_HOLD_SECONDS + 0.2).timeout
	for step: int in range(1, 9):
		var event := InputEventScreenDrag.new()
		event.index = 0; event.position = from.lerp(to, float(step) / 8.0); event.relative = (to - from) / 8.0
		root.push_input(event, true)
		await process_frame
	touch(to, false)
	await frames(6)

func snapshot_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for file: String in dir.get_files(): user_files[path.path_join(file)] = FileAccess.get_file_as_bytes(path.path_join(file))
	for sub: String in dir.get_directories(): snapshot_user(path.path_join(sub))

func restore_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for sub: String in dir.get_directories(): restore_user(path.path_join(sub))
	for file: String in dir.get_files():
		var full: String = path.path_join(file)
		if not user_files.has(full): DirAccess.remove_absolute(full)
	for full: String in user_files:
		if full.get_base_dir() != path: continue
		var current: PackedByteArray = FileAccess.get_file_as_bytes(full) if FileAccess.file_exists(full) else PackedByteArray()
		if current != user_files[full]:
			var out := FileAccess.open(full, FileAccess.WRITE)
			if out != null: out.store_buffer(user_files[full]); out.close()

func rules() -> void:
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var registration: String = world.split("func _quickslot_registration_error(", false, 1)[1].get_slice("\nfunc ", 0)
	check(registration.contains("QUICK_ITEM_BINDING.count(selected,inventory,item_instances)") and not registration.contains("_quickslot_item_supported"), "item registration only asks for ownership")
	var sanitize: String = world.split("func _sanitize_quickslots_for_current_job(", false, 1)[1].get_slice("\nfunc ", 0)
	check(sanitize.contains("item_instances.get(str(entry.get(\"instance_id\", \"\")), {})"), "the sanitizer judges a bound slot by its held unit's record")
	var view: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_quickslot_view.gd")
	var stage: String = view.split("func _stage(", false, 1)[1].get_slice("\nfunc ", 0)
	check(stage.contains("elif row.entry.get(\"kind\")!=\"item\":return _reject(next,uploaded)") and not stage.contains("return _reject(next,uploaded)\n\t\t\t\ttexture"), "an item picture the original slot cannot take never rejects the whole quick bar")
	var images: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_quickslot_images.gd")
	check(images.contains("bag.call(\"_item_visual_record\",reference,record)"), "the quick slot uses the bag's picture record of the held unit")

func held_ref(world: Node, ref: String) -> bool:
	var name: String = ref.get_slice("@@@", 0)
	var id: String = ref.get_slice("@@@", 1) if ref.contains("@@@") else ""
	return int(world.inventory.get(name, 0)) > 0 and (id.is_empty() or str(world.item_instances.get(id, {}).get("name", "")) == name)

func run() -> void:
	rules()
	snapshot_user("user://")
	root.size = Vector2i(2048, 919)
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	if not check(QA.enter_game(world), "actual Main map entry"):
		await finish(world); return
	world._clear_monsters()
	world.field_population.set_process(false); world.player.set_physics_process(false)
	await frames(20)
	var hud: Node = world.hud
	evidence["collections_at_entry"] = [world.equipment_collections.save_blocked, str(world.equipment_collections.problem)]
	var bag: Control = hud.lineage_inventory_ui
	for slot: int in world.quickslots.size(): world.quickslots[slot] = {}
	var records: Array = world.catalog_db.get("아이템", [])
	var step: int = maxi(1, records.size() / SAMPLE)
	var kinds: Dictionary = {}
	for index: int in range(0, records.size(), step):
		var record: Dictionary = records[index]
		var source_id: String = str(record.get("sourceId", ""))
		if not source_id.is_empty(): world._grant_playtest_catalog_variant(source_id, 2)
		else: world._grant_playtest_catalog_item(str(record.get("name", "")), 2)
		kinds[str(record.get("slot", record.get("type", "")))] = true
	world._update_hud(); hud.refresh_inventory(world.inventory)
	await frames(4)
	var entries: Array = bag._inventory_entries()
	evidence["catalog"] = records.size()
	evidence["bag_rows"] = entries.size()
	evidence["kinds"] = kinds.keys()
	if not check(entries.size() >= mini(100, records.size() / 4), "a wide catalogue sample reaches the bag (%d rows)" % entries.size()):
		await finish(world); return
	# Every bag row registers through the HUD's assignment signal.
	var refused: Array = []
	var bound: Dictionary = {}
	for entry: Dictionary in entries:
		var ref: String = str(entry.reference)
		var slot: int = bound.size() % world.quickslots.size()
		world.quickslots[slot] = {}
		hud.quickslot_assignment_requested.emit(slot, "item", ref)
		var shown: Dictionary = world.quickslots[slot]
		var resolved: String = world._quickslot_item_reference(shown) if not shown.is_empty() else ""
		if shown.is_empty() or resolved != ref or world._quickslot_item_count(shown) <= 0 or not held_ref(world, resolved):
			refused.append([ref, str(hud.message_label.text), resolved])
			continue
		world._sanitize_quickslots_for_current_job()
		if (world.quickslots[slot] as Dictionary).is_empty():
			refused.append([ref, "sanitized away", resolved])
			continue
		bound[ref] = true
	evidence["registered"] = bound.size()
	check(refused.is_empty(), "every bag row registers on a quick slot: refused %s" % JSON.stringify(refused.slice(0, 12)))
	# A real save and load keep instance-bound slots on their held units.
	var kept: Array = []
	for slot: int in world.quickslots.size(): world.quickslots[slot] = {}
	for ref: String in bound:
		if kept.size() >= world.quickslots.size(): break
		hud.quickslot_assignment_requested.emit(kept.size(), "item", ref)
		kept.append(ref)
	if world.background_save_pending(): world._finish_background_save(true)
	hud.message_label.text = ""
	var saved: Error = world._save_game(false)
	evidence["save"] = [world.equipment_collections.save_blocked, str(world.equipment_collections.problem), saved, str(hud.message_label.text), str(world.patch523_owner_state_problem)]
	if check(saved == OK, "slots saved"):
		if world.background_save_pending(): world._finish_background_save(true)
		world._load_game(true)
		await frames(4)
		var lost: Array = []
		for slot: int in kept.size():
			var value: Variant = world.quickslots[slot]
			if not value is Dictionary or (value as Dictionary).is_empty() or world._quickslot_item_reference(value) != kept[slot]: lost.append(kept[slot])
		check(lost.is_empty(), "%d registered slots survive save/load: lost %s" % [kept.size(), JSON.stringify(lost.slice(0, 12))])
	# A held touch-drag from the bag registers each visible row.
	if hud.has_method("original_inventory_is_open") and hud.original_inventory_is_open(): hud.toggle_inventory(); await frames(2)
	hud.toggle_inventory()
	await frames(8)
	var native: bool = hud.has_method("original_inventory_is_open") and hud.original_inventory_is_open()
	evidence["original_bag"] = native
	if native:
		# The original bag's drag is covered by quickslot_bag_parity523_main_test.
		await finish(world); return
	if not check(bag.is_visible_in_tree(), "the bag opens"):
		await finish(world); return
	var visible: int = 6
	var quick: Control = hud.original_quickslot_control(visible)
	var target: Vector2 = quick.get_global_transform_with_canvas() * (quick.size * 0.5)
	var slot_index: int = hud.quickslot_index(visible)
	var scroll: ScrollContainer = bag.grid_scroll
	var dragged: Dictionary = {}
	var drag_refused: Array = []
	var drag_kinds: Dictionary = {}
	for page: int in range(40):
		if dragged.size() >= DRAGS: break
		scroll.scroll_vertical = int(page * scroll.size.y * 0.8)
		await frames(3)
		var frame: Rect2 = scroll.get_global_rect()
		for ref: String in bag.slot_buttons.keys():
			if dragged.has(ref) or dragged.size() >= DRAGS: continue
			var button: Control = bag.slot_buttons[ref]
			if not is_instance_valid(button) or not button.is_visible_in_tree(): continue
			var from: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
			if not frame.grow(-8).has_point(from) or not hud.pointer_transfer.inside(button, from): continue
			world.quickslots[slot_index] = {}
			await held_drag(from, target)
			dragged[ref] = true
			var value: Dictionary = world.quickslots[slot_index]
			var record: Dictionary = bag._find_item_record(ref)
			drag_kinds[str(record.get("slot", record.get("type", "")))] = true
			if value.is_empty() or world._quickslot_item_reference(value) != ref: drag_refused.append([ref, str(hud.message_label.text)])
			if not bag.is_visible_in_tree(): hud.toggle_inventory(); await frames(6)
		if scroll.scroll_vertical + scroll.size.y >= scroll.get_v_scroll_bar().max_value: break
	evidence["dragged"] = dragged.size()
	evidence["drag_kinds"] = drag_kinds.keys()
	check(dragged.size() >= mini(DRAGS, entries.size()) / 2, "held drags reached many bag rows (%d)" % dragged.size())
	check(drag_refused.is_empty(), "a held drag registers every bag row: refused %s" % JSON.stringify(drag_refused.slice(0, 12)))
	# An item without its own use still occupies the slot; a touch answers.
	var plain: String = ""
	for ref: String in bound:
		if held_ref(world, ref) and bag.item_action_kind(ref).is_empty() and not world._quickslot_item_supported(ref): plain = ref; break
	if not plain.is_empty():
		world.quickslots[slot_index] = {}
		hud.quickslot_assignment_requested.emit(slot_index, "item", plain)
		var before: int = int(world.inventory.get(plain.get_slice("@@@", 0), 0))
		hud.message_label.text = ""
		hud.quickslot_pressed.emit(slot_index)
		await frames(3)
		evidence["plain"] = [plain, str(hud.message_label.text)]
		check(not (world.quickslots[slot_index] as Dictionary).is_empty() and int(world.inventory.get(plain.get_slice("@@@", 0), 0)) == before \
			and not str(hud.message_label.text).is_empty(), "a slotted item without a use stays and answers with a message")
	world.quickslots[slot_index] = {}
	await finish(world)

func finish(world: Node) -> void:
	world.queue_free()
	await frames(4)
	restore_user("user://")
	print("QUICKSLOT_EVERY_BAG_ITEM_RESULT " + JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence}))
	quit(1 if not failures.is_empty() else 0)
