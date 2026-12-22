extends RefCounted
## 스킬 교본 at the skill merchant (사용자 결정 2026-12-22): the TWILIGHT book
## of a skill that no original 523 skill book teaches
## (reference_profiles523: "스킬 교본 · <name> (<class>)", 1000 + 450 x level
## 아데나) is a row of the original merchant window instead of a button of the
## self-made skill window. Price, class / level / prerequisite rules, payment
## and saving stay with skill_catalog (reason / buy_book / learn).
## Only the 교본 are listed: the fixed-price "마법서 (…)" host books and every
## original book keep their own route.
const MERCHANT_ID: int=10 # source523_skill_books.SKILL_MERCHANT_ID
const PREFIX: String="스킬 교본 · "

static func is_book(record: Dictionary) -> bool:
	return str(record.get("book_name","")).begins_with(PREFIX) and (record.get("book_cost") is int or record.get("book_cost") is float) \
		and not record.get("reference_original_book523",false) and not record.get("source_bag_book",false) and not record.get("runtime_blocked",false)

## One row per 교본 the current class can learn, by level, then name. A
## learned skill or an unmet condition stays listed with its reason.
static func offers(world: Object) -> Array[Dictionary]:
	var rows: Array[Dictionary]=[]
	var service: Variant=world.get("original_skills")
	if not is_instance_valid(service):return rows
	var catalog: Object=service.catalog
	for record: Dictionary in catalog.records:
		if not is_book(record) or not catalog.permitted(record) or not catalog.original_chain_bound(record):continue
		var refusal: String=reason(world,record)
		rows.append({"id":0,"class_id":0,"host_skill_id":str(record.id),"book_name":str(record.book_name),"name":PREFIX+str(record.name),"bless":1,"bundle":1,"price":int(record.book_cost),"currency":"",
			"owned_count":int(world.inventory.get(str(record.book_name),0)),"equipment":false,"ok":refusal.is_empty(),"reason":refusal,"level":catalog.minimum_level_for(record)})
	rows.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:return a.level<b.level or (a.level==b.level and a.name<b.name))
	return rows

## Why this book cannot be bought now ("" when it can).
static func reason(world: Object, record: Dictionary) -> String:
	if not is_book(record):return "구매할 수 없는 상품입니다"
	var blocked: String=world.original_skills.catalog.reason(record,true)
	if not blocked.is_empty():return blocked
	return "아데나 부족 · %d 필요" % int(record.book_cost) if int(world.gold)<int(record.book_cost) else ""

static func buy(world: Object, skill_id: String) -> Dictionary:
	var catalog: Object=world.original_skills.catalog
	var record: Dictionary=catalog.record_for(skill_id)
	var refusal: String=reason(world,record)
	if not refusal.is_empty():return {"ok":false,"reason":refusal}
	if not catalog.buy_book(skill_id):return {"ok":false,"reason":"교본 구매 저장 실패 · 아데나 복구"}
	return {"ok":true,"reason":"구매 완료 · 가방에 넣었습니다","skill_id":skill_id,"name":str(record.book_name)}

## Using a 교본 in the bag learns its skill (it had no use there before).
static func try_use(world: Object, item_name: String) -> bool:
	if not item_name.begins_with(PREFIX):return false
	for record: Dictionary in world.original_skills.catalog.records:
		if is_book(record) and str(record.book_name)==item_name:
			world.original_skills.catalog.learn(str(record.id))
			return true
	return false
