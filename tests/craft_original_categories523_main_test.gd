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
##    that window and shows the materials of the chosen one; its count, 대체 and
##    reopening (forge_rows).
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
		await forge_rows(world, forge, controller)
		forge.close()
	world.queue_free()
	await frames(4)

func label(scene: Node2D, out: Dictionary, suffix: String) -> String:
	var at: Dictionary = WINDOW.NamedTree.locate(scene, out, suffix)
	var node: Node = at.player.source_nodes[at.offset]
	return str(node.get_meta("source_text").original_options.text)

## Audit 2026-12-24: a count press rewrites the texts of the rows it finds and
## keeps the list where it was; a substitute replaces its own row; a picked
## substitute ends with the detail; the needed enchant stands in the name.
func forge_rows(world: Node, forge: RefCounted, controller: Object) -> void:
	const LIST = "Forge_Panel_Item_Craft/Nd_Craft/Nd_Material/ListView"
	const COUNT = "Nd_Normal/Label_Count"
	forge._choose_recipe("patch523:252298")
	await frames(2)
	var rows: Dictionary = forge._rows[LIST]
	var scenes: Array = rows.scenes.duplicate()
	var key: String = forge._list(forge._scene, forge._out, LIST).key
	var content: Node2D = forge._scrolls[key].content
	forge._scroll_to(key, -100000.0)
	var end: float = forge._scrolls[key].value
	var texts: Array = []
	for step: int in [1, 1, -1]:
		forge._set_amount(step)
		await frames(2)
		texts.append(label(rows.scenes[0], rows.outs[0], COUNT))
	var needs: Array = [2, 3, 2].map(func(count: int) -> String:
		forge.amount = count
		return forge._number(int(forge._craft_materials(forge._craft_quote())[0].need)))
	# Every material of the recipe, then its own adena fee.
	forge.amount = 2
	var materials: Array = forge._craft_materials(forge._craft_quote())
	var recipe: Dictionary = forge._recipe()
	var wanted: int = recipe.materials.filter(func(material: Dictionary) -> bool: return not recipe.get("material_slots", []).any(func(slot: Dictionary) -> bool: return slot.candidates.size() > 1 and slot.candidates.any(func(candidate: Dictionary) -> bool: return int(candidate.get("row_id", -1)) == int(material.get("row_id", -2))))).size() + recipe.get("material_slots", []).filter(func(slot: Dictionary) -> bool: return slot.candidates.size() > 1).size()
	var fee: int = int(recipe.get("adena", 0))
	check(fee > 0 and materials.size() == wanted + 1 and wanted == 6, "six materials and the fee: %s" % str(materials.map(func(row: Dictionary) -> String: return str(row.name))))
	check(int(materials[-1].id) == 26 and int(materials[-1].need) == fee * 2 and int(materials[-1].held) == int(world.gold) and materials.filter(func(row: Dictionary) -> bool: return int(row.id) == 26).size() == 1, "the last row is the adena fee of two: %s" % str(materials[-1]))
	evidence["forge_count"] = [scenes.size(), end, texts]
	check(scenes.size() == materials.size() and forge._rows[LIST].scenes == scenes and scenes.all(func(scene: Node2D) -> bool: return is_instance_valid(scene) and scene.visible), "a count press keeps every material row")
	check(texts.size() == 3 and range(3).all(func(i: int) -> bool: return texts[i].ends_with("/" + needs[i])), "and writes the new need in it: %s / %s" % [texts, needs])
	check(end < 0.0 and forge._scrolls[key].value == end and content.position.y == end and content.get_child_count() == materials.size(), "and the list stays where it was scrolled: %s %s" % [end, content.position.y])
	# 대체: only that row is another item, the others stay.
	const SCROLL = "patch523:252898"
	forge._choose_recipe(SCROLL)
	await frames(2)
	scenes = forge._rows[LIST].scenes.duplicate()
	var before: Array = forge._rows[LIST].rows.map(func(row: Dictionary) -> int: return int(row.item.id))
	var slots: Array = forge._craft_materials(forge._craft_quote()).map(func(row: Dictionary) -> String: return row.slot)
	var at: int = slots.find_custom(func(slot: String) -> bool: return not slot.is_empty())
	if not check(at >= 0, "the scroll recipe has a substitute"): return
	forge._replace(slots[at])
	var after: Array = forge._rows[LIST].rows.map(func(row: Dictionary) -> int: return int(row.item.id))
	var changed: Array = range(after.size()).filter(func(i: int) -> bool: return after[i] != before[i])
	var rebuilt: Array = range(after.size()).filter(func(i: int) -> bool: return not is_same(forge._rows[LIST].scenes[i], scenes[i]))
	evidence["forge_replace"] = [before, after, rebuilt]
	check(changed == [at] and rebuilt == [at], "대체 replaces its own row only: %s" % [evidence.forge_replace])
	var slot: String = forge._craft_materials(forge._craft_quote())[at].slot
	forge._choose_recipe("")
	forge._choose_recipe(SCROLL)
	check(not world.patch523_material_choices.has(SCROLL), "a recipe opened again from the list starts from the automatic substitute")
	forge._replace(slot)
	check(world.patch523_material_choices.has(SCROLL), "a substitute is picked by hand again")
	forge._close_requested()
	await frames(4)
	world.hud.open_forge()
	await frames(4)
	forge._craft_missing()
	forge._choose_recipe(SCROLL)
	check(controller.feature_window_is_open("forge") and forge.recipe == SCROLL and not world.patch523_material_choices.has(SCROLL), "and it does not outlive the window")
	# 유일 제작 비법서 three times: a +7, a +8 or a +9 sword.
	var shown: Array = []
	for id: String in ["patch523:252278", "patch523:252318", "patch523:252338"]:
		forge._choose_recipe(id)
		var built: Dictionary = forge._rows[LIST]
		for index: int in built.rows.size():
			var text: String = label(built.scenes[index], built.outs[index], "Nd_Normal/Label")
			if text.contains("집행검"): shown.append(text)
	evidence["forge_levels"] = shown
	check(shown.size() == 3 and range(3).all(func(i: int) -> bool: return shown[i].begins_with("+%d " % (7 + i))), "the material names the enchant level its recipe takes: " + str(shown))
	await frames(2)

func run() -> void:
	rules()
	var installed: bool = not ROWS.not_installed()
	if installed: await runtime()
	print("CRAFT_ORIGINAL_CATEGORIES523_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, installed, "original ItemCraftView categories in the actual Main 제작 window")))
	quit(0 if failures.is_empty() else 1)
