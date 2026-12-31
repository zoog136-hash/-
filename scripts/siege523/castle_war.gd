extends RefCounted
## The siege of one castle (castle_rules.gd CASTLES; 켄트 성 is the first): the
## original course for one player (user decisions 2026-12-23). Declare in the hour before Sunday 20:00, break a gate, break the
## 수호탑, take the 면류관 untransformed, hold it 20 minutes (or 30 while the
## castle's own holder keeps it), at most 50 minutes; the holder owns the castle.
## When the crown changes hands the gates and the tower stand again and everyone
## but the new holder's side is put outside. AI users stand in for the clans.
##
## Original: places, objects, HP, cost, level, times, words (castle_rules.gd).
## TWILIGHT: a hit takes 1 HP (siege_object.gd); the sides' size and return;
## 붉은 기사단 holds the castle first (the original's keeper of a castle whose
## siege was void); a Sunday the player is not in the game opens no siege, the
## castle stays with its owner and a paid declaration is returned.
const RULES = preload("res://scripts/siege523/castle_rules.gd")
const VIEW = preload("res://scripts/siege523/siege_object_view.gd")
const OBJECT = preload("res://scripts/siege523/siege_object.gd")
const MAP_LOADING = preload("res://scripts/boot/dungeon_loading.gd")
const STRIP = preload("res://scripts/siege523/castle_war_hud.gd")
## On every gate, tower and guard of a siege.
const MARK: String = "castle_siege"
## Side mark of an AI user, shared with the practice siege: "ally" fights with
## the player, "guard" against.
const SIDE: String = "kent_siege"
const PLAYER_SIDE: String = "player"
const KEEPER: Dictionary = {"id":"red_knights","name":"붉은 기사단","color":"c2453a"}
const ALLIES: int = 4
const ENEMIES: int = 6
## UITextData_Korean: "{0} 혈맹이 ...의 기운을 획득하였습니다."
const SEAL_WORDS: Dictionary = {"jow":53278,"gillian":53288,"atun":53298,"crister":53308}
## Cells between a wall and the corner one walks round.
const CORNER: float = 7.0
const RETURN_SECONDS: int = 30
## How long the crown stays with a player who took it and left the castle (long
## enough to die, rise and travel back). An owner who stays away is another case.
const AWAY_SECONDS: int = 180
const CROWN_REACH: float = 110.0
const AI_CROWN_SECONDS: float = 5.0
const SIGHT: float = 420.0
## Cells around the siege zone in which its objects and people are placed.
const ZONE_MARGIN: int = 24

var owner_ref: WeakRef
var castle: int = RULES.KENT
## castle_rules.gd CASTLES: what the tables do not tell of this castle.
var plan: Dictionary = {}
## The castle's own entry in the save.
var key: String: get = _key
var state: Dictionary = fresh()
var mounted: bool = false
var waiting: bool = false
var objects: Dictionary = {}
var guards: Array = []
var flags: Array = []
var _field: Object = null
var _roles: Dictionary = {}
var _back_at: Dictionary = {}
var _second: int = -1
var _taking: float = 0.0
## What is still to be put on the ground: one body a frame, so that the start
## is not one long frame (measured on a PC: 334 ms for all of it at once).
var _to_place: Array[Callable] = []
var _announced: String = ""
var _strip: Control = null
var _told_seal: int = 0
var _corners: Dictionary = {}

func _init(owner: RefCounted, id: int = RULES.KENT) -> void:
	owner_ref = weakref(owner)
	castle = id
	plan = RULES.CASTLES[id]

func _key() -> String: return plan.key

## The original castle; {} = its tables cannot be read.
func rules() -> Dictionary: return RULES.data(castle)
func land() -> int: return int(plan.land)
func start_of(at: int) -> int: return RULES.start_of(at,castle)
func period() -> int: return RULES.period(castle)
func title_of(kind: String) -> String: return plan.titles[kind]
## Gates, seals and tower by name, also without the tables (a save is read then too).
func solid() -> Array:
	var out: Array = []
	for layer: Array in plan.layers: out.append_array(layer)
	return out+plan.seals+["tower"]
func gates() -> Array: return solid().slice(0,-1-plan.seals.size())

static func fresh() -> Dictionary:
	return {"schema":1,"owner":KEEPER.id,"declared":0,"paid":0,"defended":0,"seen":0,"last":{},"war":{}}

func service() -> Object: return owner_ref.get_ref()
func world() -> Node: return service().world if service() != null else null
func now() -> int: return int(service().state.now())
func running() -> bool: return not state.war.is_empty()
func preparing() -> bool: return RULES.phase(now(),3000,castle) == "prepare" and (owned() or may_declare())
## A siege the player came to win, not one of an own castle.
func attacking() -> bool: return running() and int(state.declared) > 0
## No loss on dying here (UITextData_Korean 20132).
func death_exempt() -> bool: return mounted and plan.death_exempt
## True while the battle itself is on this field: the AI users belong to it.
func active() -> bool: return mounted

static func whole(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) and float(value) >= 0.0 and float(value) < 9007199254740991.0

# ------------------------------------------------------------------ save

func export_state() -> Dictionary:
	return {} if state == fresh() else state.duplicate(true)

func import_state(raw: Variant) -> void:
	unmount()
	state = fresh()
	_second = -1
	if not raw is Dictionary or int(raw.get("schema",0)) != 1: return
	if str(raw.get("owner","")) in [KEEPER.id,PLAYER_SIDE]: state.owner = str(raw.owner)
	for field: String in ["declared","paid","defended","seen"]:
		if whole(raw.get(field)): state[field] = int(raw[field])
	if raw.get("last") is Dictionary: state.last = (raw.last as Dictionary).duplicate(true)
	var war: Variant = raw.get("war")
	if not war is Dictionary or war.is_empty() or not war.get("hp") is Dictionary: return
	if not str(war.get("holder","")) in [KEEPER.id,PLAYER_SIDE]: return
	for field: String in ["start","ends","since","there"]:
		if not whole(war.get(field)): return
	for kind: String in solid():
		if not whole(war.hp.get(kind)): return
	state.war = {"start":int(war.start),"ends":int(war.ends),"since":int(war.since),"there":int(war.there),"holder":str(war.holder),"taken":war.get("taken")==true,"crown":war.get("crown")==true,"fought":war.get("fought")==true,"income":int(war.income) if whole(war.get("income")) else 0,"hp":{}}
	for kind: String in solid(): state.war.hp[kind] = int(war.hp[kind])

