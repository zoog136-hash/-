extends SceneTree
## Old save form × bag owners that act on one physical stack (user report
## 2026-11-28 "최근 연결했는데 누락"). An older save, or a name-quantity grant
## that could not issue a receipt, keeps an original item as a plain name
## balance. The receipted grant of the same item opened its owner, but the
## plain balance was refused by:
##  - 속성 변환·제거 주문서: "가방에서 잠기지 않은 원본 속성 주문서를 선택하세요"
##  - 속성 세공 주문서: "가방에서 원본 속성 세공 주문서를 선택하세요"
##  - 비법서 (ScrollGachaCraft): "사용할 수 있는 가방의 비법서를 선택하세요"
## Now the bag touch adopts the plain balance as one physical stack (#950 rule)
## and the owner answers as for the receipted grant. With the pinned 523
## tables a plain balance of each is touched twice in the original bag of
## actual Main. user:// is restored.
## TJ 쿠폰 (ScrollBuffCardRetry/AwakenRetry) were physical owners here until the
## coupon system was removed (사용자 결정 2026-12-08). The coupons themselves
## were then removed too (fa4d7b6e4, 사용자 결정 "쿠폰 자체를 삭제해",
## docs/TJ_COUPON_REMOVAL.md): every original item with a PlayerValueReturn
## bonus is in removed_items523 (tj_coupon group), so it has no catalog record,
## new grants are refused, and a held coupon is deleted once on load
## (tj_coupon_items523.gd, tests/tj_coupon_items523_test.gd). The earlier
## "kept in the bag, ordinary cannot-use path" form can no longer be built.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const SLOTS = preload("res://scripts/ui/original_ui/source_main_inventory_slots.gd")
const REMOVED = preload("res://scripts/loot/removed_items523.gd")
const RETIRED = preload("res://scripts/loot/retired_runtime_items523.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
## [id, kind, refusal of the old plain form]
## Former TJ coupon items (ScrollBuffCardRetry / AwakenRetry), now unusable.
const REMOVED_TJ_COUPONS = [244582, 365384]
const CASES = [
	[126472, "element_convert", "가방에서 잠기지 않은 원본 속성 주문서를 선택하세요"],
	[198031, "element_remove", "가방에서 잠기지 않은 원본 속성 주문서를 선택하세요"],
	[223782, "elemental_smith", "가방에서 원본 속성 세공 주문서를 선택하세요"],
	[754, "gacha_craft_book", "사용할 수 있는 가방의 비법서를 선택하세요"],
]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var user_files: Dictionary = {}
var w: Node
var hud: Node
var bag: Control
var base: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("PLAIN_BALANCE_OWNERS_FAIL ", label)
	return condition

func _initialize() -> void: call_deferred("run")

func frames(count: int = 4) -> void:
	for frame: int in count: await process_frame

func rules() -> void:
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	check(world.contains("func _plain_balance_needs_physical(record: Dictionary) -> bool:"), "physical-stack owners are named")
	check(world.contains("var adopted: Dictionary=native_owner.adopt_plain_balance(self,item_name,selected_source)"), "the bag touch adopts a plain balance for them")
	check(world.find("_plain_balance_needs_physical(selected_source)") < world.find('if selected_source.get("source_m_native_item") == true and NATIVE_FIELDS.field(selected_source,"source_category_name") == "ScrollGachaCraft":'), "adoption runs before the first physical owner")
	check(not world.contains("tj_coupons.") and not world.contains("try_open_owned_coupon") and not world.contains("owns_physical_coupon_definition"), "the removed TJ coupon owner is no longer routed")
	var stack: String = FileAccess.get_file_as_string("res://scripts/loot/current523_native_stack.gd")
	check(stack.contains("var rest: int=plain_balance_remaining(world,item_name)")
			and stack.contains("if not entry.has(RECEIPT):return 0 # Another owner's physical form."), "another owner's physical entry is never adopted")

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
	# Since 2c01decc (2026-12-19, #1888) the original bag stays open below
	# a window opened after it and closes only by its X, so an open bag may
	# lie under the previous case's window (its slots then belong to that
	# window). Close it by its X and open it again on top.
	if hud.original_inventory_is_open():
		hud.original_main_ui_controller.close_inventory()
		await frames(2)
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

func reset() -> void:
	w.consumable_service.import_state(base.consumable.duplicate(true))
	w.inventory = {}; w.item_instances = {}; w.item_use_cooldowns = {}
	w.patch523_owner_state_problem = ""; w.quest_service.save_blocked = false
	hud.message_label.text = ""
	if hud.workspace != null and hud.workspace.visible and hud.has_method("_close_workspace"): hud._close_workspace()
	w._update_hud(); hud.refresh_inventory(w.inventory)

func runtime() -> void:
	snapshot_user("user://")
	root.size = Vector2i(2048, 919)
	w = load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer = -100000
	if not check(QA.enter_game(w, "기사"), "actual Main map entry"): return
	hud = w.hud; bag = hud.lineage_inventory_ui
	w.field_population.set_process(false); w.player.set_physics_process(false)
	w._clear_monsters(); w._clear_drops()
	w.level = 85; w.gold = 100000000
	base = {"consumable":w.consumable_service.export_state().duplicate(true)}
	await frames(20)
	var table: Dictionary = {}
	for case: Array in CASES:
		reset()
		var record: Dictionary = w._catalog_item_from_source_id("m523:item:" + str(case[0]))
		var name: String = str(record.get("name", ""))
		if not check(not name.is_empty(), "#%d has a catalog record" % case[0]): continue
		# The old save form: a name balance without any physical receipt.
		w.inventory[name] = 2; w._sync_item_instances(); w._save_game(true)
		if not check(await open_bag(), "#%d the original bag opens" % case[0]): continue
		hud.refresh_inventory(w.inventory); await frames(2)
		var at: Vector2 = await slot_point(name)
		if not check(at.is_finite(), "#%d has an original bag slot" % case[0]): continue
		var section: String = str(hud.active_section)
		await tap(at)
		check(marker(name) == "사용", "#%d %s shows 사용 (%s)" % [case[0], case[1], marker(name)])
		await tap(at)
		await frames(4)
		var message: String = str(hud.message_label.text)
		var physical: int = 0
		for entry: Variant in w.item_instances.values():
			if entry is Dictionary and entry.get("name") == name and entry.has("source_native_stack_receipt"): physical += 1
		check(message != str(case[2]), "#%d %s: the old plain balance is no longer refused (%s)" % [case[0], case[1], message])
		check(physical == 1 and int(w.inventory.get(name, 0)) == 2, "#%d %s: it became one physical stack, nothing spent before confirming" % [case[0], case[1]])
		table[str(case[0])] = {"message":message.left(60),"section":str(hud.active_section) if str(hud.active_section) != section else ""}
	evidence["cases"] = table
	var removed: Dictionary = {}
	for id: int in REMOVED_TJ_COUPONS:
		reset()
		# Removed coupons (fa4d7b6e4): no catalog record, no new grant, no TJ
		# screen. Held ones are deleted on load (tj_coupon_items523_test).
		var record: Dictionary = w._catalog_item_from_source_id("m523:item:" + str(id))
		check(REMOVED.tj_coupon(id), "#%d is in the removed TJ coupon group (PlayerValueReturn)" % id)
		check(record.is_empty(), "#%d removed TJ coupon has no catalog record (%s)" % [id, str(record.get("name", ""))])
		var staged: Dictionary = INVENTORY.stage(w, [{"item_class_id":id,"amount":1,"bless_raw":1,"enchant":0}], {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
		check(not staged.get("ok", false) and str(staged.get("error", "")) == RETIRED.REASON, "#%d removed TJ coupon: a new grant is refused (%s)" % [id, str(staged.get("error", ""))])
		check(str(hud.active_section) != "tj_coupons", "#%d removed TJ coupon: no TJ coupon screen opens" % id)
		removed[str(id)] = {"catalog":not record.is_empty(),"grant":str(staged.get("error", "")).left(60)}
	evidence["removed_tj_coupons"] = removed
	reset()
	w.queue_free()
	await frames(4)
	restore_user("user://")

func run() -> void:
	rules()
	if not SOURCE.not_installed(): await runtime()
	print("PLAIN_BALANCE_OWNERS_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed(), "plain balance owners on actual Main with original rows")))
	quit(0 if failures.is_empty() else 1)
