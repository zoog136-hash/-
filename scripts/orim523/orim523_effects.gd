extends RefCounted
## The original pictures of the Orim skills: the sprites their SpellClass rows
## name (effect, explosion, caster, success), the states' pictures of
## StatusEffectAttr on the bodies and the walls on the ground, played by the
## existing effect player (original_source_preview.gd). orim523_cast.gd asks; no
## picture ever decides a hit. They follow the run's clock, not the frame's, so
## an ordinary combat flight does not fit: it goes on behind an open card and
## ends without its burst when the target dies of the same cast.
##
## A phone plays only what its cooked pack holds, and the pack holds every effect
## once with loop = false. So each request says loop = false and what lasts starts
## again when it ends. A sprite the pack lacks is asked for once and not drawn.
const RULES = preload("res://scripts/orim523/orim523_skill_rules.gd")
const SELECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const BANK_SOURCE = preload("res://scripts/resources/current523_source_bank.gd")
const BODIES = preload("res://scripts/monsters/current523_source_bank_selection.gd")
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
## Among the bodies, sorted by its place as they are; or under them all.
const AMONG := 0
const UNDER := -1
## Whose lasting picture goes when there are too many: an enemy's state before a
## wall, a wall before the hero's own barrier.
enum {ENEMY,WALL,HERO}
var gaps: Dictionary = {}
## What is on the screen: {view, key, sprite, total, turn, age, from, to, ends,
## owner, until, loop, layer}. `age` below 0 waits.
var live: Array = []
var shots: int = 0
var loops: int = 0
## Requests per sprite and sprites that cannot be drawn {sprite: reason}, over the
## limit and the most at once: for the tests and the reports.
var asked: Dictionary = {}
var missing: Dictionary = {}
var dropped: int = 0
var most: int = 0
var root: Node2D = null
var _actions: Dictionary = {}
var _spare: Dictionary = {}
var _wanted: Array[Vector2i] = []
var _expected: Dictionary = {}
var _shown: Dictionary = {}
## 1 for a sprite with layers above the bodies' level (z 1): its picture goes one
## level down, or it would cover every body wherever it stands.
var _raised: Dictionary = {}
## Pictures of states: {body id: {sprite: shown}}.
var _marks: Dictionary = {}
var _clock: float = 0.0
var _waited: float = 0.0
var _options: Dictionary = {}

func clear() -> void:
	if is_instance_valid(root): root.free()
	root = null
	live.clear()
	shots = 0
	loops = 0
	for store: Dictionary in [_spare,_expected,_shown,_marks,_actions,_raised,missing]: store.clear()
	_wanted.clear()
	_clock = 0.0
	_waited = 0.0
	_options = {}

## Flights and bursts are over at once; what lasts keeps its frame.
func still() -> void:
	if shots==0: return
	for index: int in range(live.size()-1,-1,-1):
		if not bool(live[index].loop): _end(index)

func tick(play: RefCounted, delta: float, clock: float) -> void:
	_clock = clock
	if not _wanted.is_empty():
		var next: Vector2i = _wanted.pop_back()
		if _spare.get(next,[]).is_empty() and not missing.has(next.x): _put_by(next,_make(play,next))
	if live.is_empty(): return
	_waited += delta
	var step: float = _waited if _waited>=RULES.FX_STEP else 0.0
	if step>0.0: _waited = 0.0
	var hero: Vector2 = play.world.player.global_position
	for index: int in range(live.size()-1,-1,-1):
		var shown: Dictionary = live[index]
		var view: Node2D = shown.view
		shown.age += delta
		if float(shown.age)<0.0: continue
		if shown.has("mark"):
			if not is_instance_valid(shown.owner) or shown.owner.get("dead")==true or float(shown.until)<=clock:
				_end(index)
				continue
			view.global_position = shown.owner.global_position
		elif bool(shown.loop):
			if float(shown.until)<=clock:
				_end(index)
				continue
		elif float(shown.age)>=float(shown.ends):
			_end(index)
			continue
		elif shown.from!=shown.to: view.global_position = (shown.from as Vector2).lerp(shown.to,float(shown.age)/float(shown.ends))
		if step>0.0 and int(shown.layer)==AMONG and shown.from==shown.to: _place(view,shown.key.x,view.global_position-hero)
		if not view.visible:
			view.show()
			shown.played = 0.0
		elif step>0.0:
			shown.played += step
			if float(shown.played)>=float(shown.total):
				# A flight longer than its frames, or what lasts, plays them again.
				shown.played = 0.0
				view.restart_reference_source("idle",0)
				view.advance_reference_source(0.0,"idle",shown.turn)
			else: view.advance_reference_source(step,"idle",shown.turn)