func _save(overrides: Dictionary = {}) -> bool:
	return world()._save_game(true,overrides) == OK

# ------------------------------------------------------------------ words

func side_name(side: String) -> String:
	if side == PLAYER_SIDE:
		var name: String = str(service().clan_display(service().PLAYER_CLAN).get("name",""))
		return name if not name.is_empty() else "내 혈맹"
	return KEEPER.name

func _say(text: String) -> void:
	service()._message(text)
	if world().get("hud") != null: world().hud.append_log("공성 · " + text)

func has_clan() -> bool:
	var clan: Variant = world().get("clan523")
	return clan != null and clan.has_clan()

# ------------------------------------------------------------------ declaration

## Why the player cannot declare now ("" = can).
func declare_problem() -> String:
	var own: Dictionary = rules()
	if own.is_empty(): return "원본 공성 정보를 확인할 수 없습니다"
	var phase: String = RULES.phase(now(),own.seconds,castle)
	if phase == "war": return RULES.text("UIErrorTextData_Korean",4771,"공성전 진행 시간 동안에는 공성 선포를 할 수 없습니다.")
	if state.owner == PLAYER_SIDE: return "%s의 성주는 선포할 수 없습니다 · 공성 시간에 성을 지키세요" % own.name
	if int(state.declared) > 0: return "이미 선포했습니다"
	if phase != "prepare": return "선포는 %s 할 수 있습니다%s" % [RULES.declare_hours(castle),"" if period() == RULES.WEEK else " · 다음 공성 %s 뒤" % RULES.clock(RULES.next_start(now(),own.seconds,castle)-now())]
	if not has_clan(): return "혈맹을 만든 뒤 선포할 수 있습니다"
	if not may_declare(): return "%s의 성주만 선포할 수 있습니다" % RULES.data(int(own.needs_castle)).get("name","성")
	if int(world().level) < int(own.level): return "%d레벨 이상부터 선포할 수 있습니다" % own.level
	if not service().enabled(): return "AI 유저를 켜야 공성전을 할 수 있습니다"
	if purse() < cost(): return "선포 비용 %s %d 부족" % [wallet_name(),cost()]
	return ""

func may_declare() -> bool: return int(plan.needs_castle) == 0 or service().owns_castle(int(plan.needs_castle))

## What a declaration costs the player now, and from which purse.
func cost() -> int: return 0 if rules().get("owner_free") == true and service().owns_castle() else int(rules().get("cost",0))
func wallet() -> String: return str(rules().get("wallet",""))
func wallet_name() -> String: return "아데나" if wallet().is_empty() else wallet()
func purse() -> int: return int(world().gold) if wallet().is_empty() else int(world().inventory.get(wallet(),0))

## Saves the war with `amount` more in the purse (less than nothing: paid); the
## purse changes only with the save.
func _settle(amount: int) -> bool:
	var w: Node = world()
	if wallet().is_empty():
		if not _save({"gold":int(w.gold)+amount}): return false
		w.gold += amount
	else:
		var bag: Dictionary = w.inventory.duplicate(true)
		bag[wallet()] = purse()+amount
		if int(bag[wallet()]) <= 0: bag.erase(wallet())
		if not _save({"inventory":bag}): return false
		w.inventory = bag
		w.hud.refresh_inventory(bag)
	w._update_hud("castle_war._settle")
	return true

func declare() -> Dictionary:
	var problem: String = declare_problem()
	if not problem.is_empty(): return {"ok":false,"reason":problem}
	var own: Dictionary = rules()
	var previous: Dictionary = state.duplicate(true)
	var price: int = cost()
	state.declared = start_of(now())
	state.paid = price
	state.seen = int(state.declared) - period()
	if not _settle(-price):
		state = previous
		return {"ok":false,"reason":"선포 저장 실패 · %s 보존" % wallet_name()}
	return {"ok":true,"reason":RULES.text("UITextData_Korean",19323,"{0} 혈맹이 {1}에 공성 선포를 했습니다.",[side_name(PLAYER_SIDE),own.name])}

## A declaration can be taken back until the siege starts; the cost returns.
func withdraw() -> Dictionary:
	if int(state.declared) <= 0 or running(): return {"ok":false,"reason":"취소할 선포가 없습니다"}
	if not _refund(): return {"ok":false,"reason":RULES.text("UIErrorTextData_Korean",4841,"공성 선포 취소를 실패했습니다.")}
	return {"ok":true,"reason":RULES.text("UITextData_Korean",19333,"{0} 혈맹이 {1} 공성 선포를 취소했습니다.",[side_name(PLAYER_SIDE),rules().get("name","성")])}

func _refund() -> bool:
	var previous: Dictionary = state.duplicate(true)
	var back: int = int(state.paid)
	state.declared = 0
	state.paid = 0
	if _settle(back): return true
	state = previous
	return false

# ------------------------------------------------------------------ calendar

## Called every frame by the AI user service. Rule steps run once a second.
func tick(delta: float) -> void:
	if world() == null or world().field_map == null or not is_instance_valid(world().player): return
	if mounted: _battle(delta)
	var at: int = now()
	if at == _second: return
	_second = at
	_rules_step(at)
	_leave_inner()
	_leave_ground()
	_show_strip()

func _rules_step(at: int) -> void:
	var start: int = start_of(at)
	# Nothing to do for a player without part in a siege: the tables stay closed.
	if not running() and int(state.declared) == 0 and state.owner != PLAYER_SIDE and (at >= start or not has_clan()): return
	var own: Dictionary = rules()
	if own.is_empty(): return
	if int(state.seen) == 0: state.seen = start - period() if at < start + int(own.seconds) else start
	# A clock that was once ahead must not close the coming Sundays.
	elif int(state.seen) > start and not running(): state.seen = start - period() if at < start + int(own.seconds) else start
	# Declared for a Sunday the castle's calendar no longer has, or by a clock ahead.
	var moved: bool = int(state.declared) > 0 and start_of(int(state.declared)) != int(state.declared)
	if (moved or int(state.declared) > start) and not running():
		if not _refund(): return
		if moved: _say("%s 공성 일정이 바뀌어 선포 비용을 돌려받았습니다 · %s" % [own.name,RULES.when(castle)])
	if running():
		var hold: int = int(own.take if state.war.taken else own.keep)
		if mounted: state.war.there = at
		elif state.war.taken and player_holds() and mini(at,mini(int(state.war.ends),int(state.war.since)+hold)) - int(state.war.there) > AWAY_SECONDS:
			_say("성을 비워 면류관을 빼앗겼습니다")
			_take(str(KEEPER.id))
			return
		if at >= int(state.war.ends) or at < int(state.war.start)-RULES.PREPARE_SECONDS: _finish("시간 종료")
		elif at - int(state.war.since) >= hold: _finish("면류관 수호")
		else: _place()
		return
	# A Sunday that ended without a siege here.
	if at >= start + int(own.seconds) and int(state.seen) < start or int(state.seen) < start - period(): _missed(start,at,own)
	if RULES.phase(at,own.seconds,castle) == "war" and int(state.seen) < start and (int(state.declared) == start or state.owner == PLAYER_SIDE): _open(start,own)
	elif at < start and _announced != str(start):
		_announced = str(start)
		if state.owner == PLAYER_SIDE: _say("%s 공성 준비 시간입니다 · %s 뒤 성을 지키세요" % [own.name,RULES.clock(start-at)])
		elif has_clan() and int(state.declared) == 0 and may_declare(): _say("%s 공성 선포 시간입니다 · %s까지 (메뉴 → 성 관리)" % [own.name,RULES.hour(int(plan.start))])

