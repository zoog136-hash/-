extends "res://tests/elemental_weapon_original_main_test.gd"
## A repeat shot (트리플 애로우 ON) in auto combat changes MP and, when it pays,
## one arrow stack. It must not derive the whole character sheet again
## (phone 523.2278: hud.publish_stats 224-236 ms inside attack.repeat):
##  - paid with the worn shop arrows (already so before);
##  - with 무형 화살, which names arrows and spends nothing.
## The sheet shown after the shot is the one a full publish makes. The shot that
## uses up the last arrows still gets that publish: the worn ammunition changes.
const TRIPLE := "lm_b9f1605d690c64f7"
const ARROWS := "상급 오리하루콘 화살 (각인)" # The worn shop arrows of the phone's save.

func marker() -> String: return "REPEAT_SHOT_PUBLISH"

func cases() -> void:
	var place: Vector2 = POSITIONS.combat(world, [Vector2(40, 0)], 25)
	if check(place.is_finite(), "a place outside the towns"): world.player.global_position = place
	var target: TwilightMonster = arrange("활")
	catalog.learned[TRIPLE] = 1
	world.inventory[ARROWS] = 900
	world.equipped_ammo = ARROWS
	world.mark_ownership_changed()
	skills.progression.on[TRIPLE] = true
	world._update_hud()
	shot(target, "worn arrows", 0, 3)
	world.inventory[ARROWS] = 3
	world.mark_ownership_changed()
	world._update_hud()
	shot(target, "the last arrows", 1, 3)
	# 무형 화살: too few arrows for three, then none.
	world.inventory[ARROWS] = 2
	world.mark_ownership_changed()
	world._update_hud()
	check(world._shoots_invisible_arrow(3), "무형 화살")
	shot(target, "무형 화살 with two arrows left", 0, 0)
	world.inventory.erase(ARROWS)
	world.mark_ownership_changed()
	world._update_hud()
	shot(target, "무형 화살 without arrows", 0, 0)
	skills.progression.on.erase(TRIPLE)

func sheet() -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in world.hud.character_state: out[key] = JSON.stringify(world.hud.character_state[key], "", true, true)
	return out

func shot(target: TwilightMonster, label: String, full: int, arrows: int) -> void:
	world.pending_attack.clear()
	world.player.cancel_attack()
	world.skill_global_cooldown = 0.0
	world.skill_cooldowns.clear()
	world.mp = 500
	world._refresh_combat_hud()
	target.hp = target.max_hp
	var before: int = int(world.hud_publish_counts.full)
	var held_arrows: int = int(world.inventory.get(ARROWS, 0))
	if not check(skills.progression.try_repeat(target), "%s: the shot is made (%s)" % [label, skills.progression.last_repeat_refusal]): return
	check(int(world.hud_publish_counts.full) - before == full, "%s: %d full publishes, not %d" % [label, int(world.hud_publish_counts.full) - before, full])
	check(world.mp < 500 and held_arrows - int(world.inventory.get(ARROWS, 0)) == arrows, "%s: its MP and %d arrows" % [label, arrows])
	var shown: Dictionary = sheet()
	world._update_hud()
	var whole: Dictionary = sheet()
	var different: Array = whole.keys().filter(func(key: Variant) -> bool: return shown.get(key) != whole[key])
	check(different.is_empty(), "%s: the sheet of a full publish: %s" % [label, different.map(func(key: Variant) -> Array: return [key, str(shown.get(key)).left(60), str(whole[key]).left(60)])])
