extends RefCounted
## TWILIGHT-made combat presentation (swing crescents, runtime glow halos,
## invented hit polygons) has no original sprite or rule behind it. The
## 라이트 LightRadius light is an original rule and is not gated here. The
## TWILIGHT art is never drawn for a game player (user rule 2026-12-08, as skill_vfx.gd does
## for authored skill art); original effects come only from the SP2 paths.
## Damage numbers and other text are not part of this rule.

static func active(player: Object) -> bool:
	# Original 523 only (user rule 2026-12-08): for any game player the
	# TWILIGHT-made combat art is never drawn, whatever the bank setting.
	# Only a standalone scene with no player keeps the old drawing API.
	return is_instance_valid(player)

## For nodes owned by the world: the world's player decides.
static func active_for_world(world: Object) -> bool:
	if not is_instance_valid(world): return false
	var player: Variant = world.get("player")
	return player is Object and active(player)
