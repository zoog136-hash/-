extends SceneTree
## 사용자 보고 2026-12-07 (Android) "던전 컬렉션쪽 5000개 안되더라도 1개씩도
## 등록 가능하도록 (15000개 등등 전개 개별 등록 가능하도록)".
## The 아이템 컬렉션 던전 tab (ItemBookCollectionMainTabType Dungeon) lists
## cards needing 1,000-25,000 copies of a dungeon token. With the private 523
## pack, through actual Main and the original ItemBook window (real touches):
## 1. every Dungeon card needing more than one copy accepts a single held copy
##    (일부 등록, progress k/N);
## 2. one 15000-class card is filled step by step from the original window:
##    1 copy, then 3 more, then a plain bag count (an old save's name-only
##    balance, before: never counted - "등록할 아이템이 없습니다"), each a
##    committed save that survives a reload, the slot showing k/N;
## 3. the remaining amount is offered again (빨간 점 / Item_Possible) while
##    copies are held, and nothing is offered once the bag is empty.
## Without the pack: a synthetic check of the plain-count key parser only.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const SUPPLY=preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const BOOK=preload("res://scripts/collections/item_book523_runtime.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_item_book_window.gd")
const ORIGIN={"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}
var checks: int=0
var failures: Array[String]=[]
var pack_checked: bool=false
var stats: Dictionary={}
var w: Node
var h: Node
var book_window: RefCounted

func _initialize() -> void:_run.call_deferred()

func ck(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("DUNGEON_COLLECTION_PARTIAL_FAIL ",label)
	return ok

func frames(count: int=2) -> void:
	for _i: int in count:await process_frame

func tap(control: Control, label: String) -> bool:
	if not ck(is_instance_valid(control) and control.is_visible_in_tree(),label+" touch owner is visible"):return false
	var point: Vector2=control.get_global_transform_with_canvas()*(control.size*.5)
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=7;event.pressed=pressed;event.position=point
		root.push_input(event,true)
		await process_frame
	return true

func area(node: Node) -> Control:
	var button: Node=node.get_meta("source_button",null) if is_instance_valid(node) else null
	return button.get("_input_area") if is_instance_valid(button) else null

func root_button(path: String) -> Control:
	var shown: Dictionary=book_window._locate(book_window._scene,book_window._out,path)
	return area(shown.player.source_nodes.get(shown.offset)) if shown.get("ok",false) else null

func row_action(method: StringName, args: Array) -> Control:
	for node: Node in book_window._scene.find_children("*","Node2D",true,false):
		if not node.has_meta("source_button"):continue
		var button: Node=node.get_meta("source_button")
		if not button._input_available():continue
		var action: Callable=button._activation
		if action.get_method()==method and action.get_bound_arguments()==args:return area(node)
	return null

func _synthetic() -> void:
	ck(BOOK.plain_key_id("약탈한 황금 · 원본#162543")==162543,"a plain original stack key names its ItemClass")
	ck(BOOK.plain_key_id("약탈한 황금")==0 and BOOK.plain_key_id("x · 원본#")==0 and BOOK.plain_key_id("x · 원본#12a")==0 and BOOK.plain_key_id("x · 원본#-5")==0,"other bag keys are not plain original stacks")

func _run() -> void:
	_synthetic()
	if not SOURCE.not_installed() and "--no-main" not in OS.get_cmdline_user_args():
		root.size=Vector2i(2048,919)
		w=load("res://Main.tscn").instantiate()
		root.add_child(w);current_scene=w
		w.set_process(false);w.save_timer=-100000
		ck(QA.enter_game(w),"Main class selection")
		await frames(4)
		w.field_population.set_process(false);w.player.set_physics_process(false)
		h=w.hud
		await _pack()
		if is_instance_valid(w):w.queue_free()
		await frames()
	print("DUNGEON_COLLECTION_PARTIAL_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"pack_checked":pack_checked,"pack":stats}, not SOURCE.not_installed() and "--no-main" not in OS.get_cmdline_user_args(), "partial dungeon collections on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _grant(id: int, amount: int) -> bool:
	var staged: Dictionary=SUPPLY.stage(w,[{"item_class_id":id,"amount":amount,"bless_raw":1,"enchant":0}],ORIGIN)
	if not staged.get("ok",false):return false
	if w._save_game(false,staged.overrides)!=OK:return false
	w.inventory=staged.overrides.inventory;w.item_instances=staged.overrides.item_instances
	w.item_book523._bag_valid=false
	return true

## Every card of the 던전 tab needing more than one copy takes one held copy.
func _every_card(book: RefCounted, rows: Array) -> void:
	var base_inventory: Dictionary=w.inventory
	var base_instances: Dictionary=w.item_instances
	var tried: int=0
	var accepted: int=0
	var amounts: Dictionary={}
	for row: Dictionary in rows:
		for card: Dictionary in row.cards:
			if int(card.amount)<=1 or bool(card.registered):continue
			amounts[int(card.amount)]=true
			var staged: Dictionary=SUPPLY.stage(w,[{"item_class_id":int(card.item_class_id),"amount":1,"bless_raw":int(card.bless),"enchant":int(card.enchant)}],ORIGIN)
			if not ck(staged.get("ok",false),"%s: one dungeon item is issued (%s)" % [str(row.name),str(staged.get("error",""))]):continue
			w.inventory=staged.overrides.inventory;w.item_instances=staged.overrides.item_instances
			book._bag_valid=false
			tried+=1
			var offer: Dictionary=book.quote(str(row.id),str(card.id))
			if ck(offer.get("ok",false) and int(offer.get("count",0))==1 and int(offer.get("required",0))==int(card.amount),
				"%s (%d): one held copy is offered as 일부 등록 1/%d: %s" % [str(row.name),int(card.amount),int(card.amount),str(offer.get("message",""))]):accepted+=1
			w.inventory=base_inventory;w.item_instances=base_instances
	book._bag_valid=false
	stats["multi_copy_cards"]=tried
	stats["accepted_one_copy"]=accepted
	stats["amounts"]=amounts.keys()
	ck(tried>=100 and accepted==tried and amounts.has(15000) and amounts.has(5000),"every 던전 card needing many copies accepts one: "+str(stats))

func _card_row(book: RefCounted, cid: String, card_id: String) -> Dictionary:
	for row: Dictionary in book.rows("Btn_Dungeon"):
		if str(row.id)!=cid:continue
		for card: Dictionary in row.cards:
			if str(card.id)==card_id:return card
	return {}

## One registration through the original window: slot -> 등록 -> 확인.
func _register(cid: String, card_id: String, item: int, label: String) -> bool:
	if not await tap(row_action("_card_pressed",[cid,card_id,false,item]),label+": the dungeon slot"):return false
	if not ck(book_window._detail.get("offer",{}).get("ok",false),label+": the item detail opens and offers 등록 "+str(book_window._detail.get("offer",{}).get("message",""))):return false
	ck(int(book_window._detail.get("offer",{}).get("count",0))>=1,label+": the offer registers what the bag holds")
	if not await tap(root_button("ItemInfo/Btn_Register"),label+": the authored 등록 button"):return false
	var review: Control=h.get_node_or_null("Root/TwilightConfirmation")
	if not ck(is_instance_valid(review),label+": the original registration review opens"):return false
	for _page: int in review._pages.size():
		if not await tap(review.confirm_button,label+": confirm"):return false
	await frames()
	return true

func _pack() -> void:
	pack_checked=true
	var book: RefCounted=w.item_book523
	if not ck(book.prepare(),"the original ItemBook tables load: "+str(book.problem)):return
	var rows: Array=book.rows("Btn_Dungeon")
	if not ck(rows.size()>=100,"the 던전 tab lists its original collections (%d)" % rows.size()):return
	_every_card(book,rows)
	# A 15000-copy card of one token (약탈한 황금 class): the first such card.
	var target: Dictionary={}
	for row: Dictionary in rows:
		for card: Dictionary in row.cards:
			if target.is_empty() and int(card.amount)>=10000 and not bool(card.registered):
				var record: Dictionary=w._catalog_item_from_source_id("m523:item:%d" % int(card.item_class_id))
				if not record.is_empty() and int(w.catalog_item_variant_count.get(str(record.name),0))==1:
					target={"cid":str(row.id),"card":str(card.id),"item":int(card.item_class_id),"amount":int(card.amount),"name":str(row.name),"key":str(record.name)}
	if not ck(not target.is_empty(),"a large-count 던전 card"):return
	stats["card"]=target
	var key: String=target.key
	# The window.
	if not ck(h.open_item_book(),"the original 아이템 컬렉션 window opens"):return
	book_window=h.original_main_ui_controller.feature_window("item_book")
	if not ck(book_window!=null and book_window.is_open(),"the original ItemBook_All is open"):return
	book_window._select_tab("Btn_Dungeon")
	ck(book_window._open_search().get("ok",false),"the authored ItemBook search opens")
	ck(book_window.apply_search_query(target.name).get("ok",false),"the dungeon collection name is searched")
	await frames()
	if not ck(book_window._shown.any(func(r: Dictionary)->bool:return str(r.id)==target.cid),"the dungeon collection is listed in the 던전 tab"):return
	ck(not _card_row(book,target.cid,target.card).get("possible",true),"nothing held: the card is not offered")
	# Step 1: a single copy.
	var held: int=int(w.inventory.get(key,0))
	if not ck(_grant(target.item,1),"one token is issued"):return
	book_window.refresh()
	await frames()
	ck(bool(_card_row(book,target.cid,target.card).get("possible",false)),"one held copy marks the slot 등록 가능 (Item_Possible)")
	if not await _register(target.cid,target.card,target.item,"1 copy"):return
	ck(book.card_progress(target.cid,target.card)==1 and not book.card_registered(target.cid,target.card),"the card is 1/%d after registering one copy" % target.amount)
	ck(int(w.inventory.get(key,0))==held,"the registered copy left the bag")
	var slot_text: String=str(WINDOW.slot_spec(false,false,false,target.amount,Callable(),1)["Panel/Text_Amount"].text)
	ck(slot_text.begins_with("1/") and slot_text.replace(",","").ends_with(str(target.amount)),"the slot shows 1/%d (%s)" % [target.amount,slot_text])
	# Step 2: three more copies.
	if not ck(_grant(target.item,3),"three more tokens are issued"):return
	book_window.refresh()
	await frames()
	if not await _register(target.cid,target.card,target.item,"3 copies"):return
	ck(book.card_progress(target.cid,target.card)==4,"the card is 4/%d" % target.amount)
	# Step 3: an old save's plain bag count (no physical receipt).
	w.inventory[key]=int(w.inventory.get(key,0))+2
	w.mark_ownership_changed()
	book._bag_valid=false
	book_window.refresh()
	await frames()
	ck(bool(_card_row(book,target.cid,target.card).get("possible",false)),"a plain bag count of the token is offered")
	if not await _register(target.cid,target.card,target.item,"plain count"):return
	ck(book.card_progress(target.cid,target.card)==6 and int(w.inventory.get(key,0))==held,"the plain count is registered (6/%d) and left the bag" % target.amount)
	ck(not _card_row(book,target.cid,target.card).get("possible",true),"an empty bag offers nothing more")
	# Durable: a reload keeps 6/N and the card stays open.
	ck(w._save_game(true)==OK,"the game saves")
	w._load_game(true)
	await frames()
	book=w.item_book523
	ck(book.card_progress(target.cid,target.card)==6 and not book.card_registered(target.cid,target.card) and not book.complete(target.cid),"reload keeps the 일부 등록 progress 6/%d" % target.amount)
	ck(int(_card_row(book,target.cid,target.card).get("progress",0))==6,"the reloaded window row shows the progress")
	stats["progress_after_reload"]=book.card_progress(target.cid,target.card)
	h._close_workspace()
	await frames()