# --- What the skills ask for --------------------------------------------------

## A blow at enemies. `from` is a summon's place (INF: the hero's), `way` the
## pierced line [the way of one cell, how many].
func strike(play: RefCounted, rule: Dictionary, aim: Node2D, struck: Array, from: Vector2, own: bool, way: Array) -> void:
	var fx: Dictionary = rule.fx
	if fx.is_empty() or (int(fx.effect)<=0 and int(fx.blast)<=0): return
	if not own and shots>=RULES.FX_SUMMON_SHOTS:
		dropped += 1
		return
	var start: Vector2 = from if from!=Vector2.INF else play.world.player.global_position
	var facing: int = _facing(aim.global_position-start) if aim!=null else _hero_facing(play,from)
	if int(fx.caster)>0: _shot(play,int(fx.caster),-1,start,facing)
	if int(fx.type) in RULES.FX_FLYING and aim!=null:
		_fly(play,rule,aim,struck,from,facing,way)
		return
	if aim==null:
		# Round the caster: under the bodies, so the hero stays in sight.
		_shot(play,int(fx.effect),int(fx.action),start,facing,0.0,UNDER)
		for actor: Node2D in struck: _shot(play,int(fx.blast),-1,actor.global_position,facing)
	else:
		for actor: Node2D in (struck if int(rule.chain)>0 else [aim]):
			_shot(play,int(fx.effect),int(fx.action),actor.global_position,facing)
			_shot(play,int(fx.blast),-1,actor.global_position,facing)

func _fly(play: RefCounted, rule: Dictionary, aim: Node2D, struck: Array, from: Vector2, facing: int, way: Array) -> void:
	var fx: Dictionary = rule.fx
	var start: Vector2 = from+Vector2(0,-24) if from!=Vector2.INF else play.world.player.combat_projectile_origin()
	if not way.is_empty():
		var end: Vector2 = start+(way[0] as Vector2)*float(way[1])
		_flight(play,fx,start,end,0.0)
		for actor: Node2D in struck: _shot(play,int(fx.blast),-1,actor.global_position,facing,start.distance_to(actor.combat_hit_position())/RULES.FX_FLIGHT_SPEED)
		return
	var delay: float = 0.0
	var at: Vector2 = start
	for actor: Node2D in (struck if int(rule.chain)>0 else [aim]):
		var goal: Vector2 = actor.combat_hit_position()
		_flight(play,fx,at,goal,delay)
		var travel: float = at.distance_to(goal)/RULES.FX_FLIGHT_SPEED
		_shot(play,int(fx.blast),-1,actor.global_position,_facing(goal-at),delay+travel)
		if bool(rule.scatter) and actor!=aim: continue
		delay += travel
		at = goal

func _flight(play: RefCounted, fx: Dictionary, from: Vector2, to: Vector2, delay: float) -> void:
	var shown: Dictionary = _shot(play,int(fx.effect),int(fx.action),from,_facing(to-from),delay,AMONG,to)
	if shown.is_empty(): return
	shown.to = to
	shown.view.z_index = AMONG-int(_raised[shown.key.x])
	shown.ends = maxf(RULES.FX_STEP,from.distance_to(to)/RULES.FX_FLIGHT_SPEED)

