extends RefCounted
## Original NPC merchant. Manual purchases use Store_Sale, its product
## rows and Store_Cart. One cart settles in a single payment.
## Older packs lacking those four records retain the keypad path.
## Store_Inventory keeps the user-selected Inventory_Slot_Set for buyback.
const RETIRED_ITEMS = preload("res://scripts/loot/retired_runtime_items523.gd")
const BAG_WALLETS: Array[String] = preload("res://scripts/ui/lineage_inventory_ui.gd").WALLET_ONLY
const Order=preload("res://scripts/ui/original_ui/source_store_order.gd")
const ItemInfo=preload("res://scripts/ui/original_ui/source_reward_item_info.gd")
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const NativeIcons=preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd")
const Storage=preload("res://scripts/ui/original_ui/source_main_storage_window.gd")
const TownNpcs=preload("res://scripts/npc/source523_town_npcs.gd")
const ShopCatalog=preload("res://scripts/shop/source523_shop_catalog.gd")
const Calculator=preload("res://scripts/ui/original_ui/source_main_calculator.gd")
const Runtime=preload("res://scripts/shop/source523_shop_runtime.gd")
const HostBooks=preload("res://scripts/shop/host_skill_books523.gd")
const SkillImages=preload("res://scripts/ui/source523_skill_buff_images.gd")
const Review=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
const Router=preload("res://scripts/ui/original_ui/source_button_router.gd")
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const Sellable=preload("res://scripts/shop/sellable523.gd")
const SellList=preload("res://scripts/ui/original_ui/source_store_sell.gd")
const SaleBatch=preload("res://scripts/shop/sale_batch523.gd")
const HELD_TRADE=preload("res://scripts/quests/quest_held_trade523.gd")
const HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const Texts=preload("res://scripts/ui/use_refusal_text.gd")
const SOLD=["UITextData_Korean",15511,"아이템 판매에 성공 했습니다."]
const PURCHASED=["UITextData_Korean",52842,"구매에 성공했습니다."]
const ROOT="UI/Store/Store_All.csb"
const PackVersion=preload("res://scripts/ui/original_ui/source_ui_pack_version.gd")
const ROOT_PAGES: Array[String]=["UI/UI_Resource/Atlas_Texture2.png","UI/UI_Resource/Atlas_Texture4.png"]
const BAG="UI/Store/Store_Inventory.csb"
const GOODS="UI/Store/Store_PurchaseAuto.csb"
const ROW="UI/Store/Store_PurchaseAutoList.csb"
const SET="UI/FloatingUi/Inventory_Slot_Set.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const MEMBER_SCOPES={SLOT:[15728,15316,15012,9004,6880]}
const REQUIRED: Array[String]=[ROOT,BAG,GOODS,ROW,SET,SLOT]
## Store_All_Layout in StoreScene (600, 337.5).
const LAYOUT_POSITION=Vector2(600.0,-337.5)
const P_BAG="Store_Inventory/Nd_Inventory/"
const P_GOODS="Store_PurchaseAuto/Nd_PurchaseAuto/"
const SET_SLOTS: Array[String]=["Slot_1","Slot_2","Slot_3","Slot_4"]
## Store_Inventory's SlotSet position in its ScrollView (Storage_Inventory's).
const BAG_ROW_POSITION=Vector2(155.0,-460.0)
const ROW_HEIGHT: float=81.0
const ROW_GAP: float=1.0
const OTHER: Array[String]=["Store_Cart","Store_SaleInventory","Store_Sale","Store_SaleAuto","Store_BtnSet","Store_Sell","Nd_SaleButton","Nd_Max","Nd_SaleButton_2","Nd_Button","Nd_AutoSale","Nd_AutoPurchase","Btn_Repurcharse","Nd_ClanCoin","Nd_SystemMessage","Nd_Tax","Btn_Help","Fx_Activate","Hud_AutoMessage_Dungeon","FullFrameType_A/Fx_Img_BG_Particle","Panel_Spine"]
const TAB_NODES={"all":"Btn_All","equip":"Btn_Equipment","consume":"Btn_Consume","etc":"Btn_Etc"}
signal closed
var _pack: RefCounted
var _tree: RefCounted
var _hud: WeakRef
var _parent: WeakRef
var _npc_id: String=""
## The talking NPC's original EarthObject class (0: none).
var npc_class: int=0
## The talking NPC's shown name ("[잡화상인] 세린").
var npc_name: String=""
var _npc_buyback: bool=false
var last_sale: Dictionary={}
var _diamonds:=preload("res://scripts/exchange/hero_buyback523.gd").new()
var _sale_ticket: int=0
## Sellable.listed answers of equal items; a tap always asks again. Dropped at
## an opening ten minutes later, for items with an end date.
var _sellable: Dictionary={}
var _sellable_since: int=0
var _merchants: Array[int]=[]
var _scene: Node2D
var _tab: String="all"
var _bag: RefCounted=Storage.Scroller.new()
## Bag grid lines are built only as far as the grid has been revealed (the
## first BAG_FIRST_LINES, then more as it scrolls): a full bag no longer builds
## every Inventory_Slot_Set line and icon when the store opens.
const BAG_FIRST_LINES: int=8
var _shown_first: int=-1
var _shown_end: int=-1
var _bag_revision: int=-1
const OPEN_US:=8000
const OPEN_LINES: int=2
## The 전체 tab of a store just opened is still being filled.
var _loading:=false
## {rows, next}: the bag rows whose sale the merchant has still to be asked.
var _opening: Dictionary={}
## Bag lines shown so far while the tab fills (0: no limit).
var _line_cap: int=0
const BAG_ICON_US:=1500
var _icon_frame: int=-1
var _icons_pending:=false
const StoreNames=preload("res://scripts/ui/original_ui/source_store_item_names.gd")
const IconLine=preload("res://scripts/ui/original_ui/source_store_icon_line.gd")
var _preparing: IconLine

func _cancel_icon_line() -> void:
	if _preparing!=null:
		_preparing.cancel()
		_preparing=null

## Built bag lines kept across opens and refreshes: line index ->
## {scene, key, pictures, pending (until painted)}. 523.1380 상점 열기 store.bag_lines 2.0 s (다시
## 열기 0.5 s): every open built each Inventory_Slot_Set line and its four
## icons again. A line whose slots show the same rows (name, physical
## record, amount text, record) and the same sell routing is moved into the
## new window instead; any other line is built as before.
var _line_pool: Dictionary={}
## Lines reused / built by the last stage (work counters).
var line_stats: Dictionary={"reused":0,"built":0,"lookups":0}
var _goods_built: int=0
var _goods_size: Vector2=Vector2.ZERO
var _goods_owned: Dictionary={}

func _general_purchase() -> bool:
	return npc_name.contains("잡화상인")
var _bag_world: WeakRef
var _list: RefCounted=Storage.Scroller.new()
var _goods: Array=[]
var _bag_rows: Array=[]
var _last_out: Dictionary={}
var last_result: Dictionary={}
## The original quantity keypad (Common_Calculator) of a purchase.
var calculator: RefCounted=Calculator.new()
var order:=Order.new()
var sell_list:=SellList.new()
var _manual: bool=false
var _catalog_rows: Array=[]
var _first_general: bool=true
var weight_max:=preload("res://scripts/ui/original_ui/source_store_max.gd").new()
var last_purchase: Dictionary={}

func configure(pack: RefCounted, hud: Node) -> Dictionary:
	for member: String in REQUIRED:
		if not pack.manifest.get("scenes",{}).has(member):return {"ok":false,"handled":false,"code":"source_store_window_member_missing","member":member}
	_pack=pack
	_first_general=true
	_tree=NamedTree.new(pack,MEMBER_SCOPES,true)
	_hud=weakref(hud)
	discard_lines()
	calculator.configure(pack)
	return {"ok":true,"configured":true}

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

## `npc_id` is the talking town NPC (empty: no merchant, no goods).
func open(parent: Node, npc_id: String) -> Dictionary:
	if not is_instance_valid(parent):return _fail("source_store_window_host_unavailable")
	_sale_ticket+=1
	_parent=weakref(parent)
	_npc_id=npc_id
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var npc: Dictionary=TownNpcs.record(hud.get_parent(),npc_id) if hud!=null and not npc_id.is_empty() and hud.get_parent().get("field_map")!=null else {}
	npc_class=int(npc.get("source523_earth_object_class_id",0))
	npc_name=str(npc.get("name",""))
	_npc_buyback="buyback" in npc.get("source523_actions",[])
	# Store_Inventory is authored with Btn_All_On. Its grid fills over the next
	# frames (_open_bag): with 300 kinds the first opening took 160 ms more.
	_tab=""
	_opening={}
	_loading=true
	if Time.get_ticks_msec()-_sellable_since>600000:
		_sellable.clear()
		_sellable_since=Time.get_ticks_msec()
	order.reset()
	sell_list.reset()
	weight_max.reset()
	_bag.y=null
	_list.y=null
	var staged: Dictionary=_stage()
	# An event merchant whose goods are all held back opened as a bare window.
	if staged.get("ok",false) and _goods.is_empty() and not _npc_buyback and hud!=null and hud.has_method("show_message"):hud.call("show_message","판매 중인 상품이 없습니다.")
	return staged

func refresh() -> Dictionary:
	if not is_open():return {"ok":true,"handled":false}
	_bag.keep()
	_list.keep()
	return _stage()

func close() -> void:
	_sale_ticket+=1
	_cancel_icon_line()
	_icons_pending=false
	order.reset()
	sell_list.reset()
	_loading=false
	_line_cap=0
	_opening={}
	_manual=false
	_catalog_rows=[]
	weight_max.reset()
	calculator.close()
	_detach_lines()
	var previous: Node2D=_scene
	_scene=null
	_bag.content=null
	_list.content=null
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

func goods() -> Array:
	return _goods

func bag_rows() -> Array:
	return _bag_rows

func node_keys() -> Dictionary:
	return _last_out

## --- Model ------------------------------------------------------------------

