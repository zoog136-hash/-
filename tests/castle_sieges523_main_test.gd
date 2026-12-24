extends SceneTree
## 기란 성 and 아덴 성 공성전 on actual Main and their own original maps (켄트 성 is
## kent_castle_war_main_test.gd): the calendar of the three castles, the coin fee
## and who may declare, the walls of the real ground against the wards of
## castle_rules.gd, the order in which gates, seals and tower fall, the seals'
## buff, the crown, the end, the way home, the inner castle and the save.
## Without the original pack only the calendar runs.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const RULES=preload("res://scripts/siege523/castle_rules.gd")
const WAR=preload("res://scripts/siege523/castle_war.gd")
const CATALOG=preload("res://scripts/monsters/base508_authoritative_catalog.gd")
const RESUME=preload("res://scripts/maps/current523_aden_play_controller.gd").RESUME_WAIVE
const MONSTER=preload("res://scripts/monster.gd")
const SHOP=preload("res://scripts/siege523/castle_shop.gd")
## Sunday 2026-12-27 20:00 KST, a Sunday of 켄트 성.
const SUNDAY: int=1798369200
const COIN: String="명예 코인"
var world: Node
var users: RefCounted
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("CASTLE_SIEGES_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	calendar()
	var installed: bool=PROFILE.pack_configured()
	if installed:await play()
	else:check(not "--castle-sieges" in OS.get_cmdline_user_args(),"the original pack is required")
	print("CASTLE_SIEGES_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},installed,"기란 성 and 아덴 성 공성전 on actual Main")))
	quit(0 if failures.is_empty() else 1)

func calendar() -> void:
	var held: Dictionary={RULES.KENT:[],RULES.GIRAN:[],RULES.ADEN:[]}
	for week: int in 12:
		for castle: int in held:
			if RULES.start_of(SUNDAY+week*RULES.WEEK,castle)==SUNDAY+week*RULES.WEEK:held[castle].append(week)
	check(held=={RULES.KENT:[0,2,4,6,8,10],RULES.GIRAN:[1,3,5,7,9,11],RULES.ADEN:[4,9]},"켄트 and 기란 take turns, 아덴 every five weeks: %s"%[held])
	check(RULES.when(RULES.GIRAN)=="2주마다 일요일 20:00" and RULES.when(RULES.ADEN)=="5주마다 일요일 20:00","and say so")

func frames(count: int) -> void:
	for _i: int in count:await process_frame

func clock(at: int) -> void:
	users.state.now_override=at
	for war: RefCounted in users.wars:
		war._second=-1
		war.tick(0.0)
	stand()

func stand() -> void:
	for war: RefCounted in users.wars:
		while war.active() and not war.placed():war._place_next()
	for actor: Variant in users.actors.values():
		if is_instance_valid(actor):actor.set_physics_process(false)

func land() -> int:return int(world.field_map.data.get("source_land_id",-1))

func at_cell(cell: Vector2i) -> void:
	world.player.global_position=world.field_map.coordinates.to_world(Vector2(cell))
	world.refresh_map_after_jump()
	await frames(2)

func break_object(war: RefCounted,kind: String) -> void:
	var object: Node=war.objects[kind]
	object.hp=1
	object.take_damage(5000)

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world);current_scene=world
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"기사"),"actual Main starts"):return
	await QA.wait_for_aden_source(self,world)
	world.set_process(false)
	world.player.set_physics_process(false)
	users=world.ai_users
	world.level=80
	world.gold=1000000
	check(world.clan523.create(world,"시험혈맹").ok,"a clan")
	var kent: RefCounted=users.castle_war(RULES.KENT)
	var giran: RefCounted=users.castle_war(RULES.GIRAN)
	var aden: RefCounted=users.castle_war(RULES.ADEN)
	await fee(kent,giran,aden)
	await siege(giran,SUNDAY+RULES.WEEK)
	check(giran.owned() and aden.may_declare(),"기란 성's holder may declare on 아덴 성")
	world.inventory.erase(COIN)
	var start: int=SUNDAY+4*RULES.WEEK
	clock(start-1800)
	check(users.shown_war()==kent or users.shown_war()==aden,"켄트 성 and 아덴 성 share this Sunday")
	var gold: int=world.gold
	check(aden.cost()==0 and aden.declare().ok and world.gold==gold and int(aden.state.declared)==start,"아덴 성: no fee in the tables")
	await siege(aden,start)
	check(giran.owned() and aden.owned() and users.owns_castle(),"both are held")
	check(world._active_item_buff_total("pvp_damage_reduction")-buffs_without("pvp_damage_reduction")==3,"성주의 위엄 counts once")
	await saved(giran,aden)
	world.queue_free()
	await process_frame

