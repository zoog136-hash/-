extends "res://tests/multi_hit_skills523_main_test.gd"
## Isolated 523 install, real HUD quickslot release. Run with --source523-pack=<root>.
const URAKAN := "lmref_7960b239328179c9"
const BUFF := preload("res://scripts/resources/current523_buff_data.gd")

func run() -> void:
	if PRESENCE.absent(self,"URAKAN_RESULT","우라칸 (70091) on actual Main"): return
	snapshot_user("user://")
	root.size = Vector2i(2048,919)
	var base: String = ""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--source523-pack="): base = value.trim_prefix("--source523-pack=")
	if not base.is_empty():
		var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
		PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base)))
		HOST.refresh()
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000.0
	if check(QA.enter_game(world,"뇌신"), "뇌신 entry"):
		await QA.wait_for_aden_source(self,world)
		for i: int in 24: await process_frame
		world.set_process(false)
		world.player.set_physics_process(false)
		world.player.set_auto_enabled(false)
		world.field_population.set_process(false)
		for mob: Node in world.monsters_root.get_children(): mob.queue_free()
		await process_frame
		world.level = 90
		if check(_field(world), "unsafe combat tile"): await _exercise()
	world.queue_free()
	for i: int in 2: await process_frame
	restore_user("user://")
	print("URAKAN_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"metrics":metrics}))
	quit(0 if failures.is_empty() else 1)

func _field(w: Node) -> bool:
	var by_rect: Dictionary = {}
	for slot: Dictionary in w.field_population.slots:
		var region: Dictionary = slot.region
		if not region.get("source_rect") is Rect2i or str(region.get("mode","")) == "boss": continue
		var rect: Rect2i = region.source_rect
		if rect.get_area() > 6000: continue
		by_rect[rect] = int(by_rect.get(rect,0)) + 1
	var busiest: Rect2i
	for rect: Rect2i in by_rect:
		if int(by_rect[rect]) > int(by_rect.get(busiest,0)): busiest = rect
	var cell: Vector2i = busiest.get_center() - w.field_map.coordinates.origin
	for r: int in range(0, 12):
		for dx: int in range(-r, r + 1):
			for dy: int in [-r, r]:
				var p: Vector2 = w.field_map.cell_to_world(cell + Vector2i(dx, dy))
				if w.field_map.walkable(p) and w.field_map.point_clear(p, 4.0) and not w.field_map.is_safe(p):
					w.player.global_position = p; w.player.clear_click_path(); w.combat_generation += 1
					return true
	return false

func _tap(at: Vector2) -> void:
	for pressed: bool in [true,false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 7
		touch.position = root.get_final_transform() * at
		touch.pressed = pressed
		root.push_input(touch,false)

func _exercise() -> void:
	var service = world.original_skills
	var source = world.hud.original_main_ui_controller
	if not check(is_instance_valid(source) and source._quickslot_view.is_open(),"original HUD mounted"): return
	var record: Dictionary = service.catalog.record_for(URAKAN)
	if not check(not record.is_empty(),"owned skill definition"): return
	var prerequisite: String = service.catalog.source523.record_for_spell(70371)
	if not check(prerequisite != "","mark prerequisite bound"): return
	service.catalog.learned[URAKAN] = 1
	service.catalog.learned[prerequisite] = 1
	service.catalog.revision += 1
	world._rebuild_skill_record_index()
	var projected: Dictionary = service.catalog.resolve(record)
	var budget: Dictionary = {}
	for item: String in projected.items:
		var key: String = preload("res://scripts/skills/player_skills523.gd").inventory_keys(projected,item)[0]
		world.inventory[key] = 300
		budget[key] = 300 - int(projected.items[item])
	world.mp = 200
	world.hp = 2000
	if not check(service.ready(record,true), "skill ready: " + service.cost_reason(projected)): return
	var slot: int = world.hud.quickslot_index(0)
	world._on_quickslot_assignment_requested(slot,"skill",str(record.name))
	for i: int in 5: await process_frame
	var control: Control = source.quickslot_control(0)
	if not check(is_instance_valid(control),"slot visible"): return
	var point: Vector2 = control.get_global_transform_with_canvas() * (control.size * Vector2(0.5,0.42))
	var uses: Array[int] = []
	world.hud.quickslot_pressed.connect(func(index: int) -> void: uses.append(index))
	var mobs: Array[TwilightMonster] = []
	for i: int in 6:
		var mob := spawn(1000000000,Vector2(3+i*2 if i<5 else 165,0))
		mob.monster_level = world.level
		mob.magic_resistance = 0
		mob.stun_resistance = 0
		mob.armor_class = -114
		mobs.append(mob)
	# Wait for the field's position index before checking the actual sight gate.
	await process_frame
	var area := {"shape":"self_circle","radius":144.0,"targets":4}
	var before: Array = service.targets(area,null)
	if not check(before == mobs.slice(0,4),"four visible before touch, got %d" % before.size()): return
	world.rng.seed = 5
	var started := Time.get_ticks_usec()
	_tap(point)
	metrics.input_us = Time.get_ticks_usec()-started
	await process_frame
	metrics.frame_us = Time.get_ticks_usec()-started
	metrics.hits = mobs.map(func(t: TwilightMonster) -> int: return t.damage_hit_count)
	metrics.hp = mobs.map(func(t: TwilightMonster) -> int: return t.hp)
	metrics.rng = str(world.rng.state)
	metrics.mp = world.mp
	for item: String in budget:
		check(world.inventory[item] == budget[item], "one material debit")
	check(world.mp == 200 - world.STAT_EFFECTS523.skill_mp(world, projected),"one MP debit")
	check(uses == [slot], "one physical activation")
	if not check(metrics.hits == [1,1,1,1,0,0], "nearest four once, fifth and outside untouched"): return
	var plate = service._urakan
	if not check(plate.active,"active status plate"): return
	# 107203 is a SpellPlate too: 80 + 10d3 + weapon every 500 ms for 5800 ms
	# (tests/skill_effects523/engine_c.gd counts its hits). Set aside here, so
	# that the riders' own hits and rolls can be told apart.
	var damage_plates: Array = service.invokes._plates.filter(func(entry: Dictionary) -> bool: return int(entry.node.spell_id) == 107203)
	check(damage_plates.size() == 1 and damage_plates[0].node.plate.interval == 0.5 and damage_plates[0].node.plate.duration == 5.8,"107203 repeats every 0.5 s for 5.8 s")
	service.invokes._plates.clear()
	for i: int in 6:
		check(_count(mobs[i]) == (1.0 if i<4 else 0.0),"mark selection %d" % i)
		if i >= 4: check(not mobs[i].source_option_debuffs.has("skill:107823"),"unselected speed unchanged")
	check(service.status.modifier(mobs[1],"ac")==5,"first mark five percent")
	var affected: TwilightMonster
	var pulse_times: Array[int] = []
	mobs[0].global_position += Vector2(400,0)
	await process_frame
	for n: int in 5:
		for mob: TwilightMonster in mobs: mob.advance_source_option_debuffs(1.0)
		var start := Time.get_ticks_usec()
		service.tick(1.0)
		pulse_times.append(Time.get_ticks_usec()-start)
		if n == 1: check(_count(mobs[1])==2 and service.status.modifier(mobs[1],"ac")==11 and service.status.modifier(mobs[1],"dg")==-6,"shared second stack")
		if n == 2: check(str(world.rng.state)==metrics.rng,"status rolls leave combat RNG alone")
		if n == 3: check(_count(mobs[1])==0 and mobs[1].is_stunned() and service.status.modifier(mobs[1],"ac")==11 and service.status.modifier(mobs[1],"dg")==-9,"third mark triggers existing shock and clears")
		if n == 0: check(_count(mobs[4]) == 0.0,"no early second mark")
		if n == 1: check(_count(mobs[4]) == 1.0,"new live target receives 2s mark")
		for mob: TwilightMonster in mobs:
			if mob.source_option_debuffs.has("skill:107823") and not affected: affected = mob
			var expected := 1 if mob in mobs.slice(0,4) else 0
			if n >= 3 and mob in mobs.slice(1,4): expected += 1
			check(mob.damage_hit_count == expected,"only the existing third-stack payoff can add one hit")
		check(_count(mobs[5]) == 0.0,"outside stays clean")
	plate.tick(service,0.81)
	check(not plate.active,"plate ends after 5.8 seconds")
	metrics.tick_us = pulse_times
	metrics.after_plate = mobs.map(func(t: TwilightMonster) -> int: return t.damage_hit_count)
	check(_count(mobs[4])==2,"replacement took two marks")
	check(int(service.event_counts.get(prerequisite,0))==3,"three distinct Thunder Mark shocks")
	# The shock came one second ago and lasts the 2 s of 69561 (SpellDebuffMin/MaxDuration).
	check(service.status.modifier(mobs[1],"dg")==-9 and service.status.modifier(mobs[1],"ac")==11,"shock penalties last with the shock")
	service.tick(0.98)
	check(service.status.modifier(mobs[1],"dg")==-9,"shock penalties live just before 2 s")
	service.tick(0.04)
	check(service.status.modifier(mobs[1],"dg")==0 and service.status.modifier(mobs[1],"ac")==0,"shock penalties gone after 2 s")
	service.tick(9.97)
	check(_count(mobs[0])==1.0,"leaver remains marked before expiry")
	service.tick(0.02)
	check(_count(mobs[0])==0.0 and _count(mobs[4])==2,"independent expiration")
	service.tick(4.0)
	check(_count(mobs[4])==0 and service.status.modifier(mobs[4],"dg")==0.0,"refreshed mark ends")
	if check(is_instance_valid(affected),"seeded slow applied"):
		affected.prune_source_option_debuffs({})
		check(is_equal_approx(affected.source_523_speed_factor(),0.4),"real chase speed, independent of equipment pruning")
		var left: float = affected.source_option_debuffs["skill:107823"].remaining
		affected.advance_source_option_debuffs(left - 0.01)
		check(is_equal_approx(affected.source_523_speed_factor(),0.4),"slow live")
		affected.advance_source_option_debuffs(0.02)
		check(is_equal_approx(affected.source_523_speed_factor(),1.0),"speed restored")
	# Marks share the passive attack's existing owner and are life scoped.
	var passive: Dictionary = service.catalog.resolve(service.catalog.record_for(prerequisite))
	var resolved: Dictionary = service.catalog.resolve(record)
	service.apply_thunder_mark(passive,mobs[5])
	plate.start(service,resolved,[mobs[5]])
	check(_count(mobs[5])==2,"passive and plate meet on one counter")
	var prior := mobs[5].life_id
	mobs[5].setup({"name":"Reused","hp":100000,"ac":0},world.player,world,null)
	mobs[5].set_physics_process(false)
	service.tick(0.01)
	check(prior != mobs[5].life_id and _count(mobs[5])==0 and not mobs[5].source_option_debuffs.has("skill:107823"),"new life inherits neither effect")
	plate.clear()
	service.catalog.learned.erase(prerequisite)
	service.catalog.revision += 1
	plate.start(service,resolved,[mobs[2]])
	check(_count(mobs[2])==0.0,"required passive absent")
	plate.clear()
	_verify_rows()

func _count(mob: TwilightMonster) -> int:
	return int(world.original_skills.marks.get(mob.get_instance_id(),{}).get("count",0))

func _verify_rows() -> void:
	var children: Array[int] = []
	for edge: Dictionary in SPELLS.describe(70091).bonuses:
		if edge.type.Name == "SpellClassID": children.append(int(edge.bonus.Value))
	var counts: Array[int] = []
	for row: Dictionary in SOURCE_ROWS.related("BuffStack","BuffClassID",70211):
		var stage := int(row.StackCount)
		counts.append(stage)
		var effects := {}
		for link: Dictionary in SOURCE_ROWS.related("BuffStackBonus","BuffStackID",int(row.ID)):
			var d: Dictionary = preload("res://scripts/resources/current523_bonus_data.gd").describe(int(link.BonusID))
			effects[d.type.Name] = int(d.bonus.Value)
		check(not row.isAdditionalStack and effects.MeleeEvasion == -3 * stage and effects.ArmorClassDecreasePercent == (50000 if stage==1 else 100000),"non-additive mark penalties")
	counts.sort()
	check(counts==[1,2,3],"70211 three distinct overlap stages")
	check(children.has(107823) and children.has(107843) and children.has(107203),"70091 spell bundle")
	for spell: int in [107823,107843]:
		var source: Dictionary = SPELLS.describe(spell)
		var row: Dictionary = source.spell_class
		var values: Dictionary = {}
		for edge: Dictionary in source.bonuses:
			values[edge.type.Name] = int(edge.bonus.Value)
		check(int(row.TargetKindID) == 352 and int(row.TargetAreaRadius) == 3,"three tiles")
		check(values.SpellPlateDuration == 5800 and values.FollowCaster == 1,"timed caster plate")
		var seconds: int = 10 if spell == 107823 else 16
		check(values.SpellDebuffMinDuration == seconds and values.SpellDebuffMaxDuration == seconds,"fixed lifetime")
		var buff: Dictionary = BUFF.describe(values.BuffClassID)
		check(buff.lifecycle.IsEraseOnTimeEnd,"timed removal")
		if spell == 107823:
			check(values.BuffClassID == 70541 and values.SpellPlateInterval == 1000 and values.SpellHitProbabilityBase == 400000,"slow base and interval")
			var slow: Dictionary = buff.bonuses[0]
			check(slow.type.Name == "MoveSpeedDecrease" and slow.unit.Name == "Percentage" and int(slow.bonus.Value) == 600000,"movement only")
		else:
			check(values.BuffClassID == 70211 and values.RequiredSpellClassID == 70371 and values.SpellPlateInterval == 2000,"mark prerequisite and interval")
			check(int(row.TargetLimitCount) == 4 and buff.bonuses.is_empty() and values.NextSpellClassID == 70081,"mark links to its separate overlap check")
