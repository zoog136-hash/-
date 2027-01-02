extends SceneTree
## Headless Main with controlled spawn samples and simulation deltas. No private pack.
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var w: TwilightWorld
var pop: FieldPopulation

class TestLand extends PlayableField:
	var origin: Vector2
	func sample_spawn(region_id: String, _random: RandomNumberGenerator) -> Vector2:
		return origin + Vector2(80 + 80 * int(region_id),0)
	func prepare(map_id: String, center: Vector2) -> void:
		configure({"map_id":map_id,"streaming":{"monster_sleep_distance":1200},
			"navigation":{"cell_size":64,"clearance":24,"use_baked_cache":false},
			"bounds":[center.x-4096,center.y-4096,8192,8192],"collision":[],"regions":[],
			"monster_spawn":[],"spawn_position":[center.x,center.y]})

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("HUNT_BALANCE_FAIL ", label)

func _initialize() -> void: run.call_deferred()

func record(kind: String, boss: bool = false) -> Dictionary:
	return {"name":"hunt_test","hp":101,"atk":18,"lv":1,"xp":12,"gold":10,"is_boss":boss,
		"attack_type":kind,"melee_accuracy":21,"ranged_accuracy":26,"magic_accuracy":19}

func inputs(actor: TwilightMonster, kind: String) -> Array:
	var values: Array = []
	var capture := func(_who: TwilightMonster, amount: int, _type: String) -> void: values.append(amount)
	actor.player_hit.connect(capture)
	w.rng.seed = 1767
	actor._resolve_attack(actor.motion.sequence,kind)
	actor._source_basic_dice = {"count":2,"spots":7,"base":3}
	actor._resolve_attack(actor.motion.sequence,kind)
	actor._resolve_attack(actor.motion.sequence,kind)
	actor._source_basic_dice = {}
	actor.player_hit.disconnect(capture)
	return values

func compare(kind: String, boss: bool, field_boss: bool) -> void:
	var row := record(kind,boss)
	var actor: TwilightMonster = w.MONSTER_SCENE.instantiate()
	w.monsters_root.add_child(actor)
	var label := "%s/%s/%s" % [kind,boss,field_boss]
	var special := boss or field_boss
	var gains: Array = []
	var before: Array = []
	for scaled: bool in [false,true]:
		check(actor.setup(row,w.player,w,null),label+" setup")
		actor.set_physics_process(false)
		actor.global_position = w.player.global_position + Vector2(5,0)
		actor.field_boss_presentation = field_boss
		if scaled:
			actor.apply_hunt_balance()
			actor.apply_hunt_balance()
		var expected_hp := 50 if special and scaled else 101
		check(actor.hp == expected_hp and actor.max_hp == expected_hp and actor.hp_bar.max_value == expected_hp,label+" HP")
		var acc := w._monster_accuracy_for_attack_type(actor,kind)
		# The hunt adjustment no longer changes a monster's accuracy or damage (2026-12-24).
		check(acc == (21 if kind == "melee" else 26) and actor.magic_accuracy == 19,label+" accuracy")
		check(actor.attack_power == 18, label+" power")
		var chance := w._monster_hit_chance(actor,kind)
		check(is_equal_approx(chance,w._monster_chance_for_accuracy(actor,kind,acc)),label+" hit formula")
		var actual := inputs(actor,kind)
		if not scaled: before = actual
		else:
			check(actual.size() == 3 and actual == before,label+" same dice, no local multiplier")
		if not actor.died.is_connected(w._on_monster_died): actor.died.connect(w._on_monster_died)
		var start: int = w.experience
		var old_gold: int = w.gold
		actor.take_damage(99999)
		var gain: int = w.experience-start
		var paid: int = w.gold-old_gold
		w._on_monster_died(actor)
		check(actor.dead and gain > 0 and w.experience == start + gain and w.gold == old_gold + paid,label+" single kill credit")
		gains.append(gain)
		evidence[label+str(scaled)] = [actor.max_hp,acc,actual,gain,paid,chance]
		if not scaled and actor.get_parent() != w.monsters_root: actor.reparent(w.monsters_root,true)
	check(gains[1] == gains[0] * (1 if special else 2),label+" XP")
	check(evidence[label+"true"][4] == evidence[label+"false"][4],label+" adena unchanged")
	actor.queue_free()

func add_slot(id: int, mode: String) -> Dictionary:
	var region := {"id":str(id),"mode":mode,"respawn_time":60.0,"source_respawn_seconds":[60,120],
		"monster_types":["hunt_test"],"rect":[w.player.global_position.x,w.player.global_position.y,440,100]}
	var slot := {"slot_id":id,"index":0,"region":region,"monster":null,"remaining":0.0}
	pop.slots.append(slot)
	pop._spawn_slot(slot)
	return slot

