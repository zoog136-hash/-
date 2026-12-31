extends SceneTree
## User list 2026-11-21 #1/#5/#6: 스킬 계열 전환, 불멸·파멸 가호 and 혈맹 문장 are
## TWILIGHT screens without an original client menu. They leave the player's
## screens: no 전체 메뉴 tile, _navigate ignores them, and their other entries
## (TWILIGHT 스킬 browser button, original Skill_All 속성 변경 / 디버프,
## 장비 정보 가호 제작, 원본 혈맹 정보 Btn_Set, TWILIGHT 혈맹 panel button) are
## hidden. Their saved state (protection523 etc.) is untouched.
const PROTECTION = preload("res://scripts/protection/protection523_runtime.gd")
var checks: int = 0
var failures: Array[String] = []
var original_menu: bool = false
var original_protection_source: bool = false

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RETIRED_MENU_SECTIONS_FAIL: " + label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var hud_script: Script = load("res://scripts/ui/renewal_hud.gd")
	var retired: Array = hud_script.get_script_constant_map().get("RETIRED_SECTIONS", [])
	check(retired.has("spell_groups") and retired.has("protection523") and retired.has("clan_emblem523") and retired.has("아이템") and retired.size() == 4, "the four retired sections (2026-12-05: 아이템 도감): " + str(retired))
	var hud: String = FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	await check_live_menu(retired)
	check(hud.contains("\tif section in RETIRED_SECTIONS:\n\t\treturn"), "_navigate ignores a retired section")
	var skill: Script = load("res://scripts/ui/original_ui/source_main_skill_window.gd")
	# User decision 2026-12-11 ("원본처럼"): the 요정's original 속성 변경 is back;
	# 디버프 (마법사) is back too (2026-12-31); the 전체 메뉴 tile stays retired.
	check(skill.get_script_constant_map().get("GROUP_CONVERSION_JOBS", []) == ["요정", "마법사", "투사"], "original 속성 변경 for the 요정, 디버프 for the 마법사")
	check(not FileAccess.get_file_as_string("res://scripts/ui/renewal_skills.gd").contains("OpenSpellGroupConversion"), "the TWILIGHT skill browser has no 계열 전환 button")
	check(load("res://scripts/ui/patch523_equipment_info.gd").get_script_constant_map().get("PROTECTION_ENTRY_SHOWN", true) == false, "no 가호 제작 entry")
	check(FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_clan_window.gd").contains("spec[p+\"Nd_Symbol/Btn_Set\"]={\"visible\":false"), "원본 혈맹 정보 hides the mark set button")
	check(not FileAccess.get_file_as_string("res://scripts/clan523/clan523_panel.gd").contains("Clan523Emblem"), "the TWILIGHT 혈맹 panel has no 문장 button")
	print("RETIRED_MENU_SECTIONS_RESULT " + JSON.stringify({"checks":checks,"failures":failures,
		"original_menu":original_menu,"original_protection_source":original_protection_source}))
	quit(0 if failures.is_empty() else 1)


func check_live_menu(retired: Array) -> void:
	root.size = Vector2i(2048,919)
	DisplayServer.window_set_size(root.size)
	var scene: PackedScene = load("res://Main.tscn")
	var world: Node = scene.instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000
	await process_frame
	await process_frame
	var hud: Node = world.hud
	hud.toggle_menu()
	for n: int in 5: await process_frame
	var grid: GridContainer = hud.workspace.find_child("MenuGrid",true,false) as GridContainer
	check(grid != null and grid.get_child_count() >= 35, "the actual original 전체 메뉴 grid is present")
	if grid != null and grid.get_child_count() >= 35:
		for id: String in retired:
			check(grid.get_node_or_null("MenuTile_"+id)==null, "retired tile is not instantiated: "+id)
		# Cell 7 (MainMenu_Pass) is a live tile since the 패스 window (user
		# decision 2026-12-10); cell 11 (row 3 column 2, MainMenu_Friend) is
		# still a reserved original cell without an owner here.
		var gap: Control = grid.get_child(11) as Control
		original_menu = hud.menu_original_shell.get("ok",false)
		check(gap != null and str(gap.name)=="OriginalMenuSpace_11" and not gap is Button
			and gap.mouse_filter==Control.MOUSE_FILTER_IGNORE and (gap.visible and gap.position.is_equal_approx(Vector2(70,134)) if original_menu else not gap.visible),
			"the unavailable cell is non-interactive in the original tray and never occupies screen space in fallback")
		var settings: Button = grid.get_node_or_null("MenuTile_settings") as Button
		check(settings != null and settings.get_index()==28, "the neighboring live menu structure keeps settings at the original index")
		if settings != null:
			var point: Vector2 = root.get_final_transform() * (settings.get_global_transform_with_canvas() * (settings.size*0.5))
			for pressed: bool in [true,false]:
				var event:=InputEventScreenTouch.new()
				event.index=0;event.pressed=pressed;event.position=point
				Input.parse_input_event(event)
				await process_frame
			await process_frame
			check(str(hud.active_section)=="settings", "a real touch still routes the original settings tile")
	var expected: Dictionary = check_protection_save(world)
	var path: String = world.save_path()
	world.queue_free()
	await process_frame
	if expected.is_empty(): return
	var reloaded: Node = scene.instantiate()
	root.add_child(reloaded)
	reloaded.set_process(false)
	reloaded.save_timer = -100000
	await process_frame
	check(reloaded.save_path()==path and not reloaded.protection523.save_blocked and same_protection(reloaded.protection523.state, expected),
		"a fresh Main restores the complete 가호 ledger from the successful save")
	reloaded.queue_free()
	await process_frame