## Every bag stack and physical item (the bag's own identities).
static func rows_of(inventory: Dictionary, instances: Dictionary, world: Node=null) -> Array:
	var by_name: Dictionary={}
	for raw_id: Variant in instances.keys():
		var entry: Variant=instances[raw_id]
		if entry is Dictionary:
			var name: String=str(entry.get("name",""))
			if not by_name.has(name):by_name[name]=[]
			by_name[name].append(str(raw_id))
	var names: Array=inventory.keys()
	names.sort()
	var rows: Array=[]
	for raw_name: Variant in names:
		var name: String=str(raw_name)
		var count: int=int(inventory[raw_name])
		if count<=0 or name=="아데나" or name in BAG_WALLETS:continue
		if world!=null and name.begins_with(HELD_TRADE.PREFIX):
			var grouped: Array[Dictionary]=HELD_TRADE.rows(world,name,by_name.get(name,[]))
			if not grouped.is_empty():
				rows.append_array(grouped)
				continue
		if by_name.has(name):
			var ids: Array=by_name[name]
			ids.sort()
			var receipted: bool=false
			var backed: int=0
			for id: String in ids:
				# A receipted original stack (드랍·상점·상자·테스트 지급 묶음) is one
				# slot holding its remaining count, as in the bag and the warehouse.
				if (instances[id] as Dictionary).has(STACK.RECEIPT):
					receipted=true
					var remaining: int=int(STACK.proof_entry(instances[id],id).get("remaining",0))
					backed+=remaining
					rows.append({"name":name,"count":remaining,"instance_id":id,"native_stack":true})
				else:rows.append({"name":name,"count":1,"instance_id":id,"level":int(instances[id].get("level",0))})
			if world!=null and receipted and count>backed:
				var legacy: int=STACK.warehouse_legacy_quantity(world,name,count,instances,ids,false)
				if legacy>0:rows.append({"name":name,"count":legacy,"instance_id":"","legacy_stack":true})
		else:rows.append({"name":name,"count":count,"instance_id":""})
	return rows

## A goods row's one-unit price: the quote's payment, else the merchant's
## original price (runtime.merchant_price). A quote refused for this buyer
## (e.g. "NPC 구매 재화 부족": no 혈맹 코인 yet at the 혈맹 상인, a level or
## stock limit) still lists the row's real price (user report 2026-12-05
## "혈맹상점에 가격이 안보여": every 혈맹 상인 row showed "-").
## {amount (-1: no price), unit_id, class_id}.
static func listed_price(quote: Dictionary, merchant: Variant) -> Dictionary:
	var payment: Variant=quote.get("payment")
	if quote.get("ok",false) and payment is Dictionary and int(payment.get("amount",-1))>=0:
		return {"amount":int(payment.amount),"unit_id":int(payment.get("unit_id",0)),"class_id":int(payment.get("class_id",0))}
	if merchant is Dictionary and merchant.get("ok",false) and int(merchant.get("amount",-1))>=0:
		return {"amount":int(merchant.amount),"unit_id":int(merchant.get("unit_id",0)),"class_id":int(merchant.get("class_id",0))}
	return {"amount":-1,"unit_id":0,"class_id":0}

## The 혈맹 상인's coin (ItemClass 3631), which Nd_ClanCoin's authored picture is.
const COIN_CLASS: int=3631
const COIN_GROUP=5364
const COIN_PICTURE=5804
const COIN_TEXT=5420

static func _coin(entry: Dictionary) -> bool:
	return str(entry.get("currency",""))==str(Runtime.ITEM_BINDINGS[COIN_CLASS])

func _coin_shop() -> bool:
	return not _catalog_rows.is_empty() and _catalog_rows.all(func(row: Dictionary) -> bool:return _coin(row))

var _coin_sprite: Sprite2D

## Nd_ClanCoin (the coins held) is in the full layout only, as the cart is.
func _mount_coins(parent: Node2D, world: Node) -> Dictionary:
	var paths: Dictionary={}
	var spec: Dictionary={"Nd_ClanCoin":{"visible":true},"Nd_ClanCoin/Text_Money":{"role":"source_text","text":price_text(int(world.inventory.get(Runtime.ITEM_BINDINGS[COIN_CLASS],0)))}}
	var built: Dictionary=NamedTree.new(_pack,{ROOT:[COIN_GROUP]},true).scene_of(ROOT,spec,paths,order.reads())
	if not built.ok:return built
	parent.add_child(built.scene)
	_coin_sprite=built.scene.source_nodes[COIN_PICTURE].get_meta("source_sprite")
	return built

## UITextData_Korean 103.
const SALE_QUESTION: String="판매 하겠습니까?"
## 아데나 (ItemClass 26): the 가 격 column shows its plain number as before.
const ADENA_UNIT: int=4
const ADENA_CLASS: int=26

## The price's currency name: "" for 아데나, else the original Currency
## (unit 201) / ItemClass (unit 4) label, e.g. 혈맹 코인 at the 혈맹 상인.
static func currency_name(catalog: Object, unit: int, class_id: int) -> String:
	if catalog==null or class_id<=0 or (unit==ADENA_UNIT and class_id==ADENA_CLASS):return ""
	var table: String="Currency" if unit==201 else ("ItemClass" if unit==ADENA_UNIT else "")
	if table.is_empty():return ""
	var record: Variant=catalog.call("record",table,class_id)
	if not record is Dictionary or record.is_empty():return ""
	var title: String=str(catalog.call("label",int(record.get("DescID",0))))
	return title if not title.is_empty() else str(record.get("Name",""))

## The 가 격 column text: the amount (만 units from 1만, "16만"), then its
## currency unless 아데나.
static func price_label(amount: int, currency: String) -> String:
	if amount<0:return "-"
	var shown: String=preload("res://scripts/ui/korean_amount.gd").full(amount)
	return shown if currency.is_empty() else shown+" "+currency

static func price_text(value: int) -> String:
	var digits: String=str(absi(value))
	var grouped: String=""
	while digits.length()>3:
		grouped=","+digits.right(3)+grouped
		digits=digits.left(digits.length()-3)
	return ("-" if value<0 else "")+digits+grouped

## Merchants whose original EarthObject is `class_id` (object_links).
static func merchants_for(records: Dictionary, class_id: int) -> Array[int]:
	var out: Array[int]=[]
	if class_id<=0:return out
	for key: Variant in records.keys():
		var row: Variant=records[key]
		if not row is Dictionary:continue
		for obj: Variant in row.get("object_links",[]):
			if obj is Dictionary and int(obj.get("earth_object_id",-1))==class_id and not out.has(int(key)):out.append(int(key))
	out.sort()
	return out

## The merchants' goods in MerchantGoods order of DisplayPriority, ID.
func _merchant_goods(world: Object) -> Array:
	var runtime: Object=world.get("source_shop")
	var catalog: RefCounted=ShopCatalog.session()
	if runtime==null or catalog==null or not catalog.available():return []
	runtime.call("bind_source",catalog)
	_merchants=merchants_for(runtime.npc_definitions.records,npc_class)
	var wanted: Dictionary={}
	for merchant: int in _merchants:
		for id: Variant in runtime.npc_definitions.records.get(str(merchant),{}).get("goods_ids",[]):wanted[int(id)]=true
	var general:=_general_purchase()
	var shelf: Dictionary={}
	var rows: Array=[]
	var ids: Array[int]=[]
	# Only the NPC's own goods rows, by ID (the whole MerchantGoods table was
	# decoded on every store open). The sort below fixes the shown order.
	for id: int in wanted:
		var row: Dictionary=catalog.record("MerchantGoods",id)
		if row.is_empty() or int(row.get("ID",-1))!=id or int(row.get("DialogActionTypeID",0))!=1:continue
		var class_id: int=int(row.get("ItemClassID",0))
		if RETIRED_ITEMS.item(class_id):continue
		var item: Dictionary=catalog.record("ItemClass",class_id)
		if not runtime.merchant_class_problem(row, item).is_empty(): continue
		var title: String=catalog.label(int(item.get("DescID",0)))
		if general:shelf[id]={"goods":row,"item":item}
		ids.append(id)
		var entry: Dictionary={"id":int(row.ID),"class_id":class_id,"name":title if not title.is_empty() else str(item.get("Name","아이템 #%d" % class_id)),
			"bless":int(row.get("ItemBlessCodeID",1)),"priority":int(row.get("DisplayPriority",0)),"bundle":int(row.get("Amount",0))}
		if row.get("ItemBlessCodeID")==1 and row.get("Enchant")==0 and runtime.legacy_restoration_keys.has(class_id):
			entry["restoration"]=true
		rows.append(entry)
	var quotes: Dictionary=runtime.call("merchant_listing",ids,true,shelf) if general else runtime.call("merchant_listing",ids)
	for entry: Dictionary in rows:
		var quote: Dictionary=quotes[entry.id]
		var price: Dictionary=listed_price(quote,runtime.call("merchant_price",entry.id) if not quote.ok else null)
		entry["price"]=int(price.amount)
		entry["currency"]=currency_name(catalog,int(price.unit_id),int(price.class_id))
		# The quote resolves the actual inventory key, including bless variants.
		if quote.has("owned_count"):entry["owned_count"]=quote.owned_count
		elif not general and entry.get("restoration",false):entry["owned_count"]=runtime.restoration_stock_count(int(entry.class_id),world.inventory)
		entry["equipment"]=quote.get("physical_equipment",false)
		entry["ok"]=quote.ok
		entry["reason"]=str(quote.get("reason",""))
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.priority<b.priority or (a.priority==b.priority and a.id<b.id))
	# The host-priced skill books follow the merchant's original goods.
	if _merchants.has(HostBooks.MERCHANT_ID):rows.append_array(HostBooks.offers(world))
	return rows

const Batch = preload("res://scripts/shop/source523_catalog_batch.gd")
const DropRows = preload("res://scripts/loot/patch523_monster_drops.gd")

