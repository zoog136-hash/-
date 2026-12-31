extends "res://tests/merchant_cart_weight_main_test.gd"
## A purchase or sale is confirmed while AUTO goes on (user report 2026-12-31:
## drinking a potion refused it with "구매 조건이 바뀌었습니다"). On a real Main at
## the 잡화상인, by touch: the count is chosen, then a potion is drunk, adena is
## picked up and a weight buff ends, then 모두 구매 is tapped.
const SUPPLY=preload("res://scripts/loot/patch523_item_inventory.gd")
## An original scroll whose buff carries 180 more (ItemClass 2992).
const WEIGHT_SCROLL: int=2992
const SaleBatch=preload("res://scripts/shop/sale_batch523.gd")
const HeroSale=preload("res://scripts/exchange/hero_buyback523.gd")
var done: bool=false
var potion: String=""
var weight_buff: Dictionary={}
var start: Array=[]

func run() -> void:
	root.size=Vector2i(1280,720)
	terms()
	if PRESENCE.definitions():
		var w: Node=await fresh()
		if failures.is_empty():await play(w)
		w.queue_free()
		for i: int in 4:await process_frame
	print("SHOP_WHILE_HUNTING_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},done,"purchases at the original 잡화상인 on Main")))
	quit(0 if failures.is_empty() else 1)

## No pack: what is and is not a term of a purchase and of a diamond sale.
func terms() -> void:
	var shown: Dictionary={"ok":true,"name":"체력 회복제","class_id":40,"bless":1,"bundle":1,"cost":38,"currency":"아데나","currency_id":1,"rules":"r",
		"current":100,"balance":5000,"capacity":1000,"net":10,"gross":10,"scale":1,"maximum":90,"slots":5,"owned":3,"new_stack":true,"manual_preview":true}
	for key: String in ["current","balance","capacity","maximum","slots","owned"]:
		check(SHOP.matches_preview(shown.merged({key:7},true),shown),key+" moves while hunting and is no term")
	for key: String in ["cost","bundle","class_id","currency_id","bless","rules"]:
		check(not SHOP.matches_preview(shown.merged({key:"other" if shown[key] is String else int(shown[key])+1},true),shown),key+" is a term")
	check(SHOP.settled_lots({"maximum":8},10,0)==8 and SHOP.settled_lots({"maximum":80},10,0)==10,"MAX buys what fits, never more than shown")
	var share: Dictionary={"maximum":1000,"capacity":1000,"net":10,"current":100}
	check(SHOP.settled_lots(share,39,499)==39 and SHOP.settled_lots(share.merged({"current":200},true),39,499)==29 and SHOP.settled_lots(share.merged({"current":50},true),39,499)==39,"a weight share buys what fits, never more than shown")
	var sale: Dictionary={"ok":true,"name":"검","id":1,"uid":"a","revision":4,"quantity":1,"kind":"instance","unit":9,"payment":9,"maximum":1,"bless":1,"level":0,"grade":4}
	check(HeroSale.same_terms(sale.merged({"revision":9,"maximum":3},true),sale),"a changed bag is no term of a diamond sale")
	var craft: Dictionary={"material_choices":{"1":5},"material_rows":[{"key":"철","quantity":3}],"consumed_ids":["a"],"cost":100,"auto_native_material_review":{"native_requests":[{"physical_id":"s","quantity":3,"expected_quantity":9}]}}
	var Craft: Script=load("res://scripts/ui/renewal_crafting.gd")
	check(Craft.spent_terms(craft)==Craft.spent_terms(craft.merged({"auto_native_material_review":{"native_requests":[{"physical_id":"s","quantity":3,"expected_quantity":10}]}},true)),"one more of the material is no term of a craft")
	for key: String in ["material_choices","material_rows","consumed_ids","cost"]:check(Craft.spent_terms(craft)!=Craft.spent_terms(craft.merged({key:null},true)),key+" is a term of a craft")
	check(not HeroSale.same_terms(sale,sale.merged({"payment":8},true)) and not HeroSale.same_terms(sale,sale.merged({"uid":"b"},true)),"another price or piece is")
	check(not HeroSale.same_terms(sale,sale.merged({"maximum":2},true)),"the same answer does not sell again once the item was sold")

func play(w: Node) -> void:
	var ctl: Variant=w.hud.original_main_ui_controller
	if not check(is_instance_valid(ctl) and ctl.can_open_shop_window(),"original shop sheet"):return
	if w.field_map==null:
		w.field_map=PlayableField.new()
		w.field_map.data={"npc_spawn":[]}
	var source: Dictionary=TOWN._first("EarthObjectClass",27)
	var display: Dictionary=TOWN.display_name(str(TOWN._first("DescData_Korean",int(source.get("DescID",0))).get("Description","")))
	if not check(str(display.display).contains("잡화상인"),"original 잡화상인"):return
	var at: Vector2=w.player.global_position+Vector2(40,0)
	if not w.field_map.data.has("npc_spawn"):w.field_map.data.npc_spawn=[]
	var npc: Dictionary={"id":"m523npc:qa-27","name":display.display,"source523_earth_object_class_id":27,"source523_actions":TOWN.actions_for_class(27),"position":[at.x,at.y]}
	w.field_map.data.npc_spawn.append(npc)
	w._open_town_npc_function(npc)
	for i: int in 5:await process_frame
	var window: Object=ctl.get("_store_window")
	if not check(window!=null and window.is_open() and window._manual,"Store_Sale and Store_Cart are open: "+str([window!=null and window.is_open(),window._manual if window!=null else null,w.hud.get("last_message")])):return
	w.gold=3000000
	w._update_hud()
	var picks: Array=[]
	for i: int in mini(4,window.goods().size()):
		var info: Dictionary=limits_of(w,int(window.goods()[i].id))
		if info.get("ok",false) and info.net>0 and info.maximum>20:picks.append({"index":i,"id":int(window.goods()[i].id),"raw":info})
	if not check(picks.size()>=2,"two stackable goods in sight"):return
	potion=await stock_potion(w)
	if potion.is_empty() or not read_scroll(w):return
	remember(w)
	var a: Dictionary=picks[0]
	var b: Dictionary=picks[1]
	# One, several, MAX and the two weight shares of a single product.
	await buy(w,window,"one",[[a,1]])
	await buy(w,window,"several",[[a,7]])
	await buy(w,window,"MAX",[[a,-1]])
	await buy(w,window,"49.9%",[[a,-499]])
	await buy(w,window,"82.9%",[[a,-829]])
	# A cart of two products, the second one typed or as a share.
	await buy(w,window,"cart",[[a,3],[b,2]])
	await buy(w,window,"cart with a share",[[a,3],[b,-829]])
	await too_heavy(w,window,a)
	await new_price(w,window,a,b)
	await keypad_without_cart(w,window,a)
	await sale(w,window,potion)
	done=true
	window.close()

func limits_of(w: Node, id: int) -> Dictionary:
	var quote: Dictionary=w.source_shop.preview_merchant(id)
	return w.source_shop.bag_limits(quote,{}) if quote.ok and quote.payment_binding.get("gold",false) and not quote.get("physical_equipment",false) else {}

## A potion the character really drinks.
func stock_potion(w: Node) -> String:
	for name: String in w.inventory.keys():
		if name.contains("체력 회복제") and int(w.inventory[name])>30 and await drink(w,name):return name
	check(false,"the character holds a potion it can drink: "+str(w.inventory.keys().slice(0,12)))
	return ""

## The bag before any purchase, with the use ledger of its stacks.
func remember(w: Node) -> void:
	start=[w.inventory.duplicate(true),w.item_instances.duplicate(true),w.consumable_service.export_state()]

func again(w: Node) -> void:
	w.inventory=start[0].duplicate(true)
	w.item_instances=start[1].duplicate(true)
	w.consumable_service.import_state(start[2].duplicate(true))
	w.gold=3000000
	buff(w,true)
	w._refresh_inventory_hud(true)

func drink(w: Node, name: String) -> bool:
	var before: int=int(w.inventory.get(name,0))
	w.item_use_cooldowns.clear()
	w.hp=maxi(1,int(w.max_hp)/4)
	w._activate_inventory_input(name,true)
	return int(w.inventory.get(name,0))==before-1

## What goes on while the player looks at the question.
func hunt(w: Node, buff_ends: bool=true) -> void:
	check(await drink(w,potion),"a potion is drunk meanwhile")
	w.gold+=137
	if buff_ends:buff(w,false)
	w._update_hud()
	await process_frame

## The scroll's own buff, on or ended.
func buff(w: Node, on: bool) -> void:
	w.active_item_buffs=w.active_item_buffs.duplicate(true)
	if on:w.active_item_buffs.merge(weight_buff.duplicate(true),true)
	else:
		for name: String in weight_buff:w.active_item_buffs.erase(name)
	w._stat_memo.clear()
	w._update_hud()

func read_scroll(w: Node) -> bool:
	if not check(SUPPLY.commit(w,[{"item_class_id":WEIGHT_SCROLL,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"twilight_test"}),"a weight scroll is held"):return false
	var before: Dictionary=w.active_item_buffs.duplicate(true)
	var room: int=w._carrying_capacity()
	w.item_use_cooldowns.clear()
	for name: String in w.inventory.keys():
		if name.ends_with("#"+str(WEIGHT_SCROLL)):w._activate_inventory_input(name,true)
	for name: String in w.active_item_buffs:
		if not before.has(name):weight_buff[name]=w.active_item_buffs[name].duplicate(true)
	w._stat_memo.clear()
	return check(not weight_buff.is_empty() and w._carrying_capacity()>room,"its buff carries more: %d -> %d" % [room,w._carrying_capacity()])

## `count` < 0: MAX (-1) or a weight share.
func choose(window: Object, pick: Dictionary, count: int) -> bool:
	if count>0:return await stage(window,pick.index,count)
	if count==-1:
		await _tap(PURCHASE.button_point(window._list.content.get_child(pick.index).source_nodes[4444]))
		await _tap(PURCHASE.keypad_point(window.calculator,"Nd_Keypad/Btn_Max"))
		await _tap(PURCHASE.keypad_point(window.calculator,"Btn_Select"))
		return check(window.order.pending.get("count",0)>1,"MAX staged "+str(window.last_result.get("reason","")))
	if not await stage(window,pick.index,1):return false
	await _tap(PURCHASE.button_point(window.weight_max.scene.source_nodes[45872 if count==-499 else 44512]))
	return check(window.order.pending.get("target")==-count,"weight share staged")

func buy(w: Node, window: Object, label: String, wanted: Array) -> void:
	again(w)
	await process_frame
	for pick: Array in wanted:
		if not await choose(window,pick[0],pick[1]):return
	var lines: Dictionary=window.order.lines.duplicate(true)
	await hunt(w)
	var gold: int=w.gold
	var revision: int=w.source_shop.state.revision
	var held: Dictionary=w.inventory.duplicate()
	var point: Vector2=PURCHASE.button_point(window.order.scene.source_nodes[35228])
	await _tap(point)
	await _tap(point)
	var result: Dictionary=window.last_purchase
	if not check(result.get("ok",false),label+" is bought while hunting: "+str(result.get("reason",""))):return
	var cost: int=0
	var got: Array=[]
	for pick: Array in wanted:
		var line: Dictionary=lines[pick[0].id]
		var lots: int=(int(w.inventory.get(line.raw.name,0))-int(held.get(line.raw.name,0)))/int(line.raw.bundle)
		cost+=lots*int(line.raw.cost)
		got.append([line.count,lots])
		check(lots==line.count if pick[1]>0 else lots>0 and lots<=line.count,label+" gives the typed count, or at most the shown one: "+str(got))
	check(w.gold==gold-cost and w.source_shop.state.revision==revision+1,label+" is paid once for what came")
	check(w._inventory_weight_units()<=w._carrying_capacity()*w.carried_weight.scale,label+" keeps the weight limit")
	var less: bool=got.any(func(pair: Array) -> bool:return pair[0]!=pair[1])
	check(less==result.get("bought_less",false),label+" says when it bought less: "+str(result.reason))
	evidence[label]={"shown_and_bought":got,"reason":result.reason}

## A typed count that really no longer fits is refused with the real reason.
func too_heavy(w: Node, window: Object, pick: Dictionary) -> void:
	again(w)
	if not await choose(window,pick,-1):return
	window.order.lines[pick.id].most=false
	var gold: int=w.gold
	var held: int=int(w.inventory.get(pick.raw.name,0))
	buff(w,false)
	await _tap(PURCHASE.button_point(window.order.scene.source_nodes[35228]))
	var reason: String=str(window.last_purchase.get("reason",""))
	check(not window.last_purchase.get("ok",true) and "무게" in reason and w.gold==gold and int(w.inventory.get(pick.raw.name,0))==held,"too much for the bag names the weight: "+reason)

## Another price than the shown one is still refused, alone and in a cart.
func new_price(w: Node, window: Object, a: Dictionary, b: Dictionary) -> void:
	for picks: Array in [[a],[a,b]]:
		for pick: Dictionary in picks:
			if not await choose(window,pick,2):return
		var line: Dictionary=window.order.lines[a.id]
		line.raw=line.raw.merged({"cost":int(line.raw.cost)-1},true)
		var before: Array=[w.gold,w.inventory.duplicate(true),w.source_shop.state.revision]
		await _tap(PURCHASE.button_point(window.order.scene.source_nodes[35228]))
		check(not window.last_purchase.get("ok",true) and str(window.last_purchase.get("reason",""))==SHOP.CHANGED and before==[w.gold,w.inventory,w.source_shop.state.revision],"another price is refused, nothing is paid: "+str(window.last_purchase))

## The shops without a cart: the plain keypad and its weight question.
func keypad_without_cart(w: Node, window: Object, pick: Dictionary) -> void:
	var runtime: Object=w.source_shop
	for target: int in [0,499,829]:
		again(w)
		var limits: Dictionary=runtime.bag_limits(runtime.quote_merchant(pick.id,1))
		var count: int=int(limits.maximum) if target==0 else SHOP.weight_lots(limits,target)
		await hunt(w)
		var gold: int=w.gold
		var held: int=int(w.inventory.get(pick.raw.name,0))
		var result: Dictionary=runtime.buy_merchant(pick.id,count,SHOP.Delivery.BAG,true) if target==0 else runtime.buy_merchant_at_weight(pick.id,count,target,limits)
		var got: int=(int(w.inventory.get(pick.raw.name,0))-held)/int(pick.raw.bundle)
		check(result.get("ok",false) and got>0 and got<=count and w.gold==gold-got*int(pick.raw.cost),"keypad %d buys at most the shown count: %d of %d %s" % [target,got,count,result.get("reason","")])

## A listed stack that AUTO uses from sells what is left, at the same price.
func sale(w: Node, window: Object, item: String) -> void:
	# The bought potions join the stack in use before the list is drawn.
	await hunt(w)
	var rows: Array=STORE.rows_of(w.inventory,w.item_instances,w).filter(func(row: Dictionary) -> bool:return row.name==item)
	if not check(rows.size()>0,"the bought goods are in the bag list: "+str(STORE.rows_of(w.inventory,w.item_instances,w).map(func(row: Dictionary) -> String:return str(row.name)))):return
	var row: Dictionary=rows[0]
	var decision: Dictionary=preload("res://scripts/shop/sellable523.gd").decide(w,row,window._diamonds)
	if not check(decision.ok,"the merchant buys them back: "+str(decision.get("reason",""))):return
	var id: String=str(row.instance_id)
	var held: int=SaleBatch.held(w,item,id)
	var lines: Array=[{"name":item,"id":id,"quantity":held,"route":decision.route,"row":row,"shown":item}]
	var plan: Dictionary=SaleBatch.quote(w,lines,window._diamonds)
	if not check(plan.ok and held>1,"the whole stack is priced "+str(plan)):return
	await hunt(w)
	if not check(SaleBatch.held(w,item,id)==held-1,"one of the listed stack is used: %d of %d" % [SaleBatch.held(w,item,id),held]):return
	var gold: int=w.gold
	var changed: Dictionary=SaleBatch.sell(w,lines,int(plan.payment)+held,window._diamonds)
	check(not changed.ok and w.gold==gold and SaleBatch.held(w,item,id)==held-1,"another price is refused: "+str(changed))
	var sold: Dictionary=SaleBatch.sell(w,lines,int(plan.payment),window._diamonds)
	@warning_ignore("integer_division")
	var unit: int=int(plan.payment)/held
	check(sold.get("ok",false) and sold.get("sold_less",false) and w.gold==gold+unit*(held-1) and SaleBatch.held(w,item,id)==0,"what is left is sold: "+str(sold.get("reason","")))
	evidence["sale"]=sold.get("reason","")
