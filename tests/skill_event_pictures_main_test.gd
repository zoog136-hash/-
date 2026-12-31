extends "res://tests/elf_original_skills_main_test.gd"
## Original pictures of skill events on actual Main, each at its row's event:
## a parry of 패링 (InvokeOption 15368 / 15398, group 8), the wave of 헤라클레스
## (113902 AdditionalEffectSpriteGroupID 322), the healing of 네이쳐스 블레싱
## (77891 SuccessEffectSpriteID; 15926 belongs to 워터 라이프 alone) and the
## guardian's stun (119862, once per stun). Expected numbers from the tables.
## Before: no picture of the first three, and 18794 two or three times.
var PICTURES: GDScript = load("res://scripts/animation/event_pictures523.gd") # by name: an older version lacks the groups
const PREWARM = preload("res://scripts/animation/effect_prewarm523.gd")
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const COOKED = preload("res://scripts/resources/cooked_actor_store.gd")
const OPTION_PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const PARRY := "패링"
const WAVE := "헤라클레스"
const STONE := "인장석"
var who: String = "요정" # the body drawn: a cast with another class's would bind it anew
var parry_group: Array = [] # sprites in their Order
var critical_group: Array = [] # those of a critical parry
var wave_group: Array = []

func job() -> String: return who
func marker() -> String: return "SKILL_EVENT_PICTURES"

func cases() -> void:
	world.ai_users.set_enabled(false)
	place = POSITIONS.combat(world, [Vector2(60, 0), Vector2(-60, 0), Vector2(0, 60), Vector2(0, -60)], 25)
	if not check(place.is_finite(), "a place outside the towns"): return
	world.max_hp = 6000
	world.max_mp = 3000
	var kept: Array = [EFFECT.raw_effects_in_play, COOKED.COMPOSITOR.screen_copy_available]
	evidence["prepared files"] = COOKED.available()
	if COOKED.available(): # as on a phone
		EFFECT.raw_effects_in_play = false
		COOKED.COMPOSITOR.screen_copy_available = false
		COOKED.reset_for_tests()
	else: original_domains()
	for part: Callable in [rows, healing, guardian_once, parries, parry_refusals, waves, wave_refusals, ten_targets, not_in_the_pack, broken_off, reload, cost]:
		print("PART ", part.get_method())
		await part.call()
	EFFECT.raw_effects_in_play = kept[0]
	COOKED.COMPOSITOR.screen_copy_available = kept[1]

# --- helpers ---------------------------------------------------------------

func group_of(id: int) -> Array:
	var links: Array = SOURCE.related("SpriteGroupData", "SpriteGroupID", id)
	links.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.Order) < int(b.Order))
	return links

func set_up(job_name: String, names: Array, type: String) -> void:
	who = job_name
	arrange(names, type)
	world.inventory[STONE] = 1000000
	procs.hits_per_frame = 1000
	catalog.revision += 1
	skills.hit_stats_dirty = true

## The live pictures `act` starts, as nodes.
func started(act: Callable) -> Array:
	sweep()
	act.call()
	return world.player.original_source_preview._overlay_nodes.filter(func(node: Variant) -> bool: return is_instance_valid(node))

func ids(nodes: Array) -> Array: return nodes.map(func(node: Node2D) -> int: return int(node._record.source_sprite_id))
func of(nodes: Array, wanted: Array) -> Array: return nodes.filter(func(node: Node2D) -> bool: return int(node._record.source_sprite_id) in wanted)

func pref(on: bool) -> void:
	OPTION_PREFS.store(OPTION_PREFS.INVOKE_FX_KEY, "All" if on else "Hide")

## One received hit: [evaded, pictures of the parry].
func struck(foe: TwilightMonster, kind: String = "melee") -> Array:
	var shown: Array = of(started(func() -> void: skills.incoming_damage(foe, kind, 50)), parry_group + critical_group)
	return [skills.last_evaded, shown]

func parrying(offset: Vector2 = Vector2(60, 0)) -> TwilightMonster:
	set_up("투사", [PARRY], "체인소드")
	check(cast(PARRY) and world.active_skill_buffs.has(PARRY), "패링 starts: " + said)
	return spawn(offset)

func toggled(on: bool = true) -> void:
	set_up("광전사", [WAVE], "도끼")
	if on: skills.cast(catalog.record_for(WAVE), true)

# --- the rows --------------------------------------------------------------

