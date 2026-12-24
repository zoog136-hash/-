extends "res://tests/enchant_multi_original_screen_main_test.gd"
## The original enchant window changes only what differs (_redraw): after every
## tap, roll and 다중 round on actual Main its texts, pictures, marks, places
## and button actions are those of a page built from nothing in the same state,
## and the page itself was not built again. A roll writes the save once. With the original 523 pack only.
var steps: int=0
var in_place: int=0
var writes: int=0

func run() -> void:
	if PRESENCE.absent(self,"ENCHANT_WINDOW_REDRAW_RESULT","the original enchant window on actual Main"):return
	await original()
	print("ENCHANT_WINDOW_REDRAW_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func screen() -> void:
	# More lines than are built at once: the later ones come by themselves.
	check(SUPPLY.commit(world,[{"item_class_id":RING,"amount":24,"bless_raw":1,"enchant":1}],{"kind":"qa_enchant_redraw"}),"24 more rings")
	open()
	check(window._lines.size()==11 and window._lines.any(func(line: Dictionary) -> bool: return not line.has("scene")),"11 lines, those far from the view follow later")
	await frames(20)
	check(window._lines.all(func(line: Dictionary) -> bool: return line.has("scene")) and int(window.last_result.bag_pictures)==44,"every line and picture is there: %d" % int(window.last_result.bag_pictures))
	var ids: Array=window._candidates.map(func(row: Dictionary) -> String: return str(row.target_id))
	await same("another item",func() -> void:window.select_target(ids[3]))
	await same("an item of another level",func() -> void:window.select_target(ids[-1]))
	await same("the 주문서 tab",func() -> void:window._set_tab("scroll"))
	await same("back to 장비",func() -> void:window._set_tab("equip"))
	world.deferred_save_enabled=true # as in the game: 루틴 progress waits for a quiet moment
	# Rolls: success, then 소실 in the middle of the list.
	for outcome: String in ["success","destroy"]:
		var id: String=ids[5]
		window.select_target(id)
		var value: int=seed_for([id],[outcome])
		await same("a roll: "+outcome,func() -> void:
			world.rng.seed=value
			writes=world.equipment_collections.save_writes
			window._enchant_requested()
			# Any later save would be a second one, whether or not the clock has
			# moved on and the file then differs.
			check(not world.general_save_pending and not world.background_save_pending(),"nothing asks for another save after a roll: "+outcome)
			window.end_presentation())
		check(world.equipment_collections.save_writes==writes+1,"a roll is one save (%d)" % (world.equipment_collections.save_writes-writes))
	check(window._candidates.size()==43 and ring_level(ids[5])==-1,"the lost ring left the list")
	await press(ids[9])
	# 다중: another page once, then in place.
	window._set_multi(true)
	await frames()
	await same("a goal",func() -> void:window._set_goal(4))
	var picks: Array=rings().slice(0,8).map(func(row: Dictionary) -> String: return str(row.target_id))
	for index: int in picks.size():await same("pick %d" % index,func() -> void:window._toggle_pick(picks[index]))
	await same("a pick taken back",func() -> void:window._toggle_pick(picks[2]))
	picks.remove_at(2)
	await same("다중 start",func() -> void:
		window._multi_requested()
		hold())
	for wanted: Array in [["success","success","success","success","success","success","success"],["success","destroy","success","held","success","success","success"]]:
		var held: bool=float(window._listed(picks[0]).no_change_chance)+float(window._listed(picks[0]).decrease_chance)>0.0
		if not held:wanted=wanted.map(func(result: String) -> String: return "destroy" if result=="held" else result)
		window._goal=6
		window._series.goal=6
		var value: int=seed_for(picks,wanted)
		await same("a round: "+str(wanted.count("destroy")),func() -> void:roll(value))
	evidence["in_place"]=[in_place,steps]
	window._stop_series()
	await frames(10)

func refusals() -> void:pass

## 축복 부여: its page changes in place too.
func rolling() -> void:
	check(SUPPLY.commit(world,[{"item_class_id":65291,"amount":2,"bless_raw":1,"enchant":0}],{"kind":"qa_enchant_redraw"}),"축복 부여 주문서")
	world.hud._close_workspace()
	await frames()
	for key: String in world.inventory.keys():
		if key.contains("축복 부여"):world._on_inventory_item_activated(key)
	await frames(20)
	if not check(window.is_open() and window._blessing and window._candidates.size()>5,"the 축복 부여 page"):return
	var ids: Array=window._candidates.map(func(row: Dictionary) -> String: return str(row.target_id))
	for id: String in [ids[3],ids[5],"",ids[2]]:await same("축복 "+id,func() -> void:window.select_target(id))

## A real tap on a list slot whose item changed place uses the item it shows.
func press(id: String) -> void:
	var at: int=-1
	for index: int in window._candidates.size():
		if str(window._candidates[index].target_id)==id:at=index
	var line: Dictionary=window._lines[at/4]
	var located: Dictionary=NamedTree.locate(line.scene,line.out,str(line.prefix)+WINDOW.SET_SLOTS[at%4]+"/Btn")
	located.player.source_nodes[located.offset].get_meta("source_button")._dispatch_activation()
	await frames()
	check(window.selected()==id,"a slot selects the item it shows after the list moved up")

## `change` in place, then the same state built from nothing: equal pages.
func same(label: String, change: Callable) -> void:
	steps+=1
	var scene: Node=window._scene
	change.call()
	await frames(12)
	check(window._scene==scene,label+": the page was not built again")
	if window._scene==scene:in_place+=1
	if window._gauge!=null:window._gauge.kill()
	var changed: Array=page()
	window._drawn={}
	window._restage()
	await frames(12)
	if window._gauge!=null:window._gauge.kill()
	var built: Array=page()
	var missing: Array=built.filter(func(row: String) -> bool: return not row in changed)
	var extra: Array=changed.filter(func(row: String) -> bool: return not row in built)
	check(window._scene!=scene and changed==built,"%s: as a page built from nothing (%d parts): missing %s, extra %s" % [label,built.size(),str(missing.slice(0,3)),str(extra.slice(0,3))])

## Everything the page shows and does, by place.
func page() -> Array:
	window._end_banner()
	var rows: Array=[]
	for node: Node in window._scene.find_children("*","Node2D",true,false):
		if node.is_queued_for_deletion() or not (node as CanvasItem).is_visible_in_tree():continue
		var parts: Array=[]
		if node.has_meta("source_text"):parts.append(["text",node.get_meta("source_text").source_lines])
		if node is Sprite2D and node.texture!=null:parts.append(["picture",node.texture.get_rid().get_id()])
		if node.has_meta("source_button"):
			var action: Callable=node.get_meta("source_button")._activation
			parts.append(["button",str(action.get_method()) if action.is_valid() else "",action.get_bound_arguments() if action.is_valid() else []])
		if parts.is_empty():continue
		var place: Vector2=(node as Node2D).get_global_transform_with_canvas().origin
		rows.append("%d,%d %s" % [roundi(place.x),roundi(place.y),str(parts)])
	rows.sort()
	return rows
