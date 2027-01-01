extends "res://tests/source_inventory_controls_main_test.gd"
## The 제작 window writes another tab, category, recipe, amount or bag into the
## tree it has (phone record 2027-01-01: 42 presses, ~107 ms each, the whole
## window or every row built again). Actual Main, original pack: after each
## press everything drawn, every tap target and the recipe order equal a second
## window built new for the same state, the tree and its rows are the ones from
## before, and a mark already asked is not asked again until the bag changes.
const WINDOW=preload("res://scripts/ui/original_ui/source_main_production_window.gd")
const COIN: int=3242
var evidence: Dictionary={}

func result_marker() -> String:return "PRODUCTION_IN_PLACE_RESULT"
func pack_part_ran(_source: String) -> bool:return installed_exact
func pack_part() -> String:return "제작 window presses on actual Main compared with a new window"
func pack_part_other() -> String:return ""

## Every visible node: where it is, what it draws and what a tap on it does.
static func drawn(scene: Node2D) -> Array:
	var lines: Array=[]
	var origin: Transform2D=scene.get_global_transform().affine_inverse()
	var stack: Array[Node]=[scene]
	while not stack.is_empty():
		var node: Node=stack.pop_back()
		if node.is_queued_for_deletion() or node is CanvasItem and not (node as CanvasItem).visible:continue
		stack.append_array(node.get_children())
		if not node is CanvasItem:continue
		var at: Transform2D=origin*(node as CanvasItem).get_global_transform()
		var line: Array=[at.origin.snapped(Vector2(0.01,0.01)),at.get_scale().snapped(Vector2(0.001,0.001)),node.get_class(),(node as CanvasItem).modulate,(node as CanvasItem).self_modulate,(node as CanvasItem).z_index]
		if node.has_meta("source_text"):line.append(str(node.get_meta("source_text").original_options.text))
		if node.has_meta("source_bitmap_text"):line.append(str(node.get_meta("source_bitmap_text")._options.text))
		if node.has_meta("source_button"):
			var button: Node=node.get_meta("source_button")
			line.append_array([button.current_state,button._activation.get_method(),button._activation.get_bound_arguments()] if button._activation.is_valid() else [button.current_state])
		if node is Sprite2D and (node as Sprite2D).texture!=null:line.append_array([(node as Sprite2D).texture.get_size(),(node as Sprite2D).region_rect,(node as Sprite2D).offset,picture_of(node)])
		lines.append(str(line))
	lines.sort()
	return lines

static func picture_of(node: Sprite2D) -> String:
	var texture: Texture2D=node.texture
	return str(texture.get_rid().get_id()) if texture is ImageTexture else texture.resource_path

func fresh_of(shown: Object,kept_order: bool) -> Object:
	var fresh: Object=WINDOW.new()
	fresh.configure(shown._pack,h)
	for field: String in ["_tab","_category","_sub2","_pinned","_selected","_count","_ready_first","_source_ids","_query","_detail_choices_for","_picked"]:fresh.set(field,shown.get(field))
	fresh._parent=shown._parent;fresh._world=shown._world
	for name: String in shown._scrolls:fresh._scrolls[name].y=shown._scrolls[name].y
	if kept_order:
		fresh._order_key=fresh._order_inputs(w);fresh._order_ids.assign(shown._item_ids)
	fresh._keeps_place=true # drawn at the same place of the list
	fresh._stage()
	return fresh

var built: Node2D
## `kept_order`: a bag refresh keeps the listed order on purpose.
func same(label: String,in_place: bool=true,kept_order: bool=false) -> void:
	var shown: Object=controller.production_window()
	var fresh: Object=fresh_of(shown,kept_order)
	var mine: Array=drawn(shown._scene)
	var other: Array=drawn(fresh._scene)
	var extra: Array=mine.filter(func(line: String) -> bool:return not other.has(line))
	var missing: Array=other.filter(func(line: String) -> bool:return not mine.has(line))
	ck(mine.size()>150 and extra.is_empty() and missing.is_empty() and mine.size()==other.size(),"%s: drawn as a new window: %d/%d extra %s missing %s" % [label,mine.size(),other.size(),str(extra.slice(0,3)).left(500),str(missing.slice(0,3)).left(500)])
	ck(shown._item_ids==fresh._item_ids,label+": the same order")
	if in_place:ck(shown._scene==built,label+": the same tree")
	built=shown._scene
	fresh.close(false)
	fresh.discard_parked()
	evidence[label]=mine.size()

