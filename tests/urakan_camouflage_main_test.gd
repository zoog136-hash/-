extends "res://tests/original_proc_main_base.gd"
## 우라칸 (70091 -> BuffClass 84823): normal attacks while walking, no hit
## motion, no pickup and no slow while it runs. 카므플라주 (96682 -> 79032): the
## chosen monster's look, the release of pursuers, what is refused meanwhile
## and the ten seconds without pickup after it (97432 -> 80562). Actual Main,
## expected numbers from the original rows.
const POSITIONS = preload("res://tests/active_source_test_positions.gd")
const URAKAN: int = 84823
const CAMOUFLAGE: int = 79032
const CLOAK: String = "카므플라주"
const AFTER: String = "카므플라주 (발동)"
var current_job: String = "뇌신"
var held: String = "창"
var ground: Vector2 = Vector2.INF

func job() -> String: return current_job
func marker() -> String: return "URAKAN_CAMOUFLAGE"
func weapon() -> Dictionary: return {"name":"검증 무기", "slot":"weapon", "type":held}

## Value of the row of `buff` or `spell` with this BonusType, 0 without one.
func value(id: int, type: String, table: String = "BuffBonus") -> int:
	for link: Dictionary in SOURCE.related(table, "BuffClassID" if table == "BuffBonus" else "SpellClassID", id):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		if str(SOURCE.row("BonusType", int(bonus.get("BonusTypeID", -1))).get("Name", "")) == type: return int(bonus.Value)
	return 0

func arrange(who: String, names: Array, held_weapon: String) -> void:
	current_job = who
	held = held_weapon
	world.player.global_position = ground
	world.pending_attack.clear()
	world.player.cancel_attack()
	world.player.clear_click_path()
	world.player.set_touch_vector(Vector2.ZERO)
	world.world_interactions.clear_selection()
	prepare(names)
	catalog.revision += 1
	world.hp = world._effective_max_hp()
	world.mp = 5000
	world.auto_attack_timer = 0.0
	skills.hit_stats_dirty = true

func cast(name: String, keep_reuse: bool = false) -> bool:
	if not keep_reuse:
		world.skill_cooldowns.clear()
		world.skill_global_cooldown = 0.0
	var items: Dictionary = catalog.resolve(catalog.record_for(name)).get("items", {})
	for item: String in items: world.inventory[item] = int(items[item]) * 5
	return skills.cast(catalog.record_for(name), true)

func frames(count: int) -> void:
	for i: int in count: await process_frame

func cases() -> void:
	world.ai_users.set_enabled(false)
	ground = POSITIONS.combat(world, [Vector2(world.tile_size, 0), Vector2(world.tile_size * 3, 0), Vector2(-world.tile_size * 3, 0)])
	if not check(ground.is_finite(), "open ground outside the villages"): return
	urakan_rows()
	await urakan_walk()
	await camouflage_plain()
	await camouflage_ends()
	await camouflage_body()
	await camouflage_save()

