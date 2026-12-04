extends SceneTree
## Exact production routes with isolated inputs; no private pack required.
const GUARDIAN=preload("res://scripts/ui/original_ui/source_main_guardian_find_window.gd")
const BOOK=preload("res://scripts/ui/original_ui/source_main_item_book_window.gd")
const TRADE=preload("res://scripts/ui/original_ui/source_main_trade_window.gd")
const TELEPORT=preload("res://scripts/ui/original_ui/source_main_teleport_window.gd")
const MAP_TRAVEL=preload("res://scripts/maps/current523_map_teleport.gd")
const ROUTER=preload("res://scripts/ui/original_ui/source_button_router.gd")
const BUTTON=preload("res://scripts/ui/original_ui/source_button.gd")
var checks: int=0
var failures: Array[String]=[]

class GuardianFixture extends GUARDIAN:
	var picks: Array[int]=[]
	func _pick(index: int) -> Dictionary:
		picks.append(index)
		return {"ok":true}

class TravelFixture extends Node:
	var gold: int=500
	var level: int=90
	var inventory: Dictionary={"다이아":25}
	var requested_land: int=-1
	func dungeon523_land_ready(land_id: int) -> String:
		requested_land=land_id
		return "설치된 리소스 팩에 이 지역 지도가 없어 입장할 수 없습니다."
	var position_fixture:=Vector2(1.0,2.0)
	func current523_map_teleport_loading(id: String) -> Dictionary:
		return {"ok":false,"reason":"설치된 리소스 팩에 이 지역 지도가 없어 입장할 수 없습니다.","id":id}

class Notices extends Node:
	var last: String=""
	func show_message(message: String) -> void:last=message

class TradeOwner extends Node:
	var source_shop:=RefCounted.new()

class InspectController extends Node:
	var requests: Array=[]
	var closes: Array=[]
	var allow: bool=true
	func try_open_overlay_window(key: String, args: Array) -> Dictionary:
		requests.append([key,args.duplicate()])
		return {"ok":allow,"handled":allow}
	func close_feature_windows(keep: String) -> void:closes.append(keep)

class InspectHud extends Node:
	var original_main_ui_controller:=InspectController.new()

class InspectPack extends RefCounted:
	var manifest: Dictionary={"scenes":{}}
	func _init() -> void:
		for member: String in TRADE.REQUIRED_MEMBERS:manifest.scenes[member]={}

class TradeFixture extends TRADE:
	func open_window(_parent: Node) -> Dictionary:
		return {"ok":true,"focused":result_item,"popup":popup}

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool,title: String) -> void:
	checks+=1
	if not ok: failures.append(title)

func _touch(route: RefCounted,button: Node2D,point: Vector2,pressed: bool,canceled: bool=false,index: int=0) -> void:
	var event:=InputEventScreenTouch.new()
	event.position=point
	event.index=index
	event.pressed=pressed
	event.canceled=canceled
	route.route(event,point,[button])

func _drag(route: RefCounted,button: Node2D,point: Vector2,relative: Vector2,index: int=0) -> void:
	var event:=InputEventScreenDrag.new()
	event.position=point
	event.relative=relative
	event.index=index
	route.route(event,point,[button])

