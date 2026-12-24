extends RefCounted
## Plays the owned skills of an Orim run by the rules of orim523_skill_rules.gd:
## cast chains, targets and shapes, walls, the hero's timed buffs, answers to a
## hit, the dash and the summons. dungeon_play_service.gd owns one and calls it
## with itself (`play`) while the run's clock goes, so nothing here moves while a
## card is open. Everything lives in memory only: a loaded run starts its chains
## again, and nothing of it is saved.
const RULES = preload("res://scripts/orim523/orim523_skill_rules.gd")
const RUN = preload("res://scripts/orim523/orim523_run.gd")
const SUMMON = preload("res://scripts/orim523/orim523_summon.gd")
const WALK = preload("res://scripts/maps/source_walk_speed.gd")
const EFFECTS = preload("res://scripts/orim523/orim523_effects.gd")
const SPHERES := ["HealingSphere","LastHealingSphere"]
const BOSSES := ["Boss","MiddleBoss"]
## Starts of one chain in one frame at most (a slow frame catches up).
const CATCH_UP := 4
var clock: float = 0.0
var model: Dictionary = {}
var chains: Array = []
var chains_key: int = 0
var ready: Dictionary = {}
var bonus: Dictionary = {}
var procs: Array = []
var proc_ready: Dictionary = {}
var steps: Array = []
var plates: Array = []
var buffs: Dictionary = {}
var summons: Array = []
## Summons that left early because of SUMMON_CAP.
var summons_over: int = 0
## Casts started per group since the run (re)started.
var started: Dictionary = {}
var speed: float = 0.0
var fx: RefCounted = EFFECTS.new()
## The spell levels of the last frame (null: none yet): a card that casts nothing
## shows its picture once, when it is taken.
var _known: Variant = null
var _stash: Dictionary = {}
var _soonest: float = 0.0
var _next_step: float = INF
var _next_plate: float = INF
var _next_end: float = INF
var _weakened: Dictionary = {}
var _asleep: Dictionary = {}
## Counts up when a run ends: a loop that killed the last boss sees it and stops.
var _epoch: int = 0
var _foes: Array = []
var _spots: PackedVector2Array = PackedVector2Array()
var _looked: bool = false
var _to_cells: Transform2D = Transform2D.IDENTITY
var _dash_cells: float = 0.0
var _dash_total: float = 0.0
var _dash_step: Vector2 = Vector2.ZERO

func clear(play: RefCounted) -> void:
	_epoch += 1
	fx.clear()
	_known = null
	clock = 0.0
	model = {}
	chains = []
	chains_key = 0
	for store: Dictionary in [ready,bonus,proc_ready,started,buffs]: store.clear()
	procs = []
	steps = []
	plates = []
	summons_over = 0
	_soonest = 0.0
	_next_step = INF
	_next_plate = INF
	_next_end = INF
	_dash_cells = 0.0
	for held: Dictionary in _weakened.values(): _strengthen(held)
	_weakened.clear()
	_asleep.clear()
	_foes = []
	_spots = PackedVector2Array()
	_looked = false
	for body: Variant in summons:
		if is_instance_valid(body): body.queue_free()
	summons = []
	for bodies: Array in _stash.values():
		for body: Variant in bodies:
			if is_instance_valid(body): body.queue_free()
	_stash.clear()
	var ran: bool = speed!=0.0
	speed = 0.0
	if ran: play.orim_speed()

func tick(play: RefCounted, delta: float) -> void:
	var orim: Dictionary = play.orim_state()
	if orim.is_empty(): return
	clock += delta*1000.0
	_looked = false
	var key: int = orim.spells.hash()
	if key!=chains_key or model.is_empty():
		chains_key = key
		model = play.orim_model()
		chains = RUN.casters(model,orim)
		bonus = RUN.effects(model,orim)
		procs = RUN.procs(model,orim)
		_soonest = 0.0
		play.orim_speed()
		_learned(play,orim.spells)
	fx.tick(play,delta,clock)
	var epoch: int = _epoch
	if _dash_cells>0.0: _dash(play,delta)
	if clock>=_next_end: _end_buffs(play)
	if clock>=_soonest: _start(play)
	if clock>=_next_step: _run_steps(play)
	if epoch==_epoch and clock>=_next_plate and play.orim_casts(): _run_plates(play)
	if epoch!=_epoch: return
	for index: int in range(summons.size()-1,-1,-1):
		if index>=summons.size(): continue
		var body: Node2D = summons[index]
		var stays: bool = body.step(self,play,delta)
		# Its last spell may have ended the run: clear() has the bodies then.
		if epoch!=_epoch: return
		if not stays:
			summons.remove_at(index)
			_put_by(body)
		if not play.orim_casts(): return

