extends RefCounted
## Local Kent assault. All numbers below are TWILIGHT encounter settings.
## Reuse field navigation and the AI roster, never the ambient PvP kill ledger.
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const VIEW=preload("res://scripts/orim523/orim523_actor_view.gd")
const KEY="kent_siege"
const STAGES=["gate","tower","crown","defend"]
const TITLES={"gate":"성문","tower":"수호탑","crown":"면류관 획득","defend":"점령 유지"}
const TIME_LIMIT=300
const HOLD=15
var owner_ref: WeakRef
var run: Dictionary={}
var result: Dictionary={}
var target: TwilightMonster
var mounted:=false
var waiting:=false
var roles: Dictionary={}
var _last_second: int=-1
var _saving:=false
var entering:=false
var _outcome: Dictionary={}
var _source_npcs: Dictionary={}
var _source_generation: int=-1

func _init(owner: RefCounted) -> void:
	owner_ref=weakref(owner)

func active() -> bool:
	return not run.is_empty()

func export_state() -> Dictionary:
	if not active() and result.is_empty():return {}
	var saved:=run.duplicate(true)
	if mounted and active():
		var service: Object=owner_ref.get_ref()
		for id: String in roles:
			var actor: Variant=service.actors.get(id)
			saved.health[id]=int(actor.hp) if is_instance_valid(actor) and not actor.dead else 0
		if is_instance_valid(target):saved.hp=int(target.hp)
	return {"active":saved,"last":result.duplicate(true)}

func import_state(data: Variant) -> void:
	detach()
	run={}
	result={}
	if not data is Dictionary:return
	var last: Variant=data.get("last")
	if last is Dictionary and last.get("outcome") in ["win","loss"]:result=last.duplicate(true)
	var saved: Variant=data.get("active")
	if not saved is Dictionary or saved.get("stage") not in STAGES:return
	if not saved.get("field") is String or not saved.get("members") is Array or saved.members.size()!=4 or not saved.get("health") is Dictionary:return
	if not saved.get("points") is Array or saved.points.size()!=4:return
	for pair: Variant in saved.points:
		if not pair is Array or pair.size()!=2:return
		for v: Variant in pair:
			if typeof(v) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(v)):return
	var ids: Dictionary={}
	for id: Variant in saved.members:
		if not id is String or ids.has(id) or not saved.health.has(id) or typeof(saved.health[id]) not in [TYPE_INT,TYPE_FLOAT]:return
		ids[id]=true
	for field: String in ["hp","maximum","deadline","hold_until"]:
		if typeof(saved.get(field)) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(saved[field])) or saved[field]<0:return
	if saved.maximum<=0 or saved.hp>saved.maximum:return
	run=saved.duplicate(true)

func _field(w: Node) -> String:
	if w.field_map==null:return ""
	return "%s/%s"%[w.active_map_id,w.field_map.data.get("source_land_id","-")]

func _now() -> int:
	return owner_ref.get_ref().state.now()

static func pair(p: Vector2) -> Array:
	return [p.x,p.y]

func point(index: int) -> Vector2:
	var xy: Array=run.points[index]
	return Vector2(xy[0],xy[1])

func _clear(w: Node, p: Vector2) -> bool:
	return p.is_finite() and w.field_map.walkable(p) and w.field_map.point_clear(p) and not w.field_map.is_safe(p)

func _placement(w: Node, origin: Vector2) -> Array:
	# A short, reversible charge lane. Never choose a destination through
	# a wall or outside the existing field's legal combat surface.
	for i in 16:
		var axis:=Vector2.RIGHT.rotated(float(i)*TAU/16.0)
		var positions: Array=[pair(origin)]
		var prior:=origin
		for d: float in [72.0,180.0,300.0]:
			var p:=origin+axis*d
			if not _clear(w,p) or not w.field_map.line_clear(prior,p):break
			positions.append(pair(p))
			prior=p
		if positions.size()==4:return positions
	return []

func _save() -> bool:
	var w: Node=owner_ref.get_ref().world
	_saving=true
	var ok: bool=w._save_game_durable(true)==OK
	_saving=false
	return ok

# The territory is original. The lane and participants are a local drill.
const KENT_TERRITORY=1713

func kent_bounds() -> Rect2i:
	var row:=SOURCE.row("Territories",KENT_TERRITORY)
	if int(row.get("LandID",-1))!=4 or str(row.get("Name","")).replace(" ","")!="켄트성":return Rect2i()
	var first:=Vector2i(int(row.StartX),int(row.StartY))
	var last:=Vector2i(int(row.EndX),int(row.EndY))
	if last.x-first.x!=101 or last.y-first.y!=96:return Rect2i()
	return Rect2i(first,last-first+Vector2i.ONE)