func buffs_without(key: String) -> int:
	var held: Array=users.wars.map(func(war: RefCounted) -> String:return war.state.owner)
	for war: RefCounted in users.wars:war.state.owner=WAR.KEEPER.id
	var total: int=world._active_item_buff_total(key)
	for index: int in held.size():users.wars[index].state.owner=held[index]
	return total

func fee(kent: RefCounted,giran: RefCounted,aden: RefCounted) -> void:
	var start: int=SUNDAY+RULES.WEEK
	clock(start-7200)
	check(giran.rules().name=="기란 성" and giran.rules().cost==10000 and giran.wallet()==COIN and giran.rules().objects.size()==6 and giran.rules().title=="기란 성주" and giran.rules().inner.land==45204,"기란 성's original rows: %s"%[giran.rules().get("objects",{}).keys()])
	check(aden.rules().name=="아덴 성" and aden.rules().objects.size()==8 and aden.rules().inner.land==47311 and aden.rules().objects.crister.hp==800,"아덴 성's original rows: %s"%[aden.rules().get("objects",{}).keys()])
	check(giran.declare_problem().contains("19:00부터") and kent.declare_problem().contains("다음 공성"),"켄트 성 is not this Sunday's: "+kent.declare_problem())
	clock(start-1800)
	check(users.shown_war()==giran,"the screen tells about 기란 성")
	world.inventory.erase(COIN)
	check(giran.declare_problem()=="선포 비용 명예 코인 10000 부족","the fee is in coins: "+giran.declare_problem())
	world.inventory[COIN]=10050
	var gold: int=world.gold
	check(giran.declare().ok and int(world.inventory[COIN])==50 and world.gold==gold and giran.state.paid==10000,"declared for 10,000 coins")
	check(giran.withdraw().ok and int(world.inventory[COIN])==10050 and world.gold==gold,"taken back, the coins return")
	kent.state.owner=WAR.PLAYER_SIDE
	check(giran.cost()==0 and giran.declare().ok and int(world.inventory[COIN])==10050,"whoever holds another castle declares without a fee")
	giran.withdraw()
	kent.state.owner=WAR.KEEPER.id
	var file: Variant=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(file is Dictionary and int(file.inventory.get(COIN,0))==10050,"and the save agrees")
	# 아덴 성: only for 기란 성's holder.
	clock(SUNDAY+4*RULES.WEEK-1800)
	check(aden.declare_problem()=="기란 성의 성주만 선포할 수 있습니다","아덴 성 is refused without 기란 성: "+aden.declare_problem())
	# A Sunday of the old weekly calendar.
	kent.state=WAR.fresh()
	kent.state.declared=start
	kent.state.paid=10000
	kent.state.seen=SUNDAY
	gold=world.gold
	clock(start-86400)
	check(int(kent.state.declared)==0 and world.gold==gold+10000,"a 켄트 성 declaration for a Sunday that is 기란 성's now gives the fee back")
	# The same, opened again only in the next hour of 켄트 성's own.
	kent.state=WAR.fresh()
	kent.state.declared=start
	kent.state.paid=10000
	kent.state.seen=SUNDAY
	gold=world.gold
	clock(SUNDAY+2*RULES.WEEK-1800)
	check(int(kent.state.declared)==0 and world.gold==gold+10000 and not kent.declare_problem().contains("이미"),"also when the game is opened next in 켄트 성's own hour: "+kent.declare_problem())
	kent.state=WAR.fresh()
	two_crowns(kent,aden)
	clock(start-1800)
	check(giran.declare().ok and int(world.inventory[COIN])==50,"declared for the siege below")