func rows() -> void:
	var groups: Dictionary = {}
	for link: Dictionary in SOURCE.rows("InvokeOption"):
		if str(SOURCE.row("InvokeOptionType", int(link.InvokeOptionTypeID)).get("Name", "")) == "Defence_PhysicalDamage_Evasion": groups[int(link.TargetEffectSpriteGroupID)] = true
	check(groups.size() == 1, "every parry option names one group: %s" % [groups])
	var parry: Array = group_of(int(groups.keys()[0]))
	parry_group = parry.map(func(row: Dictionary) -> int: return int(row.SpriteID))
	check(parry.size() == 3 and parry.all(func(row: Dictionary) -> bool: return int(row.Order) == int(parry[0].Order) and int(row.Probability) == int(parry[0].Probability)), "three pictures of the same Order and Probability: %s" % [parry_group])
	var critical: Array = [15378, 15428, 15478, 15488].map(func(id: int) -> int: return int(SOURCE.row("InvokeOption", id).TargetEffectSpriteGroupID))
	critical_group = group_of(critical[0]).map(func(row: Dictionary) -> int: return int(row.SpriteID))
	check(critical.all(func(id: int) -> bool: return id == critical[0]) and critical_group.size() == 3 and not critical_group.any(func(id: int) -> bool: return id in parry_group), "three others of a critical parry: %s" % [critical_group])
	var spell: Dictionary = SOURCE.row("SpellClass", 113902)
	var wave: Array = group_of(int(spell.AdditionalEffectSpriteGroupID))
	wave_group = wave.map(func(row: Dictionary) -> int: return int(row.SpriteID))
	check(wave.size() == 3 and range(3).all(func(at: int) -> bool: return int(wave[at].Order) == at), "three pictures in their Order: %s" % [wave_group])
	check(str(SOURCE.row("SpriteGroup", int(spell.AdditionalEffectSpriteGroupID)).Name).ends_with("_Me"), "drawn on the caster")
	check(int(PROCS.data()[str(catalog.record_for(WAVE).id)].options[0].waves[0].get("caster_group", 0)) == int(spell.AdditionalEffectSpriteGroupID), "the wave's data names the group of its row")

# --- 패링 --------------------------------------------------------------------

func parries() -> void:
	var foe: TwilightMonster = parrying()
	var drawn: Dictionary = {}
	var parried: int = 0
	var wrong: int = 0
	for i: int in 400:
		var seen: Array = struck(foe, "melee" if i % 2 == 0 else "ranged")
		parried += int(seen[0])
		if seen[1].size() != int(seen[0]): wrong += 1
		for node: Node2D in seen[1]:
			var sprite_id: int = int(node._record.source_sprite_id)
			drawn[sprite_id] = int(drawn.get(sprite_id, 0)) + 1
			if not node.global_position.is_equal_approx(world.player.global_position) or not node.top_level: wrong += 1
	evidence["parries"] = [parried, drawn]
	check(parried > 40 and wrong == 0, "one picture for each parry, on the player, none without: %d of 400, %d wrong" % [parried, wrong])
	var criticals: int = critical_group.reduce(func(sum: int, id: int) -> int: return sum + int(drawn.get(id, 0)), 0)
	var plain: int = parried - criticals
	check(criticals == int(skills.event_counts.get("invoke:15378", 0)) + int(skills.event_counts.get("invoke:15428", 0)) and criticals > 0, "the critical picture for each critical parry: %d" % criticals)
	check(parry_group.all(func(id: int) -> bool: return absf(float(drawn.get(id, 0)) - plain / 3.0) < 5.0 * sqrt(plain * 2.0 / 9.0)), "each of the three about as often: %s" % [drawn])
	# The hit of a critical one shows its own explosion on the attacker.
	var burst: int = int(SOURCE.row("SpellClass", 87898).EffectExplosionSpriteID)
	var hits: Array = []
	for i: int in 2000:
		var before: int = int(skills.event_counts.get("invoke:15378", 0))
		var nodes: Array = started(func() -> void: skills.incoming_damage(foe, "melee", 50))
		if int(skills.event_counts.get("invoke:15378", 0)) == before: continue
		hits.append(of(nodes, [burst]).size())
		if hits.size() == 5: break
	check(hits == [1, 1, 1, 1, 1], "%d once for each critical hit: %s" % [burst, hits])
	# Turned to the attacker.
	for way: Array in [[Vector2(60, 0), 0], [Vector2(0, 60), 2], [Vector2(-60, 0), 4], [Vector2(0, -60), 6]]:
		foe.global_position = world.player.global_position + way[0]
		var seen: Array = [false, []]
		for i: int in 200:
			seen = struck(foe)
			if seen[0]: break
		check(seen[1].size() == 1 and seen[1][0].source_facing == posmod(int(way[1]) + 3, 8), "an attack from %s" % [way[0]])
	# An AI user's attack is parried alike: the rows know the attack type only.
	foe.set_meta("is_player_combatant", true)
	var from_user: int = 0
	for i: int in 200: from_user += int(struck(foe)[1].size() == 1 and skills.last_evaded)
	check(from_user > 10, "an AI user's attack too: %d" % from_user)
	foe.set_meta("is_player_combatant", false)
	# The picture takes no roll: the same hits are parried with it and without.
	var ways: Array = []
	for on: bool in [true, false]:
		pref(on)
		world.rng.seed = 523
		var hp: int = foe.hp
		var pattern: Array = []
		var pictures_seen: int = 0
		for i: int in 200:
			var seen: Array = struck(foe)
			pattern.append(seen[0])
			pictures_seen += seen[1].size()
		ways.append([pattern, hp - foe.hp])
		check((pictures_seen > 0) == on, "its setting %s: %d pictures" % [on, pictures_seen])
	pref(true)
	check(ways[0] == ways[1] and ways[0][1] > 0, "same parries, same damage: %d, %d" % [ways[0][1], ways[1][1]])

