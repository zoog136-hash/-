extends "res://tests/source_catalog_stack_bag_test.gd"
## User rule 2026-12-08 for the bag "new" marks: only a stack the bag did not
## hold before is new. More of a stack already shown (pickup, purchase,
## craft, reward) lights nothing. The HUD bag button (Hud_IconNew,
## source_main_menu_bindings INVENTORY_NOTICE) and each slot's Icn_Slot_New
## (source_main_inventory_markers NEW_ITEM) follow the same rule; opening the
## bag clears the button and touching a slot clears that slot.
## Actual Main, the installed 523 packs and a disposable profile: run with an
## isolated user directory and --source523-pack.
const MARKERS = preload("res://scripts/ui/original_ui/source_main_inventory_markers.gd")
const DELETE = preload("res://scripts/loot/inventory_item_delete.gd")
const GRANT = {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}
const COIN: int = 3631
const SCROLL: int = 137
const DAGGER: int = 326

var world: Node
var ran: bool=true
var badge: Node2D

func give(id: int, amount: int=1) -> bool:
	var ok: bool=SUPPLY.commit(world,[{"item_class_id":id,"amount":amount,"bless_raw":1,"enchant":0}],GRANT)
	await frames()
	await frames()
	return ok

func refs_of(id: int) -> Array[String]:
	var refs: Array[String]=[]
	for uid: String in world.item_instances:
		var row: Dictionary=world.item_instances[uid]
		if int(row.get("record",{}).get("source_item_class_id",0))==id:refs.append(str(row.name)+"@@@"+uid)
	return refs

func bag() -> Object:
	return world.hud.lineage_inventory_ui

## Without the private UI pack the original nodes are not mounted; the same
## rule is then checked on the bag owner state they display.
var mounted: bool=false

func button_lit() -> bool:
	if not mounted:return bag().new_items_pending
	return is_instance_valid(badge) and badge.is_visible_in_tree()

func open_any() -> void:
	if mounted:await open_bag(world)
	else:
		world.hud.toggle_inventory()
		await frames()

func close_bag() -> void:
	if not mounted:
		world.hud._close_workspace()
		await frames()
		return
	if world.hud.original_inventory_is_open():
		world.hud.toggle_inventory()
		await frames()

## The slot's original Icn_Slot_New node as the player sees it.
func slot_new(reference: String) -> Variant:
	if not mounted:return bag().is_bag_item_new(reference)
	var hit: Dictionary=await slot(world,reference)
	if hit.is_empty():return null
	var notice: Node2D=hit.native_slot_scene.source_nodes.get(MARKERS.NEW_ITEM)
	if not is_instance_valid(notice):return null
	return notice.is_visible_in_tree()

func touch(reference: String) -> void:
	if not mounted:
		bag()._acknowledge_item_notice(reference)
		return
	var hit: Dictionary=await slot(world,reference)
	if not hit.is_empty():await tap(hit.control)
	await frames()

## Every unit of `reference` removed through the bag's own delete path.
func use_up(reference: String) -> bool:
	var quote: Dictionary=DELETE.quote(world,reference)
	if not quote.get("ok",false):return false
	var done: Dictionary=DELETE.commit(world,quote,int(quote.maximum))
	await frames()
	await frames()
	return bool(done.get("ok",false))

