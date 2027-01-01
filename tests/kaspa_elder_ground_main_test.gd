extends "res://tests/original_second_form_main_test.gd"
## User decision 2026-12-25: 장로밭 (Territories 763) and the spot of the field
## bosses 카스파 일당 (20131) lie inside the box of village 1711, so the safety
## rule kept all their monsters away. Exactly x 32896..32963, y 32743..32845 of
## Land 4 is hunting ground now; every other village cell stays safe.
## On actual Main with the original pack: the cells, no return or restart that
## leads into it, 카스파 일당 and the monsters of 장로밭 strike and are struck,
## the village beside it protects as before, and AUTO keeps going over its edge.
const RETURNS=preload("res://scripts/maps/current523_return_destination.gd")
const GROUND: Rect2i=Rect2i(32896,32743,68,103)
const VILLAGE: Rect2i=Rect2i(32811,32701,172,152)
const KASPA: Array=[710,711,712,713]
const ELDERS: Array=[267,268]
const AUTO_SECONDS: float=45.0
var field: Object

func run() -> void:
	var installed: bool=PROFILE.pack_configured()
	if installed:await play()
	else:check(not "--kaspa-ground" in OS.get_cmdline_user_args(),"the original pack is required")
	print("KASPA_ELDER_GROUND_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"evidence":evidence},installed,"카스파 일당 and 장로밭 on actual Main")))
	quit(0 if failures.is_empty() else 1)

func at(cell: Vector2i) -> Vector2:return field.coordinates.to_world(Vector2(cell))
func cell_of(point: Vector2) -> Vector2i:return field.coordinates.origin+field.world_to_cell(point)

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"기사"),"actual Main starts"):return
	await QA.wait_for_aden_source(self,world)
	field=world.field_map
	world.level=80
	# The HP this level really has: every level-up gives 45 (_check_level_up).
	world.max_hp+=45*79
	world.hp=world.max_hp
	# Their fights and hits are not the player's.
	world.ui_preferences[world.ai_users.SETTING_ENABLED]=false
	world.ai_users.clear_actors()
	cells()
	destinations()
	await fights()
	await beside()
	await auto_over_the_edge()
	await restart()
	world.queue_free()
	await process_frame

func cells() -> void:
	check(field._villages().size()==18 and VILLAGE in field._villages(),"the 18 original villages are read as before")
	var wrong: Array=[]
	var opened: int=0
	for y: int in range(VILLAGE.position.y-2,VILLAGE.end.y+2):
		for x: int in range(VILLAGE.position.x-2,VILLAGE.end.x+2):
			var cell:=Vector2i(x,y)
			var village: bool=field._villages().any(func(r: Rect2i) -> bool:return r.has_point(cell))
			var open: bool=GROUND.has_point(cell)
			if village and open:opened+=1
			if field.is_safe(at(cell))!=(village and not open):wrong.append(cell)
	check(wrong.is_empty(),"every cell in and around the village is safe unless it is the hunting ground: %d wrong %s"%[wrong.size(),wrong.slice(0,5)])
	check(opened==GROUND.get_area(),"the ground lies wholly in the village box: %d cells"%opened)
	check(field.region_at(at(Vector2i(32930,32800))).type=="neutral" and field.region_at(at(Vector2i(32890,32800))).type=="safe","the HUD names the ground no safe area, the village beside it one")

## A return scroll or death anywhere in the ground, and the start.
func destinations() -> void:
	var inside: Array=[]
	var names: Dictionary={}
	for item: int in [0,239]:
		for y: int in range(GROUND.position.y,GROUND.end.y,6):
			for x: int in range(GROUND.position.x,GROUND.end.x,6):
				var to: Dictionary=RETURNS.for_scroll(item,4,Vector2i(x,y))
				var spot:=Vector2i(int(to.location.X),int(to.location.Y))
				names[to.name]=true
				if GROUND.has_point(spot) or not field.is_safe(at(spot)):inside.append([item,x,y])
	var start: Dictionary=RETURNS.start_village().location
	check(inside.is_empty() and field.is_safe(at(Vector2i(int(start.X),int(start.Y)))),"no return, restart or start leads into the ground: %s"%[inside.slice(0,3)])
	evidence["returns_to"]=names.keys()