## Nothing goes on: a card is open, a save waits or the hero is away. What flies
## or bursts is over; what lasts (walls, states, summons) stands still.
func still() -> void:
	fx.still()

func _learned(play: RefCounted, spells: Dictionary) -> void:
	fx.gaps = model.get("fx_gaps",{})
	var casting: Dictionary = {}
	for chain: Dictionary in chains:
		casting[int(chain.group)] = true
		for step: Array in chain.steps: _expect(int(step[1]))
	for proc: Dictionary in procs: _expect(int(proc.spell))
	if _known!=null:
		for gid: String in spells:
			if casting.has(int(gid)) or int(spells[gid])<=int(_known.get(gid,-1)): continue
			for entry: Dictionary in model.casts.get(int(model.groups.get(int(gid),{}).get("levels",{}).get(int(spells[gid]),{}).get("cast_group",0)),[]):
				var rule: Dictionary = model.rules.get(int(entry.spell),{})
				if not rule.is_empty(): fx.own(play,rule,Vector2.INF)
	_known = spells.duplicate()

## Makes the pictures a skill will ask for ready, one a frame.
func _expect(spell: int, depth: int = 0) -> void:
	var rule: Dictionary = model.rules.get(spell,{})
	if rule.is_empty() or depth>4: return
	fx.expect(rule)
	for nested: int in rule.also: _expect(nested,depth+1)
	if int(rule.next)>0: _expect(int(rule.next),depth+1)
	for proc: Dictionary in rule.procs: _expect(int(proc.spell),depth+1)
	for npc_id: int in rule.summon:
		var body: Dictionary = model.summons.get(npc_id,{})
		for attack: Dictionary in body.get("attacks",[]):
			if int(attack.spell)>0: _expect(int(attack.spell),depth+1)
		if int(body.get("last",0))>0: _expect(int(body.last),depth+1)

# --- Chains ------------------------------------------------------------------

func _start(play: RefCounted) -> void:
	_soonest = INF
	for chain: Dictionary in chains:
		var gid: int = chain.group
		var at: float = ready.get(gid,clock)
		var count: int = 0
		while at<=clock and count<CATCH_UP:
			if not _can_start(play,chain):
				at = clock+RULES.RETRY_MS
				break
			for step: Array in chain.steps: _queue(at+float(step[0]),gid,int(step[1]),int(step[2]),null)
			started[gid] = int(started.get(gid,0))+1
			at += float(chain.period)
			count += 1
		if at<=clock: at = clock
		ready[gid] = at
		_soonest = minf(_soonest,at)

## A chain that begins with an attack waits for somebody to hit; a buff, a
## summon, a wall round the hero or a circle on the ground does not.
func _can_start(play: RefCounted, chain: Dictionary) -> bool:
	var rule: Dictionary = model.rules[int(chain.steps[0][1])]
	if not RULES.harms(rule): return true
	_look(play)
	if int(rule.target)==RULES.TARGET_SELF:
		for spot: Vector2 in _spots:
			if _span(spot)<=_reach(rule.radius): return true
		return false
	return _aim(play,rule,int(chain.steps[0][2]),Vector2.ZERO)>=0

func _queue(at: float, gid: int, spell: int, raw: int, target: Variant) -> void:
	steps.append([at,gid,spell,raw,target])
	_next_step = minf(_next_step,at)

