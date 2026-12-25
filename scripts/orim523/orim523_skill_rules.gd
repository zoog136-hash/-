extends RefCounted
## What the 48 오림의 흔적 skills do, read from the original rows into typed
## fields: SpellClass -> SpellBonus/BuffBonus -> Bonus/BonusType, InvokeOption,
## and the NpcClass/NpcAttack/NpcAttribute rows of the summoned bodies. Added
## once to the same cached model; orim523_cast.gd plays them. Its own file for the
## same reason as orim523_npc_rules.gd: orim523.gd is an input of a startup bake.
const MODEL = preload("res://scripts/orim523/orim523.gd")
const NPC = preload("res://scripts/orim523/orim523_npc_rules.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")

## --- TWILIGHT 근사 / 추정 -----------------------------------------------------
## Every number and reading of the skills that no original row states, together
## (docs/orim523_missing_rules.md "스킬 실행 규칙").
## 추정: the cast rows' own TargettingTypeID has no name table. 2 is "무작위" and
## 44 "보스 몬스터" in the card texts, 12 the nearest in the client's sample text,
## 32 stands on self spells only. 22 (파이어 월, 라이트닝: "정면") is taken as nearest.
const AIM_RANDOM := 2
const AIM_BOSS := 44
## 근사: half the width of a piercing line and of a wall, in cells. Bodies stand
## between cells here, so one more quarter than half a cell counts as touched.
const LINE_HALF_CELLS := 0.75
## 근사: an attack with nobody in reach waits this long before it looks again.
const RETRY_MS := 100.0
## 근사: no cast repeats faster (the smallest original CastDelay is 50 ms; the
## cooldown bonus does not go below it).
const MIN_PERIOD_MS := 50.0
const COOLDOWN_CAP := 90.0
## 근사: the original names no poison interval; the repository's own average roll
## once a second (player_skills523.gd).
const POISON_SECONDS := 1.0
## 근사: a debuff's length is drawn evenly between its two rows, and
## NpcSpecialResistance is taken off its chance.
## Original: the dash row's NextSpellDelay, after which its speed buff starts.
const DASH_MS := 200.0
## 결정 2026-12-24 (추정): one summon per cast, none replaced; it stays 95 % of the
## CastDelay of the skill's highest level.
const SUMMON_LIFE_SHARE := 0.95
## 근사: 이계의 마왕 Lv5 has a CastDelay of 30 minutes (once a run). Its other levels
## would pile up rulers for the whole run, so there each level's own CastDelay
## counts when the highest one is longer than a run.
const SUMMON_LIFE_LIMIT_MS := 420000.0
## 추정: UncontrollableCompanionID has no table in the client. Names, levels and
## order of the NpcClass rows match one to one.
const COMPANIONS := {2:80362,12:80372,22:80382,32:80392,42:80402,52:80412,
	62:80422,72:80432,82:80442,92:80452,102:80462,112:80472,
	122:80482,132:80492,142:80502,152:80512,162:80522,172:80532,
	183:90903,193:90903,203:90903,213:90903,223:90903,233:90913,
	251:93991,261:94231,271:94241,281:94251,291:94261,301:94271}