func check_protection_save(world: Node) -> Dictionary:
	original_protection_source = world.protection523.source.get("source_sha256") == PROTECTION.Source.SOURCE_SHA
	var path: String = world.save_path()
	var temporary: String = path + ".tmp"
	if not check(not FileAccess.file_exists(path) and not DirAccess.dir_exists_absolute(path)
		and not FileAccess.file_exists(temporary) and not DirAccess.dir_exists_absolute(temporary), "protection test uses an isolated save path"):
		return {}
	var retained: Dictionary = PROTECTION.fresh()
	var item_id: int = PROTECTION.Source.IDS[0]
	retained.last_seen = world.protection523.now()
	var ends: int = int(retained.last_seen) + 3600
	retained.crafted["132033"] = 1
	retained.titles.append(1173)
	retained.active = {"item_id":item_id,"until":ends}
	retained.cooldowns[str(item_id)] = ends + 3600
	if not check(world.protection523.load_state({PROTECTION.SAVE_KEY:retained}), "the live owner accepts the existing blessing fixture"):
		return {}
	world.hud.save_now()
	if not check(same_protection(saved_protection(path), retained), "manual HUD save retains the crafted receipt, title, active blessing and cooldown"):
		return {}

	var writes: int = world.equipment_collections.save_writes
	world.background_save_enabled = true
	if not check(world._save_game(true,{},{},false,true)==OK and world.background_save_pending(), "normal autosave submits the protection snapshot"):
		return {}
	world.protection523.state.policy.same_group = "replace"
	world._finish_background_save(true)
	check(world.equipment_collections.save_writes==writes+1 and same_protection(saved_protection(path), retained),
		"the completed autosave isolates nested blessing data from subsequent live edits")
	world.protection523.state.policy.same_group = retained.policy.same_group

	var staged: Dictionary = retained.duplicate(true)
	staged.crafted["162988"] = 1
	staged.titles.append(1508)
	var previous: PackedByteArray = FileAccess.get_file_as_bytes(path)
	world.background_transactions_enabled = false
	if not check(DirAccess.make_dir_absolute(temporary)==OK, "force the real atomic save writer to fail opening its temporary file"):
		return {}
	var result: Error = world._save_game(true,{PROTECTION.SAVE_KEY:staged})
	DirAccess.remove_absolute(temporary)
	check(result!=OK and FileAccess.get_file_as_bytes(path)==previous and same_protection(world.protection523.state, retained),
		"a failed staged write preserves both previous bytes and live blessing progress")
	check(world._save_game(true,{PROTECTION.SAVE_KEY:staged})==OK and same_protection(saved_protection(path), staged),
		"retry persists the complete staged blessing ledger once")
	return staged


func saved_protection(path: String) -> Variant:
	if not FileAccess.file_exists(path): return null
	var payload: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return payload.get(PROTECTION.SAVE_KEY) if payload is Dictionary else null


func same_protection(actual: Variant, expected: Dictionary) -> bool:
	if not actual is Dictionary or not PROTECTION.validate(actual).is_empty() or int(actual.last_seen) < int(expected.last_seen):
		return false
	# The persisted monotonic clock may advance while the save is exercised.
	var comparable: Dictionary = expected.duplicate(false)
	comparable.last_seen = actual.last_seen
	return JSON.parse_string(JSON.stringify(actual)) == JSON.parse_string(JSON.stringify(comparable))
