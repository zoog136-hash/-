extends SceneTree
## Audit 2026-12-10 (docs/audit/ORIGINAL_GAP_AUDIT_20261210.md) A1: the 제작
## window's 장비 / 기타 tabs listed recipes by four TWILIGHT categories taken
## from the result's slot (물약 never had a recipe) and listed Event / Limited
## / Server / Forge crafts again under 장비 / 기타. The original ItemCraftView
## Main / Sub / Sub2 categories were not used.
## Without the pinned 523 archive: the rule for recipes without a view row.
## With it, on actual Main:
##  - 장비 / 기타 list exactly the recipes of MainCategoryID 1 / 21,
##  - their category list is 전체 + the ItemCraftSubCategory rows of the tab
##    in SortOrder with their DescID texts,
##  - a category lists its recipes and shows its Sub2 groups right below it
##    (SortOrder); a Sub2 group lists only its recipes,
##  - 기타's 22 category rows are mounted a screen at a time,
##  - a focused recipe of no tab (ElixirCraft, MainCategoryID 0) opens on it,
##  - the 대장간 window's 제작 tab lists the Forge (MainCategoryID 68) crafts in
##    that window and shows the materials of the chosen one.
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const WINDOW = preload("res://scripts/ui/original_ui/source_main_production_window.gd")
const TABS = preload("res://scripts/crafting/craft_tabs523.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const ELIXIR = preload("res://scripts/ui/original_ui/source_main_half_elixir_window.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("CRAFT_ORIGINAL_CATEGORIES523_FAIL: ", label)
	return condition

func _initialize() -> void: call_deferred("run")

func frames(count: int = 3) -> void:
	for frame: int in count: await process_frame

func rules() -> void:
	check(WINDOW.TAB_MAIN_CATEGORY == {"equip":1, "other":21}, "장비 / 기타 are ItemCraftMainCategory 1 (Equipment) / 21 (Other)")
	var registry: Dictionary = {"local:a":{"category":"무기"}, "local:b":{"category":"재료"}}
	check(WINDOW._category_key(registry, {}, "local:a") == "무기" and WINDOW._category_key(registry, {"x":[1, 11, 0]}, "x") == "sub:11", "a recipe without a view row keeps its TWILIGHT category")

## Recipe ids of a main category, straight from ItemCraftView.
func expected_main(world: Node, main: int) -> Array:
	var ids: Array = []
	for id: String in world.crafting.recipes:
		var craft: Variant = (world.crafting.recipes[id] as Dictionary).get("source_craft_id")
		if not (craft is int or craft is float): continue
		var views: Array = ROWS.related("ItemCraftView", "ItemCraftID", int(craft))
		if not views.is_empty() and int(views[0].MainCategoryID) == main: ids.append(id)
	ids.sort()
	return ids

func sorted(ids: Array) -> Array:
	var copy: Array = ids.duplicate()
	copy.sort()
	return copy

func runtime() -> void:
	root.size = Vector2i(2048, 919)
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	if not check(QA.enter_game(world), "actual Main new character (기사)"): return
	await frames(10)
	var controller: Object = world.hud.original_main_ui_controller
	if not check(controller != null and controller.try_open_production_window(world).get("handled", false), "the original 제작 window opens"): return
	var window: RefCounted = controller.production_window()
	window._ready_first = false
	# 장비 / 기타 = MainCategoryID 1 / 21, nothing else.
	for pair: Array in [["equip", 1], ["other", 21]]:
		window._set_tab(pair[0])
		await frames(2)
		var listed: Array = sorted(window._recipes(world, false))
		var want: Array = expected_main(world, pair[1])
		evidence[pair[0]] = [listed.size(), want.size()]
		check(listed == want and listed.size() > 100, "%s lists exactly the MainCategoryID %d recipes (%d)" % [pair[0], pair[1], want.size()])
	var forge_or_event: Array = []
	for main: int in [0, 31, 41, 51, 68]: forge_or_event.append_array(expected_main(world, main))
	window._set_tab("equip")
	var equip: Array = window._recipes(world, false)
	window._set_tab("other")
	var other: Array = window._recipes(world, false)
	var doubled: int = 0
	for id: String in forge_or_event: if equip.has(id) or other.has(id): doubled += 1
	check(forge_or_event.size() > 100 and doubled == 0, "event / limited / server / forge / elixir recipes are not listed again under 장비 / 기타 (%d)" % forge_or_event.size())
	# Category list: 전체 + SubCategory rows (SortOrder, DescID text).
	window._set_tab("equip")
	await frames(2)
	var titles: Array = []
	for category: Array in window._categories(world): titles.append(category[1])
	evidence["equip_categories"] = titles
	check(titles == ["전체", "무기", "방어구", "티셔츠/견갑", "악세서리"], "장비 categories are the original sub categories: " + str(titles))
	window._set_category("sub:1")
	await frames(2)
	var weapons: Array = window._recipes(world, false)
	var groups: Array = window._sub2_groups(world)
	var group_titles: Array = []
	for group: Array in groups: group_titles.append(group[1])
	evidence["weapon_groups"] = group_titles
	var only_weapons: bool = true
	var views: Dictionary = TABS.view_categories(world.crafting.recipes)
	for id: String in weapons: if int(views[id][1]) != 1: only_weapons = false
	check(only_weapons and weapons.size() > 50, "무기 lists only SubCategory 1 recipes (%d)" % weapons.size())
	check(group_titles.size() >= 10 and group_titles[0] == "한손검" and group_titles[1] == "양손검", "무기 shows its Sub2 groups in SortOrder: " + str(group_titles))
	var rows: Array = window._sort_rows(world)
	check(rows.size() == 5 + groups.size(), "the Sub2 groups sit right below 무기 in the category list (%d rows)" % rows.size())
	window._set_sub2(int(groups[0][0]))
	await frames(2)
	var swords: Array = window._recipes(world, false)
	var only_swords: bool = not swords.is_empty()
	for id: String in swords: if int(views[id][2]) != int(groups[0][0]): only_swords = false
	evidence["one_handed"] = swords.size()
	check(only_swords, "한손검 lists only its Sub2 recipes (%d)" % swords.size())
	# 기타: 22 categories, mounted a screen at a time.
	window._set_tab("other")
	await frames(2)
	var other_rows: int = window._categories(world).size()
	var mounted: int = (window._windows.get("sort", {}).get("mounted", {}) as Dictionary).size()
	evidence["other_categories"] = [other_rows, mounted]
	check(other_rows > 10 and mounted < other_rows and mounted <= 8, "기타's %d category rows are mounted a screen at a time (%d)" % [other_rows, mounted])
	# A drag on the list (its own input: clamps, then remounts the window).
	var scroller: WINDOW.ListScroll = window._scrolls.sort
	var down := InputEventScreenTouch.new(); down.pressed = true
	scroller.input(down)
	var drag := InputEventScreenDrag.new(); drag.relative = Vector2(0, -5000)
	scroller.input(drag)
	var last_mounted: bool = (window._windows.sort.mounted as Dictionary).has(other_rows - 1)
	check(last_mounted, "scrolling to the end mounts the last category row")
	# An ElixirCraft recipe (MainCategoryID 0) is focused although no tab lists it.
	var elixirs: Array[String] = ELIXIR.elixir_recipe_ids(world)
	if check(not elixirs.is_empty(), "the world owns the ElixirCraft recipes"):
		var focused: Dictionary = window.select_recipe(elixirs[0])
		check(focused.get("ok", false) and window.selected() == elixirs[0] and window.tab() == "other", "select_recipe focuses an elixir recipe in 기타")
		window._set_tab("equip")
		check(not window._recipes(world, false).has(elixirs[0]), "the pinned elixir recipe leaves with the tab change")
	# 대장간: the forge window's 제작 tab lists exactly the 33 Forge crafts.
	window.close()
	world.hud.open_forge()
	await frames(4)
	var forge: RefCounted = controller.feature_window("forge") if controller.has_method("feature_window") else null
	if check(forge != null and controller.feature_window_is_open("forge"), "the original 대장간 window opens"):
		var routed: Dictionary = forge._craft_missing()
		await frames(4)
		var forge_list: Array = sorted(forge.recipes())
		var want_forge: Array = expected_main(world, 68)
		evidence["forge"] = [forge_list.size(), want_forge.size()]
		check(routed.get("ok", false) and forge.is_open() and forge.crafts_in_place() and not controller.production_window_is_open() and forge_list == want_forge and want_forge.size() > 0, "대장간 제작 lists the MainCategoryID 68 recipes in the 대장간 window")
		# 태고의 별: 태고의 조각 10 and one of its substitutes 5.
		const STAR = "patch523:253328"
		preload("res://scripts/loot/patch523_item_inventory.gd").commit(world, [{"item_class_id":355223,"amount":25,"bless_raw":1,"enchant":0}], {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
		forge._choose_recipe(STAR)
		var star_rows: Array = forge._craft_materials(forge._craft_quote())
		check(star_rows[0].held == 25 and star_rows[0].need == 10, "the chosen recipe shows held and needed materials: " + str(star_rows.map(func(row: Dictionary) -> Array: return [row.name, row.held, row.need])))
		preload("res://scripts/loot/patch523_item_inventory.gd").commit(world, [{"item_class_id":int(star_rows[1].id),"amount":20,"bless_raw":1,"enchant":0}], {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
		forge._restage()
		var built: Node2D = forge._scene
		forge._set_amount(1)
		check(forge.amount == 2 and is_same(forge._scene, built) and forge._craft_materials(forge._craft_quote())[0].need == 20, "a count press rewrites the built window")
		forge.close()
	world.queue_free()
	await frames(4)

func run() -> void:
	rules()
	var installed: bool = not ROWS.not_installed()
	if installed: await runtime()
	print("CRAFT_ORIGINAL_CATEGORIES523_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, installed, "original ItemCraftView categories in the actual Main 제작 window")))
	quit(0 if failures.is_empty() else 1)
