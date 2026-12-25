extends SceneTree
## 오림의 흔적: the pictures of the skills on actual Main with the original pack.
## What a cast must ask for is read here from its raw SpellClass rows. Then: each
## request plays its frames once (loop = false, all a phone's pack holds), a
## sprite that cannot be drawn costs nothing but itself, one picture per sprite
## and cell, the limits, a card that stops everything, and nothing left after the
## run, after leaving the Land and after Main itself is freed.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const RUN = preload("res://scripts/orim523/orim523_run.gd")
const RULES = preload("res://scripts/orim523/orim523_skill_rules.gd")
const SELECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
## The original bank holds no action of these two (올마이티 aura, 페이트 사이클 bind).
const NOT_IN_BANK := [26845,26856]
## The full pack run installs the older original bank (pack-63fb1355), which also
## lacks 판타즘's sleep mark. The bank the game ships with
## (cooked_actor_pins.SOURCE_BANK_MANIFEST_SHA256) and its phone pack have it.
const NOT_IN_OLDER := {"587b419b38fd9e66639b315788011c986439a005b2525942162ff71febc81eeb": [6530]}
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var w: Node
var play: RefCounted
var magic: RefCounted
var foes: Array = []
var model: Dictionary
var ran: bool = false
var chained: Dictionary = {}