## Due entries in the order of their time. A kill can open a card or end the run
## in between: the rest then waits with the clock, or is gone.
func _run_steps(play: RefCounted) -> void:
	var epoch: int = _epoch
	while clock>=_next_step:
		var due: int = -1
		for index: int in steps.size():
			if float(steps[index][0])<=clock and (due<0 or float(steps[index][0])<float(steps[due][0])): due = index
		if due<0: break
		var step: Array = steps[due]
		steps.remove_at(due)
		_next_step = INF
		for other: Array in steps: _next_step = minf(_next_step,float(other[0]))
		cast(play,int(step[2]),int(step[3]),int(step[1]),step[4] if is_instance_valid(step[4]) else null)
		if epoch!=_epoch or not play.orim_casts(): return

## One spell of the hero, or of a summon standing at `from` (`own` false: no
## bonus, no drain and no buff of the hero's). `target` is given by an answer to
## a hit, a summon's attack or the spell before.
func cast(play: RefCounted, spell: int, raw: int, gid: int = 0, target: Node2D = null, from: Vector2 = Vector2.INF, own: bool = true) -> void:
	var rule: Dictionary = model.rules.get(spell,{})
	if rule.is_empty() or bool(rule.passive): return
	var epoch: int = _epoch
	if own:
		if int(rule.dash)>0: _begin_dash(play,int(rule.dash))
		if int(rule.buff)>0 and int(rule.category)==RULES.BUFF_CATEGORY: _begin_buff(play,rule)
		if int(rule.cancel)>0: _cancel(play,int(rule.cancel),int(rule.keep))
		if int(rule.heal)>0: play.orim_heal(int(rule.heal))
		if not str(rule.clear).is_empty(): _make_ready(str(rule.clear))
		for npc_id: int in rule.summon: _call_summon(play,npc_id,gid)
	for nested: int in rule.also:
		cast(play,nested,raw,gid,target,from,own)
		if epoch!=_epoch: return
	if RULES.harms(rule):
		_look(play)
		var origin: Vector2 = Vector2.ZERO if from==Vector2.INF else _to_cells.basis_xform(from-play.world.player.global_position)
		var aimed: int = _foes.find(target) if target!=null else -1
		if aimed<0 and int(rule.target)!=RULES.TARGET_SELF: aimed = _aim(play,rule,raw,origin)
		if float(rule.plate_ms)>0.0:
			_lay(play,rule,origin,aimed)
			return
		var struck: Array = _struck(rule,origin,aimed)
		fx.strike(play,rule,_foes[aimed] if aimed>=0 else null,struck,from,own,_way(rule,origin,aimed))
		for actor: Variant in struck:
			strike(play,rule,actor,own)
			if epoch!=_epoch: return
		if aimed>=0: target = _foes[aimed] if aimed<_foes.size() else null
	elif own or from!=Vector2.INF: fx.own(play,rule,from)
	if int(rule.next)>0:
		if target==null:
			_look(play)
			var found: int = _aim(play,rule,raw,Vector2.ZERO)
			target = _foes[found] if found>=0 else null
		if is_instance_valid(target) and not target.dead: cast(play,int(rule.next),raw,gid,target,from,own)

# --- Targets -----------------------------------------------------------------

## The living enemies and boxes and where they stand, in cells from the hero:
## once per frame, and only in a frame that casts something.
func _look(play: RefCounted) -> void:
	if _looked: return
	_looked = true
	_foes.clear()
	_spots.clear()
	_to_cells = play.orim_to_cells()
	var hero: Vector2 = play.world.player.global_position
	for actor: Variant in play.actors.values():
		if not is_instance_valid(actor) or actor.dead or actor.get_meta("dungeon_play_role","") in SPHERES: continue
		_foes.append(actor)
		_spots.append(_to_cells.basis_xform(actor.global_position-hero))

static func _span(offset: Vector2) -> float:
	return maxf(absf(offset.x),absf(offset.y))

## Whole cells of reach; bodies stand between cells, the nearest cell counts.
static func _reach(cells: Variant) -> float:
	return float(cells)+0.5

static func _boss(actor: Node2D) -> bool:
	return actor.get_meta("dungeon_play_role","") in BOSSES

