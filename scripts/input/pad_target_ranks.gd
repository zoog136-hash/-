extends RefCounted
## 설정 > 게임 > 버추얼 패드 대상 선택 (Option_Tab_Game Nd_Select): "버추얼 패드를 탭
## 할 때마다 선택 우선 순위에 따라서 대상이 자동으로 선택됩니다." The ticked boxes in
## order, the nearest on screen within each. Repeated taps walk through the
## targets before starting over. With no box ticked (the authored state, and how
## the game always played) a tap only turns the player's own selection list.
## 5 순위 퀘스트 몬스터 has no candidate: no quest here stays in progress.
const Prefs = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const PLAYER := "player"
## Sight lines per tap stop here; a crowd behind a wall must not cost a frame.
const SIGHT_BUDGET_USEC: int = 3000
## Targets of this run of taps. The run ends when the last pick is no longer
## the target (killed, let go, or another one chosen by hand).
var _seen: Dictionary[String, bool] = {}
var _last: String = ""

## The next target for a tap, or null.
func next(picks: Node, world: Node) -> TwilightMonster:
	var ranks: Array[int] = Prefs.pad_ranks()
	if ranks.is_empty() or world._source_combat_targets_hidden() or world._equipment523_locked_target() != null or picks.primary_is_npc(): return null
	var current: TwilightMonster = picks.primary_monster()
	if current == null: current = world.selected_monster if is_instance_valid(world.selected_monster) else null
	var rows: Array[Array] = []
	var origin: Vector2 = world.player.global_position
	var automatic: bool = world.player.auto_enabled
	var now: int = Time.get_ticks_msec()
	for node: Node in world.monsters_root.get_children():
		var monster := node as TwilightMonster
		if monster == null or monster == current or monster.dead or monster.concealed523 or monster.is_queued_for_deletion() or not monster.is_visible_in_tree(): continue
		var rank: int = _rank(monster, ranks, world, automatic)
		if rank < 0 or not world.equipment523_can_detect(monster) or not picks.monster_in_view(monster): continue
		# AUTO would stand still for a target it cannot fight or reach.
		if automatic and (world._auto_stall_watch.excluded(world._auto_target_life_key(monster), now) or world._auto_target_stuck(monster, now) \
			or int(world.auto_target_failed_paths.get(world._auto_target_failure_key(monster), 0)) > now): continue
		if world.field_map != null and world.field_map.is_safe(monster.global_position): continue
		rows.append([rank, origin.distance_squared_to(monster.global_position), monster])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	if current == null or _key(current) != _last: _seen.clear()
	if current != null: _seen[_key(current)] = true
	var started: int = Time.get_ticks_usec()
	for fresh: bool in [true, false]:
		for row: Array in rows:
			if fresh and _seen.has(_key(row[2])): continue
			if Time.get_ticks_usec() - started > SIGHT_BUDGET_USEC: return null
			if not world._has_line_of_sight_world(origin, row[2].global_position): continue
			if not fresh: _seen.clear()
			_last = _key(row[2])
			_seen[_last] = true
			return row[2]
	return null

static func _key(monster: TwilightMonster) -> String: return "%d:%d" % [monster.get_instance_id(), monster.life_id]

## The place of the first ticked rank `monster` belongs to, or -1.
func _rank(monster: TwilightMonster, ranks: Array[int], world: Node, automatic: bool) -> int:
	var user: Variant = monster.get("user_id") # AI users only
	if automatic and not monster.permits_auto_selection(): return -1
	for place: int in ranks.size():
		var fits: bool = false
		match ranks[place]:
			1: fits = user != null and monster.get("foe_kind") == PLAYER and not monster.get("retreating")
			2: fits = user == null and monster.aggro_remaining > 0.0 and not monster.returning_home and not is_instance_valid(monster.ai_user_foe)
			3: fits = user != null and world.ai_users.state.at_war(PLAYER, str(user))
			4: fits = user == null and bool(monster.ai.get("aggressive", false))
			6: fits = user == null
		if fits: return place
	return -1
