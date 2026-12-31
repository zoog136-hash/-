extends RefCounted
## Source numeric invokes on equipped physical IDs. No spell/recursive attacks.
const OPTION_PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const ENHANCE=preload("res://scripts/crafting/patch523_enhancement.gd")
const WEAPON_SPELLS=preload("res://scripts/crafting/weapon_spell_buff523.gd")
static var fired: Array[Dictionary]=[]
static var weapon_fired: Array[Dictionary]=[]
static var spell_fired: Array[Dictionary]=[]
static var counter_fired: Array[Dictionary]=[]

static func valid(effect: Dictionary) -> bool:
	if not effect.get("option") is Dictionary or typeof(effect.get("probability")) not in [TYPE_INT,TYPE_FLOAT]:return false
	if typeof(effect.get("row_id")) not in [TYPE_INT,TYPE_FLOAT] or float(effect.row_id)!=floor(float(effect.row_id)) or float(effect.row_id)<1 or float(effect.row_id)>1000000000:return false
	var weight: float=float(effect.probability)
	if weight!=floor(weight) or weight<0 or weight>1000000:return false
	var option: Dictionary=effect.option
	for key: String in ["ID","Param1"]:
		if typeof(option.get(key)) not in [TYPE_INT,TYPE_FLOAT] or float(option[key])!=floor(float(option[key])):return false
	if float(option.ID)<1 or float(option.ID)>1000000000 or typeof(option.get("BySpellAttack"))!=TYPE_BOOL:return false
	var kind: int=int(option.get("InvokeOptionTypeID",0))
	if kind not in [1,3,5,6,61] or int(option.get("AttackTypeID",-1)) not in [0,1,2,3]:return false
	if kind==6 and (option.BySpellAttack or int(option.AttackTypeID) not in [0,1,2] or int(option.Param1)<1000000):return false
	for key: String in (["Param5","Param6"] if kind==61 else ["Param2","Param3","Param4","Param5","Param6"])+["MaterialTypeID","MaterialAmount","IsAmmoAttack","WeaponGroupID","ShieldTypeID","SuccessedInvokeOptionID","TargetKind","SiegeTargetKind"]:
		if int(option.get(key,-1))!=0:return false
	if kind==61 and (int(option.get("Param1",-1))<0 or int(option.get("Param1",-1))>1000000 or int(option.get("Param2",-1))<0 or int(option.get("Param2",-1))>1000000 or int(option.get("Param3",-1))<0 or int(option.get("Param3",-1))>1000000 or typeof(option.get("Param4"))!=TYPE_BOOL):return false
	return int(option.get("Param1",-1))>=0 and int(option.get("Param1",-1))<=1000000000 and effect.get("kind")=={1:"attack_source_spell",61:"defence_fixed_counter",3:"attack_fixed_damage",5:"defence_flat_reduction",6:"attack_weapon_scale"}[kind]

static func level_effects(record: Dictionary,level: int) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	var levels: Variant=record.get("patch523_invoke_options",{})
	if not levels is Dictionary:return result
	var rows: Variant=levels.get(str(level),[])
	if not rows is Array:return result
	for row: Variant in rows:
		if row is Dictionary and valid(row):result.append(row)
	return result

## The item's own invokes at `level`; source_id "" when it has none to offer.
## They depend on the prepared record and the enhancement rules only, so an
## unchanged locked item keeps them with its enhancement row (the world checks
## that row's receipt, rank, blessing, rules and archive on every read).
static func item_invokes(world: Node,worn: Dictionary,record: Dictionary,level: int) -> Dictionary:
	var row: Dictionary=world._locked_enhancement_row(worn) if world.has_method("_locked_enhancement_row") else {}
	var kept: bool=not row.is_empty() and is_same(row.value,record) and int(row.rank)==level
	if kept and row.has("invokes"):return row.invokes
	var source_id: String=ENHANCE.item_id(record)
	if record.get("patch523_effect_basis",{}).get("selection")!="source_exact_level":source_id=""
	elif not source_id.is_empty() and world.patch523_equipment.data.get("items",{}).has(source_id) and not world.patch523_equipment.catalog_identity_matches(record,source_id):source_id=""
	var result: Dictionary={"source_id":source_id,"effects":level_effects(record,level) if not source_id.is_empty() else ([] as Array[Dictionary])}
	if kept:row["invokes"]=result
	return result

