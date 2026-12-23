extends SceneTree
## 에스카로스 village teleporters on the 요정 숲·영지 활동 page (actual Main with
## the pack, after a real entry): the EarthObjectSpawn teleporters that go to
## the same place (destination Land and box, cost, currency and conditions)
## are one button. Next to each teleporter NPC of the village its button is
## usable, uses that NPC (its spawn id) and charges its cost once; far from
## all of them every button refuses exactly as the nearest NPC's own button
## did before ("<name>에 더 가까이 가세요 (N칸 이내)"), nothing paid, no move.
## Teleporters with a different cost or destination are never merged (pack
## free, synthetic rows).
## Fixtures (not original values): level 90, adena for the trips, the player
## placed on each NPC's cell; after each trip the village is entered again.
## Headless: buttons by their own activation; with a display, taps.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const Content=preload("res://scripts/content523/content523.gd")
const Panel523=preload("res://scripts/content523/content523_panel.gd")
const ESCAROS=preload("res://scripts/content523/escaros523.gd")
const Menu=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const Shell=preload("res://tests/source_full_menu_shell_main_test.gd")
const GOLD:=10000000
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var world: Node
var hud: Node

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ESCAROS_TELEPORT_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int=6) -> void:
	for i: int in count:await process_frame

func headless() -> bool:
	return DisplayServer.get_name()=="headless"

func tap_at(point: Vector2) -> void:
	for down: bool in [true,false]:
		var event:=InputEventScreenTouch.new();event.index=0;event.pressed=down;event.position=point
		root.push_input(event,true)
		await process_frame
	await frames(8)

func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas()*(control.size*.5)

func page() -> Control:
	return hud.workspace.find_child("Content523Panel",true,false)

func button(name: String) -> Button:
	return page().find_child(name,true,false) as Button if page()!=null else null

func press_button(target: Button) -> void:
	if target==null:return
	var scroll: ScrollContainer=hud.workspace.find_child("Content523Scroll",true,false)
	if scroll!=null:scroll.ensure_control_visible(target)
	await frames(4)
	if headless():target.pressed.emit()
	else:await tap_at(center(target))
	await frames(8)

func open_page() -> bool:
	if page()!=null and str(hud.active_section)=="field_activities523":return true
	var area: Control=Shell.area(hud.original_main_ui_controller._menu_scene,Menu.ALL)
	if not check(area!=null,"≡ menu area"):return false
	await tap_at(center(area))
	await frames(6)
	var tile: Control=hud.workspace.find_child("MenuTile_field_activities523",true,false)
	if not check(tile!=null,"요정 숲·영지 활동 tile"):return false
	var parent:=tile.get_parent()
	while parent!=null and parent!=hud:
		if parent is ScrollContainer:parent.ensure_control_visible(tile)
		parent=parent.get_parent()
	await frames(4)
	await tap_at(center(tile))
	await frames(20)
	return check(page()!=null and str(hud.active_section)=="field_activities523","the tile opens the page")

