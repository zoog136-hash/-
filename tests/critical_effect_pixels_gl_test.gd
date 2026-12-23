extends "res://tests/auto_hunt_busy_field_profile_test.gd"
## Phone 2026-12-08 (sixth critical report): does a critical effect put real
## pixels on the screen? The other critical tests read node state only (the
## headless dummy renderer draws nothing). This one needs a real GL context
## (xvfb-run, --rendering-driver opengl3; the project's Compatibility
## renderer) and the installed original 523 pack (--source523-pack=<root>),
## with the phone configuration: no raw SP2 decoding in play, no screen copy,
## the Android world render scale (SubViewport) on, criticals built from the
## installed bank (no cooked pack unless --twilight-cooked-actors=<dir>).
## Real Main: a boss of a boss region next to the player, frozen; one frame
## without an effect is read back, then a critical is struck through the
## normal hit path (_deal_successful_player_hit -> take_damage -> the
## critical effect) and every following frame is read back from the actual
## root viewport. Inside the effect's screen box the changed pixels are
## counted against the frame before; a box of the same size elsewhere is the
## noise control. PNGs of the boxes are written to --pixels-out=<dir>.
## Without the pack or without a GL renderer it reports skipped.
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const COMPOSITOR = preload("res://scripts/animation/source_sp2_compositor.gd")
const BACKGROUND = preload("res://scripts/resources/sp2_background_loader.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
## A pixel counts as changed when any channel moved by more than this.
const DELTA: float = 0.08
var report: Dictionary = {}

func finish_pixels(skipped: bool = false) -> void:
	print("CRITICAL_EFFECT_PIXELS_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"skipped":skipped,"report":report}))
	quit(0 if failures.is_empty() else 1)

func argument(prefix: String) -> String:
	for item: String in OS.get_cmdline_user_args():
		if item.begins_with(prefix): return item.trim_prefix(prefix)
	return ""

func changed(before: Image, after: Image, box: Rect2i) -> int:
	var count: int = 0
	for y: int in range(box.position.y, box.end.y):
		for x: int in range(box.position.x, box.end.x):
			var a: Color = before.get_pixel(x, y)
			var b: Color = after.get_pixel(x, y)
			if absf(a.r - b.r) > DELTA or absf(a.g - b.g) > DELTA or absf(a.b - b.b) > DELTA: count += 1
	return count

func screen_box(overlay: Node2D, size: Vector2i) -> Rect2i:
	var bounds := Rect2()
	for sprite: Variant in overlay._layers + overlay._cooked_sprites + overlay._effect_nodes.values() + overlay._composite_nodes.values():
		if not sprite is Sprite2D or not is_instance_valid(sprite) or (sprite as Sprite2D).texture == null: continue
		var rect: Rect2 = (sprite as Sprite2D).get_global_transform_with_canvas() * (sprite as Sprite2D).get_rect()
		bounds = bounds.merge(rect) if bounds.has_area() else rect
	var box := Rect2i(bounds.position.floor(), bounds.size.ceil())
	return box.intersection(Rect2i(Vector2i.ZERO, size))

func spawn_boss() -> TwilightMonster:
	for slot: Dictionary in world.field_population.slots:
		if str(slot.region.get("mode","")) != "boss": continue
		for _attempt: int in 120:
			if is_instance_valid(slot.get("monster")) and not slot.monster.dead: return slot.monster
			slot.erase("patch523_spawn_hold")
			slot.erase("retry_queued")
			slot.remaining = 0.0
			world.field_population._spawn_slot(slot)
			await process_frame
	return null

## A boss of a boss region when one spawns; else (aden_world may have no
## active boss region) the nearest field monster after walking into the
## busiest normal territory, as android_critical_effect_field_main_test does.
## Only its spot on screen matters.
func spawn_target() -> TwilightMonster:
	var boss: TwilightMonster = await spawn_boss()
	if is_instance_valid(boss): return boss
	var by_rect: Dictionary = {}
	for slot: Dictionary in world.field_population.slots:
		var region: Dictionary = slot.region
		if not region.get("source_rect") is Rect2i or str(region.get("mode","")) == "boss": continue
		var rect: Rect2i = region.source_rect
		if rect.get_area() > 6000: continue
		by_rect[rect] = int(by_rect.get(rect,0)) + 1
	var busiest := Rect2i()
	for rect: Rect2i in by_rect:
		if int(by_rect[rect]) > int(by_rect.get(busiest,0)): busiest = rect
	if not busiest.has_area() or not _stand_near(busiest.get_center() - world.field_map.coordinates.origin): return null
	for i: int in 900:
		var best: TwilightMonster = null
		for mob: Node in world.monsters_root.get_children():
			# An AI user is a TwilightMonster too, but a hit on one draws no critical effect.
			if mob is TwilightMonster and not (mob as TwilightMonster).dead and not bool(mob.get_meta("is_player_combatant",false)) and (best == null or (mob as Node2D).global_position.distance_to(world.player.global_position) < best.global_position.distance_to(world.player.global_position)):
				best = mob
		if best != null and best.global_position.distance_to(world.player.global_position) < 600.0: return best
		await process_frame
	return null

func _run() -> void:
	Engine.max_fps = 60
	EFFECT.raw_effects_in_play = false
	BACKGROUND.enabled = false
	COMPOSITOR.screen_copy_available = false
	TwilightWorldRenderScale.force_mode = 1
	if argument("--twilight-cooked-actors=").is_empty(): STORE.disabled = true
	var base: String = _pack_root()
	var renderer: String = RenderingServer.get_current_rendering_driver_name()
	report["renderer"] = renderer
	report["adapter"] = RenderingServer.get_video_adapter_name()
	if base.is_empty() or DisplayServer.get_name() == "headless":
		print("CRITICAL_EFFECT_PIXELS SKIPPED: needs --source523-pack and a GL display (xvfb-run)")
		finish_pixels(true)
		return
	var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
	if root.get_node_or_null("Source523Pack") == null or not bool(root.get_node("Source523Pack").get("configured")):
		if not check(read.ok,"installed pack descriptor"):
			finish_pixels()
			return
		PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base)))
	HOST.refresh()
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	if not check(await _wait_for(func() -> bool: return bool(world.get("current523_aden_play_active")), 1500),"523 play mode active"):
		finish_pixels()
		return
	check(QA.enter_game(world),"game entered")
	await _wait_for(func() -> bool: return world.player.original_source_preview.installed(), 600)
	for i: int in 60: await process_frame
	world.save_timer = -100000.0
	world.level = 85
	world.player.set_auto_enabled(false)
	# --pixels-weapon=<family> (default 양손검; 도끼 draws a cooked track when
	# the cooked pack is given).
	var family: String = argument("--pixels-weapon=")
	if family.is_empty(): family = "양손검"
	report["weapon"] = family
	world.equipped_items.weapon = {"name":"pixel critical "+family,"slot":"weapon","type":family,"atk":30}
	world._invalidate_equipment_static()
	var boss: TwilightMonster = await spawn_target()
	if not check(is_instance_valid(boss),"a target monster spawned"):
		finish_pixels()
		return
	report["boss"] = boss.monster_name
	boss.max_hp = 1000000000; boss.hp = boss.max_hp
	boss.critical_resistance = -1000
	# Nothing moves or strikes: only the critical changes the picture.
	world.field_population.set_process(false)
	for mob: Node in world.monsters_root.get_children():
		if mob is TwilightMonster:
			mob.set_physics_process(false); mob.set_process(false); (mob as TwilightMonster).attack_power = 0
	# A shared profile may have saved a dead hunter: bring it back first.
	if world.death_recovery.blocked(): world.death_recovery.resurrect()
	world.hp = world.max_hp
	check(_stand_near(world.field_map.world_to_cell(boss.global_position)),"stand next to the boss")
	report["player_alive"] = not world.death_recovery.blocked()
	# The world layer only: every HUD/menu CanvasLayer is hidden.
	for node: Node in world.find_children("*","CanvasLayer",true,false):
		if node.name != "WorldRenderScaleDisplay": (node as CanvasLayer).visible = false
	for i: int in 90:
		world.hp = world.max_hp
		await process_frame
	world.player.set_physics_process(false)
	for i: int in 10: await process_frame
	await RenderingServer.frame_post_draw
	var before: Image = root.get_texture().get_image()
	var size: Vector2i = before.get_size()
	report["screen"] = [size.x, size.y]
	var preview: Node = world.player.original_source_preview
	var known: Dictionary = {}
	for node: Variant in preview._overlay_nodes: known[node] = true
	world._deal_successful_player_hit(boss,20,true,"melee",true,false,{},false)
	check(bool(world.last_monster_hit_feedback.get("critical",false)),"the hit is a critical")
	var overlay: Node2D = null
	for node: Variant in preview._overlay_nodes:
		if is_instance_valid(node) and not known.has(node) and node._reference_overlay_parent.get("consumer") in PREVIEW.CRITICAL_CONSUMERS: overlay = node
	if not check(overlay != null,"a critical effect was spawned: "+str(world.last_monster_hit_feedback)):
		finish_pixels()
		return
	report["sprite"] = int(overlay.reference_bank_status.get("source_actor_id",-1))
	report["cooked"] = overlay._cooked != null
	var out_dir: String = argument("--pixels-out=")
	var frames: Array = []
	var best: int = 0
	for index: int in 24:
		if not is_instance_valid(overlay) or overlay.is_queued_for_deletion(): break
		await RenderingServer.frame_post_draw
		if not is_instance_valid(overlay): break
		var box: Rect2i = screen_box(overlay, size)
		if not box.has_area():
			frames.append({"frame":index,"box":"off screen"})
			continue
		var image: Image = root.get_texture().get_image()
		var control := Rect2i(Vector2i(8, 8), box.size).intersection(Rect2i(Vector2i.ZERO, size))
		var hit: int = changed(before, image, box)
		var noise: int = changed(before, image, control)
		frames.append({"frame":index,"box":[box.position.x,box.position.y,box.size.x,box.size.y],"changed":hit,"area":box.get_area(),"control_changed":noise})
		best = maxi(best, hit - noise)
		if not out_dir.is_empty() and hit > 0:
			DirAccess.make_dir_recursive_absolute(out_dir)
			image.get_region(box.grow(24).intersection(Rect2i(Vector2i.ZERO, size))).save_png(out_dir.path_join("critical_%02d.png" % index))
			image.save_png(out_dir.path_join("screen_%02d.png" % index))
		await process_frame
	if not out_dir.is_empty(): before.save_png(out_dir.path_join("screen_before.png"))
	report["frames"] = frames
	report["best_changed_minus_noise"] = best
	check(best >= 50,"the critical effect put real pixels on screen (best frame %d changed pixels above noise)" % best)
	world.queue_free()
	await process_frame
	finish_pixels()
