extends SceneTree
## Another tab of the open 상점 changes only the tab marks and the cards; the
## window was built again for it (source_main_shop_window._switch_tab).
## With the original pack, on actual Main at 2000x897, by touch: after each tab
## change the window shows what a newly built one shows (marks, every product,
## each card's name, price, notes and place, list end), its frame and tab bar are
## the same nodes, the columns beyond the view follow within a few frames, old
## cards are gone; a list drag, another tab, a rebuild, the 보관함 and closing in
## the middle of that leave nothing behind.
## Without the pack: the limit and the margin of a card building.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const CALM=preload("res://tests/support/touch_calm.gd")
const SHOP=preload("res://scripts/ui/original_ui/source_main_shop_window.gd")
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var ran: bool=false
var w: Node
var shop: RefCounted

class Panel_ extends Control:
	var entries: Array=[]

class Window_ extends "res://scripts/ui/original_ui/source_main_shop_window.gd":
	func _card(_entry: Dictionary, _panel: Object) -> Dictionary:return {"ok":true,"scene":Node2D.new()}

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("SHOP_TAB_SWITCH_FAIL "+label)
	return ok

func frames(count: int) -> void:
	for i: int in count:await process_frame

func _initialize() -> void:run.call_deferred()

func run() -> void:
	root.size=Vector2i(2000,897)
	limits()
	if PRESENCE.definitions():
		w=load("res://Main.tscn").instantiate()
		root.add_child(w);current_scene=w
		w.save_timer=-100000
		check(QA.enter_game(w,"기사"),"actual Main enters")
		await QA.wait_for_aden_source(self,w)
		await frames(20)
		w.background_save_enabled=false
		await tabs()
		w.queue_free()
		await frames(5)
	print("SHOP_TAB_SWITCH_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},ran,"the shop's tabs on actual Main")))
	quit(0 if failures.is_empty() else 1)

func limits() -> void:
	var panel:=Panel_.new()
	root.add_child(panel)
	var window:=Window_.new()
	window._panel=weakref(panel)
	for id: int in 40:window.products.append({"id":id})
	window._content=Node2D.new()
	root.add_child(window._content)
	var seen: int=(window.card_columns(0).y+1)*2
	check(window._sync_cards(0)==seen and window._cards.size()==seen,"first the columns in view: %d" % seen)
	check(window._sync_cards(SHOP.BUILD_COLUMNS,1)==1 and window._cards.size()==seen+1 and window._cards.has(seen),"then the next card alone")
	while window._sync_cards(SHOP.BUILD_COLUMNS,1)>0:pass
	check(window._cards.size()==seen+SHOP.BUILD_COLUMNS*2,"until the columns beyond the view stand")
	window._content.free()
	panel.free()

func seen_window() -> Array:
	var marks: Array=[]
	for index: int in shop.tabs.size():
		var nodes: Dictionary=shop._tab_buttons[index].source_nodes
		marks.append([nodes[SHOP.TAB_NORMAL].visible,nodes[SHOP.TAB_PRESSED].visible])
	var cards: Array=[]
	var order: Array=shop._cards.keys()
	order.sort()
	for index: int in order:
		var texts: Array=[]
		var card: Node2D=shop._cards[index]
		for offset: int in card.source_nodes:
			var node: Variant=card.source_nodes[offset]
			if is_instance_valid(node) and node.has_meta("source_text"):texts.append([offset,node.visible,str(node.get_meta("source_text").original_options.text)])
		texts.sort()
		cards.append([index,card.position,texts,card.source_nodes[SHOP.PICTURE].visible])
	return [marks,shop.products.map(func(entry: Dictionary) -> int:return int(entry.id)),cards,shop._shown_facts,snappedf(shop._scroll_min,0.1),shop._scroll,shop._content.position,shop._scene.source_nodes[SHOP.STORAGE_NEW].visible]

func live_cards() -> int:
	return shop._content.get_children().filter(func(node: Node) -> bool:return not node.is_queued_for_deletion()).size()

func filled() -> void:
	for i: int in 30:
		if not shop._filling:break
		await process_frame
	check(not shop._filling and not process_frame.is_connected(shop._fill),"the filling ends")

func touch(point: Vector2, index: int=0) -> void:
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=index;event.pressed=pressed;event.position=root.get_final_transform()*point
		root.push_input(event,false)
		await frames(2)

func tab_point(index: int) -> Vector2:
	var node: Node=shop._tab_buttons[index].source_nodes[SHOP.TAB_NORMAL]
	var area: Control=node.get_meta("source_button")._input_area
	return area.get_global_transform_with_canvas()*(area.size*0.5)

func tabs() -> void:
	w.hud.open_shop()
	await frames(8)
	shop=w.hud.original_main_ui_controller._shop_window
	if not check(shop!=null and shop.is_open() and shop.tabs.size()>2,"상점 opens with its tabs"):return
	ran=true
	var frame: Node2D=shop._scene
	var buttons: Dictionary=shop._tab_buttons.duplicate()
	var sizes: Array=[]
	var order: Array=range(1,shop.tabs.size())+[0]
	for index: int in order:
		await CALM.wait(self)
		var point: Vector2=tab_point(index)
		if root.get_visible_rect().grow(-20).has_point(point):await touch(point)
		else:shop.select_tab(index)
		if not check(shop.tab==index,"tab %d by touch" % index):return
		check(shop._scene==frame and shop._tab_buttons==buttons,"the frame and the tab bar stay")
		await filled()
		check(live_cards()==shop._cards.size(),"no card of the tab before is left: %d, %d" % [live_cards(),shop._cards.size()])
		sizes.append([shop.products.size(),shop._cards.size()])
		var switched: Array=seen_window()
		shop._stage()
		check(shop._scene!=frame and seen_window()==switched,"tab %d looks as a newly built window" % index)
		frame=shop._scene
		buttons=shop._tab_buttons.duplicate()
		await frames(2)
	evidence["products and cards"]=sizes
	# In view at once, the rest within the next frames.
	var long: int=0
	for index: int in shop.tabs.size():
		if shop.tabs[index].products.size()>shop.tabs[long].products.size():long=index
	if shop.tab==long:shop.select_tab((long+1)%shop.tabs.size())
	shop.select_tab(long)
	var view: int=mini(shop.products.size(),(shop.card_columns(0).y+1)*2)
	check(shop._cards.size()==view and shop._filling,"the columns in view stand at once: %d" % view)
	# A drag to the end before the rest stands.
	var drag:=InputEventScreenDrag.new()
	drag.relative=Vector2(-1e6,0)
	shop._list_input(drag)
	check(shop._cards.has(shop.products.size()-1),"a drag to the end builds what it shows")
	await filled()
	check(live_cards()==shop._cards.size() and shop._cards.has(shop.products.size()-1),"and it stays")
	# Something else in the middle of the filling.
	var other: int=(long+1)%shop.tabs.size()
	shop.select_tab(other);shop.select_tab(long)
	check(shop._filling and shop._scroll==0.0,"two changes in one frame")
	shop._stage()
	check(not shop._filling,"a rebuild stands whole")
	shop.select_tab(other)
	shop._storage_requested()
	await frames(3)
	check(shop.storage and not shop._filling,"the 보관함 in the middle")
	shop._shop_requested()
	await frames(2)
	shop.select_tab(long)
	shop.close()
	await frames(3)
	check(not shop.is_open() and not shop._filling and not process_frame.is_connected(shop._fill) and shop._card_tree.is_empty(),"closed in the middle: nothing goes on")