func urakan_rows() -> void:
	arrange("뇌신", ["우라칸"], "창")
	var carriers: Array = []
	for type: Dictionary in SOURCE.rows("BonusType").filter(func(row: Dictionary) -> bool: return row.get("Name") == "MoveAttack"):
		for bonus: Dictionary in SOURCE.related("Bonus", "BonusTypeID", int(type.ID)):
			for link: Dictionary in SOURCE.related("BuffBonus", "BonusID", int(bonus.ID)): carriers.append(int(link.BuffClassID))
	check(carriers == [URAKAN], "MoveAttack is a row of 84823 alone: %s" % [carriers])
	var drop: int = 300000
	var debuffs: Dictionary = world.patch523_npc_spells.player_buffs
	debuffs[-1] = {"id":-1, "remaining":100.0, "values":{"MoveSpeedDecrease":drop}}
	world._refresh_speed_modifiers()
	var slowed: float = world._effective_move_speed_multiplier()
	check(cast("우라칸"), "우라칸 starts")
	var stats: Dictionary = world.active_skill_buffs.get("우라칸", {}).get("skill_stats", {})
	for pair: Array in [["moveAttack", "MoveAttack"], ["ignoreDamageMotion", "IgnoreDamageMotionDelay"], ["cannotLoot", "CannotLoot"]]:
		check(value(URAKAN, pair[1]) == 1 and int(stats.get(pair[0], 0)) == 1, "우라칸 %s" % pair[1])
	check(world.player.equipment_move_speed_multiplier > slowed, "the feet are free with the cast itself")
	var free: float = world._effective_move_speed_multiplier()
	check(is_equal_approx(slowed / free, 1.0 - drop / 1000000.0) and value(URAKAN, "IgnorePercentOfMoveSpeedDecrease") == 1000000, "a 30%% slow of a monster counts nothing: %s, without it %s" % [free, slowed])
	world._refresh_speed_modifiers()
	check(is_equal_approx(world.player.equipment_move_speed_multiplier, free), "and the feet go at that speed")
	world.player.motion.hit_clock = 0.0
	world.player.show_received_damage(50)
	check(world.player.motion.hit_clock == 0.0, "a hit does not flinch the player")
	world.active_skill_buffs["우라칸"].remaining = 0.05
	world._tick_skill_buffs(0.1)
	check(not world.active_skill_buffs.has("우라칸") and is_equal_approx(world.player.equipment_move_speed_multiplier, slowed), "the slow is back with its end: %s" % world.player.equipment_move_speed_multiplier)
	check(skills.stat("cannotLoot") == 0.0 and skills.hit_stat("moveAttack") == 0.0, "and so are pickup and standing attacks")
	world.player.show_received_damage(50)
	check(world.player.motion.hit_clock > 0.0, "and the flinch")
	debuffs.erase(-1)
	world._refresh_speed_modifiers()

## Seconds of real walking to and fro beside a target. Returns the strikes, the
## landed hits and the shortest step of a physics frame as a share of a full one.
func walk(seconds: float, tapped: bool = false) -> Dictionary:
	var player: TwilightPlayer = world.player
	var strikes: Array[int] = [0]
	var count := func(_id: int) -> void: strikes[0] += 1
	player.attack_strike.connect(count)
	var landed: int = world.player_attacks_landed
	var out: Dictionary = {"shortest":10.0, "longest":0.0, "turns":0}
	var way: Vector2 = Vector2.RIGHT
	var half: float = world.tile_size
	var steps: int = roundi(seconds * 60.0)
	var place: Vector2 = player.global_position
	var fresh: int = 2
	for i: int in steps:
		if (player.global_position.x - ground.x) * way.x > half or i == 0:
			if i > 0: way = -way
			fresh = 2
			out.turns += 1
			if tapped:
				var goal: Vector2 = ground + way * half * 1.6
				player.set_manual_click_path(PackedVector2Array([goal]), goal)
		if not tapped: player.set_touch_vector(way)
		place = player.global_position
		await physics_frame
		if fresh > 0: fresh -= 1; continue
		var full: float = player._walk_velocity(way, player.click_move_speed if tapped else player.move_speed).length() * player.physics_delta
		var share: float = player.global_position.distance_to(place) / maxf(full, 0.0001)
		out.shortest = minf(out.shortest, share)
		out.longest = maxf(out.longest, share)
	player.set_touch_vector(Vector2.ZERO)
	player.clear_click_path()
	player.attack_strike.disconnect(count)
	out.strikes = strikes[0]
	out.landed = world.player_attacks_landed - landed
	return out

func dummy(offset: Vector2) -> TwilightMonster:
	var foe: TwilightMonster = spawn(offset)
	foe.collision_layer = 0
	foe.collision_mask = 0
	return foe

