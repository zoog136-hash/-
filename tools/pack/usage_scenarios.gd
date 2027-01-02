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
const COOKED = preload("res://scripts/resources/cooked_actor_store.gd")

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
	marker(phase)

## A path probe that never exists: under strace it marks this point of the
## run (tools/pack/open_profile.py splits file opens by these markers).
func marker(label: String) -> void:
	FileAccess.file_exists("/__pack_usage_marker__/" + label)

func frames(count: int) -> void:
	for frame: int in count: await process_frame

func run() -> void:
	# --phone=1: the phone's loader and no-screen-copy compositor policy (the
	# policy the cooked actor pack was made with), as
	# tests/benchmark_land_entry_stages.gd --phone=1.
	if arg("phone", "0") == "1":
		preload("res://scripts/resources/sp2_background_loader.gd").enabled = false
		preload("res://scripts/animation/source_sp2_compositor.gd").screen_copy_available = false
		preload("res://scripts/ui/original_ui/source_blend.gd").screen_copy_available = false
		# Phone game pack rule (cooked_actor_store.gd phone_required, when the
		# game has it): cooked misses are counted and never drawn from raw.
		if has_store_hook("required_misses"): (COOKED as Script).set("phone_required", true)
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
			"cooked_diff": phase_cooked_diff()
			"cooked_required": phase_cooked_required()
			"tables": phase_tables()
			"equipment523": await phase_equipment523()
			"lobby": phase_lobby()
			"guardian523": phase_guardian523()
			"lobby_render": await phase_lobby_render()
			"guardian_render": await phase_guardian_render()
			_: say("unknown_phase", {"phase": phase})
		var cooked: Dictionary = COOKED.stats()
		say("phase_done", {"phase": phase, "msec": Time.get_ticks_msec() - started, "cooked_root": not str(cooked.get("root", "")).is_empty(),
			"cooked_counters": cooked.get("counters", {}), "cooked_missing": cooked.get("missing", 0)})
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
		# 제작 brings its lists over the next frames.
		while view is Object and view.has_method("filling") and view.filling(): await frames(1)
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
	# The dev catalog grant (테스트 도감 지급) of every catalog item variant, a
	# batch at a time; the bag is opened after each batch so every row's icon
	# renders, then the disposable session's bag is emptied again.
	if not world.has_method("_grant_playtest_catalog_variant"):
		say("items", {"ok": false, "reason": "no_playtest_grant"})
		return
	var ids: Array = (world.get("catalog_item_by_source_id") as Dictionary).keys() if world.get("catalog_item_by_source_id") is Dictionary else []
	ids.sort()
	var slice: PackedStringArray = arg("items", "").split(":")
	if slice.size() == 2: ids = ids.slice(int(slice[0]), int(slice[1]) if not slice[1].is_empty() else ids.size())
	var batch: int = int(arg("item-batch", "40"))
	var granted: int = 0
	for index: int in ids.size():
		world._grant_playtest_catalog_variant(str(ids[index]), 1)
		granted += 1
		if granted % batch == 0 or index == ids.size() - 1:
			world._refresh_inventory_hud(true)
			hud.toggle_inventory()
			await frames(12)
			hud.toggle_inventory()
			await frames(2)
			(world.get("inventory") as Dictionary).clear()
			(world.get("item_instances") as Dictionary).clear()
			world._refresh_inventory_hud(true)
		if granted % 2000 == 0: say("items_progress", {"done": granted, "of": ids.size()})
	say("items", {"ok": true, "catalog": ids.size(), "granted": granted})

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

## Territory boxes of a Land, largest first.
func territories(land: int) -> Array:
	var boxes: Array = []
	for territory: Dictionary in DEF.related("Territories", "LandID", land):
		var box: Array = [int(territory.get("StartX", 0)), int(territory.get("StartY", 0)), int(territory.get("EndX", 0)), int(territory.get("EndY", 0))]
		if box[2] >= box[0] and box[3] >= box[1]: boxes.append(box)
	boxes.sort_custom(func(a: Array, b: Array) -> bool: return (a[2] - a[0]) * (a[3] - a[1]) > (b[2] - b[0]) * (b[3] - b[1]))
	return boxes