func _missed(start: int, at: int, own: Dictionary) -> void:
	var ended: int = start if at >= start + int(own.seconds) else start - period()
	if int(state.declared) > 0 and int(state.declared) <= ended:
		if not _refund(): return
		_say("지난 %s 공성은 열리지 않았습니다 · 선포 비용을 돌려받았습니다" % own.name)
	elif state.owner == PLAYER_SIDE: _say("지난 %s 공성은 열리지 않았습니다 · 성은 그대로입니다" % own.name)
	state.seen = ended

func _open(start: int, own: Dictionary) -> void:
	if not service().enabled() or not has_clan(): return
	var previous: Dictionary = state.duplicate(true)
	state.war = {"start":start,"ends":start+int(own.seconds),"since":now(),"there":now(),"holder":state.owner,"taken":false,"crown":false,"fought":false,"income":int(state.paid) if wallet().is_empty() else 0,"hp":{}}
	for kind: String in solid(): state.war.hp[kind] = int(own.objects[kind].hp)
	state.seen = start
	if not _save():
		state = previous
		return
	_say("%s 공성전이 시작되었습니다 · %s" % [own.name,"성을 지키세요" if state.owner == PLAYER_SIDE else "성문을 돌파하세요"])
	_place()

func _finish(reason: String) -> void:
	var previous: Dictionary = state.duplicate(true)
	var own: Dictionary = rules()
	var winner: String = str(state.war.holder)
	# Staying away from the own siege keeps the castle, but is no defence.
	# The original counts a defence only when the crown was never lost.
	if winner != state.owner or state.war.taken: state.defended = 0
	elif state.war.fought: state.defended = int(state.defended)+1
	# 전쟁 수입: what this siege cost goes to the side that won it.
	var income: int = int(state.war.income) if winner == PLAYER_SIDE else 0
	state.last = {"at":now(),"winner":winner,"before":state.owner,"reason":reason}
	state.owner = winner
	state.declared = 0
	state.paid = 0
	state.war = {}
	if not _save({"gold":int(world().gold)+income} if income > 0 else {}):
		state = previous
		return
	unmount()
	if _screen() != null: _screen().show_siege_end(RULES.text("UITextData_Korean",19293,"{0} 혈맹이 {1} 공성전에 승리하였습니다.",[side_name(winner),own.get("name","성")]))
	if income > 0:
		world().gold += income
		world()._update_hud("castle_war._finish")
	_say("%s 공성전 종료 · %s 혈맹이 성을 차지했습니다%s" % [own.get("name","성"),side_name(winner)," · 전쟁 수입 %d 아데나" % income if income > 0 else ""])

# ------------------------------------------------------------------ the ground

func zone() -> Rect2i: return (rules().get("zone",Rect2i()) as Rect2i).grow(ZONE_MARGIN)

func cell_point(cell: Vector2i) -> Vector2: return world().field_map.coordinates.to_world(Vector2(cell))

func player_cell() -> Vector2i: return Vector2i(world().field_map.coordinates.to_source(world().player.global_position).floor())

func _here() -> bool:
	var w: Node = world()
	return w.current523_aden_source_active() and int(w.field_map.data.get("source_land_id",-1)) == land() and w.field_map.has_method("set_closed_cells") and zone().has_point(player_cell())

## While this siege runs, the player stands on the original's own siege ground:
## SiegeZoneData as it is, without the margin of zone().
func on_siege_ground() -> bool:
	if not running() or world().field_map == null or int(world().field_map.data.get("source_land_id",-1)) != land() or not world().current523_aden_source_active(): return false
	return (rules().get("zone",Rect2i()) as Rect2i).has_point(player_cell())

## Puts the siege on the ground while the player is there, and takes it away
## when the player leaves; the war itself goes on by the clock.
func _place() -> void:
	if mounted and (not is_same(_field,world().field_map) or not _here()): unmount()
	elif not mounted and running() and _here() and int(world().hp) > 0:
		# A raid that already runs here keeps its own people until it ends.
		if service().raid.active().is_empty(): mount()

## The map is being replaced: its nodes go with it.
func leave_map() -> void:
	if mounted: unmount()

func mount() -> void:
	var s: Object = service()
	s.clear_actors()
	mounted = true
	state.war.fought = true
	waiting = false
	_field = world().field_map
	_corners.clear()
	_back_at.clear()
	_taking = 0.0
	var own: Dictionary = rules()
	_close_gates()
	# Whoever walked in before the start does not begin behind the closed gates.
	if not player_holds() and not _open_between(0,_ward(world().player)) and _field.path(world().player.global_position,cell_point(own.places.center)).is_empty(): _put_player(cell_point(own.places.center))
	_to_place.clear()
	for kind: String in solid(): _to_place.append(_raise.bind(kind))
	_gather()
	if state.war.holder != PLAYER_SIDE and not state.war.taken:
		for post: Dictionary in own.guards: _to_place.append(_post_guard.bind(post))
	for flag: Dictionary in own.flags: _to_place.append(_plant.bind(flag))

	if not (Engine.get_main_loop() as SceneTree).process_frame.is_connected(_place_next): (Engine.get_main_loop() as SceneTree).process_frame.connect(_place_next)