func urakan_walk() -> void:
	arrange("뇌신", ["우라칸"], "창")
	world.player.set_physics_process(true)
	world.set_process(true)
	world.pickup_refused_weight = -1
	var foe: TwilightMonster = dummy(Vector2(0, -world.tile_size))
	var interval: float = world._normal_attack_interval()
	var still: Dictionary = await walk(2.0)
	check(still.strikes == 0, "without the buff no attack while walking: %s" % [still])
	var plain: Dictionary = still
	check(cast("우라칸"), "우라칸 starts beside a target")
	world.active_skill_buffs["우라칸"].remaining = 100.0
	var stick: Dictionary = await walk(5.0)
	var tapped: Dictionary = await walk(5.0, true)
	evidence["walk"] = {"interval":interval, "plain":plain, "stick":stick, "tapped":tapped}
	for part: Array in [["stick", stick], ["tapped way", tapped]]:
		var seen: Dictionary = part[1]
		check(seen.strikes >= floori(5.0 / (interval + 0.12)) - 1 and seen.strikes <= ceili(5.0 / interval) + 1, "%s: a strike each %.2f s: %s" % [part[0], interval, seen])
		check(seen.landed >= seen.strikes - 1 and seen.shortest > 0.95 and seen.longest < 1.05, "%s: every step is a full one, strike or not: %s" % [part[0], seen])
	# A chosen target out of reach is neither replaced nor walked to.
	var far: TwilightMonster = dummy(Vector2(0, -world.tile_size * 12))
	world.world_interactions.select_monster(far)
	for i: int in 60:
		if world.pending_attack.is_empty(): break
		await physics_frame
	var chosen: Dictionary = await walk(1.5)
	check(chosen.strikes == 0 and world.selected_monster == far, "a chosen target out of reach stays the target: %s" % [chosen])
	world.world_interactions.clear_selection()
	far.free()
	await neutral_user(foe)
	# The target dies during a strike; the walk and the next strike go on.
	world.auto_attack_timer = 0.0
	world.player.set_touch_vector(Vector2.RIGHT * 0.5)
	for i: int in 30:
		await physics_frame
		if not world.pending_attack.is_empty(): break
	check(world.pending_attack.get("normal", false) and world.player.attack_walks, "a strike is on its way")
	foe.dead = true
	await walk(1.0)
	check(world.hp > 0 and not world.pending_attack.has("id"), "nothing is left of it after its target died")
	foe.dead = false
	# AUTO with the stick held, and AUTO on its own.
	world.player.set_auto_enabled(true)
	var auto: Dictionary = await walk(3.0)
	check(auto.strikes >= 1 and auto.shortest > 0.95, "AUTO on and walking by hand: %s" % [auto])
	world.player.global_position = ground
	var before: int = world.player_attacks_landed
	for i: int in 240: await physics_frame
	check(world.player_attacks_landed > before, "AUTO alone goes on striking")
	world.player.set_auto_enabled(false)
	# The end of the buff: walking cancels an attack again.
	world.active_skill_buffs.erase("우라칸")
	skills._buffs_changed()
	await frames(20)
	world.player.global_position = ground
	world.auto_attack_timer = 0.0
	world.selected_monster = foe
	world._attack()
	check(not world.pending_attack.is_empty() and not world.player.attack_walks, "a standing attack")
	world.player.set_touch_vector(Vector2.RIGHT)
	await frames(6)
	check(world.pending_attack.is_empty(), "is cancelled by walking once the buff is over")
	world.player.set_touch_vector(Vector2.ZERO)
	world.set_process(false)
	world.player.set_physics_process(false)

## A chosen user who is no enemy: walking past never starts a fight, a press does.
func neutral_user(foe: TwilightMonster) -> void:
	world.ai_users.set_enabled(true)
	var user: TwilightMonster = null
	for i: int in 12:
		user = world.ai_users.spawn_one()
		if user != null and world.ai_users.excluded_from_nearest(user): break
	if check(user != null and world.ai_users.excluded_from_nearest(user), "a user who is no enemy"):
		for other: Node in world.monsters_root.get_children():
			if other != foe: other.set_physics_process(false)
		foe.global_position = ground + Vector2(0, -world.tile_size * 12)
		user.collision_layer = 0
		user.collision_mask = 0
		user.global_position = ground + Vector2(0, -world.tile_size)
		world.world_interactions.select_monster(user)
		var seen: Dictionary = await walk(1.5)
		check(world._target_in_current_weapon_range(user) and seen.strikes == 0, "a chosen user who is no enemy is not struck by walking: %s" % [seen])
		world.auto_attack_timer = 0.0
		world.selected_monster = user
		world._attack()
		check(not world.pending_attack.is_empty(), "the attack button does strike")
		world.player.cancel_attack()
		world.pending_attack.clear()
	world.world_interactions.clear_selection()
	world.ai_users.set_enabled(false)
	world.selected_monster = null
	foe.global_position = ground + Vector2(0, -world.tile_size)