## A spell that strikes nobody: a barrier, a heal, a call, a circle on the ground.
func own(play: RefCounted, rule: Dictionary, from: Vector2) -> void:
	var fx: Dictionary = rule.fx
	if fx.is_empty(): return
	var at: Vector2 = from if from!=Vector2.INF else play.world.player.global_position
	var facing: int = _hero_facing(play,from)
	for sprite: int in [int(fx.caster),int(fx.success)]: _shot(play,sprite,-1,at,facing)
	_shot(play,int(fx.effect),int(fx.action),at,facing,0.0,UNDER if int(rule.radius)>0 or int(rule.target)!=RULES.TARGET_SELF else AMONG)

func kill(play: RefCounted, sprite: int) -> void:
	_shot(play,sprite,-1,play.world.player.global_position,2)

## The pictures of a state on a body, or a longer end for those it has.
func mark(play: RefCounted, body: Node2D, rule: Dictionary, until: float) -> void:
	var id: int = body.get_instance_id()
	var held: Dictionary = _marks.get(id,{})
	for sprite: int in rule.status:
		if held.has(sprite):
			held[sprite].until = maxf(float(held[sprite].until),until)
			continue
		var shown: Dictionary = _loop(play,sprite,-1,body.global_position,until,AMONG,HERO if body==play.world.player else ENEMY)
		if shown.is_empty(): continue
		shown.owner = body
		shown.mark = id
		shown.wakes = rule.wakes
		held[sprite] = shown
		_marks[id] = held

func unmark(body: Node2D, rule: Dictionary) -> void:
	var held: Dictionary = _marks.get(body.get_instance_id(),{})
	for sprite: int in rule.status:
		if held.has(sprite): held[sprite].until = 0.0

## A blow woke this body: every state picture on it that a hit takes away.
func wake(id: int) -> void:
	for shown: Dictionary in _marks.get(id,{}).values():
		if bool(shown.wakes): shown.until = 0.0

## A wall: its picture along the cells of the line, or once round its middle. The
## flames start apart, so the wall never burns down everywhere at once.
func lay(play: RefCounted, rule: Dictionary, at: Vector2, way: Array) -> void:
	var fx: Dictionary = rule.fx
	if fx.is_empty(): return
	var until: float = _clock+float(rule.plate_ms)
	if way.is_empty():
		for sprite: int in [int(fx.effect),int(fx.blast)]: _loop(play,sprite,int(fx.action) if sprite==int(fx.effect) else -1,at,until,UNDER,WALL)
		return
	for cell: int in range(1,int(floor(float(way[1])))+1,RULES.FX_WALL_STEP):
		var shown: Dictionary = _loop(play,int(fx.effect),int(fx.action),at+(way[0] as Vector2)*float(cell),until,UNDER,WALL)
		if shown.is_empty(): continue
		shown.played = float(shown.total)*float(cell/RULES.FX_WALL_STEP%3)/3.0
		shown.view.advance_reference_source(shown.played,"idle",shown.turn)

## The first time a wall of flames reaches a body: its explosion there. The one
## round the hero has its explosion for a picture already.
func touch(play: RefCounted, rule: Dictionary, body: Node2D) -> void:
	var fx: Dictionary = rule.fx
	if not fx.is_empty() and int(rule.target)==RULES.TARGET_PATH and int(fx.blast)!=int(fx.effect): _shot(play,int(fx.blast),-1,body.global_position,2)

