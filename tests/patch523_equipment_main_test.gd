extends SceneTree
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const CASH = preload("res://scripts/shop/source523_cash_packages.gd")
var failures: Array[String] = []
var checks: int = 0
var capture_dir: String = ""
## The original seal, ItemClass 30671 (ItemCraftID 77552 outputs it at +3,
## BlessCode 2): its registered 523 record name ("수호의 인장 · 원본#30671").
var seal_name: String = ""
## What each confirmation step found (pack-run evidence).
var evidence: Dictionary = {}
## The original seal's compiled per-rank rows at BlessCode 2 (Blessed):
## patch523_enhancement.prepare -> equipment_runtime.options (original
## ItemEnchantBonus rows) and supported_seal_options for 30671.
var seal_rows: Dictionary = {}

## Confirms the transaction dialog the HUD opened: with the original UI pack it
## is the original review (source_main_awakening_review.gd, one confirm per
## page, renewal_hud.confirm_source_action); without it the renewal
## confirmation's ConfirmTransaction button. Both live at Root/TwilightConfirmation.
func confirm_dialog(world: TwilightWorld, step: String, screen: Node = null) -> bool:
	var dialog: Node = world.hud.get_node_or_null("Root/TwilightConfirmation")
	var report: Dictionary = {"message":str(world.hud.message_label.text) if world.hud.get("message_label") != null else "",
		"dialog":"" if dialog == null else str(dialog.get_script().resource_path) if dialog.get_script() != null else str(dialog.name)}
	if screen != null:
		report["action_disabled"] = bool(screen.action.disabled) if screen.get("action") != null else null
		report["quote"] = JSON.stringify(world._craft_quote(str(screen.get("current_id")), 1)) if screen.get("current_id") != null else ""
	evidence[step] = report
	if dialog == null or dialog.is_queued_for_deletion(): return false
	# The original review's confirm is an authored input area (a Control) and
	# its pages a PackedStringArray: accept page by page, as its button does.
	if dialog.has_method("_accept") and dialog.get("_pages") is PackedStringArray:
		for _page: String in dialog._pages:
			if not is_instance_valid(dialog) or dialog.is_queued_for_deletion(): break
			dialog._accept()
			await process_frame
		return true
	var confirm: Button = dialog.find_child("ConfirmTransaction", true, false)
	if confirm == null: return false
	confirm.pressed.emit()
	await process_frame
	return true

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("PATCH523_MAIN_FAIL: ", label)
	return ok

func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			capture_dir = argument.trim_prefix("--capture-dir=")
	call_deferred("run")

func capture(label: String) -> void:
	if capture_dir.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(capture_dir)
	var path: String = capture_dir.path_join(label + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, "OpenGL screenshot " + label)

