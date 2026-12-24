extends SceneTree
## User decision 2026-12-24: a boss whom the player and AI users strike together
## turns by the original NpcAttack.ChangeTarget of the attack it made, read as a
## percentage (추정), to another one who struck it in the last 10 s and whom it
## can reach. 0 leaves everything as it was.
## Fixture part (always): the decision itself with one, two and three attackers,
## and after death, distance, safe ground and time. Main part (original pack): a
## boss of 오만의 탑 fights the player and an AI user with its own rows; one whose
## rows are all 0 stays with the AI user.
const FOES=preload("res://scripts/monsters/boss_foes.gd")
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const MONSTER=preload("res://scenes/Monster.tscn")
var world: Node
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

class Field extends RefCounted:
	var data: Dictionary={}
	var safe: Array[Vector2]=[]
	var walls: bool=false
	func is_safe(p: Vector2) -> bool:return safe.any(func(q: Vector2) -> bool:return q.distance_to(p)<30.0)
	func line_clear(_a: Vector2,_b: Vector2) -> bool:return not walls
class Host extends Node2D:
	var field_map: Object=Field.new()
	var hp: int=100
	var unseen: bool=false
	func is_player_concealed() -> bool:return unseen
	func find_world_path(_a: Vector2,_b: Vector2) -> PackedVector2Array:return PackedVector2Array()
	func _has_line_of_sight_world(_a: Vector2,_b: Vector2) -> bool:return not field_map.walls