func _aim(play: RefCounted, rule: Dictionary, raw: int, origin: Vector2) -> int:
	var reach: float = _reach(maxi(1,int(rule.range)))
	var best: int = -1
	var nearest: float = INF
	var seen: int = 0
	for index: int in _foes.size():
		if _foes[index].dead or (raw==RULES.AIM_BOSS and not _boss(_foes[index])): continue
		var span: float = _span(_spots[index]-origin)
		if span>reach: continue
		if raw==RULES.AIM_RANDOM:
			seen += 1
			if play.world.rng.randi_range(1,seen)==1: best = index
		elif span<nearest:
			nearest = span
			best = index
	return best

func _struck(rule: Dictionary, origin: Vector2, aimed: int) -> Array:
	var found: Array = []
	if int(rule.target)==RULES.TARGET_SELF:
		_round(found,origin,_reach(rule.radius))
		return found
	if aimed<0: return found
	if int(rule.target)==RULES.TARGET_PATH:
		var line: Array = _line(rule,_spots[aimed]-origin)
		_along(found,origin,line[0],line[1],float(rule.radius))
		if not _foes[aimed] in found: found.append(_foes[aimed])
	elif int(rule.radius)>0: _round(found,_spots[aimed],_reach(rule.radius))
	else: found.append(_foes[aimed])
	if int(rule.chain)>0: _hop(found,rule,origin,aimed)
	return found

func _round(found: Array, centre: Vector2, reach: float) -> void:
	for index: int in _foes.size():
		if not _foes[index].dead and _span(_spots[index]-centre)<=reach: found.append(_foes[index])

## A piercing spell's way in cells: [one cell along it, how many]. With
## BackwardPathCount it goes that far behind the target, else to CastRange.
static func _line(rule: Dictionary, towards: Vector2) -> Array:
	var span: float = _span(towards)
	var unit: Vector2 = towards/span if span>0.01 else Vector2.RIGHT
	return [unit,span+float(rule.back) if int(rule.back)>0 else float(rule.range)]

func _along(found: Array, origin: Vector2, unit: Vector2, length: float, radius: float) -> void:
	for index: int in _foes.size():
		if _foes[index].dead: continue
		var spot: Vector2 = _spots[index]-origin
		var at: float = clampf(spot.dot(unit)/unit.length_squared(),0.0,length)
		if _span(spot-unit*at)<=RULES.LINE_HALF_CELLS+radius: found.append(_foes[index])

## The pierced line in the world: [the way of one cell, how many].
func _way(rule: Dictionary, origin: Vector2, aimed: int) -> Array:
	if aimed<0 or int(rule.target)!=RULES.TARGET_PATH: return []
	var line: Array = _line(rule,_spots[aimed]-origin)
	return [_to_cells.affine_inverse().basis_xform(line[0]),line[1]]

## ChainReactionCount more enemies: from one to the next within ChainReactionRange,
## or (Scattering) spread out from the first.
func _hop(found: Array, rule: Dictionary, origin: Vector2, aimed: int) -> void:
	var at: Vector2 = _spots[aimed]
	for hop: int in int(rule.chain):
		var best: int = -1
		var nearest: float = _reach(maxi(1,int(rule.chain_range)))
		for index: int in _foes.size():
			if _foes[index].dead or _foes[index] in found: continue
			if int(rule.chain_max)>0 and _span(_spots[index]-origin)>_reach(rule.chain_max): continue
			var span: float = _span(_spots[index]-at)
			if span<=nearest:
				nearest = span
				best = index
		if best<0: return
		found.append(_foes[best])
		if not bool(rule.scatter): at = _spots[best]

# --- Hits --------------------------------------------------------------------

func strike(play: RefCounted, rule: Dictionary, actor: Variant, own: bool = true, debuff: bool = true) -> void:
	if not is_instance_valid(actor) or actor.dead: return
	var id: int = actor.get_instance_id()
	if float(rule.damage)>0.0:
		if _asleep.has(id):
			if float(_asleep[id])>clock:
				actor.stun_remaining = 0.0
				fx.wake(id)
			_asleep.erase(id)
		hurt(play,actor,float(rule.damage),own,float(rule.drain))
		if actor.dead: return
	if debuff: _weaken(play,rule,actor,id)