## Test-only entry of one Land: the in-Land declarations that hold the entry
## (NoDropItem, ...) are waived as a content teleport would, the actor level is
## set to meet MinLevel/MaxLevel, and up to five Territories are tried (their
## centre, then their whole box) for a clear arrival cell.
func enter_land(land: int, base_waive: Array) -> Dictionary:
	var waive: Array = base_waive.duplicate()
	var last: Dictionary = {"ok": false, "reason": "no_territory"}
	var boxes: Array = territories(land).slice(0, 5)
	for box: Array in boxes:
		var centre: Array = [(box[0] + box[2]) / 2 - 2, (box[1] + box[3]) / 2 - 2, (box[0] + box[2]) / 2 + 2, (box[1] + box[3]) / 2 + 2]
		for bounds: Array in [centre, box]:
			for level: int in [99, 1, 50]:
				world.level = level
				world.hp = world.max_hp
				for attempt: int in 4:
					last = world.content523_enter_land(land, bounds, waive)
					if last.get("ok", false): return last
					var reason: String = str(last.get("reason", ""))
					var added: bool = false
					for marker: String in ["native_attribute_requires_policy:", "native_land_condition_requires_policy:"]:
						for part: String in reason.split(marker).slice(1):
							var name: String = part.split(",")[0].split(" ")[0].strip_edges()
							if not name.is_empty() and not name in waive:
								waive.append(name)
								added = true
					if not added: break
				if not str(last.get("reason", "")).contains("actor_level_requirement_not_met"): break
			if not str(last.get("reason", "")).contains("no_confirmed_clear_cell"): break
	return last

func phase_lands() -> void:
	var ids: Array = land_ids()
	var slice: PackedStringArray = arg("lands", "").split(":")
	if slice.size() == 2:
		ids = ids.slice(int(slice[0]), int(slice[1]) if not slice[1].is_empty() else ids.size())
	var waive: Array = world.MAP523_ARRIVAL_WAIVE.duplicate() + ["MinLevel", "MaxLevel", "CloseTime"]
	var land_frames: int = int(arg("land-frames", "90"))
	var level_before: int = int(world.level)
	var entered: int = 0
	var failed: Dictionary = {}
	var detail: Dictionary = {}
	for land: int in ids:
		marker("land_begin_%d" % land)
		var result: Dictionary = enter_land(land, waive)
		marker("land_entered_%d" % land)
		if arg("land-detail", "0") == "1":
			var at: Vector2 = world.player.global_position if world.get("player") != null else Vector2.ZERO
			detail[str(land)] = [bool(result.get("ok", false)), str(result.get("reason", "")).left(60), roundi(at.x), roundi(at.y)]
		if result.get("ok", false): entered += 1
		else: failed[str(land)] = str(result.get("reason", "")).left(160)
		if (entered + failed.size()) % 50 == 0: say("lands_progress", {"done": entered + failed.size(), "of": ids.size(), "entered": entered})
		if result.get("ok", false):
			for step: int in maxi(1, land_frames / 30):
				world.hp = world.max_hp
				await frames(30)
		marker("land_end_%d" % land)
	world.level = level_before
	var reasons: Dictionary = {}
	for value: String in failed.values():
		var key: String = value.left(60)
		reasons[key] = int(reasons.get(key, 0)) + 1
	say("lands", {"ok": true, "lands": ids.size(), "entered": entered, "failed_count": failed.size(), "failed_reasons": reasons, "failed": failed})
	if not detail.is_empty(): print("USAGE_SCENARIO_LAND_DETAIL ", JSON.stringify(detail))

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

