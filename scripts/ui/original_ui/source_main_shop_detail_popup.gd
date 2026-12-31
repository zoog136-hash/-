extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 상품 상세 popup of the shop (Shop_Popup_Info_Detail), opened
## by a card's magnifier (Shop_List_Slot Btn_Tooltip). Loaded on the first tap.
## - 지급 상품 상세 정보: what a purchase of one gives here, built from the shop
##   runtime's own goods (_products) and the box definitions it opens, in the
##   line style of the original texts, and this game's own purchase limits. The
##   original text (MarketPurchase_Korean.DescriptionDescID) is not shown: it
##   promises paid 다이아 and names account, server and daily limits this game
##   does not have. tests/shop_card_detail_main_test.gd compares both.
## - 확률 정보, for draws only: every card of the pool with the weight the
##   purchase rolls (market_draw_quote), nothing else. The rows show no card picture:
##   there is no slot-sized original of it, and the full card art of two pools
##   kept 45 MB of textures after closing. The grade tabs are not mounted.
## 미확인: which MarketPurchaseDetailShowTypeID shows which tabs (the table that
## names them is not in the data); draws are types 14 and 24, all others 4.
const PACKAGES=preload("res://scripts/shop/source523_cash_packages.gd")
const REMOVED=preload("res://scripts/shop/cash_box_removed523.gd")
const PERIOD=preload("res://scripts/loot/item_period_aliases523.gd")
const Inventory=preload("res://scripts/loot/patch523_item_inventory.gd")
const Card=preload("res://scripts/shop/market_card523.gd")
const GenderChange=preload("res://scripts/characters/gender_change523.gd")
const GradeFx=preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
const Wrap=preload("res://scripts/ui/original_ui/source_text_wrap.gd")
const Metrics=preload("res://scripts/ui/original_ui/source_font_metrics.gd")
const ROOT="UI/Shop/Shop_Popup_Info_Detail.csb"
const ROW="UI/FloatingUi/Probability_List_Item.csb"
const DETAIL="Nd_Info_Detail/"
const TEXT_LIST=DETAIL+"ListView_Text"
const TEXT_LABEL=TEXT_LIST+"/Text"
const CHANCE_LIST=DETAIL+"Nd_Probability/ListView_List"
const GRADES: Array[String]=["일반","고급","희귀","영웅","전설","신화"]
const MARKS: Array[String]=["①","②","③","④","⑤","⑥","⑦","⑧","⑨"]
const BLESSING={2:"축복받은 ",3:"저주받은 "}
const UNAVAILABLE: String="구매할 수 없는 상품입니다"
## Over the shop window (150).
const Z_INDEX: int=160
var offer_id: int=0
var body: String=""
## [{name, grade, record, weight, percent}] of a draw, highest grade first.
var chances: Array=[]
var _chance_tab: bool=false

func required_members() -> Array[String]:
	return [ROOT,ROW]

func _root_member() -> String:
	return ROOT

## --- Contents ------------------------------------------------------------------

## The name the bag shows for ItemClass `id` when the shop gives it.
static func item_name(shop: Object, id: int) -> String:
	var resolved: Dictionary=shop._resolve({"unit_id":4,"class_id":id,"amount":1},true,{},0)
	var record: Dictionary=resolved.get("binding",{}).get("record",{}) if resolved.get("ok",false) else {}
	var name: String=Inventory.coin_wallet(id)
	if name.is_empty():name=str(record.get("source_display_name",""))
	if name.is_empty():name=str(shop.catalog.label(int(shop.catalog.record("ItemClass",id).get("DescID",0))))
	return name if not name.is_empty() else str(record.get("name",""))

## One purchase of offer `id`: {ok, reason, goods: [{name, amount, fixed, choices,
## pick}], draw: {category, count, chances}}.
static func contents(shop: Object, id: int) -> Dictionary:
	# 클래스 성별 변경 gives no goods to list, and its original text holds here.
	if id==GenderChange.PURCHASE:return {"ok":true,"reason":"","goods":[],"draw":{},"text":str(shop.catalog.market_offer(id).get("description","")).replace("\r","")}
	var made: Dictionary=shop._products(shop.catalog.market_offer(id),1)
	if not made.get("ok",false):return {"ok":false,"reason":str(made.get("reason","")),"goods":[],"draw":{}}
	var goods: Array=[]
	for token: Dictionary in made.goods:
		match int(token.unit_id):
			4:goods.append(_item(shop,int(token.class_id),int(token.amount)))
			34:goods.append({"name":str(shop.INTANGIBLE_BINDINGS.get(int(token.class_id),"")),"amount":int(token.amount),"fixed":[],"choices":[],"pick":0})
	var draw: Dictionary={}
	var plan: Dictionary=made.get("draw",{})
	if not plan.is_empty():draw={"category":str(plan.category),"count":int(plan.count),"chances":pool_chances(plan)}
	return {"ok":true,"reason":"","goods":goods,"draw":draw}

