extends SceneTree
## Boxes and box drops as the original 523 tables state them (user decision
## 2026-12-24, audit findings 38, 39 and 92), on actual Main:
##  - LuckyBagEntityView.Probability is out of 10,000,000; the part no row
##    fills gives no random reward, and the box is still opened and consumed;
##  - 월드 보스 상자 and its kind give 드래곤의 (고급) 다이아몬드 at the original
##    chance (kept items #549/#124342) and 명예 코인 at its own;
##  - the bag's quantity opening, the quick slot (and its AUTO) and the
##    probability window use the same chances;
##  - 희귀 제작 비법서 #754 and twelve boxes drop from the monsters
##    NpcItemDropView lists; the excluded rewards inside are never given.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const BOXES = preload("res://scripts/loot/box_open_quantity.gd")
const WINDOW = preload("res://scripts/ui/original_ui/source_main_box_probability_window.gd")
const GACHA = preload("res://scripts/crafting/patch523_gacha_craft.gd")
const LOOT = preload("res://scripts/loot_drop.gd")
const DUMMY = preload("res://scripts/quests/source_dummy523.gd")
const MARKER := "RULES523_BOXES_RESULT"
const WHOLE := 10000000
## Openings simulated per box: the ones met in play get the large number.
const ROLLS := 200000
const FEWER_ROLLS := 20000
const PLAYED := [44822,113032,113102,263891,111254,344181,344691]
const CHANCE_PATH := "res://scripts/loot/box_original_chance523.gd"
const GATE_PATH := "res://scripts/loot/reward_row_drops523.gd"
const KEPT := {113892:549, 113902:124342, 111244:549}
## Original total below 10,000,000 (the 24 of finding 38; a retired one is not
## opened but keeps the same rule), and with a left-out test row as well (7).
const PARTIAL := [896,44822,113032,113042,113052,113062,113072,113082,113092,113102,122854,130901,133433,136194,136612,142293,152131,196001,196011,196021,203672,203682,263891,315982,
	134822,138233,150111,153633,173304,179731,183322]
