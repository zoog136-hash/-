extends RefCounted
## '무게 50% 이상일 때 HP/MP 자연 회복' (HPMPRegenOverWeight) of the 랭킹 bonus:
## the same exception a worn item with that row gives. Read by the three weight
## rules of recovery, only when the weight would stop it.
static func keeps_recovery(world: Object) -> bool:
	var users: Variant = world.get("ai_users")
	return users is Object and users.get("state") is Object and int(users.state.ranking.buff_value("player", "hpmp_regen_over_weight")) > 0
