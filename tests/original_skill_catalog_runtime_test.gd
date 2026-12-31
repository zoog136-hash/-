extends SceneTree
## Every skill a job's original 523 skill window lists shows a picture, in the
## window and on a quick slot (coordinator 2026-12-10: rewritten for the
## current model; the legacy HUD skill view and the legacy cast path it used
## to measure are gone).
## Actual Main with --source523-pack=<root> and the private UI pack: for each
## job, the original skill window's built slots (slot "picture": the SpellClass
## IconID texture, or the csb icon scene for an animated icon) and the quick
## slot image path (source_main_quickslot_images.resolve) for every listed
## skill. Without the pack it reports skipped.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QUICK_BINDINGS = preload("res://scripts/ui/original_ui/source_main_quickslot_bindings.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var world: Node

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_SKILL_CATALOG_RUNTIME_FAIL: ", label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int) -> void:
	for _i: int in range(count): await process_frame

func _pack_root() -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--source523-pack="): return value.trim_prefix("--source523-pack=")
	return ""

func finish(mounted: bool) -> void:
	print("ORIGINAL_SKILL_CATALOG_RUNTIME_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":mounted,"evidence":evidence},mounted,"original skill window")))
	if is_instance_valid(world): world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	if _pack_root().is_empty():
		print("ORIGINAL_SKILL_CATALOG_RUNTIME_RESULT ", JSON.stringify({"result":"SKIPPED","skipped":true,"checks":0,"failures":[]}))
		quit(0)
		return
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world), "actual Main entry")
	await QA.wait_for_aden_source(self, world)
	var jobs: Array = world.original_skills.catalog.source523.bindings.get("class_ids", {}).keys()
	jobs.sort()
	evidence["jobs"] = jobs
	var window_missing: Dictionary = {}
	var quick_missing: Dictionary = {}
	var listed: Dictionary = {}
	var mounted: bool = false
	for job: String in jobs:
		if not check(QA.enter_game(world, job), "enter " + job): continue
		world.save_timer = -100000
		world.max_hp = 999999; world.hp = 999999
		world._update_hud()
		await frames(3)
		var controller: Object = world.hud.original_main_ui_controller
		var opened: Dictionary = controller.try_open_skill_window() if controller != null and controller.has_method("try_open_skill_window") else {}
		await frames(5)
		var w: Object = controller.get("_skill_window") if controller != null else null
		if w == null or not opened.get("ok", false): continue
		mounted = true
		while w.filling(): await process_frame
		var missing: Array = []
		var quick: Array = []
		# The window builds only the rows near its scroll position: scroll down
		# the whole list and read each slot as it is built.
		var seen: Dictionary = {}
		for _step: int in 400:
			for index: Variant in w._slots:
				if seen.has(int(index)): continue
				seen[int(index)] = bool(w._slots[index].get("picture", false))
			if float(w._scroll) <= float(w._scroll_min) + 0.5: break
			w._move_scroll(-float(w.PITCH))
			await process_frame
		for index: int in range(w._records.size()):
			var record: Dictionary = w._records[index]
			var name: String = str(record.get("name", ""))
			if not seen.has(index) or not bool(seen[index]): missing.append(name if seen.has(index) else name + " (not built)")
			# The quick slot's own image call (source_main_hud._quickslot_original_image)
			# with the original slot's member and icon node, as the bindings pass it.
			var id: String = str(record.get("id", ""))
			var row: Dictionary = {"entry":{"kind":"skill","id":id,"skill_id":id},"visible_index":0,"absolute_index":0,"page_index":0,"filled":true}
			var image: Dictionary = controller._quickslot_original_image(row, {"member":QUICK_BINDINGS.SLOT_MEMBER,"node_offset":QUICK_BINDINGS.ICON,"slot_project_offset":0,"visible_index":0,"absolute_index":0,"group":0,"page_index":0})
			if not (bool(image.get("ok", false)) and (image.get("texture") is Texture2D or image.get("source_scene_descriptor") is Dictionary)):
				quick.append("%s (%s)" % [name, str(image.get("owner_result", {}).get("reason", image.get("code", "")))])
		listed[job] = w._records.size()
		if not missing.is_empty(): window_missing[job] = missing
		if not quick.is_empty(): quick_missing[job] = quick
		if controller.has_method("close_skill_window"): controller.close_skill_window()
		elif w.has_method("close"): w.close()
		await frames(3)
	evidence["listed"] = listed
	evidence["window_missing"] = window_missing
	evidence["quick_missing"] = quick_missing
	check(mounted and not listed.is_empty(), "the original skill window opens for the jobs: " + str(listed))
	check(window_missing.is_empty(), "every listed skill shows its picture in the original skill window: " + str(window_missing))
	check(quick_missing.is_empty(), "every listed skill has its picture on a quick slot: " + str(quick_missing))
	await finish(mounted)
