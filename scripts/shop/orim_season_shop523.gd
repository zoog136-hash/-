extends RefCounted
## 오림의 흔적 시즌 상점: the offers of MarketDisplayCategoryGroupType 12 "Orim"
## (its tabs 172 일반 and 162 카드, paid with Currency 2022 = ItemClass 226862
## 오림의 증표) over the present shop runtime (source523_shop_runtime): the same
## quote, payment, delivery, purchase history and single save.
## - Prices, currency, goods and counts are the original rows. An offer whose
##   item the game does not use (the '(이벤트)' items) is not sold.
## - The rows are closed for the ordinary shop (OnSale false, period, tabs not
##   on the BM shop); that shop's own refusals stay as they are.
## - TWILIGHT rule (user decision 2026-12-25): the original season runs once,
##   StartDateTimeID 185538 to EndDataTimeID 185548 = 21 days from 2026-09-09
##   05:00, Korea time as every DateTimes_Korean row is read here. Here the same
##   span repeats and every count starts again with it.
## - The season never goes back: the highest of the clock's, the last trade's
##   (clock_highwater) and the saved one (SAVE_KEY). Only a purchase saves it.
## - 증표 dropped by a kill lie in the bag under the dungeon's own name; they
##   are counted here and join the original stack in the save of the purchase.
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const Runtime=preload("res://scripts/shop/source523_shop_runtime.gd")
const Stage=preload("res://scripts/loot/patch523_stage_view.gd")
const Supply=preload("res://scripts/loot/patch523_item_inventory.gd")
const GROUP: int=12
const DROP: String="TWILIGHT · 오림의 증표"
## Optional, inside the shop's own save entry: the season of the last purchase.
const SAVE_KEY: String="orim_season"
## MarketPurchaseRestriction: a count (3) for good (DurationUnitId 111).
const COUNT_TYPE: int=3
const LIFETIME: int=111
## The most of one offer the shop runtime puts into one order.
const ORDER_MAX: int=1000
## UITextData_Korean.
const TEXT_LIMIT: int=13741 # 구매 가능 수량을 초과했습니다.
const TEXT_SHORT: int=10992 # 보유 수량이 부족합니다.
const TEXT_BAG: int=30 # 소지품 무게를 초과하거나 공간이 없습니다.
const TEXT_NONE: int=57682 # 이용할 수 있는 시즌 상점이 없습니다.

var world: Object
var runtime: RefCounted
var _tabs: Array=[]
var _by_id: Dictionary={}
var _start: int=-1
var _length: int=0
var _tabs_of: int=0
var _names: Dictionary={}

func _init(owner: Object) -> void:
	world=owner
	runtime=owner.get("source_shop") if owner!=null else null

static func text(id: int) -> String:
	return str(DEF.row("UITextData_Korean",id).get("Description","")).strip_edges()

## --- Offers -------------------------------------------------------------------

## Tabs with goods in them, in DisplayOrder: [{id, name, currency, offers}].
## Empty without the original rows.
func tabs() -> Array:
	var catalog: Object=runtime.get("catalog") if runtime!=null else null
	if catalog==null or not catalog.available():return []
	if _tabs_of==catalog.get_instance_id():return _tabs
	_tabs_of=catalog.get_instance_id()
	_tabs=[]
	_by_id={}
	var group: Dictionary=DEF.row("MarketDisplayCategoryGroupType",GROUP)
	_start=runtime._date(DEF.row("DateTimes_Korean",int(group.get("StartDateTimeID",0))))
	_length=runtime._date(DEF.row("DateTimes_Korean",int(group.get("EndDataTimeID",0))))-_start
	if group.get("IsCategoryEnable")!=true or _start<0 or _length<=0:return _tabs
	for link: Dictionary in DEF.rows("MarketDisplayCategoryGroupEntity"):
		if int(link.get("CategoryGroupType",0))!=GROUP:continue
		var row: Dictionary=DEF.row("MarketDisplayCategoryType",int(link.MarketDisplayCategoryType))
		var tab: Dictionary={"id":int(link.MarketDisplayCategoryType),"order":int(row.get("DisplayOrder",0)),
			"name":catalog.label(int(row.get("DescID",0))),"currency":int(link.DisplayCurrencyId),"offers":[]}
		var shown: Array=catalog.rows("MarketDisplay").filter(func(display: Dictionary) -> bool:return int(display.DisplayCategoryTypeID)==tab.id)
		shown.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:return [int(a.DisplayIndex),int(a.ID)]<[int(b.DisplayIndex),int(b.ID)])
		for display: Dictionary in shown:
			var offer: Dictionary=_offer(catalog,int(display.PurchaseID),tab.currency)
			if offer.is_empty() or _by_id.has(offer.id):continue
			tab.offers.append(offer)
			_by_id[offer.id]=offer
		if not tab.offers.is_empty():_tabs.append(tab)
	_tabs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:return a.order<b.order)
	return _tabs

