extends SceneTree
## 설정 > 조작 > 자동 탐색 / 자동 사냥 제어 on actual Main (user 2026-12-23: the
## rows were saved but the game never read them): 선공 몬스터 우선 탐색, 최소 잔여
## HP / MP, 버프 스킬 사용, Safety Zone 자동 버프 사용, 귀환 주문서 자동 변경.
## Untouched, AUTO plays as before and the window shows that. With the pack an
## original attack and an original buff are cast by the real AUTO step.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const Prefs = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const WINDOW = preload("res://scripts/ui/original_ui/source_main_option_window.gd")
const ATTACK := "콜 라이트닝"
const CONTROL := "control/ListView_AutoControl/"

class SafeGround extends PlayableField:
	var safe: bool = true
	func is_safe(_point: Vector2) -> bool: return safe

var world: TwilightWorld
var origin: Vector2
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("AUTO_HUNT_SETTINGS_FAIL ", label)
	return ok

func reset() -> void:
	DirAccess.remove_absolute(Prefs.OPTION_PATH)
	Prefs.reload_saved()

func run() -> void:
	var kept: PackedByteArray = FileAccess.get_file_as_bytes(Prefs.OPTION_PATH) if FileAccess.file_exists(Prefs.OPTION_PATH) else PackedByteArray()
	reset()
	root.size = Vector2i(2000, 897)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	for i: int in 10: await process_frame
	var original: bool = not PRESENCE.SOURCE.not_installed()
	if check(QA.enter_game(world, "마법사"), "Main entered"):
		await QA.wait_for_aden_source(self, world)
		world.set_process(false)
		world.player.set_physics_process(false)
		world.field_population.set_process(false)
		if original: casts()
		if world.current523_aden_play_active: world.close_current523_aden_play(false)
		open_floor()
		untouched()
		aggressive_first()
		manner()
		pvp_potion()
		reserve()
		safe_zone()
		return_scroll()
	world.queue_free()
	for i: int in 4: await process_frame
	reset()
	if not kept.is_empty():
		var file := FileAccess.open(Prefs.OPTION_PATH, FileAccess.WRITE)
		file.store_buffer(kept)
		file.close()
	print("AUTO_HUNT_SETTINGS_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, original, "original skills cast by the AUTO step")))
	quit(0 if failures.is_empty() else 1)

func open_floor() -> void:
	world._clear_monsters()
	world._clear_drops()
	world.field_map = null
	world.astar = AStarGrid2D.new()
	world.astar.region = Rect2i(0, 0, 40, 40)
	world.astar.cell_size = Vector2.ONE * world.tile_size
	world.astar.update()
	origin = world._cell_to_world(Vector2i(20, 20))
	world.player.global_position = origin
	world.player.movement_locked = false

func untouched() -> void:
	var window: RefCounted = WINDOW.new()
	window._hud = weakref(world.hud) if "_hud" in window else null
	for row: Array in [[Prefs.AGGRESSIVE_FIRST_KEY, "off"], [Prefs.MANNER_KEY, "off"], [Prefs.PVP_POTION_KEY, "off"], [Prefs.QUEST_FIRST_KEY, "off"], [Prefs.HP_MIN_KEY, "on"], [Prefs.MP_MIN_KEY, "on"], [Prefs.MP_BUFF_KEY, "on"], [Prefs.SAFE_ZONE_KEY, "on"], [WINDOW.RETURN_KEY, "off"]]:
		check(window.row_value(row[0], "on") == row[1], "the window shows what the game does: %s" % str(row))
	world.auto_rules.refresh()
	var rules: RefCounted = world.auto_rules
	check(not rules.aggressive_first and not rules.manner and not rules.pvp_potion and rules.hp_percent == 0 and rules.mp_percent == 0 and rules.buffs_ignore_mp and rules.safe_zone == "on", "untouched: no rule acts")
	check(not FileAccess.file_exists(Prefs.OPTION_PATH), "looking stores nothing")
	# The row's 현재 / 최대 label reads the published maximum.
	check(int(world.hud.character_state.get("max_hp", 0)) > 0, "the HUD publishes the maximum")

func monster(at: Vector2, aggressive: bool) -> TwilightMonster:
	var actor: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":"선공" if aggressive else "비선공", "hp":900000, "lv":1, "mr":0, "ac":0, "ai":{"aggressive":aggressive}}, world.player, world, null)
	actor.set_physics_process(false)
	actor.global_position = at
	return actor

## The first target AUTO takes from here.
func first_target(ticks: int = 40) -> TwilightMonster:
	world.auto_target = null
	world.selected_monster = null
	world._clear_auto_target_search()
	world.auto_target_failed_paths.clear()
	world.player.auto_enabled = true
	for step: int in ticks:
		world.auto_target_next_search_ms = 0
		world.auto_attack_timer = 1.0
		world._run_auto_hunt()
		if is_instance_valid(world.auto_target): return world.auto_target
	return null

func aggressive_first() -> void:
	var tile: float = world.tile_size
	var near: TwilightMonster = monster(origin + Vector2(tile * 3.0, 0), false)
	var far: TwilightMonster = monster(origin + Vector2(-tile * 7.0, 0), true)
	check(first_target() == near, "untouched: the nearest monster first")
	Prefs.store(Prefs.AGGRESSIVE_FIRST_KEY, "on")
	check(first_target() == far, "On: the aggressive monster first")
	# A fight in progress is not dropped for a farther aggressive one, and a
	# nearer passive one does not take over from an aggressive target.
	for current: TwilightMonster in [near, far]:
		world.auto_target = current
		world.selected_monster = current
		for step: int in 10:
			world._auto_target_refresh_ms = 0
			world.auto_target_next_search_ms = 0
			world.auto_attack_timer = 1.0
			world._run_auto_hunt()
		check(world.auto_target == current, "On: the target stays: " + current.monster_name)
	# Out of the ordinary search range it has no priority.
	Prefs.store(Prefs.SEARCH_KEY, "off")
	far.global_position = origin + Vector2(-tile * 14.0, 0)
	check(first_target() == near, "탐색 범위 Off: a far aggressive monster has no priority")
	# One that cannot be reached does not hold AUTO.
	far.global_position = origin + Vector2(-tile * 7.0, 0)
	var cell: Vector2i = world._world_to_cell(far.global_position)
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			if x != 0 or y != 0: world.astar.set_point_solid(cell + Vector2i(x, y))
	check(first_target() == near, "an unreachable aggressive monster does not hold AUTO")
	world.astar.fill_solid_region(world.astar.region, false)
	near.free()
	far.free()
	world.auto_target = null
	world.selected_monster = null
	world.player.auto_enabled = false
	reset()

## 매너 모드: a monster an AI user attacked first is left alone.
func manner() -> void:
	var tile: float = world.tile_size
	var near: TwilightMonster = monster(origin + Vector2(tile * 3.0, 0), true)
	var free: TwilightMonster = monster(origin + Vector2(-tile * 6.0, 0), true)
	var user := Node2D.new()
	world.add_child(user)
	near.struck_by_ai_user(user)
	check(first_target() == near, "untouched: also a monster an AI user fights")
	Prefs.store(Prefs.MANNER_KEY, "on")
	check(first_target() == free, "On: the free monster, though it is farther")
	near.ai_user_foe = null
	check(first_target() == near, "On: once the AI user left, it is free again")
	# The player's own hit came first: the AI user who joins takes nothing away.
	free.free()
	near.ai_user_first = false
	near.damage_hit_count = 1
	near.struck_by_ai_user(user)
	check(first_target() == near, "On: a monster the player hit first stays the player's")
	# An AI user joining at the target in hand does not drop it.
	near.damage_hit_count = 0
	near.struck_by_ai_user(user)
	world.auto_target = near
	world.selected_monster = near
	for step: int in 10:
		world._auto_target_refresh_ms = 0
		world.auto_target_next_search_ms = 0
		world.auto_attack_timer = 1.0
		world._run_auto_hunt()
	check(world.auto_target == near, "On: the target in hand stays")
	near.set_meta("clan523_raid", 1)
	check(first_target() == near, "On: a clan raid boss is everybody's")
	near.free()
	user.free()
	world.auto_target = null
	world.selected_monster = null
	world.player.auto_enabled = false
	reset()

## PVP 시 물약 자동 사용 조건 100%.
func pvp_potion() -> void:
	var rules: RefCounted = world.auto_rules
	var state: RefCounted = world.ai_users.state
	var kept: int = state.player_fight_at
	var slider: int = int(world.get_consumable_auto_settings().hp_percent)
	state.on_attack("someone", state.PLAYER)
	check(state.player_in_pvp() and rules.item_settings(world, world.get_consumable_auto_settings()).hp_percent == slider, "untouched: the slider also in PvP")
	Prefs.store(Prefs.PVP_POTION_KEY, "on")
	check(rules.item_settings(world, world.get_consumable_auto_settings()).hp_percent == 100, "On: 100%% while an AI user attacks")
	check(int(world.get_consumable_auto_settings().hp_percent) == slider, "the slider itself is unchanged")
	var full: int = world._effective_max_hp()
	check(world.CONSUMABLE_AUTO.below_threshold(full - 1, full, 100) and not world.CONSUMABLE_AUTO.below_threshold(full, full, 100), "one HP missing drinks, full HP does not")
	state.player_fight_at = state.now() - 31
	check(rules.item_settings(world, world.get_consumable_auto_settings()).hp_percent == slider, "the slider again after the fight")
	state.on_attack("one", "two")
	check(not state.player_in_pvp(), "a fight between AI users is not the player's")
	state.on_attack(state.PLAYER, "someone")
	check(state.player_in_pvp(), "the player's own attack counts")
	state.player_fight_at = kept
	reset()

func reserve() -> void:
	var service: RefCounted = world.original_skills
	var max_hp: int = int(world.hud.character_state.max_hp)
	var max_mp: int = int(world.hud.character_state.max_mp)
	var keep_hp: int = ceili(max_hp * 0.4)
	var keep_mp: int = ceili(max_mp * 0.5)
	Prefs.store(Prefs.HP_MIN_KEY + "#slider", 40)
	Prefs.store(Prefs.MP_MIN_KEY + "#slider", 50)
	world.player.auto_enabled = true
	world.auto_rules.begin(world)
	check(service.auto_reserve_hp == keep_hp and service.auto_reserve_mp == keep_mp, "AUTO keeps 40%% HP and 50%% MP (%d, %d)" % [service.auto_reserve_hp, service.auto_reserve_mp])
	var skill: Dictionary = {"id":"reserve", "name":"reserve", "mp":5, "hp":3}
	world.hp = keep_hp + 3
	world.mp = keep_mp + 5
	check(service.cost_reason(skill, false).is_empty(), "exactly the reserve left: cast")
	world.mp -= 1
	check(service.cost_reason(skill, false) == "최소 잔여 MP", "one MP less: not cast")
	world.mp += 1
	world.hp -= 1
	check(service.cost_reason(skill, false) == "최소 잔여 HP", "one HP less: not cast")
	check(service.cost_reason({"id":"free", "name":"free", "mp":0, "hp":0}, false).is_empty(), "a free skill is cast below the reserve")
	world.auto_rules.end(world)
	check(service.cost_reason(skill, false).is_empty(), "by hand there is no reserve")
	world.auto_rules.begin(world, true)
	check(service.auto_reserve_mp == 0 and service.auto_reserve_hp == keep_hp, "buffs do not follow the MP reserve")
	world.auto_rules.end(world)
	Prefs.store(Prefs.MP_BUFF_KEY, "off")
	world.auto_rules.begin(world, true)
	check(service.auto_reserve_mp == keep_mp, "버프 스킬 사용 Off: buffs follow it")
	world.auto_rules.end(world)
	for key: String in [Prefs.HP_MIN_KEY, Prefs.MP_MIN_KEY]: Prefs.store(key, "off")
	world.auto_rules.begin(world)
	check(service.auto_reserve_mp == 0 and service.auto_reserve_hp == 0, "the rows Off: no reserve")
	world.auto_rules.end(world)
	reset()
	Prefs.store(Prefs.MP_MIN_KEY + "#slider", 50)
	world.player.auto_enabled = false
	world.auto_rules.begin(world)
	check(service.auto_reserve_mp == 0, "자동 사냥시 only: AUTO off has no reserve")
	reset()

func safe_zone() -> void:
	var rules: RefCounted = world.auto_rules
	var ground := SafeGround.new()
	world.field_map = ground
	var settings: Dictionary = world.get_consumable_auto_settings()
	var slots: Array = world.quickslots
	world.hp = world._effective_max_hp()
	check(not rules.held_in_safe_zone(world) and world._auto_item_entries(settings, world.hp) == slots, "On: slots work in a safety zone")
	Prefs.store(Prefs.SAFE_ZONE_KEY, "off")
	check(rules.held_in_safe_zone(world) and world._auto_item_entries(settings, world.hp).is_empty(), "Off: slotted items wait in a safety zone")
	ground.safe = false
	check(not rules.held_in_safe_zone(world) and world._auto_item_entries(settings, world.hp) == slots, "Off: outside they work")
	ground.safe = true
	Prefs.store(Prefs.SAFE_ZONE_KEY, "Move")
	world.player.clear_click_path()
	check(rules.held_in_safe_zone(world), "동작 감지: standing still they wait")
	world.player.set_manual_click_path(PackedVector2Array([origin + Vector2(200, 0)]), origin + Vector2(200, 0))
	check(not rules.held_in_safe_zone(world), "동작 감지: moving they work")
	world.player.clear_click_path()
	world.field_map = null
	reset()

func return_scroll() -> void:
	var window: RefCounted = WINDOW.new()
	window._hud = weakref(world.hud)
	for on: bool in [true, false]:
		window.choose(WINDOW.RETURN_KEY, "on" if on else "off")
		check(world.get_regional_return_enabled() == on and window.row_value(WINDOW.RETURN_KEY) == ("on" if on else "off"), "귀환 주문서 자동 변경 %s reaches its owner" % on)
	window.choose(Prefs.QUEST_FIRST_KEY, "on")
	check(not Prefs.has(Prefs.QUEST_FIRST_KEY) and not str(world.hud.message_label.text).is_empty(), "퀘스트 몬스터 우선 says why it stays Off")

## An original attack skill through the real AUTO step, at the edge of the reserve.
func casts() -> void:
	world.level = 85
	var catalog: RefCounted = world.original_skills.catalog
	var record: Dictionary = catalog.record_for(ATTACK)
	catalog.learned[str(record.id)] = 1
	catalog.revision += 1
	world._rebuild_skill_record_index()
	world._invalidate_equipment_static()
	for i: int in world.quickslots.size(): world.quickslots[i] = {}
	world.quickslots[0] = {"kind":"skill", "id":str(record.id), "auto":true}
	var ground: Vector2 = preload("res://tests/active_source_test_positions.gd").combat(world, [Vector2(40, 0)])
	if ground.is_finite(): world.player.global_position = ground
	world._clear_monsters()
	world._clear_drops()
	var target: TwilightMonster = monster(world.player.global_position + Vector2(40, 0), false)
	var max_mp: int = int(world.hud.character_state.max_mp)
	var cost: int = world.STAT_EFFECTS523.skill_mp(world, world._skill_record(ATTACK))
	evidence["attack"] = {"cost":cost, "max_mp":max_mp}
	for row: Array in [[0, cost, true], [50, ceili(max_mp * 0.5) + cost, true], [50, ceili(max_mp * 0.5) + cost - 1, false]]:
		Prefs.store(Prefs.MP_MIN_KEY + "#slider", row[0])
		world.player.cancel_attack()
		world.pending_attack.clear()
		world.skill_cooldowns.clear()
		world.skill_global_cooldown = 0.0
		world.hp = world._effective_max_hp()
		world.mp = row[1]
		world.player.auto_enabled = true
		world.auto_target = target
		world.selected_monster = target
		world.auto_attack_timer = 1.0
		world._run_auto_hunt()
		var name: String = str(world.pending_attack.get("original_skill", {}).get("name", ""))
		check((name == ATTACK) == row[2] and world.original_skills.auto_reserve_mp == 0, "%d%% reserve, %d MP: %s" % [row[0], row[1], "cast" if row[2] else "not cast"])
	world.player.auto_enabled = false
	world.player.cancel_attack()
	world.pending_attack.clear()
	world.auto_target = null
	world.selected_monster = null
	target.free()
	reset()
