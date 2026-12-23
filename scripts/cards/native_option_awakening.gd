extends RefCounted
const Native = preload("res://scripts/cards/native_collection_rules.gd")
const Slots=preload("res://scripts/cards/option_slot_definitions.gd")
const Cards=preload("res://scripts/card_draw_fusion.gd")
const Source=preload("res://scripts/resources/current523_definition_rows.gd")
const AWAKENABLE_GRADES: Array[String]=["영웅","전설","신화","유일"]
## Slot 1 flat rows option_slot_definitions.MAP has no name for: [stat, consumer].
## DamageReduction is one row, 26913 (card 25293 아가씨, +2).
const LOCAL_STATS: Dictionary={"ArmorClassBonus":["def","existing_def_to_negative_AC"],"DamageReduction":["damageReduction","existing_damage_reduction_stat"]}

static func adapt(legacy: Dictionary, catalog: Dictionary) -> Dictionary:
	var result: Dictionary=legacy.duplicate(true)
	# Keep the ABI and saved namespace, but never populate final definitions
	# from the old card packs when the actual catalog/original is unavailable.
	result.cards=[]
	result.native_mode=Native.accepts_catalog(catalog)
	result.native_server_limits=[]
	result.patch523_server_limits=[]
	result["source_input_identity"]=Source.identity()
	result["source_problems"]=[]
	if not result.native_mode:
		result["source_unavailable"]=true
		result.source_problems.append("current_source_catalog_identity_unavailable")
		return result
	if result.source_input_identity.is_empty():
		result["source_unavailable"]=true
		result.source_problems.append("current523_source_unavailable:"+Source.problem())
		return result
	var source_aura_component: bool=preload("res://scripts/resources/retired_assets.gd").usable("res://scripts/animation/source_awakening_aura.gd")
	var identities: Dictionary={}
	var built: Dictionary={}
	var peerless: Array[Dictionary]=[]
	var base_limit_sets: Dictionary={}
	for category: String in Cards.CATEGORIES:
		for record: Dictionary in catalog.get(category,[]):
			var identity: String=Cards.card_id(record)
			identities[identity]=int(identities.get(identity,0))+1
			var raw: Dictionary=record.get("source_original",{})
			if raw.get("source_snapshot")=="patch523" and int(raw.get("server_limit_set_id",0))>0:
				base_limit_sets[int(raw.server_limit_set_id)]=true
	# Base-card activation is independent of the optional awakening slot.
	# Use every current base card's exact server rows, including cards that
	# have no source awakening definition.
	for limit_id: int in base_limit_sets:
		for row: Dictionary in Source.related("ServerLimit","ServerLimitSetID",limit_id):
			if Source.declared_exclusion("ServerLimit",row).is_empty():result.patch523_server_limits.append(row)
	for category: String in Cards.CATEGORIES:
		for record: Dictionary in catalog.get(category,[]):
			var identity: String=Cards.card_id(record)
			var key: String=Slots._key(identity,1)
			if key.is_empty() or int(identities[identity])!=1:
				result.source_problems.append("invalid_or_ambiguous_catalog_card_identity:"+identity)
				continue
			var parts: PackedStringArray=key.split(":")
			if not Slots._integer(record.get("source_card_id")) or not Slots._integer(record.get("source_deck_id")) or int(record.source_card_id)!=int(parts[1]) or int(record.source_deck_id)!=int(parts[0]):
				result.source_problems.append("catalog_card_deck_mismatch:"+identity)
				continue
			var row: Dictionary=Slots.apply_reviewed_primary({"category":category,"id":identity,
				"expected_name":str(record.get("name","")),"grade":str(record.get("grade","")),
				"mapping":"exact_source_BuffCardID_deck"})
			if not row.get("source_available",false):
				result.source_problems.append(str(row.get("source_problem","source_option_unavailable")))
				if str(row.get("source_problem","")).begins_with("missing_source_slot_group:") and str(record.get("grade","")) in AWAKENABLE_GRADES:
					peerless.append({"category":category,"record":record,"row":row})
				continue
			built[identity]=record
			var limits: Array=result.patch523_server_limits if identity.begins_with("source:m523:") else result.native_server_limits
			for limit: Dictionary in row.get("source_server_limits",[]):
				if not limit in limits:limits.append(limit)
			for effect: Dictionary in row.native_source.effects:
				if source_aura_component and not str(row.id).begins_with("source:m523:") and effect.type.Name=="StatusEffectID" and preload("res://scripts/cards/native_awakening_status.gd").binding(row).ok:
					effect.runtime_supported=true;effect.runtime_consumer="PR217_source_awakening_aura"
				if effect.type.Name=="InvokeOption" and int(effect.bonus.BonusApplicationTargetID) in [14463,17601,20344,20354]:
					effect.runtime_supported=true
					effect.runtime_consumer="native_option_combat_contextual_invoke"
				if not LOCAL_STATS.has(effect.type.Name) or int(effect.link.Level)!=1 or int(effect.bonus.BonusApplicationTypeID)!=0 or int(effect.bonus.BonusApplicationTargetID)!=0 or effect.unit.Name!="Value":continue
				var value: int=int(effect.bonus.Value)
				var target: Array=LOCAL_STATS[effect.type.Name]
				row.stats[target[0]]=int(row.stats.get(target[0],0))+value
				effect.runtime_supported=true
				effect.runtime_consumer=target[1]
			row.bonus_options=Slots.labels(row.native_source)
			row.applied_options=[]
			row.pending_options=[]
			for effect: Dictionary in row.native_source.effects:
				if int(effect.link.Level)!=1:continue
				var label: String=str(effect.display_label)
				var list: Array=row.applied_options if effect.get("runtime_supported",false) else row.pending_options
				if not list.has(label):list.append(label)
			result.cards.append(row)
	result["peer_awakening_cards"]=[]
	for missing: Dictionary in peerless:
		var synthetic: Dictionary=_peer_awakening(missing.category,missing.record,missing.row,result.cards,built)
		if synthetic.is_empty():continue
		var limits: Array=result.patch523_server_limits if str(synthetic.id).begins_with("source:m523:") else result.native_server_limits
		for limit: Dictionary in synthetic.get("source_server_limits",[]):
			if not limit in limits:limits.append(limit)
		result.cards.append(synthetic)
		result.source_problems.erase(str(missing.row.get("source_problem","")))
		result.peer_awakening_cards.append({"category":missing.category,"id":synthetic.id,"name":synthetic.expected_name,"grade":synthetic.grade,"peer":synthetic.twilight_peer_awakening.peer_id})
	result["source_unavailable"]=result.cards.is_empty()
	return result

