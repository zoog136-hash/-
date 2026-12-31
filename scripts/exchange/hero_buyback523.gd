extends RefCounted
## Manual NPC buyback only. No escrow, sale registration or inventory scan at
## shop entry. Ask the existing market for the same base quote as its offers.
const MARKET=preload("res://scripts/exchange/trade523_market.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const HELD=preload("res://scripts/quests/quest_held_trade523.gd")
const DROP=preload("res://scripts/loot/patch523_monster_drops.gd")
const RETIRED=preload("res://scripts/loot/retired_enhancement_items523.gd")
const WALLET=MARKET.DIAMOND
const LIMIT=MARKET.LIMIT
var _market: RefCounted
var _generation: int=-1

static func eligible(grade: int) -> bool:
	# Grade IDs are not consecutive. In particular, special is not above hero.
	return grade in [MARKET.HERO_GRADE,5] or MARKET.HIGH_GRADE_MULTIPLIERS.has(grade)

static func fail(reason: String) -> Dictionary:
	return {"ok":false,"reason":reason}

static func unit_for(unit: float, lot: Dictionary) -> int:
	if not is_finite(unit) or unit<=0.0 or lot.is_empty():return 0
	# Respect the capped bundle total too. A cheap listed bundle must never
	# sell back above the actual unit cost. The listing minimum is not a bonus.
	@warning_ignore("integer_division")
	var capped: int=(int(lot.price)*9)/(int(lot.size)*10)
	return mini(floori(minf(unit,float(MARKET.MAX_SALE_AMOUNT))*9.0/10.0),capped)

static func payment(unit: int, amount: int, balance: int) -> int:
	if unit<1 or amount<1 or balance<0 or balance>LIMIT:return 0
	@warning_ignore("integer_division")
	var room: int=(LIMIT-balance)/unit
	return amount*unit if amount<=room else 0

func buyback_reference(world: Node, raw: Dictionary, bless: int, equipment: bool) -> Dictionary:
	var grade:=int(raw.get("GradeID",0))
	if not eligible(grade) or raw.get("TestItem")!=false:return {}
	var id:=int(raw.ID)
	if _market==null or _generation!=SOURCE.cache_generation() or _market.world!=world:
		_market=MARKET.new()
		_market.configure(world)
		_generation=SOURCE.cache_generation()
	if not _market.problem.is_empty():return {}
	var ref: Dictionary=_market._price_reference(id,grade)
	if ref.is_empty():
		# A non-listed class has no category. Use the market's cross-category
		# peers (or its own default) without ever inserting a category/offer.
		if not _market._prices_prepared:
			_market._index_reference_prices()
			_market._prices_prepared=true
		if MARKET.HIGH_GRADE_MULTIPLIERS.has(grade):
			var hero: Dictionary=_market._grade_price_reference(-1,MARKET.HERO_GRADE)
			var anchor:=clampi(ceili(float(hero.unit)),MARKET.MIN_SALE_AMOUNT,floori(MARKET.MAX_SALE_AMOUNT/100.0))
			ref={"unit":float(anchor*int(MARKET.HIGH_GRADE_MULTIPLIERS[grade])),"basis":"hero_multiplier"}
		else:ref=_market._grade_price_reference(-1,grade)
	if bless==MARKET.BLESSED_CODE and _market._blessed_ids.has(id):
		ref={"unit":float(MARKET.BLESSED_UNIT_PRICE),"basis":MARKET.BLESSED_BASIS}
	var cap:=1 if equipment or _market._single_card_offers(id) else maxi(1,int(raw.get("MaxStackAmount",1)))
	var lot:=MARKET.local_lot(cap,float(ref.unit))
	return {"unit":unit_for(float(ref.unit),lot),"basis":ref.basis,"lot":lot,"reference":float(ref.unit)}

## Empty means this class still takes the original adena path. A refused
## diamond quote is never a reason to try a second, less protective sale.
func quote(world: Node, row: Dictionary, quantity: int, listing: bool=false) -> Dictionary:
	var name:=str(row.name)
	var uid:=str(row.instance_id)
	if name in ["아데나",WALLET]:return {}
	# User decision "퀘스트 아이템은 아데나로": quest gear, held or worn before, is
	# bought at its original BuyList adena price only.
	if HELD.is_gear(world,name,uid) or HELD.from_quest(world,uid):return {}
	var shop: Object=world.source_shop
	var owned: Dictionary=shop._owned_class(name,uid)
	var record: Dictionary=owned.get("record",{})
	if record.is_empty() and uid.is_empty():
		record=DROP.bless_stack_record(name,func(base: String)->Dictionary:return world._find_catalog_item_record(base))
	var id:=int(row.get("item_class_id",record.get("source_item_class_id",owned.get("class_id",0))))
	if id<=0:return {}
	# The whole bag is asked at once: the record's own copy of ItemClass.GradeID
	# spares a definition read for every ordinary item.
	if listing and record.has("source_grade_id") and not eligible(int(record.source_grade_id)):return {}
	var raw: Dictionary=SOURCE.row("ItemClass",id)
	if not eligible(int(raw.get("GradeID",0))):return {}
	if raw.get("TestItem")!=false or RETIRED.item(id):return fail("판매 대상이 아닙니다")
	if not listing:
		var ready: Dictionary=shop._ready_for_action()
		if not ready.ok:return ready
	if world._item_locked(name) or world._item_locked(name,uid):return fail("잠긴 아이템은 판매할 수 없습니다")
	if world.equipped_ammo==name:return fail("장착 중인 탄약입니다")
	for slot: Variant in world.equipped_items.values():
		if slot is Dictionary and (not uid.is_empty() and str(slot.get("instance_id",""))==uid or uid.is_empty() and str(slot.get("name",""))==name):
			return fail("장착 중인 장비는 판매할 수 없습니다")
	var held: Dictionary={}
	var entry: Dictionary=world.item_instances.get(uid,{})
	var maximum:=int(world.inventory.get(name,0))
	var kind: String="stack"
	if name.begins_with(HELD.PREFIX):
		held=HELD.quote(world,name,uid,quantity,false)
		if not held.ok:return held
		record=held.record
		kind="held"
		maximum=mini(maximum,int(held.maximum))
	elif not uid.is_empty():
		if entry.get("name")!=name:return fail("판매할 물품이 바뀌었습니다")
		if entry.has(STACK.RECEIPT):
			kind="receipt"
			var proof: Dictionary=STACK.proof(world,uid)
			if proof.is_empty() or entry.has(STACK.TOKEN_RANK):return fail("원본 물품의 보유 증명을 확인할 수 없습니다")
			maximum=mini(maximum,int(proof.remaining))
		else:
			if not DROP.equipment(record):return fail("판매할 실물 장비를 확인할 수 없습니다")
			kind="instance"
			maximum=mini(maximum,1)
	else:
		if DROP.equipment(record):return fail("판매할 장비를 개별 선택하세요")
		var ids: Array[String]=[]
		for key: String in world.item_instances:
			if world.item_instances[key].get("name")==name:ids.append(key)
		if not ids.is_empty():maximum=STACK.warehouse_legacy_quantity(world,name,maximum,world.item_instances,ids,false)
	if int(record.get("source_item_class_id",owned.get("class_id",0)))!=id or record.is_empty():return fail("원본 물품 번호가 다릅니다")
	var deadline:=DROP.deadline_problem(record,int(world.ui_preferences.get("patch523_source_clock_offset_minutes",540)))
	if not deadline.is_empty():return fail(deadline)
	if quantity<1 or quantity>maximum:return fail("판매할 수량이 부족합니다")
	var bless:=int(record.get("source_bless_raw",1))
	var price:=buyback_reference(world,raw,bless,DROP.equipment(record))
	var unit:=int(price.get("unit",0))
	if unit<=0:return fail("거래소 기준가의 90%가 1 다이아 미만이거나 가격 정보가 없습니다")
	var total:=payment(unit,quantity,0 if listing else int(world.inventory.get(WALLET,0)))
	if total<=0:return fail("다이아 보유 한도 초과")
	return {"ok":true,"name":name,"id":id,"uid":uid,"revision":world.ownership_revision,"quantity":quantity,"kind":kind,
		"unit":unit,"payment":total,"maximum":maximum,"bless":bless,"level":int(entry.get("level",0)),
		"grade":int(raw.GradeID),"held":held,"basis":price.basis,"display":str(record.get("source_display_name",name))}

## What the seller agreed to: the item and what it pays. Drinking a potion or
## picking something up changes neither, so the bag's revision is not compared.
## Fewer of the item than shown is another sale: the same answer never pays twice.
const TERMS: Array[String]=["name","id","uid","kind","quantity","unit","payment","bless","level","grade"]
static func same_terms(live: Dictionary, shown: Dictionary) -> bool:
	return int(live.get("maximum",0))>=int(shown.get("maximum",0)) and TERMS.all(func(key: String) -> bool:return live.get(key)==shown.get(key))

func execute(world: Node, row: Dictionary, shown: Dictionary) -> Dictionary:
	var shop: Object=world.source_shop
	var count:=int(shown.get("quantity",0))
	var q:=quote(world,row,count)
	if not q.get("ok",false) or not same_terms(q,shown):return fail(str(q.get("reason","판매 조건이 변경되었습니다. 다시 선택하세요")))
	var started: Dictionary=shop._start()
	if not started.ok:return started
	var inventory: Dictionary
	var instances: Dictionary
	var extra: Dictionary={}
	if q.kind in ["held","receipt"]:
		var stage: Dictionary=HELD.stage(world,q.held,count) if q.kind=="held" else shop.native_debit(q.name,count,q.uid)
		if not stage.ok:
			shop._busy=false
			return fail(str(stage.get("reason","원본 물품 차감 실패")))
		inventory=stage.overrides.inventory
		instances=stage.overrides.item_instances
		var key: String="quest_state" if q.kind=="held" else "consumable_state"
		extra[key]=stage.overrides[key]
	else:
		inventory=world.inventory.duplicate()
		instances=world.item_instances.duplicate()
		if q.kind=="instance":instances.erase(q.uid)
		inventory[q.name]=int(inventory[q.name])-count
		if inventory[q.name]==0:inventory.erase(q.name)
	inventory[WALLET]=int(inventory.get(WALLET,0))+int(q.payment)
	var result: Dictionary=shop._commit(shop.export_state(),inventory,int(world.gold),instances,int(world.next_item_instance_id),extra,true)
	if not result.ok:return result
	result.merge({"name":q.name,"quantity":count,"unit":q.unit,"payment":q.payment,"currency":WALLET,"reason":"판매 완료 · %d 다이아"%q.payment})
	return result