func kill_slot(slot: Dictionary) -> void:
	var actor: TwilightMonster = slot.monster
	check(is_instance_valid(actor) and actor.attack_power == 18 and actor.melee_accuracy == 21,"slot has one scaled life")
	if not is_instance_valid(actor): return
	actor.take_damage(99999)
	pop.release(actor)
	check(slot.monster == null and actor.dead,"real kill vacated slot")

func respawns() -> void:
	pop.records["hunt_test"] = record("melee")
	var a := add_slot(0,"normal")
	var b := add_slot(1,"dense")
	if a.monster == null or b.monster == null:
		check(false,"spawn admission "+str(a.get("patch523_spawn_hold",""))+str(b.get("patch523_spawn_hold","")))
		return
	pop._process_step(0.17)
	pop._process_step(0.29)
	for round_id: int in 2:
		var previous: TwilightMonster = a.monster
		var life: int = previous.life_id
		kill_slot(a)
		check(pop.recycle(previous),"pool accepts corpse")
		if round_id == 1: kill_slot(b)
		var elapsed := 0.0
		for tick: int in 59:
			pop._process_step(1.0/60.0)
			elapsed += 1.0/60.0
			check(a.monster == null and (round_id == 0 or b.monster == null),"no early spawn")
		for tick: int in 4:
			pop._process_step(1.0/60.0)
			elapsed += 1.0/60.0
			if a.monster != null and b.monster != null: break
		evidence["elapsed_%d"%round_id] = elapsed
		check(a.monster != null and b.monster != null and a.monster != b.monster and pop.pending_spawn_ids.is_empty(),"one replacement per slot")
		if a.monster == null or b.monster == null: return
		var live: TwilightMonster = a.monster
		check(live == previous and live.life_id == life + 1,"reuse resets life multiplier")
		pop._spawn_slot(a)
		check(a.monster == live and live.attack_power == 18 and live.hp == 101,"duplicate wake blocked")
	b.region.source_open_windows = [[0,1]]
	kill_slot(b)
	check(b.remaining >= 60 and not pop.pending_spawn_ids.has(1),"scheduled delay untouched")
	kill_slot(a)
	check(pop._hunt_due.size() == 1,"one pending death")
	pop.configure(w,null)
	check(pop._hunt_due.is_empty() and pop.pending_spawn_ids.is_empty(),"old map queue retired")

func reentry_and_boss() -> void:
	# Different map, same slot number. Use the source off-screen policy.
	var land := TestLand.new()
	land.prepare("dungeon_test",w.player.global_position)
	land.origin = w.player.camera.get_screen_center_position() - Vector2(80,0)
	pop.field = land
	w.field_map = land
	pop.records["hunt_test"] = record("melee")
	var a := add_slot(0,"normal")
	if a.monster == null:
		check(false,"re-entry missing actor")
		return
	var first: TwilightMonster = a.monster
	pop._process_step(1.01)
	check(a.monster == first and pop.slots.size() == 1,"old map deadline cannot replace re-entry actor")
	a.region.respawn_on_screen = false
	kill_slot(a)
	pop._process_step(1.0)
	check(a.monster == null and a.remaining > 0.0,"on-screen hold after 1 s")
	for _again: int in 5: pop._process_step(4.0)
	check(a.monster == null and a.remaining <= 3.0 and int(a.get("spawn_failures",0)) == 0,"a place in view is asked again every 3 s, without a growing wait: %s" % a.remaining)
	# Bodies are paced by the real clock; these steps ran ahead of it.
	pop._build_tokens = pop.BUILD_BURST
	land.origin.x += pop.get_viewport().get_visible_rect().size.x / w.player.camera.zoom.x + 400
	pop._process_step(4.0)
	check(a.monster != null,"off-screen retry")
	if a.monster == null: return
	kill_slot(a)
	pop._process_step(0.999)
	check(a.monster == null,"dungeon 999 ms")
	pop._spawn_slot(a)
	check(a.monster == null,"a stale source retry cannot bypass the death deadline")
	pop._process_step(0.001)
	check(a.monster != null,"dungeon 1000 ms")
	var boss := add_slot(1,"boss")
	if boss.monster == null:
		check(false,"field boss missing")
		return
	var foe: TwilightMonster = boss.monster
	check(foe.hp == 50 and foe.attack_power == 18 and foe.melee_accuracy == 21,"field boss classified before scaling")
	foe.hp = 37
	var state := pop.export_state()
	pop.import_state(JSON.parse_string(JSON.stringify(state)))
	var saved := pop.boss_director.state_for("dungeon_test",boss.region)
	pop.restore_boss_hp(foe,saved)
	check(foe.hp == 37 and foe.max_hp == 50,"restored current HP not halved twice")
	pop.restore_boss_hp(foe,{"hp":101})
	check(foe.hp == 50,"legacy full HP clamps")
	foe.source_523_base_max_hp = 1
	check(foe.max_hp == 1,"minimum boss HP")
	foe.source_523_base_max_hp = 101
	foe.take_damage(99999)
	pop._process_step(1.1)
	check(boss.monster == null and saved.phase == "cooldown" and not pop.pending_spawn_ids.has(1),"boss wall clock preserved")

