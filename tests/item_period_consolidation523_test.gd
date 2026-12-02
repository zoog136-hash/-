extends SceneTree

const PERIOD = preload("res://scripts/loot/item_period_aliases523.gd")
const RETIRED = preload("res://scripts/loot/retired_enhancement_items523.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const CASH = preload("res://scripts/shop/source523_cash_packages.gd")
const ACQUISITION = preload("res://scripts/acquisition523/item_acquisition523.gd")
const PROBABILITY = preload("res://scripts/ui/original_ui/source_main_box_probability_window.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const ACCOUNT = preload("res://scripts/characters/account_store.gd")
const OLD_BAG := 361152
const OLD_VAULT := 364424
const EXPIRED := 155103
const BASE := 133593

var checks: int = 0
var failures: Array[String] = []
var world: TwilightWorld

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
		printerr("PERIOD_CONSOLIDATION_FAIL ",label)
	return condition

func run() -> void:
	for id: int in PERIOD.MAP:
		var target: int = PERIOD.canonical(id)
		check(target!=id and PERIOD.canonical(target)==target and PERIOD.TARGETS.has(target) and not RETIRED.item(id) and not RETIRED.item(target),
			"permanent target has no exclusion or alias chain #"+str(id))
	check(PERIOD.old_reference("기간형 · 원본#361152@@@stock")==OLD_BAG and PERIOD.old_reference("기간형 · 원본#0361152")==0
		and PERIOD.old_reference("기간형")==0,"legacy identity uses a canonical number and never name alone")
	var raw := {"source_item_class_id":OLD_BAG,"name":"기간형"}
	var target := {"source_item_class_id":BASE,"name":"본품"}
	var catalog: Array = [raw,target]
	check(PERIOD.catalog(catalog)==[target] and catalog.size()==2,"registration filters old identity without mutating definitions")
	if "--runtime" in OS.get_cmdline_user_args():
		if check(OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/"),"isolated Main profile") \
				and check(SOURCE.identity().get("source_sha256")==SOURCE.SOURCE_SHA,"pinned original definitions"):
			await actual_main()
	if is_instance_valid(world):
		world.queue_free()
		await process_frame
	ACCOUNT.session.clear()
	print("ITEM_PERIOD_CONSOLIDATION_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func actual_main() -> void:
	root.size=Vector2i(2048,919)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.set_process(false)
	world.save_timer=-100000
	await process_frame
	if not check(QA.enter_game(world,"기사"),"actual Main enters"):return
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world.player.auto_enabled=false
	world._clear_monsters()
	world._clear_drops()
	for source_id: int in PERIOD.MAP:
		var ready: Dictionary = SUPPLY.quote_grant(world,{"item_class_id":source_id,"amount":1,"bless_raw":1,"enchant":0})
		check(ready.get("ok",false) and world._catalog_item_from_source_id("m523:item:"+str(source_id)).is_empty(),
			"archived alias is not active and canonical grant is ready #%d %s" % [source_id,str(ready.get("error",""))])
	if "--legacy-stock" in OS.get_cmdline_user_args():
		await legacy_stock()
		await legacy_quickslot()
	await cash_open(273921,false)
	await cash_open(302321,false)
	await cash_open(134633,true)
	await exact_period_reward(193083,193073,190744)
	await exact_period_reward(274052,271948,231772)
	await select_period_reward()
	if "--craft" in OS.get_cmdline_user_args():test_craft()

func count(id: int, inventory: Dictionary) -> int:
	var total: int = 0
	for key: String in inventory:
		if key.ends_with(" · 원본#"+str(id)):
			total+=int(inventory[key])
		elif id==231772 and key=="문양 초기화 두루마리":total+=int(inventory[key])
	return total

func legacy_stock() -> void:
	var initial_hash: String = FileAccess.get_sha256(world.save_path())
	check(count(OLD_BAG,world.inventory)==0 and count(BASE,world.inventory)==6,"old bag stock and normal stock share a single permanent key")
	check(count(OLD_VAULT,world.warehouse.stacks)==0 and count(231772,world.warehouse.stacks)==2,"vault exact stock moves to the specialist owner")
	check(count(EXPIRED,world.inventory)==3 and count(171514,world.inventory)==0,"expired prior stock stays held without revival")
	var preserved_lock: bool = false
	for uid: String in world.item_instances:
		var entry: Dictionary = world.item_instances[uid]
		if entry.get("record",{}).get("source_item_class_id")==BASE and entry.get(STACK.RECEIPT,{}).get("origin",{}).get("kind")=="twilight_period_consolidation":
			preserved_lock=world._item_locked(entry.name,uid) and world.quickslots[5].get("instance_id")==uid
	check(preserved_lock,"physical lock and quickslot reference follow the verified quantity")
	check(count(364254,world.inventory)==0 and count(134633,world.inventory)==1 and world.quickslots[6].get("stock_source")=="m523:item:134633","exact old plain key and shortcut move to the permanent owner")
	for uid: String in world.item_instances:
		var entry: Dictionary = world.item_instances[uid]
		if entry.get("record",{}).get("source_item_class_id")==EXPIRED:
			world.hud.inventory_item_activated.emit(str(entry.name)+"@@@"+uid)
			break
	var refused: String = world.hud.message_label.text
	check(refused.contains("만료") and count(EXPIRED,world.inventory)==3 and FileAccess.get_sha256(world.save_path())==initial_hash,
		"expired bag action preserves original save bytes and stock (%s)" % refused)
	world.equipment_collections.test_save_writer = func(_path: String, _data: Dictionary) -> Error: return ERR_CANT_CREATE
	check(world._save_game(true)!=OK and FileAccess.get_sha256(world.save_path())==initial_hash,"failed migration save keeps the old file")
	world.equipment_collections.test_save_writer = Callable()
	world._load_game(true)
	check(count(BASE,world.inventory)==6 and count(231772,world.warehouse.stacks)==2,"old file retries the conversion once")
	check(world._save_game(true)==OK,"ordinary save persists migration")
	world._load_game(true)
	check(count(BASE,world.inventory)==6 and count(EXPIRED,world.inventory)==3 and count(231772,world.warehouse.stacks)==2,
		"reload repeats no completed transfer")

func legacy_quickslot() -> void:
	var before: Dictionary = world.card_draw_fusion.export_state().duplicate(true)
	world.hud.quickslot_pressed.emit(6)
	await process_frame
	check(count(134633,world.inventory)==0 and before!=world.card_draw_fusion.export_state() and world.hud.is_card_reveal_busy(),
		"previous exact key now uses a physical permanent ticket through its real quickslot: "+world.hud.message_label.text)
	await close_reveal()

func cash_open(id: int, reveal: bool) -> void:
	var key: String = ""
	for row: Dictionary in world.catalog_db.get("아이템",[]):
		if row.get("source")==CASH.TAG and row.get("source_item_class_id")==id:
			key=str(row.name)
			break
	if not check(not key.is_empty(),"installed original shop box #%d" % id):return
	var previous: int = int(world.inventory.get(key,0))
	world.inventory[key]=previous+1
	world.mark_ownership_changed()
	world.hud.refresh_inventory(world.inventory)
	var cards: Dictionary = world.card_draw_fusion.export_state().duplicate(true)
	if not await use_bag(key):return
	var message: String = world.hud.message_label.text
	check(int(world.inventory.get(key,0))==previous and cards!=world.card_draw_fusion.export_state(),"box consumes one and grants its real cards #%d %s" % [id,message])
	check(world.hud.is_card_reveal_busy()==reveal and (reveal or message.contains("개봉")),"ordinary receipt versus single-deck reveal #%d %s" % [id,message])
	print("PERIOD_BOX_ROUTE id=",id," reveal=",world.hud.is_card_reveal_busy())
	await close_reveal()

func close_reveal() -> void:
	var hud := world.hud
	if is_instance_valid(hud.card_reveal_stage):
		if hud.original_gacha_reveal_open():hud.original_main_ui_controller.close_feature_windows()
		else:hud.card_reveal_stage.finished.emit()
		await process_frame

func exact_period_reward(parent: int, source_child: int, target: int) -> void:
	var amount: int = count(target,world.inventory)
	var ref: String = setup_parent(parent)
	if ref.is_empty() or not await use_bag(ref):return
	var count_after: int = count(target,world.inventory)
	check(count_after>amount and count(source_child,world.inventory)==0 and not world.item_instances.has(ref.get_slice("@@@",1)),
		"actual original box delivers the permanent ID #%d -> #%d %s" % [source_child,target,world.hud.message_label.text])
	var record: Dictionary = DROPS.definition_id(str(parent)).get("native_record",{})
	check(PROBABILITY.bag_rows(record,STACK.current_class(world)).any(func(row: Dictionary) -> bool:return row.item_class_id==target and row.given),"box probability shows the permanent item's own ID")
	print("PERIOD_REWARD_ROUTE parent=",parent," old=",source_child," canonical=",target," units=",count_after-amount)

func setup_parent(parent: int) -> String:
	var staged: Dictionary = world.stage_source_item_grants([{"item_class_id":parent,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"isolated_period_parent"})
	if not check(staged.get("ok",false),"original parent bag available #%d %s" % [parent,str(staged.get("error",""))]):return ""
	world.inventory=staged.overrides.inventory
	world.item_instances=staged.overrides.item_instances
	var ref: String = ""
	for uid: String in world.item_instances:
		var entry: Dictionary = world.item_instances[uid]
		if entry.get("record",{}).get("source_item_class_id")==parent:ref=str(entry.name)+"@@@"+uid;break
	world._update_hud()
	check(not ref.is_empty(),"physical original parent in bag #%d" % parent)
	return ref

func select_period_reward() -> void:
	var ref: String = setup_parent(183801)
	if ref.is_empty() or not await use_bag(ref):return
	var hud := world.hud
	var chooser: Node = hud.get_node_or_null("Patch523RewardChoice")
	if not check(is_instance_valid(chooser),"selected original box opens its selection owner (%s)" % hud.message_label.text):return
	var row: Dictionary = {}
	for candidate: Dictionary in chooser.original_rows():
		if candidate.item_class_id==171514:row=candidate;break
	if not check(not row.is_empty() and not str(row.name).contains("(기간)"),"selection keeps original row and presents canonical name and icon ID"):return
	var before: int = count(171514,world.inventory)
	var previous_rng: int = world.rng.state
	check(chooser.claim_entity(int(row.entity_id)) and count(171514,world.inventory)==before+int(row.amount)
		and not world.item_instances.has(ref.get_slice("@@@",1)) and world.rng.state==previous_rng,"selected original row pays the canonical units and consumes no RNG")
	await process_frame

func test_craft() -> void:
	var id := "patch523:262208"
	var recipe: Dictionary = world.patch523_equipment.recipes.get(id,{})
	var evidence: Dictionary = world.patch523_equipment.data.get("admission",{}).get("262208",{})
	print("PERIOD_CRAFT_ADMISSION ", id," ",JSON.stringify(recipe)," ",JSON.stringify(evidence))
	if not check(not recipe.is_empty(),"verified original recipe is admitted (%s)" % JSON.stringify(evidence)):return
	check(ACQUISITION.connected_crafts(231772,world.patch523_equipment.recipes).any(func(row: Dictionary) -> bool:return row.recipe_id==id),"permanent item's source lists former period recipe")
	world.inventory["명예 코인"]=15000
	world.mark_ownership_changed()
	var before: int = count(231772,world.inventory)
	var quote: Dictionary = world._craft_quote(id,1)
	if not check(quote.get("ok",false),"original recipe quote accepts correct material and count: "+str(quote.get("reason",""))):return
	world._patch523_craft_requested(id,1)
	check(count(231772,world.inventory)==before+1 and count(OLD_VAULT,world.inventory)==0 and int(world.inventory.get("명예 코인",0))==0,
		"production consumes 15000 and creates one permanent specialist item: "+world.hud.message_label.text)

func use_bag(reference: String) -> bool:
	var hud := world.hud
	for ignored: int in 60:
		if is_instance_valid(hud.original_main_ui_controller):break
		await process_frame
	if not check(is_instance_valid(hud.original_main_ui_controller),"original HUD bound"):return false
	if not hud.original_inventory_is_open():hud.toggle_inventory()
	await process_frame
	if not check(hud.original_inventory_is_open(),"original bag opened"):return false
	var bag: Control = hud.lineage_inventory_ui
	var displayed: String = str(bag._grouped_bag_references.get(reference,reference))
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	hud.original_inventory_scroll_by(4096.0)
	for ignored: int in 30:
		var hit: Control = view._hits.get(displayed,{}).get("control")
		if is_instance_valid(hit):
			var point: Vector2 = hit.get_global_transform_with_canvas()*(hit.size*0.5)
			if hud.original_inventory_hit_at(point).get("reference")==displayed:
				hud.original_main_ui_controller.close_item_tooltip()
				hud.pointer_transfer.reset_tap_history()
				hud.lineage_inventory_ui.disarm_item_action()
				tap(point)
				if not check(bag.item_action_label(displayed)=="사용","original slot use armed "+displayed):return false
				tap(point)
				await process_frame
				return true
		hud.original_inventory_scroll_by(-164.0)
		await process_frame
	return check(false,"original bag slot reachable "+reference)

func tap(point: Vector2) -> void:
	for pressed: bool in [true,false]:
		var event := InputEventScreenTouch.new()
		event.index=6
		event.pressed=pressed
		event.position=point
		root.push_input(event,true)