func exact(_archive: String) -> void:
	installed_exact=true
	controller=h.original_main_ui_controller
	w.level=85;w.gold=2000000000
	if w.death_recovery.blocked():w.death_recovery.resurrect()
	for id: int in [366,379,739,COIN]:SUPPLY.commit(w,[{"item_class_id":id,"amount":20,"bless_raw":1,"enchant":0}],{"kind":"qa_shop"})
	w._sync_item_instances()
	if not ck(controller.try_open_production_window(w).get("ok",false),"제작 opens"):return
	await frames()
	var x: Object=controller.production_window()
	built=x._scene
	for tab: String in ["other","equip","other"]:
		x._set_tab(tab);same("tab "+tab)
	x._set_tab("main");same("tab main",false)
	x._set_tab("other");same("tab other from main",false)
	var ids: Array[String]=x._item_ids
	for at: int in [3,1,4,2]:
		x._select(ids[at]);same("recipe %d" % at)
	var categories: Array=x._categories(w).map(func(row: Array) -> String:return str(row[0]))
	for category: String in categories.slice(1,9)+[""]:
		x._set_category(category);same("category "+category)
		if x._item_ids.size()>2:
			x._select(x._item_ids[2]);same("recipe of "+category)
	x._toggle_favorite(x._item_ids[1]);same("star")
	x._toggle_favorite(x._item_ids[1]);same("star off")
	x._toggle_ready_first();same("order")
	x._toggle_ready_first();same("order back")
	x._select(x._item_ids[3])
	x._scrolls.items.y=-100.0;x._item_content.position.y=-100.0;x._sync_item_rows();same("scrolled")
	# A recipe the bag pays: amounts, then the bag changes under it.
	w.inventory={};w.item_instances={}
	for id: String in x._item_ids:
		var recipe: Dictionary=w.crafting.recipes[id]
		if recipe.get("outcomes",[]).size()>0 or recipe.materials.is_empty() or recipe.materials.size()>3 or not recipe.materials.all(func(row: Dictionary) -> bool:return not row.physical and not row.get("wallet",false) and int(row.quantity)<=20):continue
		SUPPLY.commit(w,recipe.materials.map(func(row: Dictionary) -> Dictionary:return {"item_class_id":int(row.source_id),"amount":int(row.quantity)*3,"bless_raw":int(row.bless_code),"enchant":0}),{"kind":"qa_shop"})
		w._sync_item_instances()
		if w._craft_quote(id,2).get("ok",false):break
		w.inventory={};w.item_instances={}
	x.refresh();same("materials came",true,true)
	var payable: Array=x._item_ids.filter(func(id: String) -> bool:return x._craftable(w,id))
	if not ck(not payable.is_empty(),"the bag pays a recipe"):return
	# The list ordered afresh for this bag.
	x._order_key=[];x._set_category("");same("payable first")
	x.select_recipe(payable[0]);same("payable recipe")
	x._add_count(1);same("amount 2")
	x._reset_count();same("amount 1")
	# The quick mark of a list answers as the full quote does, for every recipe.
	var quote: Callable=w.production_preview_quote()
	var unequal: Array=w.crafting.recipes.keys().filter(func(id: String) -> bool:return w.production_recipe_craftable(id,quote)!=bool(quote.call(id,1).get("ok",false)))
	ck(w.crafting.recipes.size()>1000 and unequal.is_empty(),"%d recipes marked as quoted: %s" % [w.crafting.recipes.size(),str(unequal.slice(0,5))])
	# The marks are read again each minute (a period item may end): presses that
	# ran over the change of a minute are measured once more.
	var asked: int=0
	for attempt: int in 2:
		var minute: int=floori(Time.get_unix_time_from_system()/60.0)
		x._select(x._item_ids[0])
		asked=x.craftable_checks
		x._select(x._item_ids[1]);x._set_category(categories[1]);x._set_category("")
		if floori(Time.get_unix_time_from_system()/60.0)==minute:break
	ck(x.craftable_checks==asked,"the same bag asks no mark again: %d" % (x.craftable_checks-asked))
	same("before the bag changes")
	w.inventory={};w.item_instances={};w._sync_item_instances()
	x.refresh();same("empty bag",true,true)
	ck(x._item_rows.values().all(func(row: Node) -> bool:return not row.get_meta("row_ok")),"no row stays payable with an empty bag")
	SUPPLY.commit(w,[{"item_class_id":366,"amount":20,"bless_raw":1,"enchant":0}],{"kind":"qa_shop"})
	x.refresh();same("bag again",true,true)
	w.gold=0;x.refresh();same("no adena",true,true)
	# The closed window comes back with the bag of now.
	controller.close_production_window();w.gold=2000000000
	controller.try_open_production_window(w);same("opened again",false)
	scrolled_away(payable[0])
	print("PRODUCTION_IN_PLACE_EVIDENCE ",JSON.stringify(evidence))