func parry_refusals() -> void:
	var foe: TwilightMonster = parrying()
	var count := func(target: TwilightMonster, kind: String) -> Array:
		var parried: int = 0
		var shown: int = 0
		for i: int in 200:
			var seen: Array = struck(target, kind)
			parried += int(seen[0])
			shown += seen[1].size()
		return [parried, shown]
	check(count.call(foe, "magic") == [0, 0], "magic is no parry")
	world.active_skill_buffs.clear()
	check(count.call(foe, "melee") == [0, 0], "nor without 패링")
	foe = parrying()
	foe.dead = true
	check(count.call(foe, "melee") == [0, 0], "nor of a dead attacker")

# --- 헤라클레스 ----------------------------------------------------------------

func waves() -> void:
	toggled()
	var target: TwilightMonster = spawn(Vector2(48, 0))
	var burst: int = int(SOURCE.row("SpellClass", 113902).EffectExplosionSpriteID)
	var seen: Array = []
	for i: int in 6:
		var nodes: Array = started(func() -> void: attack(target))
		var rings: Array = of(nodes, wave_group)
		seen.append(ids(rings))
		check(rings.size() == 1 and rings[0].global_position.is_equal_approx(world.player.global_position) and rings[0].top_level, "one on the caster")
		check(of(nodes, [burst]).size() == 1, "beside the hit's own picture %d: %s" % [burst, ids(nodes)])
	var turn: int = wave_group.find(seen[0][0] if not seen[0].is_empty() else -1)
	check(range(6).all(func(i: int) -> bool: return seen[i] == [wave_group[(turn + i) % 3]]), "in turn: %s" % [seen])
	# Its reuse time runs: no wave, no picture.
	check(of(started(func() -> void: for i: int in 20: attack(target, "melee", true)), wave_group).is_empty(), "none while it waits")
	var hits: Array = []
	for on: bool in [true, false]:
		pref(on)
		hits.append(lost([target], func() -> void: check(of(started(func() -> void: attack(target)), wave_group).size() == int(on), "its setting: %s" % on)))
	pref(true)
	check(hits[0] == hits[1] and hits[0][0] > 1, "the damage is the same: %s" % [hits])

func wave_refusals() -> void:
	toggled(false)
	var target: TwilightMonster = spawn(Vector2(48, 0))
	check(of(started(func() -> void: attack(target)), wave_group).is_empty(), "OFF")
	toggled()
	target = spawn(Vector2(48, 0))
	world.inventory[STONE] = 0
	check(of(started(func() -> void: attack(target)), wave_group).is_empty(), "no material")
	world.inventory[STONE] = 1000
	target.set_meta("is_player_combatant", true)
	check(of(started(func() -> void: attack(target)), wave_group).is_empty(), "another user: its row is for NPCs")
	target.set_meta("is_player_combatant", false)
	check(of(started(func() -> void: attack(target, "melee", false, false)), wave_group).is_empty(), "a miss")
	check(of(started(func() -> void: attack(target)), wave_group).size() == 1, "and again with all of it")

