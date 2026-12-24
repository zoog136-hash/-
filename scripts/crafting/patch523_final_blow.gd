extends RefCounted
## Exact source probability/amplification; hit scope/order are TWILIGHT policy.
const FIELD_NAMES={"FinalBlowProbability":"source_final_blow_chance_pct","FinalBlowAdditionalScale":"source_final_blow_amp_pct"}

## One BonusType row; read through the rules model when it keeps them on storage.
static func _bonus_type(book: RefCounted,id: String) -> Dictionary:
	return book.call("bonus_type",id) if book.has_method("bonus_type") else book.data.bonus_types.get(id,{})

static func base(book: RefCounted,record: Dictionary,bless: int) -> Dictionary:
	var result: Dictionary={}
	var id: String=book.identity({"record":record})
	if not record.get("source_m_native_item",false) or bless not in [1,2] or not book.catalog_identity_matches(record,id):return result
	var item: Dictionary=book.item_entry(id)
	if item.get("item_class",{}).get("TestItem",true):return result
	for row: Dictionary in item.get("item_bonuses",[]):
		if row.get("IsPossession")!=false:continue
		var bonus: Dictionary=book.bonus_row(str(int(row.BonusID)))
		var kind: Dictionary=_bonus_type(book,str(int(bonus.get("BonusTypeID",0))))
		if not FIELD_NAMES.has(kind.get("Name","")) or kind.get("UnitID")!=3 or bonus.get("BonusApplicationTypeID")!=0 or bonus.get("BonusApplicationTargetID")!=0:continue
		var key: String=FIELD_NAMES[kind.Name]
		result[key]=float(result.get(key,0))+float(bonus.Value)/10000.0
	# A +0 family denotes whole values, so its baseline is not added twice.
	# The currently connected crystal families have no base final-blow rows.
	var families: Dictionary={}
	for row: Dictionary in item.get("enchant_effects",[]):
		var group: String=str(int(row.ItemEnchantBonusGroupID))
		if not families.has(group):families[group]=[]
		if not families[group].has(int(row.BlessCode)):families[group].append(int(row.BlessCode))
	for row: Dictionary in item.get("enchant_effects",[]):
		var codes: Array=families[str(int(row.ItemEnchantBonusGroupID))]
		if int(row.EnchantLevel)!=0 or int(row.BlessCode)!=(bless if codes.has(bless) else 0):continue
		var bonus: Dictionary=book.bonus_row(str(int(row.BonusID)))
		var kind: Dictionary=_bonus_type(book,str(int(bonus.get("BonusTypeID",0))))
		if FIELD_NAMES.has(kind.get("Name","")) and bonus.get("BonusApplicationTypeID")==0 and bonus.get("BonusApplicationTargetID")==0:result.erase(FIELD_NAMES[kind.Name])
	return result

static func conditional_stun_active(world: Node,target: Node) -> bool:
	var subject: String=str(world.PATCH523_ENHANCE.policy().get("source_stun_condition_subject","disabled"))
	if subject=="self_status":return is_instance_valid(world.player) and world.player.is_stunned()
	return subject=="target_status" and is_instance_valid(target) and target.has_method("is_stunned") and target.call("is_stunned")

static func conditional_magic_damage(world: Node,target: Node,by_spell: bool) -> int:
	var scope: String=str(world.PATCH523_ENHANCE.policy().get("source_conditional_magic_scope","disabled"))
	if scope!="all_successful_hits" and not (by_spell and scope=="spell_hits_only"):return 0
	return maxi(0,int(world._equipment_inven_sum("source_stun_magic_damage"))) if conditional_stun_active(world,target) else 0