## The service ticks once a second; the bodies come every frame.
func _place_next() -> void:
	if not mounted or world() == null or not is_same(_field,world().field_map): _to_place.clear()
	if not _to_place.is_empty(): (_to_place.pop_front() as Callable).call()
	var frame: Signal = (Engine.get_main_loop() as SceneTree).process_frame
	if _to_place.is_empty() and frame.is_connected(_place_next): frame.disconnect(_place_next)

## True once everything stands.
func placed() -> bool: return mounted and _to_place.is_empty()

func _plant(flag: Dictionary) -> void:
	var view := VIEW.new()
	if not view.configure_object(int(flag.npc)):
		view.free()
		return
	view.position = world().monsters_root.to_local(cell_point(flag.cell))
	world().monsters_root.add_child(view)
	flags.append(view)

func unmount() -> void:
	if not mounted: return
	mounted = false
	_place_next()
	for object: Variant in objects.values() + guards + flags:
		if not is_instance_valid(object): continue
		if world().get("selected_monster") == object: world().selected_monster = null
		if object.get_parent() != null: object.get_parent().remove_child(object)
		object.queue_free()
	objects.clear()
	guards.clear()
	flags.clear()
	_roles.clear()
	if is_instance_valid(_field) and _field.has_method("set_closed_cells"): _field.set_closed_cells([])
	_field = null
	service().clear_actors()
	service()._populate_pending = true

func _close_gates() -> void:
	var cells: Array = []
	for kind: String in gates():
		if int(state.war.hp[kind]) <= 0: continue
		var box: Rect2i = rules().objects[kind].box
		for y: int in range(box.position.y,box.end.y):
			for x: int in range(box.position.x,box.end.x): cells.append(Vector2i(x,y))
	_field.set_closed_cells(cells)

## A gate stands on its own closed cells; its body is reached from the cell in
## front of it (west, where the attackers come from).
func _raise(kind: String) -> void:
	var left: int = int(state.war.hp[kind])
	if left <= 0: return
	var own: Dictionary = rules()
	var row: Dictionary = own.objects[kind]
	var stand: Vector2 = cell_point(row.cell + plan.front[kind] if own.gates.has(kind) else row.cell)
	var object: Node = _actor(OBJECT,{"name":"%s %s" % [own.name,title_of(kind)],"lv":1,"hp":int(row.hp)},stand,int(row.npc),cell_point(row.cell)-stand)
	if object == null: return
	object.siege_kind = kind
	object.war = weakref(self)
	object.post = object.global_position
	object.hp = mini(left,int(row.hp))
	object.hp_bar.value = object.hp
	objects[kind] = object

func _actor(script: Script, record: Dictionary, at: Vector2, npc: int, offset: Vector2 = Vector2.ZERO) -> Node:
	var w: Node = world()
	var actor: Node = w.MONSTER_SCENE.instantiate()
	if script != null: actor.set_script(script)
	actor.position = w.monsters_root.to_local(at)
	w.monsters_root.add_child(actor)
	var data: Dictionary = {"source":MARK,"atk":0,"ac":0,"mr":0,"drop":[],"exp":0,"gold":0,"speed":0,"attack_type":"melee"}
	data.merge(record,true)
	if not actor.setup(data,w.player,w,null):
		actor.queue_free()
		return null
	actor.set_meta("summoned",true)
	actor.set_meta(MARK,true)
	actor.social_alert_cooldown = 1.0e9
	actor.sprite.hide()
	if is_instance_valid(actor.species_visual): actor.species_visual.hide()
	if actor.has_node("GroundShadow"): actor.get_node("GroundShadow").hide()
	var view := VIEW.new()
	if view.configure_object(npc):
		view.position = offset
		actor.source_m_view = view
		actor.add_child(view)
		actor.motion.profile.death_duration = maxf(actor.motion.profile.death_duration,view.duration("death"))
	else:
		print("SIEGE_VIEW_MISSING npc=%d %s" % [npc,view.selection_status.get("reason","")])
		view.free()
	actor.name_label.text = str(record.name)
	actor.name_label.show()
	actor.hp_bar.show()
	actor.selected.connect(w._select_monster)
	return actor

## One of the two 근위병 of the original gate posts (level 50, their own stats).
## A guard whose body cannot be drawn (a phone without the add-on that holds it)
## is not posted: nobody is struck by someone unseen.
func _post_guard(post: Dictionary, npc_id: int = 0) -> void:
	var original: int = int(rules().guard_npc)
	if npc_id == 0: npc_id = original
	var npc: Dictionary = RULES.SOURCE.row("NpcClass",npc_id)
	var hit: Dictionary = {}
	for row: Dictionary in RULES.SOURCE.related("NpcAttack","NpcClassID",original):
		if row.get("IsSpell") != true: hit = row; break
	var attack: int = int(round(float(hit.get("DiceCount",0))*(float(hit.get("DiceSpots",0))+1.0)/2.0+float(hit.get("DiceBonus",0))))
	var guard: Node = _actor(null,{"name":"근위병","lv":int(post.level),"hp":int(npc.get("HP",1)),"atk":maxi(1,attack),"ac":int(npc.get("AC",0)),"mr":int(npc.get("MR",0)),"speed":70,"ai":{"aggressive":true}},cell_point(post.cell),npc_id)
	if guard == null: return
	if not is_instance_valid(guard.source_m_view):
		world().monsters_root.remove_child(guard)
		guard.queue_free()
		return
	guard.set_meta(SIDE,"guard")
	guard.local_power = true
	guard.home_position = guard.global_position
	guard.player_hit.connect(world()._on_player_hit)
	guard.died.connect(world()._on_monster_died)
	guards.append(guard)

# ------------------------------------------------------------------ the sides

func player_holds() -> bool: return running() and state.war.holder == PLAYER_SIDE

func _gather() -> void:
	var s: Object = service()
	s.state.ensure_roster(ALLIES+ENEMIES+6,s.player_level(),world().rng)
	var mine: Array = s.state.clan_members()
	var free: Array = []
	var others: Array = []
	for id: String in s.state.state.roster:
		if mine.has(id): continue
		if str(s.state.member(id).get("clan","")).is_empty(): free.append(id)
		else: others.append(id)
	_roles.clear()
	# The player's clan first; a small clan is filled up with clanless users.
	for id: String in (mine+free+others).slice(0,ALLIES): _roles[id] = "ally"
	for id: String in others+free:
		if _roles.values().count("guard") >= ENEMIES: break
		if not _roles.has(id): _roles[id] = "guard"
	for id: String in _roles: _to_place.append(_enter.bind(id))