## {} for an offer that is not sold: a retired item, or a row this reads not.
func _offer(catalog: Object, id: int, currency: int) -> Dictionary:
	var row: Dictionary=catalog.market_offer(id)
	if row.is_empty() or catalog.market_offer_retired(id) or row.products.size()!=1 or not row.bonuses.is_empty():return {}
	var price: Dictionary=catalog.payment_quote(id,1)
	if not price.get("ok",false) or int(price.unit_id)!=201 or int(price.class_id)!=currency or int(price.total)<1:return {}
	var product: Dictionary=row.products[0].product.definition
	if int(product.get("UnitID",0))!=4:return {}
	var limit: int=-1
	for rule: Dictionary in row.restrictions:
		if int(rule.MarketRestrictionTypeId)!=COUNT_TYPE or int(rule.ValueUnitId)!=1 or int(rule.DurationUnitId)!=LIFETIME or int(rule.DurationValue)!=1:return {}
		limit=int(rule.Value) if limit<0 else mini(limit,int(rule.Value))
	return {"id":id,"title":str(row.name),"asset":int(row.purchase.get("AssetID",0)),"item":int(product.ClassID),"amount":int(product.Amount),"price":int(price.total),"currency":currency,"limit":limit}

func offer(id: int) -> Dictionary:
	tabs()
	return _by_id.get(id,{})

## --- Season -------------------------------------------------------------------

## 1 for the original season, one more every `_length` seconds.
func season_at(unix: int) -> int:
	return maxi(0,floori(float(unix+Runtime.DEFAULT_CALENDAR_OFFSET_MINUTES*60-_start)/float(_length)))+1

func season() -> int:
	if tabs().is_empty():return 1
	var traded: int=season_at(int(runtime.state.clock_highwater))
	var saved: Variant=runtime.state.get(SAVE_KEY)
	# A purchase saves both: a larger number than its own time gives is damaged.
	var kept: int=int(saved) if Runtime.integer(saved) and int(saved)<=traded else 1
	return maxi(season_at(runtime._now()),maxi(traded,kept))

func _season_start(number: int) -> int:
	return _start+(number-1)*_length-Runtime.DEFAULT_CALENDAR_OFFSET_MINUTES*60

## Korea time of the next refill.
func refill() -> Dictionary:
	return Time.get_datetime_dict_from_unix_time(_start+season()*_length)

## Units of the offer bought in this season, from the shop's purchase history
## (compact_history joins only rows older than 40 days, longer than a season).
func bought(id: int) -> int:
	if tabs().is_empty():return 0
	var since: int=_season_start(season()) if season()>1 else 0
	var count: int=0
	for row: Dictionary in runtime.state.purchases.get(str(id),[]):
		if int(row.at)>=since:count+=int(row.quantity)
	return count

## How many more may be bought in this season; -1: no limit.
func left(id: int) -> int:
	var found: Dictionary=offer(id)
	return 0 if found.is_empty() else -1 if int(found.limit)<0 else maxi(0,int(found.limit)-bought(id))