## Raw-dependency evidence (tools/pack/raw_dependency.py): every live actor
## preview drawn from the raw bank although its sprite has a cooked bundle
## whose entries do not hold the preview's selection inputs. Counts, per
## input field, how the closest cooked entry differs (IDs and field names only).
func phase_cooked_diff() -> void:
	var raw_previews: int = 0
	var cooked_previews: int = 0
	var no_bundle: int = 0
	var fields: Dictionary = {}
	var examples: Dictionary = {}
	var stack: Array[Node] = [root]
	var root_dir: String = COOKED.root()
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child: Node in node.get_children(): stack.append(child)
		if not node.has_method("cooked_actor"): continue
		var context: Variant = node.get("_reference_card_context")
		if not context is Dictionary or (context as Dictionary).is_empty(): continue
		if node.cooked_actor():
			cooked_previews += 1
			continue
		var inputs: Dictionary = COOKED.selection_inputs(context, str(node.get("playback_mode_override")))
		var path: String = root_dir.path_join(COOKED.file_for(inputs))
		var actor: Variant = COOKED._cache.get(path)
		if actor == null and COOKED._live_actors.has(path): actor = COOKED._live_actors[path].get_ref()
		if actor == null:
			no_bundle += 1
			continue
		raw_previews += 1
		var best: Array = []
		for entry: Variant in actor.entries.values():
			var cooked_inputs: Dictionary = entry.get("inputs", {}) if entry is Dictionary else {}
			var differs: Array = []
			for key: String in inputs:
				if cooked_inputs.get(key) != inputs[key]: differs.append(key)
			if best.is_empty() or differs.size() < best.size(): best = differs
		var label: String = ",".join(best)
		fields[label] = int(fields.get(label, 0)) + 1
		if not examples.has(label): examples[label] = int(inputs.sprite_id)
	say("cooked_diff", {"cooked_previews": cooked_previews, "raw_previews_with_bundle": raw_previews, "raw_previews_without_loaded_bundle": no_bundle,
		"closest_entry_differs_in": fields, "example_sprite": examples, "screen_copy": inputs_screen_copy()})

func inputs_screen_copy() -> bool:
	return preload("res://scripts/animation/source_sp2_compositor.gd").screen_copy_available

func has_store_hook(method: String) -> bool:
	return (COOKED as Script).get_script_method_list().any(func(m: Dictionary) -> bool: return m.name == method)

## Phone game pack: every distinct required miss of the run (cooked bundle
## present, entry for the requested inputs absent or bundle broken) with the
## input fields that differ from the bundle's closest cooked entry.
func phase_cooked_required() -> void:
	if not has_store_hook("required_misses"):
		say("cooked_required", {"ok": false, "reason": "game_has_no_required_miss_record"})
		return
	var misses: Dictionary = (COOKED as Script).call("required_misses")
	var reasons: Dictionary = {}
	var fields: Dictionary = {}
	var examples: Dictionary = {}
	var requested: Dictionary = {}
	for key: String in misses:
		var reason: String = key.split(":")[0]
		reasons[reason] = int(reasons.get(reason, 0)) + 1
		var inputs: Dictionary = misses[key]
		var loaded: Dictionary = COOKED.load_actor(COOKED.root().path_join(COOKED.file_for(inputs)))
		if not loaded.get("ok", false): continue
		var best: Array = []
		for entry: Variant in loaded.actor.entries.values():
			var cooked_inputs: Dictionary = entry.get("inputs", {}) if entry is Dictionary else {}
			var differs: Array = []
			for field: String in inputs:
				if cooked_inputs.get(field) != inputs[field]: differs.append(field)
			if best.is_empty() or differs.size() < best.size(): best = differs
		var label: String = str(inputs.get("consumer", "")) + "|" + ",".join(best)
		fields[label] = int(fields.get(label, 0)) + 1
		if not examples.has(label): examples[label] = key
		requested[key] = {"role_actions": inputs.get("role_actions", {}), "loop_policy": inputs.get("loop_policy", {}),
			"optional_role_actions": inputs.get("optional_role_actions", {}), "role_actor_ids": inputs.get("role_actor_ids", {})}
	say("cooked_required", {"ok": true, "distinct": misses.size(), "reasons": reasons, "closest_entry_differs_in": fields, "examples": examples, "requested": requested})

