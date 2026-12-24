extends RefCounted
## Extra summon slot, never another awakening purchase/level or a main-slot sum.
const INPUT=preload("res://scripts/cards/current523_option_combat_input.gd")
const Slots=preload("res://scripts/cards/option_slot_definitions.gd")
const Scroll=preload("res://scripts/cards/native_secondary_summon_scroll.gd")
const FIELD: String="native_subslot_identity"
const MAP={"HPPlus":"hpFlat","HPPlusPercent":"hpPct","Strength":"strFlat","Dexterity":"dexFlat","Intelligence":"intFlat","CarryPlus":"weightBonus","ArmorClass":"def","ArmorClassBonus":"def","AttackSpeedBonus":"attackSpeed","MoveSpeedBonus":"moveSpeedPct","PierceDamageReduction":"damage_reduction_ignore","MeleeHit":"meleeHit","RangeHit":"rangedHit","MagicHit":"magicHit","SpellPower":"sp","Constitution":"conFlat","MPPlus":"mpFlat","DamageReduction":"damageReduction","MagicResist":"mr","MeleeEvasion":"dg","RangeEvasion":"er","MeleeDamage":"meleeDamage","RangeDamage":"rangedDamage","MagicDamage":"magicDamage","MeleeCritical":"meleeCrit","RangeCritical":"rangedCrit","HPPotionIncreaseStatic":"potionHealFlat","HPPotionIncreasePercent":"potionHealPct","PVEDamageReduction":"pve_damage_reduction","PVEMeleeAdditionDamage":"pve_melee_damage","PVERangeAdditionDamage":"pve_ranged_damage","PVEMagicAdditionDamage":"pve_magic_damage",
	# Same fields as the main card (active_card_options523). pvp_* fields are
	# read only against AI users (world._pvp_stat).
	"PVPDamageReduction":"pvp_damage_reduction","PVPDamageReductionPercent":"pvp_damage_reduction_pct","PiercePVPDamageReduction":"pvp_reduction_ignore","PVPMeleeAdditionDamage":"pvp_melee_damage","PVPRangeAdditionDamage":"pvp_ranged_damage","PVPMagicAdditionDamage":"pvp_magic_damage",
	"RegenHP":"equipment523_regen_hp","RegenMP":"equipment523_regen_mp","AbsoluteRegenHP":"equipment523_regen_hp","AbsoluteRegenMP":"equipment523_regen_mp",
	"PierceMeleeEvasion":"melee_evasion_ignore","PierceRangeEvasion":"ranged_evasion_ignore","CriticalMeleeDamage":"melee_critical_damage","CriticalRangeDamage":"ranged_critical_damage","MagicCritical":"magicCrit","DamageReductionPercent":"pve_damage_reduction_pct",
	"AttackDrainHP":"source_card_attack_drain_hp","FinalBlowProbability":"source_card_final_blow_pct","FinalBlowAdditionalDmg":"source_card_final_blow_damage","FinalBlowAdditionalScale":"source_card_final_blow_scale"}
## BonusApplicationType 2: the target is a SpecialResistanceType row (6 Stun, 8 Fear).
const STATUS={6:"stun",8:"fear"}
const STATUS_OPTIONS={"SpecialResistance":"_resistance","HitSpecialResistance":"_accuracy"}
static func validate(value: Dictionary) -> String:
	var unlock_error: String=preload("res://scripts/cards/native_doll_unlock_item.gd").validate(value)
	if not unlock_error.is_empty():return unlock_error
	var timer_key: String=Scroll.TIMERS[Scroll.DOLL]
	if value.has(timer_key) and not Scroll.valid_timer(value[timer_key],Scroll.DOLL,value.get(FIELD,"")):
		return "추가 인형 소환 시간 저장 형식 오류"
	if not value.has(FIELD):return ""
	var id: Variant=value[FIELD]
	if not id is String:return "추가 인형 저장 ID 형식 오류"
	if not id.is_empty() and subslot_row(id).is_empty():return "원본 추가 인형 연결 없음"
	return ""