func npc_slots(npc: int) -> Array:
	return world.field_population.slots.filter(func(slot: Dictionary) -> bool:return int(str(slot.region.source_m_key).split(":")[2])==npc)

func fights() -> void:
	var rows: Dictionary=boss_rows()
	for npc: int in KASPA:
		if not check(rows.has(npc),"%d has a slot"%npc):continue
		var problem: String=await appears(rows[npc])
		if check(problem.is_empty(),"카스파 일당 %d appears: %s"%[npc,problem]):await fight(rows[npc].monster,npc)
	for npc: int in ELDERS:
		var slots: Array=npc_slots(npc).filter(func(slot: Dictionary) -> bool:return GROUND.encloses(slot.region.source_rect))
		if not check(not slots.is_empty(),"%d has a slot in 장로밭"%npc):continue
		await appears(slots[0])
		if check(is_instance_valid(slots[0].monster),"장로밭: %d appears"%npc):await fight(slots[0].monster,npc)

## It strikes the player beside it, and the player's attack reaches it. About a
## quarter of the swings hit, and these mages step back out of a sword's reach:
## the player keeps up with them.
func fight(monster: TwilightMonster,npc: int) -> void:
	check(GROUND.has_point(cell_of(monster.global_position)),"%d stands in the ground: %s"%[npc,cell_of(monster.global_position)])
	monster.max_hp=1000000;monster.hp=monster.max_hp
	world.player.global_position=monster.global_position+Vector2(24,0)
	world.refresh_map_after_jump()
	var lost: int=0
	var struck: int=0
	var until: int=Time.get_ticks_msec()+40000
	while Time.get_ticks_msec()<until and is_instance_valid(monster) and (lost==0 or struck==0):
		world.hp=world.max_hp
		await physics_frame
		await process_frame
		lost+=maxi(0,world.max_hp-int(world.hp))
		if not is_instance_valid(monster):break
		world.selected_monster=monster
		if not world._target_in_current_weapon_range(monster):world.player.global_position=field.nearest_clear_point(monster.global_position+Vector2(24,0),24).get("position",monster.global_position)
		world.player.attack_requested.emit()
		struck=monster.max_hp-monster.hp
	check(lost>0,"%d strikes the player: %d HP"%[npc,lost])
	check(struck>0,"the player strikes %d: %d HP"%[npc,struck])
	check(not world.death_recovery.blocked(),"the player lives beside %d"%npc)
	evidence["fight_%d"%npc]=[lost,struck]

## Two cells apart over the edge: struck in the ground, not in the village.
func beside() -> void:
	var monster: TwilightMonster=world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(monster)
	monster.setup({"name":"대상","hp":100,"atk":1,"speed":0,"drop":[]},world.player,world,null)
	monster.set_physics_process(false)
	for pair: Array in [[Vector2i(32895,32800),Vector2i(32896,32800)],[Vector2i(32964,32800),Vector2i(32963,32800)],[Vector2i(32930,32742),Vector2i(32930,32743)],[Vector2i(32930,32846),Vector2i(32930,32845)]]:
		var landed: Array=[0,0]
		for side: int in 2:
			world.player.global_position=at(pair[side])
			monster.global_position=at(pair[1])
			for _i: int in 40:
				world.hp=world.max_hp
				world._resolve_player_hit(monster,50,"melee")
				if int(world.hp)<world.max_hp:landed[side]+=1
		check(landed[0]==0 and landed[1]>0,"a hit over the edge at %s: village %d, ground %d of 40"%[pair[0],landed[0],landed[1]])
		check(not world.ai_users.pvp_allowed(at(pair[0]),at(pair[0])) and world.ai_users.pvp_allowed(at(pair[1]),at(pair[1])),"the village at %s refuses AI users' attacks, the ground does not"%pair[0])
	monster.queue_free()
	world.hp=world.max_hp
	await process_frame