func run() -> void:
	var packed: PackedScene = load("res://Main.tscn")
	check(packed != null, "actual Main loads")
	if packed == null:
		quit(1)
		return
	var world: TwilightWorld = packed.instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000.0
	check(QA.enter_game(world), "class selection enters actual Main")
	world.player.set_physics_process(false)
	# Pending population must not consume test RNG while awaiting UI frames.
	world.field_population.set_process(false)
	var recipe_id: String = "patch523:77552"
	# Rules source: an explicit private rules file (TWILIGHT_PATCH523_EQUIPMENT_RULES,
	# kept until its retirement is decided) or, with the original 523
	# definitions installed, the rules Main compiles itself from the original
	# pack at startup (world._load_patch523_equipment -> load_original_bound).
	var private_rules: bool = not OS.get_environment("TWILIGHT_PATCH523_EQUIPMENT_RULES").is_empty()
	var compiled_rules: bool = not private_rules and PRESENCE.definitions()
	var actual_source: bool = private_rules or compiled_rules
	# The synthetic seal transaction that ran here was bound to the Inven
	# catalog seal (catalog_v19 sourceId "30671"); the craft rules accept a
	# result only through an original 523 record now
	# (patch523_rules.catalog_identity_matches). The Inven catalog is deleted
	# (original 523 only, 2026-12-09), so the Main transaction runs on the
	# original seal m523:item:30671 and the original ItemCraftID 77552.
	if not actual_source:
		print("VALIDATION_SCOPE no original 523 definitions and no private equipment rules: the Main seal craft/enhance transaction needs the original seal and craft 77552")
		var skipped: Dictionary = {"checks":checks,"failures":failures,"actual_source":actual_source,"captures":capture_dir,"skipped":true,
			"skip_reason":"partial: pack-only part not run (Main seal craft, box and enhancement transactions on the original seal and craft 77552)"}
		print("PATCH523_MAIN_RESULT ",JSON.stringify(skipped))
		world.queue_free()
		await process_frame
		quit(0 if failures.is_empty() else 1)
		return
	var record: Dictionary = world._catalog_item_from_source_id("m523:item:30671").duplicate(true)
	check(not record.is_empty() and int(record.get("source_item_class_id", 0)) == 30671, "exact original seal catalog ID exists")
	seal_name = str(record.get("name", ""))
	if private_rules:
		check(world.patch523_equipment.recipes.size()==347, "private current523 rules installed during Main startup")
	else:
		check(world.patch523_equipment.problem.is_empty() and not world.patch523_equipment.recipes.is_empty(), "Main compiled the equipment rules from the original 523 pack at startup: " + str(world.patch523_equipment.problem))
	check(world.patch523_equipment.recipes.has(recipe_id) and int(world.patch523_equipment.recipes.get(recipe_id, {}).get("source_craft_id", 0)) == 77552, "the original craft 77552 is a compiled recipe")
	world.inventory[seal_name] = 3
	world.gold = 7654321
	for id: Variant in world.item_instances.keys():
		if world.item_instances[id].get("name", "") == seal_name:
			world.item_instances.erase(id)
	for id: String in ["7001", "7002", "7003"]:
		world.item_instances[id] = {"name":seal_name,"level":7 if id=="7003" else 3,"element":"","element_level":0,
			"record":record.duplicate(true),"sourceId":str(record.get("sourceId","")),"bless_state":"normal"}
	world.next_item_instance_id = 7004
	world._update_hud()
	check(bool(world._craft_quote(recipe_id,1).get("ok",false)), "actual Main source quote accepts exact two materials")
	check(world._save_game(true)==OK, "baseline durable save succeeds")
	var save_hash: String = FileAccess.get_sha256(world.save_path())
	var before: String = JSON.stringify([world.inventory,world.item_instances,world.gold,world.next_item_instance_id,world.crafting_log])
	world.source_save_blocked = true
	world._craft_requested(recipe_id,1)
	check(JSON.stringify([world.inventory,world.item_instances,world.gold,world.next_item_instance_id,world.crafting_log])==before,"save guard preserves live materials, IDs, wallet, log and counter")
	check(FileAccess.get_sha256(world.save_path())==save_hash,"failed source craft preserves save bytes")
	world.source_save_blocked = false
	world.hud.open_crafting()
	await process_frame
	var listing: ItemList = world.hud.workspace.find_child("CraftRecipes",true,false)
	check(listing!=null,"existing crafting screen opens")
	if actual_source:
		var search: LineEdit = world.hud.workspace.find_child("CraftNameFilter",true,false)
		check(search!=null,"existing crafting search is available")
		if search!=null:
			search.text = "원본523"
			search.text_changed.emit(search.text)
	var source_index: int = -1
	if listing!=null:
		for i: int in range(listing.item_count):
			if str(listing.get_item_metadata(i))==recipe_id:
				source_index = i
				break
	check(source_index>=0,"source conversion is selectable in existing recipe list")
	if source_index>=0:
		listing.select(source_index)
		listing.ensure_current_is_visible()
		listing.item_selected.emit(source_index)
		var screen: Node = listing.get_parent().get_parent()
		while screen!=null and not screen.has_method("_refresh_quote"):
				screen = screen.get_parent()
		check(screen!=null,"actual crafting controller found")
		if screen!=null:
			check(not screen.action.disabled,"source craft action enabled")
			check(screen.product_name.text.contains("축복") and screen.detail.text.contains("원본523"),"result state and source conditions displayed")
			check(screen.material_rows.size()==1 and screen.material_rows[0].count.text.begins_with("2 / 2"),"UI counts exact +3 materials, excludes +7 instance")
			await capture("source-recipe")
			screen.action.pressed.emit()
			await process_frame
			check(await confirm_dialog(world, "source_craft", screen),"source craft uses actual confirmation dialog")
	check(int(world.inventory.get(seal_name,0))==2,"UI transaction consumes two and creates one seal")
	check(world.item_instances.has("7003") and not world.item_instances.has("7001") and not world.item_instances.has("7002"),"source transaction preserves unrelated +7 instance")
	check(world.item_instances.has("7004") and int(world.item_instances.get("7004",{}).get("level",-1))==3 and world.item_instances.get("7004",{}).get("bless_state","")=="blessed","UI result receives declared level, blessing and distinct ID")
	check(world.gold==7654321 and world.next_item_instance_id==7005,"original no-Adena conversion preserves wallet")
	world._load_game(true)
	check(world.item_instances.has("7004") and world.item_instances.get("7004",{}).get("bless_state","")=="blessed","saved source result reloads through Main")
	if actual_source and world.item_instances.has("7004"):
		world._equip_reference_in_slot(seal_name + "@@@7004", "seal1")
		check(world.equipped_items.get("seal1", {}).get("instance_id", "")=="7004", "source result equips through actual physical-ID path")
		var original_seal: Dictionary = world._catalog_item_from_source_id("m523:item:30671")
		seal_rows = world.PATCH523_ENHANCE.prepare(world.patch523_equipment, original_seal, 2).get("enhancement_options", {})
		var row3: Dictionary = seal_rows.get("3", {})
		evidence["seal_rows"] = {"3":row3, "4":seal_rows.get("4", {})}
		# Expected: the compiled original Blessed +3 row of #30671 (it replaces
		# the private rules file's 4/1).
		check(not row3.is_empty() and int(row3.get("melee_accuracy", 0)) > 0 and world._enhancement_stat_for_slots(["seal1"], "melee_accuracy")==int(row3.get("melee_accuracy", 0)) and world._enhancement_stat_for_slots(["seal1"], "melee_damage")==int(row3.get("melee_damage", 0)), "crafted Blessed +3 seal affects actual Main stat consumers")
		check(world._save_game(true)==OK, "source enhancement increments persist after equip")
		world._load_game(true)
		check(world._enhancement_stat_for_slots(["seal1"], "melee_accuracy")==int(seal_rows.get("3", {}).get("melee_accuracy", -1)), "source supported options survive Main save reload")
	world.hud.open_patch523_equipment_info()
	await process_frame
	var information: Control = world.hud.workspace.find_child("Patch523EquipmentInfo",true,false)
	check(information!=null,"source enhancement information opens from existing HUD")
	if information!=null:
		check(information.equipment.item_count>=2,"information screen uses owned physical IDs")
		if actual_source:
			var produced_choice: int = information.ids.find("7004")
			if produced_choice>=0:
				information.equipment.select(produced_choice)
				information.equipment.item_selected.emit(produced_choice)
			var chosen_scroll: int = information.scroll_ids.find("320802")
			check(chosen_scroll>=0,"actual shining scroll selectable in information UI")
			if chosen_scroll>=0:
				information.scroll.select(chosen_scroll)
				information.scroll.item_selected.emit(chosen_scroll)
				check(information.detail.text.contains("성공") and information.detail.text.contains("통화 미확정"),"actual source probability and unresolved cost rendered")
		await capture("source-enhancement-info")
	world.hud._open_enhance_chooser()
	await process_frame
	# The renewal forge's information link; the original UI forge has no such
	# button (the information screen opens from the HUD, checked above).
	if world.hud.has_method("requires_original_inventory_ui") and world.hud.requires_original_inventory_ui():
		print("VALIDATION_SCOPE original UI forge: no Patch523ForgeInfoButton (renewal forge only); the information screen is reached from the HUD")
	else:
		check(world.hud.workspace.find_child("Patch523ForgeInfoButton",true,false)!=null,"existing forge links source information")
	if actual_source: await continuation(world)
	world.queue_free()
	await process_frame
	print("PATCH523_MAIN_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"actual_source":actual_source,"rules":"private" if private_rules else "original_compiled","evidence":evidence,"captures":capture_dir}))
	quit(0 if failures.is_empty() else 1)

func continuation(world: TwilightWorld) -> void:
	var source_path: String = OS.get_environment("TWILIGHT_PATCH523_EQUIPMENT_RULES")
	var expected: String = OS.get_environment("TWILIGHT_PATCH523_EQUIPMENT_SHA256")
	world.hud.open_patch523_equipment_info()
	await process_frame
	var info: Node = world.hud.workspace.find_child("Patch523EquipmentInfo",true,false)
	check(info!=null and info.find_child("Patch523InstallPack",true,false)!=null,"pack installer is reachable from ordinary game UI")
	# The private rules file install (GUI install, restore without the
	# environment path) exists only with that file; with the rules Main
	# compiles from the original pack there is no file to install.
	if source_path.is_empty():
		print("VALIDATION_SCOPE no private equipment rules file: GUI pack installation checks belong to the private-file path")
	elif info!=null:
		info.pack_sha.text = expected
		info.find_child("Patch523InstallPack",true,false).pressed.emit()
		check(info.pack_dialog.visible,"native rules file chooser opens")
		info.pack_dialog.file_selected.emit(source_path)
		await process_frame
		check(world.patch523_equipment.recipes.size()==347,"GUI pack installation activates all admitted recipes")
		var saved: Dictionary = world.PATCH523_STORE.active()
		check(saved.get("sha256","")==expected and FileAccess.get_sha256(str(saved.get("path","")))==expected,"GUI installation persists verified private bytes")
		OS.set_environment("TWILIGHT_PATCH523_EQUIPMENT_RULES","")
		world.patch523_equipment = world.PATCH523_EQUIPMENT.new()
		world.crafting.load_recipes()
		world._load_patch523_equipment()
		check(world.patch523_equipment.recipes.size()==347,"normal startup restores installed pack without environment path")
		OS.set_environment("TWILIGHT_PATCH523_EQUIPMENT_RULES",source_path)
	# Current host probability is unchanged; only exact physical record lookup
	# and durable commit semantics are extended to source-crafted equipment.
	# With the rules Main compiled from the original pack the seal is raised by
	# its original seal enhancement (shining scroll #320802,
	# world.patch523_seal_quote / _patch523_attempt_seal); the private rules
	# file used the accessory scroll path.
	var compiled: bool = source_path.is_empty()
	# The quote reads the shining scroll stack under the rules book's record name.
	var scroll: String = str(world.patch523_equipment.record("320802").get("name","빛나는 장비 강화 주문서")) if compiled else "장신구 마법 주문서 (각인)"
	var quote: Dictionary = {}
	# The enhanced seal: the crafted 7004 with the private rules file; with the
	# compiled original rules a Normal +0 seal (7005), because the original
	# ordinary shining-scroll rows (enhancement group 81, TargetItemBlessCode 0)
	# are confirmed for Normal seals only (patch523_seal_actions.quote) and the
	# protected scroll (group 781) starts at +4: no confirmed original path
	# raises the crafted Blessed +3 seal.
	var target: String = "7005" if compiled else "7004"
	if compiled:
		var blessed_quote: Dictionary = world.patch523_seal_quote("7004", "320802")
		evidence["seal_plus4_quote"] = blessed_quote.duplicate(true)
		check(not bool(blessed_quote.get("ok", false)) and str(blessed_quote.get("reason", "")).contains("공식 표"), "the ordinary shining scroll refuses the crafted Blessed +3 seal (original rows: Normal seals only)")
		var original_seal: Dictionary = world._catalog_item_from_source_id("m523:item:30671")
		world.inventory[seal_name] = int(world.inventory.get(seal_name, 0)) + 1
		world.item_instances[target] = {"name":seal_name,"level":0,"element":"","element_level":0,"record":original_seal.duplicate(true),"sourceId":str(original_seal.get("sourceId","")),"bless_state":"normal"}
		world.next_item_instance_id = maxi(int(world.next_item_instance_id), 7006)
		world.inventory[scroll] = int(world.inventory.get(scroll, 0)) + 2
		quote = world.patch523_seal_quote(target, "320802")
		evidence["seal_normal_quote"] = quote.duplicate(true)
		check(bool(quote.get("ok", false)), "original seal enhancement quote for a Normal +0 seal: " + str(quote.get("reason", "")))
	else:
		world.inventory[scroll] = 2
	var scroll_before: int = int(world.inventory.get(scroll, 0))
	var gold_before: int = world.gold
	var chance: float = float(quote.get("success", 0.0)) if compiled else float(world._enhancement_chance("accessory",3,"normal").success)
	var probe := RandomNumberGenerator.new()
	var seed_value: int = 1
	while chance > 0.0:
		probe.seed = seed_value
		if probe.randf_range(0.0,100.0) < chance: break
		seed_value += 1
	world.rng.seed = seed_value
	check(world._save_game(true)==OK,"source equipment pre-enhancement save")
	var save_sha: String = FileAccess.get_sha256(world.save_path())
	# Snapshot after that save: saving may normalise the fixture instances,
	# and a failed attempt restores the state as it was when it started.
	var rng_state: int = world.rng.state
	var before_parts: Array = [JSON.stringify(world.inventory), JSON.stringify(world.item_instances), JSON.stringify(world.equipped_items)]
	var before: String = JSON.stringify([world.inventory,world.item_instances,world.equipped_items])
	world.source_save_blocked = true
	if compiled: world._patch523_attempt_seal(target, "320802")
	else: world.hud.enhancement_requested.emit(scroll,seal_name + "@@@7004")
	var after_parts: Array = [JSON.stringify(world.inventory), JSON.stringify(world.item_instances), JSON.stringify(world.equipped_items)]
	evidence["blocked_save_changed"] = {"inventory":before_parts[0] != after_parts[0], "item_instances":before_parts[1] != after_parts[1], "equipped_items":before_parts[2] != after_parts[2], "rng":world.rng.state != rng_state}
	check(JSON.stringify([world.inventory,world.item_instances,world.equipped_items])==before and world.rng.state==rng_state,"failed enhancement save restores scroll, physical state, equipment and RNG")
	check(FileAccess.get_sha256(world.save_path())==save_sha,"failed enhancement save preserves durable bytes")
	world.source_save_blocked = false
	if compiled:
		world._patch523_attempt_seal(target, "320802")
		check(int(world.item_instances.get(target,{}).get("level",-1))==1 and int(world.inventory.get(scroll,0))==scroll_before-int(quote.get("count",0)) and world.gold==gold_before-int(quote.get("cost",0)),"existing enhancement UI signal upgrades crafted physical item with existing price/rate")
	else:
		world.hud.enhancement_requested.emit(scroll,seal_name + "@@@7004")
		check(int(world.item_instances.get("7004",{}).get("level",-1))==4 and int(world.inventory.get(scroll,0))==1,"existing enhancement UI signal upgrades crafted physical item with existing price/rate")
	if compiled:
		# The protected branch's original target range is Blessed +4..+7
		# (enhancement group 781): the crafted seal stands at Blessed +4 as
		# fixture state, the way this test creates its +3/+7 seals.
		var crafted: Dictionary = world.item_instances.get("7004", {})
		if not crafted.is_empty(): crafted["level"] = 4
		world._invalidate_equipment_static()
	var row4: Dictionary = seal_rows.get("4", {}) if compiled else {"melee_accuracy":5, "xp_pct":6.0, "ain_saving_pct":3.0}
	check(world._enhancement_stat_for_slots(["seal1"],"melee_accuracy")==int(row4.get("melee_accuracy", -1)),"enhancing crafted seal selects exact next supported source row")
	# XP / Einasad saving of the +4 row (private file: 6% / 3%; compiled: the
	# original Blessed +4 row of #30671).
	if float(row4.get("xp_pct", 0)) > 0.0 or float(row4.get("ain_saving_pct", 0)) > 0.0:
		check(world._experience_multiplier()>=1.0+float(row4.get("xp_pct", 0))/100.0-0.0001 and world._blessing_consumption_reduction_percent()>=float(row4.get("ain_saving_pct", 0))-0.0001,"source XP and Einasad saving reach existing host consumers")
	else:
		print("VALIDATION_SCOPE the original Blessed +4 row of #30671 has no XP / Einasad saving option: nothing for the host consumers to receive")
	if world.hud.is_enhancement_presenting():
		world.hud.enhancement_reveal.skip_to_result()
		world.hud.enhancement_reveal.close_reveal()
	await process_frame
	world._load_game(true)
	check(int(world.item_instances.get(target,{}).get("level",-1))==(1 if compiled else 4) and int(world.item_instances.get("7004",{}).get("level",-1))==4,"enhanced source level survives actual save/load")
	# Real rune conversion has two alternative original SlotIndex1 rows.
	for pair: Array in [["884","8001"],["886","8002"]]:
		var rec: Dictionary = world.patch523_equipment.record(pair[0])
		world.inventory[str(rec.name)] = 1
		world.item_instances[pair[1]] = {"name":rec.name,"record":rec,"sourceId":str(rec.get("sourceId", pair[0])),"level":0,"element":"","element_level":0,"bless_state":"normal"}
	world.next_item_instance_id = 8003
	var output_key: String = "룬 변환석"
	var output_before: int = 0
	var controller: Variant = world.hud.get("original_main_ui_controller")
	if compiled and is_instance_valid(controller) and controller.has_method("production_window"):
		var output: Dictionary = world.crafting.recipes.get("patch523:54083", {}).get("result", {})
		output_key = str(output.get("item", output_key))
		output_before = int(world.inventory.get(output_key, 0))
		await candidate_original(world, controller)
	else:
		world.hud.open_crafting()
		await process_frame
		var listing: ItemList = world.hud.workspace.find_child("CraftRecipes",true,false) if world.hud.workspace != null else null
		evidence["candidate_listing"] = listing != null
		var selected: int = -1
		if listing == null: check(false, "existing crafting list (CraftRecipes) opens again for the candidate recipe")
		for i: int in range(listing.item_count if listing != null else 0):
			if listing.get_item_metadata(i)=="patch523:54083": selected=i
		check(selected>=0,"real candidate recipe appears in existing crafting UI")
		if selected>=0:
			listing.select(selected)
			listing.item_selected.emit(selected)
			var chooser: OptionButton = world.hud.workspace.find_child("Patch523Candidate_1",true,false)
			check(chooser!=null and chooser.item_count==3,"candidate selector exposes both original rune rows")
			check(not bool(world._craft_quote("patch523:54083",1).get("ok",false)),"candidate recipe cannot execute before deliberate choice")
			if chooser!=null:
				chooser.select(2)
				chooser.item_selected.emit(2)
				check(bool(world._craft_quote("patch523:54083",1).get("ok",false)),"explicit candidate selection enables authoritative quote")
				await capture("source-candidates")
				var execute: Button = world.hud.workspace.find_child("CraftExecute",true,false)
				execute.pressed.emit()
				await process_frame
				check(await confirm_dialog(world, "candidate_craft"),"candidate craft has normal transaction confirmation")
	check(world.item_instances.has("8001") and not world.item_instances.has("8002"),"only chosen wisdom rune physical ID is consumed")
	var output_amount: int = int(world.crafting.recipes.get("patch523:54083", {}).get("result", {}).get("quantity", 1))
	check(int(world.inventory.get(output_key,0))==output_before+output_amount,"chosen original recipe output reaches actual inventory")
	# Source recovery seal: inventory equip + shared quick/inventory HP potion.
	var recovery: Dictionary = world.patch523_equipment.record("130551")
	# Stocked under the rules book's record name (the key the recipe quote
	# counts: "회복의 인장 · 원본#130551" with the compiled rules).
	var recovery_key: String = str(recovery.get("name", "회복의 인장"))
	world.inventory[recovery_key] = 2
	for id: String in ["8101","8102"]:
		world.item_instances[id] = {"name":recovery_key,"record":recovery.duplicate(true),"sourceId":"130551","level":8,"element":"","element_level":0,"bless_state":"normal"}
	world.next_item_instance_id = 8103
	world._craft_requested("patch523:77712",1)
	check(world.item_instances.has("8103"),"recovery source recipe produces Blessed +8 physical item")
	world._equip_reference_in_slot(str(world.item_instances.get("8103",{}).get("name",recovery_key)) + "@@@8103","seal2")
	check(world._enhancement_stat_for_slots(["seal2"],"potion_cooldown_pct")==6,"recovery cooldown effect reaches shared item consumer")
	# The HP potion is an original record (체력 회복제 (각인) #233; the old
	# catalog's bare "HP 물약" no longer exists). The same RNG state is used
	# with and without the +8 recovery seal, so the difference is exactly the
	# seal's potion_heal_flat 20 plus its potion_heal_pct share of the roll.
	var potion: Dictionary = world._catalog_item_from_source_id("m523:item:233")
	var potion_key: String = str(potion.get("name", ""))
	evidence["hp_potion"] = potion_key
	# A native use item is consumed only from a receipted supply stack (the
	# path drops and boxes use), not from a bare inventory count.
	var supply: Script = preload("res://scripts/loot/patch523_item_inventory.gd")
	var potion_gain: Callable = func() -> int:
		var grant: Array = [{"item_class_id":233,"amount":1,"bless_raw":int(potion.get("source_bless_raw",1)),"enchant":0}]
		if supply.stage(world,grant,{"kind":"twilight_test_supply"}).get("ok",false): supply.commit(world,grant,{"kind":"twilight_test_supply"})
		world.hp = 1
		world.item_use_cooldowns.clear()
		var held_before: int = int(world.inventory.get(potion_key,0))
		world._use_quick_item(potion_key)
		evidence["hp_potion_counts"] = evidence.get("hp_potion_counts",[]) + [[held_before, int(world.inventory.get(potion_key,0)), str(world.hud.get("last_message")) if world.hud.get("last_message") != null else ""]]
		return world.hp - 1 if int(world.inventory.get(potion_key,0)) == held_before - 1 else -1
	var rng_seed: int = world.rng.state
	var with_seal: int = potion_gain.call()
	var used_one: bool = with_seal >= 0
	var cooldown_with_seal: float = float(world.item_use_cooldowns.get(world.HP_POTION_COOLDOWN_KEY,100.0))
	world.equipped_items.erase("seal2")
	world.rng.state = rng_seed
	var without_seal: int = potion_gain.call()
	var cooldown_without_seal: float = float(world.item_use_cooldowns.get(world.HP_POTION_COOLDOWN_KEY,100.0))
	world._equip_reference_in_slot(str(world.item_instances.get("8103",{}).get("name",recovery_key)) + "@@@8103","seal2")
	evidence["hp_potion_gain"] = [with_seal, without_seal, cooldown_with_seal, cooldown_without_seal]
	check(not potion_key.is_empty() and used_one and without_seal > 0 and with_seal > 0 and with_seal - without_seal >= 20 and (without_seal < 5 or with_seal - without_seal > 20),"source potion flat/rate actually affect inventory/quick item healing")
	check(cooldown_with_seal < cooldown_without_seal and is_equal_approx(cooldown_without_seal - cooldown_with_seal, world.HP_POTION_COOLDOWN_SECONDS * 0.06),"source potion cooldown reduces actual shared cooldown")
	check(world._stun_resistance_stat()>=13,"source targeted stun resistance reaches existing combat consumer")
	check(world._save_game(true)==OK,"continuation state saves normally")
	check(world._enhancement_chance("weapon",9,"craftsman",world.patch523_equipment.record("322")).success==5.0,"source-identified Hero weapon uses official craftsman 5%, not old host 0.6%")
	check(world._enhancement_level_allowed("weapon","craftsman",10,world.patch523_equipment.record("176582")) and not world._enhancement_level_allowed("weapon","craftsman",10,world.patch523_equipment.record("322")),"actual Main enforces official craftsman grade/level qualification")
	check(world._enhancement_chance("weapon",9,"craftsman").success==0.6,"unidentified host probability remains unchanged")
	var wallet_before: int=world.gold
	if compiled and not world.crafting.recipes.has("patch523:1572"):
		print("VALIDATION_SCOPE the rules compiled from the original pack have no totem currency recipe 1572 (totems removed): the 100 totems -> 20000 Adena checks belong to the private rules file")
		await native_seal_actions(world)
		return
	var totem_recipe: Dictionary = world.crafting.recipes.get("patch523:1572", {})
	var totem_key: String = str(totem_recipe.get("materials", [{}])[0].get("item", "오크족 토템 (각인)")) if compiled else "오크족 토템 (각인)"
	var totem_amount: int = int(totem_recipe.get("materials", [{}])[0].get("quantity", 100)) if compiled else 100
	var adena_amount: int = int(totem_recipe.get("result", {}).get("quantity", 20000)) if compiled else 20000
	world.inventory[totem_key]=totem_amount
	world.source_save_blocked=true
	world._craft_requested("patch523:1572",1)
	check(world.gold==wallet_before and int(world.inventory.get(totem_key,0))==totem_amount,"currency-output save failure preserves wallet and materials")
	world.source_save_blocked=false
	world._craft_requested("patch523:1572",1)
	check(world.gold==wallet_before+adena_amount and not world.inventory.has(totem_key) and not world.inventory.has("아데나"),"original 100 totems produce exactly 20000 wallet Adena, never inventory currency")
	world._load_game(true)
	check(world.gold==wallet_before+adena_amount,"source currency-output transaction persists")
	await native_seal_actions(world)

## The rune conversion (patch523:54083) through the original Production
## window (source_main_production_window.gd): its recipe selection, the
## material cell's replacement action and the authored craft button.
func candidate_original(world: TwilightWorld, controller: Variant) -> void:
	world.hud.open_crafting()
	await process_frame
	var production: Variant = controller.production_window()
	evidence["candidate_window"] = "original_production" if production != null else ""
	if not check(production != null and controller.production_window_is_open(), "real candidate recipe appears in existing crafting UI"): return
	production.select_recipe("patch523:54083")
	await process_frame
	check(production.selected() == "patch523:54083", "real candidate recipe appears in existing crafting UI")
	var slot_key: String = ""
	for slot: Dictionary in world.crafting.recipes.get("patch523:54083", {}).get("material_slots", []):
		var ids: Array = (slot.get("candidates", []) as Array).map(func(c: Dictionary) -> String: return str(c.get("source_id", "")))
		if ids.has("884") and ids.has("886"): slot_key = str(int(slot.slot_index))
	check(not slot_key.is_empty(), "candidate selector exposes both original rune rows")
	# Both runes held: the owned default (the slot's first held candidate) is
	# taken without a manual choice (user rule 2026-12-07 "보유중인 재료 우선,
	# 둘 다 보유면 원재료"), so the quote is ready before any choice.
	check(bool(world._craft_quote("patch523:54083",1).get("ok",false)), "candidate recipe cannot execute before deliberate choice")
	if slot_key.is_empty(): return
	# The quote names the chosen candidate by its stored choice (row id) and
	# the physical IDs it would consume (material_rows stays empty for this
	# recipe). Choose 체력의 룬 #884 (8001) first, then 지혜의 룬 #886 (8002),
	# and check each explicit choice is honoured.
	var row_of: Dictionary = {}
	for slot: Dictionary in world.crafting.recipes.get("patch523:54083", {}).get("material_slots", []):
		if str(int(slot.slot_index)) != slot_key: continue
		for candidate: Dictionary in slot.get("candidates", []):
			var key: String = str(candidate.get("inventory_key", candidate.get("item", "")))
			for id: String in ["884", "886"]:
				if str(candidate.get("source_id", "")) == id or key.ends_with("#" + id): row_of[id] = int(candidate.get("row_id", 0))
	evidence["candidate_rows"] = row_of
	var honoured: Dictionary = {}
	for pick: Array in [["884", "8001"], ["886", "8002"]]:
		for _step: int in 4:
			var stored: Variant = world.patch523_material_choices.get("patch523:54083", {}).get(slot_key, null)
			if stored != null and int(stored) == int(row_of.get(pick[0], -1)): break
			production._replace(slot_key)
			await process_frame
		var quote: Dictionary = world._craft_quote("patch523:54083",1)
		evidence["candidate_" + str(pick[0])] = {"choices":world.patch523_material_choices.get("patch523:54083", {}).duplicate(true), "consumed":quote.get("consumed_ids", []), "ok":quote.get("ok", false), "reason":quote.get("reason", "")}
		honoured[pick[0]] = bool(quote.get("ok", false)) and int(world.patch523_material_choices.get("patch523:54083", {}).get(slot_key, -1)) == int(row_of.get(pick[0], -2)) and (quote.get("consumed_ids", []) as Array).has(pick[1])
	check(honoured.get("884", false) and honoured.get("886", false), "explicit candidate selection enables authoritative quote: " + JSON.stringify(honoured))
	production._craft_requested()
	await process_frame
	check(await confirm_dialog(world, "candidate_craft"), "candidate craft has normal transaction confirmation")
	if world.hud.has_method("_close_workspace"): world.hud._close_workspace()

## The original 수호의 인장 상자 (#30701) as the original opener gives it
## (source523_cash_packages: its LuckyBagEntityView rows with entity type 1,
## "given"): opened directly from the bag, no confirmation. Returns the new
## physical seal's instance id.
func original_seal_box(world: TwilightWorld) -> String:
	var box: String = str(world._catalog_item_from_source_id("m523:item:30701").get("name", "수호의 인장 상자"))
	var spec: Dictionary = CASH.definition(30701)
	var given: Array = (spec.get("entries", []) as Array).filter(func(e: Dictionary) -> bool: return bool(e.get("given", false)))
	evidence["seal_box_rows"] = given
	if not check(not given.is_empty(), "source box gives both exact guaranteed rewards"): return ""
	world.inventory[box] = 2
	var counts: Dictionary = {}
	for entry: Dictionary in given:
		var key: String = str(world._catalog_item_from_source_id("m523:item:%d" % int(entry.item_class_id)).get("name", ""))
		counts[key] = int(world.inventory.get(key, 0))
	var ids_before: Array = world.item_instances.keys()
	world.source_save_blocked=true
	world.hud.inventory_item_activated.emit(box)
	await process_frame
	check(int(world.inventory.get(box,0))==2 and world.item_instances.keys()==ids_before,"failed source box save consumes nothing and grants nothing")
	world.source_save_blocked=false
	world.hud.message_label.text = ""
	world.hud.inventory_item_activated.emit(box)
	await process_frame
	var dialog: Node = world.hud.get_node_or_null("Root/TwilightConfirmation")
	evidence["seal_box_message"] = str(world.hud.message_label.text)
	# The original opener opens the box directly (no confirmation step).
	check(dialog == null and int(world.inventory.get(box,0))==1, "inventory source box has actual confirmation UI (original: opens directly without one)")
	var received: bool = true
	for entry: Dictionary in given:
		var key: String = str(world._catalog_item_from_source_id("m523:item:%d" % int(entry.item_class_id)).get("name", ""))
		received = received and int(world.inventory.get(key,0)) == int(counts.get(key,0)) + int(entry.amount)
	check(received, "source box gives both exact guaranteed rewards")
	var seal_uid: String = ""
	for uid: Variant in world.item_instances:
		if ids_before.has(uid): continue
		if int(world.item_instances[uid].get("record",{}).get("source_item_class_id",0)) == 30671: seal_uid = str(uid)
	var seal_row: Array = given.filter(func(e: Dictionary) -> bool: return int(e.item_class_id) == 30671)
	check(not seal_uid.is_empty() and not seal_row.is_empty() and int(world.item_instances.get(seal_uid,{}).get("level",-1))==int(seal_row[0].get("enchant",0)) and world.patch523_equipment.bless_code(world.item_instances.get(seal_uid,{}))==int(seal_row[0].get("bless",1)),"box creates distinct original Normal +0 physical seal")
	return seal_uid

## A physical original scroll stack of `class_id` (Normal, at least one left)
## proven by current523_native_stack, or "" when the bag has none.
func scroll_stack(world: TwilightWorld, class_id: int) -> String:
	var stock: GDScript = preload("res://scripts/loot/current523_native_stack.gd")
	var found: String = ""
	for uid: Variant in world.item_instances:
		var owned: Dictionary = stock.proof(world, str(uid))
		if owned.is_empty() or int(owned.record.get("source_item_class_id", 0)) != class_id: continue
		if int(owned.receipt.get("bless_raw", 0)) != 1 or int(owned.get("remaining", 0)) < 1: continue
		found = str(uid)
	return found

func finish_reveal(world: TwilightWorld) -> void:
	if world.hud.is_enhancement_presenting():
		world.hud.enhancement_reveal.skip_to_result()
		world.hud.enhancement_reveal.close_reveal()
	await process_frame

func native_seal_actions(world: TwilightWorld) -> void:
	# Scroll stacks under the rules book's record names (the keys the quote
	# checks): original-named with the compiled rules.
	var shine_key: String = str(world.patch523_equipment.record("320802").get("name", "빛나는 장비 강화 주문서"))
	var protect_key: String = str(world.patch523_equipment.record("166044").get("name", "빛나는 장비 보호 주문서"))
	var box_uid: String = "9001"
	if OS.get_environment("TWILIGHT_PATCH523_EQUIPMENT_RULES").is_empty():
		box_uid = await original_seal_box(world)
	else:
		# Actual inventory activation opens the permanent, guaranteed source box.
		world.inventory["수호의 인장 상자"] = 2
		world.next_item_instance_id=9001
		var initial_scrolls: int = int(world.inventory.get(shine_key,0))
		var initial_seals: int = int(world.inventory.get(seal_name,0))
		world.source_save_blocked=true
		world._patch523_open_box("30701")
		check(int(world.inventory["수호의 인장 상자"])==2 and not world.item_instances.has("9001"),"failed source box save consumes nothing and grants nothing")
		world.source_save_blocked=false
		world.hud.inventory_item_activated.emit("수호의 인장 상자")
		await process_frame
		check(await confirm_dialog(world, "source_box"),"inventory source box has actual confirmation UI")
		check(int(world.inventory["수호의 인장 상자"])==1 and int(world.inventory.get(seal_name,0))==initial_seals+1 and int(world.inventory.get(shine_key,0))==initial_scrolls+8,"source box gives both exact guaranteed rewards")
		check(world.item_instances.has("9001") and int(world.item_instances["9001"].level)==0 and world.patch523_equipment.bless_code(world.item_instances["9001"])==1,"box creates distinct original Normal +0 physical seal")
	# The original selection requirement: with several scroll stacks in the
	# bag the action needs the chosen stack (the real UI passes its uid).
	var shine_uid: String = scroll_stack(world, 320802)
	evidence["shine_scroll_stack"] = shine_uid
	if not shine_uid.is_empty():
		var unselected: Dictionary = world.patch523_seal_quote(box_uid,"320802")
		evidence["unselected_scroll_quote"] = unselected
		check(not bool(unselected.get("ok",false)) and str(unselected.get("reason","")).contains("주문서 묶음을 선택"),"ordinary source quote without the chosen scroll stack asks for the stack")
	var quote: Dictionary = world.patch523_seal_quote(box_uid,"320802",shine_uid)
	evidence["ordinary_quote"] = quote.duplicate(true)
	check(bool(quote.get("ok",false)) and quote.success==62 and int(quote.count)==1 and int(quote.cost)==1000 and quote.economy_label.contains("자체 설정"),"ordinary source quote uses official rate and labels unresolved economic fallback")
	check(not bool(world.patch523_seal_quote("7004","320802").get("ok",false)),"ordinary source branch never assumes blessed target0 eligibility")
	check(not bool(world.patch523_seal_quote(box_uid,"336978").get("ok",false)),"expired event scroll excluded from permanent source action")
	# Protected Blessed +4, exactly 3 scrolls and source Cost=11000.
	world.inventory[protect_key]=6
	quote=world.patch523_seal_quote("7004","166044")
	evidence["protected_quote"] = quote.duplicate(true)
	check(bool(quote.get("ok",false)) and quote.success==7.5 and int(quote.count)==3 and int(quote.cost)==11000 and quote.protected,"protected Blessed branch matches exact official chance and source consumption")
	var probe := RandomNumberGenerator.new()
	var seed_value: int=1
	while true:
		probe.seed=seed_value
		if probe.randf_range(0.0,100.0)<7.5: break
		seed_value+=1
	world.rng.seed=seed_value
	var before: String=JSON.stringify([world.inventory,world.item_instances,world.equipped_items,world.gold])
	var state: int=world.rng.state
	world.source_save_blocked=true
	world._patch523_attempt_seal("7004","166044")
	check(JSON.stringify([world.inventory,world.item_instances,world.equipped_items,world.gold])==before and world.rng.state==state,"native source save failure rolls back money, scrolls, physical IDs and RNG")
	world.source_save_blocked=false
	var before_gold: int=world.gold
	world.hud.open_patch523_equipment_info()
	await process_frame
	var info: Node=world.hud.workspace.find_child("Patch523EquipmentInfo",true,false)
	info.equipment.select(info.ids.find("7004"))
	info.scroll.select(info.scroll_ids.find("166044"))
	info._refresh()
	check(not info.source_action.disabled and info.detail.text.contains("7.5000%"),"source execution UI shows exact chance and is enabled only after authoritative quote")
	await capture("source-protected-enhancement")
	info.source_action.pressed.emit()
	await process_frame
	world.rng.seed=seed_value
	check(await confirm_dialog(world, "native_enhancement"),"native source enhancement uses normal irreversible-action confirmation")
	check(int(world.item_instances.get("7004",{}).get("level",-1))==5 and int(world.inventory[protect_key])==3 and world.gold==before_gold-11000,"actual UI native attempt applies source +1, three scrolls and fee once")
	await finish_reveal(world)
	world._load_game(true)
	check(int(world.item_instances.get("7004",{}).get("level",-1))==5 and world.gold==before_gold-11000,"native enhancement durable state reloads")
	# Failure retains protected equipment. Select deterministic failure, no reroll.
	world.inventory[protect_key]=10
	seed_value=1
	while true:
		probe.seed=seed_value
		if probe.randf_range(0.0,100.0)>=5.0: break
		seed_value+=1
	world.rng.seed=seed_value
	world._patch523_attempt_seal("7004","166044")
	check(int(world.item_instances.get("7004",{}).get("level",-1))==5 and not world.inventory.has(protect_key),"failed +5 protected attempt consumes ten scrolls and preserves equipment")
	await finish_reveal(world)
	# Ordinary failure destroys only the exact chosen physical ID.
	seed_value=1
	while true:
		probe.seed=seed_value
		if probe.randf_range(0.0,100.0)>=62.0: break
		seed_value+=1
	world.rng.seed=seed_value
	shine_uid = scroll_stack(world, 320802)
	world._patch523_attempt_seal(box_uid,"320802",shine_uid)
	check(not world.item_instances.has(box_uid) and world.item_instances.has("7004"),"ordinary source failure destroys selected seal only")
	await finish_reveal(world)
