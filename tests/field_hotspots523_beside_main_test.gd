extends SceneTree
## Actual Main: a hunting spot must not change what its surroundings do. At
## several distances from a spot the same field runs with the list on and off;
## after a clean start and again after every ordinary monster there died, as
## many ordinary monsters (and the same bosses) are back with the list as
## without it. Test-only: the player's HP is held up.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const HOTSPOTS=preload("res://scripts/maps/field_hotspots523.gd")
const SPAWNS=preload("res://scripts/maps/current523_source_spawns.gd")
## [Land, zone key, distances in cells along the screen from the spot's middle].
## The first list is the default run (CI has 15 minutes per check), --full the second.
const CORE_PLACES: Array=[[4,"petra_5",[0,35,60]],[4,"ancient_dragon",[0]],[22802,"spot_217558",[38]]]
const PLACES: Array=[[4,"petra_5",[0,10,20,35,50,60]],[4,"ancient_dragon",[0,35]],[22802,"spot_217558",[0,25,38]],[47964,"spot_202094",[0,35]]]
const FILL_SECONDS: float=7.0
const REFILL_SECONDS: float=5.0
var world: Node
var checks: int=0
var failures: Array[String]=[]
var evidence: Array=[]
var _warmed: String=""

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("FIELD_HOTSPOT_BESIDE_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var installed: bool=PROFILE.pack_configured()
	if installed: await play()
	else: check(not "--live-hotspots" in OS.get_cmdline_user_args(),"the original pack is required")
	print("FIELD_HOTSPOT_BESIDE_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},installed,"hunting spot surroundings on actual Main")))
	quit(0 if failures.is_empty() else 1)

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world);current_scene=world
	world.save_timer=-100000
	if check(QA.enter_game(world),"enter Main"):
		await QA.wait_for_aden_source(self,world)
		# A level-up re-reads the area's original entry conditions.
		world.level=95
		world.player.set_auto_enabled(false)
		world.player.set_physics_process(false)
		for place: Array in PLACES if "--full" in OS.get_cmdline_user_args() else CORE_PLACES: await around(place)
	HOTSPOTS.reload()
	world.queue_free();await process_frame

func zone_of(key: String) -> Dictionary:
	for zone: Dictionary in HOTSPOTS.document().zones:
		if zone.key==key: return zone
	return {}

func living(slot: Dictionary) -> bool:
	return is_instance_valid(slot.monster) and not slot.monster.dead

func play_for(seconds: float) -> int:
	var began: int=Time.get_ticks_msec()
	var frames: int=0
	while Time.get_ticks_msec()-began<seconds*1000.0:
		world.max_hp=99999999;world.hp=99999999
		OS.delay_usec(3000)
		await process_frame
		frames+=1
	return frames

func around(place: Array) -> void:
	var zone: Dictionary=zone_of(place[1])
	if not check(not zone.is_empty(),"listed "+str(place[1])): return
	var rect: Array=zone.territories[0].rect
	if int(world.field_map.data.get("source_land_id",-1))!=int(place[0]):
		var waive: Array=world.MAP523_ARRIVAL_WAIVE+world.DUNGEON523_ENTRY_WAIVE
		var moved: Dictionary=world.content523_enter_land(int(place[0]),[int(rect[0]),int(rect[1]),int(rect[0]+rect[2])-1,int(rect[1]+rect[3])-1],waive)
		if not check(moved.get("ok",false),"enter Land %d: %s"%[place[0],moved.get("reason","")]): return
		await play_for(0.5)
	var field: Object=world.field_map
	var middle: Vector2=field.coordinates.to_world(Vector2(rect[0]+rect[2]*0.5,rect[1]+rect[3]*0.5))
	for cells: int in place[2]:
		var landing: Dictionary={}
		# Along the screen a cell is 48 px wide (24 px down).
		for direction: Vector2 in [Vector2.RIGHT,Vector2.LEFT,Vector2.DOWN,Vector2.UP]:
			var point: Vector2=middle+Vector2(direction.x*48.0,direction.y*24.0)*float(cells)
			landing=field.nearest_clear_point(point,10,func(p: Vector2) -> bool:return not field.is_safe(p))
			if landing.get("ok",false) and await world.prepare_map_point(landing.position): break
			landing={}
		if landing.is_empty():
			evidence.append([place[1],cells,"no open floor"])
			check(cells>=50,"open floor %d cells from %s"%[cells,place[1]])
			continue
		await compare(place[1],cells,landing.position)

func start(on: bool,at: Vector2) -> void:
	if on: HOTSPOTS.reload()
	else: HOTSPOTS.use({})
	var pop: Node=world.field_population
	world._current523_aden_play_controller._clear_source_actors(world)
	SPAWNS.apply(world.field_map)
	pop.configure(world,world.field_map)
	world.player.clear_click_path()
	world.player.global_position=at
	world.player.camera.reset_smoothing()
	world.refresh_map_after_jump()

func compare(key: String,cells: int,at: Vector2) -> void:
	# The first round prepares the cold originals of this place for both sides.
	start(true,at)
	await play_for(13.0 if key!=_warmed else 5.0)
	_warmed=key
	var seen: Dictionary={}
	for on: bool in [false,true]:
		start(on,at)
		var pop: Node=world.field_population
		pop._fill_remaining=0.0
		var frames: int=await play_for(FILL_SECONDS)
		var others: Array=pop.slots.filter(func(slot: Dictionary) -> bool:return not slot.region.has("hotspot") and slot.region.mode=="normal" and pop._zone_active(slot.region))
		var ids: Dictionary={}
		for zone: Dictionary in HOTSPOTS.document().zones:
			for territory: Dictionary in zone.territories: ids[int(territory.id)]=true
		others=others.filter(func(slot: Dictionary) -> bool:return not ids.has(int(slot.region.source_territory_id)))
		var bosses: Array=pop.slots.filter(func(slot: Dictionary) -> bool:return slot.region.mode=="boss" and pop._zone_active(slot.region))
		var filled: int=others.filter(living).size()
		var boss_count: int=bosses.filter(living).size()
		for slot: Dictionary in others:
			if living(slot): slot.monster.take_damage(99999999)
		await play_for(REFILL_SECONDS)
		var due: Array=pop.slots.filter(func(slot: Dictionary) -> bool:return slot.region.has("hotspot"))
		seen[on]={"slots":others.size(),"filled":filled,"refilled":others.filter(living).size(),"bosses":boss_count,"boss_slots":bosses.size(),"spot":due.filter(living).size(),"queued":pop._instant_due.size(),"ms":snappedf(FILL_SECONDS*1000.0/frames,0.1)}
	evidence.append([key,cells,seen[false],seen[true]])
	var off: Dictionary=seen[false];var with: Dictionary=seen[true]
	var where: String="%d cells from %s: off %s, on %s"%[cells,key,off,with]
	# Spawns are paced and random: a quarter (at least two) may differ.
	check(int(with.filled)>=int(off.filled)-maxi(2,int(off.filled)/4),"as many ordinary monsters, "+where)
	check(int(with.refilled)>=int(off.refilled)-maxi(2,int(off.refilled)/4),"as many ordinary monsters after a clearing, "+where)
	check(int(with.bosses)>=int(off.bosses),"the same bosses, "+where)
	check(int(off.spot)==0 and int(off.queued)==0,"no spot with the list off")