## A spell holds the hunter: nobody attacks or walks then. 데스나이트 (714) of the
## field south of here stuns for its original 3 to 5 s (spell 1352, buff 482).
func controlled() -> bool:
	var spells: Object=world.patch523_npc_spells
	return spells.blocks("CannotAttack") or spells.blocks("CannotMove") or world.player.is_stunned() or world.player.is_held() or world.player.is_feared()

func standing() -> String:
	var target: Variant=world.auto_target
	var who: String="no target"
	if is_instance_valid(target):who="%d %s, %d px, in range %s, seen %s"%[target.source_m_npc_id,target.monster_name,roundi(target.global_position.distance_to(world.player.global_position)),world._target_in_current_weapon_range(target),world._sees_target(target)]
	return "%s; path %d/%d; spells %s"%[who,world.player.path_index,world.player.click_path.size(),world.patch523_npc_spells.player_buffs]

## AUTO from the village side and from just inside, over and over. Time under a
## spell that forbids attacks or steps is no standing still; it is measured apart.
func auto_over_the_edge() -> void:
	for from: Vector2i in [Vector2i(32888,32800),Vector2i(32899,32800),Vector2i(32930,32849)]:
		var landing: Dictionary=field.nearest_clear_point(at(from),24)
		if not check(landing.get("ok",false),"a place to stand near %s"%from):continue
		await world.prepare_map_point(landing.position)
		world.player.global_position=landing.position
		world.player.camera.reset_smoothing()
		world.refresh_map_after_jump()
		for _i: int in 120:
			world.hp=world.max_hp
			await process_frame
		world.player.set_auto_enabled(true)
		var began: int=Time.get_ticks_msec()
		var since: int=began
		var longest: int=0
		var place: Vector2=world.player.global_position
		var hits: int=world.player_attacks_landed
		var first: int=hits
		var crossed: int=0
		var was: bool=field.is_safe(place)
		var fought: int=0
		var before: int=began
		var spell: int=0
		var longest_spell: int=0
		var state: String=""
		while Time.get_ticks_msec()-began<int(AUTO_SECONDS*1000):
			world.hp=world.max_hp
			await process_frame
			var now: int=Time.get_ticks_msec()
			if controlled():
				since+=now-before
				spell+=now-before
			else:spell=0
			longest_spell=maxi(longest_spell,spell)
			before=now
			var here: Vector2=world.player.global_position
			if field.is_safe(here)!=was:
				was=not was
				crossed+=1
			if world.player_attacks_landed!=hits and GROUND.has_point(cell_of(here)):fought+=1
			if here.distance_to(place)>8.0 or world.player_attacks_landed!=hits:
				place=here;hits=world.player_attacks_landed;since=now
			if now-since>longest:
				longest=now-since
				if longest>=2000:state=standing()
		evidence["auto_%d_%d"%[from.x,from.y]]={"longest_still_ms":longest,"longest_spell_ms":longest_spell,"still":state,"attacks":hits-first,"in_ground":fought,"crossed":crossed,"at":str(cell_of(world.player.global_position))}
		check(world.player.auto_enabled and not world.death_recovery.blocked(),"AUTO stays on from %s"%from)
		check(longest<5000 and hits>first,"AUTO goes on from %s: still %d ms, %d attacks; %s"%[from,longest,hits-first,state])
		check(longest_spell<10000,"no spell holds the hunter for good from %s: %d ms; %s"%[from,longest_spell,standing()])
		world.player.set_auto_enabled(false)

## A real death in the ground wakes in a safe village.
func restart() -> void:
	world.player.global_position=field.nearest_clear_point(at(Vector2i(32930,32800)),24).position
	world.refresh_map_after_jump()
	world.hp=0
	world._respawn_player("시험")
	var result: Dictionary=await world.death_recovery.resurrect()
	check(result.get("ok",false),"revived: %s"%result.get("reason",""))
	field=world.field_map
	var here: Vector2i=cell_of(world.player.global_position)
	check(field.is_safe(world.player.global_position) and not GROUND.has_point(here),"a death in the ground wakes in a village: %s"%here)
	evidence["restart"]=str(here)