## One hit asks for three kinds of invoke and looked through every worn item
## for each. Inside one hit (world.gd _worn_hold_begin) an item is passed over
## for the kinds it does not have, as long as it is the same item at the same
## rank. {} (nothing kept) anywhere else.
const HELD_WITHOUT: String="invokes_without:"
static func _items_without(world: Node,kind: String) -> Dictionary:
	var depth: Variant=world.get("_worn_hold_depth")
	if not depth is int or int(depth)<=0:return {}
	return world._worn_held.get_or_add(HELD_WITHOUT+kind,{})

static func _note_items_without(world: Node,id: String,worn: Dictionary,physical: Dictionary,effects: Array[Dictionary]) -> void:
	var depth: Variant=world.get("_worn_hold_depth")
	if not depth is int or int(depth)<=0:return
	var has: Dictionary={}
	for effect: Dictionary in effects:has[effect.get("kind")]=true
	for kind: String in ["attack_fixed_damage","attack_source_spell","attack_weapon_scale","defence_fixed_counter","defence_flat_reduction"]:
		if not has.has(kind):world._worn_held.get_or_add(HELD_WITHOUT+kind,{})[id]=[worn,physical,physical.get("record"),physical.get("level",0)]

static func active(world: Node,kind: String) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	var strongest: Dictionary={}
	var visited: Dictionary={}
	var settings: Dictionary=ENHANCE.policy()
	var duplicate_mode: String=str(settings.get("duplicate_invoke_policy","strongest_probability_per_option"))
	if duplicate_mode not in ["strongest_probability_per_option","independent_physical_items"]:return result
	if kind!="attack_weapon_scale" and settings.get("invoke_order")!="after_existing_damage_resolution":return result
	var lists: Dictionary=world.worn_lists() if world.has_method("worn_lists") else {}
	var list_key: String=kind+"|"+duplicate_mode
	if lists.has(list_key):return lists[list_key]
	var others: Dictionary=_items_without(world,kind)
	for slot: String in world.EQUIPMENT_SLOT_ORDER:
		var worn: Dictionary=world.equipped_items.get(slot,{})
		var id: String=str(worn.get("instance_id",""))
		if id.is_empty() or visited.has(id):continue
		visited[id]=true
		var physical: Dictionary=world.item_instances.get(id,{})
		# This very item, at this rank, was just found to have no such effect.
		var other: Variant=others.get(id)
		if other is Array and is_same(other[0],worn) and is_same(other[1],physical) and is_same(other[2],physical.get("record")) and other[3]==physical.get("level",0):continue
		if physical.is_empty() or physical.get("name")!=worn.get("name") or world.patch523_equipment.bless_code(physical) not in [1,2]:continue
		var record: Dictionary=world._physical_enhancement_record(worn)
		var level: int=int(physical.get("level",0))
		var invokes: Dictionary=item_invokes(world,worn,record,level)
		var source_id: String=invokes.source_id
		if source_id.is_empty():continue
		if physical.has("sourceId") and str(physical.sourceId)!=str(record.get("sourceId","")):continue
		var effects: Array[Dictionary]=invokes.effects.duplicate()
		# TWILIGHT 근사: the item's drawn 신화 무기 발동 교체 slots (item_invoke_replacement523).
		if world.get("item_invoke523")!=null:effects.append_array(world.item_invoke523.effects(id,level))
		_note_items_without(world,id,worn,physical,effects)
		for effect: Dictionary in effects:
			if effect.get("kind")!=kind or not valid(effect):continue
			var selected: Dictionary=effect.duplicate(true)
			selected["instance_id"]=id;selected["item_name"]=str(worn.name);selected["source_item_id"]=source_id
			var key: String=str(int(effect.option.ID))
			if duplicate_mode=="strongest_probability_per_option":
				if not strongest.has(key) or int(selected.probability)>int(strongest[key].probability):strongest[key]=selected
			else:result.append(selected)
	for selected: Dictionary in strongest.values():result.append(selected)
	if not lists.is_empty():
		lock(result)
		lists[list_key]=result
	return result

## A kept list is shared by later hits: nobody may write into it.
static func lock(value: Variant) -> void:
	if value is Dictionary:
		for child: Variant in value.values():lock(child)
		value.make_read_only()
	elif value is Array:
		for child: Variant in value:lock(child)
		value.make_read_only()

