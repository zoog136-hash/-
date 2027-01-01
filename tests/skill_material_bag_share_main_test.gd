extends SceneTree
## A spell paid with an original material stack (AUTO 네이쳐스 블레싱: 5 정령옥
## each cast) changes one stack, yet its payment copied every record of the bag
## twice and each check and the save compared all of them again. Actual Main
## with the original pack: the untouched entries stay the live ones, the file is
## the one the whole-bag copy wrote, a refused write gives nothing up, and an
## edit nobody announced is still found. AUTO's questions between two casts read
## the bag once, and every change of it or of a lock gives the answer of a full
## reading at once.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const MATERIAL := 254
const POTION := 233
const SCROLL := 313
var world: Node
var skill: Dictionary = {}
var checks: int = 0
var failures: Array[String] = []
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SKILL_MATERIAL_SHARE_FAIL: ", label)
	return ok

func run() -> void:
	if PRESENCE.definitions():
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		for i: int in 6: await process_frame
		if check(QA.enter_game(world, "마법사"), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			world.background_transactions_enabled = false
			world.level = 85
			pack_ran = true
			play()
		world.queue_free()
		for i: int in 4: await process_frame
	print("SKILL_MATERIAL_SHARE_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures}, pack_ran, "skill material payment on actual Main")))
	quit(0 if failures.is_empty() else 1)

func uid_of(id: int) -> String:
	for uid: String in world.item_instances:
		if int(world.item_instances[uid].get("record", {}).get("source_item_class_id", 0)) == id: return uid
	return ""

func held(uid: String) -> int: return int(world.item_instances[uid][STACK.QUANTITY]) if world.item_instances.has(uid) else 0

func saved() -> Dictionary:
	var disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	return disk if disk is Dictionary else {}

## Saved values as text. The two writes may fall on either side of a second:
## the save's own clock marks (unconfirmed523 "latest_at" and the time of the
## offline reward's "mark") are not compared.
func text(value: Variant) -> String:
	return RegEx.create_from_string("(\"latest_at\":|\"mark\":\\{\"at\":)[0-9.]+").sub(JSON.stringify(value, "", false, true), "${1}0", true)

## The payment as it was: a full copy of the bag, and a full copy as its seal.
func whole_bag_payment() -> Error:
	var plan: Dictionary = world.original_skills.material_plan(skill)
	var paid: Dictionary = STACK.stage_debit(world, plan.physical_materials)
	if not paid.get("ok", false): return ERR_INVALID_DATA
	var payload: Dictionary = paid.overrides
	payload.consumable_state.erase(STACK.SKILL_MATERIAL_USES)
	payload["mp"] = int(world.mp) - int(skill.get("mp", 0))
	payload["hp"] = int(world.hp) - int(skill.get("hp", 0))
	STACK.busy = true
	STACK._candidate_kind = "skill_material_use"
	STACK._candidate = payload.duplicate(true)
	var result: Error = world._save_game(true, payload)
	STACK._candidate = {}
	STACK._candidate_kind = ""
	STACK.busy = false
	return result

func play() -> void:
	var catalog: Object = world.original_skills.catalog
	for row: Dictionary in catalog.records:
		if str(row.name) == "위크니스" and (row.get("classes", [row.get("class", "")]) as Array).has("마법사"): skill = catalog.resolve(row)
	check(INV.commit(world, [MATERIAL, POTION, SCROLL].map(func(id: int) -> Dictionary: return {"item_class_id":id, "amount":9, "bless_raw":1, "enchant":0}), {"kind":"skill_material_share"}), "items held")
	var gear: Array = []
	for row: Dictionary in world.catalog_db["아이템"]:
		if gear.size() < 12 and row.get("source_m_native_item", false) and INV.D.equipment(row): gear.append({"item_class_id":int(row.source_item_class_id), "amount":1, "bless_raw":1, "enchant":0})
	check(INV.commit(world, gear, {"kind":"skill_material_share"}), "gear held")
	for key: Variant in world.inventory.keys():
		if str(key) in ["마력의 돌", "마력의 돌 (각인)"]: world.inventory.erase(key)
	world.mp = 1000
	world.hp = 1000
	check(world._save_game(true) == OK, "saved before")
	var stone: String = uid_of(MATERIAL)
	if not check(world.item_instances.size() >= 12 and world.original_skills.material_plan(skill).get("physical_materials", []).size() == 1, "one stack pays"): return
	# A lock on that one stack: nothing to pay with, and the reason is the lock.
	var locks: Dictionary = world.ui_preferences.get_or_add("item_locks", {})
	var lock: String = str(world.item_instances[uid_of(MATERIAL)].name) + "@@@" + uid_of(MATERIAL)
	locks[lock] = true
	check(str(world.original_skills.material_plan(skill).reason).contains("아이템이 잠겨있어"), "a locked original stack: " + str(world.original_skills.material_plan(skill).reason))
	locks.erase(lock)

	# The whole-bag payment writes the file but is not adopted; the real one then
	# starts from the same state and must write the same file.
	var before: Dictionary = world.item_instances.duplicate(true)
	check(whole_bag_payment() == OK, "the whole-bag payment is saved")
	var wanted: Dictionary = saved()
	var entries: Dictionary = world.item_instances.duplicate()
	var mp: int = world.mp
	check(world.original_skills.spend(skill), "the spell is paid")
	var written: Dictionary = saved()
	for key: Variant in wanted:
		check(text(written.get(key)) == text(wanted[key]), "the file says the same: " + str(key))
	check(written.size() == wanted.size() and held(stone) == 8 and world.mp == mp - int(skill.get("mp", 0)), "one unit and its MP once")
	var expected: Dictionary = before.duplicate(true)
	expected[stone][STACK.QUANTITY] = 8
	expected[stone].source_native_stack_used_quantity = 1
	check(JSON.stringify(world.item_instances, "", false, true) == JSON.stringify(expected, "", false, true), "nothing else in the bag changed")
	var kept: int = 0
	for uid: String in entries: kept += int(is_same(world.item_instances[uid], entries[uid]))
	check(kept == entries.size() - 1 and not is_same(world.item_instances[stone], entries[stone]) and held(stone) == 8 and int(entries[stone][STACK.QUANTITY]) == 9, "only the paid stack is copied: %d of %d kept" % [kept, entries.size()])

	# An edit nobody announced, on a row the spell does not touch.
	var gear_uid: String = uid_of(int(gear[3].item_class_id))
	world.item_instances[gear_uid]["is_locked"] = true
	check(world.original_skills.spend(skill) and saved().get("item_instances", {}).get(gear_uid, {}).get("is_locked") == true, "an edited row is written as it is now")
	var potion: String = uid_of(POTION)
	var file: String = FileAccess.get_sha256(world.save_path())
	var units: Variant = world.item_instances[potion][STACK.QUANTITY]
	world.item_instances[potion][STACK.QUANTITY] = 99
	mp = world.mp
	check(not world.original_skills.spend(skill) and held(stone) == 7 and world.mp == mp and FileAccess.get_sha256(world.save_path()) == file, "another stack's forged quantity refuses the payment")
	world.item_instances[potion][STACK.QUANTITY] = units

	# A write that fails.
	var bag: String = JSON.stringify(world.item_instances, "", false, true)
	var counts: Dictionary = world.inventory.duplicate(true)
	var ledger: Dictionary = world.consumable_service.export_state()
	var block: String = world.save_path() + ".tmp"
	if check(DirAccess.make_dir_absolute(block) == OK, "the writer is blocked"):
		check(not world.original_skills.spend(skill) and STACK.save_paused(), "the failed write refuses the spell: " + str(world.hud.message_label.text))
		DirAccess.remove_absolute(block)
		check(JSON.stringify(world.item_instances, "", false, true) == bag and world.inventory == counts and world.consumable_service.export_state() == ledger and world.mp == mp and FileAccess.get_sha256(world.save_path()) == file, "bag, counts, ledger, MP and file are as before")
		STACK._refused_until_ms = 0
		check(world.original_skills.spend(skill) and held(stone) == 6 and int(saved().item_instances[stone][STACK.QUANTITY]) == 6, "the next try pays once: " + str(world.hud.message_label.text))
	# Down to the last unit: the stack leaves the bag.
	while world.item_instances.has(stone) and checks < 200:
		world.mp = 1000
		if not check(world.original_skills.spend(skill), "paid again"): break
	check(not world.item_instances.has(stone) and not saved().item_instances.has(stone) and saved().item_instances.size() == entries.size() - 1, "the last unit takes the stack with it")
	remembered()

## The kept answer, a full reading of the bag and the reason wanted.
func answers(label: String, payable: bool, scans: int = 1, words: String = "") -> void:
	var skills: Object = world.original_skills
	var before: int = skills.material_scans
	var kept: String = ""
	for i: int in 50: kept = skills.cost_reason(skill)
	var read: int = skills.material_scans - before
	var plan: Dictionary = skills.material_plan(skill)
	skills.material_answers_kept = false
	var full: Dictionary = skills.material_plan(skill)
	var asked: String = skills.cost_reason(skill)
	skills.material_answers_kept = true
	check(kept == asked and plan == full and kept.is_empty() == payable and (words.is_empty() or kept.contains(words)), "%s: %s / %s" % [label, kept, asked])
	check(read <= scans, "%s: %d readings for 50 questions" % [label, read])

func remembered() -> void:
	world.mp = 1000
	world.hp = 1000
	var skills: Object = world.original_skills
	var item: String = str(skill.items.keys()[0])
	var locks: Dictionary = world.ui_preferences.get_or_add("item_locks", {})
	answers("no material", false)
	answers("still none", false, 0)
	# Edited in place, as a pickup and a payment do it, with nothing announced.
	world.inventory[item] = 1
	answers("one picked up", true)
	locks[item] = true
	answers("locked", false, 1, "아이템이 잠겨있어")
	locks[item] = false
	answers("unlocked", true)
	check(skills.spend(skill) and int(world.inventory.get(item, 0)) == 0, "the last one is paid")
	answers("the last one is gone", false)
	world.inventory.erase(item)
	check(INV.commit(world, [{"item_class_id":MATERIAL, "amount":2, "bless_raw":1, "enchant":0}], {"kind":"skill_material_share"}), "an original stack is picked up")
	answers("an original stack", true)
	var uid: String = uid_of(MATERIAL)
	var lock: String = str(world.item_instances[uid].name) + "@@@" + uid
	locks[lock] = true
	answers("the original stack is locked", false, 1, "아이템이 잠겨있어")
	locks.erase(lock)
	answers("the original stack is free", true)
	# A remembered yes pays nothing by itself: the stack is proven at the payment.
	var units: Variant = world.item_instances[uid][STACK.QUANTITY]
	world.item_instances[uid][STACK.QUANTITY] = 99
	var mp: int = world.mp
	check(skills.cost_reason(skill).is_empty() and not skills.spend(skill) and world.mp == mp, "a forged stack is not paid with")
	world.item_instances[uid][STACK.QUANTITY] = units
	world.mark_ownership_changed()
	for left: int in [1, 0]:
		check(skills.spend(skill) and held(uid) == left, "paid down to %d" % left)
		answers("%d left" % left, left > 0)
	# Another amount of the same material is another question.
	world.inventory[item] = 3
	var more: Dictionary = skill.duplicate(true)
	more.items[item] = 4
	check(skills.cost_reason(skill).is_empty() and not skills.cost_reason(more).is_empty(), "three pay one but not four")
	more.items[item] = 3
	check(skills.cost_reason(more).is_empty(), "three pay three")
	# Another bag object (a load, a character change).
	world.inventory = world.inventory.duplicate()
	world.inventory.erase(item)
	answers("another bag", false)