## 추정: NpcSummonSet has no table either. Lv4's card says "소환 수량 증가" (two is
## 근사), Lv5's "상위의 골렘".
const SUMMON_SETS := {2981:[82871],2991:[82871,82871],3011:[82881]}
## 근사: more bodies than this cost a phone frame too much (시간 여행자 makes summon
## skills ready again and again). The oldest one leaves first; the runner counts
## them in summons_over.
const SUMMON_CAP := 12
## 근사: how far from the hero a summon looks for enemies, how near it follows and
## from where it comes back to his side (cells). Enemies do not attack it.
const SUMMON_SIGHT := 8.0
const SUMMON_FOLLOW := 2.0
const SUMMON_LEASH := 11.0
## 근사: NpcAttack.FixedDelayTime is the wait before the same row is used again
## (기르타스: 12000 and 10000 are also those spells' CastDelay), Prob the weight
## among the rows that are ready, and the blow lands this far into the swing.
const SUMMON_HIT_SHARE := 0.5
## 결정 2026-12-24 (추정): a hidden skill comes only from 새로고침, 5 % per card.
const HIDDEN_CHANCE := 0.05
## Pictures (orim523_effects.gd).
## 추정: SpellEffectTypeID has no name table. 1 and 11 travel and then burst at the
## target (their rows are bolts, balls and blades), 64 runs along the pierced
## line, 21 and 31 stand where they strike.
const FX_FLYING := [1,11,64]
## 추정: two actions of one status or ground sprite are its walking and standing
## picture; what lies on the ground or round a body is drawn standing.
const FX_STANDING_ACTION := 3
## Original: this sprite has one empty frame. Nothing is played for it.
const FX_BLANK := 2507
## 근사: no row names a flight's speed. 900 px/s is the speed of the hero's
## ordinary magic flight; the damage itself is dealt at the cast.
const FX_FLIGHT_SPEED := 900.0
## 근사: more pictures than this at once cost a phone frame too much and hide the
## fight: one-shots and flights, those a summon may ask for, and the lasting ones
## (states on bodies, walls). One over the limit is not drawn; it still hits.
const FX_SHOTS := 24
const FX_SUMMON_SHOTS := 14
const FX_LOOPS := 20
const FX_SPARE := 6
## 근사: a flame is about four cells wide: one on each cell of a wall is a solid
## black and yellow bar. The wall itself burns on every cell.
const FX_WALL_STEP := 2
## 근사: pictures sort among the bodies by their place; one that stands before the
## hero within this many pixels (beside, below: as far as the large ones reach)
## is drawn under all bodies, so he stays in sight in the thick of the enemies.
const FX_BEFORE_PX := Vector2(260,450)
## 근사: the original frames last 1/24 s and more; pictures step this often.
const FX_STEP := 1.0/30.0

## --- Original numbers ---------------------------------------------------------
const PASSIVE_TYPE := 3
const TARGET_SELF := 1
const TARGET_PATH := 52
const BUFF_CATEGORY := 2
const HEAL_CATEGORY := 4
const INVOKE_SCALE := 10
const INVOKE_DEFENCE := 2
const DEATH_SPELL := 31
const HOLD_RESISTANCE := 7
const ADDED := "rules"
## StatusEffectAttr kinds that are pictures: 8 the state's own, 48 an aura.
const STATUS_PICTURES := [8,48]

static func _i(value: Variant) -> int:
	return int(value) if typeof(value) in [TYPE_INT,TYPE_FLOAT] else 0

static func installed() -> Dictionary:
	return extend(SOURCE,NPC.installed())

## Adds to `data` rules {SpellClass id -> rule}, summons {NpcClass id -> body},
## resist {NpcClass id -> {type -> %}} and groups[].summon_ms; returns `data`.
static func extend(src: Variant, data: Dictionary) -> Dictionary:
	if not data.get("ok",false) or data.has(ADDED): return data
	var look: Dictionary = {"units":{},"denominators":{},"kinds":{},"spell_types":{}}
	for row: Dictionary in src.rows("Unit"): look.units[_i(row.ID)] = str(row.get("Name",""))
	for row: Dictionary in src.rows("UIUnit"): look.denominators[_i(row.get("UnitID"))] = _i(row.get("Denominator"))
	for row: Dictionary in src.rows("OrimsTrailSpellType"): look.spell_types[_i(row.ID)] = str(row.get("Name",""))
	data[ADDED] = {}
	data["summons"] = {}
	# Rows marked TestSpell show their pictures only when an Orim chain owns them
	# (파이어 월, 라이트닝, 아마겟돈).
	look["chained"] = {}
	for cast: Array in data.casts.values():
		for entry: Dictionary in cast: look.chained[int(entry.spell)] = true
	data["fx_gaps"] = {}
	for row: Dictionary in src.rows("EffectObjectRestrictDelay"): data.fx_gaps[_i(row.get("SpriteID"))] = float(_i(row.get("Delay")))
	for id: int in data.spells: _rule(src,data,look,id)
	data["resist"] = {}
	for npc_id: int in data.npc:
		for row: Dictionary in src.related("NpcSpecialResistance","NpcClassID",npc_id):
			if not data.resist.has(npc_id): data.resist[npc_id] = {}
			data.resist[npc_id][_i(row.get("SpecialResistanceTypeID"))] = float(_i(row.get("Value")))/10000.0
	for group: Dictionary in data.groups.values(): group["summon_ms"] = _summon_ms(data,group)
	return data

static func rule_of(data: Dictionary, entry: Dictionary) -> Dictionary:
	return data.get(ADDED,{}).get(int(entry.spell),{})