static func roll(world: Node,weight: int) -> bool:
	if weight<=0:return false
	if weight>=1000000:return true
	return world.rng.randi_range(0,999999)<weight

static func attack_matches(option: Dictionary,kind: String) -> bool:
	var required: int=int(option.get("AttackTypeID",-1))
	return required==0 or required==int({"melee":1,"ranged":2,"magic":3}.get(kind,-2))

static func emit(world: Node,effect: Dictionary,target: Node2D) -> void:
	# The option row itself names the picture: a bare sprite number is refused.
	var sprite: int=int(effect.option.get("TargetEffectSpriteID",0))
	if sprite>0 and world.option_awakening!=null and OPTION_PREFS.invoke_effects():world.option_awakening.combat.emit_option_effect(effect.option,"TargetEffectSpriteID",target)

## The activation rate behind a log line: developer builds only.
static func _rate(effect: Dictionary) -> String:
	return " · %.4f%%" % (float(effect.probability)/10000.0) if preload("res://scripts/boot/build_flags.gd").developer_ui() else ""

static func on_hit(world: Node,target: Node,attack_kind: String,main_target: bool,by_spell: bool) -> void:
	fired.clear();spell_fired.clear()
	if not is_instance_valid(target) or bool(target.get("dead")):return
	for effect: Dictionary in active(world,"attack_fixed_damage"):
		var option: Dictionary=effect.option
		if not attack_matches(option,attack_kind):continue
		if bool(option.BySpellAttack)!=by_spell or (bool(option.Param4) and not main_target):continue
		if not roll(world,int(effect.probability)):continue
		var amount: int=int(option.Param1)
		target.take_damage(amount,false,attack_kind)
		fired.append(effect)
		world.hud.append_log("장비 발동 · %s · 추가 피해 %d" % [str(effect.item_name),amount] + _rate(effect))
		emit(world,effect,target)
		if bool(target.get("dead")):break
	if world.original_skills==null or world.original_skills.equipment_source_depth>0:return
	for effect: Dictionary in active(world,"attack_source_spell"):
		var result: Dictionary=try_source_spell(world,effect,target,attack_kind,main_target,by_spell)
		if result.get("ok",false) and result.get("activated",false):spell_fired.append({"effect":effect,"result":result})

static func try_source_spell(world: Node,effect: Dictionary,target: Node,attack_kind: String,main_target: bool,by_spell: bool) -> Dictionary:
	if not valid(effect) or effect.get("kind")!="attack_source_spell" or world.original_skills==null or world.original_skills.equipment_source_depth>0:return {}
	var option: Dictionary=effect.option
	if not attack_matches(option,attack_kind) or bool(option.BySpellAttack)!=by_spell or not is_instance_valid(target) or bool(target.get("dead")):return {}
	var profile: Dictionary=preload("res://scripts/crafting/current523_equipment_spell_profiles.gd").of(world.patch523_equipment,int(option.Param1))
	var context: Dictionary={"source":"patch523_equipment","source_sha256":world.patch523_equipment.digest,"instance_id":effect.instance_id,"source_item_id":effect.source_item_id,"row_id":int(effect.row_id),"option_id":int(option.ID)}
	var life: int=int(target.get("life_id"))
	if not preload("res://scripts/crafting/patch523_equipment_spells.gd").eligible(world,profile,target,life,context):return {}
	# 포텐셜 puts another spell in the place of this one: the same single roll.
	var other: Dictionary=WEAPON_SPELLS.replacement(world,int(option.Param1))
	if not WEAPON_SPELLS.reaches(world,other,target) or not roll(world,int(effect.probability)):return {}
	if not other.is_empty():return WEAPON_SPELLS.run(world,other,target)
	var result: Dictionary=world.original_skills.execute_equipment_source_spell(profile,target,life,context)
	result["activated"]=result.get("ok",false)
	return result