func camouflage_plain() -> void:
	arrange("마검사", [CLOAK, "룬 블로우", "일루전 카운터", "룬 스턴"], "마검")
	var row: Dictionary = SOURCE.row("SpellClass", 96682)
	var record: Dictionary = catalog.record_for(CLOAK)
	var mp: int = world.mp
	check(not cast(CLOAK) and world.mp == mp and not world.active_skill_buffs.has(CLOAK), "nobody to look like: refused without a cost")
	var far: TwilightMonster = spawn(Vector2.ZERO)
	while world._weapon_cell_distance(far) <= int(row.CastRange): far.global_position.x += 8.0
	world.selected_monster = far
	check(world._weapon_cell_distance(far) > int(row.CastRange) and not cast(CLOAK) and world.mp == mp, "beyond %d cells: refused" % int(row.CastRange))
	far.free()
	world.ai_users.set_enabled(true)
	var user: TwilightMonster = world.ai_users.spawn_one()
	if check(user != null, "an AI user"):
		user.set_physics_process(false)
		user.global_position = world.player.global_position + Vector2(world.tile_size, 0)
		world.selected_monster = user
		check(not cast(CLOAK) and world.mp == mp, "a player character is no NPC: refused")
		user.foe = world.player
		user.foe_kind = "player"
		world.selected_monster = spawn(Vector2(0, world.tile_size))
		check(cast(CLOAK) and user.foe == null and user.foe_kind == "", "an AI user lets go of the player too")
		skills.dispel_active_buff(CLOAK)
		await frames(2)
	world.ai_users.set_enabled(false)
	arrange("마검사", [CLOAK, "룬 블로우", "일루전 카운터", "룬 스턴"], "마검")
	mp = world.mp
	var foe: TwilightMonster = spawn(Vector2(world.tile_size * 2, 0))
	foe.monster_name = "위장 대상"
	foe.aggro_remaining = 10.0
	world.world_interactions.select_monster(foe)
	check(not skills.auto_wants(record, foe) and not skills.cast(record, false) and world.mp == mp, "AUTO never presses it")
	check(cast(CLOAK) and world.active_skill_buffs.has(CLOAK) and record_mp(record) == int(row.MPCost) and mp - world.mp == skills.STAT_EFFECTS.skill_mp(world, catalog.resolve(record)), "a chosen monster: %d MP, paid %d" % [int(row.MPCost), mp - world.mp])
	check(value(CAMOUFLAGE, "ResetTarget") == 1 and world.selected_monster == null and world.world_interactions.selections.is_empty(), "the player's own choice is cleared")
	check(value(CAMOUFLAGE, "StopActionByTargetting") == 1 and foe.aggro_remaining == 0.0 and foe.path.is_empty(), "its pursuer lets go")
	check(is_instance_valid(world.player.disguise) and not world.player.is_disguised(), "a monster without an original body leaves the own look")
	await frames(2)
	world.selected_monster = foe
	world.skill_global_cooldown = 0.0
	for item: String in catalog.resolve(catalog.record_for("룬 스턴")).items: world.inventory[item] = 100
	check(not skills.ready(catalog.record_for("룬 스턴"), true) and world.hud.message_label.text.contains("위장"), "a strike skill is refused and says why: %s" % world.hud.message_label.text)
	check(skills.ready(catalog.record_for("일루전 카운터")), "a buff is not")
	check(world.active_skill_buffs.has(CLOAK), "and a refusal does not end it")
	mp = world.mp
	world.skill_cooldowns[CLOAK] = 100.0
	check(cast(CLOAK, true) and not world.active_skill_buffs.has(CLOAK) and world.mp == mp, "a second press takes it off, without a cost")
	await frames(2)
	after_end("the second press")
	world.skill_global_cooldown = 0.0
	check(skills.ready(catalog.record_for("룬 스턴"), true), "strike skills are open again: %s" % world.hud.message_label.text)

func record_mp(record: Dictionary) -> int: return int(catalog.resolve(record).mp)