## A box also names what it always gives and what it lets the player choose.
static func _item(shop: Object, id: int, amount: int) -> Dictionary:
	var result: Dictionary={"name":item_name(shop,id),"amount":amount,"fixed":[],"choices":[],"pick":0}
	var spec: Dictionary=PACKAGES.definition(id)
	var class_id: int=PACKAGES.current_class(shop.world)
	if spec.get("kind")=="bag":
		for entry: Dictionary in spec.entries:
			if entry.given and PACKAGES._eligible(entry,class_id,false):result.fixed.append(_entry(shop,entry))
	elif spec.get("kind")=="select":
		for entry: Dictionary in PACKAGES.options(spec,class_id):result.choices.append(_entry(shop,entry))
		result.pick=int(spec.max)
	return result

static func _entry(shop: Object, entry: Dictionary) -> Dictionary:
	var id: int=PERIOD.canonical(int(REMOVED.KEPT_SUBSTITUTES.get(int(entry.item_class_id),int(entry.item_class_id))))
	var enchant: int=int(entry.get("enchant",0))
	return {"name":("[+%d] " % enchant if enchant>0 else "")+str(BLESSING.get(int(entry.get("bless",1)),""))+item_name(shop,id),"amount":int(entry.amount)}

## Every card of a draw plan with its share; pools hold 1,000,000 weights each.
static func pool_chances(plan: Dictionary) -> Array:
	var found: Dictionary={}
	var whole: int=0
	var seen: Dictionary={}
	for grant: Dictionary in plan.grants:
		var pool: String=str(int(grant.pool_id))
		if seen.has(pool):continue
		seen[pool]=true
		for candidate: Dictionary in plan.pools[pool]:
			var card: Dictionary=candidate.entry
			whole+=int(candidate.weight)
			if not found.has(card.id):found[card.id]={"name":str(card.record.name),"grade":str(card.record.grade),"record":card.record,"weight":0}
			found[card.id].weight+=int(candidate.weight)
	var rows: Array=found.values()
	for row: Dictionary in rows:row["percent"]=100.0*float(row.weight)/float(whole)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var left: int=GRADES.find(a.grade)
		var right: int=GRADES.find(b.grade)
		return left>right if left!=right else (a.weight<b.weight if a.weight!=b.weight else a.name<b.name))
	return rows

## The lines of the detail text, in the style of the original ones.
static func lines_of(made: Dictionary, limits: Dictionary) -> PackedStringArray:
	if made.has("text"):return str(made.text).split("\n")
	var lines: PackedStringArray=["[지급품]"]
	if not made.ok:lines.append(UNAVAILABLE)
	var at: int=0
	if not (made.draw as Dictionary).is_empty():
		var names: Array=made.draw.chances.map(func(row: Dictionary) -> String:return row.grade)
		var grades: Array=GRADES.filter(func(grade: String) -> bool:return grade in names)
		lines.append("%s %s 등급 %s 카드 %s장" % [MARKS[at],"~".join([grades[0],grades[-1]]) if grades.size()>1 else grades[0],made.draw.category,_number(int(made.draw.count))])
		at+=1
	for good: Dictionary in made.goods:
		lines.append("%s %s %s" % [MARKS[mini(at,MARKS.size()-1)],good.name,_number(int(good.amount))+("" if good.name=="마일리지" else "개")])
		at+=1
		for entry: Dictionary in good.fixed:lines.append(" - %s %s개" % [entry.name,_number(int(entry.amount))])
		if good.choices.is_empty():continue
		lines.append(" - 상자 개봉 시")
		for index: int in good.choices.size():
			var choice: Dictionary=good.choices[index]
			lines.append("   %s %s개%s" % [choice.name,_number(int(choice.amount)),"," if index<good.choices.size()-1 else ""])
		lines.append("   중 %d개 선택하여 획득 가능" % int(good.pick))
	var own: PackedStringArray=Card.limit_lines(limits)
	if not own.is_empty():
		lines.append("")
		lines.append("[구매 제한]")
		lines.append_array(own)
	return lines

static func _number(value: int) -> String:
	return preload("res://scripts/ui/korean_amount.gd").grouped(value)

## --- Window --------------------------------------------------------------------

func open(parent: Node, shop: Object, id: int) -> Dictionary:
	var made: Dictionary=contents(shop,id)
	offer_id=id
	chances=made.draw.get("chances",[])
	body="\n".join(lines_of(made,Card.state(shop,id)))
	_chance_tab=false
	return open_window(parent)