static func _first_delay(data: Dictionary, group: Dictionary, level: int) -> float:
	var cast: Array = data.casts.get(int(group.levels.get(level,{}).get("cast_group",0)),[])
	return 0.0 if cast.is_empty() else float(rule_of(data,cast[0]).get("delay_ms",0))

static func _summon_ms(data: Dictionary, group: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var top: float = _first_delay(data,group,int(group.max_level))
	for level: int in group.levels:
		out[level] = (top if top<=SUMMON_LIFE_LIMIT_MS else _first_delay(data,group,level))*SUMMON_LIFE_SHARE
	return out

## [{type, value, target}] of one owner's bonus rows; a percentage unit through its
## UIUnit denominator (30.0 = 30 %), any other as it is.
static func _bonuses(src: Variant, look: Dictionary, table: String, field: String, id: int) -> Array:
	var out: Array = []
	for link: Dictionary in src.related(table,field,id):
		if _i(link.get("MinSpellLevel"))!=0: continue
		var bonus: Dictionary = MODEL._one(src,"Bonus",_i(link.get("BonusID")))
		var type_id: int = _i(bonus.get("BonusTypeID"))
		if not look.kinds.has(type_id):
			var type: Dictionary = MODEL._one(src,"BonusType",type_id)
			var unit: int = _i(type.get("UnitID"))
			var denominator: int = int(look.denominators.get(unit,0))
			look.kinds[type_id] = [str(type.get("Name","")),float(denominator) if str(look.units.get(unit,""))=="Percentage" and denominator>0 else 1.0]
		out.append({"type":look.kinds[type_id][0],"value":float(_i(bonus.get("Value")))/float(look.kinds[type_id][1]),"target":_i(bonus.get("BonusApplicationTargetID"))})
	return out

static func _rule(src: Variant, data: Dictionary, look: Dictionary, id: int) -> Dictionary:
	var rules: Dictionary = data[ADDED]
	if rules.has(id): return rules[id]
	var row: Dictionary = MODEL._one(src,"SpellClass",id)
	var rule: Dictionary = {}
	rules[id] = rule
	if row.is_empty(): return rule
	rule.merge({"id":id,"passive":_i(row.get("SpellTypeID"))==PASSIVE_TYPE,"target":_i(row.get("TargettingTypeID")),
		"category":_i(row.get("SpellCategoryID")),"radius":_i(row.get("TargetAreaRadius")),"range":_i(row.get("CastRange")),
		"back":_i(row.get("BackwardPathCount")),"delay_ms":_i(row.get("CastDelay")),
		"damage":0.0,"heal":0,"drain":0.0,"chain":0,"chain_range":0,"chain_max":0,"scatter":false,
		"chance":100.0,"resist":0,"least":0.0,"most":0.0,"seconds":0.0,
		"stun":false,"hold":false,"wakes":false,"slow":0.0,"attack_slow":0.0,"poison":0.0,
		"buff":0,"buff_group":0,"speed":0.0,"reduction":0.0,"reduction_pct":0.0,"invulnerable":false,"ghost":false,"kill_heal":0,
		"scale":0.0,"procs":[],"cancel":0,"keep":0,"dash":0,"summon":[],"clear":"","dies":false,
		"plate_ms":0.0,"plate_step_ms":0.0,"plate_debuff_always":false,"also":[],"next":0,
		"fx":_pictures(row,look),"status":[],"kill_fx":0})
	var heals: bool = int(rule.category)==HEAL_CATEGORY
	var cap: float = 100.0
	for bonus: Dictionary in _bonuses(src,look,"SpellBonus","SpellClassID",id):
		var value: float = bonus.value
		match str(bonus.type):
			"SpellDamageBase": rule["heal" if heals else "damage"] = int(value) if heals else value
			"HPRestoration": rule.heal = int(value)
			"SpellDrainHP": rule.drain = value
			"ChainReactionCount": rule.chain = int(value)
			"ChainReactionRange": rule.chain_range = int(value)
			"ChainReactionMaxRange": rule.chain_max = int(value)
			"ChainReactionScattering": rule.scatter = value>0.0
			"SpellHitProbabilityBase": rule.chance = value
			"SpellHitProbabilityMax": cap = value
			"SpecialResistanceTypeID": rule.resist = int(value)
			"SpellDebuffMinDuration": rule.least = value
			"SpellDebuffMaxDuration": rule.most = value
			"SpellBuffDuration": rule.seconds = value
			"SpellBuffGroup": rule.cancel = int(value)
			"CancelGroupExceptBuffClassID": rule.keep = int(value)
			"SpellMoveMultiple": rule.dash = int(value)
			"UncontrollableCompanionID": rule.summon = [COMPANIONS[int(value)]] if COMPANIONS.has(int(value)) else []
			"NpcSummonSetID": rule.summon = SUMMON_SETS.get(int(value),[])
			"OrimsTrailSpellTypeClear": rule.clear = str(look.spell_types.get(int(value),""))
			"SpellPlateDuration": rule.plate_ms = value
			"SpellPlateInterval": rule.plate_step_ms = value
			"SpellPlateDebuffEveryTime": rule.plate_debuff_always = value>0.0
			"IgnoreDieStatus": rule.dies = value>0.0
			"SpellClassID": rule.also.append(int(value))
			"NextSpellClassID": rule.next = int(value)
			"BuffClassID": _buff(src,look,rule,int(value))
	rule.chance = minf(float(rule.chance),cap)
	rule.most = maxf(float(rule.most),float(rule.least))
	for nested: int in rule.also: _rule(src,data,look,nested)
	if int(rule.next)>0: _rule(src,data,look,int(rule.next))
	for proc: Dictionary in rule.procs: _rule(src,data,look,int(proc.spell))
	for npc_id: int in rule.summon: _summon(src,data,look,npc_id)
	return rule

## The row's own sprites: {type, action, effect, blast, caster, success}, {} for a
## TestSpell row outside the Orim chains.
static func _pictures(row: Dictionary, look: Dictionary) -> Dictionary:
	if bool(row.get("TestSpell",false)) and not look.chained.has(_i(row.get("ID"))): return {}
	return {"type":_i(row.get("SpellEffectTypeID")),"action":_i(row.get("EffectSpriteActionNo")),"effect":_i(row.get("EffectSpriteID")),
		"blast":_i(row.get("EffectExplosionSpriteID")),"caster":_i(row.get("CasterEffectSpriteID")),"success":_i(row.get("SuccessEffectSpriteID"))}

static func _buff(src: Variant, look: Dictionary, rule: Dictionary, buff_id: int) -> void:
	var row: Dictionary = MODEL._one(src,"BuffClass",buff_id)
	var hero: bool = int(rule.category)==BUFF_CATEGORY
	rule.buff = buff_id
	rule.buff_group = _i(row.get("BuffGroupID"))
	rule.wakes = _i(row.get("IsEraseOnAttacked"))!=0
	var stands: bool = false
	var harmless: bool = false
	var dice: float = 0.0
	var spots: float = 0.0
	for bonus: Dictionary in _bonuses(src,look,"BuffBonus","BuffClassID",buff_id):
		var value: float = bonus.value
		match str(bonus.type):
			"Stunned": rule.stun = value>0.0 and not hero
			"CannotMove": stands = value>0.0
			"CannotAttack": harmless = value>0.0
			"MoveSpeedBonus": if hero: rule.speed += value
			"MoveSpeedDecrease": if not hero: rule.slow = value
			"AttackSpeedBonus": if not hero and value<0.0: rule.attack_slow = -value
			"PoisonDamageDiceNumber": dice = value
			"PoisonDamageDiceSpotCount": spots = value
			"DamageReduction": rule.reduction += value
			"DamageReductionPercent": rule.reduction_pct += value
			"Invulnerable": rule.invulnerable = value>0.0
			"IgnoreMoveOccupy": rule.ghost = value>0.0
			"KillNPCFixedDrainHP": rule.kill_heal = int(value)
			"KillNPCDrainEffectSpriteID": rule.kill_fx = int(value)
			"StatusEffectID":
				for attr: Dictionary in src.related("StatusEffectAttr","StatusEffectID",int(value)):
					if _i(attr.get("StatusEffectAttrType")) in STATUS_PICTURES and _i(attr.get("GenderID"))==0: rule.status.append(_i(attr.get("Value")))
			"InvokeOption": _invoke(src,rule,int(bonus.target),value)
	if hero: return
	# A buff that takes both moving and attacking is a full stop, whatever its
	# name (빙결, 홀드, 수면); one that takes only the moving is a hold.
	if stands and harmless: rule.stun = true
	elif stands: rule.hold = true
	rule.poison = dice*(spots+1.0)/2.0

## InvokeOptionType 10 scales the hero's spell damage, 2 answers a hit with a
## spell. 11 (카운터 배리어) has a factor of 0 in its only row here: a picture.
static func _invoke(src: Variant, rule: Dictionary, id: int, chance: float) -> void:
	var option: Dictionary = MODEL._one(src,"InvokeOption",id)
	match _i(option.get("InvokeOptionTypeID")):
		INVOKE_SCALE:
			if bool(option.get("BySpellAttack",false)): rule.scale += float(_i(option.get("Param1")))/10000.0-100.0
		INVOKE_DEFENCE:
			rule.procs.append({"chance":chance,"spell":_i(option.get("Param1")),"least":_i(option.get("Param2")),"missed":bool(option.get("Param4",false))})

static func _summon(src: Variant, data: Dictionary, look: Dictionary, npc_id: int) -> void:
	if data.summons.has(npc_id): return
	var body: Dictionary = {"id":npc_id,"name":str(MODEL._one(src,"NpcClass",npc_id).get("Name","")),"speed_pct":0.0,"attack_pct":0.0,"last":0,"attacks":[]}
	data.summons[npc_id] = body
	for row: Dictionary in src.related("NpcAttribute","NpcClassID",npc_id):
		var value: int = _i(row.get("Value"))
		match _i(row.get("NpcAttributeTypeID")):
			NPC.NPC_SPEED_BUFF:
				body.speed_pct = NPC._buff_sum(src,value,"MoveSpeedBonus","MoveSpeedDecrease",look.units,look.denominators)
				body.attack_pct = NPC._buff_sum(src,value,"AttackSpeedBonus","",look.units,look.denominators)
			DEATH_SPELL:
				body.last = value
				_rule(src,data,look,value)
	for row: Dictionary in src.related("NpcAttack","NpcClassID",npc_id):
		var spell: int = _i(row.get("SpellID")) if bool(row.get("IsSpell",false)) else 0
		# The golem's own attack row is its explosion, the same spell as its last.
		if spell>0 and bool(_rule(src,data,look,spell).get("dies",false)): continue
		body.attacks.append({"range":maxi(1,_i(row.get("Range"))),"spell":spell,"wait_ms":float(_i(row.get("FixedDelayTime"))),"weight":maxi(1,_i(row.get("Prob"))),
			"DiceCount":_i(row.get("DiceCount")),"DiceSpots":_i(row.get("DiceSpots")),"DiceBonus":_i(row.get("DiceBonus"))})

## Whether an enemy gets anything from it.
static func harms(rule: Dictionary) -> bool:
	return float(rule.damage)>0.0 or bool(rule.stun) or bool(rule.hold) or float(rule.slow)>0.0 or float(rule.attack_slow)>0.0 or float(rule.poison)>0.0

## Names of what one spell does here, its nested ones included; [] = nothing.
## Left out: 고스트 바디 (IgnoreMoveOccupy). No body blocks the hero in this game, so
## walking through them would be a card that changes nothing.
static func acts(data: Dictionary, spell_id: int) -> Array:
	var rule: Dictionary = data.get(ADDED,{}).get(spell_id,{})
	var out: Array = []
	if rule.is_empty(): return out
	for key: String in ["damage","heal","drain","slow","attack_slow","poison","speed","reduction","reduction_pct","kill_heal","scale","dash"]:
		if float(rule[key])!=0.0: out.append(key)
	for key: String in ["stun","hold","invulnerable"]:
		if bool(rule[key]): out.append(key)
	if not (rule.summon as Array).is_empty(): out.append("summon")
	if not str(rule.clear).is_empty(): out.append("clear")
	if float(rule.plate_ms)>0.0: out.append("plate")
	if int(rule.chain)>0: out.append("chain")
	if bool(rule.passive):
		var found: Dictionary = data.spells.get(spell_id,{}).get("effects",{})
		for key: String in ["move_speed","max_hp","exp","cooldown","boss_damage"]:
			if float(found.get(key,0))!=0.0: out.append(key)
	for proc: Dictionary in rule.procs: out.append_array(acts(data,int(proc.spell)).map(func(name: String) -> String: return "proc_"+name))
	for nested: int in rule.also: out.append_array(acts(data,nested))
	if int(rule.next)>0: out.append_array(acts(data,int(rule.next)))
	return out

static func level_acts(data: Dictionary, gid: int, level: int) -> Array:
	var out: Array = []
	for entry: Dictionary in data.casts.get(int(data.groups.get(gid,{}).get("levels",{}).get(level,{}).get("cast_group",0)),[]):
		for name: String in acts(data,int(entry.spell)):
			if not name in out: out.append(name)
	return out