func hurt(play: RefCounted, actor: Node2D, amount: float, own: bool, drain: float = 0.0) -> void:
	if own:
		amount *= 1.0+float(bonus.get("scale",0.0))/100.0
		if _boss(actor): amount *= 1.0+float(bonus.get("boss_damage",0.0))/100.0
	var dealt: int = maxi(1,int(round(amount)))
	var taken: int = mini(dealt,int(actor.hp))
	var epoch: int = _epoch
	actor.take_hero_damage(dealt)
	if own and drain>0.0 and epoch==_epoch: play.orim_heal(maxi(1,int(round(float(taken)*drain/100.0))))

## The debuffs go through the monster's own functions. One already on the actor
## is made longer without another caption: an aura and a wall touch thirty bodies
## twice a second.
func _weaken(play: RefCounted, rule: Dictionary, actor: Node2D, id: int) -> void:
	if float(rule.most)<=0.0: return
	var chance: float = float(rule.chance)-float(model.resist.get(int(actor.get_meta("declared_npc",0)),{}).get(int(rule.resist),0.0))
	if chance<=0.0 or play.world.rng.randf()*100.0>=chance: return
	var seconds: float = play.world.rng.randf_range(float(rule.least),float(rule.most))
	if not (rule.status as Array).is_empty(): fx.mark(play,actor,rule,clock+seconds*1000.0)
	if bool(rule.stun):
		_asleep.erase(id)
		if int(rule.resist)==RULES.HOLD_RESISTANCE:
			_hold(actor,seconds)
			actor.stun_remaining = maxf(actor.stun_remaining,seconds)
			actor.motion.cancel_attack()
		elif actor.stun_remaining>0.0: actor.stun_remaining = maxf(actor.stun_remaining,seconds)
		else: actor.apply_stun(seconds)
		if bool(rule.wakes): _asleep[id] = clock+seconds*1000.0
	elif bool(rule.hold): _hold(actor,seconds)
	if float(rule.slow)>0.0:
		var share: float = 1.0-float(rule.slow)/100.0
		if actor.slow_remaining>0.0 and actor.slow_multiplier<=share: actor.slow_remaining = maxf(actor.slow_remaining,seconds)
		else: actor.apply_slow(seconds,share)
	if float(rule.attack_slow)>0.0:
		if not _weakened.has(id): _weakened[id] = {"actor":actor,"interval":actor.attack_interval,"until":0.0}
		actor.attack_interval = float(_weakened[id].interval)/maxf(0.05,1.0-float(rule.attack_slow)/100.0)
		_weakened[id].until = maxf(float(_weakened[id].until),clock+seconds*1000.0)
		_next_end = minf(_next_end,float(_weakened[id].until))
	if float(rule.poison)>0.0:
		var bite: int = maxi(1,int(round(float(rule.poison))))
		if actor.poison_remaining>0.0 and actor.poison_tick_damage>=bite: actor.poison_remaining = maxf(actor.poison_remaining,seconds)
		else: actor.apply_poison(seconds,bite,RULES.POISON_SECONDS)

static func _hold(actor: Node2D, seconds: float) -> void:
	if actor.hold_remaining>0.0: actor.hold_remaining = maxf(actor.hold_remaining,seconds)
	else: actor.apply_hold(seconds)

static func _strengthen(held: Dictionary) -> void:
	if is_instance_valid(held.actor): held.actor.attack_interval = float(held.interval)

# --- Walls -------------------------------------------------------------------

## 파이어 월 lies along its line, 블레이즈 소울 round the hero's feet; both stay where
## they were laid and touch whoever stands there every SpellPlateInterval.
func _lay(play: RefCounted, rule: Dictionary, origin: Vector2, aimed: int) -> void:
	var line: Array = []
	if int(rule.target)==RULES.TARGET_PATH:
		if aimed<0: return
		line = _line(rule,_spots[aimed]-origin)
	plates.append({"rule":rule,"at":play.world.player.global_position,"origin":origin,"line":line,"next":clock,"until":clock+float(rule.plate_ms),"touched":{}})
	_next_plate = minf(_next_plate,clock)
	fx.lay(play,rule,plates[-1].at+_to_cells.affine_inverse().basis_xform(origin),_way(rule,origin,aimed))

