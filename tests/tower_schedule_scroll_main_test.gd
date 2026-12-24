extends SceneTree
## User decision 2026-12-23: an AUTO schedule that hunts on a tower floor
## spends one of that floor's scrolls to come back from town, and stops in town
## with the reason when it has none. Actual Main on the original pack; the
## schedule host's own re-entry (inventory_maintenance.schedule_reenter).
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const D=preload("res://scripts/loot/patch523_monster_drops.gd")
const INVENTORY=preload("res://scripts/loot/patch523_item_inventory.gd")
const RETURN=preload("res://scripts/warehouse/tower_schedule_return523.gd")
const FLOOR: int=22802
const SCROLL: int=19352
const AMULET: int=19372
var world: Node
var checks: int=0
var failures: Array[String]=[]

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("TOWER_SCHEDULE_SCROLL_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var installed: bool=PROFILE.pack_configured()
	if installed:await play()
	else: check(not "--tower-schedule" in OS.get_cmdline_user_args(),"the original pack is required")
	print("TOWER_SCHEDULE_SCROLL_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures},installed,"tower schedule return on actual Main")))
	quit(0 if failures.is_empty() else 1)

func land() -> int:return int(world.orim_current_land().get("land_id",-1))

func grant(id: int,amount: int) -> String:
	var native: Dictionary=D.definition_id(str(id)).get("native_record",{})
	if not check(not native.is_empty(),"original item #%d"%id):return ""
	if world._catalog_item_from_source_id(str(native.sourceId)).is_empty():
		world.catalog_db["아이템"].append(native)
		world._index_catalog_item_sources()
	var staged: Dictionary=INVENTORY.stage(world,[{"item_class_id":id,"amount":amount,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok",false) and world._save_game(true,staged.overrides)==OK,"grant #%d"%id):return ""
	world.inventory=staged.overrides.inventory
	world.item_instances=staged.overrides.item_instances
	return str(D.definition_id(str(id)).native_record.name)

## The player's own automatic deposit holds no scroll back: it stores the units
## without a receipt, and leaves the two granted ones (a stack with an original
## receipt, which only the warehouse window takes) in the bag with a notice.
func own_deposit(auto: RefCounted,scroll: String) -> void:
	var bag: Dictionary=world.inventory.duplicate(true)
	var stones: Dictionary=world.item_instances.duplicate(true)
	var stored: String=JSON.stringify(world.warehouse.snapshot())
	var plan: Dictionary=auto.preview("deposit")
	check(plan.ok and plan.cart.is_empty() and plan.skipped.size()==1 and str(plan.skipped[0]).begins_with(scroll+" · ") and str(plan.skipped[0]).contains("창고에서 직접 맡기세요"),"the player's own deposit skips a receipted stack with a notice: %s"%[plan.get("skipped",plan)])
	var refused: Dictionary=auto.execute("deposit",str(plan.get("stamp","")))
	check(not refused.ok and world.inventory==bag and world.item_instances==stones and JSON.stringify(world.warehouse.snapshot())==stored,"and moves nothing in the bag or the warehouse: "+str(refused.get("reason","")))
	world.inventory[scroll]=5
	plan=auto.preview("deposit")
	check(plan.ok and plan.cart.size()==1 and plan.cart[0].name==scroll and int(plan.cart[0].quantity)==3,"it takes the 3 units without a receipt: %s"%[plan.get("cart",plan)])
	var done: Dictionary=auto.execute("deposit",str(plan.get("stamp","")))
	check(done.ok and int(world.inventory.get(scroll,0))==2 and world.item_instances==stones and int(world.warehouse.stacks.get(scroll,0))==3,"they are stored and the receipted two stay in the bag: %s, bag %d, warehouse %d"%[done,int(world.inventory.get(scroll,0)),int(world.warehouse.stacks.get(scroll,0))])
	var saved: Variant=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(saved is Dictionary and int(saved.get("inventory",{}).get(scroll,0))==2 and int(saved.get("warehouse",{}).get("stacks",{}).get(scroll,0))==3,"the save holds both counts")

func to_town() -> bool:
	var moved: Dictionary=world.content523_enter_land(4,[33424,32808,33434,32818],world.MAP523_ARRIVAL_WAIVE)
	for _i: int in 5:await process_frame
	world.portal_cooldown=0.0
	world.item_use_cooldowns.clear()
	return check(moved.get("ok",false) and land()==4,"back on the 아덴 field: "+str(moved.get("reason","")))

func play() -> void:
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"기사"),"actual Main starts"):return
	await QA.wait_for_aden_source(self,world)
	world.level=70
	world.inventory={}
	world.item_instances={}
	var host: RefCounted=world.inventory_automation.maintenance
	var entered: Dictionary=world.content523_enter_land(FLOOR,[32729,32688,32905,32927],world.DUNGEON523_ENTRY_WAIVE+world.MAP523_ARRIVAL_WAIVE)
	if not check(entered.get("ok",false) and land()==FLOOR,"on 오만의 탑 2층: "+str(entered.get("reason",""))):return
	var record: Dictionary=host.schedule_record_position()
	check(record.kind=="source" and int(record.land_id)==FLOOR and not RETURN.applies(world,record),"the hunting spot is recorded; on the floor itself no scroll is asked for")
	check(RETURN.warning(world).contains("이동 주문서가 없습니다"),"AUTO with a schedule starts here with a warning: "+RETURN.warning(world))
	if not await to_town():return
	check(RETURN.warning(world).is_empty(),"none elsewhere")
	var none: Dictionary=host.schedule_reenter(record)
	check(not none.ok and land()==4 and str(none.reason).contains("이동 주문서가 없어 마을에서 멈춥니다"),"no scroll: it stays in town and says why: "+str(none.reason))
	var scroll: String=grant(SCROLL,2)
	if scroll.is_empty():return
	# The town stop keeps the way back, whatever is registered for it.
	var auto: RefCounted=world.inventory_automation
	for mode: String in ["deposit","sell"]:
		var before: Dictionary=auto.state.duplicate(true)
		auto.state[mode]=[{"name":scroll,"id":"","keep":0,"identity":auto._identity(scroll,"")}]
		var next: Dictionary=host.schedule_settings()
		next.record=record
		var stocked: Dictionary=host.schedule_stock(mode=="deposit",mode=="sell",next)
		check(stocked.ok and int(world.inventory.get(scroll,0))==2 and auto.state[mode].size()==1,"the schedule's %s leaves the floor's scroll in the bag: %s"%[mode,stocked])
		if mode=="deposit":own_deposit(auto,scroll)
		check(auto.held_names.is_empty() and RETURN.held(world,{"kind":"source","land_id":4,"cell":record.cell}).is_empty(),"nothing is held for another ground, nor after the town stop")
		auto.state=before
	world.level=60
	var low: Dictionary=host.schedule_reenter(record)
	check(not low.ok and land()==4 and int(world.inventory.get(scroll,0))==2,"below the floor's level nothing is spent: "+str(low.reason))
	world.level=70
	var back: Dictionary=host.schedule_reenter(record)
	var cell: Array=world.orim_current_land().get("cell",[0,0])
	check(back.ok and land()==FLOOR and int(world.inventory.get(scroll,0))==1,"one scroll of the floor is spent: %s, left %d"%[back,int(world.inventory.get(scroll,0))])
	check(absi(int(cell[0])-int(record.cell[0]))<=4 and absi(int(cell[1])-int(record.cell[1]))<=4,"back at the recorded spot: %s / %s"%[cell,record.cell])
	var saved: Variant=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(saved is Dictionary and int(saved.get("inventory",{}).get(scroll,0))==1,"the arrival save holds the debit")
	if not await to_town():return
	check(host.schedule_reenter(record).ok and not world.inventory.has(scroll),"the last scroll is used up")
	if not await to_town():return
	check(not host.schedule_reenter(record).ok and land()==4,"and then it stops in town again")
	var amulet: String=grant(AMULET,1)
	if not amulet.is_empty():
		check(host.schedule_reenter(record).ok and land()==FLOOR and int(world.inventory.get(amulet,0))==1,"the floor's own amulet serves and stays in the bag")
		if not await to_town():return
	var field: Dictionary={"kind":"source","land_id":4,"cell":world.orim_current_land().cell}
	check(not RETURN.applies(world,field) and host.schedule_reenter(field).ok,"an ordinary hunting ground is re-entered as before")
	# The first floors are behind the village portal, not a scroll.
	for first: Array in [[22792,33172],[47914,204424]]:
		check(not first[0] in RETURN.FLOORS,"Land %d takes no scroll"%first[0])
	var one: Dictionary=preload("res://scripts/resources/current523_definition_rows.gd").row("Territories",33172)
	check(world.content523_enter_land(22792,[int(one.StartX),int(one.StartY),int(one.EndX),int(one.EndY)],world.DUNGEON523_ENTRY_WAIVE+world.MAP523_ARRIVAL_WAIVE).ok and RETURN.warning(world).is_empty(),"on 오만의 탑 1층: no warning")
	var floor_one: Dictionary=host.schedule_record_position()
	if not await to_town():return
	world.inventory.erase(amulet)
	check(host.schedule_reenter(floor_one).ok and land()==22792,"back to 오만의 탑 1층 without a scroll")
	world.queue_free()
	await process_frame
