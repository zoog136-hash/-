extends "res://tests/critical_effect_pixels_gl_test.gd"
## 523.1868 report (T232641Z): crit_blank 2 of 2 screen samples (0 on
## 1854/1856), the same shared Critical (16019, cooked) through the Android
## render scale. critical_screen_probe compared only the final root picture,
## which is the world under every CanvasLayer: an effect drawn under an opaque
## window or HUD panel changed no root pixel and was told "blank" like an
## effect the GPU never drew. Real Main, installed original 523 pack, phone
## configuration (no raw SP2 decoding, no screen copy, render scale on), a real
## GL context (xvfb-run, --rendering-driver opengl3). The shared Critical is
## spawned through the game's own combat-result path next to the player and
## watched like a struck critical (world._watch_critical_overlay):
## 1. nothing over it: on_screen;
## 2. under an opaque full-screen CanvasLayer panel (an original UI window
##    over the field): covered - drawn in the world picture, hidden on screen;
##    not blank, no HUD notice, its sample is given back;
## 3. its sprites outside every viewport mask (node state drawn, renderer
##    culls it): still blank, missing from the world picture too.
## Without the pack or a GL display: SKIPPED.
const SCREEN_PROBE = preload("res://scripts/combat/critical_screen_probe.gd")

func finish_covered(skipped: bool = false) -> void:
	print("CRITICAL_SCREEN_PROBE_COVERED_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"skipped":skipped,"report":report}))
	quit(0 if failures.is_empty() else 1)

## Spawns the shared original Critical near the player and returns the
## probe row it gave (up to 4 tries while it gives no verdict).
func sampled(cull: bool) -> Dictionary:
	var from: int = world.critical_effect_probe_rows.size()
	var preview: Node = world.player.original_source_preview
	for attempt: int in 4:
		for i: int in 400:
			if not world._critical_probe_running: break
			await process_frame
		var known: Dictionary = {}
		for node: Variant in preview._overlay_nodes: known[node] = true
		if not world._play_original_combat_result("critical", world.player.global_position + Vector2(48, -56)): continue
		var spawned: Array = []
		for node: Variant in preview._overlay_nodes:
			if is_instance_valid(node) and not known.has(node): spawned.append(node)
		if spawned.is_empty(): continue
		if cull:
			for overlay: Node2D in spawned:
				for sprite: Sprite2D in SCREEN_PROBE._sprites(overlay): sprite.visibility_layer = 0
		world._watch_critical_overlay()
		await process_frame
		for i: int in 400:
			if not world._critical_probe_running: break
			await process_frame
		var rows: Array = world.critical_effect_probe_rows
		for index: int in range(from, rows.size()):
			if rows[index].get("verdict") in ["on_screen", "blank", "covered"]: return rows[index]
		for i: int in 30: await process_frame
	return {}

func _summary(row: Dictionary) -> String:
	return "%s screen %s-%s/%s world %s-%s/%s" % [str(row.get("verdict")), str(row.get("changed")), str(row.get("control_changed")), str(row.get("area")),
		str(row.get("world_changed")), str(row.get("world_control_changed")), str(row.get("world_area"))]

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
		print("CRITICAL_SCREEN_PROBE_COVERED SKIPPED: needs --source523-pack and a GL display (xvfb-run)")
		finish_covered(true)
		return
	var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
	if root.get_node_or_null("Source523Pack") == null or not bool(root.get_node("Source523Pack").get("configured")):
		if not check(read.ok,"installed pack descriptor"):
			finish_covered()
			return
		PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base)))
	HOST.refresh()
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	if not check(await _wait_for(func() -> bool: return bool(world.get("current523_aden_play_active")), 1500),"523 play mode active"):
		finish_covered()
		return
	check(QA.enter_game(world),"game entered")
	await _wait_for(func() -> bool: return world.player.original_source_preview.installed(), 600)
	for i: int in 60: await process_frame
	world.save_timer = -100000.0
	world.player.set_auto_enabled(false)
	world.field_population.set_process(false)
	for mob: Node in world.monsters_root.get_children():
		if mob is TwilightMonster:
			mob.set_physics_process(false); mob.set_process(false); (mob as TwilightMonster).attack_power = 0
	world.player.set_physics_process(false)
	for i: int in 30: await process_frame
	# 1. Drawn, nothing over it.
	var first: Dictionary = await sampled(false)
	report["drawn"] = first
	check(first.get("verdict") == "on_screen","a drawn critical is on screen: " + _summary(first))
	check(int(first.get("world_changed",-1)) >= 0 and int(first.get("world_area",0)) > 0,"the sample also reads the world picture: " + _summary(first))
	check(int(world.critical_effect_probe_started) == 1,"one sample used")
	for i: int in 30: await process_frame
	# 2. Drawn, under an opaque panel above the world.
	world.hud.message_label.text = ""
	world._critical_effect_report_msec = -1000000
	var cover := CanvasLayer.new()
	cover.layer = 90
	var panel := ColorRect.new()
	panel.color = Color(0.12, 0.1, 0.08, 1.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.add_child(panel)
	root.add_child(cover)
	for i: int in 3: await process_frame
	var covered: Dictionary = await sampled(false)
	cover.queue_free()
	report["covered"] = covered
	check(covered.get("verdict") == "covered","a critical under an opaque panel is covered, not blank: " + _summary(covered))
	check(int(world.critical_effect_gpu_blank) == 0 and world.get("critical_effect_covered") == 1,"crit_blank stays 0, crit_covered counts it: %d/%s" % [int(world.critical_effect_gpu_blank),str(world.get("critical_effect_covered"))])
	check(int(world.critical_effect_probe_started) == 1,"a covered sample gives its sample back: %d" % int(world.critical_effect_probe_started))
	check(not str(world.hud.message_label.text).contains("화면에 픽셀이 나오지 않음"),"no missing-effect notice for a covered effect: "+str(world.hud.message_label.text))
	check(int(world.critical_fields().get("crit_covered",-1)) == 1,"the heartbeat carries crit_covered")
	for i: int in 30: await process_frame
	# 3. Node state drawn, renderer culls every sprite.
	world.hud.message_label.text = ""
	world._critical_effect_report_msec = -1000000
	var culled: Dictionary = await sampled(true)
	report["culled"] = culled
	check(culled.get("verdict") == "blank","a culled critical is still blank: " + _summary(culled))
	check(int(culled.get("world_changed",-1)) >= 0 and int(culled.get("world_changed",0)) - int(culled.get("world_control_changed",0)) < maxi(SCREEN_PROBE.MIN_CHANGED,int(int(culled.get("world_area",0)) * SCREEN_PROBE.MIN_SHARE)),"a culled effect is missing from the world picture too: " + _summary(culled))
	check(int(world.critical_effect_gpu_blank) == 1,"crit_blank counts it")
	check(str(world.hud.message_label.text).contains("화면에 픽셀이 나오지 않음"),"the HUD names it: "+str(world.hud.message_label.text))
	world.queue_free()
	await process_frame
	finish_covered()
