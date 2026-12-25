extends RefCounted
## Contextual source invokes. No passive flattening, persistence or nested attacks.
const OPTION_PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const ITEM_ROWS=preload("res://scripts/resources/current523_definition_rows.gd")
const INPUT=preload("res://scripts/cards/current523_option_combat_input.gd")
const RELIC=preload("res://scripts/cards/patch523_slot_data.gd")
const Cards=preload("res://scripts/card_draw_fusion.gd")
const AREA_INVOKES := {
	9512:{"spell":64022,"target_kind":374,"siege_kind":234,"fixed":false},
	20894:{"spell":119094,"target_kind":10,"siege_kind":0,"fixed":true},
	# 할파스 어비스 크래시. Its NextSpell 116434 only takes the clan raids' 마안
	# buffs away, which nobody in this game has.
	20364:{"spell":116424,"target_kind":374,"siege_kind":234,"fixed":false,"idle_next":116434},
}
## InvokeOption -> SpellClass whose rows equipment_proc_spell523 runs as they are:
## 린드비오르 디스펠 (4-6 s: no spells, 30% slower to walk and to attack).
const PLANNED := {11811:70951}
## 영광의 면류관 카이저: 200 + 10 dice of 10, then fear for 4-6 s. TargetKind 52
## (players), so AI users only. "서로를 공격" (AttackRandomCompany) has no receiver.
const KAISER_OPTION := 15538
const KAISER_SPELL := 87638
## 도펠겡어 그랩: the main stat of the player's class +15 for 5 s. TargetKind 52,
## so AI users only; they have no main stat that could lose 15.
const GRAB_OPTION := 1584
const GRAB_SPELL := 41534
const STAT_KEYS := {"Strength":"strFlat","Dexterity":"dexFlat","Intelligence":"intFlat"}
const PROC=preload("res://scripts/crafting/equipment_proc_spell523.gd")
const AURA=preload("res://scripts/crafting/enchant_aura523.gd")
const SOURCE_AREA_POLICY=preload("res://data/skills/current523_distance_input_policy.json")
const DARKNESS_OPTION := 15138 # InvokeOption -> SpellClass 86588 -> BuffClass 75428
const DARKNESS_STATUS := {"status":"dark","status_chance":1.0}
const DARKNESS_SPELL_UNITS := {
	"SpellDebuffMinDuration":"Seconds","SpellDebuffMaxDuration":"Seconds",
	"BuffClassID":"BuffClassID","SpecialResistanceTypeID":"SpecialResistanceTypeID",
}
const ANTARAS_HOLD_OPTION := 751
const ANTARAS_HOLD_UNITS := {
	"SpecialResistanceTypeID":"SpecialResistanceTypeID","BuffClassID":"BuffClassID",
	"SpellDebuffMinDuration":"Seconds","SpellDebuffMaxDuration":"Seconds",
	"SpellHitProbabilityBase":"Percentage","SpellHitProbabilityMax":"Percentage",
}
var runtime_ref: WeakRef
var runtime: RefCounted:
	get:return runtime_ref.get_ref() if runtime_ref!=null else null
var cooldowns: Dictionary:
	get:return runtime.world.skill_cooldowns if runtime!=null and runtime.world!=null else {}
var targets: Array[WeakRef]=[]
var busy: bool=false
var fired: Array[int]=[]
var visual_results: Dictionary={}
func configure(value: RefCounted) -> void:runtime_ref=weakref(value)
func active() -> Dictionary:
	var out: Dictionary={}
	if runtime==null or not is_instance_valid(runtime.world) or runtime.save_blocked or not runtime.problem.is_empty() or not runtime.core.native_mode:return out
	runtime._sync_native_context()
	for category: String in Cards.CATEGORIES:
		var record: Dictionary=runtime.world.equipped_catalog.get(category,{})
		if not preload("res://scripts/lineagem_base508.gd").native(record):continue
		var identity: String=Cards.card_id(record)
		if runtime.is_awakened(category,identity):out[identity]=runtime.core.definition(category,identity)
		if category in ["변신","성물"] and runtime.core.owned({"owned":runtime.world.card_draw_fusion.owned},category,identity):
			var verified: Dictionary = preload("res://scripts/lineagem_base508.gd").canonical(record)
			var base_rows: Array = verified.get("source_card_base_invokes",[])
			if not base_rows.is_empty() and (category=="변신" or runtime.core.native_material_available(verified)):
				_append_base_invokes(out,identity,verified.get("source_original_card",{}),base_rows)
	var main: Dictionary=runtime.world.equipped_catalog.get("마법인형",{})
	if preload("res://scripts/lineagem_base508.gd").native(main):
		var identity: String=Cards.card_id(main)
		if runtime.core.owned({"owned":runtime.world.card_draw_fusion.owned},"마법인형",identity):_add_doll_invokes(out,identity,false)
	var secondary: String=runtime.active_subslot_identity()
	if not secondary.is_empty():_add_doll_invokes(out,secondary,true)
	var relic: String=runtime.active_subslot_identity(true)
	if not relic.is_empty():
		var row: Dictionary=RELIC.relic_subslot_buff(preload("res://scripts/cards/native_relic_subslot.gd").identity_key(relic))
		if not row.is_empty():out["relic_subslot11:"+relic]={"native_source":{"card":row.card,"effects":row.effects}}
	return out