func _enter(id: String) -> void:
	var holding: bool = (_roles[id] == "ally") == player_holds()
	var place: Vector2i = rules().places["tower" if holding else ["left","center","right"][absi(id.hash())%3]]
	var actor: Variant = service().spawn_member(id,cell_point(place))
	if actor == null:
		_back_at[id] = now()+5
		return
	_back_at.erase(id)
	actor.set_meta(SIDE,_roles[id])
	actor.siege_clan = service().PLAYER_CLAN if _roles[id] == "ally" else str(KEEPER.id)
	actor.refresh_name()

func _battle(delta: float) -> void:
	if not is_same(_field,world().field_map): return
	if not _to_place.is_empty(): return
	for id: String in _roles:
		if service().actors.has(id): continue
		if not _back_at.has(id): _back_at[id] = now()+RETURN_SECONDS
		elif now() >= int(_back_at[id]): _enter(id)
	if not state.war.crown or not player_holds():
		_taking = 0.0
		return
	# The attackers' leader takes the fallen crown after standing at it.
	var there: bool = false
	for actor: Variant in service().actors.values():
		if is_instance_valid(actor) and not actor.dead and actor.get_meta(SIDE,"") == "guard" and actor.global_position.distance_to(crown_point()) <= CROWN_REACH: there = true
	_taking = _taking+delta if there else 0.0
	if _taking >= AI_CROWN_SECONDS: _take(str(KEEPER.id))

func crown_point() -> Vector2: return cell_point(rules().objects.tower.cell)

## Only the side that does not hold the castle strikes its gates and tower.
func may_hit(object: Node, by_ai: bool) -> bool:
	return mounted and running() and not object.dead and (by_ai or not player_holds()) and _reachable(object.siege_kind)

## A gate can be struck once the walls before its own are open, the tower and its
## seals once all are, and the tower after the last seal.
func _reachable(kind: String) -> bool:
	var shut: int = _shut_wall()
	for wall: int in plan.layers.size(): if plan.layers[wall].has(kind): return shut < 0 or shut >= wall
	return shut < 0 and (kind != "tower" or _seals_left().is_empty())

## How many walls lie between `node` and the open ground, where the attackers'
## camps are.
func _ward(node: Node2D) -> int: return RULES.ward(rules(),_field.coordinates.to_source(node.global_position))

## Whether one can walk between two wards: a gate is broken in every wall between.
func _open_between(a: int, b: int) -> bool: return range(mini(a,b),maxi(a,b)).all(_wall_open)

func _wall_open(wall: int) -> bool: return plan.layers[wall].any(func(kind: String) -> bool: return int(state.war.hp[kind]) <= 0)

## The first wall from the outside without a broken gate (-1 = all are open).
func _shut_wall() -> int:
	for wall: int in plan.layers.size(): if not _wall_open(wall): return wall
	return -1

func _seals_left() -> Array: return plan.seals.filter(func(kind: String) -> bool: return int(state.war.hp[kind]) > 0)

## Where to walk first for `goal`: the nearest broken gate of the next wall when
## one is between. A walker looks only a short way ahead (monster.gd
## PATH_SEARCH_NODES), too short from the side camps to the tower. With another
## wall beyond, the way goes on just behind the gate.
func way(actor: Node2D, goal: Vector2) -> Vector2:
	if not mounted or not goal.is_finite(): return goal
	var from: int = _ward(actor)
	var to: int = RULES.ward(rules(),_field.coordinates.to_source(goal))
	if from == to: return _around(actor,goal,from)
	var best: Vector2 = Vector2.INF
	var beyond: Vector2 = goal
	for kind: String in plan.layers[from if from < to else from-1]:
		if int(state.war.hp[kind]) > 0: continue
		var stand: Vector2 = cell_point(rules().objects[kind].cell + plan.front[kind])
		if not best.is_finite() or actor.global_position.distance_squared_to(stand) < actor.global_position.distance_squared_to(best):
			best = stand
			if absi(from-to) > 1: beyond = _behind(kind,from+1) if from < to else stand
	if not best.is_finite(): return goal
	return beyond if (_field.coordinates.to_source(actor.global_position) - _field.coordinates.to_source(best)).length() <= 2.5 else _around(actor,best,from)

## The next wall stands between two gates of it: round its corner first, which a
## walker's search would not find from the one to the other.
func _around(actor: Node2D, goal: Vector2, wall: int) -> Vector2:
	var walls: Array = rules().wards
	if wall >= walls.size(): return goal
	var area: Rect2 = Rect2(walls[wall][0])
	var from: Vector2 = _field.coordinates.to_source(actor.global_position)
	var to: Vector2 = _field.coordinates.to_source(goal)
	if area.has_point(from) or area.has_point(to) or not _crosses(area,from,to): return goal
	var out: Rect2 = area.grow(CORNER)
	var corners: Array[Vector2] = [out.position,Vector2(out.end.x,out.position.y),out.end,Vector2(out.position.x,out.end.y)]
	var best: Vector2 = Vector2.INF
	var least: float = INF
	for index: int in 4:
		if _crosses(area,from,corners[index]) or from.distance_to(corners[index]) <= 3.0: continue
		var rest: float = corners[index].distance_to(to) if not _crosses(area,corners[index],to) else INF
		for step: int in [1,3]:
			var second: Vector2 = corners[(index+step)%4]
			if not _crosses(area,second,to): rest = minf(rest,corners[index].distance_to(second)+second.distance_to(to))
		var length: float = from.distance_to(corners[index])+rest
		if length < least:
			least = length
			best = corners[index]
	if not best.is_finite(): return goal
	if not _corners.has(best):
		var landing: Dictionary = _field.nearest_clear_point(_field.coordinates.to_world(best),10)
		_corners[best] = landing.position if landing.get("ok",false) else goal
	return _corners[best]

static func _crosses(area: Rect2, from: Vector2, to: Vector2) -> bool:
	if area.has_point(from) or area.has_point(to): return true
	var points: Array[Vector2] = [area.position,Vector2(area.end.x,area.position.y),area.end,Vector2(area.position.x,area.end.y)]
	for index: int in 4: if Geometry2D.segment_intersects_segment(from,to,points[index],points[(index+1)%4]) != null: return true
	return false

## The first cell behind a gate that lies in the ward it opens.
func _behind(kind: String, ward: int) -> Vector2:
	var cell: Vector2i = rules().objects[kind].cell
	for _step: int in 8:
		cell -= (plan.front[kind] as Vector2i).sign()
		if RULES.ward(rules(),Vector2(cell)) >= ward: break
	return cell_point(cell)