func _run_plates(play: RefCounted) -> void:
	var epoch: int = _epoch
	_look(play)
	_next_plate = INF
	for index: int in range(plates.size()-1,-1,-1):
		var plate: Dictionary = plates[index]
		var rule: Dictionary = plate.rule
		while float(plate.next)<=clock and float(plate.next)<float(plate.until):
			plate.next = float(plate.next)+maxf(RULES.MIN_PERIOD_MS,float(rule.plate_step_ms))
			var found: Array = []
			var origin: Vector2 = plate.origin+_to_cells.basis_xform(plate.at-play.world.player.global_position)
			if (plate.line as Array).is_empty(): _round(found,origin,_reach(rule.radius))
			else: _along(found,origin,plate.line[0],plate.line[1],float(rule.radius))
			for actor: Variant in found:
				var id: int = actor.get_instance_id()
				if not plate.touched.has(id): fx.touch(play,rule,actor)
				strike(play,rule,actor,true,bool(rule.plate_debuff_always) or not plate.touched.has(id))
				if epoch!=_epoch: return
				plate.touched[id] = true
			if not play.orim_casts():
				_next_plate = clock
				return
		if float(plate.next)>=float(plate.until): plates.remove_at(index)
		else: _next_plate = minf(_next_plate,float(plate.next))

# --- The hero ----------------------------------------------------------------

func _begin_buff(play: RefCounted, rule: Dictionary) -> void:
	if float(rule.seconds)<=0.0: return
	buffs[int(rule.buff)] = {"rule":rule,"until":clock+float(rule.seconds)*1000.0}
	_next_end = minf(_next_end,float(buffs[int(rule.buff)].until))
	if not (rule.status as Array).is_empty(): fx.mark(play,play.world.player,rule,float(buffs[int(rule.buff)].until))
	if float(rule.speed)!=0.0: _add_speed(play)

func _cancel(play: RefCounted, group: int, keep: int) -> void:
	for id: int in buffs.keys():
		if int(buffs[id].rule.buff_group)==group and id!=keep: _take_off(play,id)
	_add_speed(play)

func _take_off(play: RefCounted, id: int) -> void:
	fx.unmark(play.world.player,buffs[id].rule)
	buffs.erase(id)

func _end_buffs(play: RefCounted) -> void:
	_next_end = INF
	for id: int in buffs.keys():
		if float(buffs[id].until)<=clock: buffs.erase(id)
		else: _next_end = minf(_next_end,float(buffs[id].until))
	for id: int in _weakened.keys():
		if float(_weakened[id].until)<=clock:
			_strengthen(_weakened[id])
			_weakened.erase(id)
		else: _next_end = minf(_next_end,float(_weakened[id].until))
	_add_speed(play)

func _add_speed(play: RefCounted) -> void:
	var total: float = 0.0
	for buff: Dictionary in buffs.values(): total += float(buff.rule.speed)
	if total==speed: return
	speed = total
	play.orim_speed()

func invulnerable() -> bool:
	for buff: Dictionary in buffs.values():
		if bool(buff.rule.invulnerable): return true
	return false

