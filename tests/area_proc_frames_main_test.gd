extends "res://tests/original_proc_main_base.gd"
## An area proc lands at most hits_per_frame hits in one frame (사이클론, 디그니티
## and every other proc of original_procs523): the same targets, each as often,
## in the same order, with the same damage as all at once.
const DIGNITY := "lmref_fb788df51db28781"
const LIMIT := 2
const POSITIONS = preload("res://tests/active_source_test_positions.gd")
var who: String = "군주"
var cyclone: String = ""

func job() -> String: return who
func marker() -> String: return "AREA_PROC_FRAMES"
func weapon() -> Dictionary: return {"name":"검증 무기", "slot":"weapon", "type":"한손검", "small_damage":10, "large_damage":10}

func cases() -> void:
	var place: Vector2 = POSITIONS.combat(world, [Vector2(40, 0)], 25)
	if check(place.is_finite(), "a place outside the towns"): world.player.global_position = place
	cyclone = str(catalog.record_for("사이클론").id)
	check(PROCS.new().hits_per_frame == LIMIT, "%d hits a frame in the game" % LIMIT)
	spread("군주", DIGNITY, 1, 2)
	spread("요정", cyclone, 0, 2)
	same_damage()
	two_waves()
	interrupted()
	long_line()
	await per_frame_cost()

func learn(name: String, id: String) -> void:
	who = name
	prepare([])
	catalog.learned[id] = 1
	skills.toggles[id] = true
	world.inventory["정령옥"] = 1000000
	catalog.revision += 1
	# The catalog checks its signature on the next attack.
	world._try_trigger_passives("noop", null, "melee", true, false)
	catalog.enabled(catalog.record_for(id))

func option_of(id: String, index: int) -> Dictionary:
	for option: Dictionary in procs.options(): if option.key == "proc523:%s:%d" % [id, index]: return option
	check(false, "an option %s:%d" % [id, index])
	return {}

func crowd(count: int) -> Array:
	return range(count).map(func(i: int) -> TwilightMonster: return spawn(Vector2(40 + (i % 3) * 22, [0, 24, -24, 48][(i / 3) % 4])))

func counts(all: Array) -> Array: return all.map(func(actor: TwilightMonster) -> int: return actor.damage_hit_count)

func sum(values: Array) -> int: return values.reduce(func(total: int, value: int) -> int: return total + value, 0)

## Per frame: how many hits landed, until the proc is over.
func frames_of(option: Dictionary, all: Array, step: float = 0.016) -> Array:
	var result: Array = []
	var before: int = sum(counts(all))
	procs._run(option, all[0])
	while true:
		result.append(sum(counts(all)) - before)
		before = sum(counts(all))
		if procs._line.is_empty() and procs._queue.is_empty(): return result
		procs.tick(step)
	return result

func spread(name: String, id: String, index: int, waves: int) -> void:
	learn(name, id)
	var option: Dictionary = option_of(id, index)
	if option.is_empty(): return
	procs.hits_per_frame = 1000
	var all: Array = crowd(9)
	var at_once: Array = frames_of(option, all)
	var once: Array = counts(all)
	check(at_once.max() >= 8, "%s: all at once before: %s" % [name, at_once])
	learn(name, id)
	procs.hits_per_frame = LIMIT
	all = crowd(9)
	var landed: Array = frames_of(option_of(id, index), all)
	check(landed.max() <= LIMIT and landed[0] == LIMIT, "%s: a few a frame: %s" % [name, landed])
	check(counts(all) == once and counts(all)[0] == waves, "%s: the same targets as often: %s" % [name, counts(all)])
	check(landed.filter(func(count: int) -> bool: return count > 0).size() == 8, "%s: sixteen hits in eight frames: %s" % [name, landed])
	evidence[name] = {"at once":at_once, "spread":landed}

## The mean damage of 400 procs is the same (chances and dice untouched).
func same_damage() -> void:
	var totals: Array = []
	for limit: int in [1000, LIMIT]:
		learn("군주", DIGNITY)
		procs.hits_per_frame = limit
		var option: Dictionary = option_of(DIGNITY, 1)
		var all: Array = crowd(9)
		world.rng.seed = 5
		var before: int = sum(all.map(func(actor: TwilightMonster) -> int: return actor.hp))
		for i: int in 200: frames_of(option, all)
		totals.append(before - sum(all.map(func(actor: TwilightMonster) -> int: return actor.hp)))
	evidence["damage of 200 procs"] = totals
	check(totals[0] == totals[1], "the same rolls in the same order: %s" % [totals])