func broken(object: Node) -> void:
	var kind: String = object.siege_kind
	state.war.hp[kind] = 0
	objects.erase(kind)
	if world().get("selected_monster") == object: world().selected_monster = null
	if kind == "tower":
		state.war.crown = true
		_say("수호탑이 무너졌습니다 · %s" % ("면류관을 지키세요" if player_holds() else "면류관을 획득하세요 (메뉴 → 성 관리)"))
	else:
		_close_gates()
		_say("%s이 무너졌습니다" % title_of(kind))
		if plan.seals.has(kind):
			if not player_holds() and SEAL_WORDS.has(kind): _say(RULES.text("UITextData_Korean",SEAL_WORDS[kind],"{0} 혈맹이 %s의 기운을 획득하였습니다." % title_of(kind).get_slice("의 ",0),[side_name(PLAYER_SIDE)]))
			if _seals_left().is_empty(): _say("수호탑의 결계가 풀렸습니다")
	_save()

## A hit on the tower while its seals stand says why nothing happens.
func tell_seal() -> void:
	if not running() or player_holds() or _shut_wall() >= 0 or _seals_left().is_empty() or now()-_told_seal < 5: return
	_told_seal = now()
	service()._message(RULES.text("UITextData_Korean",53238,"결계가 유지 중인 수호탑은 파괴할 수 없습니다.")+" · 남은 석상 %d" % _seals_left().size())

func crown_problem() -> String:
	var w: Node = world()
	if not mounted or not running() or not state.war.crown: return "아직 면류관이 떨어지지 않았습니다"
	if player_holds(): return RULES.text("UIErrorTextData_Korean",1341,"수성 혈맹은 면류관을 획득할 수 없습니다.")
	if int(w.hp) <= 0: return "사망 상태에서는 획득할 수 없습니다"
	if not (w.equipped_catalog.get("변신",{}) as Dictionary).is_empty(): return RULES.text("UIErrorTextData_Korean",1351,"변신을 해제한 상태에서만 면류관을 획득할 수 있습니다.")
	if w.player.global_position.distance_to(crown_point()) > CROWN_REACH or not w.field_map.line_clear(w.player.global_position,crown_point()): return "수호탑 자리 가까이 이동하세요"
	return ""

func claim() -> Dictionary:
	var problem: String = crown_problem()
	if not problem.is_empty(): return {"ok":false,"reason":problem}
	if not _take(PLAYER_SIDE): return {"ok":false,"reason":"면류관 저장 실패 · 다시 시도하세요"}
	return {"ok":true,"reason":RULES.text("UITextData_Korean",19263,"{0}의 면류관을 수호하십시오!",[rules().name])}

func _take(side: String) -> bool:
	var previous: Dictionary = state.duplicate(true)
	var own: Dictionary = rules()
	state.war.holder = side
	state.war.since = now()
	state.war.there = now()
	state.war.taken = true
	state.war.crown = false
	for kind: String in solid(): state.war.hp[kind] = int(own.objects[kind].hp)
	if not _save():
		state = previous
		return false
	var w: Node = world()
	_say(RULES.text("UITextData_Korean",19233,"{0} 혈맹이 면류관을 획득했습니다!",[side_name(side)]))
	unmount()
	service()._populate_pending = false
	# Everyone but the new holder's side leaves the castle.
	if side != PLAYER_SIDE and _here() and int(w.hp) > 0: _put_player(cell_point(own.places.center))
	if _here(): mount()
	return true

func _put_player(at: Vector2) -> void:
	var w: Node = world()
	var landing: Dictionary = w.field_map.nearest_clear_point(at,12)
	if not landing.get("ok",false): return
	w.player.clear_click_path()
	w.player.velocity = Vector2.ZERO
	w.player.global_position = landing.position
	w.player.camera.reset_smoothing()
	w.refresh_map_after_jump()

# ------------------------------------------------------------------ travel

func travel_problem(place: String) -> String:
	if not running(): return "공성전 중에만 이동할 수 있습니다"
	if (place in ["gate","tower"]) != player_holds(): return "성을 가진 쪽만 성 안으로 이동할 수 있습니다" if place in ["gate","tower"] else "성을 지키는 중에는 성 안으로 이동하세요"
	var block: String = _travel_block()
	if not block.is_empty(): return block
	if int(world().gold) < int(rules().travel): return "이동 비용 아데나 %d 부족" % rules().travel
	return ""

func _travel_block() -> String:
	var w: Node = world()
	if w.death_recovery.blocked() or int(w.hp) <= 0 or w.player.movement_locked or w.player.is_stunned() or w.player.is_held() or w.player.is_feared() or not w.charge_skill.is_empty() or w.patch523_npc_spells.blocks("CannotTeleport"): return "지금 상태에서는 이동할 수 없습니다"
	return ""

func travel(place: String) -> Dictionary:
	var refused: String = travel_problem(place)
	if not refused.is_empty(): return {"ok":false,"reason":refused}
	return await world()._run_teleport_preparation(_travel.bind(place))

## The game stands still behind the loading picture, so the price is exact.
func _travel(place: String) -> Dictionary:
	var problem: String = travel_problem(place)
	if not problem.is_empty(): return {"ok":false,"reason":problem}
	var cell: Vector2i = rules().places[place]
	var left: int = int(world().gold)-int(rules().travel)
	var box: Array = [cell.x-2,cell.y-2,cell.x+2,cell.y+2]
	var waive: Array = rules().entry_waive
	var moved: Dictionary = await world().item523_teleport_land_loading(land(),box,{"gold":left}) if waive.is_empty() else await world().content523_enter_land_loading(land(),box,world().ITEM523_SCROLL_ARRIVAL_WAIVE+waive,{"gold":left})
	if not moved.get("ok",false): return {"ok":false,"reason":str(moved.get("reason","이동 실패"))}
	world().gold = left
	# Counted once it is paid: a save made while the place loads holds neither.
	if running():
		state.war.income = int(state.war.income)+int(rules().travel)
		_save()
	world()._update_hud("castle_war._travel")
	return {"ok":true,"reason":"%s(으)로 이동했습니다" % RULES.PLACE_NAMES[place]}

# ------------------------------------------------------------------ the holder's castle

