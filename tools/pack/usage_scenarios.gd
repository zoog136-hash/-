extends SceneTree
## Representative play scenarios on the actual Main for the pack usage set
## (tools/pack/usage_dynamic.sh runs this under strace and maps the file
## accesses to pack members with tools/pack/trace_members.py).
##
## Test-only, disposable profile: nothing here is a gameplay change. Phases
## (comma list, --phases=...):
##   windows  every original feature window + HUD route (as
##            tools/audit_main_ui_buttons523.gd opens them), inventory, bag.
##   items    test catalog grant of every catalog item (the dev 도감 지급
##            path), inventory open and scrolled through every row.
##   classes  every class of the class window: enter, auto-hunt a while.
##   lands    every Land of the installed 523 travel definitions (or the
##            --lands=a:b slice of the sorted list): enter at the centre of its
##            largest Territory and let the population, town NPCs, bosses and
##            map render for --land-frames frames.
##   worldmap world map window open + every offered world.
## Prints USAGE_SCENARIO lines (phase, counts, failures) only; never member
## names or pack bytes.
##   godot --path <repo> -s res://tools/pack/usage_scenarios.gd -- \
##     --source523-pack=<dir> [--twilight-cooked-actors=<dir>] --phases=... \
##     [--lands=0:200] [--land-frames=90] [--class-frames=600]
const QA = preload("res://tests/qa_class_selection.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")

var world: Node
var hud: Node
var report: Dictionary = {}

func _initialize() -> void: call_deferred("run")

func arg(name: String, fallback: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--" + name + "="): return value.split("=", true, 1)[1]
	return fallback

func say(phase: String, data: Dictionary) -> void:
	print("USAGE_SCENARIO ", phase, " ", JSON.stringify(data))

func frames(count: int) -> void:
	for frame: int in count: await process_frame

func run() -> void:
	root.size = Vector2i(1280, 720)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await frames(30)
	if not QA.enter_game(world):
		say("enter", {"ok": false})
		quit(3)
		return
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -100000
	hud = world.hud if world.get("hud") != null else world.get_node_or_null("HUD")
	say("enter", {"ok": true, "source_active": world.current523_aden_source_active()})
	await frames(120)
	var phases: PackedStringArray = arg("phases", "windows,items,worldmap,classes,lands").split(",")
	for phase: String in phases:
		var started: int = Time.get_ticks_msec()
		match phase:
			"windows": await phase_windows()
			"items": await phase_items()
			"classes": await phase_classes()
			"lands": await phase_lands()
			"worldmap": await phase_worldmap()
			_: say("unknown_phase", {"phase": phase})
		say("phase_done", {"phase": phase, "msec": Time.get_ticks_msec() - started})
	world.queue_free()
	await frames(5)
	quit(0)

func controller() -> Node:
	return hud.get("original_main_ui_controller") if hud != null else null

func phase_windows() -> void:
	var ui: Node = controller()
	if ui == null:
		say("windows", {"ok": false, "reason": "no_original_main_ui_controller"})
		return
	var results: Dictionary = {}
	hud.toggle_inventory()
	await frames(20)
	hud.toggle_inventory()
	await frames(5)
	var optional := {"card_collection":["변신"],"card_fusion":["변신"]}
	for key: String in ui.FEATURE_WINDOW_PATHS:
		var script := load(ui.FEATURE_WINDOW_PATHS[key]) as Script
		if script == null or not script.can_instantiate():
			results[key] = "script_unavailable"
			continue
		var arguments: Array = optional.get(key, [])
		var required := 0
		for method: Dictionary in script.get_script_method_list():
			if method.name == "open": required = method.args.size() - method.default_args.size() - 1
		if required > arguments.size():
			results[key] = "needs_context"
			continue
		var result: Dictionary = ui.try_open_feature_window(key, arguments)
		results[key] = "opened" if result.get("handled", false) else str(result.get("code", result.get("error", "unavailable")))
		if result.get("handled", false):
			await frames(20)
			ui.feature_window(key).close()
			await frames(3)
	var hud_entries := {
		"quest_window":"open_quests", "shop_window":"open_shop",
		"storage_window":"open_warehouse", "teleport_window":"open_npc_teleport",
		"production_window":"open_crafting", "stat_detail_window":"open_detailed_status",
		"clan_window":"open_clan523", "emblem_window":"open_clan_emblem523",
		"domination_window":"open_domination_stone", "skill_window":"open_skills",
		"dungeon_window":"open_source_dungeons", "refine_window":"open_refine523"
	}
	for key: String in hud_entries:
		if not hud.has_method(hud_entries[key]):
			results[key] = "no_method"
			continue
		hud.call(hud_entries[key])
		await frames(20)
		var view: Variant = ui.get("_" + key)
		results[key] = "opened" if view is Object and view.has_method("is_open") and view.is_open() else "not_open"
		hud._close_workspace()
		await frames(3)
	# Every HUD navigation section (the menu routes a player taps).
	var sections := ["inventory","character","skills","quests","shop","warehouse","teleport","crafting","enhance","refine523",
		"domination_stone","status_board","clan523","source_dungeons","content523","변신","마법인형","성물","아이템",
		"card_fusion","card_collections","skill_card523","card_swap523","quick_change523","quick_summon523",
		"equipment_collections","weapon_mastery","guardians","emblems","titles","half_elixir","totems","monsterbook523",
		"auto","settings","promo_code","doll_explore","forge523","equipment523","bless_refine523","combinations","growth96",
		"exchange","sell","field_activities523","log"]
	for section: String in sections:
		hud._navigate(section)
		await frames(20)
		results["nav:" + section] = "visited"
		hud._close_workspace()
		await frames(3)
	var opened: int = 0
	for value: Variant in results.values(): if value == "opened": opened += 1
	say("windows", {"ok": true, "entries": results.size(), "opened": opened, "results": results})

func phase_items() -> void:
	# The dev catalog grant (테스트 도감 지급) of every catalog item, a few at a
	# time so the bag view renders each row's icon.
	if not world.has_method("_grant_playtest_catalog_item"):
		say("items", {"ok": false, "reason": "no_playtest_grant"})
		return
	var names: Array = []
	var catalog: Variant = world.get("catalog_db")
	if catalog is Dictionary: names = (catalog as Dictionary).keys()
	names.sort()
	var granted: int = 0
	var batch: int = int(arg("item-batch", "40"))
	for index: int in names.size():
		world._grant_playtest_catalog_item(str(names[index]), 1)
		granted += 1
		if granted % batch == 0:
			hud.toggle_inventory()
			await frames(15)
			hud.toggle_inventory()
			await frames(2)
			# Keep the bag from filling: drop the batch from the session.
			if world.has_method("playtest_clear_inventory"): world.playtest_clear_inventory()
	say("items", {"ok": true, "catalog": names.size(), "granted": granted})

func job_names() -> Array:
	var names: Array = []
	if not hud.has_method("open_class_selection"): return names
	hud.call("open_class_selection", false)
	await frames(5)
	var window: Control = hud.get("workspace") as Control
	if window != null:
		for button: Node in window.find_children("Class_*", "Button", true, false): names.append(str(button.name).trim_prefix("Class_"))
	hud._close_workspace()
	await frames(3)
	return names

func phase_classes() -> void:
	var jobs: Array = await job_names()
	var done: Dictionary = {}
	var class_frames: int = int(arg("class-frames", "600"))
	for job: String in jobs:
		var ok: bool = QA.enter_game(world, job)
		await frames(10)
		if ok and hud.has_method("set_auto"):
			world.hp = world.max_hp
			hud.set_auto(true)
			for step: int in class_frames / 60:
				world.hp = world.max_hp
				await frames(60)
			hud.set_auto(false)
		done[job] = ok
		await frames(10)
	say("classes", {"ok": not jobs.is_empty(), "jobs": done})

func land_ids() -> Array:
	var ids: Array = []
	var base: String = arg("source523-pack", "")
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(base.path_join("world_links/manifest.json"))) if not base.is_empty() else null
	if manifest is Dictionary and manifest.get("lands") is Dictionary:
		for key: String in manifest.lands: ids.append(int(key))
	ids.sort()
	return ids

