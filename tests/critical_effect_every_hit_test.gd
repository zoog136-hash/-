extends SceneTree
## 50 critical hits in a row in Main on the Android cooked-only path: every one
## spawns an ORIGINAL critical effect that stays visible until its own track
## ends (2026-12-06 user report "크리티컬 이펙트 여전히 안나오고 왜 나왔다
## 말았다하는겨"). Raw SP2 decoding is off and the screen copy unavailable, as on
## the phone; overlays come from the cooked r6 actor subset plus the pinned r6
## feedback sidecar admitted like the phone's installer does. Covers:
## - normal-attack criticals of many weapon types through the real attack input,
## - skill/proc criticals (no weapon type of their own) with several weapons,
## - unarmed criticals and weapons whose own 523 critical track is incomplete,
## - rapid succession (2 frames apart) and two criticals in the same frame,
## - a critical that kills its target.
## Needs the private 523 definitions:
##   -- --source523-pack=<dir> --twilight-cooked-actors=<dir> --feedback-sidecar=<dir>
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const SUPPLEMENT = preload("res://scripts/boot/cooked_feedback_supplement.gd")
const COMPOSITOR = preload("res://scripts/animation/source_sp2_compositor.gd")
const BACKGROUND = preload("res://scripts/resources/sp2_background_loader.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const SHARED_CRITICAL: int = 16019
const CRITICALS: int = 50
## Local weapon families (old equipped records) and their original WeaponType.
const MELEE: Array = [["한손검",1],["도끼",2],["창",4],["사이드",84],["지팡이",5],["단검",6],["양손검",7],["이도류",8],["크로우",9],["체인소드",11],["마검",102]]
const SKILL: Array = [["한손검",1],["활",3],["라이플",34],["건틀렛",10],["",0],["사이드",84]]

var checks: int = 0
var failures: Array[String] = []
## One row per critical: the overlay it spawned and what was observed.
var tracked: Array[Dictionary] = []

func _initialize() -> void: _run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("CRITICAL_EFFECT_EVERY_HIT_FAIL: " + label)
	return ok

func argument(prefix: String) -> String:
	for item: String in OS.get_cmdline_user_args():
		if item.begins_with(prefix): return item.trim_prefix(prefix)
	return ""

func finish(code: int) -> void:
	print("CRITICAL_EFFECT_EVERY_HIT_RESULT ", JSON.stringify({"result":"PASS" if failures.is_empty() and code == 0 else "FAIL","checks":checks,"failures":failures}))
	quit(code)

func critical_overlays(preview: Node) -> Array:
	return preview._overlay_nodes.filter(func(node: Variant) -> bool:
		return is_instance_valid(node) and node._reference_overlay_parent.get("consumer") in ["weapon_critical","combat_result"])

func drawn(node: Node2D) -> bool:
	if not node.is_visible_in_tree(): return false
	for layer: Sprite2D in node._cooked_sprites:
		if layer.is_visible_in_tree() and layer.modulate.a > 0.0 and layer.texture != null and layer.region_rect.has_area(): return true
	return false

## Draw order of a canvas item as the renderer resolves relative z.
func absolute_z(item: CanvasItem) -> int:
	var z: int = 0
	var node: Node = item
	while node is CanvasItem:
		z += (node as CanvasItem).z_index
		if not (node as CanvasItem).z_as_relative: break
		node = node.get_parent()
	return z

func equip(world: TwilightWorld, family: String) -> void:
	world.equipped_items.weapon = {} if family.is_empty() else {"name":"Critical effect test "+family,"slot":"weapon","type":family,"atk":1}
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

## Registers the new critical overlay(s) of critical number `index`.
func adopt(preview: Node, before: Array, index: int, label: String, expected_sprite: int) -> void:
	var spawned: Array = critical_overlays(preview).filter(func(node: Node2D) -> bool: return not before.has(node))
	if not check(spawned.size() == 1,"critical %d (%s) spawns exactly one original critical effect, got %d (%s)" % [index,label,spawned.size(),str(preview.source_effect_status.get("reason",""))]): return
	var node: Node2D = spawned[0]
	var sprite: int = int(node.reference_bank_status.get("source_actor_id",-1))
	check(node.cooked_actor(),"critical %d (%s) uses the cooked original track" % [index,label])
	if expected_sprite > 0: check(sprite == expected_sprite,"critical %d (%s) draws original sprite %d, got %d" % [index,label,expected_sprite,sprite])
	else: check(sprite == SHARED_CRITICAL,"critical %d (%s) draws the original shared Critical, got %d" % [index,label,sprite])
	var track: Dictionary = node._playback_tracks.idle
	var row: Dictionary = {"index":index,"label":label,"node":node,"sprite":sprite,"total":float(track.direction_totals[node._overlay_facing]),
		"frames":0,"drawn":0,"completed":false,"clock":0.0,"z":absolute_z(node)}
	node.tree_exiting.connect(func() -> void:
		row.clock = float(node._clock)
		row.completed = float(node._clock) >= float(row.total))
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

## The weapon's own original critical sprite, or 0 where the original shared
## Critical is expected: unarmed, and the six weapon types whose own 523
## critical track is incomplete (no cooked track exists for them).
func own_sprite(weapon_type: int) -> int:
	if weapon_type <= 0 or weapon_type in TwilightWorld.SOURCE_WEAPON_CRITICAL_FALLBACK_TYPES: return 0
	return int(EFFECT.select_weapon_critical(weapon_type).get("sprite_id",-1))

func normal_critical(world: TwilightWorld, target: TwilightMonster, seed_value: int) -> bool:
	world.auto_attack_timer = 0.0
	world.pending_attack.clear()
	world.rng.seed = seed_value
	world.selected_monster = target
	var count: int = target.damage_hit_count
	world.player.attack_requested.emit()
	if world.pending_attack.is_empty(): return false
	world.player.attack_strike.emit(int(world.pending_attack.id))
	world.player.cancel_attack()
	return target.damage_hit_count > count and bool(world.last_monster_hit_feedback.get("critical",false))

func _run() -> void:
	EFFECT.raw_effects_in_play = false
	BACKGROUND.enabled = false
	COMPOSITOR.screen_copy_available = false
	var sidecar: String = argument("--feedback-sidecar=")
	if STORE.root().is_empty() or sidecar.is_empty() or not EFFECT.select_combat_result("critical").get("ok",false):
		print("CRITICAL_EFFECT_EVERY_HIT_PRIVATE_PACK_REQUIRED")
		quit(2)
		return
	for name: String in SUPPLEMENT.FILES:
		var path: String = sidecar.path_join(name)
		if not check(FileAccess.file_exists(path) and FileAccess.get_sha256(path) == SUPPLEMENT.FILES[name][1],"sidecar member is the pinned r6 feedback bundle: " + name):
			finish(1)
			return
	STORE.admit_feedback_overlays(STORE.root(),sidecar,SUPPLEMENT.FILES.keys())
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
	check(not world.combat_vfx.show_result_titles,"Main shows no host result titles (the original effect is the critical feedback)")
	var preview: Node2D = world.player.original_source_preview
	var target: TwilightMonster = spawn_target(world,1000000000)
	var seed_value: int = 1
	var index: int = 0
	while index < CRITICALS:
		var kind: int = index % 5
		if kind in [0,1,3]:
			# Normal-attack critical through the real attack input.
			var weapon: Array = MELEE[(index * 7 + kind) % MELEE.size()]
			equip(world,weapon[0])
			check(world._critical_effect_weapon_type() == int(weapon[1]),"%s resolves original WeaponType %d" % [weapon[0],weapon[1]])
			var before: Array = critical_overlays(preview)
			var landed: bool = false
			for _attempt: int in range(40):
				seed_value += 1
				if normal_critical(world,target,seed_value):
					landed = true
					break
				before = critical_overlays(preview)
			if check(landed,"critical %d: a normal %s attack lands a critical" % [index,weapon[0]]):
				adopt(preview,before,index,"normal "+str(weapon[0]),own_sprite(int(weapon[1])))
			index += 1
		elif kind == 2:
			# Skill/proc critical: no weapon type of its own.
			var weapon: Array = SKILL[(index / 5) % SKILL.size()]
			equip(world,weapon[0])
			var before: Array = critical_overlays(preview)
			world._deal_successful_player_hit(target,10,true,"magic",true,true,{},false)
			check(bool(world.last_monster_hit_feedback.get("critical",false)),"critical %d: skill critical reaches the hit feedback" % index)
			adopt(preview,before,index,"skill with "+(str(weapon[0]) if not str(weapon[0]).is_empty() else "no weapon"),own_sprite(int(weapon[1])))
			index += 1
		else:
			# Two criticals in the same frame (multi-hit skill / extra weapon hit).
			equip(world,"창")
			for hit: int in range(2):
				if index >= CRITICALS: break
				var before: Array = critical_overlays(preview)
				world._deal_successful_player_hit(target,10,true,"melee",true,false,{},false)
				adopt(preview,before,index,"multi-hit %d with 창" % hit,own_sprite(4))
				index += 1
		await frames(2)
	# A critical that kills its target still shows its effect.
	var doomed: TwilightMonster = spawn_target(world,5)
	equip(world,"한손검")
	var before_kill: Array = critical_overlays(preview)
	world._deal_successful_player_hit(doomed,1000,true,"magic",true,true,{},false)
	check(doomed.dead,"the killing critical defeats its target")
	adopt(preview,before_kill,index,"killing critical",own_sprite(1))
	# Let every effect play out (longest original critical is under 1 s).
	for _step: int in range(240):
		await frames(1)
		if tracked.all(func(row: Dictionary) -> bool: return not is_instance_valid(row.node)): break
	check(tracked.size() == CRITICALS + 1,"every critical was tracked: %d" % tracked.size())
	var summary: Array = []
	for row: Dictionary in tracked:
		var label: String = "critical %d (%s, sprite %d)" % [row.index,row.label,row.sprite]
		check(row.completed,label+" keeps its effect until its own track ends (clock %.3f / %.3f)" % [row.clock,row.total])
		check(row.frames > 0 and row.drawn * 2 >= row.frames,label+" is drawn on screen for its duration (%d of %d frames)" % [row.drawn,row.frames])
		check(int(row.z) >= 2,label+" draws above monster bodies (z %d)" % row.z)
		summary.append("%d:%d:%d/%d" % [row.index,row.sprite,row.drawn,row.frames])
	print("CRITICAL_EFFECT_EVERY_HIT_TRACE ", JSON.stringify(summary))
	world.queue_free()
	await process_frame
	finish(0 if failures.is_empty() else 1)