## Pack free: what merges and what does not.
func synthetic() -> void:
	var route:=func(land: int, box: Array, cost: int, level: int) -> Dictionary:
		return {"land_id":land,"land_name":"L%d" % land,"box":box,"cost":cost,"currency":1,"min_level":level,"max_level":0,"other_prerequisites":[]}
	var row:=func(spawn: int, at: int, cell: Array, r: Dictionary) -> Dictionary:
		return {"spawn_id":spawn,"name":"N%d" % spawn,"object_name":"O%d" % spawn,"land_id":at,"cell":cell,"range":12,"route":r}
	var rows: Array=[
		row.call(1,10,[0,0],route.call(2,[1,1,5,5],100,85)),
		row.call(2,10,[30,0],route.call(2,[1,1,5,5],100,85)),
		row.call(3,10,[0,30],route.call(2,[1,1,5,5],0,85)),
		row.call(4,10,[30,30],route.call(2,[1,1,6,6],100,85)),
		row.call(5,10,[60,0],route.call(3,[1,1,5,5],100,85)),
		row.call(6,10,[60,30],route.call(2,[1,1,5,5],100,80)),
		row.call(7,11,[0,0],route.call(2,[1,1,5,5],100,85))]
	var groups: Array=Panel523.teleporter_groups(rows,10)
	var spawns: Array=groups.map(func(g: Array) -> Array:return g.map(func(t: Dictionary) -> int:return int(t.spawn_id)))
	check(spawns==[[1,2],[3],[4],[5],[6]],"only the same destination, box, cost and conditions merge; another land's teleporter is not listed: "+str(spawns))
	var pair: Array=groups[0]
	check(int(Panel523.pick_teleporter(pair,[2,0]).spawn_id)==1 and int(Panel523.pick_teleporter(pair,[28,0]).spawn_id)==2,"the nearest one is used")
	check(int(Panel523.pick_teleporter(pair,[15,0]).spawn_id)==1,"a tie: the lower spawn id")
	var far: Dictionary=row.call(8,10,[0,0],route.call(2,[1,1,5,5],100,85))
	far.range=3
	var near_wide: Dictionary=row.call(9,10,[10,0],route.call(2,[1,1,5,5],100,85))
	check(int(Panel523.pick_teleporter([far,near_wide],[5,0]).spawn_id)==9,"one within its own Range comes before a nearer one out of range")
	check(int(Panel523.pick_teleporter(pair,[100,0]).spawn_id)==2,"none in range: the nearest (its refusal)")

func trip(service: RefCounted) -> bool:
	var entered: Dictionary=await service.enter_escaros_loading()
	await frames(40)
	world.gold=GOLD
	return entered.get("ok",false)

