extends SceneTree
## One use of each kind of bag item in the actual Main (run with the original
## pack, its cooked actor pack and --fixed-fps 60): the use call itself, the
## worst frame of the next 30 frames, and the busiest frame hitch details of
## that span (save.*, hud.*, item.*, ...). Uses go through the bag/quickslot
## owner (consumable_service.try_use). Test-only; nothing is saved to disk
## unless the item's own owner saves.
## Args: --phone=1 (loader off, no screen copy: the phone's settings),
##       --reps=<per kind, default 3>, --only=<label substring>, --gap=<frames between uses, default 150>
## Saves: the build's own setting. Headless runs save synchronously; run under
## xvfb with a renderer (as the phone, worker writes):
##   xvfb-run -a godot --path <repo> --rendering-driver opengl3 --fixed-fps 60 -s res://tests/benchmark_item_use_kinds.gd -- --source523-pack=<root> --twilight-cooked-actors=<cooked> --phone=1
const QA = preload("res://tests/qa_class_selection.gd")
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
## [label, name substring of the catalog item, extra substring or ""]
const KINDS := [
	["드래곤의 다이아몬드 #549", "#m523:item:549", ""],
	["드래곤의 진주", "드래곤의 진주", ""],
	["체력 회복제", "체력 회복제", ""],
	["마력 회복제", "마력 회복제", ""],
	["속도 향상 물약(초록)", "속도 향상 물약", ""],
	["용기의 물약", "용기의 물약", ""],
	["성장 물약", "성장의 물약", ""],
	["요리", "구이", ""],
	["변신 주문서", "변신 주문서", ""],
	["순간이동 주문서", "순간이동 주문서", ""],
	["상자", "상자", ""],
	["마법서", "마법서", ""],
]
var world: Node
var log_lines: Array = []

func _initialize() -> void: call_deferred("run")

func arg(name: String, fallback: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--" + name + "="): return value.split("=", true, 1)[1]
	return fallback

func detail_snapshot() -> Dictionary:
	var out: Dictionary = {}
	for key: String in HITCH._window_details: out[key] = int(HITCH._window_details[key][0])
	return out

func _find(name_part: String) -> String:
	var best: String = ""
	if name_part.begins_with("#"): return name_part.substr(1) if world.catalog_item_by_source_id.has(name_part.substr(1)) else ""
	var ids: Array = world.catalog_item_by_source_id.keys()
	ids.sort()
	for id: Variant in ids:
		var record: Variant = world.catalog_item_by_source_id[id]
		if record is Dictionary and str(record.get("name", "")).contains(name_part) and str(record.get("slot", "")) == "consumable":
			return str(id)
	for id: Variant in ids:
		var record: Variant = world.catalog_item_by_source_id[id]
		if record is Dictionary and str(record.get("name", "")).contains(name_part): return str(id)
	return best

func run() -> void:
	if arg("phone", "0") == "1":
		preload("res://scripts/resources/sp2_background_loader.gd").enabled = false
		preload("res://scripts/animation/source_sp2_compositor.gd").screen_copy_available = false
		preload("res://scripts/ui/original_ui/source_blend.gd").screen_copy_available = false
	root.size = Vector2i(1280, 720)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for frame: int in 30: await process_frame
	if not QA.enter_game(world): print("ITEM_USE_FAIL enter"); quit(1); return
	await QA.wait_for_aden_source(self, world)
	for child: Node in world.get_children():
		if child.get_script() == preload("res://scripts/boot/frame_hitch_probe.gd"): child.set("_alive_at", 1 << 60)
	var waive: Array = world.ITEM523_TELEPORT_WAIVE.duplicate() + ["MinLevel", "LandCondition", "CompetitionDungeonLand"]
	world.content523_enter_land(4, [33265, 32412, 33269, 32416], waive)
	for frame: int in 900: await process_frame
	var saved_flags: Array = [world.background_save_enabled, world.background_transactions_enabled]
	print("ITEM_USE_SAVE_MODE ", JSON.stringify({"background_save": saved_flags[0], "background_transactions": saved_flags[1]}))
	var reps: int = int(arg("reps", "3"))
	var only: String = arg("only", "")
	for kind: Array in KINDS:
		if not only.is_empty() and not str(kind[0]).contains(only): continue
		var source_id: String = _find(str(kind[1]))
		if source_id.is_empty(): print("ITEM_USE_SKIP ", kind[0], " (not in catalog)"); continue
		var before_bag: Dictionary = world.inventory.duplicate()
		world.background_save_enabled = false
		world.background_transactions_enabled = false
		world._grant_playtest_catalog_variant(source_id, reps + 2)
		for frame: int in 30: await process_frame
		var item_name: String = ""
		for name: Variant in world.inventory:
			if int(world.inventory[name]) > int(before_bag.get(name, 0)): item_name = str(name); break
		if item_name.is_empty(): print("ITEM_USE_SKIP ", kind[0], " (grant failed #", source_id, ") playtest=", preload("res://scripts/boot/build_flags.gd").playtest(), " bag=", world.inventory.size(), " weight=", world._inventory_total_weight(), "/", world._carrying_capacity(), " msg=", world.hud.message_label.text, " log=", world.hud.log_label.get_parsed_text().right(300)); continue
		for frame: int in 30: await process_frame
		# Saves use the build's own setting (worker writes outside headless,
		# as on the phone; run under xvfb with a renderer for that).
		world.background_save_enabled = saved_flags[0]
		world.background_transactions_enabled = saved_flags[1]
		var calls: Array = []
		var worsts: Array = []
		var used: int = 0
		var details: Dictionary = {}
		for rep: int in reps:
			world.hp = maxi(1, int(world.max_hp) / 2)
			world.mp = 0
			var count: int = int(world.inventory.get(item_name, 0))
			HITCH.take_window(1)
			var started: int = Time.get_ticks_usec()
			world.consumable_service.try_use(item_name)
			calls.append(float(Time.get_ticks_usec() - started) / 1000.0)
			var worst: float = 0.0
			var last: int = Time.get_ticks_usec()
			await process_frame
			worst = float(Time.get_ticks_usec() - started) / 1000.0
			# The use's own frame: its details only.
			for key: String in HITCH._window_details: details[key] = int(details.get(key, 0)) + int(HITCH._window_details[key][0])
			last = Time.get_ticks_usec()
			for frame: int in 30:
				await process_frame
				var now: int = Time.get_ticks_usec()
				worst = maxf(worst, float(now - last) / 1000.0)
				last = now
			worsts.append(worst)
			if int(world.inventory.get(item_name, 0)) < count: used += 1
			# Travel items move the player: come back for the next use.
			world.content523_enter_land(4, [33265, 32412, 33269, 32416], waive) if str(kind[0]).contains("순간이동") else null
			for frame: int in int(arg("gap", "150")): await process_frame
		var top: Array = []
		for key: String in details: top.append([details[key], key])
		top.sort(); top.reverse()
		var parts: Array = []
		for row: Array in top.slice(0, 10): parts.append("%s:%.1f" % [row[1], float(row[0]) / 1000.0 / reps])
		calls.sort(); worsts.sort()
		print("ITEM_USE ", JSON.stringify({"kind": kind[0], "item": item_name, "source_id": source_id, "used": used, "reps": reps,
			"call_ms_median": snappedf(calls[calls.size() / 2], 0.1), "call_ms_max": snappedf(calls[-1], 0.1),
			"worst_frame_ms_median": snappedf(worsts[worsts.size() / 2], 0.1), "details_per_use_ms": ", ".join(parts)}))
	print("ITEM_USE_DONE")
	world.queue_free()
	await process_frame
	quit(0)