## What an enemy's hit of `damage` leaves: first the flat DamageReduction, then the
## percentage (근사: the order is not in the rows). A buff with IsEraseOnAttacked
## (대시's 5 less) meets this one hit and is gone. The answers wait for the next
## frame, outside the attacker's own turn.
func guard(play: RefCounted, attacker: Node2D, damage: int) -> int:
	var flat: float = float(bonus.get("reduction",0.0))
	var share: float = float(bonus.get("reduction_pct",0.0))
	var spent: bool = false
	for buff: Dictionary in buffs.values():
		flat += float(buff.rule.reduction)
		share += float(buff.rule.reduction_pct)
		spent = spent or bool(buff.rule.wakes)
	var left: int = 0 if invulnerable() else maxi(0,int(round(maxf(0.0,float(damage)-flat)*(1.0-clampf(share/100.0,0.0,1.0)))))
	for proc: Dictionary in procs: _answer(play,proc,attacker,left)
	for buff: Dictionary in buffs.values():
		for proc: Dictionary in buff.rule.procs: _answer(play,proc,attacker,left)
	if spent:
		for id: int in buffs.keys():
			if bool(buffs[id].rule.wakes): _take_off(play,id)
		_add_speed(play)
	return left

func _answer(play: RefCounted, proc: Dictionary, attacker: Node2D, damage: int) -> void:
	var spell: int = proc.spell
	if clock<float(proc_ready.get(spell,0.0)) or damage<int(proc.least) or (damage<=0 and not bool(proc.missed)): return
	if play.world.rng.randf()*100.0>=float(proc.chance): return
	proc_ready[spell] = clock+float(model.rules.get(spell,{}).get("delay_ms",0))
	_queue(clock,0,spell,0,attacker)

func killed(play: RefCounted) -> void:
	for buff: Dictionary in buffs.values():
		if int(buff.rule.kill_heal)>0: play.orim_heal(int(buff.rule.kill_heal))
		if int(buff.rule.kill_fx)>0: fx.kill(play,int(buff.rule.kill_fx))

## OrimsTrailSpellTypeClear: the skills of that type can start again at once.
func _make_ready(type: String) -> void:
	for chain: Dictionary in chains:
		if str(chain.type)==type: ready[int(chain.group)] = clock
	_soonest = 0.0

## 대시: SpellMoveMultiple cells the way the hero goes or faces, over the ground he
## could walk (a wall ends it).
func _begin_dash(play: RefCounted, cells: int) -> void:
	var player: Node2D = play.world.player
	var way: Vector2 = player.velocity
	if way.length_squared()<1.0: way = Vector2.from_angle(float(player.facing8)*PI/4.0)
	var coordinates: Variant = WALK.coordinates_of(play.world.field_map)
	_dash_step = way.normalized()*play.cell_px()
	if coordinates!=null:
		way = WALK.cell_direction(coordinates,way)
		for step: Vector2 in WALK.cell_steps(coordinates):
			if step.normalized().dot(way)>0.99: _dash_step = step
	_dash_cells = float(cells)
	_dash_total = _dash_cells

func _dash(play: RefCounted, delta: float) -> void:
	var player: Node2D = play.world.player
	var field: Variant = play.world.field_map
	var left: float = minf(_dash_cells,_dash_total*delta*1000.0/RULES.DASH_MS)
	_dash_cells -= left
	while left>0.0:
		var part: float = minf(left,0.5)
		var next: Vector2 = player.global_position+_dash_step*part
		if not play.world._is_walkable_world(next) or (field!=null and field.has_method("line_clear") and not field.line_clear(player.global_position,next)):
			_dash_cells = 0.0
			return
		player.global_position = next
		left -= part

# --- Summons -----------------------------------------------------------------

func _call_summon(play: RefCounted, npc_id: int, gid: int) -> void:
	var body: Dictionary = model.summons.get(npc_id,{})
	var level: int = int(play.orim_state().get("spells",{}).get(str(gid),0))
	var life: float = float(model.groups.get(gid,{}).get("summon_ms",{}).get(level,0.0))
	if body.is_empty() or life<=0.0: return
	if summons.size()>=RULES.SUMMON_CAP:
		summons_over += 1
		_put_by(summons.pop_front())
	var kept: Array = _stash.get(npc_id,[])
	var node: Node2D = kept.pop_back() if not kept.is_empty() else SUMMON.new()
	if node.get_parent()==null: play.world.add_child(node)
	node.begin(play,body,clock+life)
	summons.append(node)

func _put_by(body: Node2D) -> void:
	body.hide()
	var id: int = int(body.body.id)
	if not _stash.has(id): _stash[id] = []
	_stash[id].append(body)
