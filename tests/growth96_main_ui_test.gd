extends SceneTree
## Real Main and real input, in an explicitly isolated profile only.
const Source = preload("res://scripts/progression/growth96_source.gd")
const Runtime = preload("res://scripts/progression/growth96_runtime.gd")
const Writer = preload("res://scripts/skills/save_writer.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const COMMON_SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
var failures: Array[String] = []
var checks := 0
var world
var evidence := ""
## With the original UI the 증표 컬렉션 tab opens the original 아이템 컬렉션
## window (레벨 tab; growth96_view._select_tab -> hud.open_item_book), whose
## 증표 slot runs growth96 quote -> original review -> execute (_slot_pressed).
var book: RefCounted = null

## One 증표 registration through the screen the player has: the original item
## book's slot and its original review, or the growth96 view's own buttons.
func register(id: String, accept: bool) -> void:
	if book != null:
		check(book.is_open(),"original 아이템 컬렉션 window stays open")
		book._select_tab("Btn_Level")
		var pressed: Dictionary = book._slot_pressed(id,false)
		var review: Node = world.hud.get_node_or_null("Root/TwilightConfirmation")
		var opened: bool = pressed.get("ok",false) and review != null and review.has_method("_accept")
		check(opened,"original 증표 slot opens the original review: " + id + " " + str(pressed))
		if not opened: return
		if accept:
			for page: int in (review._pages as Array).size(): review._accept()
		else: review._cancel()
		await frames()
		return
	await tap_named("Growth96Register_" + id)
	await tap_named("Growth96Confirm" if accept else "Growth96Cancel")

func _initialize() -> void:
	var isolated := OS.get_environment("TWILIGHT_GROWTH96_TEST_ROOT")
	if isolated.is_empty() or not ProjectSettings.globalize_path("user://").begins_with(isolated):
		push_error("Explicit isolated test profile required"); quit(1); return
	evidence = OS.get_environment("TWILIGHT_GROWTH96_EVIDENCE")
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok: failures.append(message); print("GROWTH96_MAIN_FAIL " + message)

func frames(count: int = 3) -> void:
	for index: int in range(count): await process_frame

func freeze_gameplay() -> void:
	world.set_process(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	world.original_population.set_process(false)
	world.get_node("Monsters").process_mode = Node.PROCESS_MODE_DISABLED

func view() -> Control:
	return world.hud.workspace.find_child("Growth96View",true,false)

func tap_named(name: String) -> void:
	var button: Control = world.hud.workspace.find_child(name,true,false)
	if button == null: check(false,"missing actual UI control " + name); return
	var current := view()
	if current != null and current.scroll.is_ancestor_of(button):
		current.scroll.ensure_control_visible(button)
		await frames()
	var position := button.get_global_transform_with_canvas() * (button.size / 2)
	for pressed: bool in [true,false]:
		var event := InputEventScreenTouch.new()
		event.index = 97; event.position = position; event.pressed = pressed
		root.push_input(event,true)
	await frames()

func capture(name: String) -> void:
	if evidence.is_empty() or DisplayServer.get_name() == "headless": return
	DirAccess.make_dir_recursive_absolute(evidence)
	await frames()
	await RenderingServer.frame_post_draw
	check(preload("res://scripts/ui/screen_capture.gd").save_screen(root, evidence.path_join(name+".png")) == OK,"viewport capture " + name)

func encoded(value: Variant) -> String:
	return JSON.stringify(canonical(value),"",true,true)

func canonical(value: Variant) -> Variant:
	# JSON integral numbers decode as floats. Schema validation checks their
	# integral value; equality must preserve that same numerical contract.
	if value is float and is_finite(value) and value == floorf(value): return int(value)
	if value is Array:
		var entries: Array = []
		for entry: Variant in value: entries.append(canonical(entry))
		return entries
	if value is Dictionary:
		var entries: Dictionary = {}
		for key: Variant in value: entries[key] = canonical(value[key])
		return entries
	return value

func text_contains(node: Node, text: String) -> bool:
	if node is Label and node.text.contains(text): return true
	for child: Node in node.get_children():
		if text_contains(child,text): return true
	return false

func run() -> void:
	root.size = Vector2i(1280,720)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world); freeze_gameplay()
	await frames(5)
	check(not world.map_bootstrap_blocked and not world.source_save_blocked,"actual source-map startup accepted")
	check(QA.enter_game(world),"normal class selection accepted")
	await frames()
	# 사용자 목록 4: the separate 96레벨 보상 menu tile is retired (its claims
	# are rows of the original quest window's 업적 tab, its 증표 collections the
	# original 아이템 컬렉션 레벨 tab; growth96_achievements_test). The screen
	# keeps its section route (hud._navigate, as original_shared_chrome_main_test)
	# and opens from the 증표 in the bag (world._activate_inventory_impl).
	world.hud.toggle_menu(); await frames()
	check(world.hud.workspace.find_child("MenuTile_growth96",true,false) == null,"retired 96레벨 보상 menu tile stays out of the actual menu")
	world.hud._navigate("growth96"); await frames()
	check(world.hud.active_section == "growth96" and view() != null,"actual Main section route opens feature")
	if view() == null: finish(); return
	var rt = world.growth96
	if "--cold-reload" in OS.get_cmdline_user_args():
		# With the original 523 pack its loader sets the definitions environment
		# at every boot (scripts/boot/source523_pack.gd apply); the definitions
		# must then be the same verified archive.
		var cold_pack: bool = FileAccess.file_exists(OS.get_environment("TWILIGHT_PATCH523_CONTENT"))
		check(rt.source.ready and (not cold_pack or str(COMMON_SOURCE.identity().get("source_sha256","")) == Source.ZIP_SHA) and (cold_pack or OS.get_environment("TWILIGHT_PATCH523_CONTENT").is_empty()),"cold process loads installed definitions without source environment (or the verified original pack): " + rt.source.problem)
		check(rt.state.claims.size() == 2 and rt.state.registrations.size() == 3,"cold process restores receipts and registrations")
		check(world.inventory.get(Source.item_key(254268),0) == 3 and not world.inventory.has(Source.item_key(96094)) and not world.inventory.has(Source.item_key(Source.TOKEN)),"cold process preserves earned sealed boxes and consumed tokens")
		check(rt.bonus("local_reduction_efficiency:percent") == 5,"cold process derives bonus once")
		check(world.inventory.get("성장 검사 보존용",0) == 19,"cold process preserves unrelated inventory")
		await capture("growth96-cold-reload")
		finish(); return
	# The verified original 523 pack already holds these exact definitions
	# (growth96_source.load_source reads the common reader's archive when no
	# ZIP is installed): no install step exists, and none is shown.
	var common: Dictionary = COMMON_SOURCE.identity()
	if rt.source.ready:
		check(str(common.get("source_sha256","")) == Source.ZIP_SHA and (not FileAccess.file_exists(Source.INSTALLED) or FileAccess.get_sha256(Source.INSTALLED) == Source.ZIP_SHA) and view().find_child("Growth96Install",true,false) == null,"verified original pack supplies the exact definitions without an install step")
		check(rt.state.claims.is_empty() and rt.state.registrations.is_empty(),"pack definitions grant no ownership")
	else:
		check(not rt.source.ready and rt.state.claims.is_empty(),"first launch without definitions grants nothing")
		await capture("growth96-missing-definitions")
		await tap_named("Growth96Install")
		check(view().source_picker.visible,"normal local file picker opens")
		view().source_picker.hide()
		view().source_picker.file_selected.emit(OS.get_environment("TWILIGHT_GROWTH96_INPUT"))
		await frames(); await tap_named("Growth96Cancel")
		check(not rt.source.ready and not FileAccess.file_exists(Source.INSTALLED),"cancel leaves installation and ownership unchanged")
		await tap_named("Growth96Install"); view().source_picker.hide()
		view().source_picker.file_selected.emit(OS.get_environment("TWILIGHT_GROWTH96_INPUT"))
		await frames(); await tap_named("Growth96Confirm")
		check(rt.source.ready and FileAccess.get_sha256(Source.INSTALLED) == Source.ZIP_SHA,"normal UI verifies and installs exact local source")
		if not rt.source.ready: finish(); return
	check(rt.state.claims.is_empty() and rt.state.registrations.is_empty(),"definition installation has no ownership grants")
	# Level/EXP are an isolated achievement fixture, never a player save.
	world.level = 96; world.exp_need = 1000; world.experience = 100
	world.inventory["성장 검사 보존용"] = 19
	check(world._save_game(true) == OK,"real whole-save baseline commits")
	var baseline := FileAccess.get_sha256(world.save_path())
	var inventory_before := encoded(world.inventory)
	var cards_before := encoded(world.card_draw_fusion.export_state())
	var quests_before := encoded(world.quest_service.export_state())
	var gold_before: int = world.gold
	var rng_before: int = world.rng.state
	view()._refresh(); await frames()
	await tap_named("Growth96Claim_828")
	check(view().pending.get("action") == "claim","normal claim selection opens exact review")
	await capture("growth96-claim-review")
	await tap_named("Growth96Cancel")
	check(FileAccess.get_sha256(world.save_path()) == baseline and encoded(world.inventory) == inventory_before,"claim cancel keeps disk and inventory")
	world.equipment_collections.test_save_writer = func(_path: String,_payload: Dictionary) -> Error: return ERR_CANT_CREATE
	await tap_named("Growth96Claim_828"); await tap_named("Growth96Confirm")
	check(FileAccess.get_sha256(world.save_path()) == baseline and rt.state.claims.is_empty() and encoded(world.inventory) == inventory_before,"real Main failed write rolls claim back")
	check(view().result.text.contains("저장 실패"),"normal UI reports write failure")
	world.equipment_collections.test_save_writer = Callable()
	await tap_named("Growth96Claim_828"); await tap_named("Growth96Confirm")
	# 2026-12-10 decision: the original TestItem rewards (96094/96084 card
	# boxes) are left out, as the catalog excludes TestItem items; the point's
	# other original rewards are paid.
	for item: int in [96094,96084]:
		check(not world.inventory.has(Source.item_key(item)),"original TestItem reward is not granted: " + str(item))
	for item: int in [254268,371128]:
		check(world.inventory.get(Source.item_key(item),0) == 3,"actual UI grants exactly3 of source item " + str(item))
	check(rt.state.claims.size() == 2 and not rt.quote("claim","828").ok,"normal claim commits the two paid receipts and rejects duplicate")
	# Every Level 96 point is receivable once reached (none is withheld for
	# its TestItem rewards); quote() only reads.
	var experience_before: int = world.experience
	world.experience = world.exp_need - 1
	var level96: Array[String] = []
	var refused: Array[String] = []
	for point: Dictionary in rt.snapshot().points:
		if int(point.level) != 96 or str(point.id) == "828": continue
		level96.append(str(point.id))
		var offer: Dictionary = rt.quote("claim",str(point.id))
		if not offer.ok or (offer.ids as Array).size() != 2: refused.append(str(point.id)+":"+str(offer.get("message","")))
	world.experience = experience_before
	check(level96.size() == 8 and refused.is_empty(),"all nine Level 96 points pay their non-test rewards: %s %s" % [str(level96),str(refused)])
	check(encoded(world.card_draw_fusion.export_state()) == cards_before and world.rng.state == rng_before,"sealed source boxes do not mint cards or use acquisition RNG")
	world._index_item_weights()
	for item: String in rt.source.items:
		if Source.is_test_item(rt.source.items[item]): check(not world.item_weight_index.has(Source.item_key(int(item))),"original TestItem stays out of the item catalog: " + item)
		else: check(world.item_weight_index.get(Source.item_key(int(item))) == int(rt.source.items[item].Weight),"real weight index preserves original weight")
	world._warehouse_transfer(Source.item_key(Source.TOKEN),1,"deposit","")
	check(world.inventory.get(Source.item_key(Source.TOKEN),0) == 3 and not world.warehouse.stacks.has(Source.item_key(Source.TOKEN)),"original no-storage restriction blocks actual warehouse commit")
	world.hud.open_warehouse(); await frames()
	var listing: ItemList = world.hud.workspace.find_child("WarehouseItems",true,false)
	check(listing != null,"actual warehouse UI remains available")
	if listing != null:
		for index: int in range(listing.item_count): check(not listing.get_item_text(index).contains("m523-growth-item:"),"warehouse UI excludes restricted growth items")
	world.hud.open_growth96(); await frames()
	# The TestItem card box (96094) is never granted, so activating it changes
	# nothing (a granted growth box opens by its own original box rule,
	# world._open_growth_reward_box, covered by its own tests).
	var held_before: String = encoded(world.inventory)
	world._on_inventory_item_activated(Source.item_key(96094))
	check(encoded(world.inventory) == held_before and encoded(world.card_draw_fusion.export_state()) == cards_before and world.hud.active_section == "growth96","excluded TestItem box cannot be activated and mints nothing")
	var book_route: bool = world.hud.item_book_available()
	await tap_named("Growth96CollectionsTab")
	if book_route:
		book = world.hud.original_main_ui_controller.feature_window("item_book")
		check(book != null and book.is_open() and world.hud.active_section == "item_book","증표 컬렉션 opens the original 아이템 컬렉션 window")
		if book == null or not book.is_open(): finish(); return
	var first: Dictionary = rt.source.collections["38828"]
	var card: String = first.cards[0]
	world._set_item_locked(Source.item_key(Source.TOKEN),true); await frames()
	check(not rt.quote("register",card).ok and world.inventory.get(Source.item_key(Source.TOKEN),0) == 3,"existing player item lock protects registration")
	world._set_item_locked(Source.item_key(Source.TOKEN),false); await frames()
	await register(card,false)
	check(rt.state.registrations.is_empty() and world.inventory.get(Source.item_key(Source.TOKEN),0) == 3,"normal registration cancel consumes nothing")
	baseline = FileAccess.get_sha256(world.save_path())
	world.equipment_collections.test_save_writer = func(_path: String,_payload: Dictionary) -> Error: return ERR_CANT_CREATE
	await register(card,true)
	check(FileAccess.get_sha256(world.save_path()) == baseline and rt.state.registrations.is_empty() and world.inventory.get(Source.item_key(Source.TOKEN),0) == 3,"real registration failure keeps token receipt and disk")
	world.equipment_collections.test_save_writer = Callable()
	for id: String in first.cards:
		await register(id,true)
	check(rt.state.registrations.size() == 3 and not world.inventory.has(Source.item_key(Source.TOKEN)),"UI spends exactly3 actually earned tokens")
	check(not rt.quote("register",card).ok,"UI transaction duplicate rejected")
	for id: String in rt.source.cards:
		if not rt.state.registrations.has(id): check(not rt.quote("register",id).ok,"unearned token cannot register remaining choice"); break
	check(rt.bonus("local_reduction_efficiency:percent") == 0,"unrecovered percent formula stays disabled by default")
	if book_route:
		# The growth96 screen (its effect-policy choice) reopens from the 증표 /
		# its section route; the item book has no 보류 status text.
		book = null
		world.hud._close_workspace(); await frames()
		world.hud._navigate("growth96"); await frames()
		check(view() != null,"growth96 screen reopens for its effect policy")
		if view() == null: finish(); return
	else:
		check(text_contains(view().body,"실행 보류"),"normal collection UI distinguishes preserved values from applied effects")
	await tap_named("Growth96EffectsPolicy")
	await tap_named("Growth96EffectsPolicy_twilight_estimates"); await tap_named("Growth96Confirm")
	check(rt.bonus("local_reduction_efficiency:percent") == 5 and world.growth.combat.incoming(100,0,20,{"ignore_percent":10}) == 85,"UI opt-in reaches actual incoming combat consumer")
	if not book_route:
		view().scroll.ensure_control_visible(view().find_child("Growth96CollectionDetail",true,false)); await frames()
		await capture("growth96-earned-collection-1280x720")
	# Full effects use a separate, clearly synthetic registration fixture.
	var earned: Dictionary = rt.state.duplicate(true)
	var complete: Dictionary = earned.duplicate(true)
	var baseline_stats: Dictionary = {}
	for kind: String in ["melee","ranged","magic"]:
		baseline_stats[kind] = [world.call("_"+kind+"_accuracy_stat"),world.call("_"+kind+"_damage_stat"),world._player_critical_damage(100,kind),world._pvp_stat("pvp_"+kind+"_damage")]
	var baseline_status: Dictionary = {}
	for kind: String in ["stun","silence","hold","fear"]: baseline_status[kind] = world.call("_"+kind+"_accuracy_stat")
	for id: String in rt.source.cards: complete.registrations[id] = true
	rt.restore(complete)
	# Percent ignore reaches the reduction step, never outgoing damage (2026-12-10).
	var melee_ignore: float = world.growth.bonus("local_ignore:percent") + world.growth.bonus("local_melee_ignore:percent")
	check(world.growth.combat.outgoing(100,"melee") == int(round(100 + world.growth.bonus("local_death:flat"))) and is_equal_approx(world._damage_reduction_ignore_percent("melee"), melee_ignore + float(world.weapon_mastery.reduction_ignore_percent("melee", world._mastery_actual_weapon_type()))) and world.growth.bonus("melee_hit:flat") == 5 and world.growth.bonus("melee_critical_damage:flat") == 7,"all registered effect fixture reaches real combat consumers")
	for kind: String in ["melee","ranged","magic"]:
		check(int(world.call("_"+kind+"_accuracy_stat")) == int(baseline_stats[kind][0])+5,"real " + kind + " accuracy consumer adds5")
		# PVP*AdditionDamage keeps its pvp_* key (user decision 2026-12-10,
		# 090894a1): +5 against AI users only, never the PvE damage stat.
		check(int(world.call("_"+kind+"_damage_stat")) == int(baseline_stats[kind][1]) and int(world._pvp_stat("pvp_"+kind+"_damage")) == int(baseline_stats[kind][3])+5,"real " + kind + " PvP addition damage adds5 against AI users only")
		check(world._player_critical_damage(100,kind) == int(baseline_stats[kind][2])+7,"real " + kind + " critical consumer adds7")
	for kind: String in ["stun","silence","hold","fear"]:
		check(int(world.call("_"+kind+"_accuracy_stat")) == int(round(float(baseline_status[kind])*1.05)),"real " + kind + " status consumer uses explicit local multiplier")
	check(rt.status_accuracy(40) == 42,"scoped local status model is a5percent multiplier")
	rt.restore(earned)
	check(world.gold == gold_before and encoded(world.quest_service.export_state()) == quests_before and encoded(world.card_draw_fusion.export_state()) == cards_before,"cost transactions preserve gold quests and owned cards")
	var saved := FileAccess.get_file_as_string(world.save_path())
	world._load_game(true); freeze_gameplay()
	check(encoded(rt.state) == encoded(earned) and rt.bonus("local_reduction_efficiency:percent") == 5,"actual Main reload preserves receipts and applies bonus once")
	var damaged: Dictionary = JSON.parse_string(saved)
	damaged.growth96.registrations[card] = false
	check(Writer.write(world.save_path(),damaged) == OK,"isolated damaged namespace fixture written")
	baseline = FileAccess.get_sha256(world.save_path())
	world._load_game(true); freeze_gameplay()
	check(rt.save_blocked and world._save_game(true) != OK and FileAccess.get_sha256(world.save_path()) == baseline,"damaged namespace protects original test save from overwrite")
	check(Writer.write_text(world.save_path(),saved) == OK,"normal test save restored")
	world._load_game(true); freeze_gameplay()
	check(not rt.save_blocked and encoded(rt.state) == encoded(earned),"normal reload releases protection without resetting history")
	world.hud.open_growth96(); await frames()
	root.size = Vector2i(854,480); world.hud._fit_hud(); await frames(5)
	if not book_route: await tap_named("Growth96CollectionsTab")
	var corner: Vector2 = root.get_final_transform() * view().get_global_transform_with_canvas() * view().size
	check(corner.x <= 855 and corner.y <= 481,"small landscape keeps actual feature in viewport")
	if not book_route: view().scroll.ensure_control_visible(view().find_child("Growth96CollectionDetail",true,false)); await frames()
	await capture("growth96-earned-collection-854x480")
	finish()

func finish() -> void:
	print("GROWTH96_MAIN_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"actual_main":true,"cold_reload":"--cold-reload" in OS.get_cmdline_user_args()}))
	if is_instance_valid(world): world.free()
	quit(0 if failures.is_empty() else 1)