func owned() -> bool: return state.owner == PLAYER_SIDE
## 성주의 위엄: the original names the buff and its values, not who has it or how
## long. Here it is the holder's for as long as the castle is (user decision
## 2026-12-24), once, whichever castles are held. Read by every hit: the tables
## open for a holder only.
func lord_value(bonus: String) -> int:
	return service().seal_value(bonus)+(int(rules().get("lord",{}).get(bonus,0)) if service().owns_castle() and bonus in RULES.LORD_BONUS.values() else 0)

## 조우 · 아툰 · 질리언 · 크리스터의 기운: +10 for the side that broke a seal,
## while it strikes this castle. When the crown is taken the seals stand again.
func seal_value(bonus: String) -> int:
	if not mounted or plan.seals.is_empty() or player_holds(): return 0
	for seal: String in plan.seals:
		if int(state.war.hp[seal]) <= 0: return int(rules().seal_effects.get(seal,{}).get(bonus,0))
	return 0

func title() -> String: return str(rules().get("title","성주"))

func _in_inner() -> bool:
	var w: Node = world()
	return w.current523_aden_source_active() and int(w.field_map.data.get("source_land_id",-1)) == int(plan.inner)

## While the siege runs the castle belongs to whoever has the crown: its inner
## way out leads past the walls.
func _may_be_inner() -> bool: return player_holds() if running() else owned()

func inner_problem() -> String:
	if owned() and not _may_be_inner(): return "성을 가진 쪽만 성 안으로 이동할 수 있습니다"
	if not _may_be_inner(): return "%s의 성주만 들어갈 수 있습니다" % rules().get("name","성")
	if not rules().has("inner"): return "내성의 원본 위치를 확인할 수 없습니다"
	if _in_inner(): return "이미 내성에 있습니다"
	return _travel_block()

func enter_inner() -> Dictionary:
	var problem: String = inner_problem()
	if not problem.is_empty(): return {"ok":false,"reason":problem}
	return await world()._run_teleport_preparation(_enter_inner)

## The original names the place but no price: the way in is free.
func _enter_inner() -> Dictionary:
	var problem: String = inner_problem()
	if not problem.is_empty(): return {"ok":false,"reason":problem}
	var w: Node = world()
	var cell: Vector2i = rules().inner.cell
	var moved: Dictionary = await w.content523_enter_land_loading(int(rules().inner.land),[cell.x-1,cell.y-1,cell.x+1,cell.y+1],w.ITEM523_SCROLL_ARRIVAL_WAIVE+["InnerCastle","NoLoseExperience","NoDropItem","NoBookmark"],{})
	if not moved.get("ok",false): return {"ok":false,"reason":str(moved.get("reason","이동 실패"))}
	# TurnOffAutoForTeleport of the Land, as every other way in.
	if w.player.auto_enabled: w.player.set_auto_enabled(false)
	return {"ok":true,"reason":"내성으로 이동했습니다"}

## Who no longer holds the castle does not stay in it.
func _leave_inner() -> void:
	if _may_be_inner() or not _in_inner() or int(world().hp) <= 0 or MAP_LOADING.busy(world()): return
	var moved: Dictionary = await world().run_map_loading(world().dungeon523_return_to_village_loading,"마을로 돌아가는 중")
	if moved.get("ok",false) and service() != null and world() != null: _say("성을 빼앗겨 내성에서 나왔습니다")

## A siege ground of its own is no place to be without the siege.
func _leave_ground() -> void:
	var w: Node = world()
	if not plan.own_ground or running() or int(w.hp) <= 0 or MAP_LOADING.busy(w) or not w.current523_aden_source_active() or int(w.field_map.data.get("source_land_id",-1)) != land(): return
	var moved: Dictionary = await w.run_map_loading(w.dungeon523_return_to_village_loading,"마을로 돌아가는 중")
	if moved.get("ok",false) and service() != null and world() != null: _say("공성전이 끝나 마을로 돌아왔습니다")

# ------------------------------------------------------------------ targets

## The nearest of these objects that still stands.
func _nearest(actor: Node, kinds: Array) -> Node:
	var best: Node = null
	for kind: String in kinds:
		var object: Variant = objects.get(kind)
		if not is_instance_valid(object) or object.dead: continue
		if best == null or actor.global_position.distance_squared_to(object.global_position) < actor.global_position.distance_squared_to(best.global_position): best = object
	return best

## What an attacker strikes with no enemy near: the next shut wall's gates, then
## the seals, then the tower; a gate that still stands if the tower does not.
func _objective(actor: Node) -> Node:
	if state.war.crown: return null
	var shut: int = _shut_wall()
	if shut >= 0: return _nearest(actor,plan.layers[shut])
	var left: Array = _seals_left()
	var target: Node = _nearest(actor,left if not left.is_empty() else ["tower"])
	return target if target != null else _nearest(actor,gates())

func foe(actor: Node) -> Dictionary:
	if not mounted: return {}
	var side: String = str(actor.get_meta(SIDE,""))
	var attacking: bool = (side == "ally") != player_holds()
	var s: Object = service()
	# Shut walls let a look through, not a sword.
	var here: int = _ward(actor)
	var near: Node2D = null
	var kind: String = ""
	var distance: float = SIGHT if attacking else SIGHT*2.0
	for other: Variant in s.actors.values():
		if not is_instance_valid(other) or other.dead or other.get_meta(SIDE,"") == side or not _open_between(_ward(other),here): continue
		var d: float = actor.global_position.distance_to(other.global_position)
		if d < distance and world().field_map.line_clear(actor.global_position,other.global_position): near = other; distance = d; kind = "ai"
	if side == "guard" and s._player_available(actor) and _open_between(_ward(world().player),here):
		var d: float = actor.global_position.distance_to(world().player.global_position)
		if d < distance and world().field_map.line_clear(actor.global_position,world().player.global_position): near = world().player; distance = d; kind = "player"
	if side == "ally":
		for guard: Variant in guards:
			if is_instance_valid(guard) and not guard.dead and actor.global_position.distance_to(guard.global_position) < distance: near = guard; distance = actor.global_position.distance_to(guard.global_position); kind = "monster"
	if near != null: return {"node":near,"kind":kind}
	if not attacking: return {}
	var target: Node = _objective(actor)
	return {"node":target,"kind":"monster"} if target != null else {}

func valid(actor: Node, other: Node, kind: String) -> bool:
	if not mounted or not actor.has_meta(SIDE): return false
	match kind:
		"monster": return not other.dead and other.has_meta(MARK) and other.get_parent() == world().monsters_root
		"ai": return other.has_meta(SIDE) and not other.dead and other.get_meta(SIDE) != actor.get_meta(SIDE)
		"player": return actor.get_meta(SIDE) == "guard" and other == world().player and service()._player_available(actor)
	return false