## The [sprite, action] pairs `rule` can ask for, those without any left out.
func needs(rule: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var fx: Dictionary = rule.get("fx",{})
	var sprites: Array = [] if fx.is_empty() else [int(fx.effect),int(fx.blast),int(fx.caster),int(fx.success)]
	sprites.append_array(rule.get("status",[]))
	sprites.append(int(rule.get("kill_fx",0)))
	for index: int in sprites.size():
		if int(sprites[index])<=0: continue
		var action: int = _action(int(sprites[index]),int(fx.action) if index==0 and not fx.is_empty() else -1)
		if action>=0: out.append(Vector2i(int(sprites[index]),action))
	return out

## Has the pictures of `rule` made before they are first needed.
func expect(rule: Dictionary) -> void:
	for key: Vector2i in needs(rule):
		if _expected.has(key): continue
		_expected[key] = true
		_wanted.append(key)

# --- Playing ------------------------------------------------------------------

## One picture once. The same sprite in the same cell plays once a frame, and not
## again within its EffectObjectRestrictDelay. A flight to another cell (`goal`)
## is another picture: the arrows of a fan leave from one place.
func _shot(play: RefCounted, sprite: int, declared: int, at: Vector2, facing: int, delay: float = 0.0, layer: int = AMONG, goal: Vector2 = Vector2.INF) -> Dictionary:
	if sprite<=0: return {}
	asked[sprite] = int(asked.get(sprite,0))+1
	var cell: Vector2 = play.orim_to_cells().basis_xform(at).round()
	var way := Vector2.ZERO
	if goal!=Vector2.INF: way = play.orim_to_cells().basis_xform(goal).round()-cell+Vector2(512,512)
	var place := Vector4i(sprite,int(cell.x),int(cell.y),int(way.x)*1024+int(way.y))
	var due: float = _clock+delay*1000.0
	if _shown.has(place) and due-float(_shown[place])<maxf(1.0,float(gaps.get(sprite,0.0))): return {}
	if shots>=RULES.FX_SHOTS:
		dropped += 1
		return {}
	var shown: Dictionary = _begin(play,sprite,declared,at,facing,layer)
	if shown.is_empty(): return {}
	if _shown.size()>256: _shown.clear()
	_shown[place] = due
	shown.age = -delay
	if delay>0.0: shown.view.hide()
	shots += 1
	return shown

## What lasts. When all places are taken, the oldest picture of the lowest rank
## below `rank` gives up its own.
func _loop(play: RefCounted, sprite: int, declared: int, at: Vector2, until: float, layer: int, rank: int) -> Dictionary:
	if sprite<=0: return {}
	asked[sprite] = int(asked.get(sprite,0))+1
	if loops>=RULES.FX_LOOPS:
		if _action(sprite,declared)<0 or missing.has(sprite): return {}
		dropped += 1
		if not _yield(rank): return {}
	var shown: Dictionary = _begin(play,sprite,declared,at,2,layer)
	if shown.is_empty(): return {}
	shown.loop = true
	shown.rank = rank
	shown.until = until
	loops += 1
	return shown

func _yield(rank: int) -> bool:
	var found: int = -1
	var lowest: int = rank
	for index: int in live.size():
		if bool(live[index].loop) and int(live[index].rank)<lowest:
			found = index
			lowest = int(live[index].rank)
	if found>=0: _end(found)
	return found>=0

func _begin(play: RefCounted, sprite: int, declared: int, at: Vector2, facing: int, layer: int) -> Dictionary:
	var action: int = _action(sprite,declared)
	if action<0: return {}
	var key := Vector2i(sprite,action)
	var kept: Array = _spare.get(key,[])
	var view: Node2D = kept.pop_back() if not kept.is_empty() else _make(play,key)
	if view==null: return {}
	var turn: int = PREVIEW.source_direction_for(facing)
	view.restart_reference_source("idle",0)
	if not view.advance_reference_source(0.0,"idle",turn):
		missing[sprite] = str(view.reference_bank_status.get("error","frame"))
		view.queue_free()
		return {}
	view.global_position = at
	view.z_index = layer-int(_raised[sprite])
	if layer==AMONG: _place(view,sprite,at-play.world.player.global_position)
	view.show()
	var total: float = view.role_direction_seconds("idle",turn)
	if total<=0.0: total = 1.0
	var shown: Dictionary = {"view":view,"key":key,"total":total,"turn":turn,"age":0.0,"played":0.0,"from":at,"to":at,"ends":total,"owner":null,"until":0.0,"loop":false,"layer":layer}
	live.append(shown)
	most = maxi(most,live.size())
	return shown

func _end(index: int) -> void:
	var shown: Dictionary = live[index]
	live.remove_at(index)
	if bool(shown.loop): loops -= 1
	else: shots -= 1
	if shown.has("mark"):
		var held: Dictionary = _marks.get(shown.mark,{})
		held.erase(shown.key.x)
		if held.is_empty(): _marks.erase(shown.mark)
	shown.owner = null
	_put_by(shown.key,shown.view)

func _put_by(key: Vector2i, view: Node2D) -> void:
	if view==null: return
	view.hide()
	if not _spare.has(key): _spare[key] = []
	if _spare[key].size()>=RULES.FX_SPARE: view.queue_free()
	else: _spare[key].append(view)

func _make(play: RefCounted, key: Vector2i) -> Node2D:
	if missing.has(key.x): return null
	if not is_instance_valid(root):
		root = Node2D.new()
		root.name = "OrimEffects"
		root.y_sort_enabled = true
		play.world.add_child(root)
	var view: Node2D = PREVIEW.new()
	# Not a one-shot overlay of its own: this file steps it, ends it and keeps it.
	view.set_process(false)
	if not view._configure_reference_bank_internal(str(_options.manifest_path),str(_options.manifest_sha256),key.x,{"idle":key.y},{"idle":false},"idle","overlay",{},not SELECT.raw_effects_in_play):
		missing[key.x] = str(view.reference_bank_status.get("error",""))
		view.free()
		return null
	if not _raised.has(key.x): _raised[key.x] = int(_rises(view))
	view.hide()
	root.add_child(view)
	return view

static func _rises(view: Node2D) -> bool:
	if not view._effect_nodes.is_empty(): return true
	if view._cooked==null: return false
	for items: PackedInt32Array in view._cooked.index.states:
		for at: int in range(4,items.size(),view.COOKED_STORE.FORMAT.ITEM_STRIDE):
			if items[at]>0: return true
	return false

## The row's own action when the sprite has it, its only one when it does not
## (as every spell effect: spell_row_action), the standing one of two. -1: none.
func _action(sprite: int, declared: int) -> int:
	var key := Vector2i(sprite,declared)
	if _actions.has(key): return int(_actions[key])
	var found: int = -1
	if sprite==RULES.FX_BLANK:
		_actions[key] = found
		return found
	if _options.is_empty():
		var supplied: Dictionary = BANK_SOURCE.options({})
		if supplied.get("ok",false): _options = supplied.options
	if not _options.is_empty():
		var picked: Dictionary = {}
		for action: int in [declared,-1,RULES.FX_STANDING_ACTION]:
			picked = SELECT._action(_options,sprite,action)
			if picked.ok: break
		if picked.ok: found = int(picked.action_id)
		elif SELECT.raw_effects_in_play:
			# The raw bank of a computer carries no list of actions; its own do.
			var held: Variant = BODIES._declared_actions(sprite,str(_options.manifest_path),str(_options.manifest_sha256))
			if held is Dictionary:
				for action: String in [str(declared),str(RULES.FX_STANDING_ACTION),"0"]:
					if held.has(action):
						found = int(action)
						break
		if found<0: missing[sprite] = str(picked.get("reason",""))
	_actions[key] = found
	return found

## What would stand before the hero lies under all bodies instead. `off`: from him.
func _place(view: Node2D, sprite: int, off: Vector2) -> void:
	var layer: int = -int(_raised[sprite])+(UNDER if off.y>0.5 and off.y<RULES.FX_BEFORE_PX.y and absf(off.x)<RULES.FX_BEFORE_PX.x else AMONG)
	if view.z_index!=layer: view.z_index = layer

static func _facing(way: Vector2) -> int:
	return posmod(int(round(way.angle()/(PI/4.0))),8)

static func _hero_facing(play: RefCounted, from: Vector2) -> int:
	return int(play.world.player.facing8) if from==Vector2.INF else 2