func _add_doll_invokes(out: Dictionary,identity: String,secondary: bool) -> void:
	var row: Dictionary=preload("res://scripts/cards/native_doll_subslot.gd").subslot_row(identity) if secondary else INPUT.primary_doll_buff(identity)
	if row.is_empty():return
	var rows: Array=[]
	for effect: Dictionary in row.effects:
		if effect.type.Name!="InvokeOption":continue
		if not secondary and int(row.card.ID)==11692 and int(effect.bonus.BonusApplicationTargetID)==ANTARAS_HOLD_OPTION:
			var primary_effect: Dictionary=effect.duplicate()
			primary_effect["base_card"]=true
			rows.append(primary_effect)
		else:
			rows.append(effect)
	if rows.is_empty():return
	_append_base_invokes(out,identity,row.card,rows)

static func _append_base_invokes(out: Dictionary,identity: String,card: Dictionary,rows: Array) -> void:
	if not out.has(identity):out[identity]={"native_source":{"card":card,"effects":[]}}
	else:
		# The underlying source rows are read-only. Only detach the array and
		# the two dictionaries that own it before appending equipped effects.
		var combined: Dictionary=out[identity].duplicate()
		var source: Dictionary=combined.native_source.duplicate()
		source.effects=source.effects.duplicate()
		combined.native_source=source
		out[identity]=combined
	var effects_for_card: Array = out[identity].native_source.effects
	var bonus_ids: Dictionary = {}
	for effect: Dictionary in effects_for_card:bonus_ids[int(effect.bonus.ID)]=true
	for effect: Dictionary in rows:
		var id: int = int(effect.bonus.ID)
		if bonus_ids.has(id):continue
		bonus_ids[id]=true
		effects_for_card.append(effect)
func tick(_delta: float) -> void:
	if targets.is_empty():return
	var enabled: Dictionary=active()
	var retained: Array[WeakRef]=[]
	for ref: WeakRef in targets:
		var target: Node=ref.get_ref()
		if not is_instance_valid(target):continue
		if target.has_method("prune_source_option_debuffs"):target.prune_source_option_debuffs(enabled)
		if not bool(target.get("dead")) and not target.source_option_debuffs.is_empty():retained.append(ref)
	targets=retained
