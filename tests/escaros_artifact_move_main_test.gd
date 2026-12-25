extends SceneTree
## 에스카로스 artifact move on actual Main with the pack: from anywhere in the
## artifacts' Land a won artifact takes the player into its original
## TeleportTerritoriesID box (user 2026-12-23 "에스카로스 아티펙트 순간이동 구현").
## Every arrival is free ground that walks to the artifact; the original
## 5 s wait, the refusals and AUTO after the move. Fixtures (not original
## values): level 90, the touchdown records and the starting places.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const Content = preload("res://scripts/content523/content523.gd")
const TIMES := 6
var world: TwilightWorld
var moves: RefCounted
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ESCAROS_ARTIFACT_MOVE_FAIL ", label)
	return ok

func run() -> void:
	root.size = Vector2i(2000, 897)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	for i: int in 6: await process_frame
	var ran: bool = false
	if check(QA.enter_game(world, "기사"), "Main entered"):
		await QA.wait_for_aden_source(self, world)
		world.save_timer = -100000.0
		moves = world.escaros_artifact_move
		var refused: Dictionary = await moves.move(4)
		check(refused.get("ok") == false and refused.get("reason") == moves.NOT_HERE and not is_instance_valid(moves.strip), "outside 에스카로스 nothing is shown and nothing moves")
		if not PRESENCE.SOURCE.not_installed():
			ran = true
			await escaros()
	print("ESCAROS_ARTIFACT_MOVE_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, ran, "the original artifacts and their Land")))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func cell() -> Array: return world.content523.here().get("cell", [0, 0])

func place(at: Array) -> void:
	world.player.global_position = world.field_map.nearest_clear_point(world.content523_cell_point(Vector2i(int(at[0]), int(at[1]))), 24).position
	world.player.camera.reset_smoothing()
	await process_frame

func win(artifact: Dictionary) -> void:
	world.content523.state = world.content523._weekly(world.content523.state)
	world.content523.state.escaros.week_touch[str(int(artifact.id))] = 1

func escaros() -> void:
	var model: Dictionary = Content.models().escaros
	if not check(model.get("ok", false) and model.artifacts.size() == 5, "five original artifacts"): return
	world.level = 90
	# The HP this level really has: every level-up gives 45 (_check_level_up).
	world.max_hp += 45 * 89
	world.hp = world.max_hp
	world.original_population.set_process(false)
	var first: Dictionary = model.artifacts[0]
	var last: Dictionary = model.artifacts[-1]
	var entered: Dictionary = await world.content523_enter_land_loading(int(first.land_id), [int(last.cell[0]) - 6, int(last.cell[1]) - 6, int(last.cell[0]) + 6, int(last.cell[1]) + 6], Content.ENTRY_WAIVE, {})
	if not check(entered.get("ok", false), "the artifacts' Land opened: %s" % str(entered)): return
	world.content523.state.escaros.week_touch = {}
	moves._refresh()
	check(is_instance_valid(moves.strip) and moves.strip.get_child_count() == 5, "the five artifacts show in their Land")
	var refused: Dictionary = await moves.move(int(first.id))
	check(refused.get("reason") == moves.NOT_WON, "an artifact not won refuses with the original text")
	for artifact: Dictionary in model.artifacts: win(artifact)
	var box_of: Dictionary = {}
	var arrivals: Dictionary = {}
	for turn: int in TIMES:
		for artifact: Dictionary in model.artifacts:
			var box: Array = artifact.teleport_box
			moves._ready_ms = 0
			var gold: int = world.gold
			var result: Dictionary = await moves.move(int(artifact.id))
			if not check(result.get("ok", false), "%s: moved (%s)" % [artifact.name, str(result.get("reason", ""))]): continue
			var at: Array = cell()
			arrivals.get_or_add(str(artifact.name), []).append(at)
			check(at[0] >= box[0] and at[0] <= box[2] and at[1] >= box[1] and at[1] <= box[3], "%s: inside its original box %s %s" % [artifact.name, str(at), str(box)])
			var here: Vector2 = world.player.global_position
			var middle: Vector2 = world.field_map.nearest_clear_point(world.content523_cell_point(Vector2i(int(artifact.cell[0]), int(artifact.cell[1]))), 4).position
			check(world.field_map.walkable(here) and (world.field_map.line_clear(here, middle) or not world.find_world_path(here, middle).is_empty()), "%s: free ground that walks to the artifact" % artifact.name)
			check(world.gold == gold and world.player.click_path.is_empty(), "%s: free, and no walk left behind" % artifact.name)
			box_of[int(artifact.id)] = box
	evidence["arrivals"] = arrivals
	# The original wait, then the states that refuse.
	refused = await moves.move(int(first.id))
	check(not refused.get("ok", false) and str(refused.reason).contains("초 후"), "5 s between uses: " + str(refused.get("reason", "")))
	check(moves.cooldown_left_ms() > 0 and moves.cooldown_left_ms() <= 5000, "the wait is the original 5000 ms")
	moves._ready_ms = 0
	var still: Vector2 = world.player.global_position
	world.player.movement_locked = true
	refused = await moves.move(int(first.id))
	check(refused.get("reason") == moves.UNUSABLE and world.player.global_position == still, "a locked player stays, with the original text")
	world.player.movement_locked = false
	var kept: int = world.hp
	world.hp = 0
	refused = await moves.move(int(first.id))
	check(refused.get("reason") == moves.UNUSABLE, "a dead player stays")
	world.hp = kept
	# From here the monsters may beat the player for minutes, also while a move
	# waits for the ground. Dying is not what this test is about.
	world.max_hp = 1000000
	world.hp = world.max_hp
	await under_windows(first)
	await by_touch(first, box_of)
	await with_auto(last, box_of)

func touch(at: Vector2) -> void:
	for down: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 3
		event.position = at
		event.pressed = down
		root.push_input(event, true)
		await process_frame

## A window over the strip takes the press: nothing moves under it.
func under_windows(artifact: Dictionary) -> void:
	for section: String in ["shop", "quests"]:
		moves._ready_ms = 0
		moves._refresh()
		world.hud._navigate(section)
		for i: int in 20: await process_frame
		var button: Control = moves.strip.get_node("Artifact_%d" % int(artifact.id))
		var still: Vector2 = world.player.global_position
		var controller: Node = world.hud.original_main_ui_controller
		check(world.hud.workspace.visible or controller.shop_window_is_open() or controller.quest_window_is_open(), section + ": the window is open")
		await touch(button.get_global_transform_with_canvas() * (button.size * 0.5))
		for i: int in 30: await process_frame
		check(moves.cooldown_left_ms() == 0 and world.player.global_position == still, section + ": a press on the open window does not move the player")
		world.hud._close_workspace()
		for i: int in 5: await process_frame

func by_touch(artifact: Dictionary, box_of: Dictionary) -> void:
	moves._ready_ms = 0
	if not await _free_to_move(): return
	moves._refresh()
	await process_frame
	var button: Control = moves.strip.get_node("Artifact_%d" % int(artifact.id))
	var at: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	check(root.get_visible_rect().has_point(at) and world.hud.blocks_world_input(at), "the button is on screen and does not tap the ground")
	await touch(at)
	var box: Array = box_of[int(artifact.id)]
	for i: int in 600:
		if moves.cooldown_left_ms() > 0: break
		await process_frame
	var now: Array = cell()
	check(now[0] >= box[0] and now[0] <= box[2] and now[1] >= box[1] and now[1] <= box[3], "a touch on the button moves there")
	moves._refresh()
	check(not (button.get_node("Seconds") as Label).text.is_empty(), "the button counts the seconds")

## What AUTO is doing now: its attack, its target and whether that can be hit.
func _doing() -> String:
	var target: Variant = world.auto_target
	var held: bool = world.player.stun_remaining > 0.0 or world.player.hold_remaining > 0.0 or world.player.fear_remaining > 0.0
	var at: String = "nobody"
	if is_instance_valid(target): at = "%s in_range=%s sees=%s" % [target.monster_name, world._target_in_current_weapon_range(target), world._sees_target(target)]
	return "effects=%s attack=%d %s target=%s held=%s walking=%s roam=%s on=%s" % [str(world.patch523_npc_spells.player_buffs.keys()), int(world.pending_attack.get("id", 0)), world.player.motion.state, at, held,
		world.player.path_index < world.player.click_path.size(), world.player.auto_roaming_navigation, world.player.auto_enabled]

## The monsters' effects on the player that refuse every attack: the original
## stuns of 하이드 (spell 61924 for 2 ~ 4 s, spell 63804 for 3 ~ 6 s).
func _stuns() -> Array:
	var ids: Array = []
	var debuffs: Dictionary = world.patch523_npc_spells.player_buffs
	for id: int in debuffs:
		if float(debuffs[id].values.get("CannotAttack", 0)) > 0.0: ids.append(id)
	return ids

## Waits until a stun or hold of the monsters there is over: the artifact
## refuses meanwhile, as it should. False when it never was.
func _free_to_move() -> bool:
	var began: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 20000:
		world.hp = world.max_hp
		if not moves._blocked(): return true
		await process_frame
	return check(false, "free to use an artifact within 20 s (dead %s, effects %s)" % [world.death_recovery.blocked(), str(world.patch523_npc_spells.player_buffs.keys())])

## Who is beside the player, and whether AUTO may choose them.
func _beside() -> Array:
	var near: Array = []
	for monster: Node in world.monsters_root.get_children():
		if monster is TwilightMonster and not monster.dead: near.append([roundi(monster.global_position.distance_to(world.player.global_position)), str(monster.monster_name), monster.permits_auto_selection()])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return near.slice(0, 8)

## The longest original stun there. A stop may be this long because of stuns.
const LONGEST_STUN_MS: int = 6000

## AUTO stays on over the move and does not stand still or walk back. The time
## an original stun refuses every attack is counted apart, with its own limit:
## stuns that follow one another without an end still fail.
func with_auto(artifact: Dictionary, box_of: Dictionary) -> void:
	world.player.set_auto_enabled(true)
	for i: int in 60:
		world.hp = world.max_hp
		await process_frame
	moves._ready_ms = 0
	if not await _free_to_move(): return
	var result: Dictionary = await moves.move(int(artifact.id))
	if not check(result.get("ok", false), "moved with AUTO on (%s)" % str(result.get("reason", ""))): return
	check(world.player.auto_enabled, "AUTO stays on")
	var landed: Vector2 = world.player.global_position
	var anchor: Vector2 = landed
	var hits: int = world.player_attacks_landed
	var began: int = Time.get_ticks_msec()
	var since: int = began
	var longest: int = 0
	var stood: Dictionary = {}
	var stunned: int = 0
	var stuns: Dictionary = {}
	var longest_stunned: int = 0
	var longest_stuns: Dictionary = {}
	var frame_ms: int = began
	var steps: Array[String] = []
	var doing: String = ""
	while Time.get_ticks_msec() - began < 15000:
		world.hp = world.max_hp
		var by: Array = _stuns()
		await process_frame
		var passed: int = Time.get_ticks_msec() - frame_ms
		frame_ms += passed
		# Only a frame that began and ended under a stun counts as stunned.
		if not by.is_empty() and not _stuns().is_empty():
			stunned += passed
			for id: int in by: stuns[id] = int(stuns.get(id, 0)) + passed
		if world.player.global_position.distance_to(anchor) > 8.0 or world.player_attacks_landed != hits:
			anchor = world.player.global_position
			hits = world.player_attacks_landed
			since = Time.get_ticks_msec()
			steps.clear()
			doing = ""
			stunned = 0
			stuns.clear()
		var now: String = _doing()
		if now != doing and steps.size() < 40:
			doing = now
			steps.append("+%d ms %s" % [Time.get_ticks_msec() - since, now])
		if stunned > longest_stunned:
			longest_stunned = stunned
			longest_stuns = stuns.duplicate()
		var still_ms: int = Time.get_ticks_msec() - since - stunned
		if still_ms > longest:
			longest = still_ms
			if longest > 1000: stood = {"stuns_ms":stuns.duplicate(), "until_ms":Time.get_ticks_msec() - began, "steps":steps.duplicate(), "beside":_beside()}
	evidence["auto"] = {"longest_still_ms":longest, "longest_stunned_ms":longest_stunned, "stuns_ms":longest_stuns, "stood":stood, "attacks":hits, "from_landing_px":roundi(world.player.global_position.distance_to(landed))}
	check(longest < 5000, "AUTO goes on from there (still %d ms: %s)" % [longest, str(stood)])
	check(longest_stunned <= LONGEST_STUN_MS + 500, "no stop is longer stunned than the longest original stun (%d ms: %s)" % [longest_stunned, str(longest_stuns)])
	world.player.set_auto_enabled(false)