## FinalSpell 97432 -> 80562.
func after_end(label: String) -> void:
	var spell: int = value(CAMOUFLAGE, "FinalSpell")
	var worn: Dictionary = world.active_skill_buffs.get(AFTER, {})
	check(world.player.disguise == null and not world.active_skill_buffs.has(CLOAK), label + ": the disguise is gone")
	check(value(value(spell, "BuffClassID", "SpellBonus"), "CannotLoot") == 1 and absf(float(worn.get("remaining", 0)) - value(spell, "SpellBuffDuration", "SpellBonus")) < 0.5 and skills.stat("cannotLoot") == 1.0, label + ": no pickup for %d s: %s" % [value(spell, "SpellBuffDuration", "SpellBonus"), worn])

func disguised(names: Array = [CLOAK]) -> TwilightMonster:
	arrange("마검사", names, "마검")
	var foe: TwilightMonster = spawn(Vector2(world.tile_size, 0))
	world.selected_monster = foe
	cast(CLOAK)
	check(world.active_skill_buffs.has(CLOAK) and is_instance_valid(world.player.disguise), "disguised")
	return foe

func camouflage_ends() -> void:
	var foe: TwilightMonster = disguised()
	skills.incoming_damage(foe, "melee", 50)
	await frames(2)
	after_end("a hit")
	world._tick_skill_buffs(float(world.active_skill_buffs[AFTER].remaining) + 0.1)
	check(skills.stat("cannotLoot") == 0.0, "pickup is back after it")
	foe = disguised()
	world._queue_player_attack(foe, "melee", func() -> void: pass, 0.5, true)
	await frames(2)
	after_end("an attack")
	foe = disguised()
	var kept: Dictionary = world._break_on_attack_buffs()
	world._queue_player_attack(foe, "melee", func() -> void: pass, 0.5, true)
	world._withdraw_player_attack(int(world.pending_attack.id), kept)
	await frames(2)
	check(world.active_skill_buffs.has(CLOAK) and is_instance_valid(world.player.disguise) and not world.active_skill_buffs.has(AFTER), "an attack that was not paid leaves the disguise")
	world.mp = 1
	skills.tick(1.05)
	await frames(2)
	after_end("no MP left")
	disguised()
	world._tick_skill_buffs(value(96682, "SpellBuffDuration", "SpellBonus") + 0.1)
	await frames(2)
	after_end("its time")
	disguised()
	world.active_map_id = str(world.active_map_id) + "#other"
	await frames(2)
	world.active_map_id = str(world.active_map_id).trim_suffix("#other")
	after_end("another map")
	disguised()
	world.hp = 0
	await frames(2)
	check(world.player.disguise == null and not world.active_skill_buffs.has(CLOAK) and not world.active_skill_buffs.has(AFTER), "death takes it off and nothing follows")
	disguised()
	world.job_class = "기사"
	await frames(2)
	check(world.player.disguise == null and not world.active_skill_buffs.has(CLOAK) and not world.active_skill_buffs.has(AFTER), "another class too")
	world.job_class = "마검사"
	foe = disguised()
	foe.free()
	await frames(3)
	check(world.active_skill_buffs.has(CLOAK) and is_instance_valid(world.player.disguise), "the death of the copied monster changes nothing")
	disguised()
	world.player.motion.dead = false
	await frames(1)

## A monster of the field with its original body.
func real_monster() -> TwilightMonster:
	world.field_population.set_process(true)
	var until_ms: int = Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < until_ms:
		for child: Node in world.monsters_root.get_children():
			if child is TwilightMonster and not child.dead and child.source_view_inputs().size() == 2 and is_instance_valid(child.source_m_view): return child
		await process_frame
	return null

