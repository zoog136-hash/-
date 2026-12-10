extends SceneTree
## User 2026-12-10 "개발화면 다 정리해": on the phone (release export with the
## playtest feature, FLAGS.developer_ui() false) the developer tools are not
## built at all. This runs the actual Main with the release screens previewed
## and fails when any of them comes back:
## - the field HUD "보스 기술" inspector (patch523_npc_panel; the NPC spells
##   themselves keep running),
## - 설정's 몬스터 진단 block and its refresh button,
## - 설정's TWILIGHT rule foldouts (드랍, 복합 회복·스킬 전환, 원본 지역 권장
##   설정) and 고급/개발,
## - the "기존 TWILIGHT 외형" map look name (now "기본 외형"),
## - 수호성's "원본 UI551 자료 설치" installer.
## 메뉴 → 세이브 내보내기 stays (the user uses it). Developer builds keep every
## tool, which the second half checks. Everything under user:// is put back.
const QA := preload("res://tests/qa_class_selection.gd")
const FLAGS := preload("res://scripts/boot/build_flags.gd")
const NPC_PANEL := preload("res://scripts/ui/patch523_npc_panel.gd")
const SETTINGS := preload("res://scripts/ui/renewal_settings.gd")
const DEV_SECTIONS: Array[String] = ["drops","skills523","source_optimization","advanced"]
var checks: int = 0
var failures: Array[String] = []
var user_files: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("RELEASE_DEV_TOOLS_GATE_FAIL ", note)
	return ok

func frames(n: int = 2) -> void:
	for i: int in n: await process_frame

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
			var out := FileAccess.open(full,FileAccess.WRITE)
			if out != null: out.store_buffer(user_files[full]); out.close()

func named(node: Node, wanted: String) -> Node:
	return node.find_child(wanted, true, false)

func npc_panels(node: Node) -> int:
	var found: int = 1 if node.get_script() == NPC_PANEL else 0
	for child: Node in node.get_children(): found += npc_panels(child)
	return found

func items(option: OptionButton) -> Array:
	var out: Array = []
	for index: int in option.item_count: out.append(option.get_item_text(index))
	return out

## 설정's TWILIGHT panel (세부 설정) as the given build shows it.
func settings_panel(hud: Node) -> Node:
	var panel: VBoxContainer = SETTINGS.new()
	root.add_child(panel)
	panel.configure(hud)
	await frames(2)
	return panel

## The dungeon fallback screen over every family, as release shows it.
func dungeon_view_release(hud: Node) -> void:
	var view = load("res://scripts/dungeons/source_dungeon_view.gd").new()
	root.add_child(view)
	view.configure(hud.get_parent(), 0, true)
	await frames(2)
	check(named(view, "DungeonLoadPack") == null, "던전: no dungeon data installer")
	var seen: Array[String] = []
	for index: int in view.FAMILIES.size():
		if view.family.get_item_text(index).is_empty(): continue
		view.family.select(index)
		view._refresh()
		await frames(1)
		for node: Node in view.find_children("*", "", true, false):
			var shown: String = ""
			if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree(): continue
			if node is Label or node is Button or node is RichTextLabel: shown = str(node.get("text"))
			if shown.contains("TWILIGHT") or shown.contains("자체"): seen.append("%s:%s" % [view.family.get_item_text(index), shown.left(60)])
	check(seen.is_empty(), "던전: no TWILIGHT 자체 control or text in release " + str(seen.slice(0, 6)))
	check(not view.local_toggle.is_visible_in_tree() and not view.play_buttons.settings.visible, "던전: the 현재 지역 도전 switch and 자체 실행 설정 are hidden")
	view.queue_free()
	await frames(1)
	# Developer builds keep them.
	FLAGS.release_screens_preview = false
	var dev = load("res://scripts/dungeons/source_dungeon_view.gd").new()
	root.add_child(dev)
	dev.configure(hud.get_parent(), 0, true)
	await frames(2)
	check(named(dev, "DungeonLoadPack") != null and dev.local_toggle.get_parent().visible and dev.play_buttons.settings.visible, "던전: developer builds keep the dungeon tools")
	dev.queue_free()
	await frames(1)
	FLAGS.release_screens_preview = true

