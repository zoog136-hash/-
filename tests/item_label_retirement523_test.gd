extends SceneTree

const RET = preload("res://scripts/loot/retired_enhancement_items523.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PACK = preload("res://tests/pack_profile.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const S = preload("res://scripts/resources/current523_definition_rows.gd")
const CASH = preload("res://scripts/shop/source523_cash_packages.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const DUNGEON = preload("res://scripts/dungeons/dungeon_play_service.gd")
const QUEST = preload("res://scripts/quests/source_quest523.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const ACCOUNT = preload("res://scripts/characters/account_store.gd")
const EVENT := 122734
const ORDINARY := 6431
const SEASONAL_TWINS := [165463, 181024]

var checks := 0
var failures: Array[String] = []
var world: TwilightWorld

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, description: String) -> bool:
	checks += 1
	if not condition:
		failures.append(description)
		printerr("ITEM_LABEL_RETIREMENT_FAIL ",description)
	return condition

func run() -> void:
	for name_value: String in ["  버프 (이벤트)  ", "(퀘스트) 재료", " (퀘스트) A (이벤트)\n"]:
		check(RET.display_name(name_value), "exact edge matches "+name_value)
	for name_value: String in ["버프 [이벤트]", "[퀘스트] 재료", "A (이벤트)(각인)", "A (퀘스트)", "(이벤트) 버프"]:
		check(not RET.display_name(name_value), "other markers stay "+name_value)
	check(RET.DISPLAY_IDS.item(EVENT) and RET.DISPLAY_IDS.item(float(EVENT)) and not RET.DISPLAY_IDS.item(EVENT+0.25), "pinned policy uses exact integral identity")
	check(RET.display_reference("이전 소지품 · 원본#122734 · 축복@@@instance") and RET.display_reference("이전 상점 품목 · 상점#122734"), "saved identity and blessing suffix")
	check(not RET.display_reference("다른 아이템 · 원본#0122734") and RET.previously_excluded(133134) and not RET.previously_excluded(EVENT), "classification keeps earlier policy and new label separate")
	var same_name: Array = [{"name":"봉인된 비법서","source_item_class_id":SEASONAL_TWINS[0],"tradeable":false},
		{"name":"봉인된 비법서","source_item_class_id":SEASONAL_TWINS[1],"tradeable":true}]
	var sample: Array = [{"name":"종료 (이벤트)"},same_name[0],{"name":"(퀘스트) 기타"},same_name[1]]
	check(RET.catalog(sample) == same_name and sample.size()==4, "exact labels leave distinct same-name IDs and original arrays")
	drop_rolls()
	bag_rolls()
	ordinary_rewards()
	# Pack launch: the pinned definitions are installed, so the Main part runs.
	var runtime: bool = PACK.mode("--runtime" in OS.get_cmdline_user_args())
	if runtime:
		if check(OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/"),"disposable profile required") \
				and check(S.identity().get("source_sha256")==S.SOURCE_SHA,"pinned original archive"):
			await exercise_main()
	if is_instance_valid(world):
		world.queue_free()
		await process_frame
	ACCOUNT.session.clear()
	print("ITEM_LABEL_RETIREMENT_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures}, runtime, "retired item labels on actual Main", "-- --runtime")))
	quit(0 if failures.is_empty() else 1)

func drop_rolls() -> void:
	var current := {str(EVENT):{"item_class_id":EVENT,"item":{"grade":"일반"},"kind":"material","retired_label":true,
			"variants":{"1:0":{},"2:0":{}}},
		str(ORDINARY):{"item_class_id":ORDINARY,"item":{"name":"control","grade":"일반"},"kind":"material",
			"variants":{"1:0":{"bless_state":"normal"}}}}
	for seed_value: int in [1,2,3,4,13,38]:
		var random := RandomNumberGenerator.new()
		random.seed=seed_value
		var expected := RandomNumberGenerator.new()
		expected.seed=seed_value
		var rank := expected.randi_range(0,1)
		expected.randi_range(0, 1 if rank==1 else 0)
		var selected: Dictionary = D.pick(current,"material","",random)
		check(random.state==expected.state and (selected.is_empty() if rank==1 else selected.get("item_name")=="control"), "retired slot consumes the original two draws")

func bag_rolls() -> void:
	var random := RandomNumberGenerator.new()
	random.seed=523
	var prior := random.state
	var keep := {"limit_class":CASH.ALL_CLASSES,"given":false,"probability":50,"item_class_id":ORDINARY}
	var removed := {"limit_class":CASH.ALL_CLASSES,"given":false,"probability":50,"item_class_id":EVENT}
	var result: Dictionary = CASH.roll_bag({"entries":[keep,removed]},1,random)
	check(not result.ok and random.state==prior,"mixed random cash bag refuses before a roll")
	check(CASH.roll_bag({"entries":[keep]},1,random).get("rewards")==[keep], "unchanged approved reward count")
	# The original chance is out of 10,000,000: 5% beside a fixed row is 5%.
	var fixed: Dictionary = keep.merged({"given":true,"probability":0},true)
	var rare: Dictionary = keep.merged({"probability":500000},true)
	var share := func(entries: Array, gone: Array) -> float:
		var count := 0
		for index: int in 20000:
			var rewards: Array = CASH.roll_bag({"entries":entries,"removed_entries":gone},1,random).rewards
			if rewards[0]!=fixed or rewards.size()>2: return -1.0
			count += int(rewards.size()==2)
		return count/20000.0
	check(absf(share.call([fixed,rare],[])-0.05)<0.01,"a 5% row beside a fixed row comes at 5%, the fixed row always")
	check(absf(share.call([fixed,rare],[keep.merged({"probability":1000000},true)])-0.05)<0.01,"a removed row keeps its share and gives nothing")
	check(share.call([fixed,keep.merged({"probability":10000000},true)],[])==1.0,"a full row always comes")
	check(share.call([fixed,rare],[keep.merged({"probability":9500000},true)])==1.0,"a box that only lacks removed rows still gives one of its own")

class DungeonInventory extends Node:
	var inventory: Dictionary = {"명예 코인":4}
	var item_instances: Dictionary = {}

func ordinary_rewards() -> void:
	var fixture := DungeonInventory.new()
	var service := DUNGEON.new()
	service.world=fixture
	var plan: Dictionary = service.reward_plan([
		{"row":{"RewardClassID":231162,"ItemBlessCodeID":1,"Amount":1},"type":"Item","item":{"name":"드래곤의 성수 (이벤트)"}},
		{"row":{"RewardClassID":3631,"ItemBlessCodeID":1,"Amount":3},"type":"Item","item":{"name":"명예 코인"}},
	])
	check(plan.get("ok",false) and plan.inventory=={"명예 코인":7} and plan.item_instances.is_empty()
		and plan.withheld.size()==1 and fixture.inventory=={"명예 코인":4}, "legacy Orim payout withholds only its tagged award")
	service.world=null
	fixture.free()
	var quest_rewards := [
		{"ID":1,"RewardClassID":EVENT,"Amount":1,"type_name":"Item"},
		{"ID":2,"RewardClassID":0,"Amount":7,"type_name":"Exp"},
	]
	for reward: Dictionary in quest_rewards:
		reward.merge({"CharacterClassID":0,"ClanOnly":false,"RewardEnhancementTypeID":1})
	var quest_plan: Dictionary = QUEST.new().reward_plan({"enhancements":[],"source_rewards":quest_rewards},{})
	check(quest_plan.get("ok",false) and quest_plan.exp==7 and quest_plan.items.is_empty()
		and quest_plan.source_retired_rewards==[{"reward_id":1,"item_class_id":EVENT,"reason":"user_display_label_item_retirement"}],
		"quest keeps ordinary XP while excluding a tagged item")

func exercise_main() -> void:
	root.size=Vector2i(2048,919)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.set_process(false)
	world.save_timer=-100000
	await process_frame
	if not check(QA.enter_game(world),"actual Main enters"):return
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world.player.auto_enabled=false
	var source: Dictionary = D.definition_id(str(EVENT))
	check(source.get("original_item",{}).get("ID")==EVENT and not source.get("native_record",{}).is_empty(), "archive still resolves a retired record")
	check(world.source_item_record(EVENT).is_empty() and world._catalog_item_from_source_id("m523:item:"+str(EVENT)).is_empty(),"active original item lookup excludes event")
	var active := 0
	for records: Array in [world.catalog_db.get("아이템",[]),world.item_db]:
		for record: Dictionary in records:
			active += int(RET.display_record(record))
	check(active==0,"both Main registries exclude all matching rows")
	for id: int in SEASONAL_TWINS:
		check(not world._catalog_item_from_source_id("m523:item:"+str(id)).is_empty(),"same-label season variant remains #"+str(id))
	var grant := {"item_class_id":EVENT,"amount":1,"bless_raw":1,"enchant":0}
	check(not world.stage_source_item_grants([grant],{"kind":"isolated_catalog_regression"}).ok,"exact supplier refuses new event stock")
	check(not world.source_shop._resolve({"unit_id":4,"class_id":EVENT,"amount":1},true,{},100).ok and CASH.resolve(world,EVENT).is_empty(),"both shop supply paths refuse")
	check(not preload("res://scripts/crafting/patch523_rules.gd").new()._source_item_allowed(EVENT),"craft item gate refuses")
	check(not world.item_book523._prove({"item_class_id":EVENT}).ok,"collection turn-in refuses")
	check(not STACK.stage_floor_grant(source.native_record,1,{}).ok,"new ground stock refuses")
	if "--legacy-stock" in OS.get_cmdline_user_args():
		await legacy_stock()

func legacy_stock() -> void:
	var event_uid: String = find_physical(EVENT)
	var ordinary_uid: String = find_physical(ORDINARY)
	if not check(not event_uid.is_empty() and not ordinary_uid.is_empty(),"Main loaded the baseline physical receipts"): return
	var event_key: String = world.item_instances[event_uid].name
	var ordinary_key: String = world.item_instances[ordinary_uid].name
	var original: Dictionary = world.item_instances[event_uid].duplicate(true)
	var save_hash: String = FileAccess.get_sha256(world.save_path())
	var event_ref: String = event_key+"@@@"+event_uid
	check(world.inventory.get(event_key)==2 and STACK.proof(world,event_uid).get("remaining")==2,"both legacy units and valid receipt load")
	await touch_bag(event_ref, "")
	check(world.inventory.get(event_key)==2 and FileAccess.get_sha256(world.save_path())==save_hash,
		"original bag touch leaves the archived stock and file untouched")
	world.hud.inventory_item_activated.emit(event_ref)
	world.hud.warehouse_transfer_requested.emit(event_key,1,"deposit",event_uid)
	check(world.inventory.get(event_key)==2 and world.item_instances.get(event_uid)==original and FileAccess.get_sha256(world.save_path())==save_hash,
		"bag and warehouse requests leave archived stock, receipt and save intact")
	await touch_bag(ordinary_key+"@@@"+ordinary_uid, "사용")
	check(int(world.inventory.get(ordinary_key,0))==0 and world.active_item_buffs.has(ordinary_key), "same Main bag still applies the ordinary item")
	check(world._save_game(true)==OK,"snapshot with archived items is saveable")
	world._load_game(true)
	check(world.inventory.get(event_key)==2 and STACK.proof(world,event_uid).get("remaining")==2 and int(world.inventory.get(ordinary_key,0))==0,
		"subsequent reload keeps archived ownership and ordinary debit")

func find_physical(id: int) -> String:
	for uid: String in world.item_instances:
		if world.item_instances[uid].get("record",{}).get("source_item_class_id")==id: return uid
	return ""

func touch_bag(reference: String, expected_action: String) -> void:
	var hud := world.hud
	for attempt: int in 60:
		if is_instance_valid(hud.original_main_ui_controller):break
		await process_frame
	if not check(is_instance_valid(hud.original_main_ui_controller),"original UI bound after the lobby"):return
	if not hud.original_inventory_is_open(): hud.toggle_inventory()
	await process_frame
	if not check(hud.original_inventory_is_open(),"original UI bag opens"):return
	var view: RefCounted = hud.original_main_ui_controller._inventory_view
	hud.original_inventory_scroll_by(4096.0)
	for attempt: int in 30:
		var hit: Control = view._hits.get(reference,{}).get("control")
		if is_instance_valid(hit):
			var point: Vector2 = hit.get_global_transform_with_canvas() * (hit.size * 0.5)
			if hud.original_inventory_hit_at(point).get("reference")==reference:
				hud.original_main_ui_controller.close_item_tooltip()
				hud.pointer_transfer.reset_tap_history()
				hud.lineage_inventory_ui.disarm_item_action()
				tap(point)
				check(hud.lineage_inventory_ui.selected_item==reference and hud.lineage_inventory_ui.item_action_label(reference)==expected_action,
					"original bag selected the physical slot with the expected use action")
				tap(point)
				await process_frame
				return
		hud.original_inventory_scroll_by(-164.0)
		await process_frame
	check(false,"physical slot must remain reachable from the original bag")

func tap(point: Vector2) -> void:
	for press: bool in [true,false]:
		var event := InputEventScreenTouch.new()
		event.index=6
		event.pressed=press
		event.position=point
		root.push_input(event,true)