func _prime_rows(world: Object, rows: Array, first: int, end: int, classifying: bool = false) -> void:
	var names: Dictionary = {}
	var instances: Dictionary = world.get("item_instances")
	for i: int in range(first,mini(rows.size(),end)):
		if not classifying:
			var line := floori(float(i)/SET_SLOTS.size())
			if line >= _shown_first and line < _shown_end: continue
		var row: Dictionary = rows[i]
		if classifying and row.has("tab_hint"): continue
		var id: String = str(row.get("instance_id",""))
		if not id.is_empty():
			var held: Variant = instances.get(id)
			if held is Dictionary and held.get("record") is Dictionary: continue
		var name: String = str(row.name)
		if name.begins_with(HELD_TRADE.PREFIX): continue
		names[name] = true
		for suffix: String in DropRows.BLESS_STACK_SUFFIXES:
			if name.ends_with(suffix): names[name.trim_suffix(suffix)] = true
	Batch.prime(world,names)

func _record(world: Object, row: Dictionary) -> Dictionary:
	var id: String=str(row.get("instance_id",""))
	if not id.is_empty():
		var instances: Variant=world.get("item_instances")
		var held: Variant=instances.get(id) if instances is Dictionary else null
		# The original grid already uses the physical record in preference
		# to a name match. Avoid resolving the name and then discarding it.
		if held is Dictionary and held.get("record") is Dictionary:return held.record
	var name: String=str(row.get("name",""))
	var record: Dictionary=world.call("_find_catalog_item_record",name)
	# A blessed/cursed stack is not a catalog row; its picture is its base row's.
	if record.is_empty():record=DropRows.bless_stack_record(name,func(base: String) -> Dictionary: return world.call("_find_catalog_item_record",base))
	return record

func _slot_text(world: Node) -> String:
	return Storage.slot_text(world,_hud.get_ref(),_bag_rows.size())

func _load_bag_rows(world: Node) -> void:
	_bag_rows=[]
	if _tab.is_empty():return
	var instances: Dictionary=world.get("item_instances")
	var all_rows: Array=rows_of(world.get("inventory"),instances,world)
	var classify: Callable=func(row: Dictionary) -> String:
		if row.has("tab_hint"):return str(row.tab_hint)
		var record: Dictionary=_record(world,row)
		return Storage.kind_of(record,not str(world.call("_enhancement_kind_for_record",record)).is_empty())
	var eligible: Array=all_rows.filter(func(row: Dictionary) -> bool:
		var record: Dictionary=instances.get(str(row.instance_id),{}).get("record",{})
		return not RETIRED_ITEMS.retired_reference(str(row.name)) and not RETIRED_ITEMS.record(record))
	# A buyer lists exactly what it buys: every shown item sells.
	if sells():
		var asked: int=HITCH.now()
		# The answer resolves every row's name: look the unknown ones up together.
		_prime_rows(world,eligible,0,eligible.size(),true)
		eligible=eligible.filter(func(row: Dictionary) -> bool:return _buys(world,row))
		HITCH.detail("store.sellable",asked)
		if eligible.is_empty():_note_nothing_to_sell()
	elif _tab!="all":_prime_rows(world,eligible,0,eligible.size(),true)
	_bag_rows=Storage.filter(eligible,_tab,classify)
	_bag_revision=world.ownership_revision

func _buys(world: Node, row: Dictionary) -> bool:
	return Sellable.listed(world,row,_diamonds,_sellable)

## UIErrorTextData_Korean 5201; the original grid has no empty-list text.
func _note_nothing_to_sell() -> void:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var text: String=str(preload("res://scripts/resources/current523_definition_rows.gd").row("UIErrorTextData_Korean",5201).get("Description",""))
	if hud!=null and hud.has_method("show_message") and not text.is_empty():hud.call("show_message",text)

## --- Stage ------------------------------------------------------------------

func _load_catalog(world: Node) -> void:
	_catalog_rows=_merchant_goods(world)
	_manual=not _catalog_rows.is_empty() and order.available(_pack)