func largest_territory(land: int) -> Array:
	var best: Array = []
	var best_area: int = -1
	for territory: Dictionary in DEF.related("Territories", "LandID", land):
		var box: Array = [int(territory.get("StartX", 0)), int(territory.get("StartY", 0)), int(territory.get("EndX", 0)), int(territory.get("EndY", 0))]
		var area: int = (box[2] - box[0]) * (box[3] - box[1])
		if area > best_area and box[2] >= box[0] and box[3] >= box[1]:
			best = box
			best_area = area
	return best

func phase_lands() -> void:
	var ids: Array = land_ids()
	var slice: PackedStringArray = arg("lands", "").split(":")
	if slice.size() == 2:
		ids = ids.slice(int(slice[0]), int(slice[1]) if not slice[1].is_empty() else ids.size())
	var waive: Array = world.MAP523_ARRIVAL_WAIVE.duplicate() + ["MinLevel", "MaxLevel", "CloseTime"]
	var land_frames: int = int(arg("land-frames", "90"))
	var entered: int = 0
	var failed: Dictionary = {}
	for land: int in ids:
		var box: Array = largest_territory(land)
		if box.is_empty():
			failed[str(land)] = "no_territory"
			continue
		world.hp = world.max_hp
		var bounds: Array = [(box[0] + box[2]) / 2 - 2, (box[1] + box[3]) / 2 - 2, (box[0] + box[2]) / 2 + 2, (box[1] + box[3]) / 2 + 2]
		var result: Dictionary = world.content523_enter_land(land, bounds, waive)
		if result.get("ok", false): entered += 1
		else: failed[str(land)] = str(result.get("reason", ""))
		if (entered + failed.size()) % 50 == 0: say("lands_progress", {"done": entered + failed.size(), "of": ids.size()})
		for step: int in maxi(1, land_frames / 30):
			world.hp = world.max_hp
			await frames(30)
	say("lands", {"ok": true, "lands": ids.size(), "entered": entered, "failed_count": failed.size(), "failed": failed})

func phase_worldmap() -> void:
	var opened: bool = false
	for method: String in ["open_world_map_from_minimap"]:
		if hud.has_method(method):
			hud.call(method)
			opened = true
			await frames(30)
			hud._close_workspace()
			await frames(3)
			break
	say("worldmap", {"ok": opened})
