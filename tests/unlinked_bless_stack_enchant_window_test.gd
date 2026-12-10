extends SceneTree
## Blessed/cursed stacks ("<name> · 축복"/" · 저주") without their own catalog
## row (#1531, world._unlinked_bless_stack) are refused from a bag tap and a
## quick slot only. A blessed enchant scroll balance listed by the enchant
## scroll list (original EnchantScene scroll tab, renewal_forge.owned_scrolls)
## still opens its targets there, and its 강화 시작 rolls, spends the scroll
## and saves (the durable receipt reloads).
## Synthetic, without the original pack: native-shaped "[테스트]" base rows
## (source_m_native_item, no original identity) make bless_stack_record
## resolve the " · 축복" stacks the way an original base row does; the target
## is the shared test fixture sword (tests/support/original_item_fixture.gd).
## With the original pack the result line also reports, per the original
## NpcItemDropView rows, how many blessed/cursed non-equipment variants have
## no catalog row of their own ("pack_unlinked_bless_variants").
const QA = preload("res://tests/qa_class_selection.gd")
const ITEM_FIXTURE = preload("res://tests/support/original_item_fixture.gd")
const WINDOW = preload("res://scripts/ui/original_ui/source_main_enchant_window.gd")
const FORGE = preload("res://scripts/ui/renewal_forge.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const SCROLL_BASE := "[테스트] 무기 마법 주문서"
const POTION_BASE := "[테스트] 원본형 회복제"
const SCROLL := SCROLL_BASE + " · 축복"
const POTION := POTION_BASE + " · 축복"
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("UNLINKED_BLESS_STACK_ENCHANT_FAIL: ", label)
	return ok

func _initialize() -> void: _run.call_deferred()

static func _snapshot(dir: String, into: Dictionary) -> void:
	for file: String in DirAccess.get_files_at(dir): into[dir.path_join(file)] = FileAccess.get_file_as_bytes(dir.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir): _snapshot(dir.path_join(sub), into)

static func _restore(dir: String, saved: Dictionary) -> void:
	var now: Dictionary = {}
	_snapshot(dir, now)
	for path: String in now:
		if not saved.has(path): DirAccess.remove_absolute(path)
	for path: String in saved:
		if not now.has(path) or now[path] != saved[path]:
			DirAccess.make_dir_recursive_absolute(path.get_base_dir())
			var file := FileAccess.open(path, FileAccess.WRITE)
			if file != null:
				file.store_buffer(saved[path])
				file.close()

func _run() -> void:
	var saved: Dictionary = {}
	_snapshot("user://", saved)
	await _scenario()
	_restore("user://", saved)
	print("UNLINKED_BLESS_STACK_ENCHANT_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

## Native-shaped test base rows: no original identity, fixture-marked.
func _native_base(name: String, slot: String, type: String, key: String) -> Dictionary:
	return {"name":name, "slot":slot, "type":type, "grade":"일반", "source":"test_fixture", "sourceId":"fixture:item:" + key,
		"source_m_native_item":true, ITEM_FIXTURE.MARK:true}

func _message(world: Node) -> String:
	return str(world.hud.message_label.text) if world.hud.get("message_label") != null else ""

## The HUD shows UNLINKED_BLESS_STACK_REASON (its display drops the leading
## "원본 " word); compare the distinctive part.
func _refused(world: Node) -> bool:
	return str(world.UNLINKED_BLESS_STACK_REASON).ends_with("연결되지 않은 축복·저주 아이템입니다") and _message(world).ends_with("연결되지 않은 축복·저주 아이템입니다")

func _scenario() -> void:
	var world: Node = (load("res://Main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000
	if not check(QA.enter_game(world), "actual Main class selection"):
		world.queue_free()
		return
	world.player.set_physics_process(false)
	for _i: int in 3: await process_frame
	var sword: Dictionary = ITEM_FIXTURE.install(world, ["sword"]).get("sword", {})
	var items: Array = world.catalog_db.get("아이템", []) as Array
	world.catalog_db["아이템"] = items
	items.append(_native_base(SCROLL_BASE, "consumable", "주문서", "native_shaped_weapon_scroll"))
	items.append(_native_base(POTION_BASE, "consumable", "회복물약", "native_shaped_potion"))
	world._index_catalog_item_sources()
	world._index_item_weights()
	var finder := Callable(world, "_find_catalog_item_record")
	check(world._find_catalog_item_record(SCROLL).is_empty() and world._find_catalog_item_record(POTION).is_empty(), "the blessed stacks have no catalog row of their own")
	check(DROPS.bless_stack_record(SCROLL, finder).get("source_bless_raw") == 2 and DROPS.bless_stack_record(POTION, finder).get("source_bless_raw") == 2, "both resolve to the blessed variant of their native-shaped base row")
	check(world._unlinked_bless_stack(SCROLL) and world._unlinked_bless_stack(POTION), "both are unlinked blessed stacks (the guard applies)")
	# The target: one physical fixture sword in the bag.
	world.inventory[str(sword.name)] = int(world.inventory.get(str(sword.name), 0)) + 1
	world._sync_item_instances()
	var sword_id: String = ""
	for id: Variant in world.item_instances:
		var entry: Variant = world.item_instances[id]
		if entry is Dictionary and str(entry.get("name", "")) == str(sword.name) and not world._is_instance_equipped(str(id)):
			sword_id = str(id)
	if not check(not sword_id.is_empty(), "a physical fixture sword in the bag"):
		world.queue_free()
		return
	world.inventory[SCROLL] = 2
	world.inventory[POTION] = 1
	world.hud.refresh_inventory(world.inventory)
	var hud: Node = world.hud

	# 1. Bag tap and quick slot: refused with the reason, nothing spent.
	hud.message_label.text = ""
	hud.inventory_item_activated.emit(SCROLL)
	await process_frame
	check(_refused(world) and str(hud.get("enhancement_scroll_name")) != SCROLL and int(world.inventory.get(SCROLL, 0)) == 2,
		"a bag tap on the blessed scroll stack is refused with the reason: " + _message(world))
	hud.message_label.text = ""
	hud.inventory_item_activated.emit(POTION)
	await process_frame
	check(_refused(world) and int(world.inventory.get(POTION, 0)) == 1, "a bag tap on the blessed non-scroll stack is refused with the reason")
	check(not world._quickslot_item_supported(SCROLL) and not world._quickslot_item_supported(POTION), "neither stack can be put on a quick slot")

	# 2. The enchant scroll list (EnchantScene scroll tab) lists the scroll
	#    balance, not the potion, and selecting it opens its targets.
	var window = WINDOW.new()
	window._hud = weakref(hud)
	window._tab = "scroll"
	var listing: Array = window._listing(hud)
	var index: int = listing.find_custom(func(row: Dictionary) -> bool: return str(row.get("reference", "")) == SCROLL)
	check(index >= 0 and int(listing[index].count) == 2, "the scroll tab lists the blessed scroll balance: " + str(listing))
	check(listing.all(func(row: Dictionary) -> bool: return str(row.get("name", "")) != POTION), "the scroll tab never lists the blessed potion")
	hud.message_label.text = ""
	var selected: Dictionary = window._slot_pressed(index) if index >= 0 else {}
	await process_frame
	check(selected.get("scroll_activated", "") == SCROLL, "the scroll row is selected: " + str(selected))
	var candidates: Array = hud.get("enhancement_candidates") as Array
	var target: Dictionary = {}
	for row: Variant in candidates:
		if row is Dictionary and str(row.get("target_id", "")).ends_with("@@@" + sword_id): target = row
	check(str(hud.get("enhancement_scroll_name")) == SCROLL and not target.is_empty() and not _refused(world),
		"the window's selection opens the scroll's targets (the guard does not refuse it): " + _message(world))
	# The same marked selection cannot carry the non-scroll stack past the guard.
	hud.message_label.text = ""
	world._activate_inventory_input(POTION, false, {"enchant_scroll_list": true})
	await process_frame
	check(_refused(world) and int(world.inventory.get(POTION, 0)) == 1, "a list selection of the non-scroll stack is still refused")

	# 3. 강화 시작 from the window: accepted, one scroll spent, saved.
	if target.is_empty():
		world.queue_free()
		return
	window._scroll = SCROLL
	window._candidates = candidates
	window._selected = str(target.target_id)
	window._tab = "equip"
	var level_before: int = world._item_instance_level(sword_id, str(sword.name))
	var save_before: String = FileAccess.get_sha256(world.save_path()) if FileAccess.file_exists(world.save_path()) else ""
	var requested: Dictionary = window._enchant_requested()
	for _i: int in 3: await process_frame
	var level_after: int = world._item_instance_level(sword_id, str(sword.name))
	evidence["enchant"] = {"requested":requested, "level":[level_before, level_after], "scrolls_left":int(world.inventory.get(SCROLL, 0)), "message":_message(world)}
	check(requested.get("ok", false), "the window accepts 강화 시작: " + str(requested))
	check(int(world.inventory.get(SCROLL, 0)) == 1, "exactly one blessed scroll is spent: " + str(evidence.enchant))
	check(level_after == level_before + 1, "the +0 sword is enchanted once (+0 weapon roll is a certain success): " + str(evidence.enchant))
	var save_after: String = FileAccess.get_sha256(world.save_path()) if FileAccess.file_exists(world.save_path()) else ""
	check(not save_after.is_empty() and save_after != save_before, "the roll is saved durably")
	# The receipt: the saved character reloads with the spent scroll and the level.
	world._load_game(true)
	await process_frame
	check(int(world.inventory.get(SCROLL, 0)) == 1 and world._item_instance_level(sword_id, str(sword.name)) == level_before + 1,
		"the reloaded save keeps one blessed scroll and the enchanted sword")
	check(int(world.inventory.get(POTION, 0)) == 1, "the refused blessed potion is kept")
	evidence["pack_unlinked_bless_variants"] = _pack_count(world) if not ROWS.identity().is_empty() else "no original pack: run with the pack to count"
	world.queue_free()
	await process_frame

## With the original pack: the distinct (ItemClassID, Bless 2/3) rows of
## NpcItemDropView whose base is a non-equipment native item, split by
## whether the variant has its own catalog row, whether the guard applies
## (its base row resolves by name) and whether the enchant scroll list
## still opens it. Representative IDs are the first refused ones.
func _pack_count(world: Node) -> Dictionary:
	var count: int = ROWS.row_count("NpcItemDropView")
	var ids: Variant = ROWS.column("NpcItemDropView", "ItemClassID")
	var blesses: Variant = ROWS.column("NpcItemDropView", "Bless")
	var pairs: Dictionary = {}
	for index: int in count:
		var item_id: int = int(ids[index]) if ids != null and ids.size() == count else int(ROWS.row_at("NpcItemDropView", index).get("ItemClassID", 0))
		var bless: int = int(blesses[index]) if blesses != null and blesses.size() == count else int(ROWS.row_at("NpcItemDropView", index).get("Bless", 0))
		if bless in [2, 3]: pairs["%d:%d" % [item_id, bless]] = true
	var result: Dictionary = {"drop_rows":count, "bless_pairs":pairs.size(), "equipment":0, "no_native_record":0, "own_catalog_row":0,
		"unlinked":0, "guard_applies":0, "enchant_list_opens":0, "refused":0, "refused_samples":[], "enchant_list_samples":[]}
	var finder := Callable(world, "_find_catalog_item_record")
	var keys: Array = pairs.keys()
	keys.sort()
	for key: String in keys:
		var item_id: int = int(key.get_slice(":", 0))
		var bless: int = int(key.get_slice(":", 1))
		var base: Dictionary = world.source_item_definition(item_id).get("native_record", {})
		if base.is_empty():
			result.no_native_record += 1
			continue
		if DROPS.equipment(base):
			result.equipment += 1
			continue
		var variant: Dictionary = DROPS.variant_item(base, bless)
		var name: String = str(variant.get("name", ""))
		if not world._find_catalog_item_record(name).is_empty():
			result.own_catalog_row += 1
			continue
		result.unlinked += 1
		if DROPS.bless_stack_record(name, finder).is_empty(): continue
		result.guard_applies += 1
		var sample: String = "%d/%d %s" % [item_id, bless, name]
		if world._enchant_list_scroll(name, {"enchant_scroll_list": true}):
			result.enchant_list_opens += 1
			if result.enchant_list_samples.size() < 10: result.enchant_list_samples.append(sample)
		else:
			result.refused += 1
			if result.refused_samples.size() < 10: result.refused_samples.append(sample)
	return result
