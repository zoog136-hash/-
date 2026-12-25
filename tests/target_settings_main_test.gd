extends SceneTree
## 설정 > 게임 on actual Main (user 2026-12-23: the rows were saved but the game
## never read them): 대상 선택 상태 유지, 픽업 셀렉터 사용 and the ranks of
## 버추얼 패드 대상 선택. Untouched, nothing changes. No original art needed.
const QA = preload("res://tests/qa_class_selection.gd")
const Prefs = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const COORD = preload("res://scripts/maps/world_coordinates.gd")
const AI_SERVICE = preload("res://scripts/ai_users/ai_user_service.gd")
class SafeField extends PlayableField:
	func is_safe(_point: Vector2) -> bool: return true

var world: TwilightWorld
var picks: Node
var home: Vector2
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("TARGET_SETTINGS_FAIL ", label)
	return ok

func reset() -> void:
	DirAccess.remove_absolute(Prefs.OPTION_PATH)
	Prefs.reload_saved()

func settle(seconds: float) -> void:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until: await process_frame

func run() -> void:
	var kept: PackedByteArray = FileAccess.get_file_as_bytes(Prefs.OPTION_PATH) if FileAccess.file_exists(Prefs.OPTION_PATH) else PackedByteArray()
	reset()
	root.size = Vector2i(2000, 897)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	for i: int in 6: await process_frame
	if check(QA.enter_game(world, "기사"), "Main entered"):
		await QA.wait_for_aden_source(self, world)
		if world.current523_aden_play_active: world.close_current523_aden_play(false)
		world.set_process(false)
		world.player.set_physics_process(false)
		world.field_population.set_process(false)
		world.original_population.set_process(false)
		world._clear_monsters()
		world.field_map = null
		world.astar = AStarGrid2D.new()
		world.astar.region = Rect2i(0, 0, 60, 60)
		world.astar.cell_size = Vector2.ONE * world.tile_size
		world.astar.update()
		picks = world.world_interactions
		home = world._cell_to_world(Vector2i(30, 30))
		await stand(home)
		await keep_target()
		await kept_npc()
		await held_name()
		await ranks()
	world.queue_free()
	await process_frame
	reset()
	if not kept.is_empty():
		var file := FileAccess.open(Prefs.OPTION_PATH, FileAccess.WRITE)
		file.store_buffer(kept)
		file.close()
	print("TARGET_SETTINGS_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)

func stand(at: Vector2) -> void:
	world.player.global_position = at
	world.player.camera.reset_smoothing()
	world.player.camera.force_update_scroll()
	await process_frame
	await process_frame

func monster(named: String, at: Vector2, aggressive: bool = false) -> TwilightMonster:
	var actor: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":named, "hp":90000, "lv":1, "mr":0, "ac":0, "ai":{"aggressive":aggressive}}, world.player, world, null)
	actor.set_physics_process(false)
	actor.global_position = at
	return actor

func user(at: Vector2) -> TwilightMonster:
	var service: Variant = world.ai_users
	service.state.ensure_roster(1, 50, world.rng)
	var id: String = str(service.state.state.roster.keys()[0])
	var actor: TwilightMonster = AI_SERVICE.AI_SCENE.instantiate()
	world.monsters_root.add_child(actor)
	actor.call("configure", service, world, service.state.member(id), service.stats_for(service.state.member(id)))
	actor.set_physics_process(false)
	actor.global_position = at
	return actor

func keep_target() -> void:
	var actor: TwilightMonster = monster("유지", home + Vector2(100, 0))
	for keep: bool in [false, true]:
		if keep: Prefs.store(Prefs.KEEP_TARGET_KEY, "on")
		picks.select_monster(actor)
		await settle(0.3)
		await stand(home + Vector2(-900, 0))
		await settle(0.6)
		check((picks.primary_monster() == actor) == keep, "대상 선택 상태 유지 %s: %s" % ["On" if keep else "Off", "kept" if picks.primary_monster() == actor else "let go"])
		await stand(home)
	actor.dead = true
	await settle(0.4)
	check(picks.selections.is_empty(), "On: a dead target is still let go")
	actor.free()
	picks.clear_selection()
	reset()

## On: an NPC is still let go, or AUTO would wait for it for ever.
func kept_npc() -> void:
	Prefs.store(Prefs.KEEP_TARGET_KEY, "on")
	var field: Variant = world.field_map
	world.field_map = PlayableField.new()
	world.field_map.data = {"npc_spawn":[{"id":"qa-kept", "name":"유지 시험", "role":"talk", "position":[home.x + 100.0, home.y]}]}
	picks._npc_count = -1
	picks.append_target(picks.npc_entries()[-1])
	await settle(0.3)
	check(picks.primary_is_npc(), "On: an NPC on screen stays selected")
	await stand(home + Vector2(-900, 0))
	await settle(0.6)
	check(picks.selections.is_empty(), "On: an NPC off screen is let go")
	world.field_map = field
	picks._npc_count = -1
	await stand(home)
	reset()

func press(at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 2
	event.position = at
	event.pressed = down
	root.push_input(event, true)
	await process_frame

func held_name() -> void:
	var actor: TwilightMonster = monster("이름", home + Vector2(120, -20))
	var other: TwilightMonster = user(home + Vector2(-120, 60))
	# Off (untouched): a press shows nothing that was not there.
	for on: bool in [false, true]:
		if on: Prefs.store(Prefs.PRESS_NAME_KEY, "on")
		Prefs.store(Prefs.CHARACTER_NAMES_KEY, "off")
		other.call("set_name_card_shown", false)
		actor.name_label.hide()
		var at: Vector2 = COORD.world_to_screen(root, actor.global_position + Vector2(0, -28))
		await press(at, true)
		check(picks.first_target.get("key", "") == picks.monster_entry(actor).key, "the press lands on the monster")
		check(actor.name_label.visible == on, "monster held with the row %s" % on)
		if on:
			actor._refresh_overhead_ui(9999.0)
			check(actor.name_label.visible and not actor.hp_bar.visible, "a far held target keeps its name, not its bar")
		await press(at, false)
		check(not actor.name_label.visible, "released: the name goes again")
		picks.clear_selection()
		world.player.clear_click_path()
	# An AI user has no body to press without the original art: the same call.
	picks._show_held_name(picks.monster_entry(other))
	check(other.name_label.modulate.a == 1.0, "a held AI user shows the name 출력 hides")
	other.call("refresh_name")
	check(other.name_label.modulate.a == 1.0, "and keeps it while held")
	picks.cancel_gesture()
	check(other.name_label.modulate.a == 0.0, "released: hidden again")
	Prefs.store(Prefs.PRESS_NAME_KEY, "on")
	actor.name_label.show()
	var spot: Vector2 = COORD.world_to_screen(root, actor.global_position + Vector2(0, -28))
	await press(spot, true)
	actor._refresh_overhead_ui(9999.0)
	check(actor.name_label.visible, "a shown name also stays while the held target walks off")
	actor._refresh_overhead_ui(10.0)
	await press(spot, false)
	check(actor.name_label.visible, "a name already shown stays")
	picks.clear_selection()
	world.player.clear_click_path()
	actor.free()
	other.free()
	reset()

func tap() -> TwilightMonster:
	world.hud.joystick.center_pressed.emit()
	world.hud.joystick.center_tapped.emit()
	return picks.primary_monster()

func tick(list: Array) -> void:
	reset()
	for rank: int in list: Prefs.store(Prefs.PAD_RANK_KEY + str(rank), "on")
	picks.clear_selection()

func ranks() -> void:
	var near: TwilightMonster = monster("가까운", home + Vector2(60, 0))
	var middle: TwilightMonster = monster("선공", home + Vector2(120, 0), true)
	var far: TwilightMonster = monster("공격 중", home + Vector2(-180, 0))
	far.aggro_remaining = 5.0
	var foe: TwilightMonster = user(home + Vector2(0, 120))
	foe.set("foe_kind", "player")
	var hidden: TwilightMonster = monster("화면 밖", home + Vector2(700, 0), true)
	picks.clear_selection()
	check(tap() == null, "untouched: a tap with nothing selected does nothing")
	picks.select_monster(near)
	check(tap() == near and picks.selections.size() == 1, "untouched: one selected target stays")
	tick([6])
	check([tap(), tap(), tap(), tap()] == [near, middle, far, near], "6 순위: the nearest, then on through them, then again")
	tick([4, 6])
	check([tap(), tap()] == [middle, near], "4 before 6: the aggressive one first")
	tick([2, 4])
	check([tap(), tap(), tap()] == [far, middle, far], "2 before 4, and nothing outside the ticked boxes")
	tick([1, 2])
	check([tap(), tap()] == [foe, far], "1 순위: a user attacking the player")
	foe.set("retreating", true)
	picks.clear_selection()
	check(tap() == far, "a retreating user is not attacking")
	foe.set("retreating", false)
	tick([3])
	# The roster gives some clans a hostile standing by itself.
	var state: RefCounted = world.ai_users.state
	var clan: String = state.clan_of(str(foe.get("user_id")))
	if clan.is_empty():
		check(tap() == null, "3 순위: a user without a clan is nobody's enemy")
	else:
		state.state.declared.erase(clan)
		state.state.clan_grudges.erase(clan)
		check((tap() == foe) == state.at_war("player", str(foe.get("user_id"))), "3 순위 follows the clan's standing")
		state.state.declared[clan] = true
		picks.clear_selection()
		check(tap() == foe, "3 순위: a user of a clan at war")
	tick([1, 3, 6])
	world.player.auto_enabled = true
	check(tap() == near, "자동 사냥 중: only monsters")
	world.player.auto_enabled = false
	tick([6])
	Prefs.store(Prefs.PAD_SELECT_KEY, "off")
	check(tap() == null, "버추얼 패드 대상 선택 Off: a tap does nothing")
	tick([6])
	picks.append_target(picks.monster_entry(near))
	picks.append_target(picks.monster_entry(far))
	check(tap() == far and picks.selections.size() == 2, "two selected: the list turns as before")
	tick([4])
	check(tap() == middle and tap() == middle, "nothing else in the box keeps the target, never one off screen")
	unreachable(near, [middle, far, hidden])
	picks.clear_selection()
	for actor: Node in [near, middle, far, foe, hidden]: actor.free()
	reset()

## AUTO lets go of a rank pick it cannot walk to and hunts on; one the player
## touched stays (as before).
func unreachable(near: TwilightMonster, others: Array) -> void:
	for other: TwilightMonster in others: other.global_position = home + Vector2(5000, 5000)
	near.global_position = home + Vector2(world.tile_size * 5.0, 0)
	for by_hand: bool in [false, true]:
		tick([6])
		world.auto_target_failed_paths.clear()
		world.auto_target_stuck_until.clear()
		world.player.auto_enabled = true
		if by_hand: picks.select_monster(near)
		else: check(tap() == near, "the pad picks it")
		_wall(near)
		for step: int in 30:
			world.auto_repath_timer = 0.0
			world.auto_attack_timer = 1.0
			world._run_auto_hunt()
		check((picks.primary_monster() == near) == by_hand, "unreachable, %s: %s" % ["by hand" if by_hand else "by rank", "kept" if picks.primary_monster() == near else "let go"])
		if not by_hand: check(tap() == null, "and the pad does not pick it again at once")
		world.player.auto_enabled = false
		world.astar.fill_solid_region(world.astar.region, false)

	# The player's own targets behind the pick stay, and a touch makes it theirs.
	tick([6])
	tap()
	picks.append_target(picks.monster_entry(others[0]))
	picks.release_ranked()
	check(picks.primary_monster() == others[0] and picks.selections.size() == 1, "only the pick itself is let go")
	tick([6])
	tap()
	picks.select_monster(near)
	picks.release_ranked()
	check(picks.primary_monster() == near, "a touched pick is the player's own")

	# One that walks into a safety zone is let go as well.
	tick([6])
	world.auto_target_failed_paths.clear()
	world.player.auto_enabled = true
	check(tap() == near, "picked outside the zone")
	world.field_map = SafeField.new()
	world.field_map.astar = world.astar
	world._run_auto_hunt()
	world.field_map = null
	world.player.auto_enabled = false
	check(picks.selections.is_empty() and world.auto_target == null, "a pick in a safety zone is let go")

func _wall(actor: TwilightMonster) -> void:
	var cell: Vector2i = world._world_to_cell(actor.global_position)
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			if x != 0 or y != 0: world.astar.set_point_solid(cell + Vector2i(x, y))
