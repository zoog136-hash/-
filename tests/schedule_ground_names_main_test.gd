extends SceneTree
## The original 스케줄 window's 사냥터 rows (Schedule_List_Hunt_*) show each
## ground's Territories.Name without its internal [tags] ("[필드] [글루디오]
## 깊은 어둠의 숲속" -> "깊은 어둠의 숲속"), the same as the map teleport list's
## fallback. TWILIGHT approximation: no table holds a unique client label per
## ground (Territories.DescID texts repeat: "거친 황야" for four field grounds).
## Label_Title is auto-sized (isCustomSize 0) and its ListView_Title (195
## wide) does not clip, so the tagged name ran under the Sp_Icn_Pay coin.
## Pack-free: the tag stripping.
## With --source523-pack on actual Main: 전체 메뉴 → 스케줄 by touch; all 80
## ground names are distinct in their list, none keeps a [tag], every mounted row draws its
## name in one line, and every ground's name (measured with the row's font)
## ends left of the coin (or the 다이아 icon of a 하딘 row, or the price where a
## row has neither). Names that still reach it are listed in evidence.
## Icons: 아데나 rows keep the authored coin, 다이아 rows (Currency 4) show
## Com_Icn_Gem at its place and size, any other currency none.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_schedule_window.gd")
const ROWS=preload("res://scripts/resources/current523_definition_rows.gd")
const METRICS=preload("res://scripts/ui/original_ui/source_font_metrics.gd")
const Menu=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const Shell=preload("res://tests/source_full_menu_shell_main_test.gd")
## Schedule_List_Hunt_Special / _Field / _Teleport: Panel_Normal/Nd_Title/
## ListView_Title/Label_Title and Panel/Sp_Icn_Pay (the same geometry in all three).
const TITLES: Dictionary={1:10284,11:10280,21:10304}
const COINS: Dictionary={1:7124,11:7120,21:7136}
## Panel/Label_Pay, the price (the measure when a row has no icon).
const PAYS: Dictionary={1:7472,11:7468,21:7484}
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("SCHEDULE_GROUND_NAMES_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int=6) -> void:
	for i: int in count:await process_frame

func tap(control: Control, label: String) -> bool:
	if not check(is_instance_valid(control) and control.is_visible_in_tree(),"visible: "+label):return false
	var point: Vector2=control.get_global_transform_with_canvas()*(control.size*.5)
	for down: bool in [true,false]:
		var event:=InputEventScreenTouch.new();event.pressed=down;event.position=point
		root.push_input(event,true)
		await process_frame
	await frames(10)
	return true

func pack_free() -> void:
	check(WINDOW.entry_name({"hunting_territory":{"Name":"[필드] [글루디오] 거친 황야"}})=="거친 황야","no DescID: the internal name without its tags")
	check(WINDOW.entry_name({"hunting_territory":{"Name":"풍요의 숲"}})=="풍요의 숲","an untagged name stays as it is")
	check(WINDOW.entry_name({"destinations":[{"territory":{"Name":"[스케줄][하딘텔] 하딘"}}]})=="하딘","the first destination when there is no hunting territory")

func find_button(node: Node, method: String, argument: String) -> Control:
	if node is CanvasItem and not node.is_visible_in_tree():return null
	if node.has_meta("source_button"):
		var btn: Variant=node.get_meta("source_button")
		if is_instance_valid(btn) and "_activation" in btn and btn._activation.is_valid() and btn._input_available():
			if str(btn._activation.get_method())==method and str(btn._activation.get_bound_arguments())=="[%s]" % argument:return btn._input_area
	for child: Node in node.get_children():
		var item:=find_button(child,method,argument)
		if item!=null:return item
	return null

func rows_of(node: Node, member: String, found: Array) -> void:
	if node is Node2D and node.get("source_member")==member and (node as Node2D).is_visible_in_tree():found.append(node)
	for child: Node in node.get_children():rows_of(child,member,found)

func label_of(scene: Node2D, offset: int) -> Node2D:
	var node: Node=scene.source_nodes.get(offset)
	if node==null:return null
	if node.has_meta("source_text"):return node.get_meta("source_text")
	return node as Node2D

func sprite_rect(node: Node) -> Rect2:
	if node==null:return Rect2()
	var sprites: Array=[node] if node is Sprite2D else node.find_children("*","Sprite2D",true,false)
	for sprite: Variant in sprites:
		if sprite is Sprite2D and (sprite as Sprite2D).texture!=null and (sprite as Sprite2D).is_visible_in_tree():
			return (sprite as Sprite2D).get_global_transform_with_canvas()*(sprite as Sprite2D).get_rect()
	return Rect2()

func gem_of(row: Node2D, category: int) -> Sprite2D:
	var coin: Node=row.source_nodes.get(COINS[category])
	return coin.get_parent().get_node_or_null("SchedulePayGem") as Sprite2D if coin!=null else null

## The row's icon for its currency; returns the icon's rectangle.
func icon_checks(row: Node2D, category: int, text: String, currency: int, coins: Dictionary) -> Rect2:
	var coin: Rect2=sprite_rect(row.source_nodes.get(COINS[category]))
	var gem: Sprite2D=gem_of(row,category)
	check((coin.size!=Vector2.ZERO)==(currency==1),"the coin stands on 아데나 rows only: %s (currency %d)" % [text,currency])
	check((gem!=null)==(currency==4),"the 다이아 icon stands on Currency 4 rows only: %s (currency %d)" % [text,currency])
	coins[currency]=int(coins.get(currency,0))+1
	if gem==null:return coin
	var place: Transform2D=(row.source_nodes[COINS[category]] as Node2D).get_global_transform_with_canvas()
	var rect: Rect2=sprite_rect(gem)
	var drawn: float=WINDOW.PAY_ICON_PX*gem.get_parent().get_global_transform_with_canvas().get_scale().x
	check(gem.is_visible_in_tree() and gem.texture!=null and rect.get_center().distance_to(place.origin)<1.0,"it stands at Sp_Icn_Pay: %s %s" % [rect,place.origin])
	check(absf(maxf(rect.size.x,rect.size.y)-drawn)<0.6,"it is drawn at the coin's size: %s of %.1f" % [rect.size,drawn])
	return rect

func main(world: Node) -> bool:
	var hud: Node=world.hud
	var controller: Object=hud.get("original_main_ui_controller")
	if not is_instance_valid(controller) or controller.get("_menu_scene")==null:return false
	await frames(30)
	if not await tap(Shell.area(controller._menu_scene,Menu.ALL),"≡ menu"):return true
	var tile: Control=hud.workspace.find_child("MenuTile_auto",true,false)
	if not check(tile!=null,"스케줄 tile"):return true
	if not await tap(tile,"스케줄 tile"):return true
	await frames(20)
	if not check(controller.feature_window_is_open("schedule"),"스케줄 opens the original Schedule_All"):return true
	var names: Dictionary={}
	var in_category: Dictionary={}
	var by_category: Dictionary={}
	var currency_of: Dictionary={}
	var icons: Dictionary={}
	for entry: Dictionary in world.auto_hunting_destinations().get("entries",[]):
		var name: String=WINDOW.entry_name(entry)
		names[name]=int(names.get(name,0))+1
		var category: int=int(entry.category.ID)
		var place: String="%d %s" % [category,name]
		currency_of[place]=int(entry.currency.ID)
		in_category[place]=int(in_category.get(place,0))+1
		if category==1:
			var text: String=str(ROWS.row("DescData_Korean",int(entry.destinations[0].territory.DescID)).get("Description",""))
			check(not text.is_empty() and name==text,"a 특수 던전 shows its place's client text: "+name)
		check(not name.get_slice("_",name.get_slice_count("_")-1).is_valid_int(),"no internal number in a name: "+name)
		if not by_category.has(category):by_category[category]=[]
		by_category[category].append(name)
	# 고대 거인의 무덤 is a special dungeon and a 하딘 arrival: one per list.
	var repeated: Array=in_category.keys().filter(func(place: String) -> bool:return int(in_category[place])>1)
	evidence["grounds"]=in_category.size()
	check(in_category.size()>=80 and repeated.is_empty(),"every ground's name is distinct in its list (%d names, repeated %s)" % [in_category.size(),str(repeated)])
	check(names.keys().all(func(name: String) -> bool:return not name.is_empty() and not name.begins_with("[")),"no name is empty or keeps an internal [tag]")
	var measured: Array=[]
	var reaching: Array=[]
	for category: int in WINDOW.ROWS:
		if not by_category.has(category):continue
		if not await tap(find_button(controller.feature_window("schedule")._scene,"_category",str(category)),"category %d" % category):continue
		await frames(10)
		var rows: Array=[]
		rows_of(root,WINDOW.ROWS[category],rows)
		if not check(not rows.is_empty(),"category %d rows are mounted" % category):continue
		var geometry: Dictionary={}
		for row: Node2D in rows:
			var label: Node2D=label_of(row,TITLES[category])
			if not check(label!=null and label.original_font!=null,"Label_Title text node"):continue
			var text: String=str(label.original_options.text)
			var placements: Array=label.line_placements()
			var block: Rect2=label.source_block()
			var transform: Transform2D=label.get_global_transform_with_canvas()
			var left: float=(transform*Vector2(float(placements[0].x) if not placements.is_empty() else 0.0,block.position.y)).x
			var coin: Rect2=icon_checks(row,category,text,int(currency_of.get("%d %s" % [category,text],0)),icons)
			var pay: Node2D=label_of(row,PAYS[category])
			var pay_left: float=INF
			if pay!=null and pay.is_visible_in_tree() and not pay.line_placements().is_empty():
				pay_left=(pay.get_global_transform_with_canvas()*Vector2(float(pay.line_placements()[0].x),pay.source_block().position.y)).x
			var limit: float=minf(coin.position.x if coin.size!=Vector2.ZERO else INF,pay_left)
			check(names.has(text),"the row shows a ground's name: "+text)
			check(placements.size()==1,"one line: "+text)
			if is_finite(limit) and geometry.is_empty():
				geometry={"font":label.original_font,"size":int(label.original_options.fontSize),"scale":transform.get_scale().x,"room":limit-left,"limit":"icon" if coin.size!=Vector2.ZERO else "price"}
			measured.append({"category":category,"text":text,"lines":placements.size()})
		if not check(not geometry.is_empty(),"category %d: a row with its coin or price for the measure" % category):continue
		for name: String in by_category[category]:
			var width: float=METRICS.width(geometry.font,name,geometry.size)*float(geometry.scale)
			if width>float(geometry.room):reaching.append({"category":category,"name":name,"width_px":snappedf(width,0.1),"room_px":snappedf(float(geometry.room),0.1),"limit":geometry.limit})
	evidence["reaching_coin"]=reaching
	evidence["icons_by_currency"]=icons
	check(int(icons.get(1,0))>0 and int(icons.get(4,0))>0,"아데나 and 다이아 rows were both seen: "+str(icons))
	check(reaching.filter(func(item: Dictionary) -> bool:return int(item.category)==11).is_empty(),"every 아덴 필드 name ends left of the coin: "+str(reaching))
	check(reaching.filter(func(item: Dictionary) -> bool:return int(item.category)==21).is_empty(),"every 하딘 name ends left of its icon: "+str(reaching))
	evidence["rows"]=measured
	return true

func finish(ran: bool) -> void:
	print("SCHEDULE_GROUND_NAMES_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"mounted":ran,"evidence":evidence},ran,"the original 스케줄 사냥터 rows on actual Main")))
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	pack_free()
	var ran: bool=false
	if PRESENCE.definitions():
		var world: Node=load("res://Main.tscn").instantiate()
		root.add_child(world)
		if check(QA.enter_game(world),"actual Main entry"):
			await QA.wait_for_aden_source(self,world)
			world.save_timer=-100000
			ran=await main(world)
		world.queue_free()
		await frames(2)
	finish(ran)
