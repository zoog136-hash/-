extends SceneTree
## TWILIGHT 근사 2026-11-17: an explicit allow list of TestItem craft and quest results
## (current523_definition_rows.APPROX_TEST_ITEMS) is read as ordinary items; every
## other test item stays refused. With the original ZIP, in actual Main: the rows read
## TestItem=false, the items are registered, a card item gives its original card, a box
## opens through its own LuckyBag rows, and the crafts that give them are admitted.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const PREVIOUS_ITEMS = [1067,1068,1069,1070,111114,115802,189614,221871,
	125502,125512,125522,124562,124572,124582,124592,124602,124612,
	130631,130641,97434,97444,97454,111654,111664,111674]
const QUEST_BOXES = [96054,96064,96074]
const QUEST_CARDS = [98494,98504,98514]
## 코인 단지 of the expeditions: item, its coin.
const POTS = {116032:"마법인형 제작 코인",268982:"성물 제작 코인"}
## 드래곤의 루비 / 사파이어 of the same reward tables stay test items.
const STILL_REFUSED = [113872,113882]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("TEST_ITEM_ALLOWLIST523_FAIL: ",label)
	return condition

func _initialize() -> void: call_deferred("run")

func record(id: int) -> Dictionary:
	return D.variant_item(D.definition_id(str(id)).get("native_record",{}),1)

