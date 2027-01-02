extends "res://tests/elemental_weapon_original_main_test.gd"
## A repeat shot (트리플 애로우 ON) in auto combat changes MP and, when it pays,
## one arrow stack. It must not derive the whole character sheet again
## (phone 523.2278: hud.publish_stats 224-236 ms inside attack.repeat):
##  - paid with the worn shop arrows (already so before);
##  - with 무형 화살, which names arrows and spends nothing;
##  - with a combination applied, as long as the shot leaves it as it is.
## The sheet shown after the shot is the one a full publish makes. The shot that
## uses up the last arrows still gets that publish: the worn ammunition changes.
const TRIPLE := "lm_b9f1605d690c64f7"
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const ORIGIN = {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}
const QUEEN := 244 # 이실로테의 보호 +5 in the bag: 최대 HP +1000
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
	first_second(target)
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
	combination(target)
	skills.progression.on.erase(TRIPLE)

## The world's first second after a load, and the second after a new level, looked
## at clocks and rules that had moved no stat, yet counted as an equipment
## change: the first attack derived the whole sheet again (phone 523.2622:
## attack.repeat 285 ms with hud.publish_stats 208 ms inside).
func first_second(target: TwilightMonster) -> void:
	world.inventory[ARROWS] = 900
	world.equipped_ammo = ARROWS
	world.mark_ownership_changed()
	world._update_hud()
	var service: Object = world.equipment523
	world.unconfirmed523._expiry_signature = ""
	world.option_awakening._last_active_summon_timers = -1
	var rules: Dictionary = service.compact_smelt_rules
	if rules.is_empty(): rules = {"source_sha256":"none"}
	service.compact_smelt_rules = {}
	service._compact_smelt_job = Thread.new()
	service._compact_smelt_job.start(func() -> Dictionary: return {"rules":rules, "usec":0})
	while service._compact_smelt_job.is_alive(): OS.delay_msec(1)
	var changes: int = world._equipment_changes
	service.tick(world, 0.01)
	check(service.compact_smelt_rules == rules, "the smelting rules have arrived")
	world.option_awakening.refresh_summon_timers()
	world.unconfirmed523.advance_time()
	check(world._equipment_changes == changes, "the first second changes no equipment: %d marks" % (world._equipment_changes - changes))
	shot(target, "the first one after a load", 0, 3)
	world.level += 1
	world._update_hud()
	world.unconfirmed523.advance_time()
	shot(target, "a second after a new level", 0, 3)
	world.level -= 1
	# A bonus the worn records took and that is gone is a change.
	world._update_hud()
	world._all_equipped_records()
	changes = world._equipment_changes
	world.unconfirmed523.worn_bonuses = [{"str:flat":5.0}, {}]
	world.unconfirmed523._expiry_signature = ""
	world.unconfirmed523.advance_time()
	check(world._equipment_changes == changes + 1, "a bonus the worn records still hold marks them")
	world._update_hud()
	bonus_ends(target)

## Two earned bonuses and one runs out: the worn record stays equal when it does
## not hold that kind (melee damage, SP), yet the sheet shows the sum.
func bonus_ends(target: TwilightMonster) -> void:
	var runtime: Object = world.unconfirmed523
	var before: Array = runtime.state.bonus_rewards
	for type: String in ["MeleeDamage", "SpellPower", "MPPlus", "PVPMeleeAdditionDamage"]:
		var id: int = earned_bonus(type)
		if not check(id > 0, "an original bonus of %s" % type): continue
		runtime.state.bonus_rewards = [{"id":id, "expires_at":0}, {"id":id, "expires_at":runtime.effective_now() + 5}]
		runtime.rebuild()
		world._update_hud()
		world._all_equipped_records()
		runtime.advance_time()
		world._update_hud()
		world._all_equipped_records()
		var changes: int = world._equipment_changes
		var record: Dictionary = runtime.stat_record()
		runtime.test_now = runtime.effective_now() + 10
		runtime.advance_time()
		check(runtime.stat_record() == record, "%s: no part of the worn record" % type)
		check(world._equipment_changes == changes + 1, "%s: a bonus that ran out marks the equipment: %d" % [type, world._equipment_changes - changes])
		shot(target, "%s ran out" % type, 1, 3)
		runtime.test_now = 0
	runtime.state.bonus_rewards = before
	runtime.rebuild()
	world._update_hud()

func earned_bonus(type: String) -> int:
	var source: Object = world.unconfirmed523.source
	for row: Dictionary in source.rows("BonusType"):
		if str(row.get("Name", "")) != type: continue
		for bonus: Dictionary in source.rows("Bonus"):
			if int(bonus.get("BonusTypeID", -1)) != int(row.ID) or int(bonus.get("Value", 0)) <= 0 or int(bonus.get("BonusApplicationTypeID", 0)) != 0: continue
			var stats: Dictionary = source.bonus_stats([int(bonus.ID)], {})
			if not stats.stats.is_empty() or not stats.conditional_stats.pvp.is_empty(): return int(bonus.ID)
	return 0

func give(id: int, amount: int, level: int) -> String:
	var staged: Dictionary = SUPPLY.stage(world, [{"item_class_id":id, "amount":amount, "bless_raw":1, "enchant":level}], ORIGIN)
	if not check(staged.get("ok", false), "item #%d is given: %s" % [id, staged.get("error", "")]): return ""
	var known: Array = world.item_instances.keys()
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	world.mark_ownership_changed()
	for uid: String in world.item_instances:
		if uid not in known: return uid
	return ""

func combination(target: TwilightMonster) -> void:
	world.inventory[ARROWS] = 900
	world.equipped_ammo = ARROWS
	var runtime: Object = world.combinations
	var row: Dictionary = runtime.rows.get(QUEEN, {})
	if not check(not row.is_empty(), "the combination's row: " + runtime.problem): return
	var uid: String = ""
	for slot: Dictionary in row.slots:
		var need: Dictionary = slot.candidates[0]
		if int(need.kind) == 24: uid = give(int(need.class_id), 1, int(need.min_enchant))
		else: world.card_draw_fusion.owned["변신" if int(need.kind) == 14 else "마법인형"]["source:m508:%d:%d" % [1 if int(need.kind) == 14 else 2, int(need.class_id)]] = true
	runtime.progress.selected_id = QUEEN
	world._update_hud()
	check(world._published_combination == QUEEN, "the combination is applied")
	shot(target, "with a combination", 0, 3)
	# Its item leaves the bag: the next shot shows the stats without it.
	var name: String = world.item_instances[uid].name
	world.item_instances.erase(uid)
	world.inventory.erase(name)
	world.mark_ownership_changed()
	shot(target, "the combination's item is gone", 1, 3)
	check(world._published_combination == 0, "the combination has ended")
	runtime.progress.selected_id = 0
	world.inventory.erase(ARROWS)
	world.equipped_ammo = ""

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
