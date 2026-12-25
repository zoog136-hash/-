extends "res://tests/original_second_form_main_test.gd"
## Measured 2026-12-24: after about ten far moves on Aden no monster and no boss
## came any more. The actors left behind were never taken back (the check read a
## countdown its own frame had already started again) and filled MAX_ACTIVE.
## Fixture part (always): the real population steps over many far places, a boss
## keeps its HP, summons leave with it, and standing still takes nobody back.
## Main part (original pack): the same on Aden, by teleport, by the original
## travel jump and on foot, with the time of the frames that take actors back.
const AUTO_SECONDS: float=60.0
const STAND_SECONDS: float=60.0

class Pop extends OriginalSourcePopulation:
	var made: int=0
	var scene: PackedScene=preload("res://scenes/Monster.tscn")
	func _ready() -> void:
		pool_root=Node2D.new()
		add_child(pool_root)
	func _zone_active(region: Dictionary) -> bool:
		return (region.at as Vector2).distance_to(world.player.global_position)<float(region.get("reach",1500.0))
	func _park_keys(region: Dictionary) -> Array:return [region.id]
	func _near_park_key() -> Variant:
		for slot: Dictionary in slots:
			if _parked.has(int(slot.slot_id)) and _zone_active(slot.region):return slot.region.id
		return null
	func _update_activity(_monster: TwilightMonster) -> void:pass
	func _entry_work_step() -> void:pass
	## Paced by the real clock; this fixture steps faster than that.
	func _take_build_token(_slot: Dictionary) -> bool:return true
	func _spawn_slot_measured(slot: Dictionary) -> void:
		var region: Dictionary=slot.region
		if is_instance_valid(slot.monster) or not _zone_active(region):return
		var boss: bool=region.mode=="boss"
		if boss and not boss_director.can_spawn("m",region):return
		var monster: TwilightMonster=available.pop_back() if not available.is_empty() else scene.instantiate()
		if monster.get_parent()!=null:monster.reparent(world.monsters_root,false)
		else:world.monsters_root.add_child(monster)
		monster.set_physics_process(false)
		monster.dead=false
		monster.max_hp=1000;monster.hp=1000
		monster.global_position=region.at
		if boss:
			var state: Dictionary=boss_director.state_for("m",region)
			if int(state.hp)>0:monster.hp=int(state.hp)
			if state.position.size()==2:monster.global_position=Vector2(state.position[0],state.position[1])
			boss_director.capture("m",region,monster)
		monster.set_meta("field_slot",int(slot.slot_id))
		monster.set_meta("population_generation",generation)
		slot.monster=monster
		slot.has_spawned=true
		made+=1
class PlainWorld extends Node2D:
	var player: Node2D
	var monsters_root: Node2D
	var selected_monster: Node
	var auto_target: Node
	var rng:=RandomNumberGenerator.new()