func _spec() -> Dictionary:
	var draws: bool=not chances.is_empty()
	var spec: Dictionary={DETAIL+"Btn_Close":{"activate":Callable(self,"_close_requested")},
		DETAIL+"ListView_List":{"exclude":true},DETAIL+"Tab":{"exclude":true},DETAIL+"Tab_Text":{"exclude":draws},DETAIL+"Tab_Probability":{"exclude":not draws},
		TEXT_LIST:{"visible":not _chance_tab},
		# The authored label takes the finger itself: it scrolls its list.
		TEXT_LABEL:{"role":"source_text","text":"","input":Callable(self,"_list_input").bind("/"+TEXT_LIST)},
		DETAIL+"Nd_Probability":{"visible":_chance_tab,"exclude":not draws},
		DETAIL+"Nd_Probability/ListView_Grade":{"exclude":true},DETAIL+"Nd_Probability/Img_GradeBg":{"exclude":true}}
	# 연결 상품 전체 보기, 스텝업 and the effects without a file have nothing here.
	for name: String in ["Shop_Popup_Info_Detail_Sub",DETAIL+"Nd_Btn",DETAIL+"Fx_Popup_LeftUp",DETAIL+"Fx_Popup_RightBottom",DETAIL+"Shop_Popup_StepUp"]:spec[name]={"exclude":true}
	if draws:
		var tab: String=DETAIL+"Tab_Probability/"
		spec[tab+"Btn_Text_On"]={"visible":not _chance_tab}
		spec[tab+"Btn_Text_Off"]={"visible":_chance_tab,"activate":Callable(self,"choose_tab").bind(false)}
		spec[tab+"Btn_Probability_On"]={"visible":_chance_tab}
		spec[tab+"Btn_Probability_Off"]={"visible":not _chance_tab,"activate":Callable(self,"choose_tab").bind(true)}
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	# Every press outside the popup's own controls ends here.
	var guard:=Control.new()
	guard.name="ShopDetailGuard"
	guard.position=Vector2(-4000.0,-4000.0)
	guard.size=Vector2(8000.0,8000.0)
	guard.mouse_filter=Control.MOUSE_FILTER_STOP
	root.add_child(guard)
	root.move_child(guard,0)
	if _chance_tab:
		var placed: Dictionary=_virtual_list(root,out,CHANCE_LIST,chances,_row_geometry(ROW).size,_build_chance)
		return {"ok":true,"rows":chances.size()} if placed.get("ok",false) else placed
	return _fill_text(root,out)

## The list's one original Text, broken at the list's width; long ones scroll.
func _fill_text(root: Node2D, out: Dictionary) -> Dictionary:
	var located: Dictionary=_locate(root,out,TEXT_LABEL)
	if not located.get("ok",false):return located
	var node: Variant=located.player.source_nodes.get(located.offset)
	if not node is Node2D or not node.has_meta("source_text"):return _fail("source_shop_detail_text_missing")
	var label: Object=node.get_meta("source_text")
	var list: Dictionary=_list(root,out,TEXT_LIST)
	if not list.get("ok",false):return list
	var font_size: int=int(label.original_options.fontSize)
	var wrapped: Dictionary=Wrap.lines(label.original_font,body,font_size,float(list.size.x))
	if not wrapped.get("ok",false):return wrapped
	var written: Dictionary=located.player.set_bound_text(located.offset,"\n".join(wrapped.lines))
	if not written.get("ok",false):return written
	var used: float=float((wrapped.lines as PackedStringArray).size())*float(label.source_line_height())
	_scrolls[str(list.key)]={"content":list.content,"min":minf(0.0,float(list.size.y)-used),"value":0.0}
	return {"ok":true,"lines":(wrapped.lines as PackedStringArray).size()}

func _build_chance(row: Dictionary, key: String) -> Dictionary:
	var built: Dictionary=_scene_of(ROW,{"Common_Slot":{"exclude":true},"Panel/Nd_Special":{"exclude":true},"Panel/Label_ItemDsc":{"exclude":true},
		"Panel/Label_ItemName":GradeFx.name_spec(row,str(row.name)),
		"Panel/Label_Probability":{"role":"source_text","text":"%.6f%%" % float(row.percent)}},{},key)
	if built.get("ok",false):built["origin"]=_row_geometry(ROW).origin
	return built

func _stage() -> Dictionary:
	var result: Dictionary=super._stage()
	if result.get("ok",false) and is_open():_scene.z_index=Z_INDEX
	return result

func choose_tab(chance: bool) -> Dictionary:
	if not is_open() or chances.is_empty() or chance==_chance_tab:return {"ok":true}
	_chance_tab=chance
	_scrolls.clear()
	var result: Dictionary=_stage()
	if not result.get("ok",false):_chance_tab=not chance
	return result

func _close_requested() -> Dictionary:
	close()
	return {"ok":true,"closed":true}