func run() -> void:
	snapshot_user("user://")
	FLAGS.release_screens_preview = true
	check(not FLAGS.developer_ui(), "the release preview turns the developer tools off")
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	check(QA.enter_game(world, "기사"), "actual Main entry")
	await frames(10)
	var hud: Node = world.hud
	check(npc_panels(root) == 0 and named(root, "BossSkillsButton") == null, "the field HUD has no 보스 기술 inspector")
	check(world.get("patch523_npc_spells") != null, "the boss NPC spells still run without the inspector")
	# 설정 → 세부 설정 through the HUD, then the panel itself.
	hud.open_settings_info(false, false)
	await frames(3)
	var shown: Node = hud.workspace
	check(named(shown, "MonsterDiagnostics") == null and named(shown, "RefreshMonsterDiagnostics") == null, "설정 has no 몬스터 진단")
	for id: String in DEV_SECTIONS:
		check(named(shown, "SettingsSection_" + id) == null, "설정 has no developer foldout " + id)
	check(named(shown, "MasterVolume") != null and named(shown, "CombatLogToggle") != null, "the player's settings stay")
	var look: OptionButton = named(shown, "MapVisualMode") as OptionButton
	if check(look != null, "the map look choice stays"):
		check(items(look) == ["기본 외형", "클래식 판타지 외형"], "the map looks have player names " + str(items(look)))
	if hud.has_method("_close_workspace"): hud._close_workspace()
	var release_panel: Node = await settings_panel(hud)
	check(release_panel.lazy_sections.is_empty(), "the release 세부 설정 registers no developer foldout " + str(release_panel.lazy_sections.keys()))
	release_panel.queue_free()
	# 수호성: no original media installer button.
	if hud.has_method("open_growth"):
		hud.open_growth("guardians")
		await frames(4)
		check(named(root, "GuardianInstallOriginalMedia") == null, "수호성 shows no 원본 UI551 자료 설치 button")
		if hud.has_method("_close_workspace"): hud._close_workspace()
	# 던전 (SourceDungeonView, 총괄 option a): the hidden owner of the original
	# dungeon windows and the fallback screen keep no TWILIGHT-only control or
	# explanation in release; saved settings and runs are untouched.
	await dungeon_view_release(hud)
	# 자동 정비 (2026-12-10): no 523 rule ZIP installer, no TWILIGHT rule wording.
	for mode: String in ["deposit", "sell"]:
		hud.open_inventory_automation_settings(mode)
		await frames(3)
		var screen: Node = hud.workspace
		check(named(screen, "Inventory523Install") == null, "자동 정비 %s: no 523 rule ZIP installer" % mode)
		var category: Variant = named(screen, "InventoryEquipmentCategory")
		check(category is Button and not str(category.text).contains("TWILIGHT") and not str(category.text).contains("자체"), "자동 정비 %s: the category button has player wording" % mode)
		var words: Array[String] = []
		for node: Node in screen.find_children("*", "Label", true, false):
			if str(node.get("text")).contains("TWILIGHT") or str(node.get("text")).contains("추정"): words.append(str(node.get("text")).left(50))
		check(words.is_empty(), "자동 정비 %s: no TWILIGHT rule notes %s" % [mode, str(words)])
		if hud.has_method("_close_workspace"): hud._close_workspace()
	# 메뉴 → 세이브 내보내기 stays for the player.
	check(hud.has_method("export_save_copy"), "세이브 내보내기 stays")
	var hud_source: String = FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(hud_source.contains("[\"save_export\",\"세이브 내보내기\"]"), "the menu still lists 세이브 내보내기")
	# Developer builds keep every tool.
	FLAGS.release_screens_preview = false
	var dev_panel: Node = await settings_panel(hud)
	check(named(dev_panel, "MonsterDiagnostics") != null and named(dev_panel, "RefreshMonsterDiagnostics") != null, "developer builds keep 몬스터 진단")
	for id: String in DEV_SECTIONS:
		check(dev_panel.lazy_sections.has(id), "developer builds keep the foldout " + id)
	dev_panel.queue_free()
	var world_source: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	check(world_source.contains("if patch523_npc_spells.configure(self) and preload(\"res://scripts/boot/build_flags.gd\").developer_ui():"), "Main adds the 보스 기술 inspector in developer builds only")
	world.queue_free()
	await frames(2)
	restore_user("user://")
	print("RELEASE_DEV_TOOLS_GATE_RESULT ", JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