## Where an AI user with nothing to strike goes: the crown for the attackers,
## the tower or the nearest gate for the defenders.
func post(actor: Node) -> Vector2:
	if not mounted: return Vector2.INF
	if state.war.crown: return crown_point()
	var own: Dictionary = rules()
	return cell_point(own.places["gate" if absi(str(actor.user_id).hash())%2 == 0 else "tower"])

# ------------------------------------------------------------------ status

func status() -> Dictionary:
	var own: Dictionary = rules()
	if own.is_empty(): return {"ok":false,"reason":"원본 공성 정보를 확인할 수 없습니다"}
	var at: int = now()
	var out: Dictionary = {"ok":true,"name":own.name,"owner":side_name(state.owner),"mine":state.owner==PLAYER_SIDE,"running":running(),"declared":int(state.declared)>0,"defended":int(state.defended),"last":state.last}
	if running():
		out.left = maxi(0,int(state.war.ends)-at)
		out.hold = maxi(0,int(own.take if state.war.taken else own.keep)-(at-int(state.war.since)))
		out.holder = side_name(state.war.holder)
		out.crown = state.war.crown
	else:
		# Without a siege of the player's own, this Sunday's hour is past.
		var start: int = RULES.next_start(at,own.seconds,castle)
		out.next = (start if start > at else start+period())-at
	return out

## Seconds before a holder outside the castle loses the crown (-1 = no danger:
## alive in the castle, not the player's crown, or the siege is over before that).
func away_left() -> int:
	if mounted and int(world().hp) > 0 or not player_holds() or not state.war.taken: return -1
	var until: int = int(state.war.there)+AWAY_SECONDS
	if until >= mini(int(state.war.ends),int(state.war.since)+int(rules().take)): return -1
	return maxi(0,until-now())

## What the original HUD button and time bar show ({} = nothing): the hour of
## declarations for a player with a part in it, and the siege.
func bar_status() -> Dictionary:
	var at: int = now()
	if not running():
		if not preparing() or not has_clan() or rules().is_empty(): return {}
		return {"war":false,"left":start_of(at)-at}
	if rules().is_empty(): return {}
	var own: Dictionary = rules()
	var shown: Dictionary = status()
	if shown.crown:
		return {"war":true,"left":shown.left,"hold":shown.left,"percent":100.0*shown.left/int(own.seconds),
			"words":RULES.text("UITextData_Korean",19243,"{0}의 면류관을 빼앗아야 합니다!",[own.name])}
	return {"war":true,"left":shown.left,"hold":shown.hold,"percent":100.0*shown.hold/int(own.take if state.war.taken else own.keep),
		"words":"%s %s %s" % [shown.holder,own.name,RULES.text("UITextData_Korean",19483,"점령 중")]}

func _screen() -> Object:
	var hud: Variant = world().get("hud") if world() != null else null
	var controller: Variant = hud.get("original_main_ui_controller") if hud is Node else null
	return controller if is_instance_valid(controller) and controller.has_method("refresh_siege") else null

## The words of the status strip ({} = no siege runs).
func hud_status() -> Dictionary:
	if not running() or rules().is_empty(): return {}
	var at: Dictionary = status()
	var walls: Array[String] = []
	for kind: String in solid():
		var hp: int = int(state.war.hp[kind])
		walls.append("%s %s" % [title_of(kind),str(hp) if hp > 0 else "무너짐"])
	var away: int = away_left()
	return {"name":at.name,"left":RULES.clock(at.left),
		"crown":"면류관이 떨어졌습니다" if at.crown else "%s 혈맹 수호 중 %s" % [at.holder,RULES.clock(at.hold)],
		"walls":"\n".join(range(0,walls.size(),4).map(func(at_wall: int) -> String: return " · ".join(walls.slice(at_wall,at_wall+4)))),"away":RULES.clock(away) if away >= 0 else ""}

## Inside the walls with the crown on the ground.
func crown_here() -> bool:
	return mounted and running() and state.war.crown and not player_holds() and _ward(world().player) == plan.layers.size()

## Also called by the strip itself: this service stands still while the player
## is dead, the three minutes do not.
func _show_strip() -> void:
	if world() == null: return
	# One siege at a time on the screen.
	var now_shown: Dictionary = hud_status() if service().shown_war() == self else {}
	var bosses: Variant = world().field_population.get("boss_hud") if is_instance_valid(world().get("field_population")) else null
	var boss: Control = bosses.panel if is_instance_valid(bosses) else null
	var screen_ui: Object = _screen()
	var bar: bool = service().shown_war() == self and screen_ui != null and screen_ui.refresh_siege(bar_status(),STRIP.room(world().get("hud")))
	if not is_instance_valid(_strip):
		var hud: Variant = world().get("hud")
		if now_shown.is_empty() or not hud is Node: return
		_strip = STRIP.new()
		# The game's own font.
		var screen: Node = hud.get_node_or_null("Root")
		if screen is Control: _strip.theme = screen.theme
		_strip.second.connect(service().show_sieges)
		hud.add_child(_strip)
	_strip.show_status(now_shown,int(world().hp) <= 0,boss,bar)

## Everyone the 공성전 tab of the original map marks: [{side, at}] on the siege
## ground, the player first ("other": the castle's guards).
func map_dots() -> Array:
	if not mounted or not is_same(_field,world().field_map): return []
	var out: Array = [{"side":"ally","at":world().player.global_position}]
	for actor: Variant in service().actors.values():
		if is_instance_valid(actor) and not actor.dead and actor.has_meta(SIDE): out.append({"side":"ally" if actor.get_meta(SIDE) == "ally" else "foe","at":actor.global_position})
	for guard: Variant in guards:
		if is_instance_valid(guard) and not guard.dead: out.append({"side":"other","at":guard.global_position})
	return out

## The 공성전 tab of the original map without its own view.
func map_words() -> String:
	var at: Dictionary = status()
	if not at.ok: return "진행 중인 공성전이 없습니다."
	if at.running: return "%s 공성전 진행 중 · 남은 시간 %s · %s 혈맹이 지키고 있습니다" % [at.name,RULES.clock(at.left),at.holder]
	return "진행 중인 공성전이 없습니다. · 다음 %s 공성까지 %s" % [at.name,RULES.clock(at.next)]