## A few awakenable-grade cards (e.g. the JP-only 마법인형 타코) have a BuffCard
## row but no BuffCardOptionAwakenGroup SlotIndex 1, so the original data gives
## them no awakening at all. TWILIGHT gives them the awakening of the nearest
## peer: same category, deck and grade, same grade tier first, lowest card ID.
## Economy, probability and server conditions keep reading this card's own
## BuffCard row. Collection IsAwaken bindings stay exact original groups only.
static func _peer_awakening(category: String,record: Dictionary,row: Dictionary,cards: Array,built: Dictionary) -> Dictionary:
	var card: Dictionary=Source.row("BuffCard",int(record.get("source_card_id",0)))
	if card.is_empty():return {}
	var best: Dictionary={}
	var best_rank: Array=[]
	for candidate: Dictionary in cards:
		if candidate.category!=category or candidate.grade!=row.grade or not built.has(candidate.id):continue
		var peer: Dictionary=built[candidate.id]
		if int(peer.get("source_deck_id",-1))!=int(record.get("source_deck_id",-2)):continue
		var rank: Array=[0 if int(peer.get("source_grade_tier_id",-1))==int(record.get("source_grade_tier_id",-2)) else 1,int(candidate.native_source.card.get("ID",0))]
		if best.is_empty() or rank<best_rank:
			best=candidate;best_rank=rank
	if best.is_empty():return {}
	var out: Dictionary=best.duplicate(true)
	out.id=row.id;out.expected_name=row.expected_name;out.grade=row.grade;out.category=category
	out.native_source.card=card
	out.native_source.limits=[card.get("ServerLimitSetID",0),best.native_source.group.ServerLimitsetID]
	out.native_source.secondary_groups=[]
	var servers: Array=[]
	for limit_id: Variant in out.native_source.limits:
		if int(limit_id)!=0:servers.append_array(Source.related("ServerLimit","ServerLimitSetID",int(limit_id)))
	out["source_server_limits"]=servers
	out.pending_options=out.pending_options.filter(func(label: Variant) -> bool:return not str(label).begins_with("원본 추가 옵션 슬롯 11"))
	out.bonus_options=out.applied_options+out.pending_options
	out["twilight_peer_awakening"]={"peer_id":str(best.id),"peer_name":str(best.expected_name),"reason":"원본 각성 그룹 없음 · 같은 등급 카드 각성 적용"}
	return out