func _kent_lane(w: Node, bounds: Rect2i) -> Array:
	var field: Object=w.field_map
	for y: int in [2,1,3]:
		for x: int in [2,1,3]:
			var cell:=bounds.position+Vector2i(bounds.size.x*x/4,bounds.size.y*y/4)
			var center: Vector2=field.coordinates.to_world(Vector2(cell))
			var landing: Dictionary=field.nearest_clear_point(center,8,func(p: Vector2)->bool:return _clear(w,p))
			if not landing.get("ok",false):continue
			var lane:=_placement(w,landing.position)
			if lane.size()!=4:continue
			var inside:=true
			for xy: Array in lane:
				var source: Vector2=field.coordinates.to_source(Vector2(xy[0],xy[1]))
				if not bounds.has_point(Vector2i(source.floor())):inside=false
			if inside:return lane
	return []

func request_start() -> void:
	if entering:return
	var service: Object=owner_ref.get_ref()
	var w: Node=service.world
	if not w.current523_aden_source_active():
		service._message(start())
		return
	var error:=_blocked(w,service)
	if not error.is_empty():
		service._message(error)
		return
	if int(w.field_map.data.get("source_land_id",-1))!=4:
		service._message("아덴 필드에서 시작하세요")
		return
	var bounds:=kent_bounds()
	if not bounds.has_area():
		service._message("켄트성 지역 정보를 확인할 수 없습니다")
		return
	var origin: Vector2=w.player.global_position
	var field: Object=w.field_map
	var entry: Vector2=field.coordinates.to_world(Vector2(bounds.get_center()))
	entering=true
	var response: Dictionary=await w.travel_map_point(entry,func()->Dictionary:
		if not is_instance_valid(w) or not is_instance_valid(field) or w.field_map!=field or service.world!=w or not w.current523_aden_source_active() or not w.player.global_position.is_equal_approx(origin):return {"ok":false}
		var lane:=_kent_lane(w,bounds)
		if lane.is_empty():return {"ok":false}
		lane[0]=pair(origin)
		return {"ok":true,"message":_start(lane)})
	entering=false
	if is_instance_valid(w):service._message(response.get("message","켄트성 전장 준비 실패"))

func _blocked(w: Node,service: Object) -> String:
	if active() or _saving:return "이미 공성전이 진행 중입니다"
	if service.war.running():return "켄트 성 공성전 중에는 연습할 수 없습니다"
	if not service.enabled() or not service.hunting_field() or not service.raid.active().is_empty():return "AI 유저를 켜고 레이드·던전 밖에서 시작하세요"
	if w.hp<=0 or w.death_recovery.blocked() or w.player.movement_locked or w.player.is_stunned() or w.player.is_held() or w.player.is_feared() or w._skill_zone_blocked() or w.patch523_npc_spells.blocks("CannotTeleport"):return "이동과 전투가 가능한 필드에서 시작하세요"
	var origin: Vector2=w.player.global_position
	if not _clear(w,origin):return "안전 지역 밖 전투 가능 위치에서 시작하세요"
	return ""

func start() -> String:
	var w: Node=owner_ref.get_ref().world
	if entering or w.current523_aden_source_active():return "공성전 창에서 켄트성으로 입장하세요"
	return _start([])

func _start(lane: Array) -> String:
	var service: Object=owner_ref.get_ref()
	var w: Node=service.world
	var error:=_blocked(w,service)
	if not error.is_empty():return error
	var origin: Vector2=w.player.global_position
	var points:=_placement(w,origin) if lane.is_empty() else lane
	if points.is_empty():return "성문까지 이어지는 빈 공간이 필요합니다"
	service.state.ensure_roster(4,service.player_level(),w.rng)
	var members: Array=service.state.clan_members()
	var other: Array=[]
	for id: String in service.state.state.roster:
		if not members.has(id):other.append(id)
	if other.size()<2:return "수비에 참여할 다른 혈맹의 AI가 필요합니다"
	members=members.slice(0,2)
	while members.size()<2:members.append(other.pop_front())
	members.append_array(other.slice(0,2))
	if members.size()!=4:return "AI 참가 인원이 부족합니다"
	var health: Dictionary={}
	for id: String in members:health[id]=int(service.stats_for(service.state.member(id)).max_hp)
	var cap:=maxi(100,int(w._effective_max_hp()))
	run={"stage":"gate","field":_field(w),"points":points,"members":members,"health":health,
		"hp":cap,"maximum":cap,"deadline":_now()+TIME_LIMIT,"hold_until":0}
	var old_auto: bool=w.player.auto_enabled
	if old_auto:w.player.set_auto_enabled(false)
	_move(w,point(1))
	if not _save():
		run={}
		_move(w,origin)
		if old_auto:w.player.set_auto_enabled(true)
		return "저장 실패 · 공성전 입장 취소"
	mount()
	return "켄트성 모의 공성전 · 성문을 돌파하세요"

