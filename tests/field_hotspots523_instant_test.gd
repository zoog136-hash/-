extends SceneTree
## Hunting spots (data/monsters/field_hotspots523.json): the list itself, the
## on/off switches and the immediate respawn queue. With --source523-pack the
## real projection: every listed territory carries the original 폭젠 / 핫스팟
## name at the listed rectangle, gains exactly its increment, nothing anywhere
## in those Lands loses a monster and no other territory changes.
const HOTSPOTS=preload("res://scripts/maps/field_hotspots523.gd")
const POPULATION=preload("res://scripts/maps/current523_source_population.gd")
const SPAWNS=preload("res://scripts/maps/current523_source_spawns.gd")
const LINKS=preload("res://scripts/maps/patch523_world_links.gd")
const POLICY=preload("res://scripts/monsters/patch523_spawn_policy.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const KEY: String="lineagem_base508:npc:1:spawn:2:territory:3"
var checks: int=0
var failures: Array[String]=[]

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("FIELD_HOTSPOT_INSTANT_FAIL: ",label)
	return ok

class Actor extends TwilightMonster:
	var inputs: Array=[]
	func source_view_inputs() -> Array: return inputs
	func _ready() -> void: pass
	func shows_boss_marker() -> bool: return false

class Host extends RefCounted:
	var data: Dictionary={}
	var source_bounds:=Rect2i()

class Population extends POPULATION:
	var active: bool=true
	var room: bool=true
	var closed: bool=false
	var reach: bool=true
	func _spot_in_reach(_region: Dictionary) -> bool: return reach
	var spawned: Array[int]=[]
	func _zone_active(_region: Dictionary) -> bool: return active
	func _active_elf_clear() -> bool: return false
	func _spawn_slot_measured(slot: Dictionary) -> void:
		if not room: slot.search_failed=true;return
		if closed and slot.region.has("source_open_windows"): slot.remaining=30.0;return
		spawned.append(int(slot.slot_id))
		var actor:=Actor.new()
		actor.set_meta("field_slot",int(slot.slot_id))
		slot.monster=actor

class FakeWorld extends Node:
	var rng:=RandomNumberGenerator.new()
	var monsters_root: Node=Node.new()

func _initialize() -> void: run.call_deferred()

func run() -> void:
	listed()
	switches()
	await queue()
	var installed: bool=PRESENCE.definitions()
	if "--verify-hotspots" in OS.get_cmdline_user_args(): check(installed,"the original pack is required")
	if installed: projection()
	print("FIELD_HOTSPOT_INSTANT_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures},installed,"hunting spots on the original Territories")))
	quit(0 if failures.is_empty() else 1)

func listed() -> void:
	var document: Dictionary=HOTSPOTS.document()
	if not check(not document.is_empty() and document.enabled==true,"the list loads"): return
	var keys: Dictionary={};var ids: Dictionary={};var added: Array=[]
	for zone: Dictionary in document.zones:
		check(not keys.has(zone.key),"one entry per zone "+str(zone.key));keys[zone.key]=true
		var extra: int=0
		for territory: Dictionary in zone.territories:
			check(not ids.has(int(territory.id)),"a territory is in one zone only: %d"%int(territory.id))
			ids[int(territory.id)]=true;extra+=int(territory.extra)
		check(extra==5 or (extra==0 and int(zone.land) in [48774,49324] and not zone.has("evidence")),"+5 once per place: %s %d"%[zone.key,extra])
		added.append(extra)
	check(document.zones.size()==181 and added.count(5)==173 and added.count(0)==8,"173 places gain five, the 8 tower spots that had more keep their count")
	# Two zones of a Land are different places.
	for a: Dictionary in document.zones:
		for b: Dictionary in document.zones:
			if a.key>=b.key or int(a.land)!=int(b.land): continue
			for x: Dictionary in a.territories:
				for y: Dictionary in b.territories:
					var one:=Rect2i(x.rect[0],x.rect[1],x.rect[2],x.rect[3]);var two:=Rect2i(y.rect[0],y.rect[1],y.rect[2],y.rect[3])
					check(one.intersection(two).get_area()*2<mini(one.get_area(),two.get_area()),"separate places %s %s"%[a.key,b.key])

func switches() -> void:
	HOTSPOTS.reload()
	check(HOTSPOTS.entry(4,258732)=={"key":"petra_1","extra":5,"instant":true,"mostly_open":false},"a listed spot")
	check(HOTSPOTS.entry(4,258742).is_empty() and HOTSPOTS.entry(5,258732).is_empty(),"other territories are not spots")
	check(HOTSPOTS.entry_for_pack(4,258732,[]).key=="petra_1" and HOTSPOTS.entry_for_pack(4,258732,[[1,0,10050]]).is_empty(),"an ordinary spot never touches a scheduled pack")
	check(not HOTSPOTS.entry_for_pack(47964,202034,[[1,0,10050]]).is_empty() and HOTSPOTS.entry_for_pack(47964,202034,[[2,0,20]]).is_empty() and HOTSPOTS.entry_for_pack(47964,202034,[]).is_empty(),"a nearly always open spot touches that pack only")
	var on: String=HOTSPOTS.signature()
	var document: Dictionary=HOTSPOTS.document()
	document.zones[0].enabled=false
	HOTSPOTS.use(document)
	check(HOTSPOTS.entry(4,258732).is_empty() and not HOTSPOTS.entry(4,258782).is_empty() and HOTSPOTS.signature()!=on,"one zone switched off")
	document.enabled=false
	HOTSPOTS.use(document)
	check(HOTSPOTS.entry(4,258782).is_empty() and HOTSPOTS.signature()=="off","the whole list switched off")
	OS.set_environment("TWILIGHT_FIELD_HOTSPOTS","0");HOTSPOTS.reload()
	check(HOTSPOTS.entry(4,258782).is_empty(),"switched off from outside")
	OS.unset_environment("TWILIGHT_FIELD_HOTSPOTS");HOTSPOTS.reload()
	check(HOTSPOTS.signature()==on,"and on again")

func queue() -> void:
	var pop:=Population.new()
	var world:=FakeWorld.new()
	pop.world=world
	var field:=PlayableField.new()
	field.data={"map_id":"spot_test"}
	pop.field=field
	pop.records[KEY]={"source_m_current523_final":true}
	pop._fill_remaining=0.0
	for id: int in 6:
		var region: Dictionary={"id":str(id),"mode":"normal","monster_types":[KEY],"respawn_time":60.0,"source_respawn_seconds":[60.0,120.0]}
		if id<4: region.hotspot="spot"
		pop.slots.append({"region":region,"index":0,"slot_id":id,"monster":null,"remaining":0.0,"has_spawned":true})
		pop._spawn_slot_measured(pop.slots[id])
	pop.spawned.clear()
	# No steady respawn pace is left: an ordinary slot would have to wait.
	pop._spawn_tokens=0.0;pop._build_tokens=0.0;pop._build_clock_usec=Time.get_ticks_usec()
	for id: int in 5: kill(pop,id)
	check(pop._instant_due.size()==4 and pop._hunt_tail-pop._hunt_head==1,"four spot deaths wait for the next frames, the ordinary one for its second")
	for frame: int in 4:
		await process_frame
		pop._drain_instant()
		pop._drain_instant()
		check(pop.spawned.size()==frame+1,"one monster per frame: %s"%[pop.spawned])
	check(pop.spawned==[0,1,2,3] and pop._instant_due.is_empty(),"all four return in death order")
	check(range(4).all(func(id: int) -> bool:return not pop.pending_spawn_ids.has(id) and not pop.slots[id].has("instant_due")),"their slots are settled")
	check(pop.slots[4].monster==null and pop.pending_spawn_ids.has(4),"the ordinary slot still waits")
	# A kill without a strike (a skill) keeps its refill out of its own frame
	# and the next one, which draws the death.
	await process_frame
	kill(pop,0,true)
	pop._drain_instant()
	check(pop.slots[0].monster==null,"no refill in the frame of the kill")
	await process_frame
	pop._drain_instant()
	check(pop.slots[0].monster==null,"nor in the one after it")
	await process_frame
	pop._drain_instant()
	check(is_instance_valid(pop.slots[0].monster),"then it returns")
	# A prepared picture goes only to the admission it was made from.
	var view:=Node2D.new()
	pop._prepared={"admission":{"record":{"id":1}},"view":view}
	check(pop.take_prepared_view({"record":{"id":2}})==null and pop.take_prepared_view({"record":{"id":1}})==view and pop.take_prepared_view({"record":{"id":1}})==null,"a prepared picture fits one admission and is handed over once")
	view.free()
	var unused:=Node2D.new()
	pop._prepared={"admission":{},"view":unused}
	pop._drop_prepared()
	check(not is_instance_valid(unused) and pop._prepared.is_empty(),"an unused picture is freed")
	# The player's strike frame and the next one start no spawn, for a bounded time.
	kill(pop,0)
	await process_frame
	pop._note_strike(1)
	pop._drain_instant()
	check(pop.slots[0].monster==null,"no spawn in a strike frame")
	await process_frame
	pop._drain_instant()
	check(pop.slots[0].monster==null,"nor in the one after it")
	await process_frame
	pop._drain_instant()
	check(is_instance_valid(pop.slots[0].monster),"then it returns")
	kill(pop,0)
	var waited: int=0
	while pop.slots[0].monster==null and waited<30:
		await process_frame
		pop._note_strike(1)
		pop._drain_instant()
		waited+=1
	check(waited==pop.STRIKE_WAIT_FRAMES+1,"strikes without a pause cannot hold it back: %d"%waited)
	# A refill with a picture of its own takes one frame more, not a second wait
	# (these inputs build no picture; the frame is spent all the same).
	pop.slots[0].monster.inputs=[{},{}]
	kill(pop,0)
	waited=0
	while pop.slots[0].monster==null and waited<30:
		await process_frame
		pop._note_strike(1)
		pop._drain_instant()
		waited+=1
	check(waited==pop.STRIKE_WAIT_FRAMES+2,"picture and actor share one wait: %d"%waited)
	pop._strike_frame=-10
	pop.spawned.clear()
	# A full field builds no picture nobody can use.
	pop.slots[0].monster.inputs=[{},{}]
	kill(pop,0)
	for extra: int in pop.MAX_ACTIVE: world.monsters_root.add_child(Node.new())
	await process_frame
	check(not pop._prepare_head_view() and pop.slots[0].has("view_inputs"),"no picture while the field is full")
	for extra: Node in world.monsters_root.get_children(): extra.free()
	check(pop._prepare_head_view() and not pop.slots[0].has("view_inputs"),"and one try once there is room")
	await process_frame
	pop._drain_instant()
	check(is_instance_valid(pop.slots[0].monster),"a refused picture does not stop the refill")
	pop.spawned.clear()
	# No room: ask again after INSTANT_RETRY_SECONDS, not every frame.
	pop.room=false
	kill(pop,0)
	await process_frame
	pop._drain_instant()
	check(pop._instant_due.size()==1 and pop.slots[0].monster==null,"a full spot keeps its slot waiting")
	check(pop._budget_open(Engine.get_process_frames()) and pop._budget_used==0,"a search without a point leaves the frame to the field's other monsters")
	pop.slots[5].region.mode="boss"
	var ordinary: Dictionary=pop.slots[4]
	var boss: Dictionary=pop.slots[5]
	if is_instance_valid(boss.monster): boss.monster.free()
	boss.monster=null;pop.room=true;pop._fill_remaining=1.0
	pop.pending_spawn_ids.erase(4);pop._hunt_due.clear();pop._hunt_head=pop._hunt_tail
	pop._spawn_slot(ordinary);pop._spawn_slot(boss)
	check(is_instance_valid(ordinary.monster) and is_instance_valid(boss.monster),"an ordinary monster and a boss spawn in that same frame")
	boss.region.mode="normal";pop._fill_remaining=0.0;pop.room=false
	pop.room=true
	await process_frame
	pop._drain_instant()
	check(pop.slots[0].monster==null,"no search before the retry time")
	pop._hunt_clock+=pop.INSTANT_RETRY_SECONDS
	await process_frame
	pop._drain_instant()
	check(is_instance_valid(pop.slots[0].monster),"it returns once there is room")
	# Still no room after INSTANT_TRIES: a slow recheck, never a queue that
	# spins beside the field's other monsters.
	kill(pop,0)
	pop.room=false
	for attempt: int in pop.INSTANT_TRIES+1:
		await process_frame
		pop._hunt_clock+=pop.INSTANT_RETRY_SECONDS
		pop._drain_instant()
	check(pop._instant_due.is_empty() and not pop.pending_spawn_ids.has(0) and float(pop.slots[0].remaining)>=1.0 and float(pop.slots[0].remaining)<=pop.SPOT_RETRY_MAX,"failed searches back off: %s"%pop.slots[0].remaining)
	pop.room=true
	pop.slots[0].spawn_failures=0
	pop._queue_instant(pop.slots[0],0.0)
	# Out of spawning reach: not even tried.
	pop.reach=false
	await process_frame
	pop._drain_instant()
	check(pop.slots[0].monster==null and pop._instant_due.is_empty() and pop._budget_used==0,"a spot out of reach costs nothing")
	pop.reach=true
	# Deferred attempts end in the shared retry queue: still one per frame, and
	# an ordinary slot without a token ahead of them blocks nothing.
	pop.spawned.clear()
	pop._spawn_tokens=0.0
	kill(pop,1)
	pop._instant_due.clear();pop.pending_spawn_ids.clear()
	pop.slots[5].monster.free();pop.slots[5].monster=null
	for id: int in [5,0,1]:
		pop._queue_retry(pop.slots[id])
	check(pop.slots[0].instant_due==true and not pop.slots[5].has("instant_due"),"a deferred spot slot keeps off the ordinary tokens")
	await process_frame
	pop._drain_retry()
	check(pop.spawned==[0],"one deferred spot monster per frame: %s"%[pop.spawned])
	await process_frame
	pop._drain_retry()
	check(pop.spawned==[0,1] and pop._retry.size()==1 and pop._retry[0]==pop.slots[5] and pop.slots[5].retry_queued==true,"the ordinary slot keeps its place: %s"%[pop.spawned])
	pop._retry.clear();pop.slots[5].erase("retry_queued")
	# The player left: nothing is built, the ordinary sweep takes the slot back.
	pop.spawned.clear();pop.active=false
	kill(pop,1)
	await process_frame
	pop._drain_instant()
	check(pop.spawned.is_empty() and pop._instant_due.is_empty() and not pop.pending_spawn_ids.has(1),"a spot left behind spawns nothing")
	pop.active=true
	# An ordinary scheduled slot never takes this queue.
	pop.slots[5].region.source_open_windows=[[1,0,60]]
	pop._spawn_slot_measured(pop.slots[5])
	kill(pop,5)
	check(pop._instant_due.is_empty() and float(pop.slots[5].remaining)>=60.0,"a scheduled slot keeps its delay")
	# A spot's own pack returns at once inside its window and waits outside it.
	pop.slots[2].region.source_open_windows=[[1,0,10050]]
	pop.closed=true
	kill(pop,2)
	await process_frame
	pop._drain_instant()
	check(pop.slots[2].monster==null and pop._instant_due.is_empty() and not pop.pending_spawn_ids.has(2) and float(pop.slots[2].remaining)==30.0,"a closed window hands the slot to the sweep")
	pop.closed=false
	pop.slots[2].remaining=0.0
	pop._queue_instant(pop.slots[2],0.0)
	await process_frame
	pop._drain_instant()
	check(is_instance_valid(pop.slots[2].monster),"it returns when the window opens")
	kill(pop,3)
	# Only this fixture owns the actors; nothing may outlive the check.
	for slot: Dictionary in pop.slots:
		if is_instance_valid(slot.monster): slot.monster.free()
	pop.configure(world,null)
	check(pop._instant_due.is_empty() and pop.pending_spawn_ids.is_empty(),"a map change clears the queue")
	pop.free();world.monsters_root.free();world.free()

## `carry` keeps the frames a kill holds back; the other checks are about the
## queue itself.
func kill(pop: Population,id: int,carry: bool=false) -> void:
	var actor: TwilightMonster=pop.slots[id].monster
	actor.dead=true
	pop.release(actor)
	if not carry: pop._strike_frame=-10
	actor.free()

func totals(regions: Array) -> Dictionary:
	var result: Dictionary={}
	for region: Dictionary in regions:
		var row: Dictionary=result.get_or_add(int(region.source_territory_id),{"normal":0,"boss":0,"kinds":{}})
		row["boss" if region.mode=="boss" else "normal"]+=int(region.max_count)
		row.kinds[region.source_m_key]=int(region.max_count)
	return result

func projection() -> void:
	var settings: Dictionary=POLICY.settings()
	var aden: RefCounted=LINKS.shared_land(str(settings.root),4,"Aden/",str(settings.sha))
	if not check(aden!=null,"verified world links"): return
	var document: Dictionary=HOTSPOTS.document()
	var expected: Dictionary={}
	for zone: Dictionary in document.zones:
		for territory: Dictionary in zone.territories:
			if zone.has("evidence"): territory.evidence=zone.evidence
			territory.mostly_open=zone.get("mostly_open")==true
			expected.get_or_add(int(zone.land),{})[int(territory.id)]=territory
	for land: int in expected:
		var links: RefCounted=LINKS.shared_land(str(settings.root),land,str(aden.manifest.lands[str(land)].asset_path),str(settings.sha))
		if not check(links!=null,"verified Land %d"%land): continue
		var host:=Host.new()
		HOTSPOTS.use({})
		check(SPAWNS.apply(host,links).ok,"projection without the list")
		var before: Dictionary=totals(host.data.monster_spawn)
		check(host.data.monster_spawn.all(func(region: Dictionary) -> bool:return not region.has("hotspot")),"off: no spot region")
		HOTSPOTS.reload()
		var summary: Dictionary=SPAWNS.apply(host,links)
		var after: Dictionary=totals(host.data.monster_spawn)
		for id: int in before:
			var extra: int=int(expected[land].get(id,{}).get("extra",0))
			check(after.get(id,{}).get("normal",-1)==int(before[id].normal)+extra and after[id].boss==before[id].boss,"territory %d: +%d and the same bosses"%[id,extra])
			if extra==0: check(after[id].kinds==before[id].kinds,"territory %d unchanged"%id)
		check(after.size()==before.size(),"no new territory")
		for id: int in expected[land]:
			var territory: Dictionary=links.territories.get(id,{})
			var name: String=str(territory.get("Name","")).replace(" ","")
			check(name.contains("폭젠") or name.contains("핫스팟") or evident(links,territory,expected[land][id].get("evidence",{})),"original spot name or mark %d"%id)
			check(expected[land][id].has("evidence")!=(name.contains("폭젠") or name.contains("핫스팟")),"evidence is stated only where the name has none %d"%id)
			var rect: Array=expected[land][id].rect
			check([int(territory.StartX),int(territory.StartY),int(territory.EndX)-int(territory.StartX)+1,int(territory.EndY)-int(territory.StartY)+1]==rect.map(func(v: Variant) -> int:return int(v)),"original rectangle %d"%id)
		for region: Dictionary in host.data.monster_spawn:
			var windows: Array=region.get("source_open_windows",[])
			var open_minutes: int=windows.reduce(func(sum: int,window: Array) -> int:return sum+int(window[2]),0)
			var mostly: bool=expected[land].get(int(region.source_territory_id),{}).get("mostly_open",false)
			var spot: bool=expected[land].has(int(region.source_territory_id)) and region.mode=="normal" and (open_minutes>=HOTSPOTS.MOSTLY_OPEN_MINUTES if mostly else windows.is_empty())
			check(region.has("hotspot")==spot,"immediate respawn only for a spot's ordinary monsters")
			if spot: check(region.respawn_on_screen==true,"a spot refills in view")
		for key: String in summary.get("hotspot_zones",{}):
			var count: int=summary.hotspot_zones[key]
			check(count>=6 and count<=11 and (not key.begins_with("faith") or count==11) and (not key.trim_prefix("petra_").is_valid_int() or count==10),"%s holds %d"%[key,count])

## The original mark of a spot whose own name has none.
func evident(links: RefCounted,territory: Dictionary,evidence: Dictionary) -> bool:
	if evidence.has("marker_territory"):
		var marker: Dictionary=links.territories.get(int(evidence.marker_territory),{})
		return str(marker.get("Name","")).contains("핫스팟") and int(marker.StartX)>=int(territory.StartX) and int(marker.EndX)<=int(territory.EndX) and int(marker.StartY)>=int(territory.StartY) and int(marker.EndY)<=int(territory.EndY)
	# Known from the listed pages only; the place is a decision, not a label.
	if evidence.has("web"): return not evidence.web.is_empty() and evidence.web.all(func(url: String) -> bool:return url.begins_with("https://"))
	if not evidence.has("monster_label"): return false
	for relation: Dictionary in links.shard.spawn_relations:
		if int(relation.TerritoriesID)!=int(territory.ID): continue
		for view: Dictionary in links.views_by_pack.get(int(relation.NpcSpawnPackID),[]):
			if int(view.IsSpawn)==1 and str(links.npcs.get(int(view.NpcClassID),{}).get("Name","")).contains(str(evidence.monster_label)): return true
	return false