func ten_targets() -> void:
	toggled()
	var foes: Array = []
	for i: int in 10: foes.append(spawn(Vector2(40 + i * 4, -20 + i * 4)))
	attack(foes[0]) # the pictures are found
	var count: int = world.player.get_child_count()
	sweep()
	var before: int = world.player.get_child_count()
	var hurt: Array = []
	var nodes: Array = started(func() -> void: hurt.append_array(lost(foes, func() -> void: attack(foes[0]))))
	var limit: int = int(SOURCE.row("SpellClass", 113902).TargetLimitCount)
	evidence["ten targets"] = [ids(nodes), world.player.get_child_count() - before, count]
	check(of(nodes, wave_group).size() == 1 and hurt.filter(func(hp: int) -> bool: return hp > 1).size() == limit, "ten in reach: %d struck, one ring: %s" % [limit, ids(nodes)])
	check(world.player.get_child_count() - before == nodes.size() and nodes.size() == 1 + limit, "one node more than its %d hits" % limit)

# --- 요정 --------------------------------------------------------------------

func healing() -> void:
	set_up("요정", [NATURE], "활")
	var healed: int = sprite(77891, "SuccessEffectSpriteID")
	var life: int = sprite(44942)
	check(healed > 0 and life > 0 and read_value(342, "SpellClassID") == 77891, "342 heals by 77891")
	var wrong: int = 0
	var started_life: int = 0
	for i: int in 100:
		world.active_skill_buffs.clear()
		world.hp = 1
		world.mp = 500
		var shown: Array = ids(started(cast.bind(NATURE)))
		var has: bool = world.active_skill_buffs.has(NATURE)
		started_life += int(has)
		if shown.count(healed) != 1 or shown.count(sprite(77891, "CasterEffectSpriteID")) != 1 or shown.count(life) != int(has):
			wrong += 1
	evidence["nature"] = [started_life, wrong]
	check(wrong == 0 and started_life > 0, "each heal once %d, %d only with 워터 라이프: %d wrong, %d with it" % [healed, life, wrong, started_life])
	world.hp = world._effective_max_hp()
	check(ids(started(cast.bind(NATURE))).is_empty(), "a refused cast shows nothing")

func guardian_once() -> void:
	who = "요정"
	summon([STUN])
	var target: TwilightMonster = spawn(Vector2(60, 0))
	var skill: Dictionary = catalog.resolve(catalog.record_for(STUN))
	var own: int = sprite(119862)
	var results: Dictionary = {}
	for i: int in 200:
		skills.local_runtime.cooldowns.clear()
		sweep()
		target.stun_remaining = 0.0
		var shown: Array = pictures(func() -> void: skills.impact(skill.duplicate(true), target))
		var key: String = "%s %s" % ["guardian" if skills.local_runtime.cooldowns.has("guardian:stun") else "elf", "landed" if target.stun_remaining > 0.0 else "resisted"]
		results.get_or_add(key, {})[shown.count(own)] = true
	evidence["guardian stun pictures"] = results
	check(results.get("guardian landed") == {1:true} and results.get("guardian resisted", {1:true}) == {1:true}, "%d once for each of its stuns: %s" % [own, results])
	check(results.get("elf landed") == {0:true}, "and none when the elf's own landed")
	skills.summons.clear()

# --- the pack, ends, saves -------------------------------------------------

## A phone draws from its prepared files only; without them the event goes on.
func not_in_the_pack() -> void:
	if COOKED.available(): return
	var foe: TwilightMonster = parrying()
	var whole: Dictionary = EFFECT.cooked_domain_index
	var lacking: Dictionary = whole.duplicate()
	lacking["domains"] = whole.domains.duplicate()
	for id: int in parry_group + critical_group + wave_group: lacking.domains.erase("sprite:%d" % id)
	EFFECT.cooked_domain_index = lacking
	if "_groups" in PICTURES: PICTURES._groups.clear()
	EFFECT.raw_effects_in_play = false
	var parried: int = 0
	var shown: int = 0
	for i: int in 200:
		var seen: Array = struck(foe)
		parried += int(seen[0])
		shown += seen[1].size()
	check(parried > 10 and shown == 0, "no file: %d parries, no picture" % parried)
	toggled()
	var target: TwilightMonster = spawn(Vector2(48, 0))
	var hit: Array = lost([target], func() -> void: check(started(func() -> void: attack(target)).is_empty(), "no ring"))
	if "_groups" in PICTURES:
		var from: int = Time.get_ticks_usec()
		for i: int in 500: PICTURES.group_event(world, PICTURES.parry_group("melee"), place, 0)
		evidence["no file us"] = (Time.get_ticks_usec() - from) / 500.0
		# One lacking picture does not stop the other two.
		PICTURES._groups.clear()
		EFFECT.raw_effects_in_play = true
		EFFECT.cooked_domain_index = whole
		PICTURES.group(int(SOURCE.row("SpellClass", 113902).AdditionalEffectSpriteGroupID)).pictures[1] = {"ok":false}
		var turns: Array = []
		for i: int in 6: turns.append_array(ids(of(started(func() -> void: attack(target)), wave_group)))
		check(turns == [wave_group[0], wave_group[2], wave_group[0], wave_group[2]], "its turn passes: %s" % [turns])
		PICTURES._groups.clear()
	EFFECT.raw_effects_in_play = true
	EFFECT.cooked_domain_index = whole
	check(hit[0] > 1, "the wave still strikes: %s" % [hit])

