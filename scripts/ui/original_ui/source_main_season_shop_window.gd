extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 시즌 상점 window (Mission_Dungeon_Season_Shop) over the 던전
## window's 오림의 흔적 page: the dungeon list (Mission_List_Season_Shop_Category),
## the tabs (Mission_List_Season_Shop_Tab) and the goods as original shop cards
## (Shop_List_Slot), four in a row. Offers, counts and the purchase are
## orim_season_shop523's; the quantity keypad, the question and the receipt are
## the ordinary shop window's.
## - The four scenes are read by exact span and hash from the installed complete
##   UI manifest, as the other 오림 windows do. Without them, or without the
##   original rows: not configured, and the page has no shop button.
## - Only 오림의 흔적 stands in the dungeon list (the other season shops are not
##   in the game) and only tabs with goods in the bar.
## 추정 (the client code is not in the data): that Shop_List_Slot is this
## window's card, four in a row; the card's time line for the refill date.
const Records=preload("res://scripts/ui/original_ui/source_selected_scene_records.gd")
const Shop=preload("res://scripts/ui/original_ui/source_main_shop_window.gd")
const Season=preload("res://scripts/shop/orim_season_shop523.gd")
const Calculator=preload("res://scripts/ui/original_ui/source_main_calculator.gd")
const Receipt=preload("res://scripts/ui/original_ui/source_market_purchase_result.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const Images=preload("res://scripts/ui/source523_image_assets.gd")
const ROOT="UI/Mission/Mission_Dungeon_Season_Shop.csb"
const DUNGEON="UI/Mission/Mission_List_Season_Shop_Category.csb"
const TAB="UI/Mission/Mission_List_Season_Shop_Tab.csb"
const CARD="UI/Shop/Shop_List_Slot.csb"
## member -> [byte offset, length, SHA-256] in the complete manifest.
const SPANS: Dictionary={
	ROOT:[133365837,87544,"215f5347d5957c6332ca4a908b8a0ddd4e30a11dcb90bfb92ace6ddebdd78dcb"],
	DUNGEON:[134083169,17457,"726863694a60e9dfae899f692243be3c5142304c98d3dcdb64a485b7b42530fb"],
	TAB:[134100673,10626,"00d627b73e512bf26556de9249bbc24e037192f377841137f04c52ca9756a797"],
	CARD:[159312608,56001,"23dd1f73bd7d3113ffb033c75e1738d63eeb7f13c83d6fe335c02cf3ef5ce8b1"],
}
## Sp_MileageCoin; Sp_Icon_Coin (the goods) and Btn_Buy/Icon (the currency).
const SLOTS: Dictionary={ROOT:[6240],CARD:[10376,11964]}
const GOODS="Nd_List/ListView"
const DUNGEONS="Nd_Category/ListView"
const TABS="Listview_Tab"
const COLUMNS: int=4
## Over the 던전 window (150); the keypad (190) lies over it.
const Z_INDEX: int=160
## UITextData_Korean.
const TEXT_COUNT: int=50302 # 캐릭한정{0}/{1}
const TEXT_REFILL: int=55321 # 매일 05시 갱신
var shop: RefCounted
var tab: int=0
var calculator: RefCounted=Calculator.new()
var last_purchase: Dictionary={}
var _base: RefCounted
var _receipt: Control
var _receipts: Dictionary={}
var _root_shown: Dictionary={}
var _dungeon: Dictionary={}
## [{offer, scene, out, spec}] of the tab on the screen.
var _cards: Array=[]
## Only the newest question may pay, once.
var _ticket: int=0

## What the shop window's purchase_text asks of its panel.
class Names extends RefCounted:
	var catalog: Object
	func _item_name(id: int) -> String:
		return catalog.label(int(catalog.record("ItemClass",id).get("DescID",0)))
	func _value_name(_unit: int, id: int) -> String:
		return catalog.label(int(catalog.record("Currency",id).get("DescID",0)))

func required_members() -> Array[String]:
	return [ROOT,DUNGEON,TAB,CARD]

func _root_member() -> String:
	return ROOT

func configure(pack: RefCounted, hud_node: Node) -> Dictionary:
	if pack==null:return _fail("source_season_shop_not_in_pack")
	shop=Season.new(hud_node.get_parent())
	if shop.tabs().is_empty():return _fail("source_season_shop_rows_empty")
	var installed: RefCounted=Records.selected(pack,SPANS,SLOTS)
	if installed==null or not calculator.configure(pack).get("ok",false):return _fail("source_season_shop_not_in_pack")
	_base=pack
	return super.configure(installed,hud_node)

func open(parent: Node) -> Dictionary:
	close()
	tab=0
	return open_window(parent)

func close() -> void:
	_ticket+=1
	calculator.close()
	if _asked_info():hud().original_main_ui_controller.close_item_tooltip()
	if is_instance_valid(_receipt) and not _receipt.is_queued_for_deletion():_receipt.dismiss()
	_receipt=null
	_receipts.clear()
	_cards.clear()
	super.close()

## --- View ---------------------------------------------------------------------

func _spec() -> Dictionary:
	_root_shown={
		"Nd_Shop/Btn_Close":{"activate":Callable(self,"_close_requested")},
		"Nd_Shop/Btn_Close_Screen":{"activate":Callable(self,"_close_requested")},
		"Nd_Coin/Text_Money":{"role":"source_text","text":_number(shop.held())},
	}
	return _root_shown

## Writes what a purchase changed into the scenes on the screen.
func _update() -> void:
	var before: Dictionary=_root_shown
	var ok: bool=_apply_changed_bindings(_scene,_out,before,_spec())
	for card: Dictionary in _cards:
		if not ok:break
		var spec: Dictionary=_card_spec(card.offer)
		ok=_apply_changed_bindings(card.scene,card.out,card.spec,spec)
		card.spec=spec
	if not ok:_stage()

## "1월 13일 05시 갱신": the client's 매일 05시 갱신 with the date for 매일.
func refill_text() -> String:
	var at: Dictionary=shop.refill()
	return Season.text(TEXT_REFILL).replace("매일","%d월 %d일" % [int(at.month),int(at.day)]).replace("05시","%02d시" % int(at.hour))

func _card_spec(offer: Dictionary) -> Dictionary:
	var room: int=shop.left(int(offer.id))
	var limited: bool=room>=0
	return {
		"Btn_Buy":{"activate":Callable(self,"_buy").bind(int(offer.id))},
		"Btn_Buy/Text_KRW":{"role":"source_text","text":_number(int(offer.price))},
		"Nd_Title/Text_Title":{"role":"source_text","text":str(offer.title)},
		"Nd_Number/Text":{"role":"source_text","text":Season.text(TEXT_COUNT).replace("{0}",_number(int(offer.limit)-room)).replace("{1}",_number(int(offer.limit))),"visible":limited},
		"Nd_StepUp":{"visible":false},
		"Nd_Mileage":{"visible":false},
		"Btn_Tooltip":{"activate":Callable(self,"_open_item_info").bind(int(offer.item))},
		"Nd_Time":{"visible":room>0},
		"Nd_Time/Text_Time_No":{"role":"source_text","text":refill_text()},
		"Nd_Slot_Off":{"visible":room==0},
		"Nd_Slot_Off/Text_Center":{"role":"source_text","text":refill_text()},
	}

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var tabs: Array=shop.tabs()
	tab=clampi(tab,0,tabs.size()-1)
	var name: String=str(DEF.row("DescData_Korean",int(DEF.row("MarketDisplayCategoryGroupType",Season.GROUP).get("DescID",0))).get("Description","")).strip_edges()
	var filled: Dictionary=_fill_list(root,out,DUNGEONS,[{"member":DUNGEON,"spec":{
		"Btn_Normal":{"visible":false},"Btn_Selected":{"visible":true},"Btn_Selected/Label":{"role":"source_text","text":name}}}])
	if not filled.get("ok",false):return filled
	_dungeon={"scene":filled.scenes[0],"out":filled.outs[0]}
	var bar: Array=[]
	for i: int in tabs.size():
		var text: Dictionary={"role":"source_text","text":str(tabs[i].name)}
		bar.append({"member":TAB,"spec":{"Btn_Normal":{"visible":i!=tab,"activate":Callable(self,"_select").bind(i)},"Btn_Pressed":{"visible":i==tab},"Btn_Normal/Label":text,"Btn_Pressed/Label":text}})
	filled=_fill_list(root,out,TABS,bar,NAN,true)
	if not filled.get("ok",false):return filled
	var offers: Array=tabs[tab].offers
	var specs: Array=offers.map(_card_spec)
	filled=_fill_list(root,out,GOODS,specs.map(func(spec: Dictionary) -> Dictionary:return {"member":CARD,"spec":spec}),NAN,false,COLUMNS)
	if not filled.get("ok",false):return filled
	_cards.clear()
	for i: int in offers.size():_cards.append({"offer":offers[i],"scene":filled.scenes[i],"out":filled.outs[i],"spec":specs[i]})
	var pictures: int=0
	var coin: Dictionary=_picture(int(DEF.row("Currency",int(tabs[tab].currency)).get("AssetID",0)))
	if _put(root,out,"Nd_Coin/Sp_MileageCoin",coin):pictures+=1
	for i: int in offers.size():
		if _put(filled.scenes[i],filled.outs[i],"Btn_Buy/Icon",coin):pictures+=1
		if _put(filled.scenes[i],filled.outs[i],"Nd_Icon/Sp_Icon_Coin",_picture(int(offers[i].asset))):pictures+=1
	return {"ok":true,"cards":offers.size(),"pictures":pictures}

static func _picture(asset: int) -> Dictionary:
	var found: Dictionary=Images.resolve_asset_value(asset).duplicate()
	found["ok"]=found.get("texture") is Texture2D
	return found

## A picture the installed packs lack is left out; its card stays.
static func _put(root: Node2D, out: Dictionary, suffix: String, picture: Dictionary) -> bool:
	var node: Dictionary=_locate(root,out,suffix) if picture.ok else {}
	return node.get("ok",false) and _show_picture(node.player,int(node.offset),picture)

func _stage() -> Dictionary:
	var opening: bool=not is_open()
	var result: Dictionary=super._stage()
	if not result.get("ok",false) or not is_open():return result
	_scene.z_index=Z_INDEX
	# The full-screen Btn_Close_Screen lies behind the lists.
	var screen: Dictionary=_locate(_scene,_out,"Nd_Shop/Btn_Close_Screen")
	if screen.get("ok",false):Router.close_behind_lists(screen.player.source_nodes[screen.offset].get_meta("source_button"),_scene)
	if opening:
		var loop:=func(clip: String) -> void:
			if clip=="Fx_On" and is_open():_scene.play("Fx_Loop",true)
		if _scene.play("Fx_On",false).get("ok",false):_scene.clip_finished.connect(loop,CONNECT_ONE_SHOT)
	else:_scene.play("Fx_Loop",true)
	return result

func _select(index: int) -> Dictionary:
	if _dragged() or index==tab:return {"ok":true,"ignored":true}
	tab=index
	return _stage()

## The scene whose buttons take the next touch; null: another owner has it (the
## question or receipt over the HUD, an item's information).
func input_scene() -> Node2D:
	if not is_open():return null
	var owner: Node=hud() as Node
	if owner.has_node("Root/TwilightConfirmation") or _asked_info():return null
	return calculator.get("_scene") if calculator.is_open() else _scene

## An item's information lies over this window.
func _asked_info() -> bool:
	var ui: Variant=hud().get("original_main_ui_controller") if is_open() and hud()!=null else null
	return is_instance_valid(ui) and ui.item_tooltip_is_open()

## The back key: the keypad first, then this window. The dungeon page is under it.
func _close_requested() -> Dictionary:
	if calculator.is_open():return calculator.cancel()
	return super._close_requested()

## --- Purchase -----------------------------------------------------------------

func _refuse(result: Dictionary) -> Dictionary:
	_message(str(result.get("reason","")))
	return {"ok":true,"refused":str(result.get("reason",""))}

func _buy(id: int) -> Dictionary:
	if _dragged() or calculator.is_open():return {"ok":true,"ignored":true}
	var most: Dictionary=shop.maximum(id)
	if not most.get("ok",false):return _refuse(most)
	var parent: Object=_parent.get_ref()
	return calculator.open(parent,int(most.maximum),Callable(self,"_review").bind(id))

func _review(amount: int, id: int) -> void:
	_ticket+=1
	if not is_open():return
	var quote: Dictionary=shop.quote(id,amount)
	if not quote.get("ok",false):
		_refuse(quote)
		return
	var names:=Names.new()
	names.catalog=shop.runtime.catalog
	hud().call("confirm_source_action","구매 확인",Shop.purchase_text(quote,names),"구매",Callable(self,"_confirmed").bind(amount,id,[quote.payment,quote.goods],_ticket),true)

func _confirmed(_count: int, amount: int, id: int, terms: Array, ticket: int) -> void:
	if not is_open() or ticket!=_ticket:return
	_ticket+=1
	var result: Dictionary=shop.buy(id,amount,terms)
	last_purchase=result
	if not result.get("ok",false):
		_refuse(result)
		return
	var game: Object=world()
	game.publish_bag_change_hud("source_main_season_shop_window._confirmed")
	hud().call("refresh_inventory",game.get("inventory"))
	_update()
	if not _show_receipt(result):_message(str(result.get("reason","")))

func _show_receipt(result: Dictionary) -> bool:
	var host: Node=(hud() as Node).get_node_or_null("Root")
	if host==null or host.has_node("TwilightConfirmation"):return false
	var popup: Control=Receipt.new()
	if not popup.configure(hud(),_base,shop.runtime.state.orders.get(str(result.get("order_id","")),{}),_receipts):
		popup.free()
		return false
	_receipt=popup
	host.add_child(popup)
	return true

## The binder only reads the authored rows, so every card can share them.
func _share_stage_records() -> bool:
	return true
