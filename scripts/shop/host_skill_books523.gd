extends RefCounted
## The host-priced skill books at the skill merchant: a book of a skill that
## the original merchant does not teach is a row of the original merchant
## window instead of a button of the self-made skill window.
## - "스킬 교본 · <name> (<class>)" (reference_profiles523, 1000 + 450 x level;
##   사용자 결정 2026-12-22);
## - the fixed-price books of the skill catalog, "마법서 (…)", "기술서 (…)" …
##   (the same route, extended by the coordinating session on 2026-12-22).
## Price, class / level / prerequisite rules and learning stay with
## skill_catalog (reason / learn). A skill with an original merchant book is
## sold only as that book.
const Original=preload("res://scripts/shop/source523_skill_books.gd")
const OwnershipMark=preload("res://scripts/loot/ownership_mark.gd")
const MERCHANT_ID: int=10 # source523_skill_books.SKILL_MERCHANT_ID
const PREFIX: String="스킬 교본 · "

static func is_book(record: Dictionary) -> bool:
	return record.get("book_name") is String and not str(record.book_name).is_empty() and (record.get("book_cost") is int or record.get("book_cost") is float) \
		and not record.get("reference_original_book523",false) and not record.get("source_bag_book",false) and not record.get("runtime_blocked",false)

## The row's name: a 교본 leaves out the class the list is filtered by.
static func title(record: Dictionary) -> String:
	return PREFIX+str(record.name) if str(record.book_name).begins_with(PREFIX) else str(record.book_name)

## One row per book the current class can learn, by level, then name. A
## learned skill or an unmet condition stays listed with its reason.
static func offers(world: Object) -> Array[Dictionary]:
	var rows: Array[Dictionary]=[]
	var service: Variant=world.get("original_skills")
	if not is_instance_valid(service):return rows
	var catalog: Object=service.catalog
	var original: Dictionary=Original.original_book_skill_ids()
	for record: Dictionary in catalog.records:
		if not is_book(record) or original.has(str(record.id)) or not catalog.permitted(record) or not catalog.original_chain_bound(record):continue
		var refusal: String=reason(world,record)
		rows.append({"id":0,"class_id":0,"host_skill_id":str(record.id),"book_name":str(record.book_name),"name":title(record),"bless":1,"bundle":1,"price":int(record.book_cost),"currency":"",
			"owned_count":int(world.inventory.get(str(record.book_name),0)),"equipment":false,"ok":refusal.is_empty(),"reason":refusal,"level":catalog.minimum_level_for(record)})
	rows.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:return a.level<b.level or (a.level==b.level and a.name<b.name))
	return rows

## Why this book cannot be bought now ("" when it can).
static func reason(world: Object, record: Dictionary) -> String:
	if not is_book(record) or Original.original_book_skill_ids().has(str(record.id)):return "구매할 수 없는 상품입니다"
	var blocked: String=world.original_skills.catalog.reason(record,true)
	if not blocked.is_empty():return blocked
	return "아데나 부족 · %d 필요" % int(record.book_cost) if int(world.gold)<int(record.book_cost) else ""

static func buy(world: Object, skill_id: String) -> Dictionary:
	var catalog: Object=world.original_skills.catalog
	var record: Dictionary=catalog.record_for(skill_id)
	var refusal: String=reason(world,record)
	if not refusal.is_empty():return {"ok":false,"reason":refusal}
	# skill_catalog.buy_book's debit, with the 아데나 and the book returned on a
	# failed save for every book (there only a 교본 is rolled back). It is done
	# here because that file is part of the phone's skill bake key.
	var book: String=str(record.book_name)
	var price: int=int(record.book_cost)
	var held: int=int(world.inventory.get(book,0))
	world.gold-=price
	world.inventory[book]=held+1
	OwnershipMark.touch(world)
	if world._save_game(true)!=OK:
		world.gold+=price
		if held>0:world.inventory[book]=held
		else:world.inventory.erase(book)
		OwnershipMark.touch(world)
		world._update_hud()
		return {"ok":false,"reason":"스킬북 구매 저장 실패 · 아데나 복구"}
	world._update_hud()
	return {"ok":true,"reason":preload("res://scripts/ui/use_refusal_text.gd").original(preload("res://scripts/ui/use_refusal_text.gd").PURCHASED),"skill_id":skill_id,"name":str(record.book_name)}

## Using such a book in the bag learns its skill (it had no use there
## before). An original item keeps its own owner, whatever its name. A book
## bought before its skill had an original one still teaches it.
static func try_use(world: Object, item_name: String) -> bool:
	if int(world.inventory.get(item_name,0))<1 or not world._find_catalog_item_record(item_name).is_empty():return false
	for record: Dictionary in world.original_skills.catalog.records:
		if is_book(record) and str(record.book_name)==item_name:
			world.original_skills.catalog.learn(str(record.id))
			return true
	return false
