extends SceneTree
const ITEM_FIXTURE = preload("res://tests/support/original_item_fixture.gd")
## The full HUD publish computes the character sheet inside one stat-read
## scope (_stat_memo_begin/_end). The scope now also reuses the worn
## 변신/인형/성물 resolution and the catalog/equipment damage, accuracy,
## critical, passive-skill and enhancement-slot sums, which the sheet read
## repeatedly (523 pack PC: update_hud 12.6 -> ~10 ms).
## Every shown value must be exactly the original per-call computation: this
## test equips gear, 변신/인형/성물 cards and item/skill buffs step by step and
## compares, after each step, the sheet computed outside any scope (every
## function on its original uncached body) with the memoized one, and the
## published character_state with the uncached sheet.
##   godot --headless --path <repo> --script res://tests/hud_stat_memo_equivalence_test.gd
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const ITEM_OPTIONS = preload("res://scripts/item_options.gd")
var checks: int = 0
var steps: int = 0
var failures: Array[String] = []
## Sum families whose kinds took different values in some step.
var distinct: Dictionary = {}
## True once a card gave any non-zero catalog damage/accuracy value.
var catalog_values_seen: bool = false
## Which gear and critical values the run used (pack-run evidence).
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
		printerr("HUD_STAT_MEMO_EQUIVALENCE_FAIL: ", label)
	return condition

func _initialize() -> void: call_deferred("_run")

## Every value the sheet and the vitals bar show.
func _sheet(world: Node) -> Dictionary:
	var sheet: Dictionary = world._character_stats_snapshot()
	sheet["max_hp"] = world._effective_max_hp()
	sheet["max_mp"] = world._effective_max_mp()
	sheet["attack"] = world._effective_attack()
	sheet["defense"] = world._effective_defense()
	sheet["death"] = world._effective_attribute("DTH")
	sheet["spell_power"] = world._spell_power_stat()
	for kind: String in ["melee", "ranged", "magic"]:
		sheet["catalog_damage_" + kind] = world._catalog_damage_bonus(kind)
		sheet["catalog_accuracy_" + kind] = world._catalog_accuracy_bonus(kind)
		sheet["catalog_critical_" + kind] = world._catalog_critical_bonus(kind)
		sheet["equipment_accuracy_" + kind] = world._equipment_accuracy_bonus(kind)
		sheet["equipment_damage_" + kind] = world._equipment_additional_damage(kind)
		# An original card's critical option (MeleeCritical/RangeCritical/
		# MagicCritical -> meleeCrit/rangedCrit/magicCrit, active_card_options523)
		# is counted through the worn records here; _catalog_critical_bonus skips
		# it so it is not counted twice.
		sheet["critical_rate_" + kind] = world._player_critical_rate(kind)
	return sheet

func _compare(world: Node, label: String) -> void:
	steps += 1
	world._invalidate_equipment_static()
	check(world._stat_memo_depth == 0, "%s: no stat scope is open" % label)
	var plain: String = JSON.stringify(_sheet(world), "", true)
	world._invalidate_equipment_static()
	world._stat_memo_begin()
	var memo: String = JSON.stringify(_sheet(world), "", true)
	world._stat_memo_end()
	var sheet: Dictionary = JSON.parse_string(plain)
	for kind_pair: Array in [["melee", "ranged"], ["ranged", "magic"]]:
		for family: String in ["catalog_damage_", "catalog_accuracy_", "catalog_critical_", "equipment_accuracy_", "equipment_damage_", "critical_rate_"]:
			if sheet.get(family + kind_pair[0]) != sheet.get(family + kind_pair[1]): distinct[family] = true
	for kind: String in ["melee", "ranged", "magic"]:
		if int(sheet.get("catalog_damage_" + kind, 0)) != 0 or int(sheet.get("catalog_accuracy_" + kind, 0)) != 0: catalog_values_seen = true
	check(plain == memo, "%s: memoized sheet equals the uncached sheet\n%s\n%s" % [label, plain, memo])
	world._update_hud()
	var shown: Dictionary = world.hud.character_state
	var uncached: Dictionary = world._character_stats_snapshot()
	for key: String in uncached:
		if not check(JSON.stringify(shown.get(key)) == JSON.stringify(uncached[key]), "%s: published %s equals the uncached value" % [label, key]): break
	check(int(shown.max_hp) == world._effective_max_hp() and int(shown.max_mp) == world._effective_max_mp(), "%s: published max HP/MP equal the uncached values" % label)