func effects(rows: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	var by_scope: Dictionary={}
	for identity: String in rows:
		for effect: Dictionary in rows[identity].native_source.effects:
			if effect.type.Name!="InvokeOption" or effect.unit.Name!="Percentage" or int(effect.bonus.BonusApplicationTypeID)!=10:continue
			if effect.link.has("Level") and int(effect.link.Level)!=1:continue
			if effect.link.has("CharacterLevel") and (int(effect.link.CharacterLevel)!=0 or int(effect.link.CharacterClass)!=0 or int(effect.link.MinSpellLevel)!=0):continue
			var subslot: bool=identity.begins_with("relic_subslot11:")
			if not by_scope.has(subslot):
				var candidates: Array=INPUT.session().invoke_options.duplicate()
				if subslot:candidates.append_array(RELIC.relic_combat.invoke_options)
				var by_id: Dictionary={}
				for option: Dictionary in INPUT.union_options(candidates):by_id[int(option.ID)]=option
				by_scope[subslot]=by_id
			var option: Dictionary=by_scope[subslot].get(int(effect.bonus.BonusApplicationTargetID),{})
			if not option.is_empty():result.append({"origin":identity,"option":option,"weight":int(effect.bonus.Value),"base_card":bool(effect.get("base_card",false))})
	return result
func roll(weight: int) -> bool:
	# Percentage has 10,000 raw units per percent: 80,000 = 8%.
	return runtime.world.rng.randi_range(0,999999)<clampi(weight,0,1000000)
func incoming(attacker: Node,kind: String,amount: int) -> Dictionary:
	var result: Dictionary={"damage":maxi(0,amount),"heal":0}
	fired.clear()
	if busy or amount<=0 or not is_instance_valid(attacker) or bool(attacker.get("dead")):return result
	busy=true
	for effect: Dictionary in effects(active()):
		var option: Dictionary=effect.option
		if int(option.InvokeOptionTypeID)==5:
			if int(option.MaterialAmount)!=0 or int(option.Param3)!=0:continue
			if roll(int(effect.weight)):
				result.damage=maxi(0,int(result.damage)-int(option.Param1));fired.append(int(option.ID));emit_option_pair(option,attacker,runtime.world.player)
		elif int(option.InvokeOptionTypeID)==2:
			if bool(option.BySpellAttack)!=(kind=="magic") or amount<int(option.Param2) or int(option.Param3)!=0 or int(option.MaterialAmount)!=0:continue
			var key: String="native_option|"+str(effect.origin)+"|"+str(int(option.Param1))
			if float(cooldowns.get(key,0))>0:continue
			var spell: Dictionary=_invoke_spell(int(option.Param1))
			var healing: Dictionary=_spell_values(spell,["HPRestoration","HPRestorationDiceNumber","HPRestorationDiceSpotCount"])
			if not _free_spell(spell,1) or not healing.has("HPRestoration"):continue
			if int(healing.get("HPRestorationDiceNumber",0))>0 and int(healing.get("HPRestorationDiceSpotCount",0))<=0:continue
			if roll(int(effect.weight)):
				var amount_healed: int=int(healing.HPRestoration)
				for die: int in range(int(healing.get("HPRestorationDiceNumber",0))):amount_healed+=runtime.world.rng.randi_range(1,int(healing.HPRestorationDiceSpotCount))
				result.heal+=amount_healed;cooldowns[key]=float(spell.source_spell.CastDelay)/1000.0;fired.append(int(option.ID));emit_spell(spell.source_spell,runtime.world.player)
				emit_option_pair(option,attacker,runtime.world.player)
	busy=false
	return result
func on_hit(target: Node,attack_kind: String="melee",main_target: bool=true,by_spell: bool=false) -> void:
	fired.clear()
	if busy or not is_instance_valid(target) or bool(target.get("dead")) or not target.has_method("apply_source_option_debuff"):return
	busy=true
	for effect: Dictionary in effects(active()):
		var option: Dictionary=effect.option
		if int(option.InvokeOptionTypeID)!=1 or int(option.MaterialAmount)!=0 or int(option.Param6)!=0:continue
		if bool(option.BySpellAttack)!=(by_spell or attack_kind=="magic"):continue
		if bool(option.Param4) and not main_target:continue
		var key: String="native_option|"+str(effect.origin)+"|"+str(int(option.Param1))
		if float(cooldowns.get(key,0))>0:continue
		var spell: Dictionary=_invoke_spell(int(option.Param1))
		if spell.is_empty():continue
		if int(option.ID) in [KAISER_OPTION,GRAB_OPTION] or PLANNED.has(int(option.ID)):
			_apply_row_proc(effect,target,key)
			continue
		if effect.get("base_card",false) and int(option.ID)==ANTARAS_HOLD_OPTION:
			_apply_antaras_hold(effect,spell,target,key)
			continue
		var fixed: Dictionary=_spell_values(spell,["SpellDamageBase","SpellDamageDiceNumber","SpellDamageDiceSpotCount","FixedMagicDamage","IgnoreMagicResistance","IgnoreDamageReductionCalculation"])
		if _free_spell(spell,2) and fixed.size()==6 and int(fixed.FixedMagicDamage)==1 and int(fixed.IgnoreMagicResistance)==1 and int(fixed.IgnoreDamageReductionCalculation)==1:
			if int(fixed.SpellDamageBase)<0 or int(fixed.SpellDamageDiceNumber)<0 or int(fixed.SpellDamageDiceSpotCount)<1:continue
			if not roll(int(effect.weight)):continue
			var damage: int=int(fixed.SpellDamageBase)
			for die: int in range(int(fixed.SpellDamageDiceNumber)):damage+=runtime.world.rng.randi_range(1,int(fixed.SpellDamageDiceSpotCount))
			emit_spell(spell.source_spell,target)
			emit_option_pair(option,runtime.world.player,target)
			target.take_damage(damage,false,"magic")
			cooldowns[key]=float(spell.source_spell.CastDelay)/1000.0;fired.append(int(option.ID));continue
		if effect.get("base_card",false):
			if int(option.ID)==DARKNESS_OPTION:
				_apply_base_darkness(effect,spell,target,key)
			elif AREA_INVOKES.has(int(option.ID)):
				_apply_base_area_proc(effect,spell,target,key)
			else:
				_apply_base_damage_proc(effect,spell,target,key)
			continue
		var buffs: Array=[];var low: int=0;var high: int=0
		for bonus: Dictionary in spell.effects:
			match str(bonus.type.Name):
				"SpellDebuffMinDuration":low=int(bonus.bonus.Value)
				"SpellDebuffMaxDuration":high=int(bonus.bonus.Value)
				"BuffClassID":buffs=INPUT.invoke_buff(str(int(bonus.bonus.Value)))
		if low<=0 or high!=low or buffs.is_empty():continue
		if not roll(int(effect.weight)):continue
		if target.apply_source_option_debuff(str(effect.origin),low,buffs):
			_finish_debuff(option,spell.source_spell,target,key)
	busy=false

## Procs read from their own SpellClass and BuffClass rows.
func _apply_row_proc(effect: Dictionary,target: Node,cooldown_key: String) -> void:
	var option: Dictionary=effect.option
	var world: Node=runtime.world
	if not target is TwilightMonster or world.get("original_skills")==null or ITEM_ROWS.not_installed():return
	var id: int=int(option.ID)
	if not PLANNED.has(id) and not bool(target.get_meta("is_player_combatant",false)):return
	var spell_id: int=int(option.Param1)
	var raw: Dictionary=ITEM_ROWS.row("SpellClass",spell_id)
	var plan: Dictionary=PROC.plan(spell_id) if PLANNED.has(id) else {}
	if raw.is_empty() or spell_id!=int(PLANNED.get(id,KAISER_SPELL if id==KAISER_OPTION else GRAB_SPELL)) or (PLANNED.has(id) and plan.is_empty()):return
	var gained: Dictionary=_grab_values() if id==GRAB_OPTION else {}
	if id==GRAB_OPTION and gained.is_empty():return
	if not roll(int(effect.weight)):return
	if float(raw.CastDelay)>0.0:cooldowns[cooldown_key]=float(raw.CastDelay)/1000.0
	fired.append(id)
	emit_option_pair(option,world.player,target)
	if PLANNED.has(id):
		PROC.run(world,plan,target,{"source":"native_card","spell_id":spell_id},"native_option|")
		return
	emit_spell(raw,target)
	if id==GRAB_OPTION:
		AURA.grant(world,"card|%d" % spell_id,float(_spell_rows(spell_id).SpellDebuffMinDuration),gained)
		return
	var values: Dictionary=_spell_rows(spell_id)
	var damage: int=int(values.SpellDamageBase)
	for die: int in range(int(values.SpellDamageDiceNumber)):damage+=world.rng.randi_range(1,int(values.SpellDamageDiceSpotCount))
	target.take_damage(world.original_skills.target_damage(damage,target,"magic"),false,"magic")
	if target.dead or not world.original_skills.status.can_affect({"status":"fear","status_chance":1.0},target):return
	var landing: Dictionary={"chance":{"base":int(values.SpellHitProbabilityBase),"low":0,"high":int(values.SpellHitProbabilityMax),"mr":0,"level":true}}
	var chance: float=world.original_skills.status.chance({"id":"card523:%d" % spell_id,"status":"fear","status_chance":PROC.row_chance(world,landing,target)},target,world)
	if world.rng.randf()<chance:target.apply_fear(world.rng.randf_range(float(values.SpellDebuffMinDuration),float(values.SpellDebuffMaxDuration)),world.player.global_position)

## Unconditional SpellBonus values by name.
static func _spell_rows(spell_id: int) -> Dictionary:
	var values: Dictionary={}
	for link: Dictionary in ITEM_ROWS.related("SpellBonus","SpellClassID",spell_id):
		var bonus: Dictionary=ITEM_ROWS.row("Bonus",int(link.BonusID))
		values[str(ITEM_ROWS.row("BonusType",int(bonus.BonusTypeID)).get("Name",""))]=int(bonus.Value)
	return values

## The main stat 도펠겡어 그랩 gives the player's class ({} for a class without a row).
func _grab_values() -> Dictionary:
	var class_id: int=preload("res://scripts/lineagem_base508.gd").source_class_id(runtime.world.job_class)
	var values: Dictionary={}
	if class_id<=0:return values
	for link: Dictionary in ITEM_ROWS.related("BuffBonus","BuffClassID",int(_spell_rows(GRAB_SPELL).get("SuccessedBuffClassID",0))):
		if int(link.CharacterClass)!=class_id:continue
		var bonus: Dictionary=ITEM_ROWS.row("Bonus",int(link.BonusID))
		var key: String=str(STAT_KEYS.get(str(ITEM_ROWS.row("BonusType",int(bonus.BonusTypeID)).get("Name","")),""))
		if not key.is_empty():values[key]=int(values.get(key,0))+int(bonus.Value)
	return values

func _finish_debuff(option: Dictionary,raw: Dictionary,target: Node,cooldown_key: String) -> void:
	cooldowns[cooldown_key]=float(raw.CastDelay)/1000.0
	fired.append(int(option.ID))
	emit_spell(raw,target)
	emit_option_pair(option,runtime.world.player,target)
	for ref: WeakRef in targets:
		if ref.get_ref()==target:return
	targets.append(weakref(target))

func _apply_antaras_hold(effect: Dictionary,spell: Dictionary,target: Node,cooldown_key: String) -> void:
	var option: Dictionary=effect.option
	if not target is TwilightMonster or not _single_target_base_spell(spell,option) or target.source_option_petrified() or target.status_immunities.has("lapidification"):return
	var raw: Dictionary=spell.source_spell
	if int(raw.ID)!=33102 or not option.Param4 or not roll(int(effect.weight)):return
	var values: Dictionary={}
	for row: Dictionary in spell.effects:
		var kind: String=row.type.Name
		if values.has(kind) or ANTARAS_HOLD_UNITS.get(kind)!=row.unit.Name or int(row.link.MinSpellLevel)!=0 or int(row.bonus.BonusApplicationTypeID)!=0 or int(row.bonus.BonusApplicationTargetID)!=0:return
		values[kind]=int(row.bonus.Value)
	if values.size()!=6 or int(values.BuffClassID)!=115 or int(values.SpecialResistanceTypeID)!=2 or float(values.SpellDebuffMinDuration)<=0.0 or float(values.SpellDebuffMaxDuration)<float(values.SpellDebuffMinDuration):return
	var hit: int=mini(int(values.SpellHitProbabilityBase),int(values.SpellHitProbabilityMax))
	# The original row exceeds 100%, which saturates under the existing
	# proc roll. Then apply the host's axis-2 and boss control policy.
	var world: Node=runtime.world
	var resistance: float=target.source_equipment_modifier("status_resistance_2")
	var chance: float=clampf(float(hit)/1000000.0,0.0,1.0)*(1.0-clampf(resistance/100.0,0.0,1.0))
	var duration_factor: float=1.0
	if target.is_boss:
		var policy: Dictionary=world.PATCH523_ENHANCE.policy()
		chance*=clampf(float(policy.get("invoke_debuff_boss_chance_factor",0.35)),0.0,1.0)
		duration_factor=clampf(float(policy.get("invoke_debuff_boss_duration_factor",0.35)),0.0,1.0)
	if chance<=0.0 or duration_factor<=0.0 or (chance<1.0 and world.rng.randf()>=chance):return
	var buffs: Array=INPUT.invoke_buff(str(values.BuffClassID))
	var duration: float=world.rng.randf_range(values.SpellDebuffMinDuration,values.SpellDebuffMaxDuration)*duration_factor
	if target.apply_source_option_petrification(str(effect.origin),duration,buffs):
		_finish_debuff(option,raw,target,cooldown_key)

func _apply_base_darkness(effect: Dictionary,spell: Dictionary,target: Node,cooldown_key: String) -> void:
	if not target is TwilightMonster or not _single_target_base_spell(spell,effect.option):return
	var raw: Dictionary=spell.source_spell
	var option: Dictionary=effect.option
	var world: Node=runtime.world
	if int(raw.ID)!=86588 or not option.Param4 or world.original_skills==null:return
	# No source hit formula is declared. The existing TWILIGHT status policy
	# handles immunity, resistance and bosses after the source invoke roll.
	var status: RefCounted=world.original_skills.status
	if not status.can_affect(DARKNESS_STATUS,target) or not roll(int(effect.weight)):return
	var stats: Dictionary={}
	for row: Dictionary in spell.effects:
		var kind: String=row.type.Name
		if stats.has(kind) or DARKNESS_SPELL_UNITS.get(kind)!=row.unit.Name or int(row.link.MinSpellLevel)!=0 or int(row.bonus.BonusApplicationTypeID)!=0 or int(row.bonus.BonusApplicationTargetID)!=0:return
		stats[kind]=int(row.bonus.Value)
	if stats.size()!=4 or stats.BuffClassID!=75428 or stats.SpecialResistanceTypeID!=5 or stats.SpellDebuffMinDuration<=0 or stats.SpellDebuffMaxDuration<stats.SpellDebuffMinDuration:return
	var buffs: Array=INPUT.invoke_buff(str(stats.BuffClassID))
	if buffs.is_empty():return
	var chance: float=status.chance(DARKNESS_STATUS,target,world)
	if chance<1.0 and world.rng.randf()>=chance:return
	var duration: float=world.rng.randf_range(stats.SpellDebuffMinDuration,stats.SpellDebuffMaxDuration)
	if target.apply_source_option_debuff(str(effect.origin),duration,buffs,true):
		_finish_debuff(option,raw,target,cooldown_key)

func _single_target_base_spell(spell: Dictionary, option: Dictionary) -> bool:
	if not _free_spell(spell,2):return false
	if not _ordinary_attack_invoke(option):return false
	var raw: Dictionary=spell.source_spell
	# The supported single-target source profile uses AllButMe.
	return int(raw.get("TargetKindID",-1))==11 and int(raw.get("SiegeTargetKindID",-1))==0 and raw.get("IncludeTargettingTarget")==true

func _ordinary_attack_invoke(option: Dictionary) -> bool:
	for field: String in ["AttackTypeID","WeaponGroupID","Param2","Param3","Param5","ShieldTypeID","SuccessedInvokeOptionID","TargetKind","SiegeTargetKind"]:
		if int(option.get(field,0))!=0:return false
	return not option.get("IsAmmoAttack",false)

func _apply_base_area_proc(effect: Dictionary,spell: Dictionary,target: Node,cooldown_key: String) -> void:
	var world: Node=runtime.world
	if not target is TwilightMonster or world.original_skills==null or world.monsters_root==null:return
	var option: Dictionary=effect.option
	if not _ordinary_attack_invoke(option) or not option.Param4:return
	var raw: Dictionary=spell.source_spell
	var profile: Dictionary=AREA_INVOKES[int(option.ID)]
	if int(raw.ID)!=profile.spell or int(raw.TargetKindID)!=profile.target_kind or int(raw.SiegeTargetKindID)!=profile.siege_kind:return
	if raw.IncludeTargettingTarget!=true or bool(raw.IsAttackRange) or int(raw.TargetAreaRadius)<=0 or not _free_spell(spell,2,true):return
	for field: String in ["CopySpellClassID","SpellCompositionNode","BackwardPathCount","MinCastRange"]:
		if int(raw.get(field,0))!=0:return
	var expected: Array=["SpellDamageBase","SpellDamageDiceNumber","SpellDamageDiceSpotCount"]
	if profile.fixed:expected.append("FixedMagicDamage")
	var rows: Dictionary=spell
	if profile.has("idle_next"):
		rows=spell.duplicate()
		rows.effects=spell.effects.filter(func(row: Dictionary) -> bool:return row.type.Name!="NextSpellClassID" or int(row.bonus.Value)!=int(profile.idle_next))
	var values: Dictionary=_spell_values(rows,expected)
	if values.size()!=expected.size() or values.SpellDamageBase<0 or values.SpellDamageDiceNumber<0 or values.SpellDamageDiceSpotCount<1:return
	if profile.fixed and values.FixedMagicDamage!=1:return
	var element: String=str({0:"physical",1:"fire",2:"water",3:"wind",4:"earth"}.get(int(raw.get("ElementalTypeID",-1)),""))
	var distance_policy: Dictionary=SOURCE_AREA_POLICY.data
	var radius: float=float(raw.TargetAreaRadius)*float(distance_policy.get("area_radius_to_host_length",0.0))
	if element.is_empty() or not distance_policy.get("enabled",false) or radius<=0.0 or not roll(int(effect.weight)):return
	# TWILIGHT offline PvE uses existing visible hostile monsters. Official
	# clan/party siege eligibility and raw distance conversion are unavailable.
	var limit: int=int(raw.TargetLimitCount)
	if limit<=0:limit=world.monsters_root.get_child_count()
	var victims: Array[TwilightMonster]=world.original_skills.targets({"shape":"circle","radius":radius,"targets":limit},target)
	cooldowns[cooldown_key]=float(raw.CastDelay)/1000.0
	emit_spell(raw,target)
	emit_option_pair(option,world.player,target)
	fired.append(int(option.ID))
	for victim: TwilightMonster in victims:
		if not is_instance_valid(victim) or victim.dead or victim.get_meta("is_player_combatant",false):continue
		if not profile.fixed and world.rng.randf()>=world.original_skills.hit_chance({"attack_type":"magic"},victim):
			victim.show_miss()
			continue
		var damage: int=int(values.SpellDamageBase)
		for die: int in range(int(values.SpellDamageDiceNumber)):
			damage+=world.rng.randi_range(1,int(values.SpellDamageDiceSpotCount))
		damage=world._elemental_damage_to_monster(maxi(1,damage),element,victim)
		victim.take_damage(world.original_skills.target_damage(damage,victim,"magic"),false,"magic")

## Plain direct spell: exact source dice, one target, and the current
## magic hit/element/reduction pipeline. Never recurse into another proc.
func _apply_base_damage_proc(effect: Dictionary, spell: Dictionary, target: Node, cooldown_key: String) -> void:
	var option: Dictionary=effect.option
	if not _single_target_base_spell(spell,option):return
	var values: Dictionary=_spell_values(spell,["SpellDamageBase","SpellDamageDiceNumber","SpellDamageDiceSpotCount"])
	if values.size()!=3 or int(values.SpellDamageBase)<0 or int(values.SpellDamageDiceNumber)<0 or int(values.SpellDamageDiceSpotCount)<1:return
	var raw: Dictionary=spell.source_spell
	var element: String=str({0:"physical",1:"fire",2:"water",3:"wind",4:"earth"}.get(int(raw.get("ElementalTypeID",-1)),""))
	var world: Node=runtime.world
	if element.is_empty() or world.get("original_skills")==null or not target is TwilightMonster:return
	if not roll(int(effect.weight)):return
	if float(raw.CastDelay)>0.0:cooldowns[cooldown_key]=float(raw.CastDelay)/1000.0
	if world.rng.randf()>=world.original_skills.hit_chance({"attack_type":"magic"},target):
		target.show_miss()
		return
	var damage: int=int(values.SpellDamageBase)
	for die: int in range(int(values.SpellDamageDiceNumber)):
		damage+=world.rng.randi_range(1,int(values.SpellDamageDiceSpotCount))
	damage=world._elemental_damage_to_monster(maxi(1,damage),element,target)
	damage=world.original_skills.target_damage(damage,target,"magic")
	emit_spell(raw,target)
	emit_option_pair(option,world.player,target)
	target.take_damage(maxi(0,damage),false,"magic")
	fired.append(int(option.ID))

## `triggered` false: a skill the player used (never hidden by the setting).
func emit_spell(spell: Dictionary,target: Node2D,triggered: bool=true) -> void:
	if triggered and not OPTION_PREFS.invoke_effects():return
	var seen: Dictionary={}
	var player: Node=runtime.world.player
	var preview: Node=null;var manifest: String="";var facing: int=5
	if "original_source_preview" in player:preview=player.get("original_source_preview")
	if "original_source_manifest" in player:manifest=str(player.get("original_source_manifest"))
	if "motion" in player and player.get("motion")!=null:facing=int(player.get("motion").facing8)
	for stage: String in {"effect":"EffectSpriteID","success":"SuccessEffectSpriteID"}:
		var field: String="EffectSpriteID" if stage=="effect" else "SuccessEffectSpriteID"
		var sprite: int=int(spell.get(field,0))
		if sprite<=0 or seen.has(sprite):continue
		if preview!=null and (preview.has_method("notify_current_source_spell_event") or (preview.has_method("notify_source_spell_event") and not manifest.is_empty())):
			var live: Array[Node2D]=[]
			for node: Variant in preview._overlay_nodes:
				if is_instance_valid(node):live.append(node)
			preview._overlay_nodes=live
			if preview.has_method("notify_source_spell_event") and not manifest.is_empty() and preview.notify_source_spell_event(int(spell.ID),stage,target.global_position,facing,manifest):
				seen[sprite]=true;visual_results[str(sprite)]="played_original";continue
			if preview.has_method("notify_current_source_spell_event") and preview.notify_current_source_spell_event(spell,stage,target.global_position,facing):
				seen[sprite]=true;visual_results[str(sprite)]="played_current_source";continue
		emit_sprite(sprite,target,{},"")
		# A pending EffectSpriteActionNo must not consume a later success-stage
		# request. Deduplicate only an effect the existing renderer accepted.
		if visual_results.get(str(sprite),"")=="played_original":seen[sprite]=true
func emit_option_pair(option: Dictionary,attacker: Node,target: Node) -> void:
	# Called only inside an already accepted Invoke branch. The existing owner
	# supplies both participants; visual selection never rolls or fires an option.
	if not OPTION_PREFS.invoke_effects():return
	if is_instance_valid(attacker) and attacker is Node2D:
		emit_option_effect(option,"AttackerEffectSpriteID",attacker)
	if is_instance_valid(target) and target is Node2D:
		emit_option_effect(option,"TargetEffectSpriteID",target)

func emit_option_effect(option: Dictionary,field: String,target: Node2D) -> void:
	var sprite: int=int(option.get(field,0))
	if sprite<=0 or not is_instance_valid(target):return
	emit_sprite(sprite,target,{},"")
	if visual_results.get(str(sprite),"")=="played_original":return
	var preview: Variant=null
	if "original_source_preview" in runtime.world.player:preview=runtime.world.player.get("original_source_preview")
	if preview!=null and preview.has_method("notify_current_source_invoke_effect") and preview.notify_current_source_invoke_effect(option,field,target.global_position,5):
		visual_results[str(sprite)]="played_current_invoke_source"

## Around one use of a held item: whichever owner took it, the item's own
## ItemConsumeEffectSpriteID plays once. Most owners (skill books, return
## scrolls, sticks) finish without asking for it.
var _item_sprites_asked: int = 0
func begin_item_use(reference: String) -> Dictionary:
	var world: Node=runtime.world
	var name_value: String=reference.get_slice("@@@",0)
	var held: Variant=world.item_instances.get(reference.get_slice("@@@",1),{}) if reference.contains("@@@") else {}
	var record: Variant=held.get("record",{}) if held is Dictionary else {}
	if not record is Dictionary or record.is_empty():record=world._find_catalog_item_record(name_value)
	return {"name":name_value,"count":int(world.inventory.get(name_value,0)),"asked":_item_sprites_asked,"item":int(record.get("source_item_class_id",0)) if record is Dictionary else 0}

func finish_item_use(use: Dictionary) -> void:
	if int(use.item)<=0 or _item_sprites_asked!=int(use.asked) or not is_instance_valid(runtime.world.player):return
	if int(runtime.world.inventory.get(use.name,0))>=int(use.count):return
	var original: Dictionary=ITEM_ROWS.row("ItemClass",int(use.item))
	for link: Dictionary in ITEM_ROWS.related("ItemBonus","ItemClassID",int(use.item)):
		var bonus: Dictionary=ITEM_ROWS.row("Bonus",int(link.get("BonusID",0)))
		if ITEM_ROWS.row("BonusType",int(bonus.get("BonusTypeID",0))).get("Name")!="ItemConsumeEffectSpriteID":continue
		emit_committed_item_sprite(int(bonus.Value),runtime.world.player,original)
		return

func emit_committed_item_sprite(sprite: int, target: Node2D, current_item: Dictionary) -> void:
	if sprite <= 0 or current_item.is_empty() or not is_instance_valid(target): return
	var owner: RefCounted = runtime
	if owner == null or not is_instance_valid(owner.world): return
	_item_sprites_asked += 1
	# A successful use also refreshes the HUD and can rebind the actor view.
	# Publish the already committed visual after that refresh. Old-map events
	# expire with the same combat generation as the rest of the presentation.
	_play_committed_item_sprite.call_deferred(sprite,weakref(target),current_item,int(owner.world.combat_generation))

func _play_committed_item_sprite(sprite: int, target_ref: WeakRef, current_item: Dictionary, generation: int) -> void:
	var owner: RefCounted = runtime
	if owner == null or not is_instance_valid(owner.world) or generation != int(owner.world.combat_generation): return
	var target: Node2D = target_ref.get_ref()
	var started: int = preload("res://scripts/boot/frame_hitch_log.gd").now()
	if is_instance_valid(target): emit_sprite(sprite,target,current_item)
	preload("res://scripts/boot/frame_hitch_log.gd").detail("item.effect_sprite",started)

## `kind`: the BonusType whose value `sprite` is, for an owner that no longer
## holds the item (an opened box) or names a buff's own sprite. A number that is
## no value of that BonusType names no original row and is not drawn.
func emit_sprite(sprite: int,target: Node2D,current_item: Dictionary={},kind: String="ItemConsumeEffectSpriteID") -> void:
	# Existing private source compositor only. Missing bindings remain absent.
	if sprite<=0 or not is_instance_valid(target):return
	if kind=="ItemConsumeEffectSpriteID":_item_sprites_asked+=1
	visual_results[str(sprite)]="original_binding_unavailable"
	var player: Node=runtime.world.player
	var preview: Variant=null
	if "original_source_preview" in player:preview=player.get("original_source_preview")
	if preview!=null and (preview.has_method("spawn_source_overlay") or (not current_item.is_empty() and preview.has_method("notify_current_source_item_consume"))):
		# Shared compositor cleanup must accept freed handles before its typed filter.
		var live: Array[Node2D]=[]
		for node: Variant in preview._overlay_nodes:
			if is_instance_valid(node):live.append(node)
		preview._overlay_nodes=live
		if preview.has_method("spawn_source_overlay") and preview.spawn_source_overlay(sprite,5,target.global_position):
			visual_results[str(sprite)]="played_original"
			return
		if not current_item.is_empty() and preview.has_method("notify_current_source_item_consume") and preview.notify_current_source_item_consume(current_item,sprite,target.global_position,5):
			visual_results[str(sprite)]="played_current_item_source"
			return
		if current_item.is_empty() and not kind.is_empty() and preview.has_method("notify_current_source_bonus_effect") and preview.notify_current_source_bonus_effect(kind,sprite,target.global_position,5):
			visual_results[str(sprite)]="played_current_bonus_source"

func _invoke_spell(identity: int) -> Dictionary:
	# Same precedence as before: the option input's own spell when it has one.
	var own: Variant=INPUT.invoke_spell(str(identity))
	return own if own!=null else RELIC.relic_combat.invoke_spells.get(str(identity),{})

func _free_spell(spell: Dictionary,target: int,allow_area: bool=false) -> bool:
	if spell.is_empty():return false
	var raw: Dictionary=spell.source_spell
	if bool(raw.TestSpell) or int(raw.TargettingTypeID)!=target or (not allow_area and int(raw.TargetAreaRadius)!=0) or int(raw.HPCost)!=0 or int(raw.MPCost)!=0 or int(raw.get("VPCost",0))!=0:return false
	# The source's explicit None material type overrides an unused default amount.
	for kind: Dictionary in INPUT.session().spell_material_types:
		if int(kind.ID)==int(raw.SpellMaterialTypeID):return kind.Name=="None"
	return false
func _spell_values(spell: Dictionary,allowed: Array) -> Dictionary:
	var values: Dictionary={}
	if spell.is_empty():return values
	for effect: Dictionary in spell.effects:
		if effect.type.Name not in allowed or (effect.unit.Name!="Value" and not (effect.type.Name in ["FixedMagicDamage","IgnoreMagicResistance"] and effect.unit.Name=="TrueFalse")) or int(effect.link.MinSpellLevel)!=0 or int(effect.bonus.BonusApplicationTypeID)!=0 or int(effect.bonus.BonusApplicationTargetID)!=0 or values.has(effect.type.Name):return {}
		values[effect.type.Name]=int(effect.bonus.Value)
	return values