## The second strike comes after the whole first one.
func two_waves() -> void:
	learn("군주", DIGNITY)
	procs.hits_per_frame = LIMIT
	var all: Array = crowd(9)
	procs._run(option_of(DIGNITY, 1), all[0])
	var most: int = 0
	while not (procs._line.is_empty() and procs._queue.is_empty()):
		procs.tick(0.016)
		var seen: Array = counts(all).filter(func(count: int) -> bool: return count > 0)
		if counts(all).has(2): most = maxi(most, counts(all).count(0))
	var never: int = counts(all).count(0)
	check(most == never, "no target is struck twice before another's first: %d, %d" % [most, never])

func interrupted() -> void:
	for why: String in ["dies", "reused", "freed", "player dies", "map"]:
		learn("군주", DIGNITY)
		procs.hits_per_frame = LIMIT
		var all: Array = crowd(9)
		var option: Dictionary = option_of(DIGNITY, 1)
		procs._run(option, all[0])
		var late: Dictionary = procs._line.back() if not procs._line.is_empty() else {}
		if not check(not late.is_empty(), "hits are waiting"): return
		var victim: TwilightMonster = late.target.get_ref()
		var others: Array = all.filter(func(actor: TwilightMonster) -> bool: return actor != victim)
		var hp: int = victim.hp
		var map: Variant = world.field_map
		match why:
			"dies": victim.dead = true
			"reused": victim.life_id += 1
			"freed": victim.free()
			"player dies": world.hp = 0
			"map": late.map = null
		var before: int = sum(counts(others))
		while not (procs._line.is_empty()): procs._land(procs.hits_per_frame)
		check(why == "freed" or victim.hp == hp, why + ": the waiting hit does not land")
		check((sum(counts(others)) > before) == (why != "player dies"), why + ": the others' do" if why != "player dies" else "nothing lands after death")
		world.field_map = map
		world.hp = 1000
	learn("군주", DIGNITY)
	procs.hits_per_frame = LIMIT
	procs._run(option_of(DIGNITY, 1), crowd(9)[0])
	skills.clear()
	check(procs._line.is_empty() and procs._queue.is_empty(), "cleared with the skills")

## Many procs at once do not pile up.
func long_line() -> void:
	learn("요정", cyclone)
	procs.hits_per_frame = LIMIT
	var all: Array = crowd(9)
	for i: int in 6: procs._run(option_of(cyclone, 0), all[0])
	var waiting: int = procs._line_hits()
	var ticks: int = 0
	var most: int = 0
	while not procs._line.is_empty() and ticks < 100:
		var before: int = sum(counts(all))
		procs._land(maxi(procs.hits_per_frame, ceili(float(procs._line_hits()) / procs.LINE_FRAMES)))
		most = maxi(most, sum(counts(all)) - before)
		ticks += 1
	evidence["long line"] = {"waiting":waiting, "frames":ticks, "most":most}
	check(ticks <= 20 and most <= ceili(waiting / 8.0), "%d hits in %d frames, at most %d" % [waiting, ticks, most])

## Microseconds of the longest frame of a proc, median of 15, for the record.
func per_frame_cost() -> void:
	for row: Array in [["군주", DIGNITY, 1], ["요정", cyclone, 0]]:
		for limit: int in [1000, LIMIT]:
			learn(row[0], row[1])
			procs.hits_per_frame = limit
			await create_timer(2.5).timeout
			var option: Dictionary = option_of(row[1], row[2])
			var worst: Array = []
			var whole: Array = []
			for i: int in 15:
				var all: Array = crowd(9)
				var times: Array = []
				var from: int = Time.get_ticks_usec()
				procs._run(option, all[0])
				times.append(Time.get_ticks_usec() - from)
				while not (procs._line.is_empty() and procs._queue.is_empty()):
					from = Time.get_ticks_usec()
					procs.tick(0.016)
					times.append(Time.get_ticks_usec() - from)
				worst.append(times.max())
				whole.append(sum(times))
				await create_timer(0.3).timeout
				for actor: TwilightMonster in all: actor.free()
			worst.sort()
			whole.sort()
			evidence["%s us, %d a frame" % [row[0], limit]] = {"longest frame":worst[7], "whole":whole[7]}