static func _exact_integer(world: Node,worn: Dictionary,physical: Dictionary,key: String) -> int:
	var blessing: int=world.patch523_equipment.bless_code(physical)
	if blessing not in [1,2]:return 0
	var record: Dictionary=world._physical_enhancement_record(worn)
	var basis: Dictionary=record.get("patch523_effect_basis",{})
	var id: String=ENHANCE.item_id(record)
	if basis.get("selection")!="source_exact_level" or basis.get("sha256")!=world.patch523_equipment.digest or not world.patch523_equipment.catalog_identity_matches(record,id):return 0
	if physical.has("sourceId") and physical.sourceId!=record.get("sourceId"):return 0
	var rank: String=str(int(physical.get("level",0)))
	var expected: Variant=world.patch523_equipment.equipment_runtime_of(id).get("extra_options",{}).get(str(blessing),{}).get(rank,{}).get(key)
	var actual: Variant=record.get("enhancement_extra_options",{}).get(rank,{}).get(key)
	if typeof(expected) not in [TYPE_INT,TYPE_FLOAT] or typeof(actual) not in [TYPE_INT,TYPE_FLOAT] or actual!=expected or not is_finite(float(expected)) or float(expected)!=float(int(expected)) or int(expected)<0:return 0
	return int(expected)

static func source_integer(world: Node,key: String) -> int:
	# Read this new field only from a current exact source derivation. An opaque
	# same-named base/save field is not authority to grant a new numeric effect.
	if key not in ["source_melee_flat_reduction_ignore","source_ranged_flat_reduction_ignore","source_magic_flat_reduction_ignore","source_pvp_flat_reduction_ignore","source_pvp_status_success_level","source_fear_flat_reduction_ignore"]:return 0
	var total: int=0;var visited: Dictionary={}
	for slot: String in world.EQUIPMENT_SLOT_ORDER:
		var worn: Dictionary=world.equipped_items.get(slot,{})
		var physical_id: String=str(worn.get("instance_id",""))
		if physical_id.is_empty() or visited.has(physical_id):continue
		visited[physical_id]=true
		var physical: Dictionary=world.item_instances.get(physical_id,{})
		if physical.is_empty() or physical.get("name")!=worn.get("name"):continue
		# The row's value depends only on what the world's worn row check just
		# compared; a hit asked for the same six sums of every slot each time.
		var kept: Dictionary=world._worn_derived(slot,worn) if world.has_method("_worn_derived") else {}
		var stored_id: Variant=physical.get("sourceId")
		var kept_key: Array=[key,stored_id]
		if kept.has(kept_key):total+=int(kept[kept_key]);continue
		var value: int=_exact_integer(world,worn,physical,key)
		if not kept.is_read_only():kept[kept_key]=value
		total+=value
	return total+base_integer(world,key)

## User decision 2026-11-13: direct base ItemBonus PVP rows of worn original
## equipment (PiercePVPDamageReduction / PVPSpellByLevelAdditionLevel) use the
## same single-player interpretation as the enchant rows above. Read only from
## the current projection's own mapped rows (source_mapped_bonuses of the
## catalog record for the worn item), never from an opaque saved field.
const BASE_KEYS: Array[String] = ["source_pvp_flat_reduction_ignore","source_pvp_status_success_level"]
static func base_integer(world: Node,key: String) -> int:
	if key not in BASE_KEYS:return 0
	var total: int=0;var visited: Dictionary={}
	for slot: String in world.EQUIPMENT_SLOT_ORDER:
		var worn: Dictionary=world.equipped_items.get(slot,{})
		var physical_id: String=str(worn.get("instance_id",""))
		if physical_id.is_empty() or visited.has(physical_id) or not worn.get("source_m_native_item",false):continue
		visited[physical_id]=true
		var physical: Dictionary=world.item_instances.get(physical_id,{})
		if physical.is_empty() or physical.get("name")!=worn.get("name"):continue
		var catalog: Dictionary=world._catalog_item_from_source_id(str(worn.get("sourceId","")))
		if catalog.is_empty() or int(catalog.get("source_item_class_id",-1))!=int(worn.get("source_item_class_id",-2)):continue
		for applied: Variant in preload("res://scripts/loot/current523_native_fields.gd").full(catalog).get("source_mapped_bonuses",[]):
			if applied is Dictionary and applied.get("field")==key and typeof(applied.get("value")) in [TYPE_INT,TYPE_FLOAT] and float(applied.value)==floorf(float(applied.value)) and int(applied.value)>0:total+=int(applied.value)
	return total

