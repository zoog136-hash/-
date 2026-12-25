extends "res://tests/original_proc_main_base.gd"
## A repeat that replaces the normal attack (트리플 애로우, 포우 슬레이어) counts as
## one normal attack for the skills that fire on those (user decision
## 2026-12-24): one roll per cast, by the first hit that lands.
## Before: such a cast fired none of them.
const SHOOTING = "슈팅 스타"
const CYCLONE = "사이클론"
const PRISON = "아쿠아 프리즌"
const TRIPLE = "트리플 애로우"
const FOE = "포우 슬레이어"
const STRIKE = "스트라이크 블로우"
const EAGLE = "이글 아이(스피릿)"
var elf: bool = true

func job() -> String: return "요정" if elf else "투사"
func marker() -> String: return "REPEAT_ATTACK_PROCS"
func weapon() -> Dictionary: return {"name":"검증 활", "slot":"weapon", "type":"활"} if elf else {"name":"검증 체인소드", "slot":"weapon", "type":"체인소드", "attackRangeCells":2}

func cases() -> void:
	repeat_list()
	await real_casts()
	one_roll_per_cast()
	chances()
	conditions()
	scale_once()
	other_attacks()
	elf = false
	world.job_class = "투사"
	catalog.revision += 1
	warrior()

func id_of(name: String) -> String: return str(catalog.record_for(name).id)

## The rows whose toggle repeats a spell in place of the normal attack.
func repeat_list() -> void:
	for pair: Array in [["요정", TRIPLE, 120712], ["투사", FOE, 122992]]:
		world.job_class = pair[0]
		catalog.revision += 1
		var skill: Dictionary = skills.progression.repeat_skill(catalog.record_for(pair[1]))
		check(int(skill.get("execution_spell_id", 0)) == pair[2] and int(skill.get("hits", 0)) == 3, "%s repeats spell %d with 3 hits" % [pair[1], pair[2]])
	world.job_class = "요정"
	catalog.revision += 1

func ready_elf(names: Array) -> TwilightMonster:
	prepare([TRIPLE] + names)
	world.level = 90
	world.inventory["화살"] = 100000
	world.inventory["정령옥"] = 100000
	world.inventory["마력의 돌"] = 100000
	world.mp = world._effective_max_mp()
	for name: String in names: skills.toggles[id_of(name)] = true
	catalog.revision += 1
	var target: TwilightMonster = spawn(Vector2(96, 0))
	target.armor_class = 100
	return target

## Every option of `name` fires whenever it is rolled.
func certain(name: String, chance: float = 1.0) -> void:
	catalog._refresh_resolved_cache()
	for option: Dictionary in procs.options():
		if option.record.name == name: option["chance"] = chance

func count_of(name: String) -> int:
	var total: int = 0
	for key: String in skills.event_counts:
		if key.begins_with("proc523:" + id_of(name)) and not key.ends_with(":held"): total += int(skills.event_counts[key])
	return total

## One cast as launch_at_marker splits it: its flights share the cast's state.
func volley(name: String, target: TwilightMonster, lands: Array = [true, true, true], keep_reuse: bool = false) -> void:
	if not keep_reuse: world.skill_cooldowns.clear()
	var skill: Dictionary = skills.progression.repeat_skill(catalog.record_for(name))
	skill[skills.REPEAT_ATTACK] = {"fired":false, "kind":str(skill.attack_type), "scales":{}}
	skill["source523_weapon_attack"] = false # its damage is another suite's
	for index: int in lands.size():
		var hit: Dictionary = skill.duplicate(false)
		hit[skills.COMBAT_LOG_HIT] = [index + 1, lands.size()]
		landing(hit, target, bool(lands[index]))

## Rolls the generator until this flight lands (or misses) as asked.
func landing(hit: Dictionary, target: TwilightMonster, lands: bool) -> void:
	var chance: float = skills.hit_chance(hit, target)
	for i: int in 100000:
		var state: int = world.rng.state
		var missed: bool = world.rng.randf() >= chance
		if missed != lands:
			world.rng.state = state
			skills.impact(hit, target)
			return
	check(false, "no %s flight at %.2f" % ["landing" if lands else "missing", chance])