## --- Money --------------------------------------------------------------------

func _token_item(currency: int) -> int:
	for row: Dictionary in DEF.rows("CurrencyUnitClass"):
		if int(row.get("CurrencyID",0))==currency and int(row.get("UnitID",0))==4:return int(row.ClassID)
	return 0

## The unlocked dropped 증표 still under the dungeon's own name.
func _dropped() -> int:
	return int(world.inventory.get(DROP,0)) if Runtime.integer(world.inventory.get(DROP,0)) and not world._item_locked(DROP) else 0

func held() -> int:
	if tabs().is_empty():return 0
	return int(world.inventory.get(_bag_name(_token_item(int(_tabs[0].currency))),0))+_dropped()

## The bag name an ItemClass is held under ("오림의 증표 · 원본#226862"; a coin's
## wallet).
func _bag_name(item: int) -> String:
	if not _names.has(item):
		var wallet: String=Supply.coin_wallet(item)
		_names[item]=wallet if not wallet.is_empty() else str(runtime._native_supply_binding(item,1).get("name",""))
	return _names[item]

## Runs `call` with the dropped 증표 on the original stack. Only a purchase
## that was saved keeps the bag it left; otherwise the bag is the one before.
func _joined(call: Callable, currency: int) -> Dictionary:
	var dropped: int=_dropped()
	if dropped<1:return call.call()
	var item: int=_token_item(currency)
	var bag: Dictionary=world.inventory
	var instances: Dictionary=world.item_instances
	var staged: Dictionary=Stage.stage_one(world,bag.duplicate(true),instances.duplicate(false),int(world.gold),item,dropped,1,{"kind":"orim523_reward","item_class_id":item},true)
	if not staged.get("ok",false):return call.call()
	staged.overrides.inventory.erase(DROP)
	world.inventory=staged.overrides.inventory
	world.item_instances=staged.overrides.item_instances
	var result: Dictionary=call.call()
	if result.get("saved")!=true:
		world.inventory=bag
		world.item_instances=instances
	return result

## --- Trade --------------------------------------------------------------------

func quote(id: int, quantity: int=1) -> Dictionary:
	var found: Dictionary=offer(id)
	if found.is_empty():return Runtime.fail(text(TEXT_NONE))
	return _joined(_quote.bind(found,quantity,false),int(found.currency))

func _quote(found: Dictionary, quantity: int, internal: bool) -> Dictionary:
	var ready: Dictionary=runtime._ready_for_action(internal)
	if not ready.ok:return ready
	var id: int=int(found.id)
	var room: int=left(id)
	if quantity<1 or quantity>ORDER_MAX or (room>=0 and quantity>room):return Runtime.fail(text(TEXT_LIMIT))
	var price: Dictionary=runtime.catalog.payment_quote(id,quantity)
	if not price.get("ok",false):return Runtime.fail(str(price.get("reason","")))
	var payment: Dictionary=runtime._token(int(price.unit_id),int(price.class_id),int(price.total))
	var debit: Dictionary=runtime._resolve(payment,false,world.inventory,int(world.gold))
	if not debit.ok:return Runtime.fail(text(TEXT_SHORT)) if str(debit.reason)=="구매 재화가 부족합니다" else debit
	if world._item_locked(str(debit.binding.name),""):return Runtime.fail("잠긴 결제 재료입니다")
	# The original stack holds MaxStackAmount; the supply would begin another.
	if int(world.inventory.get(_bag_name(int(found.item)),0))+int(found.amount)*quantity>int(DEF.row("ItemClass",int(found.item)).get("MaxStackAmount",0)):return Runtime.fail(text(TEXT_BAG))
	var goods: Dictionary={"ok":true}
	if Supply.coin_wallet(int(found.item)).is_empty():goods=runtime._products(runtime.catalog.market_offer(id),quantity)
	else:
		# A coin goes to its wallet through the same original-item supply.
		var token: Dictionary=runtime._token(4,int(found.item),int(found.amount)*quantity)
		token.merge({"native_supply":true,"bless_raw":1})
		goods["goods"]=[token]
	if not goods.ok:return goods
	return {"ok":true,"can_purchase":true,"offer_id":id,"quantity":quantity,"name":found.title,"payment":payment,"payment_binding":debit.binding,"goods":goods.goods}