## With two crowns out of reach the screen counts the one that is lost first.
func two_crowns(kent: RefCounted,aden: RefCounted) -> void:
	var at: int=SUNDAY+4*RULES.WEEK
	users.state.now_override=at+500
	for war: RefCounted in [kent,aden]:
		var hp: Dictionary={}
		for kind: String in war.solid():hp[kind]=1
		war.state.war={"start":at,"ends":at+3000,"since":at+300,"there":at+(480 if war==kent else 340),"holder":WAR.PLAYER_SIDE,"taken":true,"crown":false,"fought":true,"income":0,"hp":hp}
	check(kent.away_left()==160 and aden.away_left()==20 and users.shown_war()==aden,"아덴 성's 20 seconds before 켄트 성's 160")
	users.show_sieges()
	check(str(world.hud.find_child("KentWarAway",true,false).text if world.hud.find_child("KentWarAway",true,false)!=null else "").contains("0분 20초"),"and the strip says it")
	for war: RefCounted in [kent,aden]:war.state=WAR.fresh()
	users.show_sieges()

## The whole course of one castle.
func siege(war: RefCounted,start: int) -> void:
	var own: Dictionary=war.rules()
	var title: String=own.name
	clock(start)
	if not check(war.running() and not war.active() and users.siege_war()==war,"%s: the siege runs"%title):return
	var gold: int=world.gold
	var moved: Dictionary=await war.travel("center")
	world.set_process(false)
	world.player.set_physics_process(false)
	await frames(10)
	if not check(moved.ok and world.gold==gold-3000 and land()==war.land(),"%s: moved to its own ground for 3,000: %s"%[title,moved.reason]):return
	clock(start+2)
	if not check(war.active() and war.placed(),"%s: the siege stands"%title):return
	for kind: String in war.solid():
		var object: Variant=war.objects.get(kind)
		check(is_instance_valid(object) and is_instance_valid(object.source_m_view) and object.source_m_view.visible,"%s %s has its original body: %s"%[title,war.title_of(kind),object.source_m_view.selection_status.get("reason","") if is_instance_valid(object) and is_instance_valid(object.source_m_view) else "none"])
	check(world.death_recovery.death_policy().exempt,"%s: nothing is lost on dying here"%title)
	var placed: Array=placed_classes()
	check((placed.is_empty() if war.castle==RULES.ADEN else placed.size()>=6) and not placed.any(func(npc: int) -> bool:return str(RULES.SOURCE.row("NpcClass",npc).Name).begins_with("[공성전]")),"%s: its own monsters outside, no legion of a 공성 병기: %s"%[title,placed])
	ground(war)
	var held: Array=RULES.SOURCE.related("LandAttribute","LandID",land()).filter(func(row: Dictionary) -> bool:return int(row.Value)!=0).map(func(row: Dictionary) -> String:return str(RULES.SOURCE.row("LandAttributeType",int(row.LandAttributeTypeID)).Name)).filter(func(rule: String) -> bool:return not RESUME.has(rule))
	check(held.is_empty(),"%s: a game closed here opens here again: %s"%[title,held])
	# Outer gate, inner gate, seals, tower: nothing before its turn.
	var tower: Node=war.objects.tower
	var full: int=tower.hp
	tower.take_damage(5000)
	check(tower.hp==full and not war.may_hit(war.objects[war.plan.layers[1][0]],false),"%s: neither the tower nor the inner gate at first"%title)
	var outside: Node=users.actors.values().filter(func(actor: Node) -> bool:return actor.get_meta(WAR.SIDE,"")=="ally")[0]
	check(war.plan.layers[0].has(war._objective(outside).siege_kind),"%s: the clan strikes an outer gate"%title)
	break_object(war,war.plan.layers[0][0])
	check(war.plan.layers[1].has(war._objective(outside).siege_kind),"%s: then an inner one"%title)
	route(war,war.plan.layers[0][0],"")
	break_object(war,war.plan.layers[1][0])
	# Through every outer gate, each broken alone, and every inner one.
	var hp: Dictionary=war.state.war.hp.duplicate()
	for outer: String in war.plan.layers[0]:
		for inner: String in war.plan.layers[1]:
			for kind: String in war.gates():war.state.war.hp[kind]=0 if kind in [outer,inner] else 1
			war._close_gates()
			route(war,outer,inner)
	war.state.war.hp=hp
	war._close_gates()
	if not war.plan.seals.is_empty():
		var before: int=world._active_item_buff_total("melee_damage")
		check(war.plan.seals.has(war._objective(outside).siege_kind),"%s: then a seal"%title)
		for seal: String in war.plan.seals:
			tower.take_damage(5000)
			check(tower.hp==full,"%s: the tower holds while %s stands"%[title,war.title_of(seal)])
			break_object(war,seal)
			check(world._active_item_buff_total("melee_damage")==before+10 and world._active_item_buff_total("magic_accuracy")>=5,"%s: its 기운 is +10 once"%title)
	check(war._objective(outside)==tower,"%s: at last the tower"%title)
	break_object(war,"tower")
	check(war.state.war.crown and not war.crown_here(),"%s: the crown lies inside"%title)
	await at_cell(own.objects.tower.cell+Vector2i(1,2))
	check(war.crown_here(),"%s: the window offers it beside the tower: %s"%[title,war.player_cell()])
	var taken: Dictionary=war.claim()
	stand()
	check(taken.ok and war.player_holds() and war.solid().all(func(kind: String) -> bool:return int(war.state.war.hp[kind])==int(own.objects[kind].hp)),"%s: taken, and everything stands again: %s"%[title,taken.reason])
	check(war.seal_value("melee_damage")==0,"%s: the 기운 ends with it"%title)
	var file: Variant=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(file is Dictionary and str(file.ai_users[war.key].war.holder)==WAR.PLAYER_SIDE,"%s: saved under its own name"%title)
	clock(start+2+1201)
	check(not war.running() and war.owned() and war.state.last.reason=="면류관 수호","%s: held 20 minutes, it is the player's"%title)
	for _i: int in 1800:
		if land()!=war.land() and not world.player.movement_locked:break
		war._leave_ground()
		await process_frame
	check(land()!=war.land(),"%s: and the ground closes behind"%title)
	await frames(10)
	var inside: Dictionary=await war.enter_inner()
	world.set_process(false)
	await frames(5)
	check(inside.ok and land()==own.inner.land,"%s: the holder's inner castle: %s"%[title,inside.reason])
	world.inventory["다이아"]=10000
	for offer: int in SHOP.CASTLES[war.castle]:
		var quote: Dictionary=world.source_shop.quote(offer)
		var bought: Dictionary=world.source_shop.buy(offer,1,world.source_shop.Delivery.BAG_OR_BOX) if quote.ok else quote
		check(bought.get("ok",false) and str(quote.get("name","")).begins_with(title) and str(world.source_shop.quote(offer).get("reason","")).contains("한도"),"%s: 전리품 %d is bought once a day: %s"%[title,offer,bought.get("reason","")])
		if bought.get("ok",false):await opened(str(quote.name))
	war.state.owner=WAR.KEEPER.id
	for offer: int in SHOP.CASTLES[war.castle]:check(SHOP.refusal(world,offer).begins_with(title),"%s: and for nobody else"%title)
	war.state.owner=WAR.PLAYER_SIDE
	world.hud.open_kent_castle523(war.castle)
	await frames(3)
	check(world.hud.workspace.find_child("CastleOffer_%d"%SHOP.CASTLES[war.castle][0],true,false)!=null or world.hud.workspace.find_child("KentCastlePanel",true,false)!=null,"%s: the page of its benefits"%title)
	world.hud._close_workspace()