## The actual toggle, its queued attack and its three flights.
func real_casts() -> void:
	var target: TwilightMonster = ready_elf([SHOOTING])
	if not check(outside(), "a field outside the village"): return
	target.global_position = world.player.global_position + Vector2(96, 0)
	world.player.camera.reset_smoothing()
	var record: Dictionary = catalog.record_for(TRIPLE)
	skills.progression.on[str(record.id)] = true
	# AI users hunt by shares of a monster's HP: one passing by killed the target
	# (2,000,000,000 HP) in a few hits, and nothing is shot at a dead one.
	world.ai_users.set_enabled(false)
	check(world.ai_users.actors.is_empty() and not world.ai_users.enabled(), "no AI user hunts here")
	world.set_process(true)
	world.player.set_physics_process(true)
	var refused: Array = []
	var casts: int = 0
	for turn: int in 12:
		world.skill_cooldowns.clear()
		world.skill_global_cooldown = 0
		world.mp = world._effective_max_mp()
		world.hp = world._effective_max_hp()
		certain(SHOOTING)
		var hits: int = int(skills.event_counts.get(str(record.id), 0))
		var before: int = count_of(SHOOTING)
		skills.progression.last_repeat_refusal = "no reason given"
		if not skills.progression.try_repeat(target):
			refused.append({"turn":turn, "why":skills.progression.last_repeat_refusal, "target":"alive" if is_instance_valid(target) and not target.dead else "dead",
				"player HP":world.hp, "stunned":world.player.is_stunned(), "attack pending":not world.pending_attack.is_empty()})
			await physics_frame
			continue
		casts += 1
		for frame: int in 240:
			await physics_frame
			if world.pending_attack.is_empty() and world.combat_flights.flights.is_empty(): break
		hits = int(skills.event_counts.get(str(record.id), 0)) - hits
		check(count_of(SHOOTING) - before == mini(hits, 1), "cast %d: %d arrows landed, %d procs" % [turn, hits, count_of(SHOOTING) - before])
	evidence["real_casts"] = casts
	check(casts == 12, "the toggle really shot: %d of 12, %s" % [casts, refused])
	world.set_process(false)
	world.player.set_physics_process(false)

## A free spot outside the safe zone, with a clear line to the target's.
func outside() -> bool:
	for slot: Dictionary in world.field_population.slots:
		var region: Dictionary = slot.region
		if not region.get("source_rect") is Rect2i: continue
		var at: Vector2 = world.field_map.cell_to_world(region.source_rect.get_center() - world.field_map.coordinates.origin)
		if world.field_map.walkable(at) and not world.field_map.is_safe(at) and world._is_walkable_world(at + Vector2(96, 0)) and world._has_line_of_sight_world(at, at + Vector2(96, 0)):
			world.player.global_position = at
			world.player.clear_click_path()
			return true
	return false

func one_roll_per_cast() -> void:
	for name: String in [SHOOTING, CYCLONE, PRISON]:
		var target: TwilightMonster = ready_elf([name])
		for lands: Array in [[true, true, true], [true, false, false], [false, false, true], [false, true, true]]:
			target = ready_elf([name]) # 아쿠아 프리즌 holds a free target only
			certain(name)
			var before: int = count_of(name)
			volley(TRIPLE, target, lands)
			check(count_of(name) - before == 1, "%s: one proc for %s, got %d" % [name, lands, count_of(name) - before])
		var none: int = count_of(name)
		certain(name)
		volley(TRIPLE, target, [false, false, false])
		check(count_of(name) == none, name + ": a cast that misses with every arrow rolls nothing")
	# The melee skill stays a melee one.
	var target: TwilightMonster = ready_elf([STRIKE])
	certain(STRIKE)
	var before: int = count_of(STRIKE)
	volley(TRIPLE, target)
	check(count_of(STRIKE) == before, "a bow repeat fires no melee proc")

## The table's own chance, per cast and not per arrow.
func chances() -> void:
	var target: TwilightMonster = ready_elf([SHOOTING])
	var before: int = count_of(SHOOTING)
	for i: int in 4000: volley(TRIPLE, target)
	var seen: int = count_of(SHOOTING) - before
	evidence["rate"] = [seen, 4000]
	check(absf(seen - 280.0) < 5.0 * sqrt(280.0), "7%% of the casts: %d of 4000" % seen)

## Reuse, toggle, material and weapon conditions are the normal attack's.
func conditions() -> void:
	var target: TwilightMonster = ready_elf([SHOOTING])
	certain(SHOOTING)
	skills.toggles[id_of(SHOOTING)] = false
	var before: int = count_of(SHOOTING)
	volley(TRIPLE, target)
	check(count_of(SHOOTING) == before, "OFF: no proc")
	for name: String in [SHOOTING, CYCLONE, PRISON]:
		for by_repeat: bool in [false, true]:
			var foe: TwilightMonster = ready_elf([name])
			certain(name)
			var items: Dictionary = world.inventory.duplicate()
			var mana: int = world.mp
			var start: int = count_of(name)
			if by_repeat: volley(TRIPLE, foe)
			else: attack(foe, "ranged")
			evidence["%s %s" % [name, "repeat" if by_repeat else "normal"]] = [count_of(name) - start, mana - world.mp, difference(items), reuse_of(name)]
		check(evidence[name + " repeat"] == evidence[name + " normal"] and evidence[name + " normal"][0] == 1, "%s: same procs, MP, material and reuse time: %s, %s" % [name, evidence[name + " normal"], evidence[name + " repeat"]])
	# Within the reuse time a second cast fires nothing.
	for name: String in [SHOOTING, CYCLONE]:
		if reuse_of(name) <= 0.0 and evidence[name + " normal"][3] <= 0.0: continue
		var foe: TwilightMonster = ready_elf([name])
		certain(name)
		volley(TRIPLE, foe)
		var once: int = count_of(name)
		volley(TRIPLE, foe, [true, true, true], true)
		check(count_of(name) == once, name + ": not within its reuse time")
	target = ready_elf([CYCLONE])
	certain(CYCLONE)
	if not evidence[CYCLONE + " normal"][2].is_empty():
		for item: String in evidence[CYCLONE + " normal"][2]: world.inventory[item] = 0
		before = count_of(CYCLONE)
		volley(TRIPLE, target)
		check(count_of(CYCLONE) == before, "no material, no proc")

