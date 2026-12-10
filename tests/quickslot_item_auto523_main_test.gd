extends "res://tests/quickslot_register523_main_test.gd"
## Run the source path with the pinned 523 tables and UI49 installed at boot.
const SOURCE := preload("res://scripts/resources/current523_definition_rows.gd")
const SUPPLY := preload("res://scripts/loot/patch523_item_inventory.gd")
const STOCK := preload("res://scripts/loot/current523_native_stack.gd")
const EFFECTS := preload("res://scripts/loot/source523_item_effects.gd")
const WRITER := preload("res://scripts/skills/save_writer.gd")
const MATERIAL := 366
const DIAMOND := 549
const SECOND_DIAMOND := 2692
const ELIXIR := 344191
const HASTE := 380
const FOOD := 887
const HOLY_WATER := 226618
const WEAPON := 326

var world: TwilightWorld
var hud: Node
var references: Dictionary = {}

func run() -> void:
	root.size = Vector2i(1280,574)
	if check(not FileAccess.file_exists("user://twilight_v20_save.json"),"isolated single-character profile"):
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		world.set_process(false)
		world.player.set_physics_process(false)
		world.field_population.set_process(false)
		world.save_timer = -100000
		if check(QA.enter_game(world),"real Main entry"):
			await frames()
			hud = world.hud
			world.quickslots.clear()
			world._normalize_quickslots()
			world.ui_preferences.edited_quickslots[world.job_class] = true
			world._publish_player_quickslot_hud()
			if OS.get_environment("TWILIGHT_SOURCE_UI").is_empty(): await _fallback()
			else: await _source()
		world.queue_free()
		await frames()
	print("QUICKSLOT_ITEM_AUTO523_MAIN_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not OS.get_environment("TWILIGHT_SOURCE_UI").is_empty(), "original UI49 quickslot item AUTO with verified definitions")))
	quit(0 if failures.is_empty() else 1)

func _fallback() -> void:
	var material: String = "가방 등록 검증 재료"
	var legacy: String = "드래곤의 다이아몬드"
	var rows: Array = world.catalog_db["아이템"]
	rows.append({"name":material,"slot":"material","type":"재료"})
	world._index_catalog_item_sources()
	world.inventory[material] = 3
	world.inventory[legacy] = 2
	world.mark_ownership_changed()
	world._update_hud()
	hud.quickslot_assignment_requested.emit(hud.quickslot_index(6),"item",material)
	hud.quickslot_assignment_requested.emit(hud.quickslot_index(7),"item",legacy)
	check(world.quickslots[hud.quickslot_index(6)].get("id") == material,"owned material is assignable without a use action")
	await tap(center(slot_control(hud,6)))
	check(world.inventory[material] == 3 and hud.message_label.text.contains("직접 사용할 수 없"),"inert material tap explains the refusal")
	await _pull(7,1.0)
	check(_auto(7),"old name-keyed diamond supports the same AUTO gesture")
	world.ain_service.blessing = 201
	await _poll()
	check(world.inventory[legacy] == 2 and world.ain_service.blessing == 201,"old stock waits at 201")
	world.ain_service.blessing = 200
	check(world._save_game(true) == OK,"saved old name-keyed stock before a failed write")
	var old_save: String = FileAccess.get_sha256(world.save_path())
	world.equipment_collections.test_save_writer = func(_path: String,_data: Dictionary) -> Error: return ERR_CANT_CREATE
	await _poll()
	world.equipment_collections.test_save_writer = Callable()
	check(world.inventory.get(legacy,0) == 2 and world.ain_service.blessing == 200 and FileAccess.get_sha256(world.save_path()) == old_save,"a failed old-stock charge preserves the live and stored balance and stock")
	world._load_game(true)
	await _poll()
	check(world.inventory.get(legacy,0) == 1 and world.ain_service.blessing == 300,"old stock charges once at 200 after the saved reload")
	await _pull(7,-1.0)
	world.ain_service.blessing = 199
	await _poll()
	check(not _auto(7) and world.inventory.get(legacy,0) == 1 and world.ain_service.blessing == 199,"AUTO OFF holds old stock at 199")
	await tap(center(slot_control(hud,7)))
	check(world.inventory.get(legacy,0) == 0 and world.ain_service.blessing == 299,"manual old-stock tap still uses the same charge owner")

func _source() -> void:
	if not check(SOURCE.identity().get("source_sha256") == SOURCE.SOURCE_SHA,"verified source at startup"): return
	if not check(is_instance_valid(hud.original_main_ui_controller) and hud.original_main_ui_controller._pack.manifest_sha256 == "9056ebe9d8faf2c1a43d813fcdfb34c42eb5acfebf8c150dd50916db20babf2d","exact installed UI51"): return
	evidence["capture_finished_refresh"] = hud.pointer_transfer.has_signal("capture_finished")
	world.level = 80
	world.self_mode_enabled = false
	world.ain_service.auto_recharge = false
	world.player.set_auto_enabled(false)
	var grants: Array = []
	for id: int in [MATERIAL,DIAMOND,SECOND_DIAMOND,ELIXIR,HASTE,FOOD,HOLY_WATER,WEAPON]:
		var record: Dictionary = world.source_item_definition(id).get("native_record",{})
		if not check(not record.is_empty(),"real original ItemClass #%d" % id): return
		if world._catalog_item_from_source_id(str(record.sourceId)).is_empty(): world.catalog_db["아이템"].append(record)
		var amount: int=1 if id == WEAPON else (5 if id == DIAMOND else 3)
		grants.append({"item_class_id":id,"amount":amount,"bless_raw":1,"enchant":0})
	world._index_catalog_item_sources()
	if not check(SUPPLY.commit(world,grants,{"kind":"quickslot_item_auto523_test"}),"exact source grants and durable initial ownership"): return
	for uid: String in world.item_instances:
		var row: Dictionary = world.item_instances[uid]
		var id: int = int(row.get("record",{}).get("source_item_class_id",0))
		references[id]=str(row.name)+"@@@"+uid
	hud.toggle_inventory()
	await frames()
	if not check(hud.original_inventory_is_open(),"original bag opens"): return
	for pair: Array in [[MATERIAL,8],[DIAMOND,6],[SECOND_DIAMOND,0],[ELIXIR,1],[HASTE,7],[FOOD,4],[HOLY_WATER,2],[WEAPON,9]]:
		if not await _register(pair[0],pair[1]): return
	await _bag_diamond()
	hud.toggle_inventory()
	await frames()
	if not check(not hud.original_inventory_is_open(),"bag is closed before quickslot tap"): return
	var material_before: int = _remaining(MATERIAL)
	await tap(center(slot_control(hud,8)))
	var refusal: String = hud.message_label.text
	# A quick slot tap is the bag's own use (world _activate_inventory_input):
	# a material answers with the bag's explanation (current523_native_stack:
	# "원본 소비 재료입니다 · 해당 스킬·제작에서 …", shown cleaned).
	check(_remaining(MATERIAL) == material_before and (refusal.contains("소비 재료입니다") or refusal.contains("보존") or refusal.contains("직접 사용할 수 없")),"original material is visible and inert (%s)" % refusal)
	await _pull(8,1.0)
	check(not _auto(8) and _remaining(MATERIAL) == material_before,"material cannot be made automatic")
	var weapon_id: String = _uid(WEAPON)
	await tap(center(slot_control(hud,9)))
	check(world._is_instance_equipped(weapon_id),"touch equips the original physical weapon")
	await tap(center(slot_control(hud,9)))
	check(not world._is_instance_equipped(weapon_id),"touch again uses existing unequip")
	world._set_item_locked(references[WEAPON],true)
	await tap(center(slot_control(hud,9)))
	check(not world._is_instance_equipped(weapon_id) and hud.message_label.text.contains("잠긴"),"same registered weapon remains protected when locked")
	await _pull(2,1.0)
	check(not _auto(2) and _remaining(HOLY_WATER) == 3,"EXP-granting holy water stays manual")
	await _charges()
	await _busy_save_diamond()
	await _global_charge_overlap()
	await _buffs()
	await _plain_diamond()

func _visible_bag_item(id: int) -> Control:
	var reference: String = str(references.get(id,""))
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	var control: Control = view._hits.get(reference,{}).get("control")
	if not is_instance_valid(control) or not view._inside_scroll_view(center(control)):
		for row: int in view._lines.size():
			if not view._lines[row].values().has(reference): continue
			var target: float = -view._row_y-view.ROW_PITCH*(row+1)-view._view_height()*0.5
			var scale: float = absf(view._scroll_content.get_global_transform_with_canvas().get_scale().y)
			view.scroll_by((target-view._scroll_content.position.y)*scale)
			break
		control = view._hits.get(reference,{}).get("control")
	return control if is_instance_valid(control) and view._inside_scroll_view(center(control)) else null

func _register(id: int, visible: int) -> bool:
	var control: Control = _visible_bag_item(id)
	if not check(is_instance_valid(control),"visible exact bag row #%d" % id): return false
	var to: Vector2 = center(slot_control(hud,visible))
	if not check(root.get_visible_rect().has_point(to),"visible original quickslot %d" % visible): return false
	var before: int = _remaining(id)
	await gesture(center(control),to,L.TOUCH_HOLD_SECONDS+0.04,4)
	var slot: Dictionary = world.quickslots[hud.quickslot_index(visible)]
	# When this feature is tested on main alone, deliver the ordinary next HUD
	# publish explicitly because the paused fixture has no world tick.
	await _settle_view()
	var hit: Dictionary = hud.original_quickslot_hit_at(center(slot_control(hud,visible)))
	check(hit.get("source_native",false) and hit.get("entry",{}).get("instance_id") == _uid(id),"original quickslot displays the exact reference #%d" % id)
	if not OS.get_environment("TWILIGHT_SOURCE523_IMAGES").is_empty():
		var icon: Texture2D = hit.get("texture")
		if check(icon != null and icon.get_size() == Vector2(64,64),"pinned original item icon is mounted for #%d" % id):
			evidence["original_icons"] = int(evidence.get("original_icons",0))+1
	return check(slot.get("instance_id") == _uid(id) and _remaining(id) == before and not hud.original_drop_confirm_is_open(),"bag drag binds #%d with no use or floor drop" % id)

func _settle_view() -> void:
	if not hud.pointer_transfer.has_signal("capture_finished"):
		world._publish_player_quickslot_hud()
	await frames(2)

func _pull(visible: int, direction: float) -> void:
	var point: Vector2 = center(slot_control(hud,visible))
	await gesture(point,point+Vector2(0,direction*(L.AUTO_PULL_DISTANCE+2.0)),0.0,1)
	await _settle_view()

func _auto(visible: int) -> bool:
	return bool(world.quickslots[hud.quickslot_index(visible)].get("auto",false))

func _uid(id: int) -> String:
	return str(references.get(id,"")).get_slice("@@@",1)

func _item(id: int) -> String:
	return str(references.get(id,"")).get_slice("@@@",0)

func _remaining(id: int) -> int:
	var receipt: Dictionary = STOCK.proof(world,_uid(id))
	return int(receipt.get("remaining",0))

func _poll() -> void:
	await process_frame
	world._run_auto_item_quickslots(1.0)
	await frames(2)

func _charge_window() -> void:
	await create_timer(TwilightWorld.SLOW_TICK_SECONDS + 0.03).timeout

func _bag_diamond() -> void:
	var slot: Control = _visible_bag_item(DIAMOND)
	if not check(is_instance_valid(slot),"exact diamond visible in original bag"):return
	var before: int = _remaining(DIAMOND)
	var full: int = world.hud_publish_counts.full
	var exp: int = world.experience
	world.ain_service.blessing = 201
	world.background_transactions_enabled = true
	hud.lineage_inventory_ui.disarm_item_action()
	hud.pointer_transfer.reset_tap_history()
	await tap(center(slot))
	check(hud.lineage_inventory_ui.item_action_label(references[DIAMOND]) == "사용","bag touch arms the original diamond")
	slot = _visible_bag_item(DIAMOND)
	var bag = hud.lineage_inventory_ui
	var quantity_revision: int = bag.native_quantity_revision
	await tap(center(slot))
	check(world.background_save_pending(),"bag charge keeps its existing background transaction")
	check(world.ain_service.blessing == 301 and _remaining(DIAMOND) == before-1 and world.experience == exp,"bag touch applies one exact debit and the blessing without EXP")
	check(hud.v20_ain_state.blessing == 301 and world.hud_publish_counts.full == full,"blessing HUD updates without a new character snapshot")
	check(bag.native_quantity_revision > quantity_revision and bag.native_quantity_reference == references[DIAMOND]
		and bag.inventory.get(_item(DIAMOND),0) == world.inventory.get(_item(DIAMOND),0),
		"the original bag publishes the exact retained row and visible stock")
	check(hud.quickslot_captions[6].text == str(before-1) and hud.character_state.current_weight == world._inventory_total_weight(),
		"the linked quickslot and carried weight show the same committed debit")
	world._finish_background_save(true)
	world.background_transactions_enabled = false
	world._load_game(true)
	await frames()
	check(_remaining(DIAMOND) == before-1 and world.ain_service.blessing == 301,"reload keeps the background transaction's matched blessing and debit")

func _plain_diamond() -> void:
	var entry: String = _item(DIAMOND)
	if not check(_remaining(DIAMOND) == 0,"physical diamond is already spent before testing old stock"):return
	world.inventory[entry] = 2
	world.mark_ownership_changed()
	world.ain_service.blessing = 200
	world.item_use_cooldowns.clear()
	if not check(world._save_game(true) == OK,"persist an older name-count diamond without a physical receipt"):return
	world._load_game(true)
	await frames()
	hud.quickslot_assignment_requested.emit(hud.quickslot_index(6),"item",entry)
	await _settle_view()
	var exp: int = world.experience
	var full: int = world.hud_publish_counts.full
	await tap(center(slot_control(hud,6)))
	check(world.inventory.get(entry,0) == 1 and world.ain_service.blessing == 300 and world.experience == exp,"exact original old-stock diamond uses once from its quickslot")
	check(hud.v20_ain_state.blessing == 300 and world.hud_publish_counts.full == full,"name-count diamond publishes blessing without rebuilding the full HUD")
	world._load_game(true)
	await frames()
	check(world.inventory.get(entry,0) == 1 and world.ain_service.blessing == 300,"name-count stack and blessing both survive reload")

func _busy_save_diamond() -> void:
	var point: Vector2 = center(slot_control(hud,6))
	var before: int = _remaining(DIAMOND)
	world.ain_service.blessing = 200
	if not check(world._save_game(true) == OK,"save the exact pre-charge state before the pending writer"):return
	for succeed: bool in [false,true]:
		var path: String = world.save_path()
		var payload: String = FileAccess.get_file_as_string(path)
		var sha: String = FileAccess.get_sha256(path)
		var job: Dictionary = {"path":path,"error":ERR_BUSY,"prior_hash":sha,"payload_hash":sha,"payload":{}}
		world._background_save_job = job
		world._background_save_transaction = true
		# A deliberately slow previous writer. The actual touch must return
		# before the worker, including on its error path.
		world._background_save_task = WorkerThreadPool.add_task(func() -> void:
			OS.delay_msec(240)
			job.error = WRITER.write_text_if_unchanged(path,payload,sha) if succeed else ERR_CANT_CREATE)
		var task: int = world._background_save_task
		touch(point,true)
		var started: int = Time.get_ticks_usec()
		touch(point,false)
		evidence["busy_writer_tap_usec"] = Time.get_ticks_usec()-started
		check(not WorkerThreadPool.is_task_completed(task) and _remaining(DIAMOND) == before
			and world.ain_service.blessing == 200,"manual touch returns without joining or charging while a writer is busy")
		touch(point,true)
		touch(point,false)
		check(world._queued_native_blessing == references[DIAMOND],"repeated touch keeps one exact physical intent")
		for frame: int in 90:
			if WorkerThreadPool.is_task_completed(task):break
			await process_frame
		world._tick_automatic_save(0.0)
		await frames()
		check(world._queued_native_blessing.is_empty(),"finishing the writer resolves the queued intent")
		if succeed:
			check(_remaining(DIAMOND) == before-1 and world.ain_service.blessing == 300,"the queued native diamond consumes exactly once after the writer succeeds")
		else:
			check(_remaining(DIAMOND) == before and world.ain_service.blessing == 200
				and FileAccess.get_sha256(path) == sha,"failure cancels the intent and preserves stock, blessing and prior bytes")
	world._load_game(true)
	await frames()
	check(world.ain_service.blessing == 300 and _remaining(DIAMOND) == before-1,"reload proves the one queued debit and blessing persisted together")

func _charges() -> void:
	var before: int = _remaining(DIAMOND)
	var other_diamonds: int = _remaining(SECOND_DIAMOND)
	var elixir_before: int = _remaining(ELIXIR)
	check(not world.ain_service.auto_recharge and not world.player.auto_enabled,"global recharge and hunting are off for the slot-specific boundary")
	await _pull(6,1.0)
	check(_auto(6) and _remaining(DIAMOND) == before,"slight down activates AUTO without spending a diamond on the gesture")
	world.ain_service.blessing = 201
	await _poll()
	check(world.ain_service.blessing == 201 and _remaining(DIAMOND) == before,"original diamond waits at 201")
	world.ain_service.blessing = world.ain_service.charge_cap()
	await _poll()
	check(world.ain_service.blessing == world.ain_service.charge_cap() and _remaining(DIAMOND) == before,"a capped balance cannot consume a diamond")
	world.ain_service.blessing = 200
	if not check(world._save_game(true) == OK,"save exact diamond stock before a write failure"):return
	var prior: String = FileAccess.get_sha256(world.save_path())
	world.equipment_collections.test_save_writer = func(_path: String,_data: Dictionary) -> Error: return ERR_CANT_CREATE
	await _poll()
	world.equipment_collections.test_save_writer = Callable()
	check(world.ain_service.blessing == 200 and _remaining(DIAMOND) == before and FileAccess.get_sha256(world.save_path()) == prior,"failed diamond write preserves the exact receipt, blessing and save")
	world._load_game(true)
	await frames()
	await _poll()
	check(world.ain_service.blessing == 300 and _remaining(DIAMOND) == before-1,"200 charges one original diamond for 100")
	check(_remaining(SECOND_DIAMOND) == other_diamonds and _remaining(ELIXIR) == elixir_before,"200 only debits the AUTO slot among owned charges")
	await _charge_window()
	world.ain_service.blessing = 199
	await _poll()
	check(world.ain_service.blessing == 299 and _remaining(DIAMOND) == before-2,"199 charges one original diamond for 100")
	world._load_game(true)
	await frames()
	check(_auto(6) and world.ain_service.blessing == 299 and _remaining(DIAMOND) == before-2,"reload keeps the AUTO flag, charge and exact debit")
	await _pull(6,-1.0)
	await _pull(0,1.0)
	var point: Vector2 = center(slot_control(hud,0))
	var second: int = _remaining(SECOND_DIAMOND)
	world.ain_service.blessing = 0
	touch(point,true)
	await process_frame
	world._run_auto_item_quickslots(1.0)
	check(world.ain_service.blessing == 0 and _remaining(SECOND_DIAMOND) == second,"AUTO waits while a finger owns the slot")
	touch(point,false)
	world._run_auto_item_quickslots(1.0)
	check(world.ain_service.blessing > 0 and _remaining(SECOND_DIAMOND) == second-1,"manual release and same-frame AUTO only spend one")
	await _poll()
	check(world.ain_service.blessing == 50 and _remaining(SECOND_DIAMOND) == second-1,"a small manual charge blocks the next-frame automatic refill")
	await _settle_view()
	world.ain_service.blessing = 0
	world.item_use_cooldowns.clear()
	await _charge_window()
	await process_frame
	world._run_auto_item_quickslots(1.0)
	point = center(slot_control(hud,0))
	touch(point,true)
	touch(point,false)
	check(world.ain_service.blessing > 0 and _remaining(SECOND_DIAMOND) == second-2,"AUTO followed by a same-frame manual tap also spends one")
	await _settle_view()
	await _pull(0,-1.0)
	await _pull(1,1.0)
	var contract: Dictionary = EFFECTS.auto_charge(world.item_instances.get(_uid(ELIXIR),{}).get("record",{}))
	if check(not contract.is_empty() and _auto(1),"verified level-based pure charge is automatic via its own slot"):
		world.ain_service.blessing = 200
		var points: int = EFFECTS.charge_points(contract,world.level)
		var elixirs: int = _remaining(ELIXIR)
		world.source_save_blocked = true
		await _poll()
		world.source_save_blocked = false
		check(world.ain_service.blessing == 200 and _remaining(ELIXIR) == elixirs,"busy/protected save consumes no charge")
		if not check(world._save_game(true) == OK,"save the 200-point fixture for an I/O failure and retry"): return
		var prior_file: String = FileAccess.get_sha256(world.save_path())
		world.equipment_collections.test_save_writer = func(_path: String,_data: Dictionary) -> Error: return ERR_CANT_CREATE
		await _poll()
		world.equipment_collections.test_save_writer = Callable()
		check(world.ain_service.blessing == 200 and _remaining(ELIXIR) == elixirs and FileAccess.get_sha256(world.save_path()) == prior_file,"failed charge write preserves the points, receipt and prior save")
		world._load_game(true)
		await frames()
		await _poll()
		check(world.ain_service.blessing == 200+points and _remaining(ELIXIR) == elixirs-1,"verified reload permits one debit using the original level and charge cap")
	await _pull(1,-1.0)

func _global_charge_overlap() -> void:
	# The old hunt-after-kill route reads name-keyed stock. Give both paths
	# eligible, distinct stock so depletion or a high balance cannot hide a double use.
	var ruby: String = "드래곤의 루비"
	world.inventory[ruby] = 2
	world.mark_ownership_changed()
	world.ain_service.auto_recharge = true
	world.player.set_auto_enabled(true)
	await _pull(6,1.0)
	await _charge_window()
	world.ain_service.blessing = 0
	var diamonds: int = _remaining(DIAMOND)
	world._set_item_locked(ruby, true)
	world._auto_recharge_ain()
	check(world.ain_service.blessing == 0 and world.inventory.get(ruby,0) == 2 and _remaining(DIAMOND) == diamonds,"locked legacy charge is preserved by the global option")
	world._set_item_locked(ruby, false)
	world._auto_recharge_ain()
	var after_global: int = world.ain_service.blessing
	await _poll()
	check(after_global > 0 and after_global <= 200 and world.ain_service.blessing == after_global and world.inventory.get(ruby,0) == 1 and _remaining(DIAMOND) == diamonds,"global charge first excludes a slot charge on the next frame")
	await _charge_window()
	world.ain_service.blessing = 0
	await _poll()
	var after_slot: int = world.ain_service.blessing
	await process_frame
	world._auto_recharge_ain()
	check(after_slot == 100 and world.ain_service.blessing == after_slot and world.inventory.get(ruby,0) == 1 and _remaining(DIAMOND) == diamonds-1,"slot charge first excludes the next-frame global charge")
	world.ain_service.auto_recharge = false
	world.player.set_auto_enabled(false)
	await _pull(6,-1.0)

func _buffs() -> void:
	await _pull(7,1.0)
	var left: int = _remaining(HASTE)
	await _poll()
	check(_auto(7) and _remaining(HASTE) == left-1 and world.active_item_buffs.has(_item(HASTE)),"AUTO consumes one bottle and applies its actual timed effect")
	if not world.active_item_buffs.has(_item(HASTE)): return
	var live: Dictionary = world.active_item_buffs[_item(HASTE)]
	var original_id: int = int(live.get("source_buff_class",{}).get("ID",0))
	check(original_id == 40,"the live buff matches original BuffClass #40")
	live.remaining = 0.10
	world._tick_item_buffs(0.05)
	await _poll()
	check(_remaining(HASTE) == left-1,"a still-active original buff cannot consume more")
	world._set_item_locked(references[HASTE],true)
	world._tick_item_buffs(1200.0)
	await _poll()
	check(_remaining(HASTE) == left-1 and not world.active_item_buffs.has(_item(HASTE)),"expired buff cannot use locked stock")
	world._set_item_locked(references[HASTE],false)
	await _poll()
	check(_remaining(HASTE) == left-2 and world.active_item_buffs.has(_item(HASTE)),"expiry and unlocked stock refill the original buff once")
	await _pull(7,-1.0)
	world._tick_item_buffs(1200.0)
	await _poll()
	check(_remaining(HASTE) == left-2 and not world.active_item_buffs.has(_item(HASTE)) and not _auto(7),"AUTO OFF leaves expired buff and remaining bottles alone")
	await _pull(4,1.0)
	var food_before: int = _remaining(FOOD)
	await _poll()
	check(_auto(4) and _remaining(FOOD) == food_before-1 and world.active_item_buffs.has(_item(FOOD)),"a second timed owner works from the other quickslot group")
	check(world._save_game(true) == OK,"normal save checkpoints the applied effects and edited slots")
	world._load_game(true)
	await frames()
	check(_auto(4) and not _auto(7) and _remaining(FOOD) == food_before-1 and _remaining(HASTE) == left-2,"reload preserves the exact buff count and independent AUTO flags")
	await _pull(4,-1.0)
	world._tick_item_buffs(1200.0)
	await _pull(7,1.0)
	await _poll()
	check(_remaining(HASTE) == 0 and world.active_item_buffs.has(_item(HASTE)),"the last bottle applies the buff")
	world._tick_item_buffs(1200.0)
	await _poll()
	check(not world.active_item_buffs.has(_item(HASTE)) and _remaining(HASTE) == 0,"an empty AUTO slot cannot apply another effect")