func _move(w: Node, p: Vector2) -> void:
	w.player.clear_click_path()
	w.player.velocity=Vector2.ZERO
	w.player.global_position=p
	w.player.camera.reset_smoothing()
	w.refresh_map_after_jump()

func _remove_target() -> void:
	if is_instance_valid(target):
		var w: Node=owner_ref.get_ref().world
		if w.selected_monster==target:w.selected_monster=null
		if target.get_parent()!=null:target.get_parent().remove_child(target)
		target.queue_free()
	target=null

func detach() -> void:
	if mounted:run=export_state().get("active",{})
	_remove_target()
	roles.clear()
	mounted=false
	waiting=false
	_outcome={}
	_last_second=-1

func mount() -> void:
	if not active() or mounted:return
	var service: Object=owner_ref.get_ref()
	var w: Node=service.world
	if not service.hunting_field() or _field(w)!=run.field:return
	if w.player.global_position.distance_to(point(2))>1000.0:return
	service.clear_actors()
	mounted=true
	for i in 4:
		var id: String=run.members[i]
		roles[id]="ally" if i<2 else "guard"
		if int(run.health[id])<=0:continue
		var actor: Variant=service.spawn_member(id,point(1 if i<2 else 3))
		if actor==null:continue
		actor.set_meta(KEY,roles[id])
		actor.hp=mini(int(actor.max_hp),int(run.health[id]))
		actor.hp_bar.value=actor.hp
		actor.show_status_text("공성" if i<2 else "수비")
	if service.actors.size()!=run.health.values().filter(func(h: Variant)->bool:return h>0).size():
		waiting=true
		service._message("AI 배치 실패 · 공성전을 종료하고 다시 시작하세요")
		return
	_objective()

func _original_id(kind: String) -> int:
	if SOURCE.not_installed():return 0
	if _source_generation!=SOURCE.cache_generation():
		_source_generation=SOURCE.cache_generation()
		_source_npcs={}
		# Use an exact Kent object only. Do not borrow a similarly shaped NPC.
		for row: Dictionary in SOURCE.rows("NpcClass"):
			var title:=str(row.get("Name","")).replace(" ","")
			if not title.contains("켄트") or row.get("TestNPC")!=false:continue
			for stage: String in ["gate","tower"]:
				if title.ends_with(TITLES[stage]):_source_npcs.get_or_add(stage,[]).append(int(row.ID))
	var ids: Array=_source_npcs.get(kind,[])
	return int(ids[0]) if ids.size()==1 else 0

func _objective() -> void:
	_remove_target()
	if not active() or run.stage not in ["gate","tower"] or run.hp<=0:return
	var service: Object=owner_ref.get_ref()
	var w: Node=service.world
	var position:=point(2 if run.stage=="gate" else 3)
	if not w.field_map.walkable(position) or w.field_map.is_safe(position):
		waiting=true
		return
	var objective: TwilightMonster=w.MONSTER_SCENE.instantiate()
	objective.position=w.monsters_root.to_local(position)
	w.monsters_root.add_child(objective)
	var label: String="켄트성 "+str(TITLES[run.stage])
	if not objective.setup({"name":label,"source":"twilight_kent","lv":w.level,"hp":run.maximum,"atk":0,"ac":0,"mr":0,"drop":[],"exp":0,"gold":0,"speed":0},w.player,w,null):
		waiting=true
		return
	objective.set_meta(KEY,run.stage)
	objective.set_meta("summoned",true)
	objective.set_physics_process(false)
	objective.social_alert_cooldown=3600.0
	objective.sprite.hide()
	if is_instance_valid(objective.species_visual):objective.species_visual.hide()
	if objective.has_node("GroundShadow"):objective.get_node("GroundShadow").hide()
	var npc_id:=_original_id(run.stage)
	if npc_id>0:
		var view:=VIEW.new()
		if view.configure_orim(npc_id):
			objective.source_m_view=view
			objective.add_child(view)
		else:view.free()
	objective.name_label.text=label
	objective.name_label.show()
	objective.max_hp=int(run.maximum)
	objective.hp=int(run.hp)
	objective.hp_bar.max_value=objective.max_hp
	objective.hp_bar.value=objective.hp
	objective.hp_bar.show()
	objective.selected.connect(w._select_monster)
	target=objective

func _advance(next: String) -> bool:
	var previous:=run.duplicate(true)
	var old_target: TwilightMonster=target if is_instance_valid(target) else null
	target=null
	run.stage=next
	run.hp=int(run.maximum) if next=="tower" else 0
	if next=="defend":run.hold_until=_now()+HOLD
	if not _save():
		run=previous
		target=old_target
		waiting=true
		return false
	target=old_target
	_objective()
	return true

