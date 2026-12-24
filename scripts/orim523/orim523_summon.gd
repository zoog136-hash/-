extends Node2D
## One summoned body of an Orim run (orim523_cast.gd steps it): the original
## NpcClass sprite, its NpcAttribute speed and its own NpcAttack rows and spells.
## Enemies do not attack it (TWILIGHT 근사 with the others in
## orim523_skill_rules.gd). Without its original body it fights unseen; no other
## picture is drawn.
const RULES = preload("res://scripts/orim523/orim523_skill_rules.gd")
const VIEW = preload("res://scripts/orim523/orim523_actor_view.gd")
const WALK = preload("res://scripts/maps/source_walk_speed.gd")
const THINK := 0.1
## Used only when the body itself has no such action (as for the monsters).
const WALK_SECONDS := 16.0/24.0
const ATTACK_SECONDS := 17.0/24.0
var body: Dictionary = {}
var until: float = 0.0
var view: Node = null
var _waits: Array = []
var _think: float = 0.0
var _goal: Vector2 = Vector2.INF
var _facing: int = 2
var _sequence: int = 0
var _swing: float = 0.0
var _hit_at: float = -1.0
var _attack: Dictionary = {}
var _target: Node2D = null
var _dying: float = -1.0
var _pace: float = 1.5
var _swing_time: float = ATTACK_SECONDS

func begin(play: RefCounted, summoned: Dictionary, leaves_at: float) -> void:
	if int(body.get("id",0))!=int(summoned.id): _dress(play,summoned)
	until = leaves_at
	_think = randf()*THINK
	_goal = Vector2.INF
	_swing = 0.0
	_hit_at = -1.0
	_target = null
	_dying = -1.0
	_waits.fill(0.0)
	come(play)
	show()

func _dress(play: RefCounted, summoned: Dictionary) -> void:
	body = summoned
	name = "OrimSummon"
	_waits.resize((body.attacks as Array).size())
	view = VIEW.new()
	if view.configure_orim(int(body.id)):
		view.follow_field_motion(play.world.field_map)
		add_child(view)
	else:
		play.orim_visual_misses[int(body.id)] = str(view.selection_status.get("reason",""))
		view.free()
		view = null
	var walk: float = view.duration("walk") if view!=null else 0.0
	var strike: float = view.duration("attack") if view!=null else 0.0
	var rate: float = 1.0+float(body.speed_pct)/100.0
	_pace = rate/(walk if walk>0.0 else WALK_SECONDS)
	_swing_time = (strike if strike>0.0 else ATTACK_SECONDS)/(1.0+float(body.attack_pct)/100.0)
	if view!=null: view.walk_rate = rate

## Beside the hero, on ground he could step to.
func come(play: RefCounted) -> void:
	var hero: Vector2 = play.world.player.global_position
	global_position = hero
	var turn: float = randf()*TAU
	for index: int in 8:
		var point: Vector2 = hero+Vector2.from_angle(turn+TAU*index/8.0)*Vector2(1.0,0.5)*play.cell_width()
		if _free(play,hero,point):
			global_position = point
			return

static func _free(play: RefCounted, from: Vector2, to: Vector2) -> bool:
	var field: Variant = play.world.field_map
	return play.world._is_walkable_world(to) and (field==null or not field.has_method("line_clear") or field.line_clear(from,to))

