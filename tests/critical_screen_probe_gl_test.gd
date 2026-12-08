extends "res://tests/critical_effect_pixels_gl_test.gd"
## Phone 2026-12-08 (seventh critical report): the game counted a critical
## effect "drawn" from node state only, so a phone GPU that put no pixel on
## screen got no notice and no record. critical_screen_probe reads the real
## screen on the device. Real Main, installed original 523 pack, phone
## configuration (no raw SP2 decoding, no screen copy, Android world render
## scale on), a real GL context (xvfb-run, --rendering-driver opengl3):
## 1. a drawn critical: the probe's screen sample says on_screen, with its
##    draw path (material, SubViewport) and the heartbeat counters;
## 2. a critical whose sprites stay "visible" for the game but are culled by
##    the renderer (visibility layer outside every viewport mask - the
##    phone's suspected class: node state drawn, no pixels): the sample says
##    blank, the HUD names it, crit_blank counts it.
## Without the pack or a GL display: SKIPPED.
const SCREEN_PROBE = preload("res://scripts/combat/critical_screen_probe.gd")

func finish_probe(skipped: bool = false) -> void:
	print("CRITICAL_SCREEN_PROBE_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"skipped":skipped,"report":report}))
	quit(0 if failures.is_empty() else 1)

func strike(boss: TwilightMonster) -> Node2D:
	var preview: Node = world.player.original_source_preview
	var known: Dictionary = {}
	for node: Variant in preview._overlay_nodes: known[node] = true
	world._deal_successful_player_hit(boss,20,true,"melee",true,false,{},false)
	for node: Variant in preview._overlay_nodes:
		if is_instance_valid(node) and not known.has(node) and node._reference_overlay_parent.get("consumer") in PREVIEW.CRITICAL_CONSUMERS: return node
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
			if mob is TwilightMonster and not (mob as TwilightMonster).dead and (best == null or (mob as Node2D).global_position.distance_to(world.player.global_position) < best.global_position.distance_to(world.player.global_position)):
				best = mob
		if best != null and best.global_position.distance_to(world.player.global_position) < 600.0: return best
		await process_frame
	return null

func probe_rows(count: int) -> bool:
	for i: int in 400:
		if world.critical_effect_probe_rows.size() >= count and not world._critical_probe_running: return true
		await process_frame
	return false

func _run() -> void:
	Engine.max_fps = 60
	EFFECT.raw_effects_in_play = false
	BACKGROUND.enabled = false
	COMPOSITOR.screen_copy_available = false
	TwilightWorldRenderScale.force_mode = 1
	SCREEN_PROBE.force = true
	if argument("--twilight-cooked-actors=").is_empty(): STORE.disabled = true
	var base: String = _pack_root()
	report["renderer"] = RenderingServer.get_current_rendering_driver_name()
	if base.is_empty() or DisplayServer.get_name() == "headless":
		print("CRITICAL_SCREEN_PROBE SKIPPED: needs --source523-pack and a GL display (xvfb-run)")
		finish_probe(true)
		return
	var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
	if root.get_node_or_null("Source523Pack") == null or not bool(root.get_node("Source523Pack").get("configured")):
		if not check(read.ok,"installed pack descriptor"):
			finish_probe()
			return
		PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base)))
	HOST.refresh()
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	if not check(await _wait_for(func() -> bool: return bool(world.get("current523_aden_play_active")), 1500),"523 play mode active"):
		finish_probe()
		return
	check(QA.enter_game(world),"game entered")
	await _wait_for(func() -> bool: return world.player.original_source_preview.installed(), 600)
	for i: int in 60: await process_frame
	world.save_timer = -100000.0
	world.level = 85
	world.player.set_auto_enabled(false)
	world.equipped_items.weapon = {"name":"probe critical 양손검","slot":"weapon","type":"양손검","atk":30}
	world._invalidate_equipment_static()
	var boss: TwilightMonster = await spawn_target()
	report["target"] = boss.monster_name if is_instance_valid(boss) else ""
	if not check(is_instance_valid(boss),"a target monster spawned"):
		finish_probe()
		return
	boss.max_hp = 1000000000; boss.hp = boss.max_hp
	boss.critical_resistance = -1000
	world.field_population.set_process(false)
	for mob: Node in world.monsters_root.get_children():
		if mob is TwilightMonster:
			mob.set_physics_process(false); mob.set_process(false); (mob as TwilightMonster).attack_power = 0
	if world.death_recovery.blocked(): world.death_recovery.resurrect()
	world.hp = world.max_hp
	check(_stand_near(world.field_map.world_to_cell(boss.global_position)),"stand next to the boss")
	for i: int in 90:
		world.hp = world.max_hp
		await process_frame
	world.player.set_physics_process(false)
	for i: int in 10: await process_frame
	# 1. A drawn critical.
	var overlay: Node2D = strike(boss)
	if not check(overlay != null,"a critical effect was spawned: "+str(world.last_monster_hit_feedback)):
		finish_probe()
		return
	check(await probe_rows(1),"the screen probe finished its first sample")
	var first: Dictionary = world.critical_effect_probe_rows[0] if not world.critical_effect_probe_rows.is_empty() else {}
	report["drawn"] = first
	check(first.get("verdict") == "on_screen","a drawn critical is on screen: %s %s/%s" % [str(first.get("verdict")),str(first.get("changed")),str(first.get("area"))])
	check(first.get("render_scale") == true and str(first.get("draw","")).contains("SubViewport"),"the sample names the render-scale path: "+str(first.get("draw","")))
	check(first.get("sprites") is Array and not (first.sprites as Array).is_empty() and (first.sprites[0] as Dictionary).has("material"),"the sample records each sprite's material")
	var fields: Dictionary = world.critical_fields()
	report["fields_1"] = fields
	check(int(fields.crit_n) >= 1 and int(fields.crit_fx) >= 1 and int(fields.crit_blank) == 0 and int(fields.crit_probe) == 1,"heartbeat counters: "+str(fields))
	check(str(fields.get("crit_probe_last","")).begins_with("on_screen"),"heartbeat names the last sample")
	var heartbeat: Dictionary = load("res://scripts/boot/frame_hitch_probe.gd").world_fields(world)
	check(heartbeat.has("crit_n") and heartbeat.has("crit_blank"),"the performance heartbeat carries the critical counters")
	for i: int in 30: await process_frame
	# 2. Node state drawn, renderer culls every sprite.
	world.hud.message_label.text = ""
	world._critical_effect_report_msec = -1000000
	overlay = strike(boss)
	if not check(overlay != null,"a second critical effect was spawned"):
		finish_probe()
		return
	# Every effect sprite (they are top-level: the overlay's own layer does
	# not reach them) is outside every viewport's canvas_cull_mask.
	for sprite: Sprite2D in SCREEN_PROBE._sprites(overlay): sprite.visibility_layer = 0
	check(await probe_rows(2),"the screen probe finished its second sample")
	var second: Dictionary = world.critical_effect_probe_rows[1] if world.critical_effect_probe_rows.size() > 1 else {}
	report["culled"] = second
	check(second.get("verdict") == "blank","a culled critical is blank on screen: %s %s/%s" % [str(second.get("verdict")),str(second.get("changed")),str(second.get("area"))])
	check(second.get("sprites") is Array and not (second.sprites as Array).is_empty() and not bool((second.sprites[0] as Dictionary).get("scaled_draws",true)),"the sample shows the sprite is outside the SubViewport mask")
	check(int(world.critical_effect_gpu_blank) == 1,"crit_blank counts it")
	check(str(world.hud.message_label.text).contains("화면에 픽셀이 나오지 않음"),"the HUD names it: "+str(world.hud.message_label.text))
	# 3. Only SAMPLES per run.
	for i: int in 30: await process_frame
	strike(boss)
	for i: int in 120: await process_frame
	check(world.critical_effect_probe_rows.size() == SCREEN_PROBE.SAMPLES,"no further samples after %d" % SCREEN_PROBE.SAMPLES)
	world.queue_free()
	await process_frame
	finish_probe()