## base() reads only the record, its blessing and the original tables. Every
## hit asked it again for each worn item (a rule lookup, an identity check and
## the item's bonus rows). The world keeps one row per entry of the same worn
## record list it already reuses between equipment changes; another record,
## another blessing, other tables or a rebuilt list computes it anew.
static func _kept_rows(world: Node) -> Array:
	if not world.has_meta("final_blow_rows"):world.set_meta("final_blow_rows",{})
	var kept: Dictionary=world.get_meta("final_blow_rows")
	var key: Array=[world.equipment_record_rebuilds,world.patch523_equipment.digest,world.CURRENT523_DEFINITION_ROWS.cache_generation()]
	if kept.get("key")!=key or not is_same(kept.get("book"),world.patch523_equipment):
		kept.clear();kept.key=key;kept.book=world.patch523_equipment;kept.rows=[]
	return kept.rows

## Reads one worn record's row that the next totals() would read. False when
## every row is current.
static func prepare_step(world: Node) -> bool:
	if world.get("equipment_records_dirty")!=false or world.get("patch523_equipment")==null:return false
	var worn: Array=world.equipment_records_cache
	var kept: Array=_kept_rows(world)
	for index: int in worn.size():
		var record: Dictionary=worn[index]
		var physical: Dictionary=world.item_instances.get(str(record.get("instance_id","")),{})
		var bless: int=world.patch523_equipment.bless_code(physical) if not physical.is_empty() else 1
		if index<kept.size():
			var row: Variant=kept[index]
			if row is Array and is_same(row[0],record) and row[1]==bless:continue
			kept[index]=[record,bless,base(world.patch523_equipment,record,bless)]
		else:kept.append([record,bless,base(world.patch523_equipment,record,bless)])
		return true
	return false

static func totals(world: Node,target: Node=null) -> Dictionary:
	var out: Dictionary={"chance_pct":world._equipment_inven_sum("source_final_blow_chance_pct"),"amp_pct":world._equipment_inven_sum("source_final_blow_amp_pct")}
	if conditional_stun_active(world,target):out.chance_pct+=world._equipment_inven_sum("source_final_blow_stun_chance_pct")
	var kept: Array=_kept_rows(world)
	var index: int=-1
	for record: Dictionary in world._all_equipped_records():
		index+=1
		var physical: Dictionary=world.item_instances.get(str(record.get("instance_id","")),{})
		var bless: int=world.patch523_equipment.bless_code(physical) if not physical.is_empty() else 1
		var row: Variant=kept[index] if index<kept.size() else null
		if not (row is Array and is_same(row[0],record) and row[1]==bless):
			row=[record,bless,base(world.patch523_equipment,record,bless)]
			if index<kept.size():kept[index]=row
			elif index==kept.size():kept.append(row)
		var extra: Dictionary=row[2]
		out.chance_pct+=float(extra.get("source_final_blow_chance_pct",0))
		out.amp_pct+=float(extra.get("source_final_blow_amp_pct",0))
	return out

static func damage(world: Node,amount: int,by_spell: bool,target: Node=null) -> int:
	world.patch523_final_blow_fired=false
	var policy: Dictionary=world.PATCH523_ENHANCE.policy()
	if amount<=0 or (by_spell and policy.get("source_final_blow_scope","")!="all_successful_hits"):return amount
	var current: Dictionary=totals(world,target)
	var threshold: int=clampi(int(round(float(current.chance_pct)*10000.0)),0,1000000)
	var amplification: float=maxf(0,float(current.amp_pct))
	if threshold<=0 or amplification<=0:return amount
	if threshold<1000000 and world.rng.randi_range(0,999999)>=threshold:return amount
	var extra: float=float(amount)*amplification/100.0
	var increase: int=maxi(0,int(floor(extra)) if policy.get("source_final_blow_rounding","")=="floor" else int(round(extra)))
	world.patch523_final_blow_fired=true
	world.hud.append_log("결정타 · 대미지 +%d" % increase + (" · 증폭 %.2f%%" % amplification if preload("res://scripts/boot/build_flags.gd").developer_ui() else ""))
	return amount+increase