func _run() -> void:
	var guardian:=GuardianFixture.new()
	var router:=ROUTER.new()
	var scene:=Node2D.new()
	root.add_child(scene)
	guardian._scene=scene
	var card:=Node2D.new()
	card.position=Vector2(35,50)
	scene.add_child(card)
	var button:=BUTTON.new()
	card.add_child(button)
	button.bind_activation(Callable(guardian,"_pick").bind(3),Vector2(70,60),true)
	var target:=Node2D.new()
	target.position=Vector2(500,400)
	scene.add_child(target)
	var from:=Vector2(45,30)
	var into:=target.global_position
	button.set_meta(ROUTER.DRAG_META,Callable(guardian,"_drag_card").bind(card,target,Rect2(-70,-50,140,100),3))
	_touch(router,button,from,true)
	_drag(router,button,into,into-from)
	_check(card.position!=Vector2(35,50) and target.modulate.r>1.0,"card follows native pointer and previews authored drop target")
	_touch(router,button,into,false)
	await process_frame
	_check(guardian.picks==[3] and card.position==Vector2(35,50) and target.modulate==Color.WHITE,"target release chooses once, restores visuals")
	_touch(router,button,from,true)
	var outside:=Vector2(200,300)
	_drag(router,button,outside,outside-from)
	_touch(router,button,outside,false)
	await process_frame
	_check(guardian.picks==[3],"release outside target does not choose")
	_touch(router,button,from,true)
	_drag(router,button,into,into-from)
	_touch(router,button,into,false,true)
	await process_frame
	_check(guardian.picks==[3] and card.position==Vector2(35,50),"native cancel restores card and does not choose")
	_touch(router,button,from,true)
	_touch(router,button,from,false)
	await process_frame
	_check(guardian.picks==[3,3],"tap accessibility route chooses once")
	_touch(router,button,from,true)
	_drag(router,button,into,into-from)
	_touch(router,button,into,false)
	guardian.close()
	await process_frame
	_check(guardian.picks==[3,3],"queued drop cannot choose after the window is closed")

	var spell: Dictionary={"ID":45332,"IconID":20}
	var common: Dictionary={"row":{"CharacterClassID":0,"IconID":0},"spell":spell}
	var matching: Dictionary={"row":{"CharacterClassID":4,"IconID":24},"spell":{"ID":45342,"IconID":24}}
	_check(GUARDIAN.reward_icon_contract([common,matching],4).spell.ID==45342,"class-specific exact spell row")
	_check(GUARDIAN.reward_icon_contract([common,matching],3).spell.ID==45332,"unmatched class uses common row only")
	_check(GUARDIAN.reward_icon_contract([{"row":{},"description_spell_candidate":spell}],4).is_empty(),"description candidate cannot supply icon")
	_check(GUARDIAN.reward_icon_contract([common,{"row":{},"spell":{"ID":50,"IconID":30}}],4).is_empty(),"conflicting common icons are held")

	var normal: Dictionary={"item_class_id":42,"enchant":0,"bless":1,"amount":2}
	_check(BOOK.supports_local_offer(normal),"normal +0 exact ItemClass can open same-item offers")
	_check(not BOOK.supports_local_offer(normal.merged({"enchant":1},true)) and not BOOK.supports_local_offer(normal.merged({"bless":2},true)),"normal local offer does not replace enhanced or blessed requirement")
	_check(BOOK.item_requirement_text(normal.merged({"enchant":7},true))=="등록 조건: +7 · 일반 · 2개","original collection requirement stays visible")
	var trade_host:=TradeOwner.new()
	var trade_hud:=Node.new()
	root.add_child(trade_host)
	trade_host.add_child(trade_hud)
	var trade:=TradeFixture.new()
	trade._hud=weakref(trade_hud)
	# Skip table initialization, which needs the private 523 definitions.
	trade.market=RefCounted.new()
	trade.query="동명 장비"
	trade.popup="buy"
	trade.popup_key="42"
	var focused: Dictionary=trade.open(root,"search",42)
	_check(focused.focused==42 and focused.popup.is_empty() and trade.query.is_empty() and trade.popup_key.is_empty(),"exact focus opens offer page without buying or reusing an old popup")
	_check(trade.open(root).focused==0,"ordinary market opens in ordinary search")
	var inspect_hud:=InspectHud.new()
	trade_host.add_child(inspect_hud)
	inspect_hud.add_child(inspect_hud.original_main_ui_controller)
	var book:=BOOK.new()
	book._hud=weakref(inspect_hud)
	book._pack=InspectPack.new()
	book._detail={"registered":false,"option":normal.merged({"book_item_id":18})}
	_check(not book._open_item_trade(43,18).ok and not book._open_item_trade(42,19).ok and inspect_hud.original_main_ui_controller.requests.is_empty(),"same name or stale requirement cannot open another item")
	_check(book._open_item_trade(42,18).ok and inspect_hud.original_main_ui_controller.requests==[["trade",["search",42]]] and inspect_hud.original_main_ui_controller.closes==["trade"],"collection requests inspection and leaves after the exact scene opens")
	book._detail.option.enchant=1
	_check(not book._open_item_trade(42,18).ok and inspect_hud.original_main_ui_controller.requests.size()==1,"a changed enhancement variant cannot reuse the old action")
	book._detail.option.enchant=0
	inspect_hud.original_main_ui_controller.allow=false
	_check(not book._open_item_trade(42,18).ok and inspect_hud.original_main_ui_controller.closes==["trade"],"unavailable trade scene does not dismiss the collection")
	var travel_world:=TravelFixture.new()
	var travel_hud:=Notices.new()
	root.add_child(travel_world)
	travel_world.add_child(travel_hud)
	var travel:=TELEPORT.new()
	travel._world=weakref(travel_world)
	travel._hud=weakref(travel_hud)
	travel._selected="m523area:913"
	var refused: Dictionary=await travel._teleport_requested_impl(true)
	_check(refused.handled and not refused.ok and not refused.moved,"missing original terrain does not report successful travel")
	_check(not travel_hud.last.is_empty() and travel_world.gold==500 and travel_world.position_fixture==Vector2(1,2),"refusal is shown and no balance or position is adopted")
	var table_requested: bool=not OS.get_environment("TWILIGHT_PATCH523_CONTENT").is_empty()
	if table_requested:
		var source: Dictionary=MAP_TRAVEL.destination("m523area:913")
		_check(source.get("bounds")==[33381,32354,33382,32355] and source.get("land_id")==4 and source.get("price")==10,"exact Hadin Dragon Valley source row, not a fabricated landing")
		var missing: Dictionary=MAP_TRAVEL.quote(travel_world,"m523area:913")
		_check(not missing.ok and not missing.has("changes") and travel_world.requested_land==4 and travel_world.inventory["다이아"]==25,"exact route to an unavailable Land creates no debit")
	travel_world.queue_free()
	trade_host.queue_free()
	print("AUDIT1178_SOURCE_UI_LINKS_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"fixture_only":true,"original_map_definitions_checked":table_requested}))
	quit(0 if failures.is_empty() else 1)