class User extends Node2D:
	var dead: bool=false
	var struck: int=0
	func receive_monster_hit(_boss: Node) -> void:struck+=1

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("BOSS_CHANGE_TARGET_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	fixture()
	await process_frame
	var installed: bool=PROFILE.pack_configured()
	if installed: await play()
	print("BOSS_CHANGE_TARGET_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},installed,"bosses between the player and an AI user on actual Main")))
	quit(0 if failures.is_empty() else 1)

var host: Host
var boss: TwilightMonster
var one: User
var two: User

func fresh(boss_mark: bool=true) -> void:
	if is_instance_valid(host): host.free()
	host=Host.new()
	root.add_child(host)
	boss=MONSTER.instantiate()
	host.add_child(boss)
	boss.set_physics_process(false)
	boss.world_controller=host
	boss.field_boss_presentation=boss_mark
	var player: Node2D=load("res://scenes/Player.tscn").instantiate()
	player.process_mode=Node.PROCESS_MODE_DISABLED
	host.add_child(player)
	player.global_position=Vector2(300,0)
	boss.target_player=player
	one=User.new(); two=User.new()
	host.add_child(one); host.add_child(two)
	one.global_position=Vector2(0,300); two.global_position=Vector2(-300,0)

func foes() -> FOES: return boss._boss_foes
## One attack of the boss on whom it fights now, and the moment after it.
func attack(change: int) -> void:
	foes().attacked(boss.ai_user_foe,change)
	foes().tick(boss,0.03)

func fixture() -> void:
	FOES.rng.seed=523
	fresh(false)
	boss.struck_by_ai_user(one)
	check(boss.ai_user_foe==one and foes()==null,"an ordinary monster answers an AI user at once, without a tally")
	fresh()
	boss.struck_by_ai_user(one)
	boss._note_boss_hit(null)
	check(boss.ai_user_foe==one,"a boss answers the AI user who struck it; the player's hit alone changes nothing")
	for _i: int in 200: attack(0)
	check(boss.ai_user_foe==one,"with 0 it never turns by itself")
	boss.struck_by_ai_user(two)
	check(boss.ai_user_foe==two,"with 0 the last AI user to strike is answered, as before")
	fresh()
	boss.struck_by_ai_user(one); boss._note_boss_hit(null)
	attack(100)
	check(boss.ai_user_foe==null and foes().held==FOES.PLAYER,"with 100 it turns to the player")
	boss.struck_by_ai_user(one)
	check(boss.ai_user_foe==null,"and the next hit of the AI user does not draw it back")
	attack(100)
	check(boss.ai_user_foe==one,"the next attack turns it back")
	var turns: int=0
	for _i: int in 1000:
		boss.struck_by_ai_user(one); boss._note_boss_hit(null)
		foes().clock=0.0; foes().hits[0]=0.0; foes().hits[one.get_instance_id()]=0.0
		var before: Node=boss.ai_user_foe
		attack(30)
		turns+=int(boss.ai_user_foe!=before)
	evidence["thirty"]=turns
	check(turns>240 and turns<360,"30 turns it after about 30 of 100 attacks: %d of 1000"%turns)
	# Decided after the attack, not in it.
	fresh()
	boss.struck_by_ai_user(one); boss._note_boss_hit(null)
	foes().attacked(one,100)
	boss.motion.active=true
	foes().tick(boss,0.03)
	check(boss.ai_user_foe==one,"it does not turn before the attack ended")
	boss.motion.active=false
	foes().tick(boss,0.03)
	check(boss.ai_user_foe==null,"but right after it")
	# Only the player, only an AI user.
	fresh()
	boss._note_boss_hit(null)
	attack(100)
	check(boss.ai_user_foe==null and foes().held==FOES.NOBODY,"with the player alone there is nobody to turn to")
	fresh()
	boss.struck_by_ai_user(one)
	attack(100)
	check(boss.ai_user_foe==one,"nor with one AI user alone")
	# Several AI users.
	fresh()
	var seen: Dictionary={}
	for _i: int in 120:
		boss.struck_by_ai_user(one); boss.struck_by_ai_user(two); boss._note_boss_hit(null)
		attack(100)
		seen[boss.ai_user_foe]=true
	check(seen.size()==3,"with two AI users it turns to each of the three")
	# Who cannot be turned to.
	for why: String in ["dead","far","safe","late","walled"]:
		fresh()
		boss._note_boss_hit(null)
		boss.struck_by_ai_user(one)
		boss.ai_user_foe=null
		match why:
			"dead": one.dead=true
			"far": one.global_position=Vector2(0,1000)
			"safe": host.field_map.safe.append(one.global_position)
			"late": foes().hits[one.get_instance_id()]=-11.0
			"walled": host.field_map.walls=true
		attack(100)
		check(boss.ai_user_foe==null,"an AI user who is %s is not turned to"%why)
	for why: String in ["dead","far","safe","late","walled","hidden"]:
		fresh()
		boss._note_boss_hit(null)
		boss.struck_by_ai_user(one)
		match why:
			"dead": host.hp=0
			"far": boss.target_player.global_position=Vector2(1500,0)
			"safe": host.field_map.safe.append(boss.target_player.global_position)
			"late": foes().hits[FOES.PLAYER]=-11.0
			"walled": host.field_map.walls=true
			"hidden": host.unseen=true
		attack(100)
		check(boss.ai_user_foe==one,"a player who is %s is not turned to"%why)
	# The chosen one drops out.
	fresh()
	boss.struck_by_ai_user(one); boss._note_boss_hit(null)
	attack(100)
	host.field_map.safe.append(boss.target_player.global_position)
	foes().tick(boss,0.03)
	check(boss.ai_user_foe==one and foes().held==FOES.NOBODY,"a chosen player who reached safe ground leaves the boss to the AI user")
	fresh()
	boss.struck_by_ai_user(one); boss._note_boss_hit(null)
	attack(100)
	boss.struck_by_ai_user(one)
	for _i: int in 40:
		boss.struck_by_ai_user(one)
		foes().tick(boss,0.3)
	check(boss.ai_user_foe==one,"nor does it stay with a player who stopped striking 10 s ago")
	fresh()
	boss._note_boss_hit(null); boss.struck_by_ai_user(one); boss.ai_user_foe=null
	attack(100)
	check(boss.ai_user_foe==one,"an AI user is chosen")
	one.free()
	foes().tick(boss,0.03)
	check(not is_instance_valid(boss.ai_user_foe) and foes().held==FOES.NOBODY,"an AI user who is gone leaves the boss to the player")
	boss._forget_routes()
	host.free()

func enter(land: int) -> bool:
	for territory: Dictionary in DEF.related("Territories","LandID",land):
		if DEF.related("NpcSpawnPackTerritory","TerritoriesID",int(territory.ID)).is_empty(): continue
		var entered: Dictionary=await world.content523_enter_land_loading(land,[int(territory.StartX),int(territory.StartY),int(territory.EndX),int(territory.EndY)],world.DUNGEON523_ENTRY_WAIVE+world.MAP523_ARRIVAL_WAIVE,{"gold":world.gold})
		if entered.get("ok",false): return true
	return false

func bring(npc: int) -> TwilightMonster:
	var population: Node=world.field_population
	var field: Object=world.field_map
	for slot: Dictionary in population.slots:
		if str(slot.region.get("mode","normal"))!="boss" or not str(slot.region.source_m_key).contains(":npc:%d:"%npc): continue
		var landing: Dictionary=field.nearest_clear_point(field.coordinates.to_world(Vector2((slot.region.source_rect as Rect2i).get_center())),32,func(p: Vector2) -> bool:return not field.is_safe(p))
		if not landing.get("ok",false) or not await world.prepare_map_point(landing.position): return null
		world.player.global_position=landing.position
		world.player.camera.reset_smoothing()
		world.refresh_map_after_jump()
		for _i: int in 20: await physics_frame
		population.boss_director.state_for(str(field.data.map_id),slot.region).ready_at=0.0
		var until: int=Time.get_ticks_msec()+30000
		while not is_instance_valid(slot.monster) and not slot.has("patch523_spawn_hold") and Time.get_ticks_msec()<until:
			slot.remaining=0.0
			population._spawn_slot(slot)
			await process_frame
		return slot.monster
	return null

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"기사"),"actual Main starts"): return
	await QA.wait_for_aden_source(self,world)
	world.level=99
	for row: Array in [[22882,53703,true],[283,18582,false]]:
		if not check(await enter(row[0]),"Land %d entered"%row[0]): continue
		for _i: int in 20: await process_frame
		var fighter: TwilightMonster=await bring(row[1])
		if not check(is_instance_valid(fighter) and fighter.shows_boss_marker(),"boss %d stands on its floor"%row[1]): continue
		await duel(fighter,row[1],row[2])
	world.queue_free()
	await process_frame