func claim() -> String:
	if not active() or run.stage!="crown" or not mounted or waiting:return "면류관 획득 조건을 확인하세요"
	var service: Object=owner_ref.get_ref()
	var w: Node=service.world
	if _now()>=run.deadline or w.hp<=0 or w._skill_zone_blocked() or w.player.global_position.distance_to(point(3))>110.0 or not w.field_map.line_clear(w.player.global_position,point(3)):return "수호탑 자리 가까이 이동하세요"
	if not _advance("defend"):return "점령 저장 실패 · 공성전 창에서 재시도하세요"
	return "면류관 획득 · 수호탑 자리를 %d초 지키세요"%HOLD

func finish(won: bool, reason: String) -> String:
	if not active() or _saving:return "진행 중인 공성전이 없습니다"
	var service: Object=owner_ref.get_ref()
	var w: Node=service.world
	var prior:=run
	var last:=result
	var here: Vector2=w.player.global_position
	var back:=point(0)
	var returning: bool=_field(w)==run.field and here.distance_to(point(2))<=1000.0 and w.hp>0 and not w.death_recovery.blocked() and _clear(w,back)
	if returning:_move(w,back)
	run={}
	result={"outcome":"win" if won else "loss","at":_now(),"reason":reason}
	if not _save():
		run=prior
		result=last
		_outcome={"won":won,"reason":reason}
		if returning:_move(w,here)
		waiting=true
		return "공성전 결과 저장 실패 · 재시도하세요"
	detach()
	service.clear_actors()
	service._populate_pending=true
	return ("켄트성 점령 성공" if won else "켄트성 공성 패배")+" · "+reason

func retry() -> void:
	if not active() or not waiting:return
	waiting=false
	if not _outcome.is_empty():
		owner_ref.get_ref()._message(finish(_outcome.won,_outcome.reason))
	elif roles.size()!=owner_ref.get_ref().actors.size():
		mounted=false
		mount()
	else:tick()

func tick() -> void:
	var service: Object=owner_ref.get_ref()
	var w: Node=service.world
	if not active() or waiting:return
	if w.field_map==null or not is_instance_valid(w.player):return
	if not mounted:mount()
	if waiting:return
	if not mounted or int(w.hp)<=0 or w.player.global_position.distance_to(point(2))>1000.0:
		service._message(finish(false,"전장 이탈"))
		return
	if run.stage in ["gate","tower"]:
		if is_instance_valid(target):run.hp=target.hp
		if int(run.hp)<=0:
			var next: String="tower" if run.stage=="gate" else "crown"
			if not _advance(next):service._message("공성전 저장 실패 · 재시도하세요")
			else:service._message("수호탑을 파괴하세요" if next=="tower" else "수호탑 옆에서 AI 유저 → 면류관 획득")
		elif not is_instance_valid(target):_objective()
	var now:=_now()
	if now==_last_second or waiting:return
	_last_second=now
	if run.stage=="defend":
		if w.player.global_position.distance_to(point(3))>140.0 or w._skill_zone_blocked():service._message(finish(false,"점령지 이탈"))
		elif now>=int(run.hold_until) and int(run.hold_until)<=int(run.deadline):service._message(finish(true,"면류관 유지"))
		elif now>=int(run.deadline):service._message(finish(false,"시간 만료"))
	elif now>=run.deadline:service._message(finish(false,"시간 만료"))

func foe(actor: Node) -> Dictionary:
	if waiting or not mounted:return {}
	var side: String=roles.get(actor.user_id,"")
	var service: Object=owner_ref.get_ref()
	var closest: Node2D
	var distance:=INF
	for other: Variant in service.actors.values():
		if not is_instance_valid(other) or other.dead or roles.get(other.user_id)==side:continue
		var d: float=actor.global_position.distance_squared_to(other.global_position)
		if d<distance:
			closest=other
			distance=d
	if side=="ally" and actor.user_id==run.members[0] and is_instance_valid(target) and not target.dead:return {"kind":"monster","node":target}
	if closest!=null:return {"kind":"ai","node":closest}
	if side=="ally" and is_instance_valid(target) and not target.dead:return {"kind":"monster","node":target}
	if side=="guard" and service._player_available(actor):return {"kind":"player","node":service.world.player}
	return {}

func valid(actor: Node, other: Node, kind: String) -> bool:
	if waiting or not mounted or not roles.has(actor.user_id):return false
	var service: Object=owner_ref.get_ref()
	var side: String=roles[actor.user_id]
	match kind:
		"monster":return side=="ally" and is_instance_valid(target) and other==target and not target.dead
		"ai":return other.has_meta(KEY) and not other.dead and other.get_meta(KEY)!=side and service.pvp_allowed(actor.global_position,other.global_position)
		"player":return side=="guard" and other==service.world.player and service._player_available(actor)
	return false
