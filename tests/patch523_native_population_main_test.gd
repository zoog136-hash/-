extends SceneTree
## The original population of 아덴 on actual Main: an ordinary monster stands in
## its own hunting ground with its original body and the checked latest523
## definition; drawing it changes no save; beaten, it leaves its place free, and
## the same place brings a new one with its body back.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PROFILE = preload("res://tests/pack_profile.gd")
const POLICY = preload("res://scripts/monsters/patch523_spawn_policy.gd")
const POPULATION = preload("res://scripts/maps/field_population.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var world: TwilightWorld

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("PATCH523_NATIVE_MAIN_FAIL: ", label)
	return ok

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var installed: bool = PROFILE.pack_configured()
	if installed: await play()
	print("PATCH523_NATIVE_POPULATION_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, installed, "the original population on actual Main")))
	quit(0 if failures.is_empty() else 1)

func keep_alive() -> void:
	if is_instance_valid(world): world.hp = 1000000

func until(seconds: float, ready: Callable) -> bool:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		if ready.call(): return true
		await process_frame
	return ready.call()

## The original body is on screen: its picture is chosen and drawn, and the old
## silhouette is hidden.
func drawn(monster: Variant) -> bool:
	if not is_instance_valid(monster) or monster.dead or monster.source_view_withheld(): return false
	var view: Variant = monster.source_m_view
	return is_instance_valid(view) and view.visible and int(view.selection_status.get("sprite_id", -1)) > 0 and view.displayed_body_bounds().has_area() and not monster.sprite.visible

func ordinary(slot: Dictionary) -> bool:
	return str(slot.region.get("mode", "normal")) == "normal" and slot.region.has("source_rect") and not slot.region.has("hotspot") and not slot.region.has("hidden_monster") and not slot.region.has("source_open_windows")

func ground(slot: Dictionary) -> Vector2:
	var field: Object = world.field_map
	var landing: Dictionary = field.nearest_clear_point(field.coordinates.to_world(Vector2((slot.region.source_rect as Rect2i).get_center())), 32, func(p: Vector2) -> bool: return not field.is_safe(p))
	return landing.position if landing.get("ok", false) else Vector2.INF

func play() -> void:
	root.size = Vector2i(1280, 720)
	check(POLICY.settings().enabled, "the latest523 definitions are on")
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -1000000.0
	if not check(QA.enter_game(world, "기사"), "actual Main starts"): return
	await QA.wait_for_aden_source(self, world)
	world.level = 99
	# An AI user would beat the monster while it is looked at.
	world.ui_preferences["ai_users_enabled"] = false
	world.ai_users.clear_actors()
	world.player.set_auto_enabled(false)
	physics_frame.connect(keep_alive)
	process_frame.connect(keep_alive)
	var population: Node = world.field_population
	var tried: Dictionary = {}
	var done: int = 0
	for slot: Dictionary in population.slots:
		if done == 3 or tried.size() == 12: break
		if not ordinary(slot): continue
		var kinds: String = str(slot.region.get("monster_types", slot.region.id))
		if tried.has(kinds): continue
		var at: Vector2 = ground(slot)
		if not at.is_finite(): continue
		tried[kinds] = true
		if not await world.prepare_map_point(at): continue
		world.player.global_position = at
		world.player.clear_click_path()
		world.refresh_map_after_jump()
		if not check(await until(25.0, func() -> bool: return drawn(slot.monster)), "%s: its place fills with the original body" % kinds): continue
		await life(slot, kinds)
		done += 1
	check(done == 3, "three kinds of ordinary monsters were met: %d of %s" % [done, str(tried.keys())])

func life(slot: Dictionary, kinds: String) -> void:
	var monster: TwilightMonster = slot.monster
	monster.set_physics_process(false)
	var npc: int = monster.source_m_npc_id
	var sprite: int = int(monster.source_m_view.selection_status.get("sprite_id", 0))
	var admission: Dictionary = monster.get_meta("patch523_spawn_admission", {})
	check(npc > 0 and admission.get("snapshot") == "patch523" and admission.get("manifest_sha256") == POLICY.settings().sha, "%s: it stands by the checked latest523 definition" % kinds)
	check((slot.region.source_rect as Rect2i).grow(1).has_point(Vector2i(world.field_map.coordinates.to_source(monster.global_position).floor())), "%s: inside its original ground" % kinds)
	var region: String = JSON.stringify(slot.region)
	check(world._save_game(true) == OK, "%s: saved" % kinds)
	var saved: String = FileAccess.get_sha256(world.save_path())
	for i: int in 60: await process_frame
	check(FileAccess.get_sha256(world.save_path()) == saved, "%s: drawing it writes no save" % kinds)
	if not check(is_instance_valid(monster) and slot.monster == monster and not monster.dead, "%s: it still stands there" % kinds): return
	var beaten: int = monster.get_instance_id()
	monster.take_damage(monster.hp + 1)
	check(monster.dead and slot.monster == null, "%s: beaten, it leaves its place" % kinds)
	check(float(slot.remaining) > 0.0 and float(slot.remaining) <= POPULATION.HUNT_RESPAWN_SECONDS, "%s: the place waits the field's %s s: %s" % [kinds, POPULATION.HUNT_RESPAWN_SECONDS, slot.remaining])
	var since: int = Time.get_ticks_msec()
	check(await until(20.0, func() -> bool: return drawn(slot.monster)) and slot.monster.source_m_npc_id == npc, "%s: the place brings the same kind back with its original body" % kinds)
	check(JSON.stringify(slot.region) == region, "%s: its ground, count and return time stay" % kinds)
	evidence[kinds] = {"npc":npc, "sprite":sprite, "back_ms":Time.get_ticks_msec() - since, "same_actor":is_instance_valid(slot.monster) and slot.monster.get_instance_id() == beaten}
