extends RefCounted
## BonusType MoveAttack (only BuffClass 84823, 우라칸): "이동 중 일반 공격 활성화".
## While the player walks (stick, tapped way or AUTO's way) the normal attack goes
## on at its own interval, on the chosen target or, with nothing chosen, on the
## nearest one in weapon range. That it starts without a press and picks the
## nearest is TWILIGHT's reading of the text (추정); the rows hold only the flag.
## A chosen user who is no enemy is struck only on a press or by AUTO: nobody
## becomes a player killer by walking past.
## The strike itself is the ordinary one (world._attack).
const RETRY_SECONDS: float = 0.1
var _wait: float = 0.0

func tick(world: Node, delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or world.auto_attack_timer > 0.0 or not world.pending_attack.is_empty() or not walking(world.player): return
	_wait = RETRY_SECONDS
	var chosen: bool = is_instance_valid(world.world_interactions) and not world.world_interactions.selections.is_empty()
	var target: TwilightMonster = world.selected_monster
	if not (is_instance_valid(target) and not target.dead and world._target_in_current_weapon_range(target) and world._sees_target(target)):
		target = null if chosen else world._nearest_visible_monster_in_weapon_range(true)
	if target != null and not world.player.auto_enabled and world.ai_users.excluded_from_nearest(target): return
	if target != null and world._auto_offense_ready(target): world._attack(not chosen)

static func walking(player: TwilightPlayer) -> bool:
	return player.path_index < player.click_path.size() or player.has_manual_movement()