## Original Pierce{Melee,Range,Magic}DamageReduction enchant extras
## (source_*_flat_reduction_ignore): damage-reduction ignore of that attack
## kind. It lowers the hit target's flat damage reduction, never below 0, and
## is never added to damage (user rule 2026-12-10 "everything as in the
## original"; the policy value existing_typed_flat_damage_projection no longer
## turns it into flat damage). Applied by skill_service.target_damage,
## patch523_npc_extensions.before_damage and ai_user_actor.take_damage.
static func typed_flat_ignore(world: Node,attack_kind: String) -> int:
	if attack_kind not in ["melee","ranged","magic"]:return 0
	return source_integer(world,"source_"+attack_kind+"_flat_reduction_ignore")

## The reduction left after `ignore`: max(reduction - ignore, 0); a negative
## reduction (a received-damage bonus) is not an amount to ignore.
static func reduction_after_ignore(reduction: int, ignore: int) -> int:
	return reduction if reduction <= 0 else maxi(0, reduction - maxi(0, ignore))

## The ignore left for the hit's next reduction step, kept on the target for
## this frame only (one hit: target_damage, then take_damage).
static func carry_ignore(target: Node, left: int) -> void:
	if not is_instance_valid(target): return
	if left > 0: target.set_meta("incoming_reduction_ignore", {"amount": left, "frame": Engine.get_process_frames()})
	elif target.has_meta("incoming_reduction_ignore"): target.remove_meta("incoming_reduction_ignore")

## Takes the carried ignore of this frame's hit (0 when none), once.
static func take_ignore(target: Node) -> int:
	if not is_instance_valid(target) or not target.has_meta("incoming_reduction_ignore"): return 0
	var carried: Variant = target.get_meta("incoming_reduction_ignore")
	target.remove_meta("incoming_reduction_ignore")
	if not carried is Dictionary or int(carried.get("frame", -1)) != Engine.get_process_frames(): return 0
	return maxi(0, int(carried.get("amount", 0)))

## The policy file keeps its published "existing_singleplayer_*" values: it is
## part of the equipment_rules startup model, which an OTA must not change.
## Those values now mean PvP-only (user decision 2026-12-07).
const PVP_ONLY_VALUES := ["pvp_only","existing_singleplayer_flat_damage_projection","existing_singleplayer_status_virtual_level"]

static func pvp_only(setting: String) -> bool:
	return str(ENHANCE.policy().get(setting,"disabled")) in PVP_ONLY_VALUES

static func pvp_consumer_label(setting: String) -> String:
	return "pvp_only" if pvp_only(setting) else str(ENHANCE.policy().get(setting,"disabled"))

## PiercePVPDamageReduction: PvP-only (user decision 2026-12-07). World._pvp_stat
## reads it as PvP reduction ignore against player combatants only.
static func pvp_flat_ignore(world: Node,attack_kind: String) -> int:
	if attack_kind not in ["melee","ranged","magic"] or not pvp_only("source_pvp_flat_ignore_consumer"):return 0
	return source_integer(world,"source_pvp_flat_reduction_ignore")

## PVPSpellByLevelAdditionLevel: PvP-only (user decision 2026-12-07), added only
## when the status target is a player combatant (an AI user).
static func status_caster_level(world: Node,base_level: int,target: Node=null) -> int:
	if not pvp_only("source_pvp_status_level_consumer"):return base_level
	if target==null or not is_instance_valid(target) or not bool(target.get_meta("is_player_combatant",false)):return base_level
	# Only the existing legacy status-chance input, never player.level or XP.
	# The permanent 선각자의 깨달음 buff adds its own levels.
	# So does a skill's buff (어쏘리티 83211: "스킬 성공 레벨 1단계 증가").
	var skills: Variant=world.get("original_skills")
	var aura: int=int(skills.stat("pvpStatusLevels")) if skills is Object else 0
	return base_level+aura+source_integer(world,"source_pvp_status_success_level")+preload("res://scripts/loot/original_item_uses523.gd").pvp_status_levels(world)

## The fear-conditional Pierce*DamageReduction (Fear8): a flat reduction
## ignore against the feared subject, applied at the reduction step
## (skill_service.target_damage extra_flat_ignore), never damage (decision a-2,
## 2026-12-10). The policy file keeps its published consumer value
## "existing_flat_damage_projection" (equipment_rules startup model, which an
## OTA must not change); that value now only means the row is enabled.
const FEAR_IGNORE_ENABLED_VALUES := ["existing_flat_damage_projection","reduction_step"]

static func fear_reduction_ignore(world: Node,target: Node,by_spell: bool) -> int:
	if not fear_condition_met(world,target,by_spell):return 0
	return source_integer(world,"source_fear_flat_reduction_ignore")