func main() -> void:
	var service: RefCounted=world.content523
	if not check(await trip(service),"entered Escaros"):return
	var village: int=int(service.here().get("land_id",0))
	var model: Dictionary=Content.models().escaros
	var here_rows: Array=model.teleporters.filter(func(t: Dictionary) -> bool:return int(t.land_id)==village)
	var groups: Array=Panel523.teleporter_groups(model.teleporters,village)
	evidence["groups"]=groups.map(func(g: Array) -> Array:return g.map(func(t: Dictionary) -> String:return "%d %s → %d (%d)" % [int(t.spawn_id),str(t.name),int(t.route.land_id),int(t.route.cost)]))
	var keyed: Array=groups.map(func(g: Array) -> String:return JSON.stringify([int(g[0].route.land_id),g[0].route.box,int(g[0].route.cost)]))
	var same_inside: bool=true
	for g: Array in groups:
		for t: Dictionary in g:
			same_inside=same_inside and JSON.stringify([int(t.route.land_id),t.route.box,int(t.route.cost),int(t.route.currency),int(t.route.min_level),t.route.other_prerequisites])==JSON.stringify([int(g[0].route.land_id),g[0].route.box,int(g[0].route.cost),int(g[0].route.currency),int(g[0].route.min_level),g[0].route.other_prerequisites])
	check(here_rows.size()>=7 and groups.size()<here_rows.size() and same_inside and groups.reduce(func(n: int, g: Array) -> int:return n+g.size(),0)==here_rows.size(),"the village's %d teleporters make %d buttons, each of one destination and cost" % [here_rows.size(),groups.size()])
	var unique: Dictionary={}
	for key: String in keyed:unique[key]=true
	check(unique.size()==groups.size(),"no two buttons share a destination and cost: "+str(keyed))
	if not await open_page():return
	var shown: Array=[]
	for child: Node in page().find_children("Escaros523Teleport_*","",true,false):shown.append(str(child.name))
	check(shown.size()==groups.size(),"the page shows one button per destination: "+str(shown))
	# Next to each NPC: its group's button is usable, uses it, charges once.
	var trips: Array=[]
	for g: Array in groups:
		for t: Dictionary in g:
			if int(service.here().get("land_id",0))!=village:
				if not check(await trip(service),"back in the village"):return
			if not await open_page():return
			world.player.global_position=service._world_point(t.cell)
			await frames(4)
			page().refresh()
			await frames(4)
			var target: Button=button("Escaros523Teleport_%d" % int(g[0].spawn_id))
			if not check(target!=null and not target.disabled,"next to %d %s its button is there" % [int(t.spawn_id),str(t.name)]):continue
			var used: Dictionary=Panel523.pick_teleporter(g,service.here().cell)
			var label: String=target.text
			world.gold=GOLD
			await press_button(target)
			# The page may close when the land changes; then the arrival and
			# the adena are the result.
			var result: Dictionary=page().last_result if page()!=null else {}
			var landed: int=int(service.here().get("land_id",0))
			var done: bool=result.get("ok",false) if page()!=null else landed==int(t.route.land_id)
			trips.append({"at":int(t.spawn_id),"used":int(used.spawn_id),"label":label,"ok":done,"page":page()!=null,"land":landed,"paid":GOLD-int(world.gold)})
			check(int(used.spawn_id)==int(t.spawn_id) and label.begins_with(str(t.name)+"("),"next to %d the button names and uses that NPC: %s" % [int(t.spawn_id),label])
			check(done and landed==int(t.route.land_id) and GOLD-int(world.gold)==int(t.route.cost),"from %d: arrived in %d, paid %d once (cost %d): %s" % [int(t.spawn_id),landed,GOLD-int(world.gold),int(t.route.cost),str(result).left(200)])
	evidence["trips"]=trips
	# Far from all of them: today's refusal, nothing paid, no move.
	if int(service.here().get("land_id",0))!=village:
		if not check(await trip(service),"back in the village"):return
	if not await open_page():return
	var lowest: Array=[1<<30,1<<30]
	for t: Dictionary in here_rows:
		lowest=[mini(int(lowest[0]),int(t.cell[0])),mini(int(lowest[1]),int(t.cell[1]))]
	world.player.global_position=service._world_point([int(lowest[0])-40,int(lowest[1])])
	await frames(4)
	var cell: Array=service.here().get("cell",[])
	var away: bool=cell.size()>=2
	for t: Dictionary in here_rows:away=away and ESCAROS.cell_distance(cell,t.cell)>int(t.range)
	if not check(away,"the player is out of every teleporter's Range: "+str(cell)):return
	page().refresh()
	await frames(4)
	var refusals: Array=[]
	for g: Array in groups:
		var nearest: Dictionary=Panel523.pick_teleporter(g,cell)
		var today: Dictionary=service.use_teleporter(int(nearest.spawn_id))
		var target: Button=button("Escaros523Teleport_%d" % int(g[0].spawn_id))
		await press_button(target)
		var result: Dictionary=page().last_result
		refusals.append(str(result.get("reason","")))
		check(not today.get("ok",true) and not result.get("ok",true) and str(result.get("reason",""))==str(today.get("reason","")) and str(result.reason)=="%s에 더 가까이 가세요 (%d칸 이내)" % [str(nearest.name),int(nearest.range)] and int(world.gold)==GOLD and int(service.here().get("land_id",0))==village,"far away: the refusal of the nearest NPC, nothing paid: "+str(result))
	evidence["refusals"]=refusals

func finish(ran: bool) -> void:
	print("ESCAROS_TELEPORT_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":ran,"evidence":evidence},ran,"the Escaros village teleporters on actual Main")))
	if is_instance_valid(world):world.queue_free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	synthetic()
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	if not check(QA.enter_game(world),"actual Main entry"):
		await finish(false)
		return
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	hud=world.hud
	await frames(30)
	if not is_instance_valid(hud.original_main_ui_controller) or not Content.models().get("escaros",{}).get("ok",false):
		await finish(false)
		return
	world.level=maxi(int(world.level),90)
	world.gold=GOLD
	await main()
	await finish(true)
