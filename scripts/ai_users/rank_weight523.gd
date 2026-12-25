extends RefCounted
## The two weight exceptions of the 랭킹 bonus.
## '무게 50% 이상일 때 HP/MP 자연 회복' (HPMPRegenOverWeight): the same exception
## a worn item with that row gives. Read by the three weight rules of recovery,
## only when the weight would stop it.
static func keeps_recovery(world: Object) -> bool:
	return _held(world, "hpmp_regen_over_weight")

## '무게 82% 이상일 때 공격 가능' (AttackAbleOverWeight), for weight_penalty523.
static func attacks_freely(world: Object) -> bool:
	return _held(world, "attack_over_weight")

static func _held(world: Object, key: String) -> bool:
	var users: Variant = world.get("ai_users")
	return users is Object and users.get("state") is Object and int(users.state.ranking.buff_value("player", key)) > 0
