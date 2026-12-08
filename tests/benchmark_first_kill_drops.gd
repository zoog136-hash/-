extends SceneTree
## First kill of each monster kind after a real Land entry in the actual Main
## (original pack). Enters a Land under the shown loading cover, waits
## --idle frames in play, then kills one live monster of each distinct
## original NPC (nearest first, --gap frames apart) and prints that kill
## frame's drop.* / kill.* frame hitch details, plus the entry's drop prewarm
## and preadmit summaries. Test-only: nothing is saved.
## --levelups=N: N consecutive level-up kills, each frame's level.* details
## and the next frame.
## Args: --phone=1 (loader off, no screen copy: the phone's settings),
##       --land=<LandID, default 22792 오만의 탑 1층>, --idle=<frames, default 180>,
##       --kinds=<max kinds, default 8>, --gap=<frames between kills, default 30>
##   xvfb-run -a godot --path <repo> --rendering-driver opengl3 --fixed-fps 60 -s res://tests/benchmark_first_kill_drops.gd -- --source523-pack=<root> --twilight-cooked-actors=<cooked> --phone=1
const QA = preload("res://tests/qa_class_selection.gd")
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
var world: Node

func _initialize() -> void: call_deferred("run")

func arg(name: String, fallback: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--" + name + "="): return value.split("=", true, 1)[1]
	return fallback

func window(prefixes: Array) -> Dictionary:
	var result: Dictionary = {}
	for key: String in HITCH._window_details:
		for prefix: String in prefixes:
			if key.begins_with(prefix):
				var row: Array = HITCH._window_details[key]
				result[key] = snappedf(float(row[0]) / 1000.0, 0.1)
				break
	return result

func run() -> void:
	if arg("phone", "0") == "1":
		preload("res://scripts/resources/sp2_background_loader.gd").enabled = false
		preload("res://scripts/animation/source_sp2_compositor.gd").screen_copy_available = false
		preload("res://scripts/ui/original_ui/source_blend.gd").screen_copy_available = false
	root.size = Vector2i(1280, 720)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for frame: int in 30: await process_frame
	if not QA.enter_game(world): print("FIRST_KILL_FAIL enter"); quit(1); return
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -100000
	for child: Node in world.get_children():
		if child.get_script() == preload("res://scripts/boot/frame_hitch_probe.gd"): child.set("_alive_at", 1 << 60)
	for frame: int in 120: await process_frame
	var land: int = int(arg("land", "22792"))
	var best: Array = []
	var best_area: int = -1
	for territory: Dictionary in DEF.related("Territories", "LandID", land):
		var box: Array = [int(territory.get("StartX", 0)), int(territory.get("StartY", 0)), int(territory.get("EndX", 0)), int(territory.get("EndY", 0))]
		var area: int = (box[2] - box[0]) * (box[3] - box[1])
		if area > best_area and box[2] >= box[0] and box[3] >= box[1]: best = box; best_area = area
	# --x/--y: arrive at that source point instead of the largest Territory.
	if arg("x", "") != "": best = [int(arg("x", "0")) - 2, int(arg("y", "0")) - 2, int(arg("x", "0")) + 2, int(arg("y", "0")) + 2]
	var waive: Array = world.ITEM523_TELEPORT_WAIVE.duplicate() + ["MinLevel", "LandCondition", "CompetitionDungeonLand"]
	# --mode=cover (shown loading cover), direct (no cover: a travel scroll's
	# content523_enter_land) or stay (no travel: the boot map's first kills).
	var mode: String = arg("mode", "cover")
	var entered: Variant = {}
	if mode == "cover": entered = await world.run_dungeon_loading(Callable(world, "content523_enter_land_loading").bind(land, best, waive, {}))
	elif mode == "direct": entered = world.content523_enter_land(land, best, waive)
	var population: Variant = world.get("field_population")
	print("FIRST_KILL_ENTRY ", JSON.stringify({"land": land, "mode": mode, "result": entered,
		"drop_prewarm": population.get("last_drop_prewarm") if population != null else null, "preadmit": population.get("last_preadmit") if population != null else null}))
	var idle_hitch: Dictionary = {}
	HITCH.take_window(1)
	for frame: int in int(arg("idle", "180")):
		world.hp = world.max_hp
		await process_frame
	idle_hitch = window(["drop.", "spawn.", "pop."])
	print("FIRST_KILL_IDLE ", JSON.stringify(idle_hitch))
	var killed: Dictionary = {}
	var rows: Array = []
	for round_index: int in int(arg("kinds", "8")):
		var target: Variant = null
		var best_distance: float = INF
		for slot: Dictionary in population.slots:
			var monster: Variant = slot.get("monster")
			if not is_instance_valid(monster) or monster.dead or not monster.visible: continue
			var npc: int = int(monster.loot_source_identity.get("source_npc_id", -1))
			if npc < 0 or killed.has(npc): continue
			var distance: float = (monster as Node2D).global_position.distance_to(world.player.global_position)
			if distance < best_distance: best_distance = distance; target = monster
		if target == null: break
		var npc_id: int = int(target.loot_source_identity.get("source_npc_id", -1))
		killed[npc_id] = true
		var cached_before: bool = DROPS.membership_cached(npc_id)
		var builds: int = DROPS.membership_builds
		world.hp = world.max_hp
		HITCH.take_window(1)
		var started: int = Time.get_ticks_usec()
		target.take_damage(int(target.hp) + 1)
		var call_ms: float = float(Time.get_ticks_usec() - started) / 1000.0
		await process_frame
		var frame_ms: float = float(Time.get_ticks_usec() - started) / 1000.0
		var detail: Dictionary = window(["drop.", "kill."])
		if frame_ms > 100.0:
			var heavy: Dictionary = {}
			for key: String in HITCH._window_details:
				if int(HITCH._window_details[key][0]) >= 2000: heavy[key] = snappedf(float(HITCH._window_details[key][0]) / 1000.0, 0.1)
			detail["heavy"] = heavy
		rows.append({"npc": npc_id, "name": str(target.monster_name), "cached_before": cached_before, "membership_built": DROPS.membership_builds - builds,
			"call_ms": snappedf(call_ms, 0.1), "frame_ms": snappedf(frame_ms, 0.1), "detail": detail})
		print("FIRST_KILL ", JSON.stringify(rows[-1]))
		for frame: int in int(arg("gap", "30")):
			world.hp = world.max_hp
			await process_frame
	print("FIRST_KILL_DONE ", rows.size())
	# --levelups=N: N kills that each cross one level (experience set just
	# below the next level first); prints each level-up frame's level.* cost.
	for index: int in int(arg("levelups", "0")):
		var victim: Variant = null
		for slot: Dictionary in population.slots:
			var monster: Variant = slot.get("monster")
			if is_instance_valid(monster) and not monster.dead and monster.visible: victim = monster; break
		if victim == null: break
		world.experience = maxi(int(world.experience), int(world.exp_need) - 1)
		var level_before: int = int(world.level)
		HITCH.take_window(1)
		var began: int = Time.get_ticks_usec()
		victim.take_damage(int(victim.hp) + 1)
		await process_frame
		var spent: float = float(Time.get_ticks_usec() - began) / 1000.0
		var first: Dictionary = window(["level.", "kill.level", "kill.total", "ui.window"])
		var first_heavy: Dictionary = {}
		for key: String in HITCH._window_details:
			if int(HITCH._window_details[key][0]) >= 2000: first_heavy[key] = snappedf(float(HITCH._window_details[key][0]) / 1000.0, 0.1)
		first["heavy"] = first_heavy
		var sections: Dictionary = {}
		for key: String in HITCH._window_sections: sections[key] = snappedf(float(HITCH._window_sections[key]) / 1000.0, 0.1)
		first["sections"] = sections
		HITCH.take_window(1)
		var next_started: int = Time.get_ticks_usec()
		await process_frame
		var next_ms: float = float(Time.get_ticks_usec() - next_started) / 1000.0
		var heavy: Dictionary = {}
		for key: String in HITCH._window_details:
			if int(HITCH._window_details[key][0]) >= 2000: heavy[key] = snappedf(float(HITCH._window_details[key][0]) / 1000.0, 0.1)
		print("LEVEL_UP ", JSON.stringify({"from": level_before, "to": int(world.level), "frame_ms": snappedf(spent, 0.1), "detail": first, "next_frame_ms": snappedf(next_ms, 0.1), "next_heavy": heavy, "workspace": world.hud.workspace.visible}))
		world.hud._close_workspace() if world.hud.has_method("_close_workspace") else null
		for frame: int in 60:
			world.hp = world.max_hp
			await process_frame
	world.queue_free()
	await process_frame
	quit(0)