## The policy's Fear8 condition for this hit (consumer enabled, hit in scope,
## condition subject feared); the source amount is read separately.
static func fear_condition_met(world: Node,target: Node,by_spell: bool) -> bool:
	var settings: Dictionary=ENHANCE.policy()
	if not str(settings.get("source_fear_flat_ignore_consumer","disabled")) in FEAR_IGNORE_ENABLED_VALUES:return false
	var scope: String=str(settings.get("source_fear_flat_ignore_scope","disabled"))
	if scope!="all_successful_hits" and not (scope=="normal_only" and not by_spell) and not (scope=="spell_hits_only" and by_spell):return false
	var subject: Node
	match settings.get("source_fear_condition_subject","disabled"):
		"target_status":subject=target
		"self_status":subject=world.player
		_:return false
	return is_instance_valid(subject) and subject.has_method("is_feared") and bool(subject.call("is_feared"))

static func weapon_scale(world: Node,amount: int,attack_kind: String,target: Node) -> int:
	weapon_fired.clear()
	var settings: Dictionary=ENHANCE.policy()
	if amount<=0 or settings.get("source_weapon_scale_scope")!="normal_weapon_roll_only" or settings.get("source_weapon_scale_stack")!="strongest_success_multiplier" or not is_instance_valid(target) or bool(target.get("dead")):return amount
	var multiplier: int=1000000
	for effect: Dictionary in active(world,"attack_weapon_scale"):
		var option: Dictionary=effect.option
		if option.BySpellAttack or not attack_matches(option,attack_kind):continue
		if not roll(world,int(effect.probability)):continue
		multiplier=maxi(multiplier,int(option.Param1))
		weapon_fired.append(effect)
		emit(world,effect,target)
	if weapon_fired.is_empty():return amount
	var scaled: float=float(amount)*float(multiplier)/1000000.0
	var result: int=maxi(0,int(floor(scaled)) if settings.get("source_weapon_scale_rounding")=="floor" else int(round(scaled)))
	world.hud.append_log("원본 무기 발동 · 기본 무기 피해 %d → %d · %s" % [amount,result,str(settings.get("source_weapon_scale_origin","TWILIGHT 처리 설정"))])
	return result

static func fixed_counter(world: Node,attacker: Node,attack_kind: String,amount: int,missed: bool=false) -> int:
	counter_fired.clear()
	if attack_kind not in ["melee","ranged","magic"] or ENHANCE.policy().get("source_counter_rounding") not in ["nearest","floor"] or ENHANCE.policy().get("source_counter_consumer")!="fixed_param3_times_param1" or world.source_save_blocked or not world.patch523_owner_state_problem.is_empty() or world.hp<=0 or not is_instance_valid(attacker) or bool(attacker.get("dead")):return amount
	var result: int=amount
	for effect: Dictionary in active(world,"defence_fixed_counter"):
		var option: Dictionary=effect.option
		if not attack_matches(option,attack_kind) or bool(option.BySpellAttack)!=(attack_kind=="magic") or (missed and not bool(option.Param4)):continue
		var physical: Dictionary=world.item_instances.get(str(effect.instance_id),{})
		if not preload("res://scripts/crafting/patch523_equipment_spells.gd").item_reason(world,physical.get("record",{}),str(effect.source_item_id)).is_empty():continue
		if not roll(world,int(effect.probability)):continue
		var reflected: float=float(option.Param3)*float(option.Param1)/1000000.0
		var remaining: float=float(result)*(1.0-float(option.Param2)/1000000.0)
		var nearest: bool=ENHANCE.policy().get("source_counter_rounding")=="nearest"
		result=maxi(0,int(round(remaining)) if nearest else int(floor(remaining)))
		var counter: int=maxi(0,int(round(reflected)) if nearest else int(floor(reflected)))
		counter_fired.append(effect)
		# Direct reflection cannot emit another normal-hit/proc/counter chain.
		attacker.take_damage(counter,false,"equipment_counter")
		emit(world,effect,world.player)
		world.hud.append_log("장비 반격 · %s · 피해 %d" % [str(effect.item_name),counter] + (" · 피격 감소 %.2f%%" % (float(option.Param2)/10000.0) if preload("res://scripts/boot/build_flags.gd").developer_ui() else ""))
		if bool(attacker.get("dead")):break
	return result

