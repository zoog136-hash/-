extends "res://tests/skill_detail_original_main_test.gd"
## Opened 수호성 use skills (질리언: 리젠 바디 / 리젠 하트 / 토탈 리젠) in the
## original skill window's 특수 tab on actual Main at the phone's 2000x897. The
## rule is the original's own: UIStaticTextData_Korean SKILLTREE_TOOLTIP\PANEL_2
## \LABEL_HELP "사용 스킬은 활성화 했다면 스킬 - 특수 탭에서 사용이 가능합니다."
## By screen touch: HUD 스킬 -> 특수 (nothing before the node is open) -> the node
## opened through growth's own activate / choose -> 특수 and 전체 list it with its
## original picture -> 상세 보기 -> hold and drag to a quick slot -> a tap on
## that slot casts guardian_cast (HP up, 명예 코인 down, shared cooldown).
## (Before, every cast on Main failed: the save boundary refused its HP / MP.)
## Then save, a second Main: the slot is still there and castable (before,
## skill_catalog.migrate_slots erased it on every load) and every other kind of
## slot migrates byte for byte as before. Without the pack the slot, cast, save
## and migration parts run and the window parts are reported as skipped.
const BODY := "source523_2931"
const HEART := "source523_2961"
const KEY := "guardian:"+BODY
const COINS := "명예 코인"
const SLOT := 7
const TRANSACTIONS := preload("res://scripts/crafting/patch523_owner_transactions.gd")
const LAYOUT := preload("res://scripts/ui/reference_layout.gd")