## The NpcClasses the field itself places on this ground.
func placed_classes() -> Array:
	var out: Dictionary={}
	for region: Dictionary in world.field_population.slots.map(func(slot: Dictionary) -> Dictionary:return slot.region):out[int(CATALOG.parse_key(str(region.get("source_m_key",""))).get("npc_id",0))]=true
	return out.keys()

## The box of the castle opens and gives something.
func opened(name: String) -> void:
	var held: Dictionary=world.inventory.duplicate()
	var key: String=""
	for entry: String in held:if entry.contains(name):key=entry
	if not check(not key.is_empty(),"%s is in the bag"%name):return
	world.hud.message_label.text=""
	await world._activate_inventory_input(key)
	await frames(3)
	var got: Array=world.inventory.keys().filter(func(entry: String) -> bool:return int(world.inventory[entry])>int(held.get(entry,0)))
	evidence[name]=got
	check(int(world.inventory.get(key,0))<int(held[key]) and not got.is_empty(),"%s opens: %s %s"%[name,got,world.hud.message_label.text])

## The wards of castle_rules.gd are the walls of the real map.
func ground(war: RefCounted) -> void:
	var own: Dictionary=war.rules()
	var ward:=func(cell: Vector2i) -> int:return RULES.ward(own,Vector2(cell))
	check(["left","center","right","gate","tower"].map(func(place: String) -> int:return ward.call(own.places[place]))==[0,0,0,1,2],"%s: the camps outside, the holder's places inside"%own.name)
	var field: Object=world.field_map
	var origin: Vector2i=field.coordinates.origin
	var area:=Rect2i(own.zone).grow(20)
	# Everything one can walk to from the middle camp with all gates shut.
	var seen: Dictionary={own.places.center:true}
	var queue: Array=[own.places.center]
	var at: int=0
	while at<queue.size():
		var cell: Vector2i=queue[at]
		at+=1
		for heading: int in 8:
			var next: Vector2i=cell+field.DIRECTIONS[heading]
			if seen.has(next) or not area.has_point(next) or not field.can_step(cell-origin,heading):continue
			seen[next]=true
			queue.append(next)
	check(queue.size()>2000 and queue.all(func(cell: Vector2i) -> bool:return ward.call(cell)==0),"%s: nobody walks past the shut gates (%d cells)"%[own.name,queue.size()])
	for kind: String in war.plan.layers[0]:
		check(seen.has(own.objects[kind].cell+war.plan.front[kind]),"%s %s is reached from outside"%[own.name,war.title_of(kind)])
	evidence[own.name]=queue.size()