func run() -> void:
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.set_process(false)
	if not check(QA.enter_game(world),"actual Main entry"):
		await finish()
		return
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world.level=90
	world.save_timer=-100000
	await frames()
	world._load_game(true)
	await frames()
	var controller: Variant=world.hud.original_main_ui_controller
	var menu: Variant=controller.get("_menu_scene") if is_instance_valid(controller) else null
	badge=menu.source_nodes.get(TOP.INVENTORY_NOTICE) if is_instance_valid(menu) else null
	mounted=is_instance_valid(badge)
	check(not button_lit(),"the bag button red dot starts hidden")
	# Granting the original items needs the installed 523 definitions.
	if not PRESENCE.definitions():
		ran=false
		await finish()
		return
	# 1. A new stack lights the button and its slot.
	if not check(await give(SCROLL) and await give(COIN),"original scroll and coin are acquired"):
		await finish()
		return
	var scroll: Array[String]=refs_of(SCROLL)
	var scroll_ref: String=scroll[0] if scroll.size()==1 else str(world._catalog_item_from_source_id("m523:item:"+str(SCROLL)).get("name",""))
	var coin_ref: String="명예 코인"
	check(button_lit() and bag().new_items_pending,"a new stack lights the bag button")
	await open_any()
	check(not button_lit() and not bag().new_items_pending,"opening the bag clears the button")
	for reference: String in [scroll_ref,coin_ref]:
		check(await slot_new(reference)==true,"a new stack's slot shows Icn_Slot_New: "+reference)
		await touch(reference)
		check(await slot_new(reference)==false,"touching the slot clears its mark: "+reference)
	await close_bag()
	# 2. More of the same stacks: no mark anywhere.
	var scroll_before: int=int(world.inventory.get(str(scroll_ref.get_slice("@@@",0)),0))
	check(await give(SCROLL) and await give(COIN,3),"the same scroll and coin are acquired again")
	check(int(world.inventory.get(str(scroll_ref.get_slice("@@@",0)),0))==scroll_before+1,"the scroll joined the bag")
	var scroll_after: Array[String]=refs_of(SCROLL)
	var scroll_stacked: bool=scroll_after==scroll
	check(not button_lit() and not bag().new_items_pending,"more of an existing stack does not light the bag button")
	await open_any()
	check(await slot_new(coin_ref)==false,"more coins do not mark the coin slot")
	if scroll_stacked:check(await slot_new(scroll_ref)==false,"another scroll on its stack does not mark the slot")
	for reference: String in scroll_after:
		if not reference in scroll and not scroll_stacked:check(await slot_new(reference)==true,"an extra scroll shown as its own slot is a new stack")
	await close_bag()
	# 3. Used up, then acquired again: new again.
	var spent: bool=true
	for reference: String in refs_of(SCROLL) if not refs_of(SCROLL).is_empty() else [scroll_ref]:
		spent=await use_up(reference) and spent
	check(spent and int(world.inventory.get(str(scroll_ref.get_slice("@@@",0)),0))==0,"every scroll is deleted through the bag's own path")
	check(not button_lit(),"using up a stack lights nothing")
	check(await give(SCROLL),"the scroll is acquired after it was used up")
	check(button_lit() and bag().new_items_pending,"a stack acquired again after it was used up lights the bag button")
	var again: Array[String]=refs_of(SCROLL)
	var again_ref: String=again[0] if again.size()==1 else str(scroll_ref.get_slice("@@@",0))
	await open_any()
	check(await slot_new(again_ref)==true,"the re-acquired stack's slot shows Icn_Slot_New")
	await close_bag()
	# 4. A second piece of equipment is its own slot, hence a new stack.
	var daggers: Array[String]=refs_of(DAGGER)
	check(await give(DAGGER),"a dagger is acquired")
	await open_any()
	await close_bag()
	check(await give(DAGGER),"a second dagger is acquired")
	var added: Array[String]=refs_of(DAGGER).filter(func(r: String)->bool:return not r in daggers)
	check(added.size()==2,"each dagger is its own slot")
	check(button_lit(),"a second dagger in its own slot lights the bag button")
	if added.size()==2:
		await open_any()
		check(await slot_new(added[1])==true,"the second dagger's own slot shows Icn_Slot_New")
	print("BAG_NEW_MARK_EVIDENCE ",JSON.stringify({"scroll_stacked":scroll_stacked,"scroll_refs":scroll_after.size()}))
	await finish()

func finish() -> void:
	if is_instance_valid(world):world.queue_free()
	await frames()
	print("BAG_NEW_MARK_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"mounted":mounted},ran,"original 523 item definitions and UI pack")))
	quit(0 if failures.is_empty() else 1)
