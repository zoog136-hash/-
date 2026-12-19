extends SceneTree
## 거래소 memory (523.1380: "거래소만 들어가면 꺼지네"; MemAvailable fell to
## 69 MB in the exchange and nothing was released on close).
## - scripts/exchange/trade523_market.gd keeps per-item verdicts and row
##   fields only; whole original definitions stay with the definitions' own
##   bounded LRU and are read on demand (item() still returns them).
## - scripts/ui/original_ui/source_main_trade_window.gd keeps the shared item
##   icon texture cache within a small allowance above its size at open while
##   browsing, and trims it back to that size, frees the window scenes and
##   drops this opening's lists when the window closes.
## Pack-free: the source_pack texture-cache trim. With the private pack
## (-- --source523-pack=<dir>) the actual Main menu tile opens Trade_All:
## category browse, keypad name search, the offer list, the purchase popup
## and a purchase still work; after closing, the node count is back at its
## level before the open, the icon cache at its size before the open, and a
## reopen lists the same rows.
const PRESENCE=preload("res://tests/pack_presence.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_trade_window.gd")
const MARKET=preload("res://scripts/exchange/trade523_market.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
const UI_ICONS=preload("res://scripts/ui/source523_original_ui_icons.gd")
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var main_checked: bool=false

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:failures.append(label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_pack_free()
	if PRESENCE.definitions() and not SOURCE.rows("UITradeMarketCategory").is_empty():
		await _main()
	for failure: String in failures:printerr("TRADE523_MEMORY_RELEASE_FAIL ",failure)
	print("TRADE523_MEMORY_RELEASE_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},main_checked,"exchange memory release on actual Main")))
	quit(0 if failures.is_empty() else 1)

static func _texture() -> ImageTexture:
	return ImageTexture.create_from_image(Image.create(8,8,false,Image.FORMAT_RGBA8))

func _pack_free() -> void:
	var pack=PACK.new()
	var kept: Array=[]
	for index: int in range(4):
		var texture: ImageTexture=_texture()
		kept.append(texture)
		pack._texture_cache.remember("t%d" % index,texture,1024)
	check(pack.texture_cache_resident_bytes()==4096,"the pack reports its texture cache bytes")
	pack.trim_texture_cache(2048)
	check(pack.texture_cache_resident_bytes()==2048,"a trim keeps the newest entries up to the target")
	check(pack._texture_cache.lookup("t0")==kept[0] and pack.texture_cache_resident_bytes()==3072,"a trimmed texture still shown elsewhere is found again (weak hit)")
	pack.trim_texture_cache(0)
	kept.clear()
	pack.trim_texture_cache(0)
	check(pack._texture_cache.metrics().tracked_entries==0,"a trimmed texture no one shows is forgotten")
	var window=WINDOW.new()
	window._trim_icon_caches(0)
	check(window._icon_cache_floors==null,"a window that never opened trims nothing")

static func _records_held(market: RefCounted) -> int:
	var held: int=0
	for entry: Variant in market._item_cache.values():
		if entry is Dictionary and entry.get("item") is Dictionary and (entry.item as Dictionary).has("record"):held+=1
	return held

static func _icon_cache_bytes() -> int:
	var total: int=0
	for pack: Variant in UI_ICONS.packs_by_manifest.values():
		if pack is Object and pack.has_method("texture_cache_resident_bytes"):total+=int(pack.texture_cache_resident_bytes())
	return total

static func _subtree_counts(node: Node) -> Dictionary:
	var counts: Dictionary={"_total":node.get_child_count(true)}
	var stack: Array[Node]=[node]
	var total: int=0
	while not stack.is_empty():
		var current: Node=stack.pop_back()
		for child: Node in current.get_children(true):
			total+=1
			stack.append(child)
	counts["_all"]=total
	for child: Node in node.get_children(true):
		var n: int=0
		var inner: Array[Node]=[child]
		while not inner.is_empty():
			var c: Node=inner.pop_back()
			n+=1
			inner.append_array(c.get_children(true))
		counts[str(child.name)+"#"+child.get_class()]=n
	return counts

static func _nodes() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))

func _touch(control: Control) -> void:
	var position: Vector2=control.get_global_transform_with_canvas()*(control.size*.5)
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=7;event.pressed=pressed;event.position=position
		root.push_input(event,true)
		await process_frame

func _frames(count: int) -> void:
	for frame: int in range(count):await process_frame

func _open_from_menu(hud: Node) -> RefCounted:
	var tile: Control=hud.workspace.find_child("MenuTile_exchange",true,false)
	check(is_instance_valid(tile) and tile.is_visible_in_tree(),"actual Main menu has the exchange touch target")
	if not is_instance_valid(tile):return null
	hud.menu_scroll_view.ensure_control_visible(tile)
	await process_frame
	await _touch(tile)
	await _frames(2)
	var window: RefCounted=hud.original_main_ui_controller.feature_window("trade")
	return window if window!=null and window.is_open() else null

static func _list_key(window: RefCounted, member: String) -> String:
	for key: String in window._scrolls:
		if window._scrolls[key].get("member")==member:return key
	return ""

func _yes_button(window: RefCounted) -> Control:
	for button: Node in window._scene.find_children("Btn_Yes","Node2D",true,false):
		if button.has_meta("source_button") and button.is_visible_in_tree():return button.get_meta("source_button")._input_area
	return null

func _main() -> void:
	root.size=Vector2i(2048,919)
	var w: Node=(load("res://Main.tscn") as PackedScene).instantiate()
	root.add_child(w);current_scene=w;w.set_process(false);w.save_timer=-100000
	check(load("res://tests/qa_class_selection.gd").enter_game(w),"Main enters with the original definitions")
	w.player.set_physics_process(false);w.field_population.set_process(false)
	await _frames(3)
	var hud: Node=w.hud
	hud.toggle_menu()
	await _frames(3)
	# Two HUD-owned pieces are built on their first use and then kept for
	# reuse, whatever window caused it: the original loot/system notice line
	# (Common_SystemMessage, shown for the purchase grant) and the buff row's
	# "활성 효과 없음" label (the first HUD stat publish; World processing is
	# off here). Build both now so the count measures only the exchange.
	var ui: Variant=hud.original_main_ui_controller
	if is_instance_valid(ui) and ui.show_loot_notice(" ",Color.WHITE):ui.hide_loot_notice()
	hud._publish_active_buffs(w.active_skill_buffs)
	await _frames(3)
	var nodes_before: int=_nodes()
	var hud_before: Dictionary=_subtree_counts(hud)
	var icons_before: int=_icon_cache_bytes()
	var window: RefCounted=await _open_from_menu(hud)
	if window==null:
		check(false,"actual HUD opens the original market");w.queue_free();await process_frame;return
	main_checked=true
	var market: RefCounted=window.market
	# Browse every original category, one tap per frame, as touches arrive.
	var counts: Dictionary={}
	var most_icons: int=0
	var listed: int=0
	for top: Dictionary in market.categories():
		var opened: Dictionary=window._top_pressed(int(top.id))
		check(opened.get("handled",false),"category %d stages" % int(top.id))
		counts[int(top.id)]=window._view.get("items",[]).size()
		listed+=int(counts[int(top.id)])
		await process_frame
		most_icons=maxi(most_icons,_icon_cache_bytes())
		for child: Dictionary in top.children:
			window._category_pressed(int(child.id))
			await process_frame
			most_icons=maxi(most_icons,_icon_cache_bytes())
	check(listed>0,"the original categories list TWILIGHT items: %d" % listed)
	check(_records_held(market)==0 and market._item_cache.size()>0,"the market keeps verdicts, not whole original definitions: %d of %d" % [_records_held(market),market._item_cache.size()])
	check(most_icons<=icons_before+WINDOW.ICON_CACHE_SLACK_BYTES,"browsing keeps the icon cache within its allowance: %d <= %d" % [most_icons,icons_before+WINDOW.ICON_CACHE_SLACK_BYTES])
	# Keypad name search -> one item's offers -> the purchase popup -> buy.
	window._reset_search()
	var first: Dictionary={}
	for top: Dictionary in market.categories():
		var rows: Array=market.search(int(top.id)).filter(func(r: Dictionary)->bool:return int(r.count)>0 and int(r.get("bless_raw",1))==1)
		if not rows.is_empty():
			first=rows[0]
			break
	check(not first.is_empty(),"an ordinary item is on sale today")
	if first.is_empty():
		window._close_requested();w.queue_free();await process_frame;return
	var info: Dictionary=market.item(int(first.item_class_id))
	check(info.get("record") is Dictionary and not (info.record as Dictionary).is_empty() and str(info.name)==str(first.name),"item() still returns the checked original definition")
	window._open_keypad();await process_frame
	window._editor.text=str(first.name)
	var searched: Dictionary=window._apply_query()
	var found: Array=window._view.get("items",[]).filter(func(r: Dictionary)->bool:return int(r.item_class_id)==int(first.item_class_id))
	check(searched.get("handled",false) and not found.is_empty(),"keypad name search lists the item: "+str(first.name))
	window._item_pressed(int(first.item_class_id))
	var offers: Array=window._view.get("listings",[])
	check(not offers.is_empty() and offers.size()==market.listings(int(first.item_class_id)).size(),"the sell list shows the item's offers")
	if offers.is_empty():
		window._close_requested();w.queue_free();await process_frame;return
	var offer: Dictionary=offers[0]
	w.inventory["다이아"]=int(offer.bundle_price)+1000
	check(w._save_game(true)==OK,"test wallet saved")
	var name: String=str(offer.name)
	window._listing_pressed(str(offer.key))
	check(window.popup=="buy" and window.popup_key==str(offer.key) and market.quote_buy(str(offer.key)).get("ok",false),"the offer opens the purchase popup with a valid quote")
	var yes: Control=_yes_button(window)
	check(is_instance_valid(yes),"purchase confirmation is visible")
	var bag_name: String=str((info.record as Dictionary).get("name",""))
	var before_held: int=int(w.inventory.get(bag_name,0))
	if is_instance_valid(yes):await _touch(yes)
	check(int(w.inventory.get("다이아",0))==1000 and window.popup.is_empty(),"Btn_Yes buys the offer for its price")
	check(int(w.inventory.get(bag_name,0))==before_held+int(offer.bundle_size),"the bought lot reaches the bag: %s %d -> %d" % [bag_name,before_held,int(w.inventory.get(bag_name,0))])
	evidence["bought"]=name
	# Close: window scenes, this opening's lists and the icon frames go.
	window._reset_search()
	await process_frame
	window._close_requested()
	await _frames(3)
	var nodes_after: int=_nodes()
	evidence["nodes"]={"before_open":nodes_before,"after_close":nodes_after}
	var hud_after: Dictionary=_subtree_counts(hud)
	var grown: Dictionary={}
	for key: String in hud_after:
		if int(hud_after[key])!=int(hud_before.get(key,0)):grown[key]=[hud_before.get(key,0),hud_after[key]]
	evidence["hud_children"]=grown
	evidence["icon_cache"]={"before_open":icons_before,"browse_max":most_icons,"after_close":_icon_cache_bytes()}
	check(not window.is_open() and window._scene==null and window._scrolls.is_empty() and window._view.is_empty(),"closing frees the window scene and its lists")
	# The world keeps streaming map blocks and monsters meanwhile; the UI
	# subtree is the exchange's. Only the keypad's one reused LineEdit
	# (TradeWindowSearch, created on the first search) stays.
	var editor: int=1 if is_instance_valid(window._editor) and hud.is_ancestor_of(window._editor) else 0
	check(int(hud_after._all)==int(hud_before._all)+editor,"the HUD node count returns to its level before the open: %d -> %d (+%d search field)" % [int(hud_before._all),int(hud_after._all),editor])
	check(_icon_cache_bytes()<=icons_before,"closing trims the icon cache back to its size at open")
	check(_records_held(market)==0,"no whole definitions stay with the closed market")
	# Reopen: the same rows, still without whole definitions.
	if hud.workspace.visible:hud.toggle_menu()
	await _frames(2)
	hud.toggle_menu()
	await _frames(3)
	var again: RefCounted=await _open_from_menu(hud)
	check(again==window,"the exchange reopens from the menu")
	if again!=null:
		var top_id: int=int(counts.keys()[0])
		window._top_pressed(top_id)
		check(window._view.get("items",[]).size()==int(counts[top_id]),"a reopened market lists the same rows")
		window._close_requested()
		await _frames(2)
	w.queue_free()
	await process_frame