## An attacker's way through the broken gates, step by step (way()).
func route(war: RefCounted,first: String,second: String) -> void:
	var own: Dictionary=war.rules()
	var field: Object=world.field_map
	var ally: Node=users.actors.values().filter(func(actor: Node) -> bool:return actor.get_meta(WAR.SIDE,"")=="ally")[0]
	var stood: Vector2=ally.global_position
	var goal: Vector2=war.cell_point(own.objects.tower.cell+Vector2i(1,2)) if not second.is_empty() else war.cell_point(own.places.gate)
	for camp: String in ["left","center","right"]:
		var start: Dictionary=field.nearest_clear_point(war.cell_point(own.places[camp]),12)
		ally.global_position=start.position
		var steps: int=0
		var gone: bool=true
		while steps<16 and gone:
			var next: Vector2=war.way(ally,goal)
			# As far as an AI user looks (monster.gd _move_toward).
			field.path_search_limit_override=MONSTER.PATH_SEARCH_NODES
			gone=next.distance_to(ally.global_position)<1.0 or field.line_clear(ally.global_position,next) or not field.path(ally.global_position,next).is_empty()
			field.path_search_limit_override=-1
			if gone:ally.global_position=next
			steps+=1
			if ally.global_position==goal:break
		check(gone and ally.global_position==goal,"%s: from the %s camp through %s %s: %d steps to %s"%[own.name,camp,first,second,steps,field.coordinates.to_source(ally.global_position)])
	ally.global_position=stood

func saved(giran: RefCounted,aden: RefCounted) -> void:
	var held: Dictionary=users.export_state()
	check(held.has("giran_castle") and held.has("aden_castle"),"each castle has its own entry")
	var again:=WAR.new(users,RULES.ADEN)
	again.import_state(JSON.parse_string(JSON.stringify(held.aden_castle)))
	check(JSON.parse_string(JSON.stringify(again.export_state()))==JSON.parse_string(JSON.stringify(aden.export_state())) and giran.export_state().owner==WAR.PLAYER_SIDE,"and opens again as it was")