func camouflage_body() -> void:
	arrange("마검사", [CLOAK], "마검")
	var foe: TwilightMonster = await real_monster()
	if not check(foe != null, "a field monster with its original body"): return
	world.field_population.set_process(false)
	foe.set_physics_process(false)
	world.player.global_position = foe.global_position
	world.player._refresh_visual_visibility()
	var own: Array = looks()
	world.selected_monster = foe
	var started: int = Time.get_ticks_usec()
	check(cast(CLOAK), "cast on it")
	evidence["cast_ms"] = (Time.get_ticks_usec() - started) / 1000.0
	await frames(30)
	var disguise: Node = world.player.disguise
	if not check(world.player.is_disguised(), "the player looks like %s: %s" % [foe.monster_name, disguise.body_status if disguise != null else "none"]): return
	check(disguise.body.visible and disguise.body.selection_status.get("sprite_id", -1) == foe.source_m_view.selection_status.get("sprite_id", -2) and disguise.body.displayed_body_bounds().has_area(), "its own sprite is drawn")
	check(looks().all(func(shown: bool) -> bool: return not shown), "and none of the player's: %s" % [looks()])
	check(value(96682, "CustomBonusForBuff", "SpellBonus") == 1 and world.player_name_card.text == foe.monster_name, "with its name")
	var spent: int = 0
	for i: int in 300:
		started = Time.get_ticks_usec()
		disguise._process(1.0 / 60.0)
		spent += Time.get_ticks_usec() - started
	evidence["body_frame_us"] = spent / 300.0
	foe.free()
	await frames(3)
	check(world.player.is_disguised() and disguise.body.visible, "the copied monster is gone, the look stays")
	world.player.motion.state = "walk"
	disguise._process(0.1)
	check(disguise.body.pose_role() in ["walk", "run"], "it walks as the monster does")
	skills.dispel_active_buff(CLOAK)
	await frames(2)
	after_end("the end")
	check(looks() == own and world.player_name_card.text == world.character_display_name, "the own look and name are back: %s" % [looks()])

func looks() -> Array:
	var player: TwilightPlayer = world.player
	return [player.class_sprite.visible, player.transform_sprite.visible, player.original_source_preview.visible]

func camouflage_save() -> void:
	arrange("마검사", [CLOAK], "마검")
	var saved: Dictionary = JSON.parse_string(JSON.stringify({"plain":{"remaining":120.0, "skill_id":str(catalog.record_for(CLOAK).id), "skill_stats":{}, "speed":2.0}}))
	var foe: TwilightMonster = spawn(Vector2(world.tile_size, 0))
	world.selected_monster = foe
	cast(CLOAK)
	await frames(1)
	var state: Dictionary = skills.export_state()
	var kept: Dictionary = JSON.parse_string(JSON.stringify(world.active_skill_buffs))
	world.active_skill_buffs = kept
	skills.import_state(state)
	await frames(2)
	check(world.player.disguise == null and not world.active_skill_buffs.has(CLOAK) and not world.active_skill_buffs.has(AFTER), "a loaded game starts with the own look and without the disguise")
	world._refresh_speed_modifiers()
	check(is_equal_approx(world.player.skill_speed_multiplier, 1.0), "and its speed")
	# A save of the older version: the buff without a look runs on.
	world.active_skill_buffs = {CLOAK:saved.plain}
	skills.import_state(state)
	await frames(2)
	var old: Dictionary = world.active_skill_buffs.get(CLOAK, {})
	check(is_equal_approx(float(old.get("remaining", 0)), 120.0) and world.player.disguise == null, "an older save's running buff stays: %s" % [old])
	check(cast(CLOAK, true) and not world.active_skill_buffs.has(CLOAK), "and a press takes it off")
	world.active_skill_buffs.clear()
	skills._buffs_changed()
	# AUTO leaves the floor alone while nothing can be picked up.
	arrange("뇌신", ["우라칸"], "창")
	world.ground_loot.spawn("하급 체력 회복제", ground + Vector2(world.tile_size * 2, 0), 1)
	world.player.auto_enabled = true
	world.loot_pickup.rules.loot_first = true
	cast("우라칸")
	for i: int in 3:
		world.loot_pickup.scan_time = 0.0
		check(not world.loot_pickup.run_auto() and world.loot_pickup.mode == "idle", "AUTO walks to no drop during 우라칸")
	world.player.auto_enabled = false
	# Through the real file: the disguise is not in the loaded game.
	arrange("마검사", [CLOAK], "마검")
	world.selected_monster = spawn(Vector2(world.tile_size, 0))
	cast(CLOAK)
	await frames(1)
	check(world.active_skill_buffs.has(CLOAK) and world._save_game(true) == OK, "saved while disguised")
	await world._load_game(true)
	await frames(3)
	check(world.player.disguise == null and not world.active_skill_buffs.has(CLOAK) and looks().has(true) and world.player_name_card.text == world.character_display_name, "loaded with the own look: %s %s" % [looks(), world.active_skill_buffs.keys()])