func run() -> void:
	snapshot_user("user://")
	root.size = Vector2i(2000,897)
	for full: String in user_files:
		if full.get_file().begins_with("twilight_v20_save"): DirAccess.remove_absolute(full)
	await _main()
	if check(QA.enter_game(world,"기사"),"normal Main entry"):
		await frames(20)
		var ctl: Variant = hud.get("original_main_ui_controller")
		pack_mode = is_instance_valid(ctl) and ctl.get("_pack") != null and not PRESENCE.SOURCE.not_installed()
		world.inventory["수호석"] = 100000
		world.inventory[COINS] = 100
		_old_slots()
		if pack_mode: await _touch(ctl)
		else:
			check(_open(BODY),"the node opens through activate / choose")
			world._on_quickslot_assignment_requested(SLOT,"skill",KEY)
		await _cast(100)
		await _second_main()
	print("GUARDIAN_SKILL_SPECIAL_TAB_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"metrics":metrics}, pack_mode, "touch route through the original skill window")))
	world.queue_free()
	await frames(2)
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func _main() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	hud = world.hud
	service = world.original_skills

## Opens `id` and the nodes before it with the real card search.
func _open(id: String) -> bool:
	var growth: Object = world.growth
	for parent: String in growth.node(id).prerequisites:
		if not _open(parent): return false
	for card: int in int(growth.node(id).cards):
		if growth.state.nodes.has(id): return true
		if not growth.execute("activate",id,1,int(growth.state.revision)).ok: return false
		growth.execute("choose","",card,int(growth.state.revision))
	return growth.state.nodes.has(id)

func _slot(index: int) -> Dictionary:
	return world.quickslots[index]

func _node_of(slot: Dictionary, path: String) -> Node:
	var located: Dictionary = WINDOW.NamedTree.locate(slot.scene,slot.out,path)
	return located.player.source_nodes.get(located.offset) if located.get("ok",false) else null

func _shown(id: String) -> Dictionary:
	for slot: Dictionary in window._slots.values():
		if str(slot.id) == id: return slot
	return {}

func _open_window(ctl: Object) -> bool:
	var tile: Node = ctl.get("_menu_scene").source_nodes.get(MENU.SKILL)
	var nodes: int = get_node_count()
	touch(center(tile.get_meta("source_button")._input_area),true)
	await process_frame
	var started: int = Time.get_ticks_usec()
	touch(center(tile.get_meta("source_button")._input_area),false)
	await process_frame
	metrics["open_%d" % metrics.size()] = {"ms":snappedf((Time.get_ticks_usec()-started)/1000.0,0.1),"nodes_added":get_node_count()-nodes,"guardians":world.growth.state.nodes.size()}
	await frames(6)
	window = ctl.skill_window()
	if not check(window != null and window.is_open(),"HUD 스킬 opens the original skill window"): return false
	await _filled()
	return true

## The slots come in over the next frames, the visible rows first.
func _filled() -> void:
	for i: int in 120:
		if not window.filling(): break
		await process_frame
	var range_shown: Vector2i = window.visible_row_range()
	var last: int = mini(window.records().size(),(range_shown.y+1)*window.COLUMNS)
	check(not window.filling() and range(range_shown.x*window.COLUMNS,last).all(func(index: int) -> bool: return window._slots.has(index)) and window.last_result.built_slots == window._slots.size(),"every slot in view is built within 120 frames: %d of %d" % [window._slots.size(),last])

func _tab(name: String) -> void:
	for node: Node in window._scene.find_children("*","Node2D",true,false):
		if not node.has_meta("source_button"): continue
		var button: Variant = node.get_meta("source_button")
		if not is_instance_valid(button) or button._activation.get_method() != &"_tab_requested" or not button._input_available(): continue
		if button._activation.get_bound_arguments() == [name]:
			await tap(center(button._input_area))
			break
	await frames(3)
	await _filled()
	check(window.tab == name,"touching the "+name+" tab shows it")

func _ids() -> Array:
	return window.records().map(func(row: Dictionary) -> String: return str(row.id))

func _touch(ctl: Object) -> void:
	# Warm the window once, so that both timed opens find the same pictures.
	if not await _open_window(ctl): return
	await _tab("equip")
	var worn: Array = _ids()
	check(not worn.any(func(id: String) -> bool: return id.begins_with("guardian:")),"no 수호성 skill is listed before its node is open: "+str(worn))
	await _shot("special_before")
	window._close_requested()
	await frames(3)
	if not await _open_window(ctl): return
	window._close_requested()
	await frames(3)
	# Another tab, and back, while the slots still come in: both fill.
	check(ctl.try_open_skill_window().get("ok",false) and window.filling(),"the window is shown before all its slots")
	for name: String in ["equip","all"]:
		window._tab_requested(name)
		await _filled()
	window._close_requested()
	await frames(3)
	if not check(_open(BODY),"the node opens through activate / choose"): return
	if not await _open_window(ctl): return
	check(_ids().has(KEY) and not _ids().has("guardian:"+HEART),"전체 lists the opened use skill only")
	await _tab("equip")
	check(_ids().count(KEY) == 1 and _ids().filter(func(id: String) -> bool: return id != KEY) == worn,"특수 lists it beside the same equipment skills: "+str(_ids()))
	var slot: Dictionary = _shown(KEY)
	if not check(not slot.is_empty(),"and its slot is built"): return
	check(slot.picture and slot.texture is Texture2D,"with its original picture")
	check(not _node_of(slot,"Nd_Skill_1/Img_Disabled").is_visible_in_tree(),"and not covered as unlearned")
	check(not _node_of(slot,"Nd_Skill_1/Label_CoolTime").is_visible_in_tree(),"ready: no cooldown text")
	await _shot("special_opened")
	# Tap: its name. 상세 보기: the original text, material and cooldown.
	var record: Dictionary = window.records()[_ids().find(KEY)]
	check(record == world.growth.guardian_skill_record(KEY),"the listed record is growth's own")
	var texts: PackedStringArray = await _original_detail(record,"guardian")
	check(window.name_shown == "" and window.selected() == KEY,"the slot is selected")
	check(texts.has("액티브") and texts.has("재사용") and texts.has("900.0초"),"the detail gives its real cooldown "+str(texts))
	check(texts.has("재료") and texts.has("명예 코인 10개"),"and its material")
	check(not texts.has("획득처") and not texts.has("조건"),"and no learning rows")
	var text: String = DETAIL.original_text(DETAIL.guardian_skill(record,world))
	check(text.begins_with("수호성의 힘으로") and "\n".join(texts).replace("\n","").replace(" ","").contains(text.replace("\n","").replace(" ","")),"and the original description: "+text)
	touch(center(slot.area),true)
	touch(center(slot.area),false)
	await frames(2)
	check(window.name_shown == KEY and window.name_hint.text == "리젠 바디","a tap shows its name")
	await _shot("special_name")
	await _hold_drag(slot)

func _hold_drag(slot: Dictionary) -> void:
	var visible: int = -1
	for at: int in 10:
		if hud.quickslot_index(at) == SLOT: visible = at
	if not check(visible >= 0 and _slot(SLOT).is_empty(),"quick slot %d is free and on screen" % SLOT): return
	var from: Vector2 = center(slot.area)
	var to: Vector2 = center(hud.original_quickslot_control(visible))
	var others: String = JSON.stringify(_others(world.quickslots))
	touch(from,true)
	# Real time, as the pointer counts it; a slow frame ends a scene timer early.
	var pressed_at: int = Time.get_ticks_msec()
	while Time.get_ticks_msec()-pressed_at < LAYOUT.DETAIL_HOLD_SECONDS*1000.0+150.0: await process_frame
	await frames(2)
	check(hud.pointer_transfer.mode == "drag" and hud.pointer_transfer.source.get("id") == KEY,"holding the slot picks the skill up")
	var last: Vector2 = from
	for step: int in range(1,7):
		var move := InputEventScreenDrag.new()
		move.index = 0; move.position = from.lerp(to,step/6.0); move.relative = move.position-last
		root.push_input(move,true)
		last = move.position
		await process_frame
	touch(to,false)
	await frames(6)
	check(_slot(SLOT) == {"kind":"skill","id":KEY,"auto":false},"dropping it registers it: "+str(_slot(SLOT)))
	check(JSON.stringify(_others(world.quickslots)) == others,"and no other slot")
	window._close_requested()
	await frames(4)
	await _shot("quick_slot")

func _others(slots: Array) -> Array:
	var rest: Array = slots.duplicate(true)
	rest.remove_at(SLOT)
	return rest

## A tap on the quick slot, as the player's finger.
func _tap_slot() -> void:
	var visible: int = -1
	for at: int in 10:
		if hud.quickslot_index(at) == SLOT: visible = at
	await tap(center(hud.original_quickslot_control(visible)))
	await frames(6)

## The original villages refuse every skill cast from growth: stand outside.
func _leave_village() -> void:
	world._clear_monsters()
	if world.field_map == null or not world.field_map.is_safe(world.player.global_position): return
	var ground: Vector2 = preload("res://tests/active_source_test_positions.gd").input_corridor(world,[])
	if check(ground.is_finite(),"a walkable cell outside the village"): world.player.global_position = ground

func _cast(coins: int) -> void:
	_leave_village()
	check(not world.death_recovery.blocked(),"the knight is alive")
	world.hp = 1
	world.mp = 0
	if world.over_attack_weight():
		# The suite's bag is above 83% of the weight: refused, nothing spent.
		await _tap_slot()
		check(int(world.inventory[COINS]) == coins and float(world.skill_cooldowns.get(KEY,0.0)) <= 0.0 and "83%" in str(hud.message_label.text),"over the weight limit the slot refuses and spends nothing: "+str(hud.message_label.text))
	preload("res://tests/weightless_bag.gd").apply(world)
	world.hp = 1
	world.mp = 0
	await _tap_slot()
	check(world._save_game(true,{"growth":world.growth.state.duplicate(true),"inventory":world.inventory.duplicate(true),"hp":1505,"mp":50}) != OK,"the same fields outside a cast are still refused by the save")
	var left: float = float(world.skill_cooldowns.get(KEY,0.0))
	check(world.hp >= mini(1501,world._effective_max_hp()) and int(world.inventory[COINS]) == coins-10,"tapping the slot casts it: HP %d, %s %d (%s)" % [world.hp,COINS,int(world.inventory[COINS]),str(hud.message_label.text)])
	check(left > 880.0 and left <= 900.0 and hud.get_parent().quickslot_skill_cooldown_ratio(_slot(SLOT)) > 0.9,"and starts its 15 minutes (%.1f)" % left)
	if not pack_mode: return
	await _shot("cast")
	if not await _open_window(hud.original_main_ui_controller): return
	await _tab("equip")
	var label: Node = _node_of(_shown(KEY),"Nd_Skill_1/Label_CoolTime")
	var shown: String = str(label.get_meta("source_text").original_options.text)
	check(label.is_visible_in_tree() and shown.is_valid_int() and int(shown) > 870 and int(shown) <= 900,"특수 shows the remaining cooldown: "+shown)
	await _shot("special_cooldown")
	window._close_requested()
	await frames(3)

## The save boundary opens for the one cast being saved and nothing else:
## asked from inside the write, then after a good and after a failed write.
func _boundary() -> void:
	var growth: Object = world.growth
	var until: Dictionary = growth.state.guardian_cast_until.duplicate(true)
	var coins: int = int(world.inventory[COINS])
	var seen: Dictionary = {}
	var ask: Callable = func(error: Error) -> Callable:
		return func(path: String, data: Dictionary) -> Error:
			var exact: Dictionary = growth._cast_save.duplicate(true)
			seen["payload"] = exact
			seen["exact"] = TRANSACTIONS.nonquest_vital_owner(world,exact)
			seen["others"] = []
			for change: Callable in [func(d: Dictionary) -> void: d.hp += 1, func(d: Dictionary) -> void: d.mp += 1, func(d: Dictionary) -> void: d.gold = 1,
					func(d: Dictionary) -> void: d.item_instances = {}, func(d: Dictionary) -> void: d.level = 99, func(d: Dictionary) -> void: d.inventory[COINS] += 10,
					func(d: Dictionary) -> void: d.growth.revision += 1, func(d: Dictionary) -> void: d.erase("inventory")]:
				var other: Dictionary = exact.duplicate(true)
				change.call(other)
				seen.others.append(growth.authorizes_vital_save(other))
			seen["nested"] = growth.execute("guardian_cast",BODY,1,int(growth.state.revision)).ok
			return error # OK here: the harness counts it as written
	for error: Error in [ERR_FILE_CANT_WRITE,OK]:
		growth.state.guardian_cast_until = {}
		growth.sync_guardian_cooldowns()
		world.hp = 1
		world.mp = 0
		seen.clear()
		var revision: int = int(growth.state.revision)
		world.equipment_collections.test_save_writer = ask.call(error)
		var result: Dictionary = growth.execute("guardian_cast",BODY,1,revision)
		world.equipment_collections.test_save_writer = Callable()
		check(seen.get("exact","") == "guardian_cast" and seen.get("others",[]).size() == 8 and not seen.others.has(true) and seen.get("nested") == false,"inside the save only the exact cast is authorised: "+str([seen.get("exact"),seen.get("others"),seen.get("nested")]))
		check(growth._cast_save.is_empty() and seen.has("payload") and not growth.authorizes_vital_save(seen.get("payload",{})),"and nothing is once it returned")
		if error != OK: check(not result.ok and int(world.inventory[COINS]) == coins and world.hp == 1 and world.mp == 0 and int(growth.state.revision) == revision,"a failed write spends and heals nothing")
		else: check(result.ok and int(world.inventory[COINS]) == coins-10 and world.hp > 1,"the next one does: "+str(result.message))
	world.inventory[COINS] = coins
	growth.state.guardian_cast_until = until
	growth.sync_guardian_cooldowns()

## A real write error (the writer cannot make its temporary file): refused in
## plain words, file and pocket as they were, saving goes on, and the same
## touch then casts once.
func _full_disk() -> void:
	var growth: Object = world.growth
	var until: Dictionary = growth.state.guardian_cast_until.duplicate(true)
	growth.state.guardian_cast_until = {}
	growth.sync_guardian_cooldowns()
	var background: bool = world.background_transactions_enabled
	world.background_transactions_enabled = false
	_leave_village()
	world.hp = 1
	world.mp = 0
	check(world._save_game(true) == OK,"saved before the disk fills")
	var stored: String = FileAccess.get_sha256(world.save_path())
	var coins: int = int(world.inventory[COINS])
	var revision: int = int(growth.state.revision)
	var block: String = world.save_path()+".tmp"
	if FileAccess.file_exists(block): DirAccess.remove_absolute(block)
	if not check(DirAccess.make_dir_absolute(block) == OK,"the writer is blocked"): return
	world.hp = 1
	hud.message_label.text = ""
	world._cast_job_skill(KEY)
	var said: String = str(hud.message_label.text)
	DirAccess.remove_absolute(block)
	check(said == "저장에 실패했습니다. 재료는 그대로입니다.","the refusal says why: "+said)
	check(world.hp == 1 and world.mp == 0 and int(world.inventory[COINS]) == coins and int(growth.state.revision) == revision and FileAccess.get_sha256(world.save_path()) == stored,"nothing is healed, paid or written")
	check(not growth.busy and world.patch523_owner_state_problem.is_empty() and world._save_game(true) == OK,"and the game goes on saving")
	world.gold += 1
	check(world._save_game(true) == OK and FileAccess.get_sha256(world.save_path()) != stored,"later progress reaches the file")
	world.hp = 1
	check(world._cast_job_skill(KEY) and world.hp > 1 and int(world.inventory[COINS]) == coins-10,"the next try casts once: "+str(hud.message_label.text))
	world.background_transactions_enabled = background
	world.inventory[COINS] = coins
	growth.state.guardian_cast_until = until
	growth.sync_guardian_cooldowns()

## Stunned, no skill is cast; back from a suspended app, the real-time
## cooldown is read again.
func _states() -> void:
	var growth: Object = world.growth
	var until: Dictionary = growth.state.guardian_cast_until.duplicate(true)
	growth.state.guardian_cast_until = {}
	growth.sync_guardian_cooldowns()
	world.hp = 1
	world.player.apply_stun(3.0)
	check(growth.quote("guardian_cast",BODY).message == "마법을 사용할 수 없는 상태입니다.","stunned: "+str(growth.quote("guardian_cast",BODY).message))
	world.player.stun_remaining = 0.0
	check(bool(growth.quote("guardian_cast",BODY).ok),"and free again")
	growth.state.guardian_cast_until = until
	growth.sync_guardian_cooldowns()
	check(float(world.skill_cooldowns[KEY]) > 800.0,"cooling down")
	for group: Variant in until: growth.state.guardian_cast_until = {group:Time.get_unix_time_from_system()-5.0}
	world.notification(NOTIFICATION_APPLICATION_RESUMED)
	check(float(world.skill_cooldowns[KEY]) == 0.0,"a cooldown that ended while the app was suspended is not shown")
	growth.state.guardian_cast_until = until
	growth.sync_guardian_cooldowns()

## The original gives these six spells IsAuto false: no AUTO, and one saved
## with it neither casts nor stops the heals behind it.
func _no_auto() -> void:
	hud.quickslot_edit_requested.emit("auto_on",SLOT,-1)
	check(not bool(_slot(SLOT).get("auto",false)) and hud.message_label.text.begins_with("자동사용을 지원하지 않는"),"AUTO is refused: "+hud.message_label.text)
	var coins: int = int(world.inventory[COINS])
	var until: Dictionary = world.growth.state.guardian_cast_until
	world.growth.state.guardian_cast_until = {}
	world.growth.sync_guardian_cooldowns()
	world.quickslots[SLOT]["auto"] = true
	hud.show_message("그대로")
	var health: int = world.hp
	world.hp = 1
	world._run_auto_heal_quickslots()
	check(int(world.inventory[COINS]) == coins and hud.message_label.text == "그대로","an AUTO mark left in a save does nothing: "+hud.message_label.text)
	# Saved with 1 HP, a field monster could kill the knight right after the
	# load, and a dead one casts nothing.
	world.hp = health
	world.growth.state.guardian_cast_until = until
	world.growth.sync_guardian_cooldowns()

func _second_main() -> void:
	var health: int = world.hp
	_boundary()
	_full_disk()
	_states()
	world.hp = health
	await _no_auto() # leaves the mark on: the load takes it off
	var saved: Array = world.quickslots.duplicate(true)
	check(world._save_game(true) == OK,"the character is saved")
	world.queue_free()
	await frames(4)
	await _main()
	await frames(20)
	if not check(not hud.class_picker_initial and world.growth.state.nodes.has(BODY),"a second Main loads that save"): return
	check(_slot(SLOT) == {"kind":"skill","id":KEY,"auto":false},"the 수호성 quick slot is still there: "+str(_slot(SLOT)))
	check(not service.catalog.archived.has("slot_%d" % SLOT),"and was not archived")
	saved = JSON.parse_string(JSON.stringify(saved)) # as the save file keeps them
	saved[SLOT] = {}
	_old_migrate(saved,{})
	check(var_to_bytes(_others(world.quickslots)) == var_to_bytes(_others(saved)),"every other slot is as before")
	preload("res://tests/weightless_bag.gd").apply(world)
	var coins: int = int(world.inventory[COINS])
	_leave_village()
	world.hp = 1
	# The reason from its owner: the HUD line is shared with potion messages.
	var refused: Dictionary = world.growth.quote("guardian_cast",BODY)
	await _tap_slot()
	check(int(world.inventory[COINS]) == coins and str(refused.message).begins_with("스킬 재사용 시간까지 ") and str(refused.message).ends_with("초 남았습니다."),"its cooldown survives the reload: "+str(refused.message))
	world.growth.state.guardian_cast_until = {}
	world.growth.sync_guardian_cooldowns()
	world.inventory[COINS] = 9
	check(world.growth.quote("guardian_cast",BODY).message == "명예 코인이 부족합니다.","a coin short, in the original's words")
	world.inventory[COINS] = coins
	await _cast(coins)
	# The other caller: learning from an original skill book imports the catalog.
	service.catalog.import_state({"original_skill_state":service.catalog.export_state()})
	check(str(_slot(SLOT).get("id","")) == KEY,"learning from a skill book keeps the slot")
	await _ended_cooldown()
	# Not open any more: archived, as any skill that is not owned.
	var nodes: Array = world.growth.state.nodes
	world.growth.state.nodes = nodes.filter(func(id: String) -> bool: return id != BODY)
	service.catalog.migrate_slots()
	check(_slot(SLOT).is_empty() and str(service.catalog.archived["slot_%d" % SLOT].id) == KEY,"a node that is not open keeps no slot")
	world.growth.state.nodes = nodes

## The 15 minutes are real time: one that ended while the game was closed is
## over after the load. A second tap in the window then uses the skill.
func _ended_cooldown() -> void:
	world.hp = world._effective_max_hp()
	for group: Variant in world.growth.state.guardian_cast_until: world.growth.state.guardian_cast_until[group] = Time.get_unix_time_from_system()-300.0
	check(float(world.skill_cooldowns.get(KEY,0.0)) > 800.0 and world._save_game(true) == OK,"saved with an old countdown")
	world.queue_free()
	await frames(4)
	await _main()
	await frames(20)
	preload("res://tests/weightless_bag.gd").apply(world)
	check(float(world.skill_cooldowns.get(KEY,0.0)) == 0.0 and bool(world.growth.quote("guardian_cast",BODY).ok),"a cooldown that ended meanwhile is not shown: %.1f" % float(world.skill_cooldowns.get(KEY,0.0)))
	if not pack_mode or not await _open_window(hud.original_main_ui_controller): return
	await _tab("equip")
	_leave_village()
	world.hp = 1
	var coins: int = int(world.inventory[COINS])
	var at: Vector2 = center(_shown(KEY).area)
	await _quick_tap(at)
	check(window.name_shown == KEY and int(world.inventory[COINS]) == coins,"one tap names it")
	await _quick_tap(at)
	await frames(6)
	check(int(world.inventory[COINS]) == coins-10 and world.hp > 1,"the second uses it from the window: HP %d" % world.hp)
	window._close_requested()
	await frames(3)

## skill_catalog.migrate_slots as it was before 수호성 slots were kept.
func _old_migrate(slots: Array, archived: Dictionary) -> void:
	var catalog: Object = service.catalog
	for index: int in slots.size():
		var entry: Dictionary = slots[index]
		if str(entry.get("kind","")) != "skill": continue
		var record: Dictionary = catalog.record_for(str(entry.get("skill_id",entry.get("id",""))))
		if record.is_empty() or not catalog.owned(record) or (str(record.activation) == "passive" and not service.stackable.handles(record)):
			archived["slot_%d" % index] = entry.duplicate(true)
			slots[index] = {}
		else:
			entry["skill_id"] = str(record.id)
			entry["id"] = str(record.name)

## Every catalog skill in each saved form, learned and not, and slots of every
## other kind: the same slots and the same archive, byte for byte.
func _old_slots() -> void:
	var catalog: Object = service.catalog
	var slots: Array = [{},{"kind":"item","id":"guardian:"+BODY},{"kind":"item","id":"체력 회복제","instance_id":"12"},{"kind":"catalog_item","id":"x"},{"kind":""},{"id":"실드"},{"kind":"skill"},{"kind":"skill","id":""},{"kind":"skill","id":7},{"kind":"skill","id":"없는 스킬","auto":true},{"kind":"skill","id":"guardian"},{"kind":"skill","id":"실드","skill_id":"없는 스킬"},{"kind":"skill_auto","id":"실드"}]
	for record: Dictionary in catalog.records:
		check(not str(record.id).begins_with("guardian:") and not str(record.name).begins_with("guardian:"),"no catalog skill is named as a 수호성 one")
		slots.append({"kind":"skill","id":str(record.name)})
		slots.append({"kind":"skill","id":str(record.id),"auto":true})
		slots.append({"kind":"skill","id":"옛 이름","skill_id":str(record.id),"auto":false,"extra":[1,2.5]})
	var kept: Array = [world.quickslots,catalog.learned,catalog.archived]
	var all: Dictionary = {}
	for record: Dictionary in catalog.records: all[str(record.id)] = 1
	var counts: Array = []
	for learned: Dictionary in [kept[1],{},all]:
		catalog.learned = learned
		var old: Array = slots.duplicate(true)
		var old_archive: Dictionary = {"keep":1}
		_old_migrate(old,old_archive)
		world.quickslots = slots.duplicate(true)
		catalog.archived = {"keep":1}
		catalog.migrate_slots()
		check(var_to_bytes(world.quickslots) == var_to_bytes(old) and var_to_bytes(catalog.archived) == var_to_bytes(old_archive),"slots without 수호성 migrate as before")
		counts.append([slots.size(),old_archive.size()-1])
	metrics["migrated_archived"] = counts
	check(counts[2][1] < counts[1][1],"some of them stay and some are archived "+str(counts))
	# A catalog without a growth owner cannot tell: the slot stays.
	var lone: Object = service.catalog.get_script().new()
	var host: Node = LoneWorld.new()
	lone.world = host
	lone.migrate_slots()
	check(host.quickslots == [{"kind":"skill","id":KEY}] and lone.archived.is_empty(),"a slot whose owner is unknown stays")
	host.free()
	world.quickslots = kept[0]
	catalog.learned = kept[1]
	catalog.archived = kept[2]

class LoneWorld extends Node:
	var quickslots: Array = [{"kind":"skill","id":KEY}]
