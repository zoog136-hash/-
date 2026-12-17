extends "res://tests/multi_hit_skills523_main_test.gd"
## Isolated 523 install, real HUD quickslot release. Run with --source523-pack=<root>.
const URAKAN := "lmref_7960b239328179c9"
const BUFF := preload("res://scripts/resources/current523_buff_data.gd")

func run() -> void:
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
	check(world.mp == 200 - int(projected.mp),"one MP debit")
	check(uses == [slot], "one physical activation")
	if not check(metrics.hits == [1,1,1,1,0,0], "nearest four once, fifth and outside untouched"): return
	var plate = service._urakan
	if not check(plate.active,"active status plate"): return
	for i: int in 6:
		check(service.status.modifier(mobs[i],"lightning_mark") == (1.0 if i<4 else 0.0),"mark selection %d" % i)
		if i >= 4: check(not mobs[i].source_option_debuffs.has("skill:107823"),"unselected speed unchanged")
	var affected: TwilightMonster
	mobs[0].global_position += Vector2(400,0)
	await process_frame
	for n: int in 5:
		for mob: TwilightMonster in mobs: mob.advance_source_option_debuffs(1.0)
		service.status.tick(1.0)
		plate.tick(service,1.0)
		if n == 0: check(service.status.modifier(mobs[4],"lightning_mark") == 0.0,"no early second mark")
		if n == 1: check(service.status.modifier(mobs[4],"lightning_mark") == 1.0,"new live target receives 2s mark")
		for mob: TwilightMonster in mobs:
			if mob.source_option_debuffs.has("skill:107823") and not affected: affected = mob
			check(mob.damage_hit_count == (1 if mob in mobs.slice(0,4) else 0),"no repeat damage")
		check(service.status.modifier(mobs[5],"lightning_mark") == 0.0,"outside stays clean")
	plate.tick(service,0.81)
	check(not plate.active and str(world.rng.state)==metrics.rng,"plate ends without spending combat RNG")
	check(service.status.modifier(mobs[1],"lightning_mark")==1.0,"refresh never stacks")
	service.status.tick(10.99)
	check(service.status.modifier(mobs[0],"lightning_mark")==1.0,"leaver remains marked before expiry")
	service.status.tick(0.02)
	check(service.status.modifier(mobs[0],"lightning_mark")==0.0 and service.status.modifier(mobs[1],"lightning_mark")==1.0,"independent expiration")
	service.status.tick(4.0)
	check(service.status.modifier(mobs[1],"lightning_mark")==0.0,"refreshed mark ends")
	if check(is_instance_valid(affected),"seeded slow applied"):
		affected.prune_source_option_debuffs({})
		check(is_equal_approx(affected.source_523_speed_factor(),0.4),"real chase speed, independent of equipment pruning")
		var left: float = affected.source_option_debuffs["skill:107823"].remaining
		affected.advance_source_option_debuffs(left - 0.01)
		check(is_equal_approx(affected.source_523_speed_factor(),0.4),"slow live")
		affected.advance_source_option_debuffs(0.02)
		check(is_equal_approx(affected.source_523_speed_factor(),1.0),"speed restored")
	service.catalog.learned.erase(prerequisite)
	service.catalog.revision += 1
	var resolved: Dictionary = service.catalog.resolve(record)
	plate.start(service,resolved,[mobs[2]])
	check(service.status.modifier(mobs[2],"lightning_mark")==0.0,"required passive absent")
	plate.clear()
	_verify_rows()

func _verify_rows() -> void:
	var children: Array[int] = []
	for edge: Dictionary in SPELLS.describe(70091).bonuses:
		if edge.type.Name == "SpellClassID": children.append(int(edge.bonus.Value))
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
		check(buff.lifecycle.IsEraseOnTimeEnd and int(buff.conditions.MaxStackCount) == 0,"expiry and no stack count")
		if spell == 107823:
			check(values.BuffClassID == 70541 and values.SpellPlateInterval == 1000 and values.SpellHitProbabilityBase == 400000,"slow base and interval")
			var slow: Dictionary = buff.bonuses[0]
			check(slow.type.Name == "MoveSpeedDecrease" and slow.unit.Name == "Percentage" and int(slow.bonus.Value) == 600000,"movement only")
		else:
			check(values.BuffClassID == 70211 and values.RequiredSpellClassID == 70371 and values.SpellPlateInterval == 2000,"mark prerequisite and interval")
			check(int(row.TargetLimitCount) == 4 and buff.bonuses.is_empty(),"four marks without added damage")