## Whether the bag takes `quantity` once it is paid: the purchase's own steps,
## nothing kept.
func _fits(found: Dictionary, quantity: int) -> Dictionary:
	var prepared: Dictionary=_quote(found,quantity,false)
	if not prepared.ok:return prepared
	var bag: Dictionary=world.inventory.duplicate(true)
	var instances: Dictionary=runtime._staged_table()
	var binding: Dictionary=prepared.payment_binding
	if binding.get("native_debit")==true:
		var paid: Dictionary=runtime.native_debit(str(binding.name),int(prepared.payment.amount))
		if not paid.get("ok",false):return paid
		bag=paid.overrides.inventory
		instances=paid.overrides.item_instances
	return runtime._grant(prepared.goods,bag,int(world.gold),instances,int(world.next_item_instance_id),true)

## {ok, maximum}: the most one purchase may hold (count, 증표, stack, weight and
## place), or the refusal of a single one.
func maximum(id: int) -> Dictionary:
	var found: Dictionary=offer(id)
	if found.is_empty():return Runtime.fail(text(TEXT_NONE))
	return _joined(_maximum.bind(found),int(found.currency))

func _maximum(found: Dictionary) -> Dictionary:
	var single: Dictionary=_fits(found,1)
	if not single.get("ok",false):return _refusal(single)
	var room: int=left(int(found.id))
	@warning_ignore("integer_division")
	var most: int=mini(ORDER_MAX,held()/int(found.price))
	if room>=0:most=mini(most,room)
	var low: int=1
	var high: int=most+1
	if most>1 and _fits(found,most).get("ok",false):low=most
	while high-low>1:
		@warning_ignore("integer_division")
		var middle: int=(low+high)/2
		if _fits(found,middle).get("ok",false):low=middle
		else:high=middle
	return {"ok":true,"maximum":low}

## The runtime's own words for a full bag or stack as the client says them.
static func _refusal(result: Dictionary) -> Dictionary:
	if result.get("ok",false):return result
	var reason: String=str(result.get("reason",""))
	for word: String in ["무게 한도","가방 공간","스택 수량 한도","보유 범위"]:
		if reason.contains(word):return Runtime.fail(text(TEXT_BAG))
	return result

## One payment, one delivery into the bag, one save; `terms` [payment, goods]
## are what the player agreed to.
func buy(id: int, quantity: int, terms: Array=[]) -> Dictionary:
	var found: Dictionary=offer(id)
	if found.is_empty():return Runtime.fail(text(TEXT_NONE))
	var started: Dictionary=runtime._start()
	if not started.ok:return started
	return _refusal(_joined(_buy.bind(found,quantity,terms),int(found.currency)))

func _buy(found: Dictionary, quantity: int, terms: Array) -> Dictionary:
	var prepared: Dictionary=_quote(found,quantity,true)
	if prepared.ok and not terms.is_empty() and terms!=[prepared.payment,prepared.goods]:prepared=Runtime.fail("구매 조건이 변경되었습니다. 다시 선택하세요")
	if not prepared.ok:
		runtime._busy=false
		return prepared
	# The purchase saves a copy of the shop's state: the season goes with it.
	var before: Dictionary=runtime.state
	runtime.state=before.merged({SAVE_KEY:season()},true)
	var result: Dictionary=runtime._purchase(prepared,"market",str(int(found.id)),Runtime.Delivery.BAG)
	if result.get("ok",false):result["saved"]=true
	else:runtime.state=before
	return result