## The picture ends by itself, whatever happens to its event meanwhile.
func broken_off() -> void:
	for end: String in ["target dies", "map change", "player dies"]:
		toggled()
		var target: TwilightMonster = spawn(Vector2(48, 0))
		var rings: Array = of(started(func() -> void: attack(target)), wave_group)
		if not check(rings.size() == 1, end + ": a ring"): continue
		match end:
			"target dies":
				target.free()
			"map change":
				skills.clear()
				world._clear_monsters()
			"player dies":
				world.hp = 0
				skills.clear()
		var until_time: int = Time.get_ticks_msec() + 5000
		while is_instance_valid(rings[0]) and Time.get_ticks_msec() < until_time: await process_frame
		check(not is_instance_valid(rings[0]), end + ": it is gone after its time")
		world.hp = world._effective_max_hp()

func reload() -> void:
	toggled()
	world._save_game(true)
	skills.toggles.clear()
	world._load_game(false)
	world.player.global_position = place
	world.job_class = "광전사"
	check(bool(skills.toggles.get(str(catalog.record_for(WAVE).id), false)), "the switch is saved")
	var target: TwilightMonster = spawn(Vector2(48, 0))
	check(of(started(func() -> void: attack(target)), wave_group).size() == 1, "a wave after a reload has its ring")
	parrying()
	world._save_game(true)
	world.active_skill_buffs.clear()
	world._load_game(false)
	world.player.global_position = place
	target = spawn(Vector2(60, 0))
	var shown: int = 0
	for i: int in 200: shown += struck(target)[1].size()
	check(world.active_skill_buffs.has(PARRY) and shown > 10, "a running 패링 too: %d" % shown)

func cost() -> void:
	if not check("_groups" in PICTURES, "the groups are played"): return
	var foe: TwilightMonster = parrying()
	var group: int = PICTURES.parry_group("melee")
	for at: int in 3: PICTURES.group_picture(world, group, at)
	check(range(3).all(func(at: int) -> bool: return is_same(PICTURES.group_picture(world, group, at), PICTURES.group_picture(world, group, at))) and is_same(PICTURES.group(group), PICTURES.group(group)), "rows and pictures are kept")
	check(PICTURES.group(-5).rows.is_empty() and not PICTURES.group_event(world, -5, place, 0), "an unknown group shows nothing")
	var from: int = Time.get_ticks_usec()
	for i: int in 2000: PICTURES.group_picture(world, group, i % 3)
	evidence["select us"] = (Time.get_ticks_usec() - from) / 2000.0
	sweep()
	from = Time.get_ticks_usec()
	for i: int in 100: PICTURES.parried(world, foe, "melee")
	evidence["select and draw us"] = (Time.get_ticks_usec() - from) / 100.0
	sweep()
	# The same for a picture the wave drew before: the hit's own.
	var burst: Dictionary = SOURCE.row("SpellClass", 113902)
	from = Time.get_ticks_usec()
	for i: int in 100: world.player.original_source_preview.notify_current_source_spell_event(burst, "impact", place, 0)
	evidence["the hit's own picture us"] = (Time.get_ticks_usec() - from) / 100.0
	sweep()
	# The loading screen of a map entry finds them ahead.
	toggled()
	catalog.learned[str(catalog.record_for(PARRY).id)] = 1
	var names: Array = PREWARM.selections(world).filter(func(entry: Array) -> bool: return str(entry[0]).begins_with("group_") and entry[1].get("ok", false)).map(func(entry: Array) -> int: return int(entry[1].sprite_id))
	names.sort()
	var wanted: Array = parry_group + critical_group + wave_group
	wanted.sort()
	check(names == wanted, "prepared ahead: %s" % [names])