func _run() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for i: int in 3: await process_frame
	if not check(QA.enter_game(world), "the class confirmation enters the game"):
		_finish(world)
		return
	world.set_process(false)
	# The reference below reads every part on its own, as before.
	world.single_read_scope = false
	world.save_timer = -100000
	_compare(world, "start")
	# Wear one item per slot from the catalog. Like the cards below, prefer a
	# wearable whose melee/ranged/magic additional damage differs, so a memo
	# entry shared between kinds would show; else the first wearable of the
	# slot. (Before 2026-12-09 this read game_db_v17's local gear, which
	# carried per-kind damage; the gear is now the original 523 items.)
	# No original pack (CI): the test fixture's gear
	# (tests/support/original_item_fixture.gd).
	ITEM_FIXTURE.install(world, ["sword", "helmet", "armor", "ring", "necklace", "belt", "earring"])
	var first_by_slot: Dictionary = {}
	var kind_by_slot: Dictionary = {}
	for record: Variant in world.catalog_db.get("아이템", []):
		if not record is Dictionary or str(record.get("name", "")).is_empty(): continue
		var slot: String = str(world._equipment_slot_base(record))
		if slot.is_empty(): continue
		if not first_by_slot.has(slot): first_by_slot[slot] = record
		if kind_by_slot.has(slot): continue
		var damage: Array = ["melee", "ranged", "magic"].map(func(kind: String) -> int: return ITEM_OPTIONS.additional_damage(record, kind))
		if damage[0] != damage[1] or damage[1] != damage[2]: kind_by_slot[slot] = record
	var worn_slots: Dictionary = {}
	var worn_gear: Array = []
	var slots: Array = kind_by_slot.keys()
	for slot: Variant in first_by_slot:
		if not slots.has(slot): slots.append(slot)
	for slot: String in slots:
		if worn_slots.size() >= 8: break
		var record: Dictionary = kind_by_slot.get(slot, first_by_slot[slot])
		worn_slots[slot] = true
		worn_gear.append([slot, str(record.name), kind_by_slot.has(slot)])
		world.inventory[str(record.name)] = int(world.inventory.get(str(record.name), 0)) + 1
		world._sync_item_instances()
		var reference: String = str(record.name)
		for id: Variant in world.item_instances:
			var entry: Variant = world.item_instances[id]
			if entry is Dictionary and str(entry.get("name", "")) == reference and not world._is_instance_equipped(str(id)):
				reference += "@@@" + str(id)
				break
		world._equip_reference_in_slot(reference, slot)
		_compare(world, "wear %s (%s)" % [str(record.name), slot])
	evidence["worn_gear"] = worn_gear
	evidence["critical_after_gear"] = ["melee", "ranged", "magic"].map(func(kind: String) -> int: return world._player_critical_rate(kind))
	# 변신, 마법인형 and 성물 cards (the catalog stat records).
	# Prefer a card whose melee/ranged/magic values differ, so a memo entry
	# shared between kinds would show.
	for category: String in ["변신", "마법인형", "성물"]:
		var rows: Variant = world.catalog_db.get(category, [])
		if not rows is Array: continue
		var fallback: Variant = null
		var chosen: Variant = null
		for row: Variant in rows:
			if not row is Dictionary: continue
			world.card_draw_fusion.owned.get(category, {})[world.CARD_DRAW_FUSION.card_id(row)] = true
			world.equipped_catalog[category] = row
			world._invalidate_equipment_static()
			var damage: Array = []
			var other: Array = []
			for kind: String in ["melee", "ranged", "magic"]:
				damage.append(world._catalog_damage_bonus(kind))
				other.append([world._catalog_accuracy_bonus(kind), world._catalog_critical_bonus(kind)])
			if damage[0] != damage[1] or damage[1] != damage[2]:
				chosen = row
				break
			if fallback == null and (other[0] != other[1] or other[1] != other[2]): fallback = row
		if chosen == null: chosen = fallback
		if chosen != null: world.equipped_catalog[category] = chosen
		_compare(world, "card %s" % category)
	# An original card with a per-kind critical option: the shown critical rate
	# of that kind rises by exactly the option, the others do not, memoized or
	# not (2026-12-10: the card's critical lives in the worn-record sum, not in
	# _catalog_critical_bonus).
	var critical_card: Array = []
	for category: String in ["변신", "마법인형", "성물"]:
		var rows: Variant = world.catalog_db.get(category, [])
		if not rows is Array or not critical_card.is_empty(): continue
		for row: Variant in rows:
			if not row is Dictionary: continue
			var fields: Array = [int((row as Dictionary).get("meleeCrit", 0)), int((row as Dictionary).get("rangedCrit", 0)), int((row as Dictionary).get("magicCrit", 0))]
			if fields.max() > 0 and (fields[0] != fields[1] or fields[1] != fields[2]):
				critical_card = [category, row, fields]
				break
	if not critical_card.is_empty():
		var category: String = critical_card[0]
		var kept: Variant = world.equipped_catalog.get(category, {})
		world.equipped_catalog.erase(category)
		world._invalidate_equipment_static()
		var before: Array = ["melee", "ranged", "magic"].map(func(kind: String) -> int: return world._player_critical_rate(kind))
		evidence["critical_card"] = [str(critical_card[1].get("name", "")), critical_card[2], before]
		world.card_draw_fusion.owned.get(category, {})[world.CARD_DRAW_FUSION.card_id(critical_card[1])] = true
		world.equipped_catalog[category] = critical_card[1]
		world._invalidate_equipment_static()
		var after: Array = ["melee", "ranged", "magic"].map(func(kind: String) -> int: return world._player_critical_rate(kind))
		var expected: Array = []
		for i: int in 3: expected.append(mini(before[i] + int(critical_card[2][i]), 50))
		check(after == expected, "original card %s raises the critical rate by its per-kind option %s: %s -> %s" % [str(critical_card[1].get("name", "")), str(critical_card[2]), str(before), str(after)])
		_compare(world, "card with a per-kind critical option")
		world.equipped_catalog[category] = kept
		world._invalidate_equipment_static()
	elif not world.BASE508.cards().is_empty():
		check(false, "the original cards include one with a per-kind critical option")
	# A name-only legacy (Inven) card record carries per-kind values in its
	# description. Cards are original BuffCard records only (2026-12-09): such
	# a record grants nothing, memoized or not. (With the 523 pack the loop
	# above equips real original cards, whose per-kind values are compared.)
	world.equipped_catalog["마법인형"] = {"name": "메모 동등성 시험 인형",
		"desc": "근거리 대미지 +3 · 원거리 대미지 +5 · 마법 대미지 +7 · 근거리 명중 +2 · 원거리 명중 +4 · 마법 명중 +6 · 근거리 치명타 +1 · 원거리 치명타 +2 · 마법 치명타 +3"}
	world._invalidate_equipment_static()
	check(world._verified_catalog_record("마법인형", world.equipped_catalog["마법인형"]).is_empty(), "a legacy non-original card record resolves to nothing")
	_compare(world, "legacy card record grants nothing")
	# Timed item buffs and skill buffs feed the damage, accuracy and speeds.
	world.active_item_buffs["memo equivalence buff"] = {"remaining": 600.0, "duration": 600.0, "melee_damage": 3, "ranged_damage": 2, "sp": 1,
		"melee_accuracy": 4, "magic_accuracy": 2, "def": 2, "hp_flat": 50, "move_speed": 12.5, "attack_speed": 10}
	_compare(world, "item buff")
	world.active_skill_buffs["memo equivalence skill"] = {"remaining": 600.0, "atk": 5, "def": 3, "strFlat": 2, "dexFlat": 2, "intFlat": 1, "hp": 30, "ranged_bonus": 2}
	_compare(world, "skill buff")
	world.level = mini(world.level + 20, 90)
	_compare(world, "level")
	# Remove the gear again, one slot at a time.
	for slot: String in worn_slots:
		var worn: Variant = world.equipped_items.get(slot, {})
		if worn is Dictionary and not (worn as Dictionary).is_empty():
			world._unequip_item_reference(str(worn.get("name", "")) + "@@@" + str(worn.get("instance_id", "")))
			_compare(world, "take off %s" % slot)
	world.active_item_buffs.erase("memo equivalence buff")
	world.active_skill_buffs.erase("memo equivalence skill")
	_compare(world, "buffs expired")
	# Gear damage differs per kind in every catalog and the test card above
	# differs in every catalog family. Equipment accuracy depends on the
	# class's wearable gear and is reported, not required.
	# With original cards only, a card's critical option is counted in the
	# critical rate (critical_rate_), not in _catalog_critical_bonus, which is
	# still compared memo vs plain above in every step.
	var families: Array[String] = ["equipment_damage_", "catalog_damage_", "catalog_accuracy_", "critical_rate_"]
	# Card (catalog_*) values come only from original BuffCard records now; the
	# synthetic legacy card no longer grants them. Without the 523 pack there
	# is no original card, so only the equipment family is required here.
	if world.BASE508.cards().is_empty():
		families = ["equipment_damage_"]
		print("VALIDATION_SCOPE no original card input: per-kind card (catalog_*) memo values need the 523 pack")
	# Worn gear gets its stat fields only from an original 523 record (or the
	# deleted Inven catalog, 2026-12-09); the test fixture's gear still drives
	# the wear/take-off steps above, but carries no per-kind damage.
	if not PRESENCE.definitions():
		families.erase("equipment_damage_")
		print("VALIDATION_SCOPE no original 523 definitions: per-kind equipment damage memo values need the 523 pack's gear")
	for family: String in families:
		check(distinct.has(family), "some step shows different %s values per attack kind (%s)" % [family, str(distinct.keys())])
	check(steps >= 6, "the comparison covered gear, cards and buffs (%d steps)" % steps)
	_finish(world)

func _finish(world: Node) -> void:
	print("HUD_STAT_MEMO_EQUIVALENCE_RESULT ", JSON.stringify({"checks": checks, "steps": steps, "distinct": distinct.keys(), "catalog_values_seen": catalog_values_seen, "evidence": evidence, "failures": failures}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
