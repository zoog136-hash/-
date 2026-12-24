extends SceneTree
## User decision 2026-12-24: the short walls and fences of 오만의 탑 and 신념의
## 탑 that the small-obstacle rule had opened are closed again
## (tower_walls523.gd); lamps, statues, trees and other props stay open.
## Fixture part (always): a listed wall stays however short, on a chunk border
## too. Original pack: on every floor only cells inside a wall close, the floor
## stays one area, every monster, boss and arrival place that had ground keeps
## it, landings and hunt routes stay off the walls. Actual Main: a character
## standing or saved on a cell that is now a wall is moved to the nearest open one.
const FIELD=preload("res://scripts/maps/current523_source_field.gd")
const PACK=preload("res://scripts/maps/current523_source_pack.gd")
const EDGE=preload("res://scripts/maps/s32_edge_walk.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const QA=preload("res://tests/qa_class_selection.gd")
const ACCOUNT=preload("res://scripts/characters/account_store.gd")
const CLASSES=preload("res://scripts/characters/class_catalog.gd")
## Land -> walls of the list on its map.
const LANDS: Dictionary={22792:0,22802:71,22812:10,22822:16,22832:26,22842:16,22852:29,22862:100,22872:11,22882:30,22901:2,46952:0,47914:38,48274:30,48774:23,49324:0}
const MAIN_LAND: int=22862
var world: Node
var store: RefCounted
var character: String=""
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func _initialize() -> void: run.call_deferred()

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("TOWER_WALLS_FAIL: ",label)
	return ok

func run() -> void:
	fixture()
	var installed: bool=PROFILE.pack_configured()
	if installed:
		var wall: Vector2i=floors()
		if check(wall!=Vector2i.ZERO,"a wall of Land %d"%MAIN_LAND): await play(wall)
	ACCOUNT.session.clear()
	print("TOWER_WALLS_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},installed,"the floors of both towers and actual Main")))
	quit(0 if failures.is_empty() else 1)

func fixture() -> void:
	var floors_ok:=PackedByteArray(); floors_ok.resize(32768)
	var attributes:=PackedByteArray(); attributes.resize(16384)
	# Two rows of three closed cells (10 edges each).
	for y: int in [10,20]:
		for x: int in range(10,13):
			attributes.encode_u16((y*64+x)*4,1)
			attributes.encode_u16(((y+1)*64+x)*4,1)
		for x: int in range(9,13): attributes.encode_u16((y*64+x)*4+2,1)
	var none:=PackedInt32Array()
	var open: PackedByteArray=EDGE.build(attributes,floors_ok,Callable(),true).bits
	var walled: PackedByteArray=EDGE.build(attributes,floors_ok,Callable(),true,none,PackedInt32Array([10*65+10])).bits
	check((open[10*64+11]&EDGE.OPEN)!=0 and (open[20*64+11]&EDGE.OPEN)!=0,"both small groups are left out without the list")
	check((walled[10*64+11]&EDGE.OPEN)==0 and (walled[20*64+11]&EDGE.OPEN)!=0,"the listed wall is closed, the other group stays open")
	check((walled[9*64+11]&EDGE.DOWN_Y)!=0 and (walled[9*64+11]&EDGE.OPEN)!=0,"the ground beside the wall stays open, the step into it does not")
	check(EDGE.build(attributes,floors_ok,Callable(),true,none,PackedInt32Array([-1,99999])).bits==open,"a corner outside the chunk changes nothing")
	# One wall over a chunk border: both chunks list their own piece.
	var left:=PackedByteArray(); left.resize(16384)
	var right:=PackedByteArray(); right.resize(16384)
	for x: int in [62,63]:
		left.encode_u16((30*64+x)*4,1)
		left.encode_u16((31*64+x)*4,1)
	right.encode_u16((30*64)*4,1); right.encode_u16((31*64)*4,1); right.encode_u16((30*64)*4+2,1)
	left.encode_u16((30*64+61)*4+2,1)
	for x: int in [62,63]: left.encode_u16((30*64+x)*4+2,1)
	var rows: Array=[{"attributes":left,"floor":floors_ok},{"attributes":right,"floor":floors_ok}]
	for side: int in 2:
		var reader:=func(offset: Vector2i) -> Dictionary:return rows[1-side] if offset==Vector2i(1 if side==0 else -1,0) else {"attributes":PackedByteArray(),"floor":PackedByteArray()}
		var corner:=PackedInt32Array([30*65+(62 if side==0 else 0)])
		var cell: int=30*64+(63 if side==0 else 0)
		check((EDGE.build(rows[side].attributes,floors_ok,reader,true).bits[cell]&EDGE.OPEN)!=0 and (EDGE.build(rows[side].attributes,floors_ok,reader,true,none,corner).bits[cell]&EDGE.OPEN)==0,"a listed wall over a chunk border is closed in chunk %d"%side)

func argument(prefix: String) -> String:
	for value: String in OS.get_cmdline_user_args(): if value.begins_with(prefix): return value.trim_prefix(prefix)
	return ""

## Labels of the areas joined by straight steps, 0 where closed.
func areas(bits: PackedByteArray,w: int) -> PackedInt32Array:
	var label:=PackedInt32Array(); label.resize(bits.size())
	var next: int=0
	for start: int in bits.size():
		if label[start] or not (bits[start]&EDGE.OPEN): continue
		next+=1
		label[start]=next
		var stack:=PackedInt32Array([start])
		while not stack.is_empty():
			var j: int=stack[-1]
			stack.resize(stack.size()-1)
			var steps: Array=[[EDGE.UP_Y,-w],[EDGE.DOWN_Y,w],[EDGE.UP_X,1],[EDGE.DOWN_X,-1]]
			for step: Array in steps:
				if bits[j]&int(step[0]): continue
				var k: int=j+int(step[1])
				if k<0 or k>=bits.size() or label[k] or not (bits[k]&EDGE.OPEN): continue
				label[k]=next
				stack.append(k)
	return label

func largest(label: PackedInt32Array) -> int:
	var sizes: Dictionary={}
	for value: int in label: if value: sizes[value]=int(sizes.get(value,0))+1
	var best: int=0
	for value: int in sizes: if best==0 or sizes[value]>sizes[best]: best=value
	return best

## Every place of a Land the game puts somebody on: kind and source rectangle.
func places(land: int) -> Array:
	var out: Array=[]
	var add:=func(kind: String,t: Dictionary) -> void:
		if int(t.get("LandID",-1))==land: out.append([kind,Rect2i(int(t.StartX),int(t.StartY),int(t.EndX)-int(t.StartX)+1,int(t.EndY)-int(t.StartY)+1).abs()])
	for t: Dictionary in DEF.related("Territories","LandID",land):
		if not DEF.related("NpcSpawnPackTerritory","TerritoriesID",int(t.ID)).is_empty(): add.call("spawn",t)
	for link: Dictionary in DEF.rows("LandTeleportTerritories"): add.call("arrival",DEF.row("Territories",int(link.get("TerritoryID",0))))
	for portal: Dictionary in DEF.rows("Portal"):
		add.call("arrival",DEF.row("Territories",int(portal.TargetTerritoryID)))
		if int(portal.SourceLandID)==land: out.append(["portal",Rect2i(int(portal.SourceX),int(portal.SourceY),1,1)])
	return out

## A cell (source) inside a wall of MAIN_LAND.
func floors() -> Vector2i:
	var root_dir: String=argument("--source523-pack=").path_join("maps")
	var pin: String=FileAccess.get_sha256(root_dir.path_join(PACK.MANIFEST_NAME))
	var catalog=PACK.new()
	if not check(catalog.load_catalog(root_dir,pin),"catalog loads: "+str(catalog.problem)): return Vector2i.ZERO
	var rng:=RandomNumberGenerator.new()
	rng.seed=1224
	var inside:=Vector2i.ZERO
	for land: int in LANDS:
		var field=FIELD.new()
		if not check(field.configure_verified_catalog(catalog,pin,land),"Land %d opens"%land): continue
		var w: int=field.width
		var before:=PackedByteArray(); before.resize(w*field.height)
		var after:=PackedByteArray(); after.resize(w*field.height)
		var corners: int=0
		for member: String in field.source_origins:
			var row: Dictionary=field._raw.read_member(member)
			var origin: Vector2i=field.source_origins[member]
			var listed: PackedInt32Array=field.tower_walls(member)
			corners+=listed.size()
			var reader: Callable=field._neighbour_reader(origin)
			var old: PackedByteArray=EDGE.build(row.sections.attributes,row.sections.floor,reader,true).bits
			var now: PackedByteArray=EDGE.build(row.sections.attributes,row.sections.floor,reader,true,PackedInt32Array(),listed).bits
			check(field._source_chunk(origin).get("walk_bits")==now,"Land %d: the field uses the list in %s"%[land,member])
			var at: Vector2i=origin-field.coordinates.origin
			for i: int in 4096:
				before[(at.y+(i>>6))*w+at.x+(i&63)]=old[i]
				after[(at.y+(i>>6))*w+at.x+(i&63)]=now[i]
		check(corners>=int(LANDS[land]) and (corners>0)==(int(LANDS[land])>0),"Land %d: its %d walls are listed (%d pieces)"%[land,LANDS[land],corners])
		var closed: Array[int]=[]
		var opened: int=0
		for j: int in before.size():
			if (before[j]&EDGE.OPEN) and not (after[j]&EDGE.OPEN): closed.append(j)
			elif (after[j]&EDGE.OPEN) and not (before[j]&EDGE.OPEN): opened+=1
		var old_area: PackedInt32Array=areas(before,w)
		var new_area: PackedInt32Array=areas(after,w)
		var old_main: int=largest(old_area)
		var new_main: int=largest(new_area)
		var cut: int=0
		for j: int in before.size():
			if old_area[j]==old_main and new_area[j]!=new_main and (after[j]&EDGE.OPEN): cut+=1
		check(opened==0 and cut==0,"Land %d: no open ground is cut off (%d) or added (%d)"%[land,cut,opened])
		check(closed.size()<=int(LANDS[land])*7,"Land %d: only the cells inside its walls close (%d)"%[land,closed.size()])
		var held: Dictionary={}
		for place: Array in places(land):
			var had: bool=false
			var has: bool=false
			var box: Rect2i=Rect2i((place[1] as Rect2i).position-field.coordinates.origin,(place[1] as Rect2i).size).intersection(Rect2i(0,0,w,field.height))
			for y: int in range(box.position.y,box.end.y):
				for x: int in range(box.position.x,box.end.x):
					had=had or old_area[y*w+x]==old_main
					has=has or new_area[y*w+x]==new_main
				if has: break
			held[place[0]]=int(held.get(place[0],0))+int(has)
			check(has or not had,"Land %d: a %s place keeps its ground: %s"%[land,place[0],place[1]])
		if not closed.is_empty():
			# Routes, sight and landings on this floor.
			var j: int=closed[closed.size()/2]
			var cell:=Vector2i(j%w,j/w)
			if land==MAIN_LAND: inside=cell+field.coordinates.origin
			var point: Vector2=field.cell_to_world(cell)
			check(not field.walkable(point) and not field.is_safe(Vector2.INF),"Land %d: a wall cell is closed to everybody"%land)
			check(field.nearest_clear_point(point,24).get("ok",false),"Land %d: an open cell is near a wall"%land)
			var sides: Array[Vector2]=[]
			for step: Vector2i in [Vector2i(0,-1),Vector2i(0,1),Vector2i(1,0),Vector2i(-1,0)]:
				var side: Vector2=field.cell_to_world(cell+step)
				if field.walkable(side): sides.append(side)
				check(not field.line_clear(side,point) or not field.walkable(side),"Land %d: nobody steps into the wall"%land)
			if sides.size()==2:
				var hunt: Dictionary=field.hunt_path_step(sides[0],sides[1])
				check(not field.line_clear(sides[0],sides[1]) and field.path(sides[0],sides[1]).size()>1 and (bool(hunt.get("pending",false)) or (hunt.path as PackedVector2Array).size()>1),"Land %d: walking and hunting go round the wall"%land)
			for _i: int in 60:
				var landed: Vector2=field.random_landing(rng,point,0.0,1500.0)
				check(not landed.is_finite() or field.walkable(landed),"Land %d: a random teleport lands on open ground"%land)
		evidence[str(land)]={"closed":closed.size(),"places":held}
		field.close()
	return inside

func enter() -> bool:
	if not check(store.open().get("ok",false) and store.select_character(character).get("ok",false),"character selected"): return false
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.set_process(false)
	world.player.set_physics_process(false)
	world.save_timer=-100000
	await QA.wait_for_aden_source(self,world)
	for _i: int in 4: await process_frame
	return check(world.current523_aden_source_active(),"the original map opens")

func play(wall: Vector2i) -> void:
	root.size=Vector2i(2000,897)
	if not check(not FileAccess.file_exists(ACCOUNT.DEFAULT_PATH),"isolated user directory"): return
	var classes: RefCounted=CLASSES.new()
	store=ACCOUNT.new()
	if not check(classes.configure() and store.open().get("ok",false),"account opens"): return
	var made: Dictionary=store.create_character("벽앞기사",1,1,classes)
	if not check(made.get("ok",false),"character created"): return
	character=str(made.id)
	if not await enter(): return
	world.level=90
	world.exp_need=world.EXP_PROGRESSION.table_requirement(90)
	var entered: Dictionary=await world.content523_enter_land_loading(MAIN_LAND,[wall.x-3,wall.y-3,wall.x+3,wall.y+3],world.DUNGEON523_ENTRY_WAIVE+world.MAP523_ARRIVAL_WAIVE,{"gold":world.gold})
	if not check(entered.get("ok",false),"Land %d entered: %s"%[MAIN_LAND,entered.get("reason","")]): return
	var field: Object=world.field_map
	var point: Vector2=field.coordinates.to_world(Vector2(wall))
	check(field.walkable(world.player.global_position),"the arrival beside a wall is on open ground")
	# Saved inside the wall, as by a build before this one.
	world.player.global_position=point
	check(not field.walkable(point) and world._save_game(true)==OK,"saved on a cell that is a wall now")
	world._finish_background_save(true)
	world.queue_free()
	for _i: int in 6: await process_frame
	if not await enter(): return
	field=world.field_map
	var here: Vector2=world.player.global_position
	check(int(world.orim_current_land().get("land_id",-1))==MAIN_LAND,"it reopens on the same floor: %s"%world.orim_current_land().get("land_id",-1))
	check(field.walkable(here) and here.distance_to(point)<200.0,"on open ground beside the wall, %.0f px away"%here.distance_to(point))
	evidence.reopened=int(here.distance_to(point))
	# Standing in it while the map is open.
	world.player.global_position=point
	world.set_process(true)
	for _i: int in 120:
		await process_frame
		if field.walkable(world.player.global_position): break
	here=world.player.global_position
	check(field.walkable(here) and here.distance_to(point)<200.0,"a character inside a wall is moved out, %.0f px"%here.distance_to(point))
	world._finish_background_save(true)
	world.queue_free()
	await process_frame