static func unlocked(level: int,buffs: Dictionary,progress: Dictionary={}) -> bool:
	if level<95:return false
	if preload("res://scripts/cards/native_doll_unlock_item.gd").unlocked(progress):return true
	# Exact source marker only. Names/level alone never grant Eva's Call.
	for buff: Variant in buffs.values():
		if buff is Dictionary and buff.get("source_snapshot","")=="base508" and int(buff.get("source_buff_class_id",0))==91531:return true
	return false
## UITextData_Korean 59101; the unlock item was used and the level fell: ours.
static func locked_text(progress: Dictionary) -> String:
	return "95레벨 및 에바의 부름 습득이 필요합니다" if preload("res://scripts/cards/native_doll_unlock_item.gd").unlocked(progress) else "\"에바의 부름\" 아이템 사용 시 이용 가능합니다."
## same_card / same_grade: UITextData_Korean 59081 / 59131 with 59141.
static func eligibility(runtime: RefCounted,identity: String,level: int,buffs: Dictionary) -> Dictionary:
	if identity.is_empty():return {"ok":true}
	if not unlocked(level,buffs,runtime.progress):return {"ok":false,"code":"subslot_locked","error":locked_text(runtime.progress)}
	var row: Dictionary=subslot_row(identity)
	if row.is_empty():return {"ok":false,"code":"source_identity","error":"원본 추가 인형 ID 연결 없음"}
	var catalog: Dictionary=runtime.core.catalog["마법인형"]
	if not catalog.has(identity) or not runtime.core.owned({"owned":runtime.world.card_draw_fusion.owned},"마법인형",identity):return {"ok":false,"code":"ownership_condition","error":"보유한 인형만 추가로 소환할 수 있습니다"}
	var main: Dictionary=runtime.world.equipped_catalog.get("마법인형",{})
	if main.is_empty() or not preload("res://scripts/lineagem_base508.gd").native(main):return {"ok":false,"code":"main_required","error":"주 인형 소환 필요"}
	var main_id: String=preload("res://scripts/card_draw_fusion.gd").card_id(main)
	if not catalog.has(main_id) or not runtime.core.owned({"owned":runtime.world.card_draw_fusion.owned},"마법인형",main_id):return {"ok":false,"code":"main_ownership_condition","error":"주 인형 보유를 확인하세요"}
	if int(main.get("source_card_id",0))==int(row.card.ID):return {"ok":false,"code":"same_card","error":"해당 마법 인형이 이미 메인 슬롯에 등록 또는 소환되어 있습니다."}
	# UIStaticTextData_Korean CHARACTERINFO_EQUIPSLOTSET_D help, as for relics.
	if int(main.get("source_grade_id",-1))==int(row.card.GradeID):return {"ok":false,"code":"same_grade","error":"같은 등급의 마법인형이 이미 메인 슬롯에 등록 또는 소환되어 있습니다."}
	return {"ok":true}
## The doll already in the slot. One summoned before the grade rule existed
## (its timer has no GRADE_RULE, or it has none) keeps its remaining time.
static func held(runtime: RefCounted,identity: String,level: int,buffs: Dictionary) -> Dictionary:
	var state: Dictionary=eligibility(runtime,identity,level,buffs)
	if state.get("code","")!="same_grade":return state
	var timer: Variant=runtime.progress.get(Scroll.TIMERS[Scroll.DOLL])
	return state if timer is Dictionary and timer.get(Scroll.GRADE_RULE)==true else {"ok":true}
## Record field of one secondary option; empty when nothing reads the row.
static func stat_key(effect: Dictionary,extra: Dictionary={}) -> String:
	var name_value: String=str(effect.type.Name);var target: int=int(effect.bonus.BonusApplicationTargetID)
	match int(effect.bonus.BonusApplicationTypeID):
		0:return str(extra.get(name_value,MAP.get(name_value,""))) if target==0 else ""
		2:return STATUS[target]+STATUS_OPTIONS[name_value] if STATUS.has(target) and STATUS_OPTIONS.has(name_value) else ""
	return ""