func run() -> void:
	await fixture()
	var installed: bool=PROFILE.pack_configured()
	if installed:await play()
	else:check(not "--far-monsters" in OS.get_cmdline_user_args(),"the original pack is required")
	print("FAR_MONSTERS_RETURN_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"evidence":evidence},installed,"far moves on actual Main")))
	quit(0 if failures.is_empty() else 1)

func fixture() -> void:
	var stage:=PlainWorld.new()
	root.add_child(stage)
	stage.player=Node2D.new();stage.add_child(stage.player)
	stage.monsters_root=Node2D.new();stage.add_child(stage.monsters_root)
	var population:=Pop.new()
	stage.add_child(population)
	population.set_process(false)
	population.world=stage
	population.field=PlayableField.new()
	population.field.data={"map_id":"m"}
	var slots: Array[Dictionary]=[]
	for place: int in 14:
		for i: int in 12:
			var boss: bool=i==0
			slots.append({"slot_id":slots.size(),"index":0,"monster":null,"remaining":0.0,"region":{"id":"%d-%d"%[place,i],"boss_id":"b%d"%place,"mode":"boss" if boss else "normal","respawn_time":60,"at":Vector2(place*5000+i*20,0)}})
	population.slots=slots
	var step: Callable=func(seconds: float) -> void:
		for _i: int in int(seconds*60.0):population._process(1.0/60.0)
	population._fill_remaining=1000000.0
	var least: int=1000
	var most: int=0
	for place: int in 14:
		stage.player.global_position=Vector2(place*5000,0)
		step.call(20.0) # One sweep spends a few milliseconds on ordinary places.
		await process_frame
		var near: int=slots.slice(place*12,place*12+12).filter(func(slot: Dictionary) -> bool:return is_instance_valid(slot.monster)).size()
		least=mini(least,near)
		most=maxi(most,stage.monsters_root.get_child_count())
	check(least==12,"every one of 14 far places fills with its monsters and its boss: %d of 12"%least)
	check(most<=24,"only the place the player is at stays occupied: %d"%most)
	# The first boss, hurt, is left behind and met again.
	stage.player.global_position=Vector2.ZERO
	step.call(3.0)
	var boss: TwilightMonster=slots[0].monster
	if check(is_instance_valid(boss),"the first boss stands there again"):
		boss.hp=321
		boss.global_position=Vector2(60,40)
		var servant: TwilightMonster=population.scene.instantiate()
		stage.monsters_root.add_child(servant)
		servant.set_physics_process(false)
		population.summons.append({"owner":boss.get_instance_id(),"monster":servant})
		var common: TwilightMonster=slots[1].monster
		stage.selected_monster=boss
		stage.auto_target=common
		var deaths: Array=[]
		boss.died.connect(func(_m: Variant) -> void:deaths.append(1))
		stage.player.global_position=Vector2(20000,0)
		step.call(3.0)
		await process_frame
		check(slots[0].monster==null and not is_instance_valid(boss) and deaths.is_empty(),"the boss is taken back without a death")
		check(slots[1].has_spawned==false,"an ordinary place left behind waits for a first body, not for a respawn out of view")
		check(not is_instance_valid(servant) and population.summons.is_empty(),"what it called leaves with it")
		check(stage.selected_monster==null and stage.auto_target==null,"neither stays a target")
		check(not is_instance_valid(common) and population.available.is_empty(),"nobody can go on striking a body that waits for its next life")
		check(str(population.boss_director.state_for("m",slots[0].region).phase)=="alive","its life goes on")
		stage.player.global_position=Vector2.ZERO
		step.call(3.0)
		var again: Variant=slots[0].monster
		check(is_instance_valid(again) and again.hp==321 and again.global_position==Vector2(60,40),"it returns with its HP and place: %s"%[again.hp if is_instance_valid(again) else "none"])
		# Its saved place is far, its area still reaches the player: kept, not rebuilt.
		slots[0].region.reach=4000.0
		stage.player.global_position=Vector2(2500,0)
		step.call(2.0)
		var made: int=population.made
		step.call(60.0)
		check(population.made==made and slots[0].monster==again,"a far boss whose area reaches the player is not built again and again: %d"%(population.made-made))
	stage.player.global_position=Vector2(10000,0)
	step.call(20.0)
	var before: int=population.made
	step.call(60.0)
	check(population.made==before,"a minute on one spot takes nobody back: %d"%(population.made-before))
	stage.queue_free()
	await process_frame

## Actors taken back so far: gone from their slot without having been beaten.
var _held: Dictionary={}
var _taken: int=0
var _beaten: int=0
var _walked: float=0.0
func watch() -> void:
	for id: int in _held:
		if not is_instance_valid(_held[id][0]) and not _held[id][1]:_taken+=1
	var now: Dictionary={}
	for slot: Dictionary in world.field_population._wake_list():
		if is_instance_valid(slot.monster):now[slot.monster.get_instance_id()]=[slot.monster,slot.monster.dead]
	_held=now

func _on_beaten(_monster: TwilightMonster) -> void:_beaten+=1

func near_count() -> int:
	return world.field_population.slots.filter(func(slot: Dictionary) -> bool:return is_instance_valid(slot.monster) and not slot.monster.dead and slot.monster.global_position.distance_to(world.player.global_position)<=1800.0).size()

func wait(seconds: float) -> void:
	var until: int=Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec()<until:
		var at: Vector2=world.player.global_position
		await process_frame
		_walked+=world.player.global_position.distance_to(at)
		watch()

## Before every physics step of the whole run, jumps and other waits included:
## thirty monsters beat a standing player between two rendered frames.
func keep_alive() -> void:
	if is_instance_valid(world):world.hp=1000000

func ground(slot: Dictionary) -> Vector2:
	var field: Object=world.field_map
	var landing: Dictionary=field.nearest_clear_point(field.coordinates.to_world(Vector2((slot.region.source_rect as Rect2i).get_center())),32,func(p: Vector2) -> bool:return not field.is_safe(p))
	return landing.position if landing.get("ok",false) else Vector2.INF

func jump(point: Vector2) -> bool:
	if not await world.prepare_map_point(point):return false
	world.player.global_position=point
	world.player.clear_click_path()
	world.refresh_map_after_jump()
	return true

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"기사"),"actual Main starts"):return
	await QA.wait_for_aden_source(self,world)
	world.level=99
	# An AI user may beat the hurt boss while it is measured; then it is rightly
	# gone for its hours.
	world.ui_preferences["ai_users_enabled"]=false
	world.ai_users.clear_actors()
	physics_frame.connect(keep_alive)
	process_frame.connect(keep_alive)
	var population: Node=world.field_population
	var rows: Dictionary=boss_rows()
	var order: Array=rows.keys()
	order.sort()
	var visited: Array=[]
	var empty: Array=[]
	var crowd: Array=[]
	var bosses: int=0
	for npc: int in order:
		if visited.size()>=14:break
		var at: Vector2=ground(rows[npc])
		if not at.is_finite() or not await jump(at):continue
		await wait(4.0)
		# A boss place with few others can take some seconds to fill.
		var until: int=Time.get_ticks_msec()+20000
		while Time.get_ticks_msec()<until and (near_count()==0 or not is_instance_valid(rows[npc].monster)):await wait(0.5)
		visited.append([npc,at])
		var near: int=near_count()
		crowd.append([world.monsters_root.get_child_count(),near])
		if near==0:empty.append(npc)
		if is_instance_valid(rows[npc].monster):bosses+=1
	evidence.travel={"crowd":crowd,"bosses":bosses,"places":visited.size()}
	check(visited.size()>=12,"far places were visited: %d"%visited.size())
	check(empty.is_empty(),"monsters come at every place: none at %s"%[empty])
	check(crowd.all(func(row: Array) -> bool:return row[0]<population.MAX_ACTIVE) and crowd[-1][0]<=60,"the field does not fill up with the ones left behind: %s"%[crowd])
	check(bosses>=visited.size()*2/3,"their bosses come too: %d of %d"%[bosses,visited.size()])
	# A hurt boss is met again with the HP it had.
	for place: Array in visited:
		var slot: Dictionary=rows[place[0]]
		await jump(place[1])
		await wait(5.0)
		if not is_instance_valid(slot.monster):continue
		var hurt: int=maxi(1,slot.monster.max_hp/2)
		slot.monster.hp=hurt
		var far: Array=visited.filter(func(row: Array) -> bool:return (row[1] as Vector2).distance_to(place[1])>12000.0)
		if far.is_empty():continue
		await jump(far[0][1])
		await wait(3.0)
		check(not is_instance_valid(slot.monster),"%d is taken back"%place[0])
		# Its own recovery may change it once it stands there again.
		var saved: int=int(population.boss_director.state_for(str(world.field_map.data.map_id),slot.region).hp)
		await jump(place[1])
		var until: int=Time.get_ticks_msec()+15000
		while not is_instance_valid(slot.monster) and Time.get_ticks_msec()<until:await process_frame
		var hp: int=slot.monster.hp if is_instance_valid(slot.monster) else -1
		check(saved>0 and saved<=hurt+slot.monster.max_hp/20 and hp==saved if hp>=0 else false,"%d returns with the HP it had: %d, saved %d, hurt to %d"%[place[0],hp,saved,hurt])
		evidence.boss=[place[0],hurt,saved,hp]
		break
	check(evidence.has("boss"),"a boss was hurt, left and met again")
	# Standing still, then auto hunting: nobody is taken back over and over.
	var spot: Vector2=visited[1][1]
	await jump(spot)
	await wait(15.0)
	_taken=0
	await wait(STAND_SECONDS)
	evidence.standing=_taken
	check(_taken==0,"a minute on one spot takes nobody back: %d"%_taken)
	for item: Variant in world.catalog_db.get("아이템",[]):
		if item is Dictionary and str(item.get("slot",""))=="weapon" and not bool(item.get("source_test_item",false)) and world._normalized_weapon_type(str(item.get("type","")))=="한손검":
			world._equip_or_acquire_item(item)
			if world._current_weapon_type()=="한손검":break
	world.player.set_auto_enabled(true)
	_taken=0
	_beaten=0
	_walked=0.0
	# Its targets have 1 HP left: a boss would take the whole minute, and this is
	# about places that empty and fill again.
	var ends: int=Time.get_ticks_msec()+int(AUTO_SECONDS*1000)
	while Time.get_ticks_msec()<ends:
		var target: Variant=world.auto_target
		if is_instance_valid(target) and target is TwilightMonster and not target.dead:
			target.hp=1
			if not target.died.is_connected(_on_beaten):target.died.connect(_on_beaten)
		await wait(0.1)
	world.player.set_auto_enabled(false)
	evidence.auto_hunt={"beaten":_beaten,"taken":_taken,"walked":int(_walked),"near":near_count()}
	# Those it walks away from leave (about 20 in 1500 px), and no more than that.
	check(not world.death_recovery.blocked(),"the player is alive")
	check(_beaten>=5 and _taken<=10+_walked/50.0 and near_count()>0,"auto hunting does not build them again and again: %s"%[evidence.auto_hunt])
	# The time of one sweep that takes actors back.
	var costs: Array=[]
	for place: Array in visited.slice(0,8):
		await jump(place[1])
		await wait(5.0)
		var held: int=near_count()
		world.player.global_position=place[1]+Vector2(0,1000000)
		var started: int=Time.get_ticks_usec()
		population._release_far()
		costs.append([mini(held,population.RELEASES_PER_SWEEP),Time.get_ticks_usec()-started])
		world.player.global_position=place[1]
	evidence.release_usec=costs
	physics_frame.disconnect(keep_alive)
	process_frame.disconnect(keep_alive)
	world.queue_free()
	await process_frame
