extends SceneTree
## Critical hits in Main on the Android path WITHOUT the downloaded r6 combat
## feedback sidecar (2026-12-07, fourth report "크리티컬 이펙트 여전히
## 안나오고"). As on the phone: raw SP2 decoding during play is off
## (EFFECT.raw_effects_in_play = false), the SP2 background loader and the
## screen copy are unavailable. The cooked actor pack is either absent (default)
## or the r6 subset given with --twilight-cooked-actors=<dir> (no sidecar
## members). The game's own slow tick prepares the shared Critical and the worn
## weapon's critical from the installed original 523 bank; then every forced
## critical of a normal attack (attack button), an auto-hunt attack and a
## skill must put a visible original critical effect on screen that draws
## pixels until its own track ends. A critical before any preparation still
## draws (last-resort preparation in the hit).
## Needs the private 523 definitions and bank:
##   -- --source523-pack=<dir> [--twilight-cooked-actors=<dir>] [--screenshot=<png>]
## --screenshot (a non-headless run, e.g. xvfb-run with --resolution 2408x1080)
## saves the screen while a critical effect plays.
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const COMPOSITOR = preload("res://scripts/animation/source_sp2_compositor.gd")
const BACKGROUND = preload("res://scripts/resources/sp2_background_loader.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const SHARED_CRITICAL: int = 16019
## Local weapon family -> original WeaponType.
const WEAPONS: Array = [["한손검",1],["양손검",7],["체인소드",11],["사이드",84],["이도류",8],["크로우",9],["도끼",2],["창",4]]

var checks: int = 0
var failures: Array[String] = []
var tracked: Array[Dictionary] = []

func _initialize() -> void: _run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ANDROID_CRITICAL_EFFECT_MAIN_FAIL: " + label)
	return ok

func argument(prefix: String) -> String:
	for item: String in OS.get_cmdline_user_args():
		if item.begins_with(prefix): return item.trim_prefix(prefix)
	return ""

func finish(code: int) -> void:
	print("ANDROID_CRITICAL_EFFECT_MAIN_RESULT ", JSON.stringify({"result":"PASS" if failures.is_empty() and code == 0 else "FAIL","checks":checks,"failures":failures}))
	quit(code)

func critical_overlays(preview: Node) -> Array:
	return preview._overlay_nodes.filter(func(node: Variant) -> bool:
		return is_instance_valid(node) and node._reference_overlay_parent.get("consumer") in ["weapon_critical","combat_result"])

## A visible layer with pixels (cooked or raw-bank overlay).
func drawn(node: Node2D) -> bool:
	if not node.is_visible_in_tree(): return false
	for layer: Node in node.find_children("*","Sprite2D",true,false):
		var sprite: Sprite2D = layer
		if sprite.is_visible_in_tree() and sprite.modulate.a > 0.0 and sprite.self_modulate.a > 0.0 and sprite.texture != null \
				and (not sprite.region_enabled or sprite.region_rect.has_area()) and sprite.texture.get_width() > 0: return true
	return false

func equip(world: TwilightWorld, family: String) -> void:
	world.equipped_items.weapon = {} if family.is_empty() else {"name":"Android critical test "+family,"slot":"weapon","type":family,"atk":1}
	world._invalidate_equipment_static()

func spawn_target(world: TwilightWorld, hp: int) -> TwilightMonster:
	var target: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(target)
	target.setup({"name":"Critical effect target","hp":hp,"ac":0},world.player,world,null)
	target.hp = hp
	target.critical_resistance = -1000
	target.set_physics_process(false)
	target.global_position = world.player.global_position + Vector2(14.0,0.0)
	return target

func own_sprite(weapon_type: int) -> int:
	if weapon_type <= 0 or weapon_type in TwilightWorld.SOURCE_WEAPON_CRITICAL_FALLBACK_TYPES: return SHARED_CRITICAL
	var sprite: int = int(EFFECT.select_weapon_critical(weapon_type).get("sprite_id",-1))
	return sprite if sprite > 0 else SHARED_CRITICAL

func adopt(preview: Node, before: Array, label: String, expected_sprite: int) -> void:
	var spawned: Array = critical_overlays(preview).filter(func(node: Node2D) -> bool: return not before.has(node))
	if not check(spawned.size() == 1,"%s spawns one original critical effect, got %d (%s)" % [label,spawned.size(),str(preview.source_effect_status.get("reason",""))]): return
	var node: Node2D = spawned[0]
	var sprite: int = int(node.reference_bank_status.get("source_actor_id",-1))
	check(sprite == expected_sprite,"%s draws original sprite %d, got %d" % [label,expected_sprite,sprite])
	check(drawn(node),"%s: the critical effect node is visible with pixels on its first frame" % label)
	var total: float = node.role_direction_seconds("idle",node._overlay_facing)
	check(total > 0.0,"%s has a timed original track (%.3f s)" % [label,total])
	var row: Dictionary = {"label":label,"node":node,"sprite":sprite,"total":total,"frames":0,"drawn":0,"completed":false}
	node.tree_exiting.connect(func() -> void: row.completed = float(node._clock) >= float(row.total))
	tracked.append(row)

func sample() -> void:
	for row: Dictionary in tracked:
		var node: Variant = row.node
		if not is_instance_valid(node) or node.is_queued_for_deletion(): continue
		row.frames += 1
		if drawn(node): row.drawn += 1

func frames(count: int) -> void:
	for _step: int in range(count):
		await process_frame
		sample()

## One normal attack strike through the attack input (`automatic` = the
## auto-hunt call); true when it landed a critical.
func strike(world: TwilightWorld, target: TwilightMonster, seed_value: int, automatic: bool) -> bool:
	world.auto_attack_timer = 0.0
	world.pending_attack.clear()
	world.rng.seed = seed_value
	world.selected_monster = target
	var count: int = target.damage_hit_count
	if automatic: world._attack(true)
	else: world.player.attack_requested.emit()
	if world.pending_attack.is_empty(): return false
	world.player.attack_strike.emit(int(world.pending_attack.id))
	world.player.cancel_attack()
	return target.damage_hit_count > count and bool(world.last_monster_hit_feedback.get("critical",false))

func forced_critical(world: TwilightWorld, preview: Node, target: TwilightMonster, label: String, expected: int, automatic: bool, seed_start: int) -> int:
	var seed_value: int = seed_start
	var before: Array = critical_overlays(preview)
	var landed: bool = false
	for _attempt: int in range(60):
		seed_value += 1
		if strike(world,target,seed_value,automatic):
			landed = true
			break
		before = critical_overlays(preview)
	if check(landed,label + " lands a critical (the roll is flagged on the hit)"):
		check(bool(world.last_monster_hit_feedback.get("critical_original",false)),label + " reports the original critical effect as drawn")
		adopt(preview,before,label,expected)
	return seed_value

func _run() -> void:
	EFFECT.raw_effects_in_play = false
	BACKGROUND.enabled = false
	COMPOSITOR.screen_copy_available = false
	if argument("--twilight-cooked-actors=").is_empty(): STORE.disabled = true
	if not EFFECT.select_combat_result("critical").get("ok",false):
		print("ANDROID_CRITICAL_EFFECT_MAIN_PRIVATE_PACK_REQUIRED")
		quit(2)
		return
	var world: TwilightWorld = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	await process_frame
	if not check(QA.enter_game(world),"Main enters through normal class selection"):
		finish(1)
		return
	await process_frame
	world.player.set_physics_process(false)
	world.player.set_auto_enabled(false)
	world.field_population.set_process(false)
	world.save_timer = -100000
	world.level = 90
	for mob: TwilightMonster in world.monsters_root.get_children(): mob.set_physics_process(false)
	if world.field_map == null and world.astar == null:
		world.astar = AStarGrid2D.new()
		world.astar.region = Rect2i(world._world_to_cell(world.player.global_position) - Vector2i.ONE,Vector2i(3,3))
		world.astar.update()
	var preview: Node2D = world.player.original_source_preview
	var target: TwilightMonster = spawn_target(world,1000000000)
	# 1. A critical before the game prepared anything still draws (the shared
	# Critical is prepared in that hit as a last resort).
	equip(world,"한손검")
	check(world.critical_effect_warmup.is_empty(),"nothing is prepared before the first slow tick")
	var seed_value: int = forced_critical(world,preview,target,"first critical before any preparation (한손검)",SHARED_CRITICAL,false,1000)
	check(str(world.critical_effect_warmup.get(0,"")) in ["raw","cooked"],"the shared Critical was prepared: " + str(world.critical_effect_warmup.get(0,"")))
	await frames(2)
	# 2. Each worn weapon: the game's slow tick prepares its own critical, then
	# normal (attack button) and auto-hunt criticals draw it.
	for weapon: Array in WEAPONS:
		equip(world,weapon[0])
		world._process_slow(1.0)
		var expected: int = own_sprite(int(weapon[1]))
		if expected != SHARED_CRITICAL:
			check(str(world.critical_effect_warmup.get(int(weapon[1]),"")) in ["raw","cooked"],"%s critical prepared by the slow tick: %s" % [weapon[0],str(world.critical_effect_warmup.get(int(weapon[1]),""))])
		seed_value = forced_critical(world,preview,target,"normal %s critical" % weapon[0],expected,false,seed_value)
		await frames(2)
		seed_value = forced_critical(world,preview,target,"auto-hunt %s critical" % weapon[0],expected,true,seed_value)
		await frames(2)
	# 3. Skill critical (no weapon type of its own): the worn weapon's.
	equip(world,"한손검")
	var before: Array = critical_overlays(preview)
	world._deal_successful_player_hit(target,10,true,"magic",true,true,{},false)
	adopt(preview,before,"skill critical with 한손검",own_sprite(1))
	var shot: String = argument("--screenshot=")
	if not shot.is_empty() and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_size(Vector2i(2408,1080))
		root.size = Vector2i(2408,1080)
		if world.hud.has_method("_close_workspace"): world.hud._close_workspace()
		world.set_process(true)
		await frames(4)
		equip(world,"양손검")
		before = critical_overlays(preview)
		world._deal_successful_player_hit(target,10,true,"melee",true,false,{},false)
		adopt(preview,before,"screenshot critical with 양손검",own_sprite(7))
		await frames(6)
		await RenderingServer.frame_post_draw
		# The whole 2408x1080 window (the phone's screen) when the display
		# server can read it back, else the game viewport.
		var image: Image = DisplayServer.screen_get_image(DisplayServer.window_get_current_screen())
		if image == null or image.is_empty(): image = root.get_viewport().get_texture().get_image()
		check(image != null and image.save_png(shot) == OK,"screenshot saved to " + shot)
		print("ANDROID_CRITICAL_EFFECT_MAIN_SCREENSHOT %s %dx%d" % [shot,image.get_width(),image.get_height()])
	for _step: int in range(240):
		await frames(1)
		if tracked.all(func(row: Dictionary) -> bool: return not is_instance_valid(row.node)): break
	var summary: Array = []
	for row: Dictionary in tracked:
		var label: String = "%s (sprite %d)" % [row.label,row.sprite]
		check(row.completed,label + " plays until its own track ends")
		check(row.frames > 0 and row.drawn * 2 >= row.frames,label + " is drawn on screen for its duration (%d of %d frames)" % [row.drawn,row.frames])
		summary.append("%s:%d:%d/%d" % [row.label,row.sprite,row.drawn,row.frames])
	print("ANDROID_CRITICAL_EFFECT_MAIN_TRACE ", JSON.stringify(summary))
	print("ANDROID_CRITICAL_EFFECT_MAIN_WARMUP ", JSON.stringify(world.critical_effect_warmup))
	world.queue_free()
	await process_frame
	finish(0 if failures.is_empty() else 1)