## Rows of the kept diamonds.
const DIAMOND := [111254,243874,344181,344691,355333,355343]
## Full original total, but test rows left out: their share gives nothing.
const LEFT_OUT := [137633,133613,138603,169433,188734,193741,196108,199762,199812,203568]
## Retired "(이벤트)" boxes NpcItemDropView lists with a test row among the rewards.
const RETIRED_BOXES := [122291,122301,131521,131531,141584,141644,143581,172113,172843,226648]
## 희귀 제작 비법서 and the twelve boxes NpcItemDropView lists.
const ROW_DROPS := [754,162513,120682,162232,197451,259483,259493,208092,168843,259503,259513,344181,111254]
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false
## The readers this suite checks; null on a tree without them, where the
## openings below still run and show the earlier behaviour.
var chance: Script = load(CHANCE_PATH) if FileAccess.file_exists(CHANCE_PATH) else null
var gate: Script = load(GATE_PATH) if FileAccess.file_exists(GATE_PATH) else null

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr(MARKER + "_FAIL: ", label)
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
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			world.background_transactions_enabled = false
			world._clear_monsters()
			world.level = 90
			world.con_stat = 500
			world._invalidate_equipment_static()
			pack_ran = true
			chances()
			await openings()
			row_drops()
		world.queue_free()
		for i: int in 4: await process_frame
	print(MARKER, " ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "original boxes and box drops on actual Main")))
	quit(0 if failures.is_empty() else 1)

func bag_of(id: int) -> Dictionary: return STACK.profile(DROPS.definition_id(str(id)).get("native_record", {})).get("spec", {})

func pool_of(id: int) -> Dictionary: return chance.spec(bag_of(id)) if chance != null else bag_of(id)

func test_item(id: int) -> bool:
	var row: Dictionary = SOURCE.row("ItemClass", id)
	return row.get("TestItem") != false or not SOURCE.declared_exclusion("ItemClass", row).is_empty()

## {"item x amount": chance per 10,000,000} from the original rows.
func original_chances(id: int, class_id: int) -> Dictionary:
	var found: Dictionary = {}
	# A test card row stands for its card (approx_card) or the same card's item.
	var stands_for: Dictionary = {}
	for reward: Dictionary in bag_of(id).rewards:
		if reward.has("approx_card") or reward.has("approx_substituted_from"): stands_for[int(reward.source_entity_id)] = int(reward.item_class_id)
	for row: Dictionary in SOURCE.related("LuckyBagEntityView", "LuckyBagClassID", int(bag_of(id).lucky_bag_class_id)):
		if int(row.LuckyBagEntityTypeID) != 0 or int(row.Probability) <= 0: continue
		var classes: Array = SOURCE.related("LuckyBagEntityClassLimit", "LuckyBagEntityID", int(row.ID)).map(func(limit: Dictionary) -> int: return int(limit.ClassID))
		if not classes.is_empty() and class_id not in classes: continue
		var item: int = int(stands_for.get(int(row.ID), KEPT.get(int(row.ItemClassID), int(row.ItemClassID))))
		if test_item(item) and not stands_for.has(int(row.ID)): continue
		var key: String = "%d x%d b%d" % [item, int(row.ItemAmount), int(row.ItemBlessCodeID)]
		found[key] = int(found.get(key, 0)) + int(row.Probability)
	return found

func near(seen: int, count: int, share: float) -> bool: return absf(seen - count * share) <= 5.0 * sqrt(maxf(count * share * (1.0 - share), 0.0)) + 3.0

## The quantity opening's own roll.
func roll(id: int, count: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = id
	return BOXES.roll(pool_of(id), STACK.current_class(world), rng, 1, count)

func chances() -> void:
	var class_id: int = STACK.current_class(world)
	for id: int in PARTIAL + DIAMOND + LEFT_OUT:
		var original: Dictionary = original_chances(id, class_id)
		var total: int = original.values().reduce(func(sum: int, value: int) -> int: return sum + value, 0)
		check(total < WHOLE or id in [344691,355333,355343], "%d leaves a part unfilled: %d" % [id, total])
		var record: Dictionary = DROPS.definition_id(str(id)).native_record
		var shown: float = 0.0
		for row: Dictionary in WINDOW.bag_rows(record, class_id):
			if not row.given: shown += float(row.percent)
		check(WINDOW.bag_rows(record, class_id).is_empty() or not STACK.bag_refusal(world, pool_of(id)).is_empty() or is_equal_approx(shown, total * 100.0 / WHOLE), "%d window total %f of %d" % [id, shown, total])
		var count: int = ROLLS if id in PLAYED else FEWER_ROLLS
		var opened: Dictionary = roll(id, count)
		if not check(bool(opened.get("ok", false)), "%d rolls" % id): continue
		var seen: Dictionary = {}
		var random: int = 0
		for reward: Dictionary in opened.rewards:
			check(reward.has("approx_card") or not test_item(int(reward.item_class_id)), "%d gives test item %d" % [id, int(reward.item_class_id)])
			if int(reward.entity_type_id) == 1: continue
			var row: Dictionary = SOURCE.row("LuckyBagEntityView", int(reward.source_entity_id))
			var key: String = "%d x%d b%d" % [int(reward.item_class_id), int(row.ItemAmount), int(row.ItemBlessCodeID)]
			@warning_ignore("integer_division")
			var times: int = int(reward.amount) / int(row.ItemAmount)
			seen[key] = int(seen.get(key, 0)) + times
			random += times
		check(near(random, count, float(total) / WHOLE), "%d random reward in %d of %d openings, original %.5f%%" % [id, random, count, total * 100.0 / WHOLE])
		check(seen.keys().all(func(key: String) -> bool: return original.has(key)), "%d gives only its rows" % id)
		for key: String in original: check(near(int(seen.get(key, 0)), count, float(original[key]) / WHOLE), "%d %s: %d of %d, original %.5f%%" % [id, key, int(seen.get(key, 0)), count, original[key] * 100.0 / WHOLE])
		if id in PLAYED: evidence[str(id)] = {"original_percent":total * 100.0 / WHOLE, "rolled_percent":random * 100.0 / count, "rows":seen}
	# The odds of the tables: 90% for 올드 보스 주머니 with its 5% diamond, 50% to 80% for the BM boxes.
	for entry: Array in [[137633, 9000000], [133613, 5000000], [138603, 5000000], [169433, 8000000], [188734, 8000000], [193741, 6766522], [196108, 6766522], [199762, 6766522], [199812, 6766522], [203568, 6766522]]:
		var totals: Dictionary = pool_of(entry[0]).get("class_probability_totals", {})
		check(not totals.is_empty() and totals.values().all(func(value: Variant) -> bool: return int(value) == entry[1]), "%d gives a random reward in %d of 10,000,000: %s" % [entry[0], entry[1], totals])
	# A box whose rows fill the total keeps its projected pool, number for number.
	var full: Dictionary = bag_of(137633).duplicate()
	full.erase("approx_renormalized")
	check(chance == null or is_same(chance.spec(full), full), "a box with a full total keeps its projected pool")
	var text: String = chance.text(DROPS.definition_id("111254").native_record) if chance != null else ""
	check("드래곤의 다이아몬드 ×1 · 6.000000%" in text and "나머지 79.000000%" in text, "the item text lists the diamonds and the empty part: " + text)

## A held stack as the shared supplier gives it.
func hold(id: int, amount: int) -> String:
	return str(DROPS.definition_id(str(id)).native_record.name) if check(SUPPLY.commit(world, [{"item_class_id":id, "amount":amount, "bless_raw":1, "enchant":0}], {"kind":"twilight_test"}), "hold %d x%d" % [id, amount]) else ""

func held(name: String) -> int: return int(world.inventory.get(name, 0))

func name_of(id: int) -> String: return str(DROPS.definition_id(str(id)).native_record.name)

## The bag's quantity opening of `count` of a held stack.
func open_count(name: String, count: int) -> Dictionary:
	var uid: String = ""
	for id: String in world.item_instances:
		if world.item_instances[id].get("name") == name: uid = id
	var owned: Dictionary = STACK.proof(world, uid)
	var offer: Dictionary = BOXES.quote(world, uid, owned, STACK.profile(owned.record).spec)
	var result: Dictionary = BOXES.activate(world, name, uid, owned.record, {"box_quote":offer, "box_count":count})
	check(bool(result.get("handled", false)) and (result.get("ok", false) or result.get("silent", false)), "%s x%d opens: %s" % [name, count, result.get("reason", "")])
	for i: int in 600:
		if not world.has_meta(BOXES.PENDING): break
		await process_frame
	return result

## The count was chosen, then AUTO opened one or a drop joined the stack.
func openings_while_hunting() -> void:
	# The statistics after this keep their own draws.
	var state: int = world.rng.state
	for change: int in [-1, 2]:
		for count: int in [3, 40]:
			var box: String = hold(113032, 40 - held(name_of(113032)))
			var uid: String = ""
			for id: String in world.item_instances:
				if world.item_instances[id].get("name") == box: uid = id
			var owned: Dictionary = STACK.proof(world, uid)
			var offer: Dictionary = BOXES.quote(world, uid, owned, STACK.profile(owned.record).spec)
			if not check(int(offer.maximum) == 40, "40 boxes are offered: %s" % offer.maximum): return
			world.item_use_cooldowns.clear()
			if change < 0: world._use_quick_item(box)
			else: offer = offer.merged({"remaining":40 - change, "maximum":40 - change}, true)
			world.item_use_cooldowns.clear()
			var before: int = held(box)
			var asked: int = mini(count, int(offer.maximum))
			BOXES.activate(world, box, uid, owned.record, {"box_quote":offer, "box_count":asked})
			for i: int in 600:
				if not world.has_meta(BOXES.PENDING): break
				await process_frame
			check(before - held(box) == mini(asked, before), "%d of %d boxes open after the stack changed by %d: %d left" % [asked, before, change, held(box)])
	# Nothing of it is left for the counts below.
	var rest: String = name_of(113032)
	world.item_use_cooldowns.clear()
	if held(rest) > 0: await open_count(rest, held(rest))
	world.item_use_cooldowns.clear()
	var other: String = hold(113102, 2)
	var owned: Dictionary = {}
	for id: String in world.item_instances:
		if world.item_instances[id].get("name") == other: owned = STACK.proof(world, id).merged({"uid":id})
	var kept: int = held(other)
	var offer: Dictionary = BOXES.quote(world, owned.uid, owned, STACK.profile(owned.record).spec).merged({"receipt":{"other":1}}, true)
	check(not BOXES.activate(world, other, owned.uid, owned.record, {"box_quote":offer, "box_count":2}).get("ok", true) and held(other) == kept, "another stack than the one asked about stays closed")
	world.item_use_cooldowns.clear()
	await open_count(other, kept)
	world.rng.state = state

func openings() -> void:
	var book: String = name_of(112512)
	var books: int = held(book)
	# One box at a time, as a quick slot tap and AUTO use it.
	var box: String = hold(113032, 40)
	world.rng.seed = 11
	var singles: int = 0
	for i: int in 40:
		world.item_use_cooldowns.clear()
		world._use_quick_item(box)
		check(held(box) == 39 - i, "single opening %d consumes one: %d left" % [i + 1, held(box)])
	singles = held(book) - books
	check(singles < 12, "역사서 1장 from 40 single openings: %d" % singles)
	check(world.item_instances.values().all(func(row: Dictionary) -> bool: return row.get("name") != box), "the emptied stack is gone")
	# The same boxes with the same state, by quantity.
	box = hold(113032, 40)
	world.rng.seed = 11
	books = held(book)
	await open_count(box, 40)
	check(held(box) == 0 and held(book) - books == singles, "40 at once give the same as 40 single openings: %d, %d" % [held(book) - books, singles])
	# A state whose draw misses: the box is consumed and the line says so.
	box = hold(113102, 3)
	world.rng.seed = 5
	var one: Dictionary = await open_count(box, 1)
	check(one.get("ok", false) and one.get("saved", false) and one.get("consumed", 0) == 1 and one.get("rewards", [1]).is_empty() and held(box) == 2, "an empty opening consumes the box: %s" % one.get("reason", ""))
	check("아무것도 나오지 않았습니다" in str(one.get("message", "")), "and says so: %s" % one.get("message", ""))
	world.item_use_cooldowns.clear()
	var used: Dictionary = {}
	world._activate_inventory_input(box, true, used)
	check(held(box) == 1 and used.get("used", false) and held(name_of(112582)) == 0, "an AUTO slot opens one box: %s" % used)
	await openings_while_hunting()
	# A balance from an earlier save has no receipt yet; it follows the same rule.
	box = name_of(113042)
	world.inventory[box] = 3
	world.mark_ownership_changed()
	world.rng.seed = 5
	for i: int in 3:
		world.item_use_cooldowns.clear()
		world._use_quick_item(box)
	check(held(box) == 0 and held(name_of(112522)) == 0, "three boxes of an earlier save: %d left, %d 역사서 2장" % [held(box), held(name_of(112522))])
	box = hold(113032, 6000)
	world.rng.seed = 23
	books = held(book)
	await open_count(box, 6000)
	check(held(box) == 0 and near(held(book) - books, 6000, 0.0222222), "6000 at once: %d 역사서 1장" % (held(book) - books))
	# 월드 보스 상자: coins 10%, diamonds 11%, the rest nothing.
	var coin: int = held("명예 코인")
	var gem: String = name_of(549)
	var gems: int = held(gem)
	box = hold(111254, 6000)
	world.rng.seed = 29
	await open_count(box, 6000)
	coin = held("명예 코인") - coin
	gems = held(gem) - gems
	evidence["111254 x6000"] = {"명예 코인":coin, gem:gems}
	check(held(box) == 0 and absf(coin - 6000 * 40.0) < 6000 * 40.0 * 0.25, "월드 보스 상자 명예 코인 per box 40: %d of 6000" % coin)
	check(absf(gems - 6000 * 0.18) < 6000 * 0.18 * 0.25, "월드 보스 상자 다이아몬드 per box 0.18: %d of 6000" % gems)

func candidates(identity: Dictionary) -> Dictionary:
	return gate.candidates_for_roll(identity, world.loot_catalog) if gate != null else DROPS.candidates_for_roll(identity, world.loot_catalog)

func identity_of(npc: Dictionary) -> Dictionary:
	return {"kind":DROPS.KIND, "source_input_identity":SOURCE.identity(), "current_source_admitted":true, "source_npc_id":int(npc.ID), "source_sprite_id":npc.Sprite, "source_desc_id":npc.DescId, "source_name":npc.Name, "source_clock_offset_minutes":540}

func row_drops() -> void:
	for id: int in ROW_DROPS:
		var identity: Dictionary = {}
		var groups: Dictionary = {}
		var tried: int = 0
		for row: Dictionary in SOURCE.related("NpcItemDropView", "ItemClassID", id):
			if int(row.RequiredQuestID) != 0: continue
			var npc: Dictionary = SOURCE.row("NpcClass", int(row.NpcClassID))
			identity = identity_of(npc)
			groups = candidates(identity)
			tried += 1
			if groups.has(str(id)) or tried == 8: break
		var npc_id: int = int(identity.get("source_npc_id", 0))
		if not check(int(groups.get(str(id), {}).get("item", {}).get("source_item_class_id", 0)) == id, "%d drops from NPC %d (%d tried)" % [id, npc_id, tried]): continue
		check(is_same(candidates(identity), groups), "%d: the next kill reuses the candidates" % npc_id)
		check(groups.values().all(func(group: Dictionary) -> bool: return not test_item(int(group.item_class_id))), "NPC %d drops no excluded item" % npc_id)
		if id == 754:
			kills(identity, id)
			continue
		var spec: Dictionary = pool_of(id)
		check(STACK.bag_refusal(world, spec).is_empty(), "%d opens" % id)
		# A test card row is given as a usable item of the same card or the card itself.
		for reward: Dictionary in spec.rewards: check(reward.has("approx_card") or not test_item(int(reward.item_class_id)), "%d holds excluded reward %d" % [id, int(reward.item_class_id)])
	# A retired "(이벤트)" box with a test reward takes no place in the draw.
	for id: int in RETIRED_BOXES:
		for row: Dictionary in SOURCE.related("NpcItemDropView", "ItemClassID", id):
			var npc: Dictionary = SOURCE.row("NpcClass", int(row.NpcClassID))
			check(not candidates(identity_of(npc)).has(str(id)), "retired box %d takes no slot of NPC %d" % [id, int(npc.ID)])
	var book: Dictionary = GACHA.table(int(GACHA.spec(754).gacha_id), STACK.current_class(world))
	check(book.ok and book.entries.all(func(entry: Dictionary) -> bool: return not test_item(int(entry.row.ItemClassID)) and DUMMY.item_evidence(SOURCE.row("ItemClass", int(entry.row.ItemClassID))).is_empty()), "희귀 제작 비법서 never makes an excluded item")
	if not check(gate != null, "reward row reader"): return
	# Still kept out: an item that is itself excluded, and any other condition.
	var own: Dictionary = {"reason":"unsupported_source_item_condition", "evidence":[{"path":"item_data", "reason":"source_child_declared_exclusion"}]}
	check(is_same(gate.admission(own), own), "an excluded item stays out")
	var region: Dictionary = {"reason":"unsupported_source_item_condition", "evidence":[{"path":"item_data.typed_references[0].bag.entities[5]", "reason":"source_child_declared_exclusion"}, {"field":"ServiceRegionCode", "reason":"source_service_region_context_not_represented_by_exact_host_DTO"}]}
	check(gate.admission(region).evidence.size() == 1, "another condition stays")

## Boss kills until the book falls: the same grade roll as its other 희귀 gear.
func kills(identity: Dictionary, id: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var none: Array[String] = []
	var fell: int = 0
	var count: int = 0
	while fell == 0 and count < 60000:
		count += 1
		for entry: Dictionary in LOOT.roll_detailed(none, true, world.loot_catalog, rng, "", identity): fell += int(int(entry.get("item_record", {}).get("source_item_class_id", 0)) == id)
	evidence["754 falls after boss kills"] = count
	check(fell > 0, "희귀 제작 비법서 falls in %d boss kills" % count)
