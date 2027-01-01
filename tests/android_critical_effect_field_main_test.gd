extends "res://tests/auto_hunt_busy_field_profile_test.gd"
## Critical effects on the phone's real play path, end to end (2026-12-07,
## fifth report: "질풍의 샤스키에게 720 근거리 피해 CRITICAL" in the combat log
## during auto-hunt against a boss, no critical effect on screen and no
## "크리티컬 효과를 표시하지 못했습니다" notice).
##
## Phone configuration: the installed original 523 pack (the same extracted
## layout user://source523 holds, given with --source523-pack), effects
## cooked-only with no raw SP2 decoding in play, no SP2 background loader, no
## screen copy, the Android world render scale (SubViewport) on, and the r6
## cooked actor subset (--twilight-cooked-actors=<dir>, optional; without it
## no cooked pack at all). Frames are made phone-slow: every third frame takes
## an extra 150 ms (the phone's hit / HUD publish frames), the others 15 ms.
##
## Real Main boots on the 523 Land, enters the game, walks into the busiest
## territory, spawns a boss of a boss region through the population and turns
## AUTO on through the HUD button. Criticals are forced (target critical
## resistance) for melee normal attacks in auto-hunt against field monsters
## and the boss, and ranged / magic hits against the boss go through the same
## hit path. Every critical must report its original effect drawn, the effect
## node must draw above monster bodies and skill effects, and on the slow
## frames it must still put every one of its authored frames on screen. A
## critical whose effect cannot be seen (here: drawn under a hidden player)
## must name it on the HUD.
## Without --source523-pack it reports skipped.
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const COMPOSITOR = preload("res://scripts/animation/source_sp2_compositor.gd")
const BACKGROUND = preload("res://scripts/resources/sp2_background_loader.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const NOTICE := "크리티컬 효과를 표시하지 못했습니다"

var tracked: Array[Dictionary] = []
var seen: Dictionary = {}
var slow_frames: bool = true
var frame_index: int = 0
## Boss phase: monsters are stopped every frame, but the population wakes the
## boss again and its original attack rows (#2323) do not read attack_power
## (up to 2,626 HP in one slow frame, 2026-12-24). A dead hunter cannot attack,
## so in this phase the HP is refilled before every physics step as well.
var freeze_monsters: bool = false

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ANDROID_CRITICAL_EFFECT_FIELD_MAIN_FAIL: " + label)
	return ok

func finish(code: int) -> void:
	print("ANDROID_CRITICAL_EFFECT_FIELD_MAIN_RESULT ", JSON.stringify({"result":"PASS" if failures.is_empty() and code == 0 else "FAIL","checks":checks,"failures":failures}))
	quit(code)

func argument(prefix: String) -> String:
	for item: String in OS.get_cmdline_user_args():
		if item.begins_with(prefix): return item.trim_prefix(prefix)
	return ""

func equip(family: String) -> void:
	world.equipped_items.weapon = {"name":"field critical "+family,"slot":"weapon","type":family,"atk":30}
	world._invalidate_equipment_static()

## One phone-paced frame; every live critical overlay is sampled.
func frame() -> void:
	frame_index += 1
	if slow_frames: OS.delay_msec(150 if frame_index % 3 == 0 else 15)
	world.hp = world.max_hp
	world.mp = maxi(int(world.mp), 500)
	for mob: Node in world.monsters_root.get_children():
		if not mob is TwilightMonster: continue
		(mob as TwilightMonster).critical_resistance = -1000
		if freeze_monsters:
			mob.set_physics_process(false)
			mob.set_process(false)
			(mob as TwilightMonster).attack_power = 0
	await process_frame
	adopt_new()

func adopt_new() -> void:
	for node: Variant in world.player.original_source_preview._overlay_nodes:
		if not is_instance_valid(node) or node._reference_overlay_parent.get("consumer") not in PREVIEW.CRITICAL_CONSUMERS: continue
		if seen.has(node.get_instance_id()): continue
		var row: Dictionary = {"label":"","sprite":int(node.reference_bank_status.get("source_actor_id",-1)),"z":node.z_index,
			"authored":(node._playback_tracks.idle.directions[node._overlay_facing] as Array).size(),"drawn":0,"offscreen":0,"shown":0,"ended":false,"expect_drawn":world.player.is_visible_in_tree()}
		seen[node.get_instance_id()] = row
		tracked.append(row)
		node.tree_exiting.connect(func() -> void:
			row.ended = true
			row.drawn = int(node.feedback_drawn_frames)
			row.offscreen = int(node.feedback_offscreen_frames)
			row.shown = node.feedback_shown_frames.size())

## Samples hit feedback for `seconds`; with `min_events` it keeps sampling
## until that many player hits were seen (at most `cap_seconds`): a cold
## profile first loads the field's bodies (first hit 9-12 s in on a fresh
## CI profile, at once on a warm one), so a fixed wall-clock window gave a
## machine- and cache-dependent sample (2 vs 14 crits).
func crits_in(seconds: float, label: String, target_of: Callable = Callable(), min_events: int = 0, cap_seconds: float = 0.0) -> Dictionary:
	var started: int = Time.get_ticks_msec()
	var last: Dictionary = world.last_monster_hit_feedback
	var out: Dictionary = {"crits":0,"original":0,"boss":0,"events":0}
	var limit_ms: int = int(maxf(seconds, cap_seconds) * 1000.0)
	while Time.get_ticks_msec() - started < limit_ms:
		if Time.get_ticks_msec() - started >= int(seconds * 1000.0) and int(out.events) >= min_events: break
		if target_of.is_valid():
			var target: Variant = target_of.call()
			if is_instance_valid(target) and not target.dead: world.selected_monster = target
		await frame()
		if world.death_recovery.blocked() and not out.has("death"):
			var rec: Array = world.death_recovery.state.get("records", [])
			out["death"] = {"at_s":(Time.get_ticks_msec()-started)/1000.0,"events":int(out.events),"max_hp":int(world.max_hp),"level":int(world.level),
				"cause":str(rec.back().get("cause","")) if not rec.is_empty() else str(world.death_recovery.pending.get("state",{}).get("records",[{}]).back().get("cause",""))}
		if not is_same(world.last_monster_hit_feedback, last):
			last = world.last_monster_hit_feedback
			out.events += 1
			if bool(last.get("critical",false)):
				out.crits += 1
				if bool(last.get("critical_original",false)): out.original += 1
				for row: Dictionary in tracked:
					if row.label.is_empty(): row.label = label
	return out

func spawn_boss() -> TwilightMonster:
	var population: Node = world.field_population
	for slot: Dictionary in population.slots:
		if str(slot.region.get("mode","")) != "boss": continue
		for _attempt: int in 120:
			if is_instance_valid(slot.get("monster")) and not slot.monster.dead: return slot.monster
			slot.erase("patch523_spawn_hold")
			slot.erase("retry_queued")
			slot.remaining = 0.0
			population._spawn_slot(slot)
			await frame()
	return null

func _run() -> void:
	Engine.max_fps = 60
	EFFECT.raw_effects_in_play = false
	BACKGROUND.enabled = false
	COMPOSITOR.screen_copy_available = false
	TwilightWorldRenderScale.force_mode = 1
	if argument("--twilight-cooked-actors=").is_empty(): STORE.disabled = true
	var base: String = _pack_root()
	if base.is_empty():
		# CI has no private pack: reported as skipped (as the auto-hunt profile).
		print("ANDROID_CRITICAL_EFFECT_FIELD_MAIN_RESULT ", JSON.stringify({"result":"SKIPPED","skipped":true,"checks":0,"failures":[]}))
		quit(0)
		return
	var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
	if root.get_node_or_null("Source523Pack") == null or not bool(root.get_node("Source523Pack").get("configured")):
		if not check(read.ok,"installed pack descriptor"):
			finish(1)
			return
		PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base)))
	HOST.refresh()
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	if not check(await _wait_for(func() -> bool: return bool(world.get("current523_aden_play_active")), 1500),"523 play mode active: " + str(world.get("current523_aden_play_problem"))):
		finish(1)
		return
	check(QA.enter_game(world),"class chosen (game entered)")
	await _wait_for(func() -> bool: return world.player.original_source_preview.installed(), 600)
	for i: int in 60: await process_frame
	world.save_timer = -100000.0
	world.level = 85
	# The HP this level really has: every level-up gives 45 (_check_level_up).
	# Left with the HP of level 1, the field killed the hunter in one frame.
	world.max_hp += 45 * 84
	var render_scale: Node = world.get_node_or_null("WorldRenderScale")
	check(render_scale != null and bool(render_scale.get("active")),"the Android world render scale draws the world")
	# Busiest normal territory (as auto_hunt_busy_field_profile_test).
	var by_rect: Dictionary = {}
	for slot: Dictionary in world.field_population.slots:
		var region: Dictionary = slot.region
		if not region.get("source_rect") is Rect2i or str(region.get("mode","")) == "boss": continue
		var rect: Rect2i = region.source_rect
		if rect.get_area() > 6000: continue
		by_rect[rect] = int(by_rect.get(rect,0)) + 1
	var busiest: Rect2i
	for rect: Rect2i in by_rect:
		if int(by_rect[rect]) > int(by_rect.get(busiest,0)): busiest = rect
	check(busiest.has_area() and _stand_near(busiest.get_center() - world.field_map.coordinates.origin),"moved into the busiest territory")
	# AI users hunt the same field monsters: their hits reach the same
	# monster_combat_feedback the sample counts as the player's hits (mostly
	# not critical), so the crits of 30 "player" hits varied 1-15 with the
	# monster critical resistance forced below. Keep them off for this test
	# and restore the player's setting at the end.
	var ai_key: String = world.ai_users.SETTING_ENABLED
	var ai_had: bool = world.ui_preferences.has(ai_key)
	var ai_value: Variant = world.ui_preferences.get(ai_key)
	world.ui_preferences[ai_key] = false
	world.ai_users.clear_actors()
	for i: int in 240: await process_frame
	equip("양손검")
	var button: Node = world.hud.find_child("AutoHunt", true, false)
	if button is BaseButton: (button as BaseButton).pressed.emit()
	if not world.player.auto_enabled: world.player.set_auto_enabled(true)
	check(world.player.auto_enabled,"AUTO on through the HUD")
	# 1. Auto-hunt melee criticals against field monsters, phone-slow frames.
	var field: Dictionary = await crits_in(25.0,"auto-hunt melee (field)",Callable(),30,120.0)
	check(world.ai_users.actors.is_empty(),"no AI user hits enter the player's field sample")
	check(int(field.crits) >= 3,"auto-hunt lands criticals on field monsters: %d of %d hits" % [int(field.crits),int(field.events)])
	check(int(field.original) == int(field.crits),"every auto-hunt critical reports its original effect drawn: %d/%d" % [int(field.original),int(field.crits)])
	check(not world.death_recovery.blocked(),"the hunter is alive after the field hunt: %s" % JSON.stringify(field.get("death",{})))
	# 2. A boss of a boss region, next to the player.
	world.player.set_auto_enabled(false)
	freeze_monsters = true
	physics_frame.connect(func() -> void:
		if is_instance_valid(world): world.hp = world.max_hp)
	var boss: TwilightMonster = await spawn_boss()
	if check(is_instance_valid(boss),"a boss spawned through the population"):
		boss.max_hp = 1000000000
		boss.hp = boss.max_hp
		# The boss strikes below are the auto-hunt attack call itself (AUTO is
		# off so the auto-hunt loop does not walk away to another monster).
		check(_stand_near(world.field_map.world_to_cell(boss.global_position)),"stand next to the boss")
		for i: int in 30: await frame()
		check(not world.death_recovery.blocked(),"the hunter is alive next to the boss")
		# The auto-hunt attack call and the attack button, struck through the
		# player's own attack_strike event (the hit that writes the log line).
		var boss_crits: int = 0
		var boss_original: int = 0
		var boss_tracked: int = tracked.size()
		var queued: int = 0
		var refused: int = 0
		var landed: int = 0
		for attempt: int in 120:
			if boss_crits >= 3: break
			# The test measures criticals, not the boss's own stuns and fears.
			world.player.stun_remaining = 0.0
			world.player.fear_remaining = 0.0
			world.player.source_523_stunned = false
			world.patch523_npc_spells.cleanse(["stun","hold","sleep","fear"])
			world.auto_attack_timer = 0.0
			world.pending_attack.clear()
			world.selected_monster = boss
			var count: int = boss.damage_hit_count
			if attempt % 2 == 0: world._attack(true)
			else: world.player.attack_requested.emit()
			if world.pending_attack.is_empty():
				# A refusal takes its time too: one stun used up all the
				# attempts that were left within a single frame (2027-01-01).
				refused += 1
				for i: int in 6: await frame()
				continue
			queued += 1
			world.player.attack_strike.emit(int(world.pending_attack.id))
			world.player.cancel_attack()
			if boss.damage_hit_count > count: landed += 1
			if boss.damage_hit_count > count and bool(world.last_monster_hit_feedback.get("critical",false)):
				boss_crits += 1
				if bool(world.last_monster_hit_feedback.get("critical_original",false)): boss_original += 1
			adopt_new()
			for row: Dictionary in tracked.slice(boss_tracked): row.label = "auto/attack-button melee (boss)"
			boss_tracked = tracked.size()
			for i: int in 6: await frame()
		check(boss_crits >= 3,"normal attacks land criticals on the boss %s: %d (queued %d, refused %d, landed %d, msg %s, blocked %s, charge %s, dist %d, los %s)" % [boss.monster_name,boss_crits,queued,refused,landed,world.hud.message_label.text,world.death_recovery.blocked(),not world.charge_skill.is_empty(),world._weapon_cell_distance(boss),world._has_line_of_sight_world(world.player.global_position,boss.global_position)])
		check(boss_original == boss_crits,"every boss critical reports its original effect drawn: %d/%d" % [boss_original,boss_crits])
		# 3. Ranged and magic criticals on the boss (same hit path as their
		# attacks: _deal_successful_player_hit -> take_damage).
		for kind: Array in [["활","ranged",false],["지팡이","magic",true]]:
			equip(kind[0])
			var before: int = tracked.size()
			world._deal_successful_player_hit(boss,20,true,kind[1],true,kind[2],{},false)
			check(bool(world.last_monster_hit_feedback.get("critical_original",false)),"%s critical on the boss reports its original effect drawn" % kind[1])
			adopt_new()
			for row: Dictionary in tracked.slice(before): row.label = "%s critical (boss)" % kind[1]
			check(tracked.size() == before + 1,"%s critical on the boss spawns one critical effect" % kind[1])
			for i: int in 20: await frame()
	world.player.set_auto_enabled(false)
	for i: int in 30: await frame()
	# 4. Every critical effect: above bodies/skill effects, drawn, every
	# authored frame on screen despite the slow frames.
	var summary: Array = []
	var on_camera: int = 0
	var off_camera: int = 0
	for row: Dictionary in tracked:
		var label: String = "%s sprite %d" % [row.label,row.sprite]
		check(int(row.z) >= PREVIEW.CRITICAL_Z,label + " draws above monster bodies and skill effects (z %d)" % int(row.z))
		check(bool(row.ended),label + " ended")
		# 2026-12-08: "drawn" now means inside the camera. A critical on a
		# monster outside it (auto-hunt hits up to ~1000 px away) is counted
		# off screen instead; it is neither drawn nor a missing effect.
		summary.append("%s:%d/%d:%d:off%d" % [label,int(row.shown),int(row.authored),int(row.drawn),int(row.offscreen)])
		if int(row.drawn) == 0 and int(row.offscreen) > 0:
			off_camera += 1
			continue
		on_camera += 1
		check(int(row.drawn) > 0,label + " was drawn on screen")
		check(int(row.shown) >= int(row.authored) - 1,label + " showed its authored frames on slow frames: %d of %d" % [int(row.shown),int(row.authored)])
	print("ANDROID_CRITICAL_EFFECT_FIELD_MAIN_TRACE ", JSON.stringify(summary))
	check(tracked.size() >= 4,"critical effects observed: %d" % tracked.size())
	check(on_camera >= 4,"critical effects inside the camera checked frame by frame: %d (off camera %d)" % [on_camera,off_camera])
	check(int(world.critical_effect_undrawn) == 0,"no critical effect went undrawn: %d" % int(world.critical_effect_undrawn))
	# 5. A critical that cannot be seen is named on the HUD.
	var target: TwilightMonster = boss if is_instance_valid(boss) else null
	if target == null:
		for mob: Node in world.monsters_root.get_children():
			if mob is TwilightMonster and not mob.dead: target = mob
	if check(target != null,"a target for the hidden critical"):
		equip("양손검")
		world._critical_effect_report_msec = -1000000
		world.hud.message_label.text = ""
		world.player.visible = false
		world._deal_successful_player_hit(target,20,true,"melee",true,false,{},false)
		for i: int in 40: await frame()
		world.player.visible = true
		check(int(world.critical_effect_undrawn) == 1,"the hidden critical is counted as not drawn: %d" % int(world.critical_effect_undrawn))
		check(str(world.hud.message_label.text).begins_with(NOTICE),"the HUD names the critical that was not drawn: " + str(world.hud.message_label.text))
	print("ANDROID_CRITICAL_EFFECT_FIELD_MAIN_WARMUP ", JSON.stringify(world.critical_effect_warmup))
	if ai_had: world.ui_preferences[ai_key] = ai_value
	else: world.ui_preferences.erase(ai_key)
	world._save_game(true)
	world.queue_free()
	await process_frame
	finish(0 if failures.is_empty() else 1)
