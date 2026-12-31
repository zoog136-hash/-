extends RefCounted
## Whom a boss fights when the player and AI users strike it together (user
## decision 2026-12-24). After an attack of the boss the original value
## NpcAttack.ChangeTarget of that attack's row is the chance, in percent, that it
## turns to another one who struck it in the last MEMORY_SECONDS and whom it can
## reach. Reading the value as a percentage is an inference (추정): the original
## tables hold the number without an explanation. 0 leaves everything as it was:
## the boss answers the AI user who struck it last.
const AI_POLICY = preload("res://scripts/monsters/monster_ai_policy.gd")
const ROUTE = preload("res://scripts/monsters/nearest_route.gd")
## `boss` is a TwilightMonster, not typed so on purpose: see monster_visual.gd `actor`.
const MEMORY_SECONDS: float = 10.0
const PLAYER: int = 0
const NOBODY: int = -1
static var rng := RandomNumberGenerator.new()
var clock: float = 0.0
## PLAYER or the AI user's instance id -> game time of the last hit.
var hits: Dictionary[int, float] = {}
## The one it turned to by itself. A hit of another does not draw it away again.
var held: int = NOBODY
var chance: int = 0
var struck: int = NOBODY

## A hit by the player (null) or by an AI user.
func note(boss: CharacterBody2D, by: Node) -> void:
	hits[PLAYER if by == null else by.get_instance_id()] = clock
	if by != null and held == NOBODY: boss.ai_user_foe = by

## An attack on `at` (null: the player) began; the turn is decided once it ended.
func attacked(at: Node, change_target: int) -> void:
	chance = clampi(change_target,0,100)
	struck = PLAYER if at == null else at.get_instance_id()

func tick(boss: CharacterBody2D, delta: float) -> void:
	clock += delta
	for id: int in hits.keys():
		if clock - hits[id] > MEMORY_SECONDS: hits.erase(id)
	if held != NOBODY and not _holds(boss): _let_go(boss)
	if chance <= 0 or boss.motion.active or not TwilightMonster._path_budget_open(): return
	var wins: bool = rng.randi_range(1,100) <= chance
	chance = 0
	if not wins: return
	var others: Array[int] = []
	for id: int in hits:
		if id != struck and reachable(boss,id): others.append(id)
	if not others.is_empty(): _turn_to(boss,others[rng.randi_range(0,others.size()-1)])

func _turn_to(boss: CharacterBody2D, id: int) -> void:
	held = id
	boss.ai_user_foe = null if id == PLAYER else instance_from_id(id)
	boss.aggro_remaining = maxf(boss.aggro_remaining,MEMORY_SECONDS)
	boss.returning_home = false
	boss._forget_routes()
	boss.path = PackedVector2Array(); boss.path_index = 0
	boss.repath_cooldown = 0.0
	boss.sight_clock = 0.0

func _holds(boss: CharacterBody2D) -> bool:
	if not hits.has(held): return false
	if held == PLAYER: return not boss.returning_home and _present(boss,PLAYER)
	return is_instance_valid(boss.ai_user_foe) and boss.ai_user_foe.get_instance_id() == held and boss.foe_blocked_remaining <= 0.0 and _present(boss,held)

## Back to the rule without a choice: the AI user who struck last, else the player.
func _let_go(boss: CharacterBody2D) -> void:
	var gone: int = held
	held = NOBODY
	var latest: int = NOBODY
	for id: int in hits:
		if id != PLAYER and id != gone and _present(boss,id) and (latest == NOBODY or hits[id] > hits[latest]): latest = id
	if latest != NOBODY: boss.ai_user_foe = instance_from_id(latest)
	elif gone != PLAYER and not _present(boss,gone): boss.ai_user_foe = null

## Alive, near enough, seen and outside a safe zone.
func _present(boss: CharacterBody2D, id: int) -> bool:
	var field: Object = boss.world_controller.field_map
	if id != PLAYER:
		var user: Object = instance_from_id(id)
		return is_instance_valid(user) and not user.dead and not user.is_queued_for_deletion() \
			and boss.global_position.distance_to(user.global_position) <= TwilightMonster.AI_USER_FOE_DROP_DISTANCE \
			and (field == null or not field.is_safe(user.global_position))
	var player: Node2D = boss.target_player
	if not is_instance_valid(player) or not boss._target_attackable() or boss.source_option_cannot_see(): return false
	if boss.world_controller.has_method("is_player_concealed") and boss.world_controller.is_player_concealed(): return false
	return not AI_POLICY.should_disengage(field != null,field != null and field.is_safe(player.global_position),false,
		boss.global_position.distance_to(boss.home_position),player.global_position.distance_to(boss.home_position),
		boss.global_position.distance_to(player.global_position),MEMORY_SECONDS,float(boss.ai.get("aggro_radius",550.0)),float(boss.ai.get("leash_distance",1050.0)))

## Present, and either in its range or on a way the bounded chase search finds.
func reachable(boss: CharacterBody2D, id: int) -> bool:
	if not _present(boss,id): return false
	var goal: Vector2 = boss.target_player.global_position if id == PLAYER else (instance_from_id(id) as Node2D).global_position
	var field: Object = boss.world_controller.field_map
	if boss.global_position.distance_to(goal) <= boss.current_attack_range() and boss.world_controller._has_line_of_sight_world(boss.global_position,goal): return true
	if boss.source_host_stationary or boss.is_held(): return false
	if field == null or field.line_clear(boss.global_position,goal): return true
	if not field is OriginalPlayableField: return not boss.world_controller.find_world_path(boss.global_position,goal).is_empty()
	var started: int = Time.get_ticks_usec()
	var found: bool = not ROUTE.search(field,boss.global_position,goal,TwilightMonster.PATH_SEARCH_NODES).path.is_empty()
	TwilightMonster._path_budget_spent += Time.get_ticks_usec() - started
	return found