func runtime() -> void:
	check(SOURCE.row("ItemClass",1067).get("TestItem") == false and SOURCE.row("ItemClass",125502).get("TestItem") == false, "allow-listed rows read TestItem=false")
	check(SOURCE.row("ItemClass",962).get("TestItem") == true and SOURCE.row("ItemClass",328371).get("TestItem") == true, "other test items stay TestItem=true")
	for id: int in QUEST_BOXES+QUEST_CARDS+POTS.keys():
		var projected: Dictionary = SOURCE.row("ItemClass",id)
		var previous: bool = SOURCE.approximate_test_items
		SOURCE.approximate_test_items = false
		var original: Dictionary = SOURCE.row("ItemClass",id)
		SOURCE.approximate_test_items = previous
		check(original.get("TestItem")==true and projected.get("TestItem")==false and SOURCE.approximated_item(original)==projected,"only the local rule admits quest item #"+str(id))
	for id: int in STILL_REFUSED: check(SOURCE.row("ItemClass",id).get("TestItem") == true and record(id).is_empty(),"still a refused test item #"+str(id))
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	for frame: int in 10: await process_frame
	var registered: Array = []; var profiles: Dictionary = {}
	for id: int in SOURCE.APPROX_TEST_ITEMS:
		var value: Dictionary = record(id)
		if not value.is_empty(): registered.append(id)
		profiles[str(id)] = STACK.profile(value).get("kind","") if not value.is_empty() else ""
	evidence["registered"] = registered.size(); evidence["profiles"] = profiles
	check(registered.size() == SOURCE.APPROX_TEST_ITEMS.size(), "all %d allow-listed items registered (%d)" % [SOURCE.APPROX_TEST_ITEMS.size(),registered.size()])
	check(str(profiles.get("1067","")) == "card" and str(profiles.get("125502","")) in ["bag","selection"], "card / box use owners "+str(profiles))
	for id: int in QUEST_BOXES: check(profiles.get(str(id))=="bag","quest intermediate box has its original use owner #"+str(id))
	for id: int in POTS: check(profiles.get(str(id))=="bag","the coin pot has its original use owner #"+str(id))
	for id: int in QUEST_CARDS: check(profiles.get(str(id))=="card","quest card has its original use owner #"+str(id))
	check(record(962).is_empty(), "a test item outside the list is not registered")
	# Card: 아크 나이트 (BuffCardID 140).
	world.inventory = {}; world.item_instances = {}
	var staged: Dictionary = INVENTORY.stage(world,[{"item_class_id":1067,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	if check(staged.get("ok",false), "grant 아크 나이트 card item: "+str(staged.get("error",""))):
		world._save_game(true,staged.overrides)
		world.inventory = staged.overrides.inventory; world.item_instances = staged.overrides.item_instances
		world.item_use_cooldowns.clear()
		var used: Dictionary = STACK.try_use(world,str(record(1067).name))
		evidence["card_use"] = {"ok":used.get("ok"),"reason":used.get("reason",""),"message":used.get("message","")}
		check(used.get("ok",false), "the card item gives its original card "+str(evidence.card_use))
	# Crafts giving them.
	var book: Object = world.patch523_equipment
	var crafts: Array = []
	for id: String in book.recipes:
		if int(str(book.recipes[id].result.source_id)) in SOURCE.APPROX_TEST_ITEMS: crafts.append(id)
	evidence["crafts"] = crafts
	evidence["rejected"] = book.data.get("recipe_summary",{}).get("rejected",{})
	check(crafts.size() >= 10, "crafts with an allow-listed result are admitted (%d)" % crafts.size())
	await pots(world)
	world.queue_free()
	for frame: int in 5: await process_frame

## Pots found before they could be opened: from the expedition storage and from
## the bag stack an older version already withdrew, through a save and a reload.
func pots(world: Node) -> void:
	var expedition: RefCounted = world.expedition_local
	if not check(world.get_expedition_catalog().ready(), "the expedition tables are ready"): return
	for id: int in POTS:
		var coin: String = POTS[id]
		var key: String = "%d:1:0" % id
		expedition.state.storage = {key:3}
		expedition.state.storage_order = [key]
		var got: Dictionary = expedition.withdraw(key,3)
		var old_name: String = expedition.inventory_name(key)
		if not check(got.get("ok",false) and int(world.inventory.get(old_name,0)) == 3 and expedition.state.storage.is_empty(), "#%d leaves the storage under its old stack name: %s" % [id,got]): continue
		world._load_game(true)
		await process_frame
		check(int(world.inventory.get(old_name,0)) == 3 and not world.source_save_blocked, "#%d the old stack survives a reload" % id)
		world._on_inventory_item_activated(old_name)
		var name: String = str(record(id).name)
		check(int(world.inventory.get(name,0)) == 3 and not world.inventory.has(old_name), "#%d the old stack becomes the item: %s" % [id,world.hud.message_label.text])
		var coins: int = int(world.inventory.get(coin,0))
		world.source_save_blocked = true
		world.item_use_cooldowns.clear()
		world._on_inventory_item_activated(name)
		await process_frame
		check(int(world.inventory.get(name,0)) == 3 and int(world.inventory.get(coin,0)) == coins, "#%d a refused save keeps the pot" % id)
		world.source_save_blocked = false
		world.item_use_cooldowns.clear()
		world._on_inventory_item_activated(name)
		await process_frame
		var gained: int = int(world.inventory.get(coin,0)) - coins
		check(int(world.inventory.get(name,0)) == 2 and gained in [3,10,50,500], "#%d one pot opens to its original coins: %d (%s)" % [id,gained,world.hud.message_label.text])
		check(world._save_game(true) == OK, "#%d saved" % id)
		world._load_game(true)
		await process_frame
		check(int(world.inventory.get(name,0)) == 2 and int(world.inventory.get(coin,0)) == coins+gained, "#%d pots and coins are read back" % id)
	# Another test item of the same tables is still refused.
	var ruby: String = "%d:1:0" % STILL_REFUSED[0]
	expedition.state.storage = {ruby:1}
	expedition.state.storage_order = [ruby]
	expedition.withdraw(ruby,1)
	var held: Dictionary = world.inventory.duplicate()
	world._on_inventory_item_activated(expedition.inventory_name(ruby))
	check(world.inventory == held and str(world.hud.message_label.text).contains("테스트"), "드래곤의 루비 stays refused: "+str(world.hud.message_label.text))

func run() -> void:
	var expected: Array = PREVIOUS_ITEMS+QUEST_BOXES+QUEST_CARDS+POTS.keys()
	expected.sort()
	var actual: Array = SOURCE.APPROX_TEST_ITEMS.keys()
	actual.sort()
	check(actual==expected,"only the 33 reviewed item IDs are on the allow list")
	if not SOURCE.not_installed(): await runtime()
	print("TEST_ITEM_ALLOWLIST523_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed(), "allow-listed items granted on actual Main")))
	quit(0 if failures.is_empty() else 1)
