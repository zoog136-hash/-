extends SceneTree
## Legacy original skill books (user report 2026-11-28 "스킬들, 아이템들 사용 안
## 되는 게 많아"). 93 original BuffCardDrawer rows (마법서 (라이트)(각인) #260,
## [기사] 기술서 (데몰리션)(각인) #130931, 정령의 수정 (버닝 웨폰) #342 …) carry no
## ItemBonus/BuffCardID; merchants and boxes still give some of them, and the
## bag showed 사용 then "원본 표에 이 아이템의 사용 규칙이 없거나 … 보관용".
## Each has a later row with the exact same original Name and a defined
## BuffCardID (#130931 → #177822). TWILIGHT 근사: the legacy book learns that
## row's skill through the existing skill-book owner. With the pinned 523
## tables the grant button and two real touches in the original bag learn it
## (knight #130931) or give the exact-name row's own refusal. user:// restored.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const SLOTS = preload("res://scripts/ui/original_ui/source_main_inventory_slots.gd")
const LEGACY = preload("res://scripts/loot/legacy_skill_book523.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
## [legacy id, exact-name row, expected: learn / its twin's refusal]
const CASES = [[130931, 177822, "learn"], [5731, 177452, "refusal"], [342, 177262, "refusal"]]
const OLD_REFUSAL = "원본 표에 이 아이템의 사용 규칙이 없거나"
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var user_files: Dictionary = {}
var w: Node
var hud: Node
var base: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("LEGACY_SKILL_BOOKS_FAIL ", label)
	return condition

func _initialize() -> void: call_deferred("run")

func frames(count: int = 4) -> void:
	for frame: int in count: await process_frame

func rules() -> void:
	var stack: String = FileAccess.get_file_as_string("res://scripts/loot/current523_native_stack.gd")
	check(stack.contains("var legacy_book: Dictionary=LEGACY_BOOKS.twin_spec(record,definition)"), "the bag owner asks for a legacy book's exact-name row")
	check(stack.find("LEGACY_BOOKS.twin_spec") > stack.find('if spec.get("kind")=="source_skill_book" and'), "a book's own rule always wins")
	check(LEGACY.twin_spec({}, {"original_item":{"CategoryID":83,"TestItem":false,"Name":"x"},"item_bonus":[{}]}).is_empty(), "a book with any ItemBonus is never redirected")
	check(LEGACY.twin_spec({}, {"original_item":{"CategoryID":78,"TestItem":false}}).is_empty(), "only BuffCardDrawer rows are considered")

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

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0; event.position = at; event.pressed = pressed
	root.push_input(event, true)

func tap(at: Vector2) -> void:
	touch(at, true); await process_frame
	touch(at, false); await frames(4)

func open_bag() -> bool:
	if hud.original_inventory_is_open() and hud.active_section == "inventory": return true
	if hud.original_inventory_is_open(): hud.toggle_inventory(); await frames(2)
	if hud.workspace != null and hud.workspace.visible and hud.has_method("_close_workspace"): hud._close_workspace()
	hud.toggle_inventory()
	await frames(6)
	return hud.original_inventory_is_open()

func slot_point(ref: String) -> Vector2:
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	for attempt: int in 40:
		if view._hits.has(ref):
			var control: Control = view._hits[ref].control
			var point: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
			if str(hud.original_inventory_hit_at(point).get("reference", "")) == ref: return point
		var step := InputEventScreenDrag.new()
		step.index = 0; step.relative = Vector2(0, -60)
		view._forward_scroll_input(step)
		await process_frame
	return Vector2.INF

func marker(ref: String) -> String:
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	if not view._hits.has(ref): return "<no slot>"
	var node: Variant = view._hits[ref].native_slot_scene.get("source_nodes").get(SLOTS.ACTION)
	if not is_instance_valid(node) or not (node as Node2D).is_visible_in_tree(): return ""
	return str(node.get_meta("source_text").original_options.get("text", "")) if node.has_meta("source_text") else ""

func record(id: int) -> Dictionary:
	return D.variant_item(D.definition_id(str(id)).get("native_record", {}), 1)

func reset() -> void:
	w.consumable_service.import_state(base.consumable.duplicate(true))
	w.original_skills.catalog.import_state(base.skills.duplicate(true))
	w.inventory = {}; w.item_instances = {}; w.item_use_cooldowns = {}
	w.patch523_owner_state_problem = ""; w.quest_service.save_blocked = false
	hud.message_label.text = ""
	w._update_hud(); hud.refresh_inventory(w.inventory)

func reference(name: String) -> String:
	for entry: Dictionary in hud.lineage_inventory_ui._inventory_entries():
		var ref: String = str(entry.get("reference", ""))
		if ref.get_slice("@@@", 0) == name: return ref
	return ""

## Grant button handler → two real touches. [message, used, learned changed]
func touch_use(id: int) -> Array:
	reset()
	var catalog: Dictionary = w._catalog_item_from_source_id("m523:item:" + str(id))
	hud.catalog_category = "아이템"; hud.selected_catalog_record = catalog
	var button: Variant = hud.get("playtest_grant_button")
	if is_instance_valid(button): (button as Button).pressed.emit()
	else: hud._request_playtest_catalog_grant()
	var name: String = str(catalog.get("name", ""))
	if not await open_bag(): return ["<bag>", 0, false]
	hud.refresh_inventory(w.inventory); await frames(2)
	var ref: String = reference(name)
	var at: Vector2 = await slot_point(ref) if not ref.is_empty() else Vector2.INF
	if not at.is_finite(): return ["<slot>", 0, false]
	var before: int = int(w.inventory.get(name, 0))
	var skills: String = JSON.stringify(w.original_skills.catalog.export_state())
	hud.message_label.text = ""
	await tap(at)
	var shown: String = marker(ref)
	await tap(at)
	await frames(4)
	return [str(hud.message_label.text), before - int(w.inventory.get(name, 0)), JSON.stringify(w.original_skills.catalog.export_state()) != skills, shown]

func runtime() -> void:
	for case: Array in CASES:
		var legacy: Dictionary = record(case[0])
		var twin_own: Dictionary = preload("res://scripts/loot/current523_native_fields.gd").full(record(case[1])).get("source_use_spec", {})
		var spec: Dictionary = STACK.profile(legacy).get("spec", {})
		check(STACK.profile(legacy).get("kind") == "skill_book" and spec.get("spell_class_id") == twin_own.get("spell_class_id"), "#%d learns the exact-name #%d spell" % [case[0], case[1]])
	snapshot_user("user://")
	root.size = Vector2i(2048, 919)
	w = load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer = -100000
	if not check(QA.enter_game(w, "기사"), "actual Main map entry"): return
	hud = w.hud
	w.field_population.set_process(false); w.player.set_physics_process(false)
	w._clear_monsters(); w._clear_drops()
	w.level = 85
	base = {"consumable":w.consumable_service.export_state().duplicate(true),"skills":w.original_skills.catalog.export_state().duplicate(true)}
	await frames(20)
	var table: Dictionary = {}
	for case: Array in CASES:
		var used: Array = await touch_use(case[0])
		table[str(case[0])] = used
		check(used.size() > 3 and used[3] == "사용", "#%d shows 사용 (%s)" % [case[0], str(used)])
		check(not str(used[0]).contains(OLD_REFUSAL), "#%d is no longer kept as storage-only (%s)" % [case[0], used[0]])
		if case[2] == "learn":
			check(used[1] == 1 and used[2], "#%d is used once and its skill is learned (%s)" % [case[0], str(used)])
		else:
			var twin: Array = await touch_use(case[1])
			table[str(case[1])] = twin
			check(used[1] == 0 and used[0] == twin[0], "#%d gives the same original answer as #%d (%s / %s)" % [case[0], case[1], used[0], twin[0]])
	evidence["cases"] = table
	reset()
	w.queue_free()
	await frames(4)
	restore_user("user://")

func run() -> void:
	rules()
	if not SOURCE.not_installed(): await runtime()
	print("LEGACY_SKILL_BOOKS_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed(), "legacy skill books on actual Main with original rows")))
	quit(0 if failures.is_empty() else 1)
