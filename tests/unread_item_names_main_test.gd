extends SceneTree
## A start from prepared tables has read only the few items it needed. A reader
## that answered {} for the others showed a box's rewards as "아이템 #2421" and
## left a quest's held enchant scroll out of the enhancement list.
## Actual Main with the original pack; every item used here is unread first.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const STOCK = preload("res://scripts/crafting/patch523_enhance_stock.gd")
const OWN = preload("res://scripts/quests/quest_reward_ownership.gd")
const BOOK = preload("res://scripts/crafting/patch523_enhance_source_book.gd")
const IDENTITY = preload("res://scripts/ui/source523_item_identity.gd")
const RETIRED = preload("res://scripts/loot/retired_runtime_items523.gd")
const BOX_KINDS := ["guaranteed_bag", "source_weighted_bag", "mixed_rewards_bag"]
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("UNREAD_ITEM_NAMES_FAIL: ", label)
	return ok

func run() -> void:
	if PRESENCE.definitions():
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		for i: int in 6: await process_frame
		if check(QA.enter_game(world, "기사"), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.set_process(false)
			world.field_population.set_process(false)
			pack_ran = true
			box_text()
			held_scrolls()
		world.queue_free()
		for i: int in 4: await process_frame
	print("UNREAD_ITEM_NAMES_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "unread original items on actual Main")))
	quit(0 if failures.is_empty() else 1)

## Every reward line of a box names its reward, without reading definitions.
func box_text() -> void:
	var boxes: Array = []
	for record: Variant in world.catalog_db["아이템"]:
		if not record is Dictionary or record.get("source_m_native_item") != true or RETIRED.record(record): continue
		var spec: Variant = FIELDS.full(record).get("source_use_spec", {})
		if spec is Dictionary and spec.get("kind") in BOX_KINDS and spec.get("activation_status") == "unrestricted": boxes.append([record, spec.rewards])
	var numbered: Array = []
	var other_name: Array = []
	var rewards: int = 0
	var slowest: float = 0.0
	var known: int = DROPS.definition_count()
	var texts: Array = []
	for index: int in range(0, boxes.size(), maxi(1, boxes.size() / 60)):
		var started: int = Time.get_ticks_usec()
		var text: String = DROPS.item_details(boxes[index][0])
		slowest = maxf(slowest, (Time.get_ticks_usec() - started) / 1000.0)
		if text.contains("아이템 #") and text.count("아이템 #") > text.count("원본 아이템 #"): numbered.append(int(boxes[index][0].source_item_class_id))
		texts.append([text, boxes[index][1].slice(0, 40)])
	evidence["read_by_text"] = DROPS.definition_count() - known
	# The same name as the reward itself has once it is in the bag.
	for entry: Array in texts:
		for reward: Dictionary in entry[1]:
			var id: int = int(reward.item_class_id)
			var name: String = str(FIELDS.field(DROPS.definition_id(str(id)).get("native_record", {}), "source_display_name", ""))
			if name.is_empty(): continue
			# 수호석's own label is its description; players read its name.
			if id == IDENTITY.GUARDIAN_STONE: name = "수호석"
			rewards += 1
			if not entry[0].contains(name + " ×%d" % int(reward.amount)): other_name.append([id, name])
	evidence["boxes"] = {"checked":texts.size(), "rewards":rewards, "slowest_ms":snappedf(slowest, 0.1)}
	check(texts.size() > 40 and rewards > 100 and numbered.is_empty(), "no box shows a reward's number: " + str(numbered.slice(0, 10)))
	check(other_name.is_empty(), "each reward has its own name: " + str(other_name.slice(0, 10)))

## Quest enchant scrolls an old save still holds as "[원본 보상] …".
func held_scrolls() -> void:
	var quests: Variant = world.quest_service
	var listed: Array = []
	var missing: Array = []
	for quest: String in quests.index:
		for reward: Dictionary in quests.source.full(quests.index[quest]).get("source_rewards", []):
			var item: Variant = reward.get("source_item")
			if not item is Dictionary or item.is_empty() or RETIRED.item(int(item.ID)) or listed.has(int(item.ID)): continue
			var id: int = int(item.ID)
			var bless: int = int(reward.ItemBlessCodeID)
			if str(SOURCE.row("ItemCategory", int(item.CategoryID)).get("Name", "")).begins_with("Scroll") == false: continue
			if not BOOK.declares_scroll(DROPS.variant_item(DROPS.definition_id(str(id)).get("native_record", {}), bless)): continue
			var name: String = "[원본 보상] " + str(item.Name)
			var amount: int = int(reward.Amount)
			world.inventory = {name:amount}
			world.item_instances = {"77":{"name":name, "level":0, "source_reward_quantity":amount,
				"record":{"name":name, "slot":"quest_reward", "source":"lineagem_patch523", "source_snapshot":"patch523", "sourceId":"m523:item:%d" % id, "source_pending_use":true, "source_original_item":item, "source_item_class_id":id, "source_reward_id":int(reward.ID), "source_bless_code_id":bless, "source_use_immediately":false},
				"quest_reward_receipt":{"schema":1, "quest_id":quest, "reward_id":int(reward.ID), "item_class_id":id, "bless_code_id":bless, "source_sha256":SOURCE.SOURCE_SHA, "quantity":amount}}}
			quests.claimed = {quest:true}
			if not OWN.proof(world, "77").get("ok", false): continue
			DROPS.forget_definition(str(id))
			listed.append(id)
			if STOCK.quest_scroll(world, "77").is_empty(): missing.append(id)
	evidence["held_scrolls"] = listed
	check(not listed.is_empty() and missing.is_empty(), "an unread held scroll is in the enhancement list: %s of %s missing" % [missing, listed])