## Two minutes between the player and an AI user, both beside the boss.
func duel(fighter: TwilightMonster,npc: int,turns: bool) -> void:
	world.set_process(false)
	world.field_population.set_process(false)
	world.ai_users.clear_actors()
	for other: Node in world.monsters_root.get_children():
		if other!=fighter: other.queue_free()
	var sides: Array[Vector2]=[]
	for i: int in 16:
		var p: Vector2=fighter.global_position+Vector2.RIGHT.rotated(TAU*float(i)/16.0)*50.0
		if world.field_map.walkable(p) and world.field_map.line_clear(fighter.global_position,p): sides.append(p)
	if not check(sides.size()>=2,"room beside boss %d"%npc): return
	world.player.global_position=sides[0]
	var user:=User.new()
	world.add_child(user)
	user.global_position=sides[sides.size()/2]
	Engine.physics_ticks_per_second=240
	Engine.max_physics_steps_per_frame=64
	Engine.time_scale=4.0
	FOES.rng.seed=1224
	var changes: int=0
	var on_player: int=0
	var sequence: int=fighter.motion.sequence
	var still: float=0.0
	var longest: float=0.0
	var last: Node=null
	fighter.struck_by_ai_user(user)
	for i: int in 180*60:
		if i%20==0:
			fighter.struck_by_ai_user(user)
			fighter.take_damage(1)
			fighter.hp=fighter.max_hp
			world.hp=100000
		world.patch523_npc_spells.tick(1.0/60.0)
		await physics_frame
		if fighter.motion.sequence!=sequence:
			sequence=fighter.motion.sequence
			on_player+=int(fighter.ai_user_foe==null)
			longest=maxf(longest,still)
			still=0.0
		else: still+=1.0/60.0
		if fighter.ai_user_foe!=last: changes+=1; last=fighter.ai_user_foe
	Engine.time_scale=1.0
	Engine.physics_ticks_per_second=60
	evidence[str(npc)]={"changes":changes,"on_player":on_player,"on_user":user.struck,"longest_wait":snappedf(longest,0.1)}
	if turns: check(changes>=3 and on_player>0 and user.struck>0,"boss %d fights both: %s"%[npc,evidence[str(npc)]])
	else: check(on_player==0 and user.struck>10,"boss %d, all rows 0, stays with the AI user: %s"%[npc,evidence[str(npc)]])
	check(longest<8.0,"boss %d never stops striking: %.1f s"%[npc,longest])
	user.free()
	world.set_process(true)