func difference(items: Dictionary) -> Dictionary:
	var spent: Dictionary = {}
	for key: String in items:
		if int(world.inventory.get(key, 0)) != int(items[key]): spent[key] = int(items[key]) - int(world.inventory.get(key, 0))
	return spent

func reuse_of(name: String) -> float:
	var longest: float = 0.0
	for option: Dictionary in procs.options():
		if option.record.name == name: longest = maxf(longest, float(world.skill_cooldowns.get(option.key, 0)))
	return longest

## A damage scale of normal attacks (이글 아이(스피릿), 13% × 2) is rolled once
## and then holds for every hit of that cast.
func scale_once() -> void:
	ready_elf(["이글 아이", EAGLE])
	check(catalog.approx_invoke_list().any(func(invoke: Dictionary) -> bool: return invoke.kind == "amplify"), "the damage scale is learned")
	var states: Dictionary = {}
	var doubled: int = 0
	for i: int in 3000:
		var state: Dictionary = {"fired":false, "kind":"ranged", "scales":{}}
		skills._repeat_attack = state
		var first: float = skills.after_reduction_multiplier({})
		if first > 1.0: doubled += 1
		states[[first, skills.after_reduction_multiplier({}), skills.after_reduction_multiplier({})]] = true
	skills._repeat_attack = {}
	check(states.keys().all(func(scales: Array) -> bool: return scales[0] == scales[1] and scales[1] == scales[2]) and states.size() == 2, "one scale for all hits of a cast: %s" % [states.keys()])
	check(absf(doubled - 390.0) < 5.0 * sqrt(390.0 * 0.87), "13%% of the casts: %d of 3000" % doubled)
	check(is_equal_approx(skills.after_reduction_multiplier({}), 1.0), "and no other skill hit")

## Hand-cast skills, a repeat's own effects and the procs themselves.
func other_attacks() -> void:
	var target: TwilightMonster = ready_elf([SHOOTING, CYCLONE])
	for name: String in [SHOOTING, CYCLONE]: certain(name)
	var before: Array = [count_of(SHOOTING), count_of(CYCLONE)]
	var by_hand: Dictionary = {"id":"hand", "name":"손으로 쓴 스킬", "mode":"attack", "shape":"single", "targets":1, "hits":1, "attack_type":"ranged", "element":"physical", "power":10}
	for i: int in 50: landing(by_hand, target, true)
	check([count_of(SHOOTING), count_of(CYCLONE)] == before, "a skill cast by hand fires none of them")
	# Both are certain here: what they strike must start neither again.
	volley(TRIPLE, target)
	for i: int in 300: procs.tick(0.05)
	check([count_of(SHOOTING), count_of(CYCLONE)] == [before[0] + 1, before[1] + 1], "a proc starts no other proc: %s" % [[count_of(SHOOTING) - before[0], count_of(CYCLONE) - before[1]]])

func warrior() -> void:
	prepare([FOE, "체인 플레임", "팬텀 체인", "할파스", "체인소드 마스터리"])
	world.inventory["혈정석"] = 100000
	world.hp = world._effective_max_hp()
	catalog.revision += 1
	var target: TwilightMonster = spawn(Vector2(40, 0))
	target.armor_class = 100
	for name: String in ["체인 플레임", "팬텀 체인"]: skills.toggles[id_of(name)] = true
	for name: String in ["체인 플레임", "팬텀 체인", "할파스"]:
		for other: String in ["체인 플레임", "팬텀 체인", "할파스"]: certain(other, 1.0 if other == name else 0.0)
		var before: int = count_of(name)
		volley(FOE, target)
		check(count_of(name) - before == 1, "%s: one proc per 포우 슬레이어, got %d" % [name, count_of(name) - before])
		before = count_of(name)
		volley(FOE, target, [false, false, false])
		check(count_of(name) == before, name + ": none when every hit misses")
	certain("체인소드 마스터리")
	var before: int = count_of("체인소드 마스터리")
	volley(FOE, target)
	check(count_of("체인소드 마스터리") - before == 1, "체인소드 마스터리: one roll per cast, got %d" % (count_of("체인소드 마스터리") - before))