## False when it is over.
func step(magic: RefCounted, play: RefCounted, delta: float) -> bool:
	if _dying>=0.0:
		_dying -= delta
		_draw_body(delta,"idle",false,true)
		return _dying>0.0
	if magic.clock>=until:
		_leave(magic,play)
		return _dying>0.0
	if _swing>0.0:
		_swing -= delta
		if _hit_at>=0.0 and _swing<=_hit_at:
			_hit_at = -1.0
			_land(magic,play)
		_draw_body(delta,"attack",_swing>0.0,false)
		return true
	_think -= delta
	if _think<=0.0:
		_think = THINK
		_decide(magic,play)
		if _dying>=0.0: return true
	var walking: bool = false
	if _swing<=0.0 and _goal!=Vector2.INF:
		var way: Vector2 = _goal-global_position
		var coordinates: Variant = WALK.coordinates_of(play.world.field_map)
		var pace: Vector2 = WALK.velocity(coordinates,way,_pace) if coordinates!=null else way.normalized()*_pace*play.cell_px()
		var next: Vector2 = global_position+pace.limit_length(way.length()/maxf(delta,0.0001))*delta
		if play.world._is_walkable_world(next):
			walking = way.length_squared()>4.0
			global_position = next
			if walking: _face(way)
		else: _goal = Vector2.INF
	_draw_body(delta,"walk" if walking else "idle",false,false)
	return true

func _face(way: Vector2) -> void:
	if way.length_squared()>1.0: _facing = posmod(int(round(way.angle()/(PI/4.0))),8)

func _draw_body(delta: float, state: String, attacking: bool, dead: bool) -> void:
	if view!=null: view.advance(delta,state,_facing,_sequence,attacking,dead)

## The enemy to go for is the nearest one near the hero with a clear way to it.
func _decide(magic: RefCounted, play: RefCounted) -> void:
	magic._look(play)
	var hero: Vector2 = play.world.player.global_position
	var here: Vector2 = magic._to_cells.basis_xform(global_position-hero)
	_goal = Vector2.INF
	var best: Node2D = null
	var nearest: float = INF
	for index: int in magic._foes.size():
		var foe: Node2D = magic._foes[index]
		if foe.dead or magic._span(magic._spots[index])>RULES.SUMMON_SIGHT+0.5: continue
		var span: float = magic._span(magic._spots[index]-here)
		if span<nearest and _free(play,global_position,foe.global_position):
			nearest = span
			best = foe
	if best!=null:
		if (body.attacks as Array).is_empty():
			# The golem has no blow of its own: it walks up and blows itself up.
			if nearest<=1.5: _leave(magic,play)
			else: _goal = best.global_position
			return
		var pick: int = _choose(magic,play,nearest)
		if pick>=0:
			_attack = body.attacks[pick]
			_waits[pick] = magic.clock+float(_attack.wait_ms)
			_target = best
			_face(best.global_position-global_position)
			_sequence += 1
			_swing = _swing_time
			_hit_at = _swing_time*(1.0-RULES.SUMMON_HIT_SHARE)
		elif not _in_reach(nearest): _goal = best.global_position
		return
	var away: float = magic._span(here)
	if away>RULES.SUMMON_LEASH or (away>RULES.SUMMON_FOLLOW and not _free(play,global_position,hero)): come(play)
	elif away>RULES.SUMMON_FOLLOW: _goal = hero

func _in_reach(span: float) -> bool:
	for attack: Dictionary in body.attacks:
		if span<=float(attack.range)+0.5: return true
	return false

## One of the ready rows that reach, drawn by their Prob.
func _choose(magic: RefCounted, play: RefCounted, span: float) -> int:
	var total: int = 0
	var best: int = -1
	for index: int in _waits.size():
		var attack: Dictionary = body.attacks[index]
		if magic.clock<float(_waits[index]) or span>float(attack.range)+0.5: continue
		total += int(attack.weight)
		if play.world.rng.randi_range(1,total)<=int(attack.weight): best = index
	return best

func _land(magic: RefCounted, play: RefCounted) -> void:
	if not is_instance_valid(_target) or _target.dead: return
	if int(_attack.spell)>0: magic.cast(play,int(_attack.spell),0,0,_target,global_position,false)
	else: magic.hurt(play,_target,float(play.roll_attack(_attack,play.world.rng)),false)

## Its time is over, or the golem has arrived: the spell its NpcAttribute 31 names
## (자폭, 얼티밋 파이어 스톰) and its own death action.
func _leave(magic: RefCounted, play: RefCounted) -> void:
	_dying = view.duration("death") if view!=null else 0.0
	if int(body.last)>0: magic.cast(play,int(body.last),0,0,null,global_position,false)