func ck(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ORIM523_EFFECTS_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	if not SOURCE.not_installed():
		root.size = Vector2i(2000,897)
		w = load("res://Main.tscn").instantiate()
		root.add_child(w)
		current_scene = w
		w.save_timer = -100000
		for i: int in 6: await process_frame
		if ck(QA.enter_game(w),"actual Main enters"):
			await QA.wait_for_aden_source(self,w)
			w.level = 85
			w.ain_service.blessing = 200
			play = w.dungeon_play
			magic = play.orim_magic
			w.source_dungeons.load_configured()
			var begun: Dictionary = await w.run_map_loading(play.begin_loading.bind("orim",2),"오림")
			if ck(begun.get("ok",false) and play.hero_run(),"a run begins: "+str(begun.get("reason",""))):
				ran = true
				model = play.orim_model()
				for row: Dictionary in SOURCE.rows("OrimsTrailMultipleSpellCastGroupEntity"): chained[int(row.SpellClassID)] = true
				w.set_process(false)
				w.player.set_physics_process(false)
				play._orim_rules(true)
				w.rng.seed = 11
				await every_level()
				await every_sprite()
				once()
				await process_frame
				flights()
				await process_frame
				states()
				await process_frame
				limits()
				await process_frame
				without_pictures()
				await process_frame
				card()
				await process_frame
				await ends()
		foes = []
		play = null
		if is_instance_valid(w): w.queue_free()
		w = null
		magic = null
		for i: int in 8: await process_frame
	print("ORIM523_EFFECTS_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"evidence":evidence},ran,"오림 effects on actual Main")))
	quit(0 if failures.is_empty() else 1)

func hero() -> Dictionary: return play.orim_state()

## Actors standing at `spots` (cells from the hero), held still.
func stage(spots: Array) -> void:
	for actor: Variant in play.actors.values():
		if is_instance_valid(actor): actor.free()
	play.actors.clear()
	foes = []
	var row: Dictionary = play._orim_stage_plan(2).queue[0]
	for spot: Vector2 in spots:
		var token: String = "%d:test%d" % [int(row.ID),foes.size()]
		play.state.active.issued.erase(token)
		play.spawn_actor(row,79052,token)
		var actor: Node2D = play.actors[token]
		actor.set_physics_process(false)
		actor.max_hp = 100000000
		actor.hp = actor.max_hp
		actor.global_position = w.player.global_position+play.orim_to_cells().affine_inverse().basis_xform(spot)
		if foes.is_empty(): actor.set_meta("dungeon_play_role","Boss")
		foes.append(actor)

func skills(owned: Dictionary) -> void:
	magic.clear(play)
	magic.fx.asked.clear()
	hero().spells = owned
	hero().offer = []
	hero().pending = 0
	hero().hero_max = 100000
	hero().hero_hp = 100000

func pump(seconds: float, step: float = 0.05) -> void:
	for i: int in int(ceil(seconds/step)):
		if play.orim_casts(): magic.tick(play,step)

func lost() -> Array: return foes.map(func(foe: Node2D) -> int: return foe.max_hp-foe.hp)

func shown(sprite: int) -> Array: return magic.fx.live.filter(func(one: Dictionary) -> bool: return one.key.x==sprite and one.view.visible)

# --- Every level --------------------------------------------------------------

## The sprites the raw rows of a spell name, and those of the spells it names.
func raw(id: int, into: Dictionary, depth: int = 0) -> void:
	var row: Dictionary = SOURCE.row("SpellClass",id)
	if row.is_empty() or depth>3 or int(row.SpellTypeID)==3: return
	if not bool(row.TestSpell) or chained.has(id):
		for field: String in ["EffectSpriteID","EffectExplosionSpriteID","CasterEffectSpriteID"]:
			if int(row.get(field,0))>0: into[int(row[field])] = true
	for link: Dictionary in SOURCE.related("SpellBonus","SpellClassID",id):
		var bonus: Dictionary = SOURCE.row("Bonus",int(link.BonusID))
		var name: String = SOURCE.row("BonusType",int(bonus.BonusTypeID)).Name
		if name in ["SpellClassID","NextSpellClassID"]: raw(int(bonus.Value),into,depth+1)

func every_level() -> void:
	var home: Vector2 = w.player.global_position
	stage([Vector2(2,0),Vector2(3,0),Vector2(3,1),Vector2(4,0),Vector2(1,1),Vector2(-2,0),Vector2(0,2),Vector2(0,-3)])
	var sprites: Dictionary = {}
	var levels: int = 0
	# What is asked for does not need drawing: every_sprite() draws each one once.
	SELECT.raw_effects_in_play = false
	for gid: int in model.groups:
		for level: int in 6:
			if not RUN.works(model,gid,level): continue
			var cast: Array = model.casts[int(model.groups[gid].levels[level].cast_group)]
			var wanted: Dictionary = {}
			var wait: float = 0.3
			for entry: Dictionary in cast:
				raw(int(entry.spell),wanted)
				wait += float(entry.next_delay_ms)/1000.0
			if wanted.is_empty(): continue
			levels += 1
			w.player.global_position = home
			skills({})
			pump(0.05)
			hero().spells = {str(gid):level}
			pump(wait)
			var never: Array = wanted.keys().filter(func(sprite: int) -> bool: return not magic.fx.asked.has(sprite))
			ck(never.is_empty(),"%s Lv%d asks for its row's own sprites; never %s" % [model.groups[gid].name,level,str(never)])
			for sprite: int in wanted: sprites[sprite] = true
		await process_frame
	SELECT.raw_effects_in_play = true
	w.player.global_position = home
	evidence["levels"] = levels
	evidence["sprites"] = sprites.size()
	ck(levels>200 and sprites.size()>80,"many pictures: %d levels, %d sprites" % [levels,sprites.size()])
	magic.clear(play)
	ck(magic.fx.needs(model.rules[75002]).has(Vector2i(27326,0)),"파이어 월 (a TestSpell row of an Orim chain) shows its own")
	ck(RULES._pictures({"ID":1,"TestSpell":true,"EffectSpriteID":5},{"chained":{}}).is_empty(),"a TestSpell row of no chain shows nothing")

func every_sprite() -> void:
	skills({})
	var keys: Dictionary = {}
	for rule: Dictionary in model.rules.values():
		for key: Vector2i in magic.fx.needs(rule): keys[key] = true
	var drawn: int = 0
	for key: Vector2i in keys:
		var view: Node2D = magic.fx._make(play,key)
		if view==null: continue
		drawn += 1
		ck(view._playback_tracks.idle.loop==false,"sprite %d is asked for with loop = false" % key.x)
		ck(view.advance_reference_source(0.0,"idle",0) and view.role_direction_seconds("idle",0)>0.0,"sprite %d has frames" % key.x)
		view.free()
		if drawn%8==0: await process_frame
	evidence["drawn"] = drawn
	evidence["absent"] = magic.fx.missing.duplicate()
	var lacking: Array = magic.fx.missing.keys()
	lacking.sort()
	var known: Array = older_lacks()+NOT_IN_BANK
	known.sort()
	evidence["bank"] = str(magic.fx._options.get("manifest_sha256","")).left(8)
	ck(drawn>120 and lacking==known,"every one but %s is in the bank: %d %s" % [str(known),drawn,str(magic.fx.missing)])

func older_lacks() -> Array: return NOT_IN_OLDER.get(str(magic.fx._options.get("manifest_sha256","")),[])

# --- One at a time ------------------------------------------------------------

func once() -> void:
	# Two bodies in one cell and one beside them: the burst of 스태틱 필드.
	stage([Vector2(1,0),Vector2(1,0),Vector2(-1,0)])
	skills({"162":0})
	pump(0.05)
	ck(shown(23389).size()==1 and shown(23463).size()==2,"one burst a cell: %d" % shown(23463).size())
	ck(levels_of(shown(23389)[0].view).max()<0,"a circle round the hero lies under the bodies")
	ck(magic.fx._raised[23463]==1,"a sprite with layers above the bodies goes a level down")
	for one: Dictionary in shown(23463):
		var before: bool = one.view.global_position.y>w.player.global_position.y
		ck((levels_of(one.view).max()<0)==before and magic.fx.root.y_sort_enabled,"a burst on an enemy stands among them, before the hero under them")
	var root_node: Node2D = magic.fx.root
	pump(8.0)
	var made: int = root_node.get_child_count()
	pump(30.0)
	ck(root_node.get_child_count()==made and root_node==magic.fx.root,"pictures are used again, not made again: %d" % made)
	# EffectObjectRestrictDelay: 27017 not twice within a second at one place.
	skills({"531":5})
	pump(0.05)
	var at: Vector2 = w.player.global_position
	var there: Vector2 = at+Vector2(500,0)
	ck(not magic.fx._shot(play,27017,-1,there,2).is_empty() and magic.fx._shot(play,27017,-1,there,2).is_empty() and float(magic.fx.gaps[27017])==1000.0,"its row keeps the second one off")
	pump(0.5)
	ck(magic.fx._shot(play,27017,-1,there,2).is_empty(),"for its whole second")
	pump(0.6)
	ck(not magic.fx._shot(play,27017,-1,there,2).is_empty(),"and no longer")

## The levels its layers are drawn on; bodies are on 0.
func levels_of(view: Node2D) -> Array:
	return view.find_children("*","Sprite2D",true,false).filter(func(one: Sprite2D) -> bool: return one.is_visible_in_tree() and one.texture!=null).map(func(one: Sprite2D) -> int: return view.z_index+one.z_index)

func flights() -> void:
	stage([Vector2(5,0)])
	skills({"72":0})
	pump(0.05)
	var bolt: Array = shown(15843)
	if not ck(bolt.size()==1 and shown(15844).is_empty(),"에너지 볼트 flies before it bursts"): return
	var start: Vector2 = bolt[0].view.global_position
	pump(0.1)
	ck(bolt[0].view.global_position.distance_to(foes[0].combat_hit_position())<start.distance_to(foes[0].combat_hit_position()),"towards its target")
	pump(0.3)
	ck(shown(15843).is_empty() and shown(15844).size()==1,"and bursts there")
	ck(magic.fx._raised[15843]==0,"a flight stays at the bodies' level")
	# The first blow kills: the bolt still arrives.
	skills({"72":0})
	foes[0].set_meta("dungeon_play_role","Monster")
	foes[0].hp = 1
	pump(0.05)
	ck(foes[0].dead,"the blow kills")
	hero().offer = []
	hero().pending = 0
	pump(0.35)
	ck(shown(15844).size()==1,"also when its target is already dead")
	# 체인 라이트닝 hops from one to the next, 라이트닝 runs along its line.
	stage([Vector2(3,0),Vector2(6,0),Vector2(9,0)])
	skills({"182":0})
	pump(0.05)
	ck(magic.fx.live.filter(func(one: Dictionary) -> bool: return one.key.x==23276).size()==3 and shown(23276).size()==1,"three hops, one after the other")
	skills({"192":0})
	pump(0.05)
	ck(shown(23801).size()==1 and magic.fx.live.filter(func(one: Dictionary) -> bool: return one.key.x==23413).size()==1,"라이트닝 runs its five cells")

	# 갈래 화살 of the 원거리 소환: the first arrow, then one to each of the others.
	for fan: Array in [[72582,22405,2],[72682,13656,3],[72752,13658,3],[72772,13657,4],[72792,7972,4],[72812,18425,5]]:
		stage([Vector2(3,0),Vector2(3,2),Vector2(3,-2),Vector2(5,0),Vector2(5,2),Vector2(5,-2)])
		skills({})
		pump(0.05)
		magic.cast(play,int(fan[0]),0,0,foes[0])
		var hit: int = lost().filter(func(blow: int) -> bool: return blow>0).size()
		var goals: Dictionary = {}
		for one: Dictionary in magic.fx.live:
			if one.key.x==int(fan[1]): goals[one.to] = true
		ck(hit==int(fan[2]) and goals.size()==hit,"%d: an arrow flies to each it strikes: %d of %d" % [fan[0],goals.size(),hit])

func states() -> void:
	stage([Vector2(2,0),Vector2(12,0)])
	skills({"22":0})
	for i: int in 200:
		pump(0.05)
		if foes[0].is_stunned(): break
	pump(0.05)
	ck(foes[0].is_stunned() and shown(176).size()==1 and shown(176)[0].owner==foes[0],"the ice stays on the frozen one")
	var ice: Dictionary = shown(176)[0]
	pump(1.5)
	foes[0].global_position += Vector2(30,0)
	hero().spells = {}
	pump(0.05)
	ck(not ice.view.visible or ice.view.global_position==foes[0].global_position,"and goes with it")
	pump(8.0)
	ck(shown(176).is_empty() and magic.fx.loops==0,"until the state ends")
	skills({"421":0})
	pump(0.1)
	if 6530 in older_lacks():
		# Its sleep still works without the picture; another state's stands in
		# for it below, so that its places are checked with this bank too.
		ck(foes[0].is_stunned() and magic.fx._marks.is_empty(),"판타즘 without its picture still puts to sleep")
		for rule: Dictionary in model.rules.values():
			if rule.status==[6530]: rule.status = [21769]
		stage([Vector2(2,0),Vector2(12,0)])
		skills({"421":0})
		pump(0.1)
	ck(magic.fx._marks.size()==1,"판타즘 marks the sleeper")
	var mark: Dictionary = magic.fx._marks.values()[0].values()[0]
	var place: Vector2 = foes[0].global_position
	foes[0].global_position = w.player.global_position+Vector2(20,30)
	magic.fx.tick(play,0.05,magic.clock)
	ck(levels_of(mark.view).max()<0,"what stands before the hero is drawn under the bodies")
	foes[0].global_position = w.player.global_position-Vector2(20,30)
	magic.fx.tick(play,0.05,magic.clock)
	ck(levels_of(mark.view).max()==0 and mark.view.global_position.y<w.player.global_position.y,"what stands behind him sorts there")
	foes[0].global_position = place
	magic.hurt(play,foes[0],1.0,true)
	magic.strike(play,model.rules[74442],foes[0])
	pump(0.05)
	ck(magic.fx._marks.is_empty(),"a blow wakes him and takes the mark")
	# A body that goes takes its picture along.
	skills({"421":0})
	pump(0.05)
	foes[0].free()
	foes.pop_front()
	pump(0.05)
	ck(magic.fx._marks.is_empty(),"so does his end")
	# The hero's barrier.
	stage([])
	skills({"252":0})
	pump(0.1)
	ck(shown(22586).size()==1 and shown(22586)[0].owner==w.player,"앱솔루트 배리어 stands round the hero")
	var until: float = float(magic.buffs.values()[0].until)
	pump((until-magic.clock)/1000.0+0.1)
	ck(shown(22586).is_empty() and not magic.invulnerable(),"as long as it protects")
	# 파이어 월: flames along its seven cells for four seconds.
	stage([Vector2(3,0)])
	skills({"142":0})
	pump(0.1)
	ck(shown(27326).size()==4 and shown(3939).size()==1,"파이어 월 burns along its seven cells and on whom it reaches: %d" % shown(27326).size())
	pump(3.5)
	ck(shown(27326).size()==4,"starting again when its frames end")
	pump(0.6)
	ck(magic.fx.live.filter(func(one: Dictionary) -> bool: return one.loop and float(one.until)<=magic.clock).is_empty(),"and goes out with the wall")
	# A passive card shows its success picture once, not again after a loading.
	skills({"52":0})
	pump(0.05)
	hero().spells["352"] = 0
	pump(0.05)
	ck(shown(7783).size()==1,"대미지 증가 is seen when learned")
	magic.clear(play)
	pump(0.05)
	ck(shown(7783).is_empty(),"and not when a run is loaded")

# --- Limits, a phone without a picture, the end ---------------------------------

func crowd() -> void:
	var spots: Array = []
	for index: int in 30: spots.append(Vector2(index%6-3,index/6-2)*1.5+Vector2(0.3,0.3))
	stage(spots)

const MANY := {"142":4,"162":4,"493":5,"411":4,"192":5,"182":4,"381":4,"302":5,"463":4,"531":5}

func limits() -> void:
	crowd()
	skills(MANY.duplicate())
	var most: Array = [0,0]
	for i: int in 200:
		pump(0.05)
		most = [maxi(most[0],magic.fx.shots),maxi(most[1],magic.fx.loops)]
	evidence["most"] = {"shots":most[0],"loops":most[1],"dropped":magic.fx.dropped,"nodes":magic.fx.root.get_child_count()}
	ck(most[0]<=RULES.FX_SHOTS and most[1]<=RULES.FX_LOOPS and most[0]>5 and most[1]>5,"thirty bodies stay under the limits: "+str(evidence.most))
	ck(magic.fx.shots+magic.fx.loops==magic.fx.live.size(),"the counts hold")

	# Every place is taken by the enemies' states: the hero's barrier and a wall
	# still show, in the place of some of them, and the barrier stays.
	crowd()
	skills({})
	magic.fx.tick(play,0.0,magic.clock)
	for foe: Node2D in foes: magic.fx.mark(play,foe,model.rules[79832],magic.clock+60000.0)
	ck(magic.fx.loops==RULES.FX_LOOPS and shown(21769).size()==RULES.FX_LOOPS,"twenty states fill the places: %d" % magic.fx.loops)
	hero().spells = {"252":0}
	pump(0.05)
	ck(magic.invulnerable() and shown(22586).size()==1 and magic.fx.loops==RULES.FX_LOOPS,"the barrier is seen among them")
	for i: int in 8: magic.cast(play,75002,0)
	pump(0.05)
	ck(shown(27326).size()==RULES.FX_LOOPS-1 and shown(22586).size()==1 and magic.fx._marks.size()==1,"walls take the places of states, not of the barrier: %d" % shown(27326).size())
	magic.fx.mark(play,foes[0],model.rules[79832],magic.clock+60000.0)
	ck(shown(21769).is_empty() and magic.fx.loops==RULES.FX_LOOPS and magic.fx.shots+magic.fx.loops==magic.fx.live.size(),"a state takes nobody's")

func without_pictures() -> void:
	stage([Vector2(2,0),Vector2(3,0)])
	skills({"2":0,"142":0,"282":0})
	w.rng.seed = 4
	pump(3.0)
	var drawn: Array = lost()
	for foe: Node2D in foes: foe.hp = foe.max_hp
	# As on a phone whose pack lacks them all.
	SELECT.raw_effects_in_play = false
	skills({"2":0,"142":0,"282":0})
	w.rng.seed = 4
	pump(3.0)
	SELECT.raw_effects_in_play = true
	ck(lost()==drawn or (lost()[0]>0 and absi(lost()[0]-drawn[0])<=30),"the same blows without a picture: %s %s" % [str(lost()),str(drawn)])
	ck(magic.fx.live.is_empty() and magic.fx.missing.has(15893),"nothing is drawn: "+str(magic.fx.missing))
	ck(magic.fx.asked.get(15893,0)>=1,"though asked for")

func card() -> void:
	crowd()
	skills(MANY.duplicate())
	pump(1.0)
	hero().offer = [2,12,22]
	play.orim_on_land = true
	ck(magic.fx.shots>0 and magic.fx.loops>0,"much goes on")
	var bodies: int = magic.summons.size()
	play.frame(0.05)
	ck(magic.fx.shots==0,"a card ends what flies and bursts")
	ck(not play.orim_casts(),"and stops the magic")
	var ages: Array = magic.fx.live.map(func(one: Dictionary) -> float: return one.age)
	var clock: float = magic.clock
	for i: int in 5: play.frame(0.05)
	ck(magic.clock==clock and ages==magic.fx.live.map(func(one: Dictionary) -> float: return one.age) and magic.summons.size()==bodies,"walls, states and summons stand still")
	hero().offer = []

func views() -> Array:
	return magic.fx.root.get_children().map(func(view: Node) -> WeakRef: return weakref(view))

func ends() -> void:
	# Leaving the Land ends the run.
	crowd()
	skills(MANY.duplicate())
	pump(1.0)
	var kept: Array = views()+magic.summons.map(func(body: Node2D) -> WeakRef: return weakref(body))
	ck(kept.size()>10,"pictures and summons before leaving: %d" % kept.size())
	var run: Dictionary = play.state.active.duplicate(true)
	play.state.active.land = int(play.state.active.land)+1
	play.tick(1.0)
	play.frame(0.05)
	ck(not play.hero_run() and magic.fx.live.is_empty() and magic.summons.is_empty(),"leaving the Land ends them")
	for i: int in 3: await process_frame
	ck(kept.all(func(one: WeakRef) -> bool: return one.get_ref()==null),"none is left")
	# Main itself goes in the middle of a run.
	play.state.active = run
	play._orim_rules(true)
	crowd()
	skills(MANY.duplicate())
	pump(1.0)
	kept = views()+magic.summons.map(func(body: Node2D) -> WeakRef: return weakref(body))
	var owners: Array = [weakref(play),weakref(magic),weakref(magic.fx)]
	ck(play.hero_run() and kept.size()>10,"a run full of pictures: %d" % kept.size())
	foes = []
	var orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	play = null
	magic = null
	w.queue_free()
	for i: int in 8: await process_frame
	ck(kept.all(func(one: WeakRef) -> bool: return one.get_ref()==null),"none outlives Main")
	ck(owners.all(func(one: WeakRef) -> bool: return one.get_ref()==null),"nor what drew them")
	ck(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))<=orphans,"no node is left without a parent")