func _stage(filter_only: bool=false) -> Dictionary:
	_cancel_icon_line()
	var parent: Object=_parent.get_ref() if _parent!=null else null
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if parent==null or hud==null:return _fail("source_store_window_host_unavailable")
	var world: Node=hud.get_parent()
	var phase: int=Time.get_ticks_usec()
	if not filter_only:
		if _first_general and _general_purchase() and _pack.has_method("with_required_pages") and _pack.manifest_sha256==PackVersion.EXPECTED_SHA256:
			_first_general=false
			_pack.with_required_pages(ROOT_PAGES,_load_catalog.bind(world))
		else:
			_load_catalog(world)
	_goods=_catalog_rows
	if _manual and order.tab!="all":
		_goods=_catalog_rows.filter(func(row: Dictionary) -> bool:return bool(row.equipment)==(order.tab=="equip"))
	phase=HITCH.detail_next("store.goods",phase)
	# A merchant who only buys has nothing else to show: his bag at once.
	if _loading and _npc_buyback and _catalog_rows.is_empty():
		_loading=false
		_tab="all"
	_load_bag_rows(world)
	phase=HITCH.detail_next("store.bag_rows",phase)
	var spec: Dictionary={}
	for name: String in OTHER:spec[name]={"exclude":true}
	spec["Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	for tab_name: String in TAB_NODES:
		var on: bool=_tab==tab_name or _loading and _tab.is_empty() and tab_name=="all"
		spec[P_BAG+"Tab/"+TAB_NODES[tab_name]+"_On"]={"visible":on}
		spec[P_BAG+"Tab/"+TAB_NODES[tab_name]+"_Off"]={"visible":not on,"activate":Callable(self,"_set_tab").bind(tab_name)}
	spec[P_BAG+"Nd_Number/Label_Count"]={"role":"source_text","text":_slot_text(world)}
	spec[P_BAG+"ScrollView"]={"role":"source_scroll","input":Callable(self,"_bag_input")}
	# The goods list: 구매 목록 with 보유 / 가격 columns over the authored headers.
	if _manual:spec["Store_PurchaseAuto"]={"exclude":true}
	spec[P_GOODS+"Label_Title"]={"role":"source_text","text":"매입" if _npc_buyback and _goods.is_empty() else "상품 리스트"}
	spec[P_GOODS+"Label_Volume"]={"role":"source_text","text":"가 격"}
	spec[P_GOODS+"ListView"]={"input":Callable(self,"_list_input")}
	var out: Dictionary={}
	var built: Dictionary=_tree.scene_of(ROOT,spec,out)
	phase=HITCH.detail_next("store.root_scene",phase)
	if not built.get("ok",false):
		last_result=built
		return built
	var next: Node2D=built.scene
	var pictures: int=0
	var listed: Dictionary={"ok":true}
	if _manual:listed=order.mount(next,self)
	_coin_sprite=null
	if _manual and listed.ok and _coin_shop():listed=_mount_coins(next,world)
	if listed.ok:listed=_fill_goods(hud,world,next,out)
	phase=HITCH.detail_next("store.goods_rows",phase)
	var bag_content: Variant=Storage.new()._scroll_content(next,out,P_BAG+"ScrollView") if listed.get("ok",false) else null
	if listed.get("ok",false) and not bag_content is Node2D:listed=_fail("source_store_window_bag_rows_missing")
	_shown_first=-1
	_shown_end=-1
	line_stats={"reused":0,"built":0,"lookups":0}
	_bag_world=weakref(world)
	var added: Dictionary=listed
	if listed.get("ok",false):
		_bag.bind(bag_content,BAG_ROW_POSITION.y,_bag_line_count())
		added=_ensure_bag_lines()
	phase=HITCH.detail_next("store.bag_lines",phase)
	if not added.get("ok",false):
		next.free()
		last_result=added
		return added
	pictures=int(listed.get("pictures",0))+int(added.get("pictures",0))
	# Lines past the new grid are no longer shown; the rest leave the old
	# window before it is freed.
	for line: Variant in _line_pool.keys():
		if not _tab.is_empty() and int(line)>=_bag_line_count():_drop_line(int(line))
	_detach_lines(next)
	var previous: Node2D=_scene
	next.position=LAYOUT_POSITION
	parent.add_child(next)
	next.z_index=150
	_scene=next
	var switches: Dictionary={}
	if not _goods.is_empty():
		switches=weight_max.mount(_pack,next,Callable(self,"_max_requested"),order.records[ROOT] if _manual else {})
	else:weight_max.reset()
	_last_out=out
	sell_list.scene=null
	_prune_sell_list(world)
	_show_sell_list()
	Storage._input_below_content(next,out,P_BAG+"ScrollView")
	_ensure_goods_rows()
	# Any scroll (drag, wheel, a restored or set position) reveals its rows.
	var tree: SceneTree=next.get_tree()
	if tree!=null and not tree.process_frame.is_connected(_reveal):tree.process_frame.connect(_reveal)
	HITCH.detail_next("store.attach",phase)
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()
	# A snapshot at mount. Each pooled line counts its completed pictures.
	last_result={"ok":true,"handled":true,"member":ROOT,"goods":_goods.size(),"bag_rows":_bag_rows.size(),"pictures":pictures,"tab":_tab,"weight_max":switches,"original_purchase":_manual}
	return last_result

func _fill_goods(hud: Node, world: Object, root: Node2D, out: Dictionary) -> Dictionary:
	var located: Dictionary=NamedTree.locate(order.scene,order.out,Order.P+"ListView") if _manual else NamedTree.locate(root,out,P_GOODS+"ListView")
	var node: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
	var content: Variant=node.get_meta("source_list_content",null) if is_instance_valid(node) and node.has_meta("source_list_content") else null
	if not content is Node2D:return _fail("source_store_window_goods_list_missing")
	_goods_size=NamedTree.list_size(order.out,_pack,Order.LIST,"Nd_Sale/ListView",order.reads()) if _manual else NamedTree.list_size(out,_pack,GOODS,"Nd_PurchaseAuto/ListView")
	_goods_owned={} if _general_purchase() else hud.lineage_inventory_ui.inventory
	_goods_built=0
	_list.content=content
	_list.top=content.position.y
	_list.bottom=minf(_list.top,_goods_size.y-(ROW_HEIGHT+ROW_GAP)*float(_goods.size()))
	if _list.y!=null:content.position.y=clampf(float(_list.y),_list.bottom,_list.top)
	return _ensure_goods_rows()

## Drag on the goods list, then build the rows it reveals.
func _list_input(event: InputEvent) -> void:
	_list.input(event)
	_ensure_goods_rows()

## Goods rows are built down to one row below the visible part of the list
## (a merchant's whole list was built, rows and icons, on every open).
func _ensure_goods_rows() -> Dictionary:
	var content: Variant=_list.content
	if not content is Node2D or not is_instance_valid(content):return {"ok":true,"pictures":0}
	var pitch: float=ROW_HEIGHT+ROW_GAP
	var shown: float=maxf(0.0,_list.top-(content as Node2D).position.y)+_goods_size.y
	var wanted: int=mini(_goods.size(),ceili(shown/pitch)+1)
	var pictures: int=0
	while _goods_built<wanted:
		var index: int=_goods_built
		_goods_built+=1
		var entry: Dictionary=_goods[index]
		var name: String=str(entry.name)
		var row_out: Dictionary={}
		if _manual:
			var added: Dictionary=_add_manual_row(content,index,entry)
			if not added.ok:return added
			pictures+=int(added.pictured)
			continue
		var row_built: Dictionary=_tree.scene_of(ROW,{
			"Panel":{"input":Callable(self,"_list_input")},
			"Panel/Label_Item":{"role":"source_text","text":name},
			"Panel/Text_Amount":_owned_label(entry,int(entry.get("owned_count",_goods_owned.get(name,0)))),
			"Panel/Label_Amount_On":{"role":"source_text","text":price_label(int(entry.price),str(entry.get("currency","")))},
			"Panel/Label_Amount_Off":{"visible":false},
			"Panel/Nd_Slider":{"exclude":true},
			"Panel/Nd_Lock":{"exclude":true},
			"Panel/Btn_Calculator":{"activate":Callable(self,"_buy_requested").bind(index,true)},
			"Panel/Slot/Btn":{"activate":Callable(self,"_buy_requested").bind(index)},
			"Panel/Slot/Sp_IconSample":{"role":"source_asset_slot","visible":false},
			"Panel/Slot/Sp_Select":{"visible":false},
			"Panel/Slot/Text_Amount":{"role":"source_text","text":price_text(int(entry.bundle)),"visible":int(entry.bundle)>1},
		},row_out)
		if not row_built.get("ok",false):return row_built
		for suffix: String in ["Panel/Btn_Calculator","Panel/Slot/Btn"]:forward_drag(row_built.scene,row_out,suffix,Callable(self,"_list_input"))
		# The slot buys by quantity. Its calculator buys by weight.
		_route_slots(row_built.scene)
		_tree.add_row(content,ROW,row_built.scene,index,_goods_size,ROW_GAP)
		if _goods_picture(row_built.scene,row_out,"Panel/Slot/Sp_IconSample",entry):pictures+=1
	return {"ok":true,"pictures":pictures}

func _add_manual_row(content: Node2D, index: int, entry: Dictionary) -> Dictionary:
	var row_out: Dictionary={}
	var scratch: Dictionary=order.reads()
	var coin: bool=_coin(entry)
	var spec: Dictionary={
		"Panel":{"input":Callable(self,"_list_input")},
		"Panel/Label_Item":{"role":"source_text","text":entry.name},
		"Panel/Label_Dsc":{"exclude":true},
		"Panel/Label_Cost":{"role":"source_text","text":price_text(int(entry.price)) if int(entry.price)>=0 and (entry.currency in ["","아데나"] or coin) else price_label(int(entry.price),str(entry.currency))},
		"Panel/Sp_Payment":{"visible":coin or entry.currency=="아데나" or entry.currency==""},
		"Panel/Text_Amount":_owned_label(entry,int(entry.get("owned_count",0))),
		"Panel/Btn_Store_List":{"activate":Callable(self,"_buy_requested").bind(index)},
		"Panel/Btn_Tooltip":{"activate":Callable(self,"_product_info").bind(int(entry.class_id)),"visible":not entry.has("host_skill_id")},
		"Panel/Slot/Btn":{"activate":Callable(self,"_buy_requested").bind(index)},
		"Panel/Slot/Sp_IconSample":{"role":"source_asset_slot","visible":false},
		"Panel/Slot/Sp_Select":{"visible":false},
		"Panel/Slot/Text_Amount":{"role":"source_text","visible":int(entry.bundle)>1,"text":price_text(int(entry.bundle))},
		"Panel/ND_Lock":{"exclude":true},"Panel/FX_Select":{"exclude":true},
	}
	var row: Dictionary=order._tree.scene_of(Order.ROW,spec,row_out,scratch)
	if not row.ok:return row
	for key: String in ["Btn_Store_List","Btn_Tooltip","Slot/Btn"]:
		forward_drag(row.scene,row_out,"Panel/"+key,Callable(self,"_list_input"))
	_route_slots(row.scene)
	order._tree.add_row(content,Order.ROW,row.scene,index,_goods_size,ROW_GAP,scratch)
	if coin and is_instance_valid(_coin_sprite):
		# The row's authored picture is adena; the coin's is Nd_ClanCoin's.
		var payment: Dictionary=NamedTree.locate(row.scene,row_out,"Panel/Sp_Payment")
		var shown: Sprite2D=payment.player.source_nodes[payment.offset].get_meta("source_sprite")
		for property: String in ["texture","region_enabled","region_rect","offset","centered","rotation","scale","position"]:shown.set(property,_coin_sprite.get(property))
	SellList.fit_label(row.scene,row_out,"Panel/Label_Item",str(entry.name))
	return {"ok":true,"pictured":_goods_picture(row.scene,row_out,"Panel/Slot/Sp_IconSample",entry)}

## The owned count shares its place with the slot's bundle count: one of them.
func _owned_label(entry: Dictionary, owned: int) -> Dictionary:
	if _general_purchase() or int(entry.bundle)>1 or owned<=0:return {"visible":false}
	return {"role":"source_text","text":price_text(owned)}

func _product_info(id: int) -> Dictionary:
	if calculator.is_open() or _list.moved>12.0:return {"ok":true,"ignored":true}
	return ItemInfo.toggle(_hud.get_ref(),id)

func _purchase_tab(key: String) -> Dictionary:
	if calculator.is_open() or not _manual or not Order.TABS.has(key):return {"ok":true,"ignored":true}
	order.tab=key
	_list.y=null
	_bag.keep()
	return _stage(true)

func _stage_order(count: int, target: int, limits: Dictionary, id: int) -> Dictionary:
	if not is_open() or not _manual or not limits.has("raw"):
		return _fail("store_order_closed")
	var result: Dictionary=order.stage_order(self,id,count,target,limits)
	if result.ok and weight_max.target!=target:
		weight_max.toggle(target if target>0 else weight_max.target)
	return result

func _order_count(count: int) -> Dictionary:
	if calculator.is_open() or order.pending.is_empty():return {"ok":true,"ignored":true}
	var limits: Dictionary=order.pending.limits
	if weight_max.target!=0:weight_max.toggle(weight_max.target)
	return _stage_order(mini(int(limits.maximum),int(order.pending.count)+count),0,limits,int(order.pending.id))

func _confirm_order() -> Dictionary:
	if not _manual or not is_open() or calculator.is_open() or order.pending.is_empty():
		return {"ok":true,"ignored":true}
	# Detach the entire displayed order before any synchronous callback.
	var lines: Dictionary=order.lines
	order.reset()
	weight_max.reset()
	var hud: Node=_hud.get_ref()
	var world: Object=hud.get_parent()
	return _finish_purchase(hud,world,world.source_shop.buy_merchant_cart(lines),lines)

## Once per frame while open: build the rows a scroll has revealed.
func _reveal() -> void:
	if not is_open():
		var tree: SceneTree=Engine.get_main_loop() as SceneTree
		if tree!=null and tree.process_frame.is_connected(_reveal):tree.process_frame.disconnect(_reveal)
		return
	if _loading:_open_bag()
	elif not _tab.is_empty():
		var owner: Node=_bag_world.get_ref() if _bag_world!=null else null
		if owner!=null and owner.ownership_revision!=_bag_revision and not calculator.is_open():
			_refresh_grid(owner)
		else:_ensure_bag_lines()
		if _icons_pending:_paint_bag_icons()
	_ensure_goods_rows()

## One frame's share of filling the 전체 tab: first the merchant's answers for
## the bag (kept in _sellable), then a few lines of the grid at a time.
func _open_bag() -> void:
	var world: Node=_bag_world.get_ref() if _bag_world!=null else null
	if world==null or calculator.is_open():return
	if not _tab.is_empty() and _line_cap==0:
		_loading=false
		return
	if _tab.is_empty():
		if sells():
			if _opening.is_empty():
				_opening={"rows":rows_of(world.get("inventory"),world.get("item_instances"),world),"next":0}
				# All names in one look-up: a miss walks the whole catalog.
				_prime_rows(world,_opening.rows,0,_opening.rows.size(),true)
			var until: int=Time.get_ticks_usec()+OPEN_US
			while int(_opening.next)<_opening.rows.size():
				var row: Dictionary=_opening.rows[_opening.next]
				_opening.next+=1
				if str(row.instance_id).is_empty() or world.item_instances.has(str(row.instance_id)):_buys(world,row)
				if Time.get_ticks_usec()>=until:return
		_line_cap=OPEN_LINES
		_tab="all"
		_refresh_grid(world)
	elif world.ownership_revision!=_bag_revision:_refresh_grid(world)
	else:
		_line_cap+=OPEN_LINES
		_ensure_bag_lines()
	if _line_cap>=mini(_bag_line_count(),BAG_FIRST_LINES):
		_line_cap=0
		_loading=false
		_opening={}

## Keep the original Store_All and its goods list mounted on tab changes.
## Rebind only the visible bag lines. A touched row is quoted again on sale.
func _refresh_grid(world: Node) -> Dictionary:
	var started: int=HITCH.now()
	_load_bag_rows(world)
	_prune_sell_list(world)
	_show_sell_list()
	started=HITCH.detail_next("store.bag_rows",started)
	var label: Dictionary=NamedTree.locate(_scene,_last_out,P_BAG+"Nd_Number/Label_Count")
	if label.get("ok",false):label.player.set_bound_text(label.offset,_slot_text(world))
	for category: String in TAB_NODES:
		for suffix: String in ["_Off","_On"]:
			var found: Dictionary=NamedTree.locate(_scene,_last_out,P_BAG+"Tab/"+TAB_NODES[category]+suffix)
			if found.get("ok",false):
				var node: Variant=found.player.source_nodes.get(found.offset)
				if node is CanvasItem:node.visible=(category==_tab)==(suffix=="_On")
	_bag.keep()
	for line: int in _line_pool.keys():
		if line>=_bag_line_count():_drop_line(line)
	_bag.content.position.y=_bag.top
	_bag.bind(_bag.content,BAG_ROW_POSITION.y,_bag_line_count())
	_shown_first=-1
	_shown_end=-1
	line_stats={"reused":0,"built":0,"lookups":0}
	var result: Dictionary=_ensure_bag_lines()
	# A visible line with the same key stays mounted in place. Remove only
	# stale offscreen lines, so a later scroll cannot expose old bindings.
	for line: int in _line_pool.keys():
		if line>=_shown_first and line<_shown_end:continue
		var old: Node=_line_pool[line].scene
		if is_instance_valid(old) and old.get_parent()==_bag.content:_bag.content.remove_child(old)
	HITCH.detail("store.bag_lines",started)
	last_result["tab"]=_tab
	last_result["bag_rows"]=_bag_rows.size()
	return result.merged({"handled":true,"tab":_tab})

func _bag_line_count() -> int:
	return ceili(float(_bag_rows.size())/float(SET_SLOTS.size()))

## Drag/wheel on the bag grid, then build the lines it reveals.
func _bag_input(event: InputEvent) -> void:
	_bag.input(event)
	_ensure_bag_lines()

## Build only the viewport, including a partial line at either edge. A
## restored/deep scroll must not build every line above it.
func _ensure_bag_lines() -> Dictionary:
	if _tab.is_empty():return {"ok":true,"pictures":0}
	var content: Variant=_bag.content
	if not content is Node2D or not is_instance_valid(content):return {"ok":true,"pictures":0}
	var scrolled: float=maxf(0.0,_bag.top-(content as Node2D).position.y)
	var first: int=maxi(0,floori(scrolled/Storage.ROW_PITCH)-1)
	var end: int=mini(_bag_line_count(),BAG_FIRST_LINES+ceili(scrolled/Storage.ROW_PITCH))
	if _line_cap>0:end=maxi(first,mini(end,_line_cap))
	if first==_shown_first and end==_shown_end:return {"ok":true,"pictures":0}
	var world: Object=_bag_world.get_ref() if _bag_world!=null else null
	if world==null:return {"ok":true,"pictures":0}
	if _tab=="all":_prime_rows(world,_bag_rows,first*SET_SLOTS.size(),end*SET_SLOTS.size())
	var result: Dictionary=_add_bag_lines(world,content,first,end)
	_mark_listed()
	if result.get("ok",false):
		_shown_first=first
		_shown_end=end
		_icons_pending=true
		result.pictures+=_paint_bag_icons()
	return result

func _add_bag_lines(world: Object, content: Node2D, first: int, lines: int) -> Dictionary:
	var pictures: int=0
	var reads: Dictionary={}
	for line: int in range(first,lines):
		if line>=_shown_first and line<_shown_end:continue
		# A scroll back into a line still attached to this exact revision.
		var mounted: Variant=_line_pool.get(line,{}).get("scene")
		if _shown_first>=0 and is_instance_valid(mounted) and mounted.get_parent()==content:continue
		var stage_us: int=HITCH.now()
		var records: Array=_line_records(world,line)
		var shows: int=_line_key(line,records)
		HITCH.detail("store.bag_records",stage_us)
		var kept: Dictionary=_line_pool.get(line,{})
		if not kept.is_empty() and int(kept.key)==shows and is_instance_valid(kept.scene) and not (kept.scene as Node).is_queued_for_deletion():
			var reused: Node2D=kept.scene
			if reused.get_parent()!=content:
				if reused.get_parent()!=null:reused.get_parent().remove_child(reused)
				reused.position=BAG_ROW_POSITION+Vector2(0.0,Storage.ROW_PITCH*float(line))
				content.add_child(reused)
			pictures+=int(kept.pictures)
			line_stats.reused+=1
			continue
		_drop_line(line)
		var row_out: Dictionary={}
		var spec: Dictionary={}
		for name: String in ["Nd_Slot/Fx_Slot_UnLock","Nd_Slot_Extension","Nd_Slot_Extension_Lock"]:spec[name]={"exclude":true}
		for index: int in range(SET_SLOTS.size()):
			var key: String="Nd_Slot/"+SET_SLOTS[index]+"/"
			var at: int=line*SET_SLOTS.size()+index
			var row: Dictionary=_bag_rows[at] if at<_bag_rows.size() else {}
			var text: String=Storage.amount_text(row) if not row.is_empty() else ""
			spec[key+"Sp_IconSample"]={"role":"source_asset_slot","visible":false}
			spec[key+"Sp_Select"]={"visible":false}
			spec[key+"Text_Amount"]={"role":"source_text","text":text,"visible":not text.is_empty()}
			spec[key+"Btn"]={"activate":Callable(self,"_bag_tapped").bind(at)}
		stage_us=HITCH.now()
		var built: Dictionary=_tree.scene_of(SET,spec,row_out,reads)
		HITCH.detail("store.bag_scene",stage_us)
		if not built.get("ok",false):return built
		var scene: Node2D=built.scene
		for index: int in range(SET_SLOTS.size()):forward_drag(scene,row_out,"Nd_Slot/"+SET_SLOTS[index]+"/Btn",Callable(self,"_bag_input"))
		scene.position=BAG_ROW_POSITION+Vector2(0.0,Storage.ROW_PITCH*float(line))
		# A 잡화상인 buys from this grid: its slots answer the HUD router.
		if sells():_route_slots(scene)
		content.add_child(scene)
		_line_pool[line]={"scene":scene,"key":shows,"pictures":0,"out":row_out,"pending":{"records":records,"out":row_out,"index":0}}
		line_stats.built+=1
	return {"ok":true,"pictures":pictures}

## Keep work on the line, never on a delayed (line,slot) callback. The
## existing viewport and line-key checks then decide which work can run.
## No queued textures, references into the previous window or second timer.
func _paint_bag_icons() -> int:
	if not _icons_pending or _tab.is_empty() or _bag.content==null:return 0
	var frame:=Engine.get_process_frames()
	if _icon_frame==frame:return 0
	var world: Object=_bag_world.get_ref() if _bag_world!=null else null
	if world==null or world.ownership_revision!=_bag_revision:return 0
	_icon_frame=frame
	var started:=Time.get_ticks_usec()
	var count:=_paint_slice(started+BAG_ICON_US,SET_SLOTS.size())
	HITCH.detail("store.bag_icons",started)
	return count

func _prepare_icons() -> bool:
	return true

func _paint_slice(deadline: int, remaining: int) -> int:
	var painted:=0
	var prepared:=false
	var waiting:=false
	# Same-frame only. Identical stacks may share a verified owner lookup,
	# never a mutable slot or an animated scene instance.
	var previous: Dictionary={}
	for line: int in range(_shown_first,_shown_end):
		var entry: Dictionary=_line_pool.get(line,{})
		if not entry.has("pending"):continue
		var scene: Node2D=entry.scene
		if not is_instance_valid(scene) or scene.is_queued_for_deletion() or scene.get_parent()!=_bag.content:continue
		var work: Dictionary=entry.pending
		while work.index<SET_SLOTS.size():
			var index: int=work.index
			var at:=line*SET_SLOTS.size()+index
			if at>=_bag_rows.size():break
			var record: Dictionary=work.records[index]
			if not record.is_empty():
				if remaining<SET_SLOTS.size() and Time.get_ticks_usec()>=deadline:return painted
				# Leave only this line pending. Other visible lines can
				# still prepare and bind their own exact IDs this frame.
				var stage_icons:=_prepare_icons()
				var native:=stage_icons and SourceImages.recognized_item(record)
				if stage_icons and not native:
					var by_name_start:=HITCH.now()
					var blocked:=not StoreNames.ready(record,str(_bag_rows[at].get("name","")))
					if HITCH.enabled:HITCH.detail("store.names_check",by_name_start)
					if blocked:
						waiting=true
						break
				if _preparing!=null and not _preparing.matches(scene,index):_cancel_icon_line()
				# At most four bindings and one preparation per tick. After
				# showing the previous row, use spare budget for the next.
				if _preparing==null and native:
					if prepared:return painted
					_preparing=IconLine.new()
					_preparing.prepare(scene,work.records,index,_bag_rows,line*SET_SLOTS.size(),deadline)
					prepared=true
					if not _preparing.matches(scene,index):_cancel_icon_line()
				if remaining==0:return painted
				var lookup:=previous
				if _preparing!=null:
					if not _preparing.ready():return painted
					lookup=_preparing.take(index)
				remaining-=1
				if _picture(scene,work.out,"Nd_Slot/"+SET_SLOTS[index]+"/Sp_IconSample",record,str(_bag_rows[at].get("name","")),lookup):
					entry.pictures+=1
					painted+=1
			work.index+=1
		if work.index>=SET_SLOTS.size() or line*SET_SLOTS.size()+int(work.index)>=_bag_rows.size():
			entry.erase("pending")
	_cancel_icon_line()
	_icons_pending=waiting
	return painted

## The record (picture source) of each slot of line `line` ({} past the end).
func _line_records(world: Object, line: int) -> Array:
	var records: Array=[]
	for index: int in range(SET_SLOTS.size()):
		var at: int=line*SET_SLOTS.size()+index
		if at<_bag_rows.size():line_stats.lookups+=1
		records.append(_record(world,_bag_rows[at]) if at<_bag_rows.size() else {})
	return records

## What line `line` shows: the sell routing and each slot's row, amount text
## and record (its picture).
func _line_key(line: int, records: Array) -> int:
	var parts: Array=[sells()]
	for index: int in range(SET_SLOTS.size()):
		var at: int=line*SET_SLOTS.size()+index
		if at>=_bag_rows.size():
			parts.append(null)
			continue
		var row: Dictionary=_bag_rows[at]
		parts.append([str(row.get("name","")),str(row.get("instance_id","")),Storage.amount_text(row),records[index]])
	return hash(parts)

## Takes the kept lines out of the shown window (`keep` excepted) so freeing
## that window leaves them for the next open.
func _detach_lines(keep: Node=null) -> void:
	for line: Variant in _line_pool.keys():
		var scene: Variant=_line_pool[line].scene
		if not is_instance_valid(scene) or (scene as Node).is_queued_for_deletion():
			_line_pool.erase(line)
			continue
		var parent: Node=(scene as Node).get_parent()
		if parent!=null and (keep==null or not keep.is_ancestor_of(scene)):parent.remove_child(scene)

func _drop_line(line: int) -> void:
	var kept: Dictionary=_line_pool.get(line,{})
	_line_pool.erase(line)
	if kept.is_empty() or not is_instance_valid(kept.scene):return
	var scene: Node2D=kept.scene
	if scene.get_parent()==null:scene.free()
	else:
		scene.hide()
		scene.queue_free()

## Frees every kept line (pack reconfigured or the store released).
func discard_lines() -> void:
	_cancel_icon_line()
	_icons_pending=false
	for line: Variant in _line_pool.keys():
		var scene: Variant=_line_pool[line].scene
		if is_instance_valid(scene) and not (scene as Node).is_queued_for_deletion() and not (is_open() and _scene.is_ancestor_of(scene)):
			if (scene as Node).get_parent()==null:(scene as Node).free()
			else:(scene as Node).queue_free()
	_line_pool.clear()

func _picture(root: Node2D, out: Dictionary, suffix: String, record: Dictionary, title: String, previous: Dictionary) -> bool:
	if record.is_empty():return false
	var located: Dictionary=NamedTree.locate(root,out,suffix)
	if not located.get("ok",false):return false
	var started:=HITCH.now()
	var info: Dictionary
	if previous.get("title")==title and previous.record==record:
		info=previous.info
	else:
		info=SourceImages.describe_item(record,title)
		previous.clear()
		if info.get("texture") is Texture2D:
			previous.title=title
			previous.record=record
			previous.info=info
		if HITCH.enabled:started=HITCH.detail_next("store.icon_owner",started)
	var shown: bool=NativeIcons.show_item(located.player,located.offset,info,_hud.get_ref())
	if HITCH.enabled:HITCH.detail("store.icon_scene" if info.get("reason")=="unsupported_csb" else "store.icon_bind",started)
	return shown

func _class_picture(root: Node2D, out: Dictionary, suffix: String, class_id: int) -> bool:
	var located: Dictionary=NamedTree.locate(root,out,suffix)
	if not located.get("ok",false) or class_id<=0:return false
	var info: Dictionary=SourceImages.describe_item_class(class_id)
	return NativeIcons.show_item(located.player,located.offset,info,_hud.get_ref())

## A goods row's picture: a host skill book has no ItemClass and shows its skill's.
func _goods_picture(root: Node2D, out: Dictionary, suffix: String, entry: Dictionary) -> bool:
	if not entry.has("host_skill_id"):return _class_picture(root,out,suffix,int(entry.class_id))
	var located: Dictionary=NamedTree.locate(root,out,suffix)
	if not located.get("ok",false):return false
	var world: Object=_hud.get_ref().get_parent()
	return NativeIcons.show_item(located.player,located.offset,SkillImages.describe_skill(world.original_skills.catalog.record_for(str(entry.host_skill_id))),_hud.get_ref())

## --- Actions -----------------------------------------------------------------

## Whether the talking NPC buys items (user list 2026-11-21 #16 "잡화 NPC에게
## 판매 가능하게"): a 잡화상인. The client sells to its 아이템 매입 상인
## (BuyList, MerchantGoods DialogActionTypeID 2): the price is that original
## buy row (source_shop.sale_quote), else TWILIGHT's existing buyback price
## (inventory_automation.sale_quote) (TWILIGHT 근사: the 잡화상인 buys).
func sells() -> bool:
	return _npc_buyback or npc_name.contains("잡화상인")

## A 소지품 grid item at a 잡화상인: the sale quote, the original quantity
## keypad (Common_Calculator, up to the owned count; equipment one by one),
## then world._sell_shop_item (adena in, item out, one save). Elsewhere the
## grid is shown only.
func _bag_tapped(at: int = -1) -> Dictionary:
	if calculator.is_open():return {"ok":true,"ignored_under_keypad":true}
	if _bag.moved>12.0:return {"ok":true,"ignored_after_drag":true}
	if not sells() or at<0 or at>=_bag_rows.size():return {"ok":true,"shown_only":true}
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if hud==null or parent==null:return _fail("source_store_window_host_unavailable")
	var world: Object=hud.get_parent()
	if world.ownership_revision!=_bag_revision:
		_refresh_grid(world)
		return {"ok":true,"stock_changed":true}
	var row: Dictionary=_bag_rows[at]
	var name: String=str(row.get("name",""))
	var id: String=str(row.get("instance_id",""))
	var decision: Dictionary=Sellable.decide(world,row,_diamonds)
	if not decision.ok:
		hud.show_message(decision.reason)
		return {"ok":true,"refused":decision.reason}
	if decision.route=="diamond":
		var diamond: Dictionary=decision.quote
		_sale_ticket+=1
		var request: Dictionary=calculator.open(parent,diamond.maximum,Callable(self,"_diamond_review").bind(row,diamond,_sale_ticket))
		if not request.get("handled",false):hud._report_original_window_unavailable("다이아 매입 수량",request)
		return request
	if not name.begins_with(HELD_TRADE.PREFIX) and _sell_list_ready():return _list_requested(hud,parent,row,decision)
	var original_sale: bool=decision.route=="original"
	# The keypad edits the selected row's quantity, including the older remainder.
	var limit: int=maxi(1,int(row.get("movable",row.get("count",1))))
	_sale_ticket+=1
	# Common_Calculator holds only the count, no total: a stack asks once more.
	var gear: bool=not (id.is_empty() or row.get("native_stack",false) or name.begins_with(HELD_TRADE.PREFIX))
	var opened: Dictionary=calculator.open(parent,limit,Callable(self,"sell").bind(name,id,original_sale)) if gear else calculator.open(parent,limit,Callable(self,"_sale_review").bind(name,id,original_sale,_sale_ticket))
	if opened.get("handled",false):return {"ok":true,"requested_sale":name,"calculator":true,"maximum":limit}
	hud._report_original_window_unavailable("판매 수량 입력",opened)
	return opened

## --- Sale list (Store_Sell, 모두 팔기) ----------------------------------------

func _sell_list_ready() -> bool:
	return _pack!=null and sells() and order.available(_pack)

## A listed item leaves the list again at the second tap; a stack asks for the
## count first. Diamond sales and quest gear keep their own single sale.
func _list_requested(hud: Node, parent: Object, row: Dictionary, decision: Dictionary) -> Dictionary:
	var name: String=str(row.name)
	var id: String=str(row.get("instance_id",""))
	var limit: int=maxi(1,int(row.get("movable",row.get("count",1))))
	if limit==1:
		var listed: int=sell_list.index_of(name,id)
		if listed>=0:
			sell_list.remove(listed)
			_show_sell_list()
			return {"ok":true,"unlisted":name}
		_list_item(1,row,decision,limit,_sale_ticket)
		return {"ok":true,"listed":name}
	_sale_ticket+=1
	var opened: Dictionary=calculator.open(parent,limit,Callable(self,"_list_item").bind(row,decision,limit,_sale_ticket))
	if opened.get("handled",false):return {"ok":true,"requested_sale":name,"calculator":true,"maximum":limit}
	hud._report_original_window_unavailable("판매 수량 입력",opened)
	return opened

func _list_item(amount: int, row: Dictionary, decision: Dictionary, limit: int, ticket: int) -> void:
	if not is_open() or not sells() or ticket!=_sale_ticket:return
	var world: Node=_hud.get_ref().get_parent()
	sell_list.stage(row,decision,limit,amount,SaleBatch.label(world,str(row.name),str(row.get("instance_id",""))))
	_show_sell_list()

func _sell_list_changed() -> void:
	_sale_ticket+=1
	_show_sell_list()

## Items that left the bag leave the list; a smaller stack lowers its count.
func _prune_sell_list(world: Node) -> void:
	if sell_list.lines.is_empty():return
	var held: Dictionary={}
	for row: Dictionary in rows_of(world.inventory,world.item_instances,world):held[[row.name,row.instance_id]]=int(row.count)
	for index: int in range(sell_list.lines.size()-1,-1,-1):
		var line: Dictionary=sell_list.lines[index]
		var count: int=int(held.get([line.name,line.id],0))
		if count<1:sell_list.lines.remove_at(index)
		else:
			line.limit=count
			line.quantity=mini(int(line.quantity),count)
			line.shown=SaleBatch.label(world,line.name,line.id)

## The sale panel is authored over the goods list: it shows while items are
## listed, or always at a merchant who only buys.
func _show_sell_list() -> void:
	if not is_instance_valid(_scene):return
	var on: bool=not sell_list.lines.is_empty() or sells() and _goods.is_empty() and _catalog_rows.is_empty()
	if on and not is_instance_valid(sell_list.scene):
		if not _sell_list_ready():return
		var built: Dictionary=sell_list.mount(_pack,_scene,self)
		if not built.ok:
			sell_list.reset()
			last_result["sell_list"]=built
			return
	if is_instance_valid(sell_list.scene):
		sell_list.scene.visible=on
		if on:sell_list.redraw()
	_mark_listed()
	if _manual and is_instance_valid(order.scene):
		for offset: int in Order.PURCHASE_NODES:order.scene.source_nodes[offset].visible=not on
	elif not _manual:
		var goods: Dictionary=NamedTree.locate(_scene,_last_out,"Store_PurchaseAuto")
		if goods.get("ok",false):goods.player.source_nodes[goods.offset].visible=not (on and is_instance_valid(sell_list.scene))
	if is_instance_valid(weight_max.scene):weight_max.scene.visible=not on

## The slot's own ring (Sp_Select) on every listed item. Kept lines are shown
## again as they were, so they are marked each time.
func _mark_listed() -> void:
	for line: int in _line_pool:
		var kept: Dictionary=_line_pool[line]
		if not is_instance_valid(kept.scene):continue
		var listed: Array=range(line*SET_SLOTS.size(),(line+1)*SET_SLOTS.size()).map(func(at: int) -> bool:
			return at<_bag_rows.size() and sell_list.index_of(_bag_rows[at].name,_bag_rows[at].instance_id)>=0)
		if not kept.has("marks"):
			# Looked up only for a line that has ever held a listed item.
			if not listed.has(true):continue
			kept["marks"]=SET_SLOTS.map(func(slot: String) -> Dictionary:return NamedTree.locate(kept.scene,kept.out,"Nd_Slot/"+slot+"/Sp_Select"))
		for index: int in SET_SLOTS.size():
			var found: Dictionary=kept.marks[index]
			if found.get("ok",false):found.player.set_bound_visible(found.offset,listed[index])

## One question for the whole list, on one page: the total and the dearest items,
## equal ones together. The list itself names every item. Nothing is sold before
## the answer; a sale cannot be taken back.
func _batch_review() -> Dictionary:
	if calculator.is_open() or not is_open() or sell_list.lines.is_empty():return {"ok":true,"ignored":true}
	var hud: Node=_hud.get_ref()
	var plan: Dictionary=SaleBatch.quote(hud.get_parent(),sell_list.lines,_diamonds)
	if not plan.ok:
		hud.show_message(plan.reason)
		return {"ok":true,"refused":plan.reason}
	_sale_ticket+=1
	var head: String="%s\n%d건 · 총 %s 아데나 · 되찾을 수 없습니다" % [SALE_QUESTION,plan.lines.size(),price_text(int(plan.payment))]
	var dialog: Control=hud.confirm_source_action("모두 팔기",head,"판매",Callable(self,"_batch_confirmed").bind(sell_list.lines.duplicate(true),int(plan.payment),_sale_ticket),true)
	if dialog==null:return {"ok":false}
	var kinds: Array=question_rows(plan.lines)
	dialog.show_rows(head,PackedStringArray(kinds.map(func(kind: Dictionary) -> String:return "%s ×%s · %s" % [kind.shown,price_text(kind.quantity),price_text(kind.payment)])),
		func(shown: int) -> String:return "외 %d건" % kinds.slice(shown).reduce(func(sum: int, kind: Dictionary) -> int:return sum+int(kind.lines),0))
	return {"ok":true,"review":true,"payment":int(plan.payment)}

## Lines of the same item at the same price as one, the dearest first.
static func question_rows(lines: Array) -> Array:
	var kinds: Dictionary={}
	for line: Dictionary in lines:
		var key: Array=[line.shown,line.unit]
		if not kinds.has(key):kinds[key]={"shown":line.shown,"quantity":0,"payment":0,"lines":0}
		kinds[key].quantity+=int(line.quantity)
		kinds[key].payment+=int(line.payment)
		kinds[key].lines+=1
	var rows: Array=kinds.values()
	rows.sort_custom(func(one: Dictionary, two: Dictionary) -> bool:return one.payment>two.payment)
	return rows

func _batch_confirmed(_count: int, lines: Array, payment: int, ticket: int) -> void:
	if not is_open() or ticket!=_sale_ticket:return
	_sale_ticket+=1
	var hud: Node=_hud.get_ref()
	var world: Node=hud.get_parent()
	last_sale=SaleBatch.sell(world,lines,payment,_diamonds)
	# The client's sentence names no amount: the log keeps it.
	hud.show_message(Texts.original(SOLD) if last_sale.ok and not last_sale.get("sold_less",false) else str(last_sale.reason))
	if not last_sale.ok:return
	hud.append_log(last_sale.reason)
	sell_list.clear()
	world.publish_bag_change_hud("source_main_store_window._batch_confirmed")
	hud.refresh_inventory(world.inventory)
	refresh()

func _diamond_review(amount: int, row: Dictionary, first: Dictionary, ticket: int) -> void:
	if not is_open() or not sells() or ticket!=_sale_ticket:return
	var hud: Node=_hud.get_ref()
	if hud==null:return
	var world: Node=hud.get_parent()
	var now: Dictionary=_diamonds.quote(world,row,1)
	if not now.get("ok",false):
		hud.show_message(str(now.get("reason","판매 수량을 확인하세요")))
		return
	if not _diamonds.same_terms(now,first):
		hud.show_message("판매 조건이 변경되었습니다. 다시 선택하세요")
		return
	var q: Dictionary=_diamonds.quote(world,row,amount)
	if not q.get("ok",false):
		hud.show_message(q.get("reason","판매 수량을 확인하세요"))
		return
	var label: String=("+%d "%q.level if q.level>0 else "")+str(q.display)
	var body: String="%s ×%d\n거래소 기준가 90%% · 개당 %d 다이아\n총 %d 다이아에 판매합니다"%[label,amount,q.unit,q.payment]
	hud.confirm_source_action("다이아 매입",body,"판매",Callable(self,"_diamond_sell").bind(row,q,ticket),true)

func _diamond_sell(_amount: int, row: Dictionary, q: Dictionary, ticket: int) -> void:
	if not is_open() or not sells() or ticket!=_sale_ticket:return
	_sale_ticket+=1
	var hud: Node=_hud.get_ref()
	if hud==null:return
	var world: Node=hud.get_parent()
	last_sale=_diamonds.execute(world,row,q)
	hud.show_message(last_sale.reason)
	if not last_sale.ok:return
	world.publish_bag_change_hud("source_main_store_window._diamond_sell")
	hud.refresh_inventory(world.inventory)
	if is_open():_refresh_grid(world)

## A stack drunk from meanwhile (AUTO potions) sells what is left of the count.
static func _still_held(world: Object, amount: int, name: String, id: String) -> int:
	return maxi(1,mini(amount,SaleBatch.held(world,name,id)))

func _sale_quote(world: Object, amount: int, name: String, id: String, original_sale: bool) -> Dictionary:
	if original_sale:return world.get("source_shop").call("sale_quote",name,amount,id)
	return world.get("inventory_automation").call("sale_quote",name,amount,id,world.get("inventory"),world.get("item_instances"),int(world.get("gold")),false)

## TWILIGHT choice: the original box shows item, count and total before a stack
## sells, as the diamond sale does. The pack has no scene for this step.
func _sale_review(amount: int, name: String, id: String, original_sale: bool, ticket: int) -> void:
	if not is_open() or not sells() or ticket!=_sale_ticket:return
	var hud: Node=_hud.get_ref()
	if hud==null:return
	var world: Object=hud.get_parent()
	amount=_still_held(world,amount,name,id)
	var quote: Dictionary=_sale_quote(world,amount,name,id,original_sale)
	if not quote.get("ok",false):
		hud.show_message(str(quote.get("reason","판매할 수 없는 아이템입니다")))
		return
	var record: Dictionary=world.item_instances.get(id,{}).get("record",{})
	if record.is_empty():record=world._find_catalog_item_record(name)
	var shown: String=preload("res://scripts/ui/source523_item_identity.gd").display_name(record,name)
	var body: String="%s ×%s\n총 %s 아데나에 판매합니다" % [shown,price_text(amount),price_text(int(quote.payment))]
	hud.confirm_source_action("판매 확인",body,"판매",Callable(self,"_sale_confirmed").bind(amount,int(quote.payment),name,id,original_sale,ticket),true)

func _sale_confirmed(_count: int, amount: int, payment: int, name: String, id: String, original_sale: bool, ticket: int) -> void:
	if not is_open() or not sells() or ticket!=_sale_ticket:return
	_sale_ticket+=1
	var hud: Node=_hud.get_ref()
	if hud==null:return
	var asked: int=amount
	amount=_still_held(hud.get_parent(),amount,name,id)
	var quote: Dictionary=_sale_quote(hud.get_parent(),amount,name,id,original_sale)
	# The price of one is what may not change.
	if quote.get("ok",false) and int(quote.payment)*asked!=payment*amount:
		hud.show_message("판매 조건이 변경되었습니다. 다시 선택하세요")
		return
	sell(amount,name,id,original_sale)

## Sells `amount` of `name` (equipment: its physical `id`) for adena.
func sell(amount: int, name: String, id: String, original_sale: bool) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null:return _fail("source_store_window_host_unavailable")
	var world: Object=hud.get_parent()
	var gold_before: int=int(world.get("gold"))
	var count_before: int=int(world.get("inventory").get(name,0))
	if original_sale:
		var sold: Dictionary=world.get("source_shop").call("sell_to_merchant",name,amount,id)
		hud.show_message(Texts.original(SOLD) if sold.get("ok",false) else str(sold.get("reason","판매할 수 없습니다")))
		if sold.get("ok",false):
			# The client's sentence names no amount: the log keeps it.
			hud.append_log(str(sold.get("reason","")))
			world.publish_bag_change_hud("source_main_store_window.sell")
			hud.refresh_inventory(world.get("inventory"))
	else:world.call("_sell_shop_item",name,amount,id)
	var paid: int=int(world.get("gold"))-gold_before
	last_sale={"ok":paid>0 and int(world.get("inventory").get(name,0))==count_before-amount,"name":name,"quantity":amount,"payment":paid}
	if _goods.is_empty() and is_open():_refresh_grid(world)
	else:refresh()
	return last_sale

func _max_requested(value: int) -> Dictionary:
	if calculator.is_open():return {"ok":true,"ignored_under_keypad":true}
	var switched: Dictionary=weight_max.toggle(value)
	if switched.ok and _manual and not order.pending.is_empty():
		var limits: Dictionary=order.pending.limits
		var count: int=Runtime.weight_lots(limits,weight_max.target)
		if count>0:return _stage_order(count,weight_max.target,limits,int(order.pending.id))
		if weight_max.target==0 or limits.net<=0:order.pending.target=0
		if weight_max.target!=0 and limits.net>0:
			weight_max.toggle(value)
			_hud.get_ref().show_message("구매 가능한 수량이 없습니다")
	return switched

## A product row -> the original merchant quote, the original quantity keypad
## (Common_Calculator) and world.source_shop.buy_merchant: the price is paid
## and the goods go into the bag in one save (an original NPC 상점 purchase
## goes straight into the bag; it is refused when the bag cannot take it).
func _buy_requested(index: int, by_weight: bool=false, cart_id: int=0) -> Dictionary:
	if calculator.is_open():return {"ok":true,"ignored_under_keypad":true}
	if cart_id!=0 and (not _manual or not order.lines.has(cart_id)):return _fail("store_order_closed")
	if cart_id==0 and _list.moved>12.0:return {"ok":true,"ignored_after_drag":true}
	if cart_id==0 and (index<0 or index>=_goods.size()):return {"ok":true,"empty":true}
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null:return _fail("source_store_window_host_unavailable")
	var world: Object=hud.get_parent()
	if cart_id==0 and _goods[index].has("host_skill_id"):return _buy_host_book(hud,world,_goods[index])
	var runtime: Object=world.get("source_shop")
	var id: int=cart_id if cart_id!=0 else int(_goods[index].id)
	var quote: Dictionary=runtime.call("preview_merchant",id) if _general_purchase() else runtime.call("quote_merchant",id,1)
	if not quote.get("ok",false):
		hud.show_message(str(quote.get("reason","구매할 수 없는 상품입니다")))
		return {"ok":true,"refused":str(quote.get("reason",""))}
	var limits: Dictionary={}
	if _manual:
		limits=Runtime.cart_limits(runtime.bag_limits(quote,{}),order.lines,id)
	elif runtime.has_method("bag_limits"):limits=runtime.call("bag_limits",quote)
	if not limits.is_empty() and not limits.ok:
		hud.show_message(str(limits.reason))
		return {"ok":true,"refused":str(limits.reason)}
	var limit: int=int(limits.get("maximum",affordable(quote,world)))
	if limit<1:
		hud.show_message("NPC 구매 재화 부족")
		return {"ok":true,"refused":"NPC 구매 재화 부족"}
	var parent: Object=_parent.get_ref() if _parent!=null else null
	var stage: Callable=Callable(self,"_stage_order").bind(id) if _manual else Callable()
	var opened: Dictionary=calculator.open(parent,limit,Callable(self,"_count_purchase").bind(id,limit),190,limits,stage) if parent!=null else _fail("source_store_window_host_unavailable")
	if opened.get("handled",false):
		calculator.editing_cart=_manual and order.lines.has(id)
		var preset: int=weight_max.target if int(limits.get("net",0))>0 else 0
		if _manual and (cart_id!=0 or not by_weight):
			var existing: Dictionary=order.lines.get(id,{})
			if cart_id!=0:preset=int(existing.get("target",0))
			calculator.cart_quantity(int(existing.get("count",1)),preset)
		elif (by_weight or preset!=0) and int(limits.get("gross",0))>0:
			calculator.use_weight(Callable(self,"_percent_purchase").bind(id),Callable(self,"_class_picture"),preset)
		return {"ok":true,"requested":id,"calculator":true,"maximum":limit,"by_weight":calculator.by_weight}
	hud._report_original_window_unavailable("구매 수량 입력",opened)
	return opened

## One host skill book: its refusal, or the original confirmation, then the catalog's
## own purchase (one book, 아데나, one save).
func _buy_host_book(hud: Node, world: Object, entry: Dictionary) -> Dictionary:
	var skill_id: String=str(entry.host_skill_id)
	var refusal: String=HostBooks.reason(world,world.original_skills.catalog.record_for(skill_id))
	if not refusal.is_empty():
		hud.show_message(refusal)
		return {"ok":true,"refused":refusal}
	Review.request(hud,"스킬북 구매","%s\n아데나 %s" % [str(entry.name),price_text(int(entry.price))],"구매",func(_count: int) -> void:
		if not is_open():return
		_finish_purchase(hud,world,HostBooks.buy(world,skill_id)))
	return {"ok":true,"requested_book":skill_id}

## NPC quotes carry the available stack space in bundles. Market purchases
## keep their own 1000-order limit in this shared helper.
static func affordable(quote: Dictionary, world: Object) -> int:
	var payment: Dictionary=quote.get("payment",{}) if quote.get("payment") is Dictionary else {}
	var unit: int=int(payment.get("amount",0))
	if unit<=0:return 0
	var binding: Dictionary=quote.get("payment_binding",{}) if quote.get("payment_binding") is Dictionary else {}
	var balance: int=int(world.get("gold")) if binding.get("gold",false) else int(world.get("inventory").get(str(binding.get("name","")),0))
	@warning_ignore("integer_division")
	return clampi(balance/unit,0,int(quote.get("max_quantity",1000)))

## The keypad's plain count. The whole limit is its MAX: as many as still fit.
func _count_purchase(amount: int, id: int, limit: int) -> Dictionary:
	return purchase(amount,id,0,{},amount>=limit and limit>1)

## Pays `amount` of merchant row `id` and puts the goods into the bag.
func _percent_purchase(amount: int, target: int, preview: Dictionary, id: int) -> Dictionary:
	return purchase(amount,id,target,preview)

func purchase(amount: int, id: int, target: int=0, preview: Dictionary={}, most: bool=false) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null:return _fail("source_store_window_host_unavailable")
	var world: Object=hud.get_parent()
	var runtime: Object=world.get("source_shop")
	var result: Dictionary
	if _manual and not preview.is_empty():result=runtime.buy_cart_order(id,amount,target,preview,most)
	elif target!=0:result=runtime.call("buy_merchant_at_weight",id,amount,target,preview)
	else:result=runtime.call("buy_merchant",id,amount,Runtime.Delivery.BAG,most)
	return _finish_purchase(hud,world,result)

func _finish_purchase(hud: Node, world: Object, result: Dictionary, cart: Dictionary={}) -> Dictionary:
	last_purchase=result
	# A purchase left in the 보관함, or a MAX that bought less than it showed,
	# keeps the owner's line that says so.
	hud.show_message(Texts.original(PURCHASED) if result.get("ok",false) and result.get("delivered",true) and not result.get("bought_less",false) else str(result.get("reason","거래를 완료했습니다")))
	if result.get("ok",false):
		world.publish_bag_change_hud("source_main_store_window._finish_purchase")
		hud.refresh_inventory(world.get("inventory"))
		if not cart.is_empty() and _general_purchase():
			# Keep the order review, bundle size and price. No owned count
			# column needs a second catalog projection after settlement.
			_list.keep()
			_stage(true)
			return result
		if cart.size()>1:
			# Only ordinary Adena carts reach here. Prices and restrictions
			# were re-quoted for payment. Reuse the listing, update counts
			# (including any other bundle of the same class and blessing).
			var received: Dictionary={}
			for line: Dictionary in cart.values():
				var raw: Dictionary=line.raw
				received[Vector2i(raw.class_id,raw.bless)]=int(raw.owned)+int(result.get("counts",{}).get(line.id,line.count))*int(raw.bundle)
			for row: Dictionary in _catalog_rows:
				var key:=Vector2i(row.class_id,row.bless)
				if received.has(key):row.owned_count=received[key]
			_list.keep()
			_stage(true)
			return result
	refresh()
	return result

## Marks the original Common_Slot roots under `node` as router-owned (a
## store row's product picture; PointerTransfer owns only bag/quick slots).
static func _route_slots(node: Node) -> void:
	var identity: Variant=node.get_meta("original_ui_source",{})
	if identity is Dictionary and identity.get("scene")==SLOT:node.set_meta("source_slot_routed",true)
	for child: Node in node.get_children():_route_slots(child)

## A button inside a list passes its finger's drag to that list (the router's
## `source_drag_forward`; the GUI path for a mouse).
static func forward_drag(root: Node2D, out: Dictionary, suffix: String, input: Callable) -> void:
	var located: Dictionary=NamedTree.locate(root,out,suffix)
	if not located.get("ok",false):return
	var node: Variant=located.player.source_nodes.get(located.offset)
	var button: Variant=node.get_meta("source_button") if is_instance_valid(node) and node.has_meta("source_button") else null
	if not is_instance_valid(button):return
	button.set_meta(Router.DRAG_META,input)
	var area: Variant=button.get("_input_area")
	if area is Control:Router.connect_list_input(area,input)

func _set_tab(tab_name: String) -> Dictionary:
	if calculator.is_open():return {"ok":true,"ignored_under_keypad":true}
	if not TAB_NODES.has(tab_name):return _fail("source_store_unknown_tab")
	if not is_open() or _bag_world==null or _bag_world.get_ref()==null:return _fail("source_store_window_host_unavailable")
	_sale_ticket+=1
	_loading=false
	_line_cap=0
	_tab=tab_name
	_bag.content.position.y=_bag.top
	return _refresh_grid(_bag_world.get_ref())

func _close_requested() -> Dictionary:
	if calculator.is_open():return {"ok":true,"ignored_under_keypad":true}
	close()
	closed.emit()
	return {"ok":true,"closed":true}

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}
