extends SceneTree
## Monster data as the original rows have it, on actual Main with the original
## pack: NpcClass Fire/Water/Air/EarthResistance and NpcSpecialResistance
## (1,000,000 = 100%), Size (200 = large) and the undead mark (NpcAttribute type
## 17). Before: any positive resistance was 85% and any negative one -80%, every
## monster was small and living, and the bosses could be stunned.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const ROSTER = preload("res://scripts/monsters/base508_source_roster.gd")
const CHANNELS := {"fire":"FireResistance", "water":"WaterResistance", "wind":"AirResistance", "earth":"EarthResistance"}
## SpecialResistanceType -> the status of the game.
const STATUS := {6:"stun", 7:"hold", 8:"fear", 41:"silence", 22:"poison", 5:"dark", 1:"ice", 2:"lapidification"}
const SPIDER := 265 # field boss, shown as 아르피어
const ZOMBIE := 280
const WEREWOLF := 248
const TURN := {"mode":"turn_undead", "name":"턴 언데드", "turn_min_chance":0.05, "turn_max_chance":0.99}
var world: Node
var keys: Dictionary = {}
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RULES523_MONSTER_FAIL: ", label)
	return ok

func run() -> void:
	if PRESENCE.absent(self, "RULES523_MONSTER_RESULT", "original monster rows on actual Main"): return
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	for i: int in 6: await process_frame
	if check(QA.enter_game(world, "기사"), "character ready"):
		await QA.wait_for_aden_source(self, world)
		await live_field()
		world.save_timer = -100000
		world.set_process(false)
		world.player.set_physics_process(false)
		world.field_population.set_process(false)
		world.background_transactions_enabled = false
		world._clear_monsters()
		for i: int in 3: await process_frame
		for region: Dictionary in world.field_map.data.monster_spawn:
			var key: String = str(region.get("source_m_key", ""))
			if key.contains(":npc:"): keys[int(key.get_slice(":npc:", 1).get_slice(":", 0))] = key
		# The checks above met the real field, which asks again for a body whose first
		# picture is still being read (a phone's cooked pack). Those below ask once.
		preload("res://scripts/resources/cooked_actor_store.gd").npc_page_prewarm = false
		await every_class()
		large_and_small()
		undead()
		boss_status()
		ordinary_status()
		named_field_bosses()
		declared_boss()
	world.queue_free()
	for i: int in 4: await process_frame
	print("RULES523_MONSTER_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func row(npc: int) -> Dictionary: return DEF.row("NpcClass", npc)

func marked(npc: int) -> bool:
	return DEF.related("NpcAttribute", "NpcClassID", npc).any(func(entry: Dictionary) -> bool: return int(entry.NpcAttributeTypeID) == 17 and int(entry.Value) == 1)

func large(npc: int) -> bool: return int(row(npc).Size) >= 200

## The status names whose original row is 100% or more.
func immune(npc: int) -> Array:
	var result: Array = []
	for entry: Dictionary in DEF.related("NpcSpecialResistance", "NpcClassID", npc):
		if STATUS.has(int(entry.SpecialResistanceTypeID)) and int(entry.Value) >= 1000000: result.append(STATUS[int(entry.SpecialResistanceTypeID)])
	return result

func setup(monster: TwilightMonster, npc: int, boss: bool = false) -> bool:
	var found: Dictionary = ROSTER.for_spawn_lookup(str(keys.get(npc, "")), str(world.field_map.data.map_id), true)
	if found.record.is_empty() or not monster.setup(found.record, world.player, world, null): return false
	monster.field_boss_presentation = boss
	monster.apply_hunt_balance()
	monster.set_physics_process(false)
	return true

func spawn(npc: int, boss: bool = false) -> TwilightMonster:
	var monster: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(monster)
	monster.global_position = world.player.global_position + Vector2(40, 0)
	if not setup(monster, npc, boss):
		monster.free()
		return null
	return monster

func compare(monster: TwilightMonster, wrong: Dictionary) -> void:
	var npc: int = monster.source_m_npc_id
	for channel: String in CHANNELS:
		var percent: float = float(row(npc)[CHANNELS[channel]]) / 10000.0
		var hit: int = maxi(1, int(round(10000.0 * (1.0 - clampf(percent, -80.0, 85.0) / 100.0))))
		if not is_equal_approx(monster.elemental_resistance_percent(channel), percent) or world._elemental_damage_to_monster(10000, channel, monster) != hit: wrong["%d %s" % [npc, channel]] = [monster.elemental_resistance_percent(channel), percent]
	if (str(monster.get_meta("size_class", "small")) == "large") != large(npc) or not monster.has_meta("size_class"): wrong["%d size" % npc] = [monster.get_meta("size_class", ""), row(npc).Size]
	if monster.is_undead() != marked(npc): wrong["%d undead" % npc] = [monster.is_undead(), marked(npc)]
	for kind: String in immune(npc):
		if not monster.status_immunities.has(kind): wrong["%d %s" % [npc, kind]] = monster.status_immunities

## Monsters the field itself placed.
func live_field() -> void:
	var waive: Array = world.MAP523_ARRIVAL_WAIVE.duplicate()
	check(bool(world.content523_enter_land(4, [33265, 32412, 33269, 32416], waive).get("ok", false)), "용의 계곡 entered")
	var seen: Array = []
	# Real time, not frames: a busy machine draws 600 of them before ten stand.
	var until: int = Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < until:
		seen = world.monsters_root.get_children().filter(func(node: Node) -> bool: return node is TwilightMonster and node.source_m_npc_id > 0 and not node.dead)
		if seen.size() >= 10: break
		await process_frame
	var wrong: Dictionary = {}
	for monster: TwilightMonster in seen: compare(monster, wrong)
	evidence["live"] = seen.size()
	check(seen.size() >= 10 and wrong.is_empty(), "%d live field monsters follow their rows: %s" % [seen.size(), JSON.stringify(wrong).left(400)])

## One pooled body lives as each class of this land in turn.
func every_class() -> void:
	var body: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(body)
	body.global_position = world.player.global_position + Vector2(40, 0)
	var picked: Array = []
	var kinds: Dictionary = {"plus":0, "minus":0, "large":0, "undead":0, "immune":0}
	for npc: int in keys:
		var group: String = "large" if large(npc) else "undead" if marked(npc) else "immune" if not immune(npc).is_empty() else "plus" if int(row(npc).FireResistance) > 0 else "minus" if int(row(npc).FireResistance) < 0 else ""
		if group.is_empty() or kinds[group] >= 12: continue
		kinds[group] += 1
		picked.append(npc)
	var wrong: Dictionary = {}
	var compared: int = 0
	for npc: int in picked:
		if not setup(body, npc): continue
		compared += 1
		compare(body, wrong)
		if compared % 10 == 0: await process_frame
	evidence["classes"] = [compared, kinds]
	check(compared >= 30 and wrong.is_empty(), "%d classes in one body: %s" % [compared, JSON.stringify(wrong).left(600)])
	body.free()

func large_and_small() -> void:
	var weapon: Dictionary = {"name":"검증 검", "slot":"weapon", "type":"한손검", "small_damage":10, "large_damage":40}
	var big: Array = keys.keys().filter(func(npc: int) -> bool: return large(npc))
	for pair: Array in [[big[0] if not big.is_empty() else -1, 40], [WEREWOLF, 10]]:
		var monster: TwilightMonster = spawn(pair[0])
		if not check(monster != null, "#%d stands" % pair[0]): continue
		var most: int = 0
		for i: int in 600: most = maxi(most, world._roll_weapon_damage(monster, false, weapon))
		check(most == pair[1], "10/40 weapon on #%d (Size %d) rolls up to %d: %d" % [pair[0], int(row(pair[0]).Size), pair[1], most])
		monster.free()

func undead() -> void:
	var zombie: TwilightMonster = spawn(ZOMBIE)
	var living: TwilightMonster = spawn(WEREWOLF)
	if not check(zombie != null and living != null, "좀비 and 늑대인간 stand"): return
	var skills = world.original_skills
	check(zombie.is_undead() and skills.turn_undead_chance(TURN, zombie) > 0.0, "턴 언데드 reaches 좀비: %.2f" % skills.turn_undead_chance(TURN, zombie))
	check(not living.is_undead() and skills.turn_undead_chance(TURN, living) == 0.0, "and not 늑대인간")
	# #226872 성령의 귀걸이: UndeadAdditionalMaxDamage 10, on the undead only.
	world.equipped_items["earring1"] = {"name":"검증 귀걸이", "slot":"earring1", "source_undead_damage_max":10}
	world._invalidate_equipment_static()
	for pair: Array in [[zombie, 10], [living, 0]]:
		var target: TwilightMonster = pair[0]
		target.max_hp = 1000000000
		target.hp = target.max_hp
		var low: int = 1000000
		var high: int = 0
		for i: int in 300:
			var before: int = target.hp
			world._deal_successful_player_hit(target, 100, false, "melee")
			low = mini(low, before - target.hp)
			high = maxi(high, before - target.hp)
		check(high - low == maxi(0, pair[1] - 1), "언데드 추가 피해 1~%d on #%d: %d~%d" % [pair[1], target.source_m_npc_id, low, high])
	world.equipped_items["earring1"] = {}
	world._invalidate_equipment_static()
	zombie.free()
	living.free()
	# The skill's own rule: no instant kill of a boss, a field boss included.
	var boss: TwilightMonster = spawn(ZOMBIE, true)
	check(boss.is_undead() and skills.turn_undead_chance(TURN, boss) == 0.0, "턴 언데드 does not kill an undead field boss at once")
	boss.free()

func boss_status() -> void:
	var boss: TwilightMonster = spawn(SPIDER, true)
	if not check(boss != null, "아르피어 stands"): return
	check(immune(SPIDER).size() == STATUS.size(), "its rows name every status: %s" % [immune(SPIDER)])
	var status = world.original_skills.status
	for kind: String in ["stun", "hold", "fear", "silence", "poison", "dark", "ice"]:
		var skill: Dictionary = {"id":"검증", "status":kind, "status_chance":1.0, "duration":5.0}
		var landed: int = 0
		for i: int in 50: landed += int(status.apply(skill, boss, world))
		check(not status.can_affect(skill, boss) and landed == 0 and float(boss.get(kind + "_resistance")) == 100.0, "%s never lands: %d of 50" % [kind, landed])
	# A lowered resistance does not reopen it: 1,000%, not 100%.
	status.set_modifiers(boss, "검증 내성 감소", 10.0, {"source_stun_resistance":-60.0, "status_resistance_6":-60.0})
	check(not status.can_affect({"id":"검증", "status":"stun", "status_chance":1.0}, boss), "not after a resistance debuff either")
	# Paths that apply one without this roll (연결 홀드 of 데미지 링크).
	boss.apply_stun(5.0)
	boss.apply_hold(5.0)
	boss.apply_fear(5.0, Vector2.ZERO)
	boss.apply_silence(5.0)
	boss.apply_poison(5.0, 10)
	check(not boss.is_stunned() and not boss.is_held() and not boss.is_feared() and not boss.is_silenced() and not boss.is_poisoned(), "no direct status either")
	boss.free()

func ordinary_status() -> void:
	var wolf: TwilightMonster = spawn(WEREWOLF)
	if not check(wolf != null and immune(WEREWOLF).is_empty() and wolf.status_immunities.is_empty(), "늑대인간 has no immunity row"): return
	var status = world.original_skills.status
	var landed: int = 0
	for i: int in 50: landed += int(status.apply({"id":"검증", "status":"stun", "status_chance":1.0, "duration":5.0}, wolf, world))
	check(landed > 25 and wolf.is_stunned(), "stun still lands on it: %d of 50" % landed)
	wolf.apply_hold(5.0)
	wolf.apply_poison(5.0, 10)
	check(wolf.is_held() and wolf.is_poisoned(), "hold and poison too")
	wolf.free()

## The field bosses that could be stunned (is_boss is false on most of them),
## and their ordinary namesakes without an immunity row.
func named_field_bosses() -> void:
	var status = world.original_skills.status
	var stun: Dictionary = {"id":"검증", "status":"stun", "status_chance":1.0, "duration":5.0}
	for npc: int in [370, 369, 714, 50562, 358]:
		var expected: bool = immune(npc).has("stun")
		check(expected == (npc != 358), "original stun row of #%d" % npc)
		var monster: TwilightMonster = spawn(npc, expected)
		if not check(monster != null, "#%d stands in its field region" % npc): continue
		var landed: int = 0
		for i: int in 50: landed += int(status.apply(stun, monster, world))
		evidence["#%d" % npc] = [monster.is_boss, landed]
		check(landed == 0 and not monster.is_stunned() if expected else landed > 25, "stun on #%d: %d of 50" % [npc, landed])
		monster.apply_stun(5.0)
		check(monster.is_stunned() != expected, "a direct stun on #%d" % npc)
		monster.free()
	# 드레이크 #1882 and 유령선 #69221 live on other lands and have no such row.
	for npc: int in [1882, 69221]:
		var named: Array = preload("res://scripts/monsters/npc_traits523.gd").declared(npc).immune
		for kind: String in ["stun", "hold", "fear"]: check(not immune(npc).has(kind) and not named.has(kind), "#%d has no %s immunity" % [npc, kind])

## 혈맹 레이드 and 오림 던전 build their own record and name the NpcClass.
func declared_boss() -> void:
	var monster: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(monster)
	monster.setup({"name":"검증 레이드", "lv":80, "hp":1000000, "ac":0, "mr":0}, world.player, world, null)
	monster.set_physics_process(false)
	if check(monster.has_method("adopt_declared_npc"), "a host-built actor takes the rows of its NpcClass"):
		monster.is_boss = true
		monster.call("adopt_declared_npc", SPIDER)
		monster.apply_hunt_balance()
		var wrong: Dictionary = {}
		monster.source_m_npc_id = SPIDER
		compare(monster, wrong)
		check(wrong.is_empty() and immune(SPIDER).all(func(kind: String) -> bool: return monster.status_immunities.has(kind)), "아르피어 by name: %s" % JSON.stringify(wrong))
	monster.free()
	clan_raid()
	orim_dungeon()

func same_rows(monster: TwilightMonster, npc: int) -> Dictionary:
	var wrong: Dictionary = {}
	monster.source_m_npc_id = npc # compare() reads the rows of this class
	compare(monster, wrong)
	return wrong

## The raid's own spawn, not a copy of it.
func clan_raid() -> void:
	var raid: Object = world.ai_users.raid
	var rows: Array = raid.definition().get("raids", []).filter(func(entry: Dictionary) -> bool: return entry.has("boss") and immune(int(entry.boss.npc_id)).size() > 0)
	if not check(not rows.is_empty(), "a raid boss has immunity rows"): return
	var npc: int = int(rows[0].boss.npc_id)
	world.clan523.state = {"name":"검증", "raid":{"active":{"id":int(rows[0].id)}}}
	if check(raid.spawn_boss(), "raid %d calls its boss" % int(rows[0].id)):
		var wrong: Dictionary = same_rows(raid.boss, npc)
		evidence["raid"] = [npc, immune(npc), large(npc), marked(npc)]
		check(wrong.is_empty(), "혈맹 레이드 boss #%d follows its rows: %s" % [npc, JSON.stringify(wrong).left(400)])
		raid.boss.free()
	world.clan523.state = {}

func orim_dungeon() -> void:
	var play: Object = world.dungeon_play
	if not check(play.rules.ensure_orim(), "오림 rows"): return
	var picked: Dictionary = {}
	var stage_id: int = 0
	for stage: Dictionary in DEF.rows("OrimsTrailStage"):
		for wave: Dictionary in play.timeline(int(stage.ID)):
			if play.rules.orim_actor_types.get(int(wave.NpcClassID), "") == "Boss" and immune(int(wave.NpcClassID)).size() > 0:
				picked = wave
				stage_id = int(stage.ID)
				break
		if not picked.is_empty(): break
	if not check(not picked.is_empty(), "an 오림 boss has immunity rows"): return
	var npc: int = int(picked.NpcClassID)
	play.state.active = {"id":"qa", "kind":"orim", "status":"active", "stage_id":stage_id, "issued":{}, "orim":{}}
	if check(play.spawn_actor(picked, npc, "qa:boss"), "오림 stage %d calls #%d" % [stage_id, npc]):
		var monster: TwilightMonster = play.actors["qa:boss"]
		var wrong: Dictionary = same_rows(monster, npc)
		evidence["orim"] = [npc, immune(npc), large(npc), marked(npc)]
		check(wrong.is_empty(), "오림 boss #%d follows its rows: %s" % [npc, JSON.stringify(wrong).left(400)])
		play.actors.erase("qa:boss")
		monster.free()
	play.state.active = {}