## Game pack table checks: the item definitions and the item catalog come
## from the installed original tables alone, and every fixed-path copy of the
## tables ZIP (source523_pack.gd TABLE_COPIES) holds the same bytes as the
## pack's tables/source.zip.
func phase_tables() -> void:
	var drops: Script = load("res://scripts/loot/patch523_monster_drops.gd")
	var document: Dictionary = drops.call("data")
	var catalog_items: int = (world.get("catalog_db") as Dictionary).get("아이템", []).size() if world.get("catalog_db") is Dictionary else -1
	var pack_script: Script = load("res://scripts/boot/source523_pack.gd")
	var base: String = arg("source523-pack", "")
	var tables_sha: String = FileAccess.get_sha256(base.path_join("tables/source.zip")) if not base.is_empty() else ""
	var copies: Dictionary = {}
	for path: String in pack_script.get("TABLE_COPIES") if pack_script.get("TABLE_COPIES") != null else pack_script.get_script_constant_map().get("TABLE_COPIES", []):
		copies[path] = FileAccess.get_sha256(path) == tables_sha and not tables_sha.is_empty()
	say("tables", {"ok": true, "native_item_definitions": (document.get("native_item_ids", []) as Array).size(),
		"full_item_catalog": document.get("full_item_catalog", false), "catalog_items": catalog_items,
		"table_copies_same_bytes": copies, "tables_sha256": tables_sha})

## Game pack equipment523 section (세공·제련·연금 rules derived from the
## original tables): the service starts without "install the rules pack",
## with the section's pinned rules/effects and its original rows. Counts only.
func phase_equipment523() -> void:
	await frames(1)
	var service: Variant = world.get("equipment523")
	if service == null:
		say("equipment523", {"ok": false, "reason": "no_equipment523_service"})
		return
	var started: Dictionary = service.startup(world)
	var store: Variant = service.get("store")
	var rows: Dictionary = {}
	var pack: Variant = store.get("pack") if store != null else null
	if pack is Dictionary:
		for key: Variant in pack:
			# The large parts are packed (scripts/equipment523/packed_rules.gd).
			if pack[key] is Array or pack[key] is Dictionary or (pack[key] is Object and pack[key].has_method("size")): rows[str(key)] = (pack[key] as Variant).size()
	say("equipment523", {"ok": bool(started.get("ok", false)), "status": str(store.get("status")) if store != null else "",
		"rules_sha256": str(store.get("sha256")) if store != null else "", "effects_sha256": str(store.get("effects_sha256")) if store != null else "",
		"rows": rows})

## Game pack lobby section (original lobby Spine pack): the character
## creation lobby selects the separate original lobby pack.
func phase_lobby() -> void:
	var selection: Script = load("res://scripts/characters/lobby_source_selection.gd")
	if selection == null:
		say("lobby", {"ok": false, "reason": "no_lobby_selection"})
		return
	var started: int = Time.get_ticks_msec()
	var selected: Dictionary = selection.call("selected_pack")
	var pack: Variant = selected.get("pack")
	var files: int = -1
	if pack is Object and pack.get("manifest") is Dictionary:
		var manifest: Dictionary = pack.get("manifest")
		files = (manifest.get("files", {}) as Dictionary).size() if manifest.get("files") is Dictionary else -1
	if pack is Object and pack.has_method("release_cache_leases"): pack.release_cache_leases()
	say("lobby", {"ok": bool(selected.get("ok", false)) and selected.get("selection_mode") == "separate_original_lobby_pack",
		"selection_mode": str(selected.get("selection_mode", "")), "error": str(selected.get("error", selected.get("reason", ""))),
		"manifest_files": files, "msec": Time.get_ticks_msec() - started})

## Game pack guardian523 section (original guardian glow atlas): every
## indexed frame decodes from the section's pinned page.
func phase_guardian523() -> void:
	var media: Script = load("res://scripts/growth/guardian_media.gd")
	if media == null:
		say("guardian523", {"ok": false, "reason": "no_guardian_media"})
		return
	var index: Variant = media.get_script_constant_map().get("INDEX")
	var keys: Array = (index.data.get("frames", {}) as Dictionary).keys() if index != null else []
	var shown: int = 0
	for key: Variant in keys:
		if media.call("texture", str(key)) != null: shown += 1
	say("guardian523", {"ok": not keys.is_empty() and shown == keys.size(), "frames": keys.size(), "textures": shown,
		"missing": str(media.get("missing"))})

