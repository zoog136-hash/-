extends SceneTree
## The phone's back button. The engine's own notification is sent exactly as
## the display server sends it; one press closes one layer, Escape does the
## same, and nothing changes items, money or the save file. With no window
## left the quit prompt opens; its 확인 is the window's own close (one durable
## save, then quit). Pack-free: the title, the character list and the plain
## windows; with the pack: the original windows of actual Main.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const BACK = preload("res://scripts/ui/back_key.gd")
const LOBBY = preload("res://scripts/characters/character_lobby.gd")
const CATALOG = preload("res://scripts/characters/class_catalog.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const TOP = preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const POTION := 380
## Every section the menu and the NPCs open.
const SECTIONS: Array[String] = ["settings","titles","emblems","guardians","half_elixir","monsterbook523","totems","weapon_mastery","attendance","post","pass","pvp_book","ranking","auto","memory_places","forge523","quick_change523","quick_summon523","card_fusion","card_collections","skill_card523","card_swap523","doll_explore","shop","exchange","warehouse","crafting","clan523","domination_stone","skills","character","quests","map","source_dungeons","enhance","refine523","log","menu","변신","아이템","death523"]

class Store extends RefCounted:
	var characters: Array[Dictionary] = []
	var writes: int = 0
	func open() -> Dictionary: return {"ok":true,"characters":characters,"selected":"","legacy":false,"upgrade":false}
	func create_character(_name: String, _id: int, _gender: int, _catalog: RefCounted) -> Dictionary: writes += 1; return {"ok":false}
	func select_character(_id: String) -> Dictionary: writes += 1; return {"ok":false}

class Keys extends Node:
	var downs: int = 0
	var ups: int = 0
	func _input(event: InputEvent) -> void:
		if event is InputEventKey and event.keycode == KEY_ESCAPE:
			if event.pressed: downs += 1
			else: ups += 1

var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var world: Node
var hud: Node
var ui: Node
## Whether the original windows were on Main, read before the world is freed.
var ui_mounted: bool = false
var baseline: String = ""
var held: String = ""

func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok: failures.append(message); print("BACK_KEY FAIL: ",message)
	return ok

func frames(count: int = 6) -> void:
	for i: int in range(count): await process_frame

func back() -> void:
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	root.go_back_requested.emit()
	await frames()

func escape() -> void:
	BACK.press_escape(root)
	await frames()

func press(way: String) -> void:
	if way == "back": await back()
	else: await escape()

func _initialize() -> void: run.call_deferred()

func run() -> void:
	# The loading screen does this for the game (loading_screen_test).
	quit_on_go_back = false
	check(auto_accept_quit, "closing the window quits, as before")
	auto_accept_quit = false
	await _lobby()
	await _main()
	var mounted: bool = PRESENCE.definitions() and ui_mounted
	print("BACK_KEY_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},mounted,"the original windows on actual Main")))
	quit(0 if failures.is_empty() else 1)

## --- Screens without the HUD --------------------------------------------------

func prompt_of(host: Node) -> Control:
	for child: Node in host.get_children():
		if child.name == "TwilightConfirmation" and not child.is_queued_for_deletion(): return child
	return null

func _lobby() -> void:
	var catalog: RefCounted = CATALOG.new()
	var classes: Array = []
	var assets: Array = []
	for id: int in CATALOG.JOB_NAMES:
		var row: Dictionary = {"ID":id,"Name":"fixture","CanCreateClient":true,"MaleSpriteID":101,"FemaleSpriteID":102}
		for field: String in CATALOG.STAT_FIELDS.values(): row[field] = 1
		classes.append(row)
		assets.append({"ClassID":id,"GenderID":1,"LobbySpineID":100})
	catalog._configure_rows({"Class":classes,"ClassAssets":assets,"Gender":[{"ID":1},{"ID":2}],"AccountSlot":[{"ID":1,"AccountSlotTypeID":1,"Value":2}],"BuffCardDeck":[{"ID":1,"CharacterBased":false},{"ID":2,"CharacterBased":false},{"ID":98,"CharacterBased":false},{"ID":41,"CharacterBased":true}]})
	var lobby: Control = LOBBY.new()
	var store := Store.new()
	lobby.catalog = catalog
	lobby.store = store
	root.add_child(lobby)
	await frames()
	for way: String in ["back","escape"]:
		await press(way)
		var prompt: Control = prompt_of(lobby)
		if check(prompt != null and prompt.confirm_button.text == "확인", "character list, "+way+": the quit prompt opens"):
			await press(way)
			check(prompt_of(lobby) == null, "character list, "+way+": a second press is 취소")
		lobby._show_creation()
		await frames()
		check(is_instance_valid(lobby.name_input), "the creation page opens")
		lobby.name_input.text = "이름"
		lobby.name_input.grab_focus()
		await frames()
		await press(way)
		check(is_instance_valid(lobby.name_input) and not lobby.name_input.is_editing(), "creation page, "+way+": the first press leaves the name field")
		if is_instance_valid(lobby.name_input): lobby.name_input.release_focus()
		await press(way)
		check(not is_instance_valid(lobby.name_input) and lobby.find_child("NewCharacter",true,false) != null and prompt_of(lobby) == null, "creation page, "+way+": the next press returns to the list")
	lobby.busy = true
	await back()
	check(prompt_of(lobby) == null, "a character being saved or entered ignores the press")
	lobby.busy = false
	check(store.writes == 0, "no press created or selected a character")
	lobby.queue_free()
	await frames()

## --- Main -------------------------------------------------------------------

func save_bytes() -> String:
	return FileAccess.get_sha256(world.save_path()) if FileAccess.file_exists(world.save_path()) else ""

func holdings() -> String:
	return JSON.stringify([world.gold,world.inventory,world.item_instances.keys(),world.quickslots]).sha256_text()

## What lies open, top first.
func layers() -> Array[String]:
	var out: Array[String] = []
	for dialog: Node in hud.get_node("Root").get_children():
		if dialog.name == "TwilightConfirmation" and not dialog.is_queued_for_deletion(): out.append("prompt" if BACK.quit_prompt_is_open(hud) else "dialog")
	if is_instance_valid(ui):
		for row: Dictionary in BACK.open_windows(ui): out.append(str(row.key))
		if ui.character_is_open(): out.append("character")
		if ui.world_map_is_open(): out.append("map")
		if ui.npc_dialogue_is_open(): out.append("npc")
		if ui.inventory_is_open(): out.append("bag")
	if is_instance_valid(hud.workspace) and hud.workspace.visible: out.append("workspace:"+str(hud.workspace.current_section))
	return out

func clear_all() -> void:
	for i: int in range(8):
		if layers().is_empty(): return
		for dialog: Node in hud.get_node("Root").get_children():
			if dialog.name == "TwilightConfirmation": dialog.dismiss()
		hud._close_workspace()
		if is_instance_valid(ui) and ui.inventory_is_open(): ui.close_inventory()
		if is_instance_valid(ui) and ui.world_map_is_open(): ui.close_world_map()
		await frames()

func _main() -> void:
	check(not FileAccess.file_exists("user://twilight_v20_save.json"), "isolated profile")
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000.0
	await frames(8)
	hud = world.hud
	ui = hud.get("original_main_ui_controller")
	if hud.class_picker_initial:
		await back()
		check(layers().has("prompt") and hud.class_picker_initial, "the first class choice asks whether to quit")
		await back()
		check(not layers().has("prompt") and hud.class_picker_initial, "and stays after 취소")
	check(QA.enter_game(world), "class selection completes")
	await QA.wait_for_aden_source(self,world)
	world.set_process(false)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	await frames(10)
	world._save_game_durable(true)
	await clear_all()
	baseline = save_bytes()
	held = holdings()
	await _one_press()
	await _sections()
	await _dialogs()
	ui_mounted = is_instance_valid(ui)
	if is_instance_valid(ui): await _inner_layers()
	await _refused()
	check(save_bytes() == baseline and holdings() == held, "no press changed the save file, items, quick slots or money")
	await _quit()
	world.queue_free()
	await frames()

func _one_press() -> void:
	var keys := Keys.new()
	root.add_child(keys)
	await back()
	check(keys.downs == 1 and keys.ups == 1, "one back press is one Escape, pressed and released: %d/%d" % [keys.downs,keys.ups])
	check(layers() == ["prompt"], "with nothing open the quit prompt opens: "+str(layers()))
	var body: String = ""
	var dialog: Control = prompt_of(hud.get_node("Root"))
	evidence["prompt"] = {"script":dialog.get_script().resource_path.get_file() if dialog != null else "","title":BACK.QUIT_TITLE,"text":BACK.QUIT_TEXT}
	await back()
	check(layers().is_empty(), "a second press cancels it")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	baseline = save_bytes()
	await back()
	check(layers().is_empty() and keys.downs == 2, "a press while the app is paused does nothing")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await back()
	check(layers() == ["prompt"], "after resuming it asks again")
	# The game goes on behind the box; a death takes the screen from it.
	check(not paused, "the prompt does not pause the game")
	BACK.close_quit_prompt(hud)
	await frames()
	check(layers().is_empty(), "the prompt closes by itself for the death window")
	keys.queue_free()

## Each section, closed press by press down to the field.
func _sections() -> void:
	var traces: Dictionary = {}
	var closed: int = 0
	for section: String in SECTIONS:
		var trace: Dictionary = {}
		for way: String in ["back","escape"]:
			await clear_all()
			hud._navigate(section)
			await frames(10)
			var steps: Array = [layers()]
			for i: int in range(6):
				if (steps[-1] as Array).is_empty(): break
				await press(way)
				steps.append(layers())
			trace[way] = steps
			if (steps[0] as Array).is_empty(): continue
			closed += 1
			check((steps[-1] as Array).is_empty(), "%s, %s: closes down to the field: %s" % [section,way,str(steps)])
			check(not steps.any(func(row: Array) -> bool: return row.has("prompt")), "%s, %s: no quit prompt while something is open: %s" % [section,way,str(steps)])
		check(trace.back == trace.escape, "%s: back and Escape close the same layers: %s" % [section,str(trace)])
		traces[section] = trace.back
	evidence["sections"] = traces
	check(closed >= (50 if is_instance_valid(ui) else 10), "the sections open: %d" % closed)
	await clear_all()

func _dialogs() -> void:
	var ran: Array = []
	for way: String in ["back","escape"]:
		if hud.confirm_source_action("결제","확인하면 결제합니다.","확인",func(_n: int) -> void: ran.append(way)) == null: check(false,"a confirm box opens")
		await frames()
		check(layers().has("dialog"), "the confirm box is open")
		await press(way)
		check(layers().is_empty() and ran.is_empty(), "a payment box, "+way+": closed as 취소, nothing ran")
		var field := LineEdit.new()
		hud.get_node("Root").add_child(field)
		var submitted: Array = []
		field.text_submitted.connect(func(text: String) -> void: submitted.append(text))
		field.grab_focus()
		field.edit()
		await frames()
		await press(way)
		check(not field.is_editing() and submitted.is_empty() and layers().is_empty(), "a text field, "+way+": left without submitting")
		field.queue_free()
		await frames()

## Popups inside the original windows: the first press closes only the popup.
func _inner(name: String, window: RefCounted, open: Callable, is_open_: Callable) -> void:
	for way: String in ["back","escape"]:
		if window != null and not check(window.is_open(), name+": the window is open"): return
		open.call()
		await frames()
		if not check(is_open_.call(), name+": the popup opens"): return
		if root.gui_get_focus_owner() is LineEdit:
			await press(way)
			check(is_open_.call() and (window == null or window.is_open()), "%s, %s: the first press leaves the search field" % [name,way])
			if root.gui_get_focus_owner() != null: root.gui_get_focus_owner().release_focus()
		await press(way)
		check(not is_open_.call() and (window == null or window.is_open()), "%s, %s: only the popup closes" % [name,way])

func _inner_layers() -> void:
	var dropped: Array = []
	await clear_all()
	hud._navigate("titles"); await frames(10)
	var titles: RefCounted = ui.feature_window("titles")
	await _inner("작위",titles,func() -> void: titles._popup = true; titles._stage(),func() -> bool: return titles._popup)
	await clear_all()
	hud._navigate("settings"); await frames(10)
	var options: RefCounted = ui.feature_window("options")
	await _inner("설정 도움말",options,func() -> void: options._help = str(options.HELP_BUTTONS.values()[0]); options._stage(),func() -> bool: return not options._help.is_empty())
	await _inner("설정 선택",options,func() -> void: options._popup = str(options.POPUPS.keys()[0]); options._stage(),func() -> bool: return not options._popup.is_empty())
	await clear_all()
	hud._navigate("exchange"); await frames(10)
	var trade: RefCounted = ui.feature_window("trade")
	await _inner("거래소 검색",trade,func() -> void: trade.popup = "keypad"; trade._stage(),func() -> bool: return trade.popup == "keypad")
	await clear_all()
	hud._navigate("crafting"); await frames(10)
	var craft: RefCounted = ui.production_window()
	await _inner("제작 검색",craft,func() -> void: craft._tab = "search"; craft.open_search(),func() -> bool: return craft.search_is_open())
	await clear_all()
	hud._navigate("auto"); await frames(10)
	var plan: RefCounted = ui.feature_window("schedule")
	await _inner("스케줄 리포트",plan,func() -> void: plan._open_report(),func() -> bool: return plan._report_open)
	await clear_all()
	hud._navigate("변신"); await frames(10)
	var change: RefCounted = ui._change_window
	await _inner("변신 유형",change,func() -> void: change._toggle_type_popup(),func() -> bool: return change.popup_is_open())
	await clear_all()
	hud._navigate("forge523"); await frames(10)
	var forge: RefCounted = ui.feature_window("forge")
	await _inner("연마 결과",forge,func() -> void: forge._show_result("","무기",true,"옵션"),func() -> bool: return forge.probability_scene() != null)
	await clear_all()
	hud._navigate("half_elixir"); await frames(10)
	var elixir: RefCounted = ui.feature_window("half_elixir")
	await _inner("엘릭서 복용",elixir,func() -> void: elixir._toggle_take(),func() -> bool: return not elixir._take.is_empty())
	await _inner("엘릭서 제조",elixir,func() -> void: elixir._open_recipe(""),func() -> bool: return elixir.crafts_in_place())
	await clear_all()
	hud._navigate("domination_stone"); await frames(10)
	var stone: RefCounted = ui._domination_window
	await _inner("지배석 도움말",stone,func() -> void: stone._open_help(),func() -> bool: return is_instance_valid(stone._help))
	await _inner("지배석 합성 확률",stone,func() -> void: stone._select_tab("fusion"); stone._open_chances([[323853,0.5]]),func() -> bool: return is_instance_valid(stone._popup))
	var own_level: int = world.level
	world.level = 90 # The stone slots open by level.
	await _inner("지배석 선택 목록",stone,func() -> void: stone._select_tab("power"); stone._stone_tapped(0),func() -> bool: return stone._choosing >= 0)
	world.level = own_level
	await clear_all()
	hud._navigate("card_collections"); await frames(10)
	var cards: RefCounted = ui.feature_window("card_collection")
	await _inner("카드 도감 검색",cards,func() -> void: cards._search(),func() -> bool: return cards.search_is_open())
	await clear_all()
	await _inner("재료 출처",null,func() -> void: ui.try_open_acquisition(world,POTION,"체력 회복제"),func() -> bool: return ui.acquisition_is_open())
	await clear_all()
	await _inner("내려놓기 확인",null,func() -> void: ui.try_open_drop_confirm("체력 회복제",POTION,2,func(_n: int) -> bool: dropped.append(1); return true),func() -> bool: return ui.drop_confirm_is_open())
	check(dropped.is_empty(), "and nothing was dropped")
	await clear_all()
	# A drag is dropped where it was, and a bag item stays in the bag.
	check(SUPPLY.commit(world,[{"item_class_id":POTION,"amount":2,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}), "a bag item")
	world._update_hud()
	hud.refresh_inventory(world.inventory)
	world._save_game_durable(true)
	baseline = save_bytes()
	held = holdings()
	inventory_pressed()
	await frames(20)
	var hits: Dictionary = ui._inventory_view._hits
	if check(ui.inventory_is_open() and not hits.is_empty(), "the bag opens with an item"):
		for way: String in ["back","escape"]:
			var control: Control = hits.values()[0].control
			var at: Vector2 = control.get_global_transform_with_canvas()*(control.size*.5)
			var event := InputEventScreenTouch.new()
			event.position = at; event.pressed = true
			root.push_input(event,true)
			var started: int = Time.get_ticks_msec()
			while Time.get_ticks_msec()-started < 600: await process_frame
			var move := InputEventScreenDrag.new()
			move.position = at+Vector2(-120,0); move.relative = Vector2(-120,0)
			root.push_input(move,true)
			await frames()
			if check(hud.pointer_transfer.pointer != -2, "an item is being dragged"):
				await press(way)
				check(hud.pointer_transfer.pointer == -2 and ui.inventory_is_open(), "a drag, "+way+": only the drag ends")
			event = event.duplicate(); event.pressed = false
			root.push_input(event,true)
			await frames()
			if layers().size() > 1: await clear_all(); inventory_pressed(); await frames(10)
	check(holdings() == held, "the dragged item is still where it was")
	await clear_all()

func inventory_pressed() -> void: hud._navigate("inventory")

func _refused() -> void:
	# Travel loading pauses the game under a cover.
	var cover := Node.new()
	cover.add_to_group(BACK.MAP_LOADING.GROUP)
	root.add_child(cover)
	await back(); await escape()
	check(layers().is_empty(), "map travel ignores back and Escape")
	cover.free()
	world.returning_to_character_lobby = true
	await back()
	check(layers().is_empty(), "leaving for the character list ignores the press")
	world.returning_to_character_lobby = false
	var service: RefCounted = world.death_recovery
	var dead: Variant = service.state.dead_id
	await back()
	check(layers() == ["prompt"], "the prompt is open when the character dies")
	service.state.dead_id = "test"
	service.popup_delay_override = 0.0
	service.show_death()
	await frames(10)
	check(not layers().has("prompt"), "the death window takes the prompt's place")
	var shown: bool = is_instance_valid(service.death_overlay) or (is_instance_valid(ui) and ui.death_popup_is_open())
	check(shown, "the death window shows")
	for way: String in ["back","escape"]:
		await press(way)
		var still: bool = is_instance_valid(service.death_overlay) or (is_instance_valid(ui) and ui.death_popup_is_open())
		check(still and not layers().has("prompt") and service.blocked(), "the death window, "+way+": stays")
	service.state.dead_id = dead
	if is_instance_valid(service.death_overlay): service.death_overlay.queue_free()
	if is_instance_valid(ui): ui.close_death_popup()
	await clear_all()

func _quit() -> void:
	world.gold += 7
	var writes: int = world.equipment_collections.save_writes
	await back()
	var dialog: Control = prompt_of(hud.get_node("Root"))
	if not check(dialog != null, "the quit prompt opens"): return
	var closes: Array = []
	root.close_requested.connect(func() -> void: closes.append(world.equipment_collections.save_writes-writes))
	dialog._accept()
	await frames()
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(closes == [1] and world.equipment_collections.save_writes-writes == 1, "확인 saves once, before the tree is told to quit: "+str(closes))
	check(saved is Dictionary and int(find_gold(saved)) == int(world.gold), "the save holds the latest money")
	# A refused save quits as closing the window does.
	var bytes: String = save_bytes()
	world.gold += 7
	world.equipment_collections.test_save_writer = func(_path: String, _body: Dictionary) -> Error: return ERR_CANT_CREATE
	await back()
	dialog = prompt_of(hud.get_node("Root"))
	if check(dialog != null, "the prompt opens again"): dialog._accept()
	await frames()
	check(closes.size() == 2 and save_bytes() == bytes, "a failed save still quits and leaves the last file")
	var told: String = str(hud.log_history[-1])
	check(told.contains("저장 실패"), "the failed save is written to the combat log: "+told)
	evidence["save_failure"] = told
	world.equipment_collections.test_save_writer = Callable()

func find_gold(value: Dictionary) -> Variant:
	if value.has("gold"): return value.gold
	for key: String in value:
		if value[key] is Dictionary:
			var found: Variant = find_gold(value[key])
			if found != null: return found
		elif value[key] is Array:
			for entry: Variant in value[key]:
				if entry is Dictionary:
					var inside: Variant = find_gold(entry)
					if inside != null: return inside
	return null