# Adapter for the original land and slot metrics in a pack-free Main test.
# Keep the real kill observer, clear predicate and progression transaction.
class ElfContext extends RefCounted:
	var population: FieldPopulation
	var hud: Node
	var saved: Dictionary = {}
	var service: RefCounted
	func orim_current_land() -> Dictionary: return {"land_id":51122}
	func content523_spawn_metrics() -> Dictionary:
		var alive := 0
		for slot: Dictionary in population.slots:
			if is_instance_valid(slot.monster) and not slot.monster.dead: alive += 1
		return {"ok":true,"alive":alive}
	func _save_game(_quiet: bool, _changes: Dictionary) -> Error:
		saved = JSON.parse_string(JSON.stringify(service.state))
		return OK

func elf_clear() -> void:
	pop.configure(w,null)
	var land := TestLand.new()
	land.prepare("elf_test",w.player.global_position)
	land.data.source_land_id = 51122
	land.origin = w.player.global_position
	pop.field = land
	w.field_map = land
	pop.records["hunt_test"] = record("melee")
	var a := add_slot(0,"normal")
	var b := add_slot(1,"normal")
	var host := ElfContext.new()
	host.population = pop
	host.service = w.content523
	var prior: Object = w.content523.world
	var prior_state: Dictionary = w.content523.state.duplicate(true)
	w.content523.world = host
	w.content523.state.elf.wins = 0
	w.content523.state.elf.run = {"land":51122,"grade":2,"target":0,"kills":0}
	w.content523._elf_tick(host.orim_current_land())
	kill_slot(a)
	pop._process_step(1.5)
	w.content523._elf_tick(host.orim_current_land())
	check(a.monster == null and a.remaining > 50.0 and not pop.pending_spawn_ids.has(0),"active Elf disallows fast refill")
	kill_slot(b)
	w.content523._elf_tick(host.orim_current_land())
	check(int(host.saved.get("elf",{}).get("wins",0)) == 1 and w.content523.elf_run().is_empty(),"separate kills register one persisted win")
	check(not pop._active_elf_clear(),"same land with completed run unprotected")
	w.content523.state.elf.run = {"land":51132,"grade":3,"target":0,"kills":0}
	check(not pop._active_elf_clear(),"run elsewhere does not affect this land")
	w.content523.world = prior
	w.content523.state = prior_state
	host.service = null

func run() -> void:
	w = load("res://Main.tscn").instantiate()
	root.add_child(w)
	check(QA.enter_game(w),"Main entry")
	# With the original pack Main opens the 523 field deferred after entry; a
	# fixture field swapped in first made that open fail and print
	# CURRENT523_SESSION_OPEN_FAILED ("복귀할 지도와 캐릭터를 확인하지 못했습니다",
	# which the core runner counts as a failure). Let it finish, then close the
	# session so the fixture is the only field, as ai_users_test does.
	await QA.wait_for_aden_source(self, w)
	if w.current523_aden_play_active: w.close_current523_aden_play(false)
	w.set_process(false)
	w.player.set_physics_process(false)
	w.player.set_auto_enabled(false)
	w.save_timer = -100000
	var old_field := w.field_map
	var old_population := w.field_population
	old_population.set_process(false)
	var land := TestLand.new()
	land.origin = w.player.global_position
	land.prepare("hunt_test",w.player.global_position)
	pop = FieldPopulation.new()
	w.add_child(pop)
	pop.world = w
	pop.field = land
	pop._fill_remaining = 10
	pop.set_process(false)
	w.field_population = pop
	w.field_map = land
	w.level = 50
	w.experience = 0
	w.exp_need = 10000000
	compare("melee",false,false)
	compare("ranged",false,false)
	compare("melee",true,false)
	compare("ranged",false,true)
	respawns()
	if pop.field == null: reentry_and_boss()
	elf_clear()
	w.process_mode = Node.PROCESS_MODE_DISABLED
	w._clear_drops()
	for width: int in [1,4]:
		var initial_ain := w.ain_service.export_state().duplicate(true)
		w.ground_loot = preload("res://tests/support/burst_ground_reference.gd").new()
		w.ground_loot.configure(w)
		var before := await field_series(width,false)
		w.ain_service.import_state(initial_ain)
		w.ground_loot = TwilightGroundLootManager.new()
		w.ground_loot.configure(w)
		var after := await field_series(width,true)
		check(before.size()==20 and before==after,"field rewards and RNG across two visits")
	# Exercise the actual death/loot/reentry path at each projected size.
	for side: int in [20,30]:
		var input: Dictionary={"ID":1,"StartX":0,"StartY":0,"EndX":side-1,"EndY":19,"Name":"폭젠"}
		var extra: int=preload("res://scripts/maps/current523_source_spawns.gd").hotspot_bonus(4,input,Rect2i(0,0,side,20),false,2,1,{})
		var series: Array=await field_series(1+extra,true)
		check(extra==(4 if side==20 else 5) and series.size()==20,"repeat kills for the augmented cluster")
	w.field_map = old_field
	w.field_population = old_population
	print("HUNT_BALANCE_RESULT ",JSON.stringify({"failures":failures,"checks":checks,"observed":evidence}))
	w.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