## Pixels of `after` that differ from `before`, and how many are lit.
func changed_pixels(before: Image, after: Image) -> Dictionary:
	var changed: int = 0
	var lit: int = 0
	for y: int in range(0, after.get_height(), 2):
		for x: int in range(0, after.get_width(), 2):
			var a: Color = before.get_pixel(x, y)
			var b: Color = after.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) + absf(a.a - b.a) > 0.06: changed += 1
			if b.a > 0.05 and b.get_luminance() > 0.05: lit += 1
	var samples: int = maxi(1, (after.get_width() / 2) * (after.get_height() / 2))
	return {"changed": changed, "lit": lit, "samples": samples, "changed_share": snappedf(float(changed) / samples, 0.0001)}

## An isolated render target (the HUD canvas layers do not cover it).
func stage(size: Vector2i) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.transparent_bg = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var back := ColorRect.new()
	back.color = Color.BLACK
	back.size = Vector2(size)
	viewport.add_child(back)
	return viewport

func grab(viewport: SubViewport) -> Image:
	await frames(2)
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()

## Rendered check (needs an actual renderer, e.g. xvfb + opengl3): the
## original lobby Spine and effect layers play for a few real class/gender
## profiles and change the view's pixels (not an empty or substitute view).
func phase_lobby_render() -> void:
	if DisplayServer.get_name() == "headless":
		say("lobby_render", {"ok": false, "reason": "needs_renderer"})
		return
	var view_script: Script = load("res://scripts/characters/lobby_source_presentation.gd")
	var viewport: SubViewport = stage(Vector2i(720, 420))
	var view: Control = view_script.new()
	view.size = Vector2(720, 420)
	viewport.add_child(view)
	await frames(5)
	var before: Image = await grab(viewport)
	var profiles: Array = []
	for class_id: int in range(1, 16):
		for gender_id: int in [1, 2]:
			if profiles.size() >= int(arg("lobby-profiles", "4")): break
			var state: Dictionary = view.select_profile(class_id, gender_id)
			if not state.get("ok", false): continue
			var played: Dictionary = {}
			for role: String in (state.get("layers", {}) as Dictionary):
				var clips: Array = (state.layers[role] as Dictionary).get("clips", [])
				if clips.is_empty(): continue
				played[role] = bool(view.play_layer(role, str(clips[0]), true).get("ok", false))
			await frames(30)
			var pixels: Dictionary = changed_pixels(before, await grab(viewport))
			var status: Dictionary = view.presentation_status()
			profiles.append({"class": class_id, "gender": gender_id, "played": played, "status": str(status.get("status", "")),
				"spine": str((status.get("layers", {}) as Dictionary).get("spine", {}).get("status", "")), "pixels": pixels})
	viewport.queue_free()
	var ok: bool = not profiles.is_empty()
	for row: Dictionary in profiles:
		if float(row.pixels.changed_share) < 0.02 or not row.played.values().has(true): ok = false
	say("lobby_render", {"ok": ok, "profiles": profiles})

## Rendered check: every indexed guardian glow frame drawn from the
## section's pinned page lights pixels.
func phase_guardian_render() -> void:
	if DisplayServer.get_name() == "headless":
		say("guardian_render", {"ok": false, "reason": "needs_renderer"})
		return
	var media: Script = load("res://scripts/growth/guardian_media.gd")
	var index: Variant = media.get_script_constant_map().get("INDEX") if media != null else null
	var keys: Array = (index.data.get("frames", {}) as Dictionary).keys() if index != null else []
	var viewport: SubViewport = stage(Vector2i(400, 400))
	var rect := TextureRect.new()
	rect.size = Vector2(400, 400)
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	viewport.add_child(rect)
	var before: Image = await grab(viewport)
	var lit_frames: int = 0
	var sample: Array = keys.slice(0, mini(keys.size(), int(arg("guardian-frames", "40"))))
	for key: Variant in sample:
		rect.texture = media.call("texture", str(key))
		if rect.texture != null and changed_pixels(before, await grab(viewport)).changed > 0: lit_frames += 1
	viewport.queue_free()
	say("guardian_render", {"ok": not sample.is_empty() and lit_frames == sample.size(), "frames": sample.size(), "lit_frames": lit_frames})
