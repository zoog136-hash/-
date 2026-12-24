extends "res://tests/original_proc_main_base.gd"
## 미스터리 카드 on the original 523 rows, actual Main: one use is one fusion of
## the item's grade (BuffCardRuleMergeView.MysterySuccessProbability), a failure
## gives a card of that grade, and both come out of the fusion's own cards.
const MYSTERY = preload("res://scripts/cards/mystery_card523.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
## item -> [category, deck, grade ID, chance per 1,000,000, success grade, own grade]
const ITEMS: Dictionary = {
	126363:["변신", 1, 3, 10000, "영웅", "희귀"], 123461:["변신", 1, 4, 10000, "전설", "영웅"], 123471:["변신", 1, 5, 20000, "신화", "전설"],
	126414:["마법인형", 2, 3, 10000, "영웅", "희귀"], 126244:["마법인형", 2, 4, 10000, "전설", "영웅"], 126254:["마법인형", 2, 5, 20000, "신화", "전설"],
	244698:["성물", 98, 3, 10000, "영웅", "희귀"]}
## Held and used through the bag.
const USED := [123461, 126244]

func job() -> String: return "기사"
func marker() -> String: return "RULES523_MYSTERY"

func cases() -> void:
	odds()
	draws()
	for id: int in USED: await uses(id)

func odds() -> void:
	for id: int in ITEMS:
		var want: Array = ITEMS[id]
		var rule: Dictionary = STACK.mystery_card_rule(D.definition_id(str(id)).get("native_record", {}))
		check(rule.get("card_kind") == want[0] and rule.get("deck_id") == want[1] and rule.get("grade_id") == want[2], "#%d deck and grade: %s" % [id, rule])
		check(MYSTERY.odds(want[1], want[2]) == {"chance":want[3], "success":want[4], "failure":want[5]}, "#%d original chance: %s" % [id, MYSTERY.odds(want[1], want[2])])
	check(MYSTERY.odds(1, 999).is_empty(), "no row, no draw")
	# What the bag says is what a use rolls.
	for id: int in ITEMS:
		var record: Dictionary = D.definition_id(str(id)).native_record
		var shown: String = MYSTERY.described(D.item_details(record), record)
		check(shown.ends_with("%s 카드 획득 확률 %d%% · 실패 시 %s 카드 1종 획득" % [ITEMS[id][4], int(ITEMS[id][3]) / 10000, ITEMS[id][5]]) and not "미지원" in shown and not "미적용" in shown, "#%d item text: %s" % [id, shown])
	check(MYSTERY.described("다른 설명", D.definition_id("236").native_record) == "다른 설명", "another item keeps its text")

func draws() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 523
	for id: int in ITEMS:
		var want: Array = ITEMS[id]
		var chances: Dictionary = MYSTERY.odds(want[1], want[2])
		var allowed: Dictionary = {}
		var pools: Dictionary = {}
		for grade: String in [want[4], want[5]]:
			var listed: Array = MYSTERY.pool(world, want[0], grade)
			var fusion: Array = world.card_draw_fusion.fusion_pool(want[0], grade)
			check(listed == fusion and not listed.is_empty(), "%s %s: the fusion's %d cards, not %d" % [want[0], grade, fusion.size(), listed.size()])
			allowed[grade] = {}
			pools[grade] = listed
			for entry: Dictionary in listed:
				check(SOURCE.row("BuffCardSourceView", int(entry.record.source_card_id)).get("IsMergeOut") == true, "%s comes out of a fusion" % entry.record.name)
				allowed[grade][entry.id] = true
		var wins: int = 0
		var wrong: int = 0
		for attempt: int in 6000:
			var drawn: Dictionary = MYSTERY.draw(pools[want[4]], pools[want[5]], chances, rng)
			wins += int(drawn.won)
			if not allowed[want[4] if drawn.get("won", false) else want[5]].has(drawn.get("entry", {}).get("id", "")): wrong += 1
		var share: float = want[3] / 1000000.0
		check(absf(wins - 6000.0 * share) <= 5.0 * sqrt(6000.0 * share) and wrong == 0, "#%d: %d successes of 6000, %d wrong cards" % [id, wins, wrong])
		var sure: Dictionary = chances.duplicate()
		sure.chance = MYSTERY.WHOLE
		var best: Dictionary = MYSTERY.draw(pools[want[4]], pools[want[5]], sure, rng)
		check(best.get("won", false) and best.grade == want[4] and allowed[want[4]].has(best.entry.id), "#%d success gives %s: %s" % [id, want[4], best.get("grade")])

func seed_for(id: int, won: bool) -> int:
	var want: Array = ITEMS[id]
	for candidate: int in 4000:
		var rng := RandomNumberGenerator.new()
		rng.seed = candidate
		if (rng.randi_range(0, MYSTERY.WHOLE - 1) < int(want[3])) == won: return candidate
	return -1

func copies(category: String) -> Dictionary:
	var result: Dictionary = {}
	for identity: String in world.card_draw_fusion.known_ids[category]:
		result[identity] = int(world.card_draw_fusion.owned[category].get(identity, false)) + int(world.card_draw_fusion.spare[category].get(identity, 0))
	return result

func uses(id: int) -> void:
	var want: Array = ITEMS[id]
	var given: bool = INV.commit(world, [{"item_class_id":id, "amount":4, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	var name: String = str(D.definition_id(str(id)).native_record.name)
	check(int(world.inventory.get(name, 0)) == 4 and given, "#%d held" % id)
	world.hud.refresh_inventory(world.inventory)
	world.hud.lineage_inventory_ui._refresh_detail(name)
	check("%s 카드 획득 확률 1%% · 실패 시 %s 카드 1종 획득" % [want[4], want[5]] in world.hud.lineage_inventory_ui.detail_text.get_parsed_text() and not "소비하지 않음" in world.hud.lineage_inventory_ui.detail_text.get_parsed_text(), "#%d the bag shows the chance: %s" % [id, world.hud.lineage_inventory_ui.detail_text.get_parsed_text().right(160)])
	for won: bool in [false, true]:
		world.item_use_cooldowns.clear()
		world.hud.set("card_reveal_stage", null)
		var before: Dictionary = copies(want[0])
		var left: int = int(world.inventory[name])
		world.rng.seed = seed_for(id, won)
		world._on_inventory_item_activated(name)
		for i: int in 3: await process_frame
		var gained: Array = []
		var after: Dictionary = copies(want[0])
		for identity: String in after: if after[identity] > before[identity]: gained.append([identity, after[identity] - before[identity]])
		var grade: String = str(world.card_draw_fusion.known_ids[want[0]].get(gained[0][0] if not gained.is_empty() else "", ""))
		check(int(world.inventory.get(name, 0)) == left - 1 and gained.size() == 1 and gained[0][1] == 1 and grade == (want[4] if won else want[5]), "#%d %s: one card of %s, got %s (%s)" % [id, "성공" if won else "실패", want[4] if won else want[5], grade, world.hud.message_label.text])
	# A refused save keeps the card item and the collection.
	var kept: Dictionary = copies(want[0])
	var held: int = int(world.inventory[name])
	world.item_use_cooldowns.clear()
	world.hud.set("card_reveal_stage", null)
	STACK.busy = true
	world._on_inventory_item_activated(name)
	STACK.busy = false
	check(int(world.inventory[name]) == held and copies(want[0]) == kept, "#%d: a refused use changes nothing" % id)
	# Another item is not taken by this owner.
	check(MYSTERY.try_use(world, "체력 회복제").is_empty(), "other items stay with the shared owner")
