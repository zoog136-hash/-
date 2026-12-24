extends SceneTree
## 오림의 흔적: all 48 skill groups x 6 levels on actual Main with the original
## pack. What a level must do is read here from its raw rows (BonusType names),
## apart from the runner's own reading, and looked for on real actors. Then the
## numbers: chain rates of 이계의 마왕 and 아마겟돈, no standing bonus from 대시 and
## 어비스, barrier, reduction, drain and kill heal, walls and piercing, the life of
## summons, controlled enemies that stay where they are, the 새로고침 draw, a card that stops everything, and a run loaded in
## the middle. The world's own frames are off; the test moves the run's time.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const RUN = preload("res://scripts/orim523/orim523_run.gd")
const RULES = preload("res://scripts/orim523/orim523_skill_rules.gd")
## Walks through no body: the hero is not blocked by bodies in this game, so the
## card would change nothing (docs/orim523_missing_rules.md).
const LEFT_OUT := [262]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var w: Node
var play: RefCounted
var magic: RefCounted
var foes: Array = []
var model: Dictionary
var ran: bool = false
var home: Vector2

func ck(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ORIM523_SKILLS_FAIL: ",label)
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
				w.set_process(false)
				# What the skills do; what they show is orim523_effects_main_test's, and
				# decoding every picture anew for each level takes minutes.
				preload("res://scripts/resources/current523_source_effect_selection.gd").raw_effects_in_play = false
				w.player.set_physics_process(false)
				play._orim_rules(true)
				w.rng.seed = 11
				home = w.player.global_position
				every_level()
				rates()
				no_standing_bonus()
				shield()
				shapes()
				drain()
				controlled_stay()
				summons()
				refresh_draw()
				card_and_reload()
		stage([])
		magic = null
		play.stop()
		play = null
		w.queue_free()
		w = null
		for i: int in 8: await process_frame
	print("ORIM523_SKILLS_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"evidence":evidence},ran,"오림 skills on actual Main")))
	quit(0 if failures.is_empty() else 1)

func hero() -> Dictionary: return play.orim_state()

## Actors standing at `spots` (cells from the hero), held still.
func stage(spots: Array, boss: bool = false) -> void:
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
		if boss and foes.is_empty(): actor.set_meta("dungeon_play_role","Boss")
		foes.append(actor)

func skills(owned: Dictionary) -> void:
	magic.clear(play)
	hero().spells = owned
	hero().offer = []
	hero().pending = 0
	hero().hero_max = RUN.hero_max(model,hero())
	hero().hero_hp = hero().hero_max

func pump(seconds: float, step: float = 0.05) -> void:
	for i: int in int(ceil(seconds/step)):
		if play.orim_casts(): magic.tick(play,step)

func lost() -> Array: return foes.map(func(foe: Node2D) -> int: return foe.max_hp-foe.hp)

# --- Every level --------------------------------------------------------------

## The raw rows of a spell and of everything it names: {BonusType name: value}.
func raw(id: int, into: Dictionary, depth: int = 0) -> void:
	if id<=0 or depth>3: return
	var row: Dictionary = SOURCE.row("SpellClass",id)
	for link: Dictionary in SOURCE.related("SpellBonus","SpellClassID",id):
		var bonus: Dictionary = SOURCE.row("Bonus",int(link.BonusID))
		var name: String = SOURCE.row("BonusType",int(bonus.BonusTypeID)).Name
		if name=="SpellDamageBase" and int(row.SpellCategoryID)==4: name = "LearnHeal"
		into[name] = bonus.Value
		if name in ["SpellClassID","NextSpellClassID"]: raw(int(bonus.Value),into,depth+1)
		if name!="BuffClassID": continue
		for buffed: Dictionary in SOURCE.related("BuffBonus","BuffClassID",int(bonus.Value)):
			var own: Dictionary = SOURCE.row("Bonus",int(buffed.BonusID))
			var kind: String = SOURCE.row("BonusType",int(own.BonusTypeID)).Name
			if kind=="InvokeOption":
				var option: Dictionary = SOURCE.row("InvokeOption",int(own.BonusApplicationTargetID))
				into["Invoke%d" % int(option.InvokeOptionTypeID)] = option.Param1
			elif int(row.SpellTypeID)==3: into["Passive"+kind] = own.Value
			else: into[kind] = own.Value

const SEEN_BY := {"SpellDamageBase":"hurt","HPRestoration":"healed","SpellDrainHP":"healed","Stunned":"stopped","CannotAttack":"stopped",
	"MoveSpeedDecrease":"slowed","PoisonDamageDiceNumber":"poisoned","SpellMoveMultiple":"moved","MoveSpeedBonus":"faster","Invulnerable":"untouched",
	"DamageReduction":"hurt less","DamageReductionPercent":"hurt less","UncontrollableCompanionID":"summon","NpcSummonSetID":"summon","OrimsTrailSpellTypeClear":"ready again",
	"KillNPCFixedDrainHP":"kill heals","Invoke2":"answers","Invoke10":"stronger","PassiveMoveSpeedBonus":"always faster","PassiveHPPlus":"more HP",
	"PassiveExperienceAdditionPercent":"more exp","PassiveOrimsTrailSpellCastDelayDecreasePercent":"sooner","PassiveBossPierceDamageReductionPercent":"stronger on bosses","PassiveDamageReduction":"hurt less"}

func every_level() -> void:
	var spots: Array = [Vector2(2,0),Vector2(3,0),Vector2(3,1),Vector2(4,0),Vector2(1,1),Vector2(-2,0),Vector2(-1,-1),Vector2(0,2),Vector2(0,-3),Vector2(2,2),Vector2(-3,1),Vector2(1,-2)]
	stage(spots,true)
	var idle: Array = []
	var levels: int = 0
	var kinds: Dictionary = {}
	for gid: int in model.groups:
		for level: int in 6:
			levels += 1
			if not RUN.works(model,gid,level):
				idle.append([gid,level])
				continue
			var rows: Dictionary = {}
			for entry: Dictionary in model.casts[int(model.groups[gid].levels[level].cast_group)]: raw(int(entry.spell),rows)
			var wanted: Dictionary = {}
			for name: String in rows:
				if SEEN_BY.has(name): wanted[SEEN_BY[name]] = true
			var found: Dictionary = watch(gid,level,wanted)
			for kind: String in wanted: kinds[kind] = int(kinds.get(kind,0))+1
			var missing: Array = wanted.keys().filter(func(kind: String) -> bool: return not found.has(kind))
			ck(not wanted.is_empty() and missing.is_empty(),"%s Lv%d does what its rows say; missing %s of %s" % [model.groups[gid].name,level,str(missing),str(wanted.keys())])
	evidence["levels"] = levels
	evidence["kinds"] = kinds
	ck(levels==288 and idle.size()==6 and idle.all(func(pair: Array) -> bool: return pair[0] in LEFT_OUT),"288 levels, only 고스트 바디 left out: "+str(idle))
	ck((w.player.collision_mask & foes[0].collision_layer)==0,"because no body blocks the hero")

func watch(gid: int, level: int, wanted: Dictionary) -> Dictionary:
	var start: Vector2 = home
	w.player.global_position = home
	skills({str(gid):level})
	if wanted.has("ready again"): hero().spells["132"] = 0
	hero().hero_max = 100000
	hero().hero_hp = 1000
	for foe: Node2D in foes:
		foe.hp = foe.max_hp
		foe.stun_remaining = 0.0
		foe.hold_remaining = 0.0
		foe.slow_remaining = 0.0
		foe.slow_multiplier = 1.0
		foe.poison_remaining = 0.0
		foe.poison_tick_damage = 0
	var found: Dictionary = {}
	pump(0.05)
	if float(play.modifier("move_speed"))>0.0 and magic.speed==0.0: found["always faster"] = true
	if RUN.hero_max(model,hero())>RUN.hero_max(model,{"character":2,"spells":{}}): found["more HP"] = true
	if RUN.gain(model,{"character":2,"spells":hero().spells,"exp":0,"level":1,"pending":0},1000,false)>=0:
		var other: Dictionary = {"character":2,"spells":hero().spells,"exp":0,"level":1,"pending":0}
		RUN.gain(model,other,1000,false)
		if int(other.exp)>1000: found["more exp"] = true
	if float(RUN.effects(model,hero()).cooldown)>0.0 and float(RUN.casters(model,{"spells":{"2":0,str(gid):level}})[0].period)<2000.0: found["sooner"] = true
	if wanted.has("stronger") or wanted.has("stronger on bosses"):
		skills({str(gid):level,"12":0})
		pump(0.05)
		var gone: Array = lost()
		if gone[1]==int(round(38.0*(1.05+0.05*level))): found["stronger"] = true
		if gone[1]==38 and gone[0]==int(round(38.0*(1.1+0.1*level))): found["stronger on bosses"] = true
	var guards: bool = wanted.has("untouched") or wanted.has("hurt less") or wanted.has("answers") or wanted.has("kill heals")
	# Rare effects (블리자드 10 %) get their casts; everything else shows early.
	for i: int in 2400:
		if wanted.keys().all(func(kind: String) -> bool: return found.has(kind)): break
		var before: int = int(hero().hero_hp)
		magic.tick(play,0.05)
		if int(hero().hero_hp)>before: found["healed"] = true
		if magic.speed>0.0: found["faster"] = true
		if w.player.global_position.distance_to(start)>40.0:
			found["moved"] = true
			w.player.global_position = start
		if not magic.summons.is_empty(): found["summon"] = true
		if guards:
			var left: int = magic.guard(play,foes[1],50)
			if left==0 and magic.invulnerable(): found["untouched"] = true
			elif left<50: found["hurt less"] = true
			if magic.steps.any(func(step: Array) -> bool: return int(step[1])==0): found["answers"] = true
			before = int(hero().hero_hp)
			magic.killed(play)
			if int(hero().hero_hp)>before: found["kill heals"] = true
		if wanted.has("ready again") and i>4 and int(magic.started.get(132,0))>1 and magic.clock<2900.0: found["ready again"] = true
		for foe: Node2D in foes:
			if foe.hp<foe.max_hp: found["hurt"] = true
			if foe.stun_remaining>0.0: found["stopped"] = true
			if foe.slow_multiplier<1.0: found["slowed"] = true
			if foe.poison_remaining>0.0 and foe.poison_tick_damage>0: found["poisoned"] = true
	return found

# --- Numbers ------------------------------------------------------------------

## A minute of time: starts of the chain and damage on one target.
func rates() -> void:
	stage([Vector2(2,0)])
	for level: int in 6:
		skills({"541":level})
		foes[0].hp = foes[0].max_hp
		pump(60.0)
		var period: float = [9.0,8.0,7.0,6.0,5.0,4.0][level]
		var meteors: int = [1,1,2,2,3,4][level]
		var casts: int = int(ceil(60.0/period))
		ck(int(magic.started[541])==casts,"아마겟돈 Lv%d starts every %.0f s: %d in a minute" % [level,period,int(magic.started[541])])
		ck(absi(lost()[0]/125-casts*meteors)<=meteors,"and drops %d meteors of 125 each time: %d" % [meteors,lost()[0]])
	# Only the meteors: the ruler himself (summons()) does not strike here.
	var blows: Dictionary = {}
	for id: int in model.summons:
		if id<93000: continue
		blows[id] = model.summons[id].attacks
		model.summons[id].attacks = [{"range":-9,"spell":0,"wait_ms":0.0,"weight":1}]
	for level: int in 6:
		skills({"511":level})
		foes[0].hp = foes[0].max_hp
		foes[0].global_position = w.player.global_position+play.orim_to_cells().affine_inverse().basis_xform(Vector2(2,0))
		var meteors: int = 0
		var last: int = 0
		for i: int in 1200:
			magic.tick(play,0.05)
			meteors += int((lost()[0]-last)==100)
			last = lost()[0]
		var wanted: int = [0,0,24,24,24,28][level]
		ck(int(magic.started[511])==(1 if level==5 else 2) and absi(meteors-wanted)<=1,"이계의 마왕 Lv%d: %d starts, %d meteors in a minute" % [level,int(magic.started[511]),meteors])
	magic.clear(play)
	for id: int in blows: model.summons[id].attacks = blows[id]
	skills({"162":0,"332":5})
	foes[0].hp = foes[0].max_hp
	pump(7.0)
	ck(int(magic.started[162])==10 and lost()[0]==150,"쿨타임 -30 %%: a chain of 1 s starts every 0.7 s: %d" % int(magic.started[162]))
	# An entry's own CastDelay (50 ms) does not repeat it.
	skills({"72":4})
	foes[0].hp = foes[0].max_hp
	pump(0.75)
	ck(lost()[0]==20+15+15,"에너지 볼트 Lv4: three bolts, 0.1 s apart: %d" % lost()[0])

func no_standing_bonus() -> void:
	stage([])
	w.player.global_position = home
	var start: Vector2 = home
	skills({"242":0})
	ck(float(RUN.effects(model,hero()).move_speed)==0.0 and is_equal_approx(w.player.walk_speed_multiplier(),1.0),"owning 대시 is no speed")
	pump(0.2)
	ck(magic.speed==0.0,"no speed while he dashes")
	pump(0.05)
	var cells: float = play.cells_between(start,w.player.global_position)
	ck(absf(cells-3.0)<0.1,"대시 Lv0 goes 3 cells in 0.2 s: %.2f" % cells)
	ck(is_equal_approx(magic.speed,150.0) and is_equal_approx(w.player.walk_speed_multiplier(),2.5),"then +150 %%: %.2f" % w.player.walk_speed_multiplier())
	pump(0.1)
	ck([magic.guard(play,null,10),magic.guard(play,null,10),magic.guard(play,null,10)]==[5,10,10],"and 5 less damage from the first hit, which takes that buff off")
	ck(is_equal_approx(magic.speed,150.0) and magic.buffs.keys()==[74712],"the speed stays: %s" % str(magic.buffs.keys()))
	pump(2.0)
	ck(magic.speed==0.0 and is_equal_approx(w.player.walk_speed_multiplier(),1.0) and magic.guard(play,null,10)==10,"for 2 s only")
	w.player.global_position = start
	skills({"242":0})
	pump(0.35)
	var worn: bool = magic.buffs.has(83201)
	hero().spells = {}
	pump(2.1)
	ck(worn and magic.guard(play,null,10)==10,"nobody hit him: the 5 less end after 2 s too")
	w.player.global_position = start
	skills({"242":5,"52":5})
	pump(0.3)
	ck(absf(w.player.walk_speed_multiplier()-2.95)<0.01,"이동 속도 +45 %% and 대시 +150 %% add up: %.2f" % w.player.walk_speed_multiplier())
	w.player.global_position = start
	stage([Vector2(2,0)])
	skills({"381":5})
	var interval: float = foes[0].attack_interval
	pump(0.05)
	ck(float(play.modifier("attack_speed"))==0.0 and float(RUN.effects(model,hero()).attack_speed)==0.0,"어비스 takes nothing from the hero")
	ck(is_equal_approx(foes[0].slow_multiplier,0.5) and is_equal_approx(foes[0].attack_interval,interval*2.0) and absf(foes[0].slow_remaining-4.0)<0.01,"the enemy walks and strikes at half speed for 4 s")
	hero().spells = {}
	pump(4.1)
	ck(is_equal_approx(foes[0].attack_interval,interval),"and has its own pace back")

func shield() -> void:
	stage([Vector2(1,0),Vector2(-2,0)])
	skills({"252":0})
	pump(0.05)
	ck(magic.guard(play,foes[0],500)==0,"앱솔루트 배리어: nothing gets through")
	var hp: int = int(hero().hero_hp)
	foes[0].player_hit.emit(foes[0],1,"melee")
	ck(int(hero().hero_hp)==hp,"not even a real hit")
	pump(2.0)
	foes[0].player_hit.emit(foes[0],1,"melee")
	ck(int(hero().hero_hp)==hp-10,"for 2 s; then the original 10 again")
	skills({"342":5})
	pump(0.05)
	ck(magic.guard(play,foes[0],30)==12,"이뮨 투 함 Lv5: 60 % less")
	skills({"433":5})
	pump(0.05)
	hero().hero_hp = 100
	for i: int in 200:
		foes[0].player_hit.emit(foes[0],1,"melee")
		pump(0.05)
		if int(hero().hero_hp)<100-4*(i+1): continue
		break
	ck(magic.guard(play,foes[0],10)==4,"토탈 리커버리 Lv5: 6 less")
	hero().hero_hp = 100
	magic.proc_ready.clear()
	var healed: int = 0
	for i: int in 400:
		var before: int = int(hero().hero_hp)
		magic.guard(play,foes[0],10)
		pump(0.05)
		healed += int(int(hero().hero_hp)-before==50)
		hero().hero_hp = 100
	ck(healed>=4 and healed<=7,"and 50 HP back at most every 3 s of 20 s: %d" % healed)
	# 올마이티: 99 less, regeneration, and the answering swords.
	skills({"561":5})
	hero().hero_hp = 100
	pump(0.05)
	ck(magic.guard(play,foes[0],45)==0,"올마이티: 45 becomes nothing")
	pump(0.05)
	ck(lost()[0]==80,"and is answered with 80: %d" % lost()[0])
	pump(5.5)
	ck(int(hero().hero_hp)==200,"five times 20 HP: %d" % int(hero().hero_hp))
	# 페이트 사이클 answers a hit round the hero.
	stage([Vector2(1,0),Vector2(-2,0)])
	skills({"551":3})
	pump(0.05)
	magic.guard(play,foes[0],10)
	magic.guard(play,foes[1],10)
	pump(0.05)
	ck(lost()==[50,50] and foes[1].is_stunned(),"페이트 사이클 Lv3 binds everybody near, once per 2.5 s: %s" % str(lost()))

func shapes() -> void:
	# The cutter goes through the nearest one and five cells behind it.
	stage([Vector2(2,0),Vector2(5,0),Vector2(7,0),Vector2(8,0),Vector2(3,3),Vector2(-1.9,2.1)])
	skills({"272":0})
	pump(0.05)
	ck(lost()==[16,16,16,0,0,0],"윈드 커터 pierces five cells behind its target: %s" % str(lost()))
	skills({"192":2})
	for foe: Node2D in foes: foe.hp = foe.max_hp
	pump(0.05)
	ck(lost()==[32,32,0,0,0,0],"라이트닝 goes through its five cells: %s" % str(lost()))
	# The wall stays where it was laid and burns every 0.2 s for 4 s.
	skills({"142":0})
	for foe: Node2D in foes: foe.hp = foe.max_hp
	pump(3.9)
	ck(lost()==[800,800,800,0,0,0],"파이어 월 Lv0: 20 times 40 along seven cells: %s" % str(lost()))
	# The chain hops, the evolution of 대재앙 stops at its own radius.
	stage([Vector2(4,0),Vector2(8,0),Vector2(12,0),Vector2(12,4),Vector2(20,0)])
	skills({"182":0})
	pump(0.05)
	ck(lost()==[20,20,20,20,0],"체인 라이트닝 hops 4 cells at a time: %s" % str(lost()))
	stage([Vector2(10,0),Vector2(12,0)])
	skills({"453":5})
	pump(0.05)
	ck(lost()==[60,0],"대재앙 reaches its radius of 10 cells: %s" % str(lost()))
	stage([Vector2(1,0),Vector2(9,0)],true)
	skills({"594":0})
	foes[0].set_meta("dungeon_play_role","Monster")
	foes[1].set_meta("dungeon_play_role","Boss")
	pump(0.05)
	ck(lost()==[0,22],"포커스 스트라이크 hits the boss, not the nearest: %s" % str(lost()))
	# Random: over many casts every one in reach is chosen.
	stage([Vector2(1,0),Vector2(0,2),Vector2(-3,0),Vector2(20,0)])
	skills({"232":4})
	pump(20.0)
	ck(lost().slice(0,3).all(func(gone: int) -> bool: return gone>0) and lost()[3]==0 and lost()[0]+lost()[1]+lost()[2]==40*25,"더블 라이트닝 picks at random in reach: %s" % str(lost()))

func drain() -> void:
	stage([Vector2(1,0)])
	skills({"122":4})
	hero().hero_hp = 100
	pump(0.05)
	ck(lost()[0]==20 and int(hero().hero_hp)==106,"뱀파이어릭 터치 Lv4: 30 %% of 20 = 6 HP: %d" % int(hero().hero_hp))
	skills({"152":0})
	hero().hero_hp = 100
	foes[0].hp = 10
	pump(0.15)
	ck(foes[0].dead and int(hero().hero_hp)==101,"헬 사이드: 1 HP for the kill: %d" % int(hero().hero_hp))
	pump(0.1)
	ck(magic.buffs.is_empty(),"its buff is taken off by the chain's last entry")
	# A sleeper wakes when struck, not by its own poison.
	stage([Vector2(1,0)])
	skills({"421":0})
	pump(0.05)
	ck(foes[0].is_stunned() and foes[0].poison_tick_damage==5,"판타즘: asleep, 5 a second")
	var hp: int = foes[0].hp
	foes[0]._tick_poison(1.0)
	ck(foes[0].hp==hp-5 and foes[0].is_stunned(),"the poison hurts and does not wake")
	magic.hurt(play,foes[0],1.0,true)
	magic.strike(play,model.rules[74442],foes[0])
	ck(not foes[0].is_stunned(),"a blow does")
	# Bosses shrug controls off (NpcSpecialResistance 1000 %).
	stage([Vector2(1,0)])
	foes[0].set_meta("declared_npc",79142)
	skills({"222":0})
	pump(4.0)
	ck(lost()[0]>0 and not foes[0].is_stunned() and not foes[0].is_held(),"a boss is hurt and not held")

## The check that brings stranded enemies back to the edge of the screen leaves
## those alone who stand because a skill stopped them.
func controlled_stay() -> void:
	for owned: Dictionary in [{"421":5},{"222":0},{"521":5}]:
		stage([Vector2(3,0)])
		skills(owned)
		var foe: Node2D = foes[0]
		for i: int in 200:
			if foe.is_stunned(): break
			pump(0.05)
		hero().spells = {}
		magic.steps.clear()
		foe.stun_remaining = maxf(foe.stun_remaining,7.0)
		var at: Vector2 = foe.global_position
		var stood: int = 0
		while foe.is_stunned() and stood<60:
			play._orim_recall_stranded()
			stood += int(foe.global_position==at)
			foe.hold_remaining = 0.0
			foe._tick_stun(1.0)
		ck(stood>=7 and foe.global_position==at,"%s: a stopped enemy stays for all of its %d s" % [str(owned),stood])
		foe.hold_remaining = 6.0
		for i: int in 6: play._orim_recall_stranded()
		ck(foe.global_position==at,"%s: so does a bound one" % str(owned))
		foe.hold_remaining = 0.0
		for i: int in play.ORIM_STRANDED_SECONDS-1: play._orim_recall_stranded()
		ck(foe.global_position==at,"%s: free again it has its full time to find a way" % str(owned))
		play._orim_recall_stranded()
		ck(play.cells_between(foe.global_position,at)>2.5,"%s: and only a stranded one comes back from the edge" % str(owned))

func summons() -> void:
	stage([Vector2(3,0),Vector2(3,1),Vector2(5,0)])
	skills({"282":0})
	pump(0.05)
	ck(magic.summons.size()==1 and int(magic.summons[0].body.id)==80362 and magic.summons[0].view!=null,"근거리 소환 Lv0: one 버그베어 with its original body")
	pump(17.0)
	ck(magic.summons.size()==1,"it stays 95 % of 18 s")
	pump(0.9)
	ck(magic.summons.is_empty(),"and is gone at 17.1 s")
	ck(lost()[0]+lost()[1]>=70*3 and foes.any(func(foe: Node2D) -> bool: return foe.is_stunned()),"it struck, howled and stunned meanwhile: %s" % str(lost()))
	pump(0.2)
	ck(magic.summons.size()==1,"the next one comes with the next cast")
	hero().spells["332"] = 5
	var most: int = 0
	for i: int in 60*20:
		magic.tick(play,0.05)
		most = maxi(most,magic.summons.size())
	ck(most==2,"with -30 %% cooldown two stand together, none is replaced: %d" % most)
	for foe: Node2D in foes: foe.hp = foe.max_hp
	skills({"401":0})
	pump(3.4)
	ck(lost().max()==204 and lost().min()>=0,"폭탄 골렘 walks up and explodes once for 204: %s" % str(lost()))
	for foe: Node2D in foes: foe.hp = foe.max_hp
	skills({"401":4})
	pump(0.05)
	ck(magic.summons.size()==2,"Lv4 calls two")
	skills({"292":5})
	pump(3.0)
	ck(foes.all(func(foe: Node2D) -> bool: return (foe.max_hp-foe.hp)%127==0 and foe.hp<foe.max_hp),"도펠겡어's arrows split over all: %s" % str(lost()))
	stage([])
	skills({"302":0})
	pump(0.05)
	ck(magic.summons.size()==1,"a summon needs no enemy")
	skills({"511":0})
	pump(29.0)
	ck(magic.summons.size()==0 or magic.summons.all(func(body: Node2D) -> bool: return body._dying>=0.0),"the ruler of Lv0 leaves before his next coming")
	skills({"511":5})
	pump(120.0)
	ck(magic.summons.size()==1 and int(magic.started[511])==1 and magic.invulnerable(),"Lv5: once a run, and he stays")
	for i: int in 30: magic._call_summon(play,80362,282 if i<0 else 511)
	ck(magic.summons.size()==RULES.SUMMON_CAP and magic.summons_over==31-RULES.SUMMON_CAP,"the cap is counted, not silent: %d over" % magic.summons_over)
	var bodies: Array = magic.summons.duplicate()
	magic.clear(play)
	ck(magic.summons.is_empty() and bodies.all(func(body: Node2D) -> bool: return body.is_queued_for_deletion()),"all leave with the run")

func refresh_draw() -> void:
	skills({"2":0,"52":0})
	hero().spells.merge({"72":5,"12":5})
	var synergies: Array = model.synergies.map(func(synergy: Dictionary) -> int: return int(synergy.result))
	for synergy: Dictionary in model.synergies:
		for need: Dictionary in synergy.requires: hero().spells[str(int(need.group))] = 5
	hero().spells.erase("433")
	var some: Array = RUN.candidates(model,hero())
	ck(some.any(func(gid: int) -> bool: return gid in synergies),"a level-up can show a synergy skill")
	ck(not RUN.refresh_candidates(model,hero()).any(func(gid: int) -> bool: return gid in synergies),"a refresh never does")
	skills({"2":0})
	ck(RUN.hidden_candidates(model,hero())==[433,453,493],"three hidden skills")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var secret: int = 0
	var cards: int = 0
	var early: int = 0
	for i: int in 4000:
		for gid: int in RUN.offer(model,hero(),rng,true):
			cards += 1
			secret += int(gid in [433,453,493])
		early += int(RUN.offer(model,hero(),rng).any(func(gid: int) -> bool: return gid in [433,453,493]))
	ck(early==0,"a level-up never shows one")
	ck(cards==12000 and absf(float(secret)/float(cards)-0.05)<0.008,"5 %% of the refreshed cards: %.4f" % (float(secret)/float(cards)))
	for refreshed: bool in [false,true]:
		var odds: Array = RUN.card_chances(model,hero(),refreshed)
		var total: float = 0.0
		var hidden: float = 0.0
		for row: Dictionary in odds:
			total += float(row.percent)
			hidden += float(row.percent) if bool(row.hidden) else 0.0
		ck(absf(total-100.0)<0.001 and absf(hidden-(5.0 if refreshed else 0.0))<0.001,"the odds add up to 100, hidden %.2f" % hidden)
	for gid: int in [52,62,242,252,332]: hero().spells[str(gid)] = 0
	ck(RUN.hidden_candidates(model,hero())==[453],"no free utility slot, no hidden utility skill")
	hero().spells["453"] = 0
	ck(RUN.candidates(model,hero()).has(453),"an owned hidden skill rises by ordinary cards")
	hero().offer = []

func card_and_reload() -> void:
	stage([Vector2(1,0),Vector2(2,0)])
	skills({"541":5,"162":0,"252":5})
	pump(0.05)
	var waiting: int = magic.steps.size()
	hero().offer = [2]
	var at: float = magic.clock
	var hp: Array = lost()
	for i: int in 40: play.tick(0.05,int(Time.get_unix_time_from_system()))
	ck(waiting>0 and magic.steps.size()==waiting and magic.clock==at and lost()==hp,"a card holds the queued steps, buffs and walls")
	ck(play.choose_skill(2).get("ok",false),"the card is taken")
	# The ticks above brought the first wave; its bodies are not part of this.
	for token: String in play.actors.keys():
		if not play.actors[token] in foes:
			play.actors[token].free()
			play.actors.erase(token)
	var stood: Array = lost()
	pump(3.5)
	ck(lost()[0]>=stood[0]+500 and int(magic.started[541])==1,"and the four meteors of the waiting chain fall: %d" % (lost()[0]-stood[0]))
	# A save in the middle: chains, buffs and summons start over, nothing breaks.
	hero().spells["282"] = 0
	pump(0.1)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(play.snapshot()))
	ck(play.valid(saved).is_empty() and not JSON.stringify(saved).contains("summons"),"the saved run holds nothing of the runner")
	ck(play.restore(saved) and play.hero_run(),"and loads: "+play.problem)
	ck(magic.steps.is_empty() and magic.summons.is_empty() and magic.buffs.is_empty() and magic.clock==0.0,"the runner starts empty")
	stage([Vector2(1,0),Vector2(2,0)])
	hero().offer = []
	magic.tick(play,0.05)
	ck(magic.invulnerable() and int(magic.started.get(162,0))==1 and magic.summons.size()==1,"and casts again at once")
	# A golem without a picture (its body is not in the pack) ends the run with its
	# last spell: clear() has taken it, it is not put by for the next cast.
	skills({})
	stage([Vector2(1,0)])
	pump(0.05)
	hero().spells = {"401":0}
	magic._call_summon(play,int(model.rules[int(model.casts[int(model.groups[401].levels[0].cast_group)][0].spell)].summon[0]),401)
	var golem: Node2D = magic.summons[0]
	golem.view.free()
	golem.view = null
	golem.until = 0.0
	golem.global_position = foes[0].global_position
	foes[0].set_meta("dungeon_play_role","Boss")
	foes[0].hp = 1
	hero().spells = {}
	magic.tick(play,0.05)
	ck(str(play.state.active.get("status",""))=="cleared" and magic.summons.is_empty() and magic._stash.is_empty() and golem.is_queued_for_deletion(),"a body without a picture that ends the run is not kept")
	ck(play.restore(saved) and play.hero_run(),"the run loads again: "+play.problem)
	hero().offer = []
	stage([Vector2(1,0),Vector2(2,0)])
	magic.tick(play,0.05)
	# The end of the run ends all of it, also from inside a loop.
	foes[0].set_meta("dungeon_play_role","Boss")
	foes[0].hp = 1
	pump(1.0)
	ck(str(play.state.active.get("status",""))=="cleared" and magic.steps.is_empty() and magic.summons.is_empty() and magic.buffs.is_empty(),"the boss killed by a spell ends everything")
	ck(is_equal_approx(w.player.skill_speed_multiplier,1.0) and not play.orim_casts(),"no speed is left")