static func incoming(world: Node,attacker: Node,attack_kind: String,amount: int) -> int:
	fired.clear()
	if amount<=0 or not is_instance_valid(attacker) or bool(attacker.get("dead")):return amount
	var result: int=amount
	for effect: Dictionary in active(world,"defence_flat_reduction"):
		var option: Dictionary=effect.option
		if not attack_matches(option,attack_kind):continue
		if ENHANCE.policy().get("defence_invoke_spell_scope","")=="match_by_spell" and bool(option.BySpellAttack)!=(attack_kind=="magic"):continue
		if not roll(world,int(effect.probability)):continue
		result=maxi(0,result-int(option.Param1))
		fired.append(effect)
		world.hud.append_log("장비 발동 · %s · 받는 피해 -%d" % [str(effect.item_name),int(option.Param1)] + _rate(effect))
		emit(world,effect,world.player)
	return fixed_counter(world,attacker,attack_kind,result)

static func summary(record: Dictionary,level: int) -> String:
	var result: PackedStringArray=[]
	var settings: Dictionary=ENHANCE.policy()
	var extras: Dictionary=record.get("enhancement_extra_options",{}).get(str(clampi(level,0,21)),{})
	for key: String in ["source_melee_flat_reduction_ignore","source_ranged_flat_reduction_ignore","source_magic_flat_reduction_ignore"]:
		if extras.has(key):result.append("%s 대미지 감소 무시 %d · 대상의 대미지 감소에서 차감(0 미만 없음)" % [{"source_melee_flat_reduction_ignore":"근거리","source_ranged_flat_reduction_ignore":"원거리","source_magic_flat_reduction_ignore":"마법"}[key],int(extras[key])])
	if extras.has("source_pvp_flat_reduction_ignore"):result.append("PVP 리덕션 무시: PvP 전용(AI 유저 대상) · %s" % pvp_consumer_label("source_pvp_flat_ignore_consumer"))
	if extras.has("source_pvp_status_success_level"):result.append("PVP 스킬 성공 가상 레벨: PvP 전용(AI 유저 대상) · 실제 레벨/XP 불변 · %s" % pvp_consumer_label("source_pvp_status_level_consumer"))
	if extras.has("source_fear_flat_reduction_ignore"):result.append("공포8 조건 대미지 감소 무시 %d · 대상의 대미지 감소에서 차감(0 미만 없음) · 처리 %s · 주체 %s · 범위 %s/TWILIGHT 설정" % [int(extras.source_fear_flat_reduction_ignore),str(settings.get("source_fear_flat_ignore_consumer","disabled")),str(settings.get("source_fear_condition_subject","disabled")),str(settings.get("source_fear_flat_ignore_scope","disabled"))])
	for effect: Dictionary in level_effects(record,level):
		if not valid(effect):continue
		var scope: String=str({0:"",1:"근거리 ",2:"원거리 ",3:"마법 "}.get(int(effect.option.AttackTypeID),""))
		if effect.kind=="attack_source_spell":result.append("원본 주문 #%d %s · 발동 %.4f%% · 타깃/소유/기간 재검사 · 계산 TWILIGHT 설정" % [int(effect.option.Param1),str(effect.get("spell_name","")),float(effect.probability)/10000.0])
		elif effect.kind=="defence_fixed_counter":result.append("고정 반격 %d ×%.2f · 피격 감소 %.2f%% · 회피 시 %s · 발동 %.4f%% · TWILIGHT 순서" % [int(effect.option.Param3),float(effect.option.Param1)/1000000.0,float(effect.option.Param2)/10000.0,str(effect.option.Param4),float(effect.probability)/10000.0])
		elif effect.kind=="attack_weapon_scale":result.append("%s무기 기본 피해 ×%.2f · 발동 %.4f%% · 현재 범위 %s/TWILIGHT 설정" % [scope,float(effect.option.Param1)/1000000.0,float(effect.probability)/10000.0,str(settings.get("source_weapon_scale_scope","disabled"))])
		else:result.append("%s%s %d · 발동 %.4f%%" % [scope,"적중 추가 피해" if effect.kind=="attack_fixed_damage" else "피격 리덕션",int(effect.option.Param1),float(effect.probability)/10000.0])
	if result.is_empty():return ""
	return " · ".join(result)+" · 처리 순서/중복 발동: TWILIGHT 설정"