static func effects(runtime: RefCounted,identity: String) -> Dictionary:
	var out: Dictionary={"stats":{},"pending":[],"status_effect_ids":[],"slot_index":11,"summon_binding":{},"invoke_options":[],"source_zero_effects":[]}
	var row: Dictionary=subslot_row(identity)
	if row.is_empty():return out
	var source: Array=row.effects.duplicate(true)
	# Same permanent awakening ledger; slot11 uses only its contextual group.
	if runtime.core.awakened(runtime.progress,"마법인형",identity):
		for group: Dictionary in secondary_groups(identity):
			var evaluator: RefCounted=runtime.core.patch523_conditions if identity.begins_with("source:m523:") else runtime.core.native_conditions
			var condition: Dictionary=evaluator.evaluate(int(group.group.ServerLimitsetID),runtime.core.source_server_context)
			if condition.status in ["unrestricted","eligible"]:source.append_array(group.effects)
	for effect: Dictionary in source:
		if effect.link.has("Level") and int(effect.link.Level)!=1:continue
		var name_value: String=effect.type.Name
		if name_value in ["ExperienceAdditionPercent","EinasadSavingPercent"] and int(effect.bonus.Value)==0 and int(effect.bonus.BonusApplicationTypeID)==0 and int(effect.bonus.BonusApplicationTargetID)==0:
			out.source_zero_effects.append(effect.duplicate(true));continue
		if name_value=="BuffCardSummonNPCClassID":
			var binding: Dictionary=INPUT.subslot_npc_binding(identity)
			if int(effect.bonus.BonusApplicationTypeID)==461 and int(effect.bonus.BonusApplicationTargetID)==11 and int(binding.get("npc_class_id",0))==int(effect.bonus.Value) and bool(binding.get("display_sprite_verified",false)):
				out.summon_binding=binding.duplicate(true);continue
		if name_value=="InvokeOption" and int(effect.bonus.BonusApplicationTypeID)==10 and int(effect.bonus.BonusApplicationTargetID) in [10661,3323]:
			out.invoke_options.append(effect.duplicate(true));continue
		if name_value=="StatusEffectID":out.status_effect_ids.append(int(effect.bonus.Value));continue
		var key: String=stat_key(effect)
		if key.is_empty():out.pending.append(effect.duplicate(true));continue
		if effect.link.has("CharacterLevel") and (int(effect.link.CharacterLevel)!=0 or int(effect.link.CharacterClass)!=0 or int(effect.link.MinSpellLevel)!=0):out.pending.append(effect.duplicate(true));continue
		var amount: float=float(effect.bonus.Value)
		if effect.unit.Name in ["Percentage","ValuePercent","Weight"]:
			var denominator: float=float(effect.ui_unit.get("Denominator",0))
			if denominator<=0:out.pending.append(effect.duplicate(true));continue
			amount/=denominator
		elif effect.unit.Name!="Value":out.pending.append(effect.duplicate(true));continue
		out.stats[key]=float(out.stats.get(key,0))+amount
		# The general "대미지 감소" also counts against AI users (world._general_reduction_percent).
		if name_value=="DamageReductionPercent":out.stats["damage_reduction_pct"]=float(out.stats.get("damage_reduction_pct",0))+amount
	return out

static func secondary_groups(identity: String) -> Array:
	var group: Dictionary=Slots.group_for(identity,11)
	return [group] if not group.is_empty() and int(group.card.BuffCardDeckID)==2 else []
static func subslot_row(identity: String) -> Dictionary:
	return INPUT.subslot_buff(identity)
static func status_available(runtime: RefCounted,identity: String,status_id: int) -> bool:
	for group: Dictionary in secondary_groups(identity):
		var evaluator: RefCounted=runtime.core.patch523_conditions if identity.begins_with("source:m523:") else runtime.core.native_conditions
		var condition: Dictionary=evaluator.evaluate(int(group.group.ServerLimitsetID),runtime.core.source_server_context)
		if condition.status not in ["unrestricted","eligible"]:continue
		for effect: Dictionary in group.effects:
			if effect.type.Name=="StatusEffectID" and int(effect.link.Level)==1 and int(effect.bonus.Value)==status_id and int(effect.bonus.BonusApplicationTypeID)==0 and int(effect.bonus.BonusApplicationTargetID)==0:return true
	return false