## A finger moved the chosen recipe out of the list, then the bag changes (a
## potion used, a pickup, the materials gone): held counts, marks and selection
## are those of a window built new from the same state, and the list stays where
## the finger left it, also for an amount and a star; choosing a recipe, a tab or
## an order and opening the window bring the chosen one into view.
func scrolled_away(id: String) -> void:
	var x: Object=controller.production_window()
	x._order_key=[];x._set_category("");x.select_recipe(id)
	var recipe: Dictionary=w.crafting.recipes[id]
	var all: Array=recipe.materials.map(func(row: Dictionary) -> Dictionary:return {"item_class_id":int(row.source_id),"amount":int(row.quantity)*3,"bless_raw":int(row.bless_code),"enchant":0})
	for change: String in ["more","another item","all gone","back"]:
		built=x._scene
		var row: float=x._item_height()
		var at: int=x._item_ids.find(id)
		var far: float=-row*float(at+30 if at+50<x._item_ids.size() else at-30)
		x._scrolls.items.y=far;x._item_content.position.y=far;x._sync_item_rows()
		if not ck(not x._item_rows.has(at),change+": the chosen row is out of the list"):return
		match change:
			"more","back":SUPPLY.commit(w,all,{"kind":"qa_shop"})
			"another item":w.inventory["체력 회복제"]=int(w.inventory.get("체력 회복제",0))+1
			"all gone":w.inventory={};w.item_instances={}
		w._sync_item_instances();w.mark_ownership_changed()
		h.refresh_inventory(w.inventory)
		x.refresh()
		ck(x._scrolls.items.y==far and x._item_content.position.y==far,"%s: the list stays at %s: %s" % [change,far,x._scrolls.items.y])
		var new_one: Object=fresh_of(x,true)
		ck(x.selected()==id and new_one.selected()==id and x.last_result.quote_ok==new_one.last_result.quote_ok and x.last_result.quote_ok==(change!="all gone"),change+": the same recipe and answer")
		new_one.close(false);new_one.discard_parked()
		same("out of the list, "+change,true,true)
	var far: float=x._scrolls.items.y
	var place: Callable=func() -> bool:return x._scrolls.items.y==far and x._item_content.position.y==far
	x._add_count(1);ck(place.call() and x._count==2,"an amount leaves the list: %s" % x._scrolls.items.y)
	x._reset_count();ck(place.call(),"and its reset")
	var starred: String=x._item_ids[x._item_rows.keys()[1]]
	x._toggle_favorite(starred);ck(place.call(),"a star leaves the list")
	x._toggle_favorite(starred)
	# A 컬렉션 registration builds the window again (every row's mark).
	var before: Node2D=x._scene
	w.item_book523.state.revision+=1
	x.refresh()
	ck(x._scene!=before and place.call(),"built again, the list stays: %s" % x._scrolls.items.y)
	w.item_book523.state.revision-=1
	x.refresh();built=x._scene
	same("built again out of the list",true,true)
	var row: float=x._item_height()
	var seen: Callable=func() -> bool:
		var top: float=-row*float(x._item_ids.find(id))
		return x._item_rows.has(x._item_ids.find(id)) and x._scrolls.items.y>=top-0.01 and x._scrolls.items.y<=top+x._item_size.y-row+0.01
	x._toggle_ready_first();x._toggle_ready_first()
	ck(seen.call(),"another order shows the chosen recipe")
	x._scrolls.items.y=far;x._item_content.position.y=far;x._sync_item_rows()
	x.select_recipe(id);ck(seen.call(),"choosing a recipe shows it")
	x._scrolls.items.y=far;x._item_content.position.y=far;x._sync_item_rows()
	controller.close_production_window();controller.try_open_production_window(w)
	ck(x.selected()!=id or seen.call(),"opening the window shows it")
	# A recipe chosen right after a stage that kept the place is shown: after a
	# bag change, an amount, a star, and with the materials gone.
	var away: Callable=func(from: String) -> void:
		var at: int=x._item_ids.find(from)
		var y: float=-row*float(at+30 if at+50<x._item_ids.size() else at-30)
		x._scrolls.items.y=y;x._item_content.position.y=y;x._sync_item_rows()
	for change: String in ["refresh","amount","star","empty bag"]:
		x.select_recipe(id);away.call(id)
		match change:
			"refresh":x.refresh()
			"amount":x._add_count(1)
			"star":x._toggle_favorite(starred);x._toggle_favorite(starred)
			"empty bag":w.inventory={};w.item_instances={};w._sync_item_instances();x.refresh()
		ck(not seen.call() and not x._keeps_place,change+": kept its place, and only that stage")
		x.select_recipe(id);ck(seen.call(),change+": then choosing the recipe shows it")
	# An amount pressed during 제작 중 ends it first (its own refresh included).
	SUPPLY.commit(w,all,{"kind":"qa_shop"});w._sync_item_instances();x.refresh()
	x._craft_confirmed(1,id,1)
	if ck(x.progress_active(),"제작 중"):
		x.refresh();away.call(id)
		var kept_y: float=x._scrolls.items.y
		x._add_count(1)
		ck(not x.progress_active() and x._scrolls.items.y==kept_y and x._item_content.position.y==kept_y,"an amount during 제작 중 leaves the list: %s -> %s" % [kept_y,x._scrolls.items.y])
		x.select_recipe(id);ck(seen.call(),"and choosing the recipe then shows it")
