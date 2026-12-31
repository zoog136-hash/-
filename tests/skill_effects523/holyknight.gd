extends RefCounted
const JOB := "신성검사"

func run(t) -> void:
	time_clear(t)

## 타임 클리어 41551: one more 세인트 스턴 or 세인트 컨퓨즈 while its own reuse runs,
## loaded again 16 s later (LoadedSpellBullet 34, both spells in its mapping).
func time_clear(t) -> void:
	const CLEAR := "타임 클리어"
	const STUN := "세인트 스턴"
	const CONFUSE := "세인트 컨퓨즈"
	var world: Node = t.world
	var seconds: float = float(t.SOURCE.row("LoadedSpellBullet", 34).ReloadDelay) / 1000.0
	t.check(seconds == 16.0 and [41521, 41531].all(func(spell: int) -> bool: return int(t.SOURCE.row("SpellBulletMappingView", spell).BulletID) == 34), "one bullet for both, 16 s")
	for owned: bool in [false, true]:
		t.arrange([STUN, CONFUSE] + ([CLEAR] if owned else []), "한손검")
		for item: String in ["신성석", "명예 코인"]: world.inventory[item] = 1000
		var foe = t.spawn(Vector2(32, 0))
		var press := func(name: String) -> bool:
			world.mp = world._effective_max_mp()
			world.skill_global_cooldown = 0.0
			world.pending_attack.clear()
			t.skills.status.clear()
			foe.stun_remaining = 0.0
			return t.skills.cast(t.record(name), true)
		world.selected_monster = foe
		world.skill_cooldowns.clear()
		t.check(press.call(STUN) and not world.skill_cooldowns.has(CLEAR), "the first takes no bullet: " + world.hud.message_label.text)
		if not owned:
			t.check(not press.call(STUN), "without 타임 클리어 its reuse holds")
			continue
		t.check(str(t.resolved(CLEAR).activation) == "passive", "타임 클리어 is a passive")
		world.skill_cooldowns[STUN] = 3.0
		t.check(press.call(STUN), "once more during its reuse: " + world.hud.message_label.text)
		t.check(is_equal_approx(float(world.skill_cooldowns[STUN]), t.skills.cooldown_seconds(t.resolved(STUN))) and is_equal_approx(float(world.skill_cooldowns.get(CLEAR, 0)), seconds), "its reuse starts anew, the bullet loads for 16 s: %s" % [world.skill_cooldowns])
		t.check(not press.call(STUN), "not a third time")
		# Both are CastGroup 1624: after a 세인트 스턴 only the bullet lets 세인트 컨퓨즈 follow.
		world.skill_cooldowns.clear()
		t.check(press.call(STUN) and float(world.skill_cooldowns.get(CONFUSE, 0)) > 0.0, "세인트 스턴 holds 세인트 컨퓨즈 too")
		t.check(press.call(CONFUSE) and world.skill_cooldowns.has(CLEAR), "which follows with the bullet: " + world.hud.message_label.text)
		t.check(not press.call(CONFUSE) and not press.call(STUN), "then neither")
	# Its icon (BuffClass 93464) while it is loaded, and AUTO takes the use.
	world.skill_cooldowns.clear()
	world.active_skill_buffs.clear()
	t.pass_time(0.1)
	var held: Dictionary = world.active_skill_buffs.get(CLEAR, {})
	t.check(int(held.get("source_buff_class_id", 0)) == 93464 and bool(held.get("passive", false)), "loaded, its icon is shown: %s" % [held])
	var enemy = t.spawn(Vector2(32, 0))
	world.selected_monster = enemy
	world.pending_attack.clear()
	world.skill_global_cooldown = 0.0
	world.skill_cooldowns[STUN] = 5.0
	t.check(t.skills.auto_wants(t.record(STUN), enemy) and t.skills.cast(t.record(STUN), false), "AUTO uses it too")
	t.pass_time(0.1)
	t.check(not world.active_skill_buffs.has(CLEAR), "the icon goes with the use")
	world.skill_cooldowns.erase(CLEAR)
	t.pass_time(0.1)
	t.check(world.active_skill_buffs.has(CLEAR), "and is back when the next one is loaded")
	world.active_skill_buffs.clear()
	world.skill_cooldowns.clear()