# Use the live field slot admission, damage signal, death queue and re-entry.
# Fixed simulation deltas for the one-second wait, measured wall times for
# the death-to-next-frame interval and for the independent spawn work.
func sample(times: Array) -> Array:
	var ordered := times.duplicate()
	ordered.sort()
	return [ordered.size(),ordered[ceili(ordered.size()*0.95)-1],ordered.back(),
		ordered.filter(func(t: int) -> bool: return t > 16000).size(),
		ordered.filter(func(t: int) -> bool: return t > 50000).size()]

const DROP_RATES = preload("res://scripts/loot/hunt_drop_rates523.gd")

func field_series(width: int, after: bool) -> Array:
	w.rng.seed = 221000 + width
	w._hunt_diamond_rng.seed = 341000 + width
	var results: Array = []
	var intervals: Array = []
	var deaths: Array = []
	var spawns: Array = []
	for visit: int in 2:
		pop.configure(w,null)
		w._clear_monsters()
		var land := TestLand.new()
		land.origin = w.player.global_position
		var map_id := "hunt_field_%d" % visit
		land.prepare(map_id,land.origin)
		pop.field = land
		w.field_map = land
		w.ground_loot.activate(map_id)
		pop.records["hunt_test"] = record("melee")
		for i: int in width: add_slot(i,"normal")
		for cycle: int in 10:
			var live: Array[TwilightMonster] = []
			for slot: Dictionary in pop.slots:
				if is_instance_valid(slot.monster): live.append(slot.monster)
			if live.size() != width:
				check(false,"field actors %d/%d, cycle %d"%[live.size(),width,cycle])
				return results
			var gold: int = w.gold
			var xp: int = w.experience
			# What the 다이아 stream gives these kills: a pile for some of them.
			var dice := RandomNumberGenerator.new()
			dice.state = w._hunt_diamond_rng.state
			var due: Array = range(width).map(func(_i: int) -> int: return DROP_RATES.diamonds(dice)).filter(func(amount: int) -> bool: return amount > 0)
			var started := Time.get_ticks_usec()
			for actor: TwilightMonster in live: actor.take_damage(99999)
			deaths.append(Time.get_ticks_usec()-started)
			await process_frame
			intervals.append(Time.get_ticks_usec()-started)
			var amounts: Array = []
			for row: Dictionary in w.ground_loot.records.values(): amounts.append([row.item_name,row.quantity,row.position])
			check(w.gold>gold and w.experience>xp and amounts.map(func(row: Array) -> int: return int(row[1]))==due and w.ground_loot.views.size()==due.size() and w._hunt_diamond_rng.state==dice.state,"live field rewards: %s, due %s" % [amounts.size(),due])
			results.append([w.rng.state,w._hunt_diamond_rng.state,w.gold-gold,w.experience-xp,amounts])
			w._clear_drops()
			for actor: TwilightMonster in live: check(pop.recycle(actor),"pooled field life")
			pop._process_step(0.999)
			check(pop.pending_spawn_ids.size()==width and pop.slots.all(func(s: Dictionary) -> bool:return s.monster==null),"no early replacement")
			started = Time.get_ticks_usec()
			pop._process_step(0.001)
			for tick: int in 4:
				if pop.pending_spawn_ids.is_empty(): break
				pop._process_step(1.0/60.0)
			spawns.append(Time.get_ticks_usec()-started)
			check(pop.pending_spawn_ids.is_empty() and pop.slots.size()==width and pop.slots.all(func(s: Dictionary) -> bool:return is_instance_valid(s.monster)),"exactly one per slot after drain")
	print("DROP_IDLE_BENCH ",JSON.stringify({"field":width,"after":after,"damage":sample(deaths),"frame":sample(intervals),"spawn":sample(spawns)}))
	return results
