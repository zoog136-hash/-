extends SceneTree

# Regression: +N 장신구 강화 must reach the item tooltip, the character stat
# sheet and combat stats for every enchantable catalog accessory, and the
# accessory scrolls (장신구 / 오림의 장신구 마법 주문서) must really raise the level.
const ENCHANT = preload("res://scripts/original_enhancement.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const DEFINITIONS = preload("res://scripts/resources/current523_definition_rows.gd")
const ITEM_OPTIONS = preload("res://scripts/item_options.gd")
const PATCH523_EQUIPMENT_COMBAT = preload("res://scripts/crafting/patch523_equipment_combat.gd")
## Runtime owners of original enchant InvokeOption rows read from the
## definition rows (not baked into patch523_invoke_options).
const ENCHANT_ATTACK_SPELL523 = preload("res://scripts/crafting/enchant_attack_spell523.gd")
const ENCHANT_AURA523 = preload("res://scripts/crafting/enchant_aura523.gd")
const DEBUFF_TIME_DECREASE523 = preload("res://scripts/crafting/debuff_time_decrease523.gd")
const LEVELS: Array[int] = [1, 3, 5, 8]

var world: Node
var checks: int = 0
var failures: Array[String] = []
var refused_by_source: Dictionary = {}
## Per-path breakdowns printed for the first exact-delta mismatches (pack run
## evidence: which path adds what; no check depends on them).
var breakdowns: int = 0
## Worn ranks whose item has no original ItemEnchantBonus row at that rank.
var no_rows_ranks: int = 0
## Worn ranks with an original damage-reduction ignore that were checked.
var ignore_checked: int = 0
## Original InvokeOption rows not registered yet (tools/check_no_legacy_resources
## pins the count; the list may only shrink) and the entries the run met.
const UNSUPPORTED_INVOKES := "res://data/equipment/original_invoke_unsupported523.json"
var unsupported_invokes: Dictionary = {}
var listed_seen: Dictionary = {}
## The last rank's expected sheet increments and the +0 sheet (keys).
var last_expected: Dictionary = {}
var base_sheet_keys: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures.append(message)
		printerr("ACCESSORY_ENCHANT_STATS_FAIL ", message)
	return ok

## Weapons/armour: original ItemEnchantBonus rows are the only source. The
## plaync rank formula was removed (user decision 2026-12-10): a piece without
## any row gets nothing from every rank.
func weapon_armor_enchant_basis() -> void:
	var drops: Script = preload("res://scripts/loot/patch523_monster_drops.gd")
	var counts: Dictionary = {"weapon":[0,0], "armor":[0,0]}
	var samples: Dictionary = {"weapon":[], "armor":[]}
	var seen: Dictionary = {}
	for record: Dictionary in world.catalog_db.get("아이템", []):
		if not record.get("source_m_native_item", false): continue
		var kind: String = str(world._enhancement_kind_for_record(record))
		if kind not in ["weapon", "armor"]: continue
		var id: String = str(int(record.get("source_item_class_id", -1)))
		if seen.has(id): continue
		seen[id] = true
		var rows: bool = drops.native_has_enchant_rows(record)
		counts[kind][0 if rows else 1] += 1
		# A compiled rules table (enhancement_options) takes precedence; the
		# row/formula choice applies to the records without one.
		var compiled: Variant = record.get("enhancement_options", {})
		if compiled is Dictionary and not (compiled as Dictionary).is_empty(): continue
		var at5: Dictionary = ENCHANT.stats(kind, 5, record)
		if rows:
			check(at5 == drops.native_enchant_stats(record, 5), "%s with original enchant rows takes only those rows at +5" % str(record.get("name", "")))
		else:
			var gained: bool = false
			for rank: int in range(1, 22):
				if not ENCHANT.stat_values(kind, rank, record).is_empty(): gained = true; break
			check(not gained, "%s without original enchant rows gets nothing from any rank" % str(record.get("name", "")))
			if samples[kind].size() < 10: samples[kind].append(str(record.get("name", "")))
	print("ENCHANT_BASIS weapon with_rows=%d without_rows=%d · armor with_rows=%d without_rows=%d" % [counts.weapon[0], counts.weapon[1], counts.armor[0], counts.armor[1]])
	print("ENCHANT_BASIS_NO_ROWS ", JSON.stringify(samples))

func _run() -> void:
	# Pure table checks (no world).
	check(ENCHANT.stats("accessory", 5, {"name":"검증용 목걸이", "slot":"necklace"}).is_empty(), "non-catalog record still gets no fabricated bonus")
	# The Inven catalog accessory approximation (accessory_fallback: Snapper
	# tables, generic ring/necklace/earring/belt rows) was removed with
	# catalog_v19 (original 523 only, 2026-12-09): an Inven-shaped record gets
	# no fabricated bonus at any rank.
	check(ENCHANT.stats("accessory", 8, {"name":"스냅퍼의 지혜 반지", "slot":"ring", "source":"inven", "sourceId":"1"}).is_empty(), "no Inven Snapper approximation")
	check(ENCHANT.stats("accessory", 5, {"name":"x", "slot":"ring", "source":"inven", "sourceId":"1"}).is_empty(), "no generic Inven ring approximation")
	check(ENCHANT.stats("accessory", 0, {"name":"x", "slot":"belt", "source":"inven", "sourceId":"1"}).is_empty(), "+0 adds nothing")
	check(ENCHANT.stats("armor", 5, {"name":"마법 망토", "slot":"cloak"}).is_empty(), "no armor name-label or rank-formula bonus")
	check(ENCHANT.stats("weapon", 9, {"name":"장검", "slot":"weapon"}).is_empty() and ENCHANT.stats("weapon", 12).is_empty(), "no plaync weapon rank formula")
	# The plaync 룸티스 guidebook table and the Inven 도펠겡어 table were removed
	# (original 523 only, 2026-12-10): a record by those names gets nothing
	# unless its original ItemEnchantBonus rows say so (pack part below).
	check(ENCHANT.stats("accessory", 3, {"name":"룸티스의 붉은빛 귀걸이", "slot":"earring"}).is_empty(), "no plaync Roomtis table")
	check(ENCHANT.stats("accessory", 8, {"name":"룸티스의 보랏빛 귀걸이", "slot":"earring"}).is_empty(), "no plaync Roomtis table at +8")
	check(ENCHANT.stats("accessory", 5, {"name":"도펠겡어 보스의 오른쪽 반지", "slot":"ring"}).is_empty(), "no Inven Doppel ring table")
	var native: Dictionary = {"name":"x", "slot":"ring", "source":"lineagem_patch523", "source_m_native_item":true}
	check(not ENCHANT.stats("accessory", 5, native).has("sp"), "source-native records never get the catalog fallback")

	# The world part equips every catalog accessory. The Inven catalog it used
	# (catalog_v19, whose records the "inven" enchant fallback served) is
	# deleted (original 523 only, 2026-12-09); the accessories now are the
	# original 523 items, whose enchant tables come from the installed pack.
	var pack: bool = PRESENCE.definitions()
	if not pack:
		print("VALIDATION_SCOPE no original 523 definitions: catalog accessory enchant and accessory scroll checks need the 523 pack (its original accessories and ItemEnchantBonus tables)")
		print("ACCESSORY_ENCHANT_STATS_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures.slice(0, 20), "failure_count":failures.size()}, false, "every original accessory equipped at +1..+8 and the accessory scrolls on actual Main")))
		quit(0 if failures.is_empty() else 1)
		return
	world = (load("res://Main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world.set_process(false)
	world.level = 99
	world.set("equipped_items", {})
	world.set("item_instances", {})
	world.set("enhancement_levels", {})
	world.set("inventory", {})
	world.call("_normalize_equipment_slots")
	unsupported_invokes = load_unsupported_invokes()
	await exercise_all_accessories()
	# Every listed row belongs to an original item rank the run exercised.
	for key: String in unsupported_invokes:
		check(listed_seen.has(key), "unsupported InvokeOption entry %s (%s) was met by the run" % [key, str(unsupported_invokes[key].get("item", ""))])
	print("ACCESSORY_ENCHANT_INVOKE_UNSUPPORTED ", unsupported_invokes.size(), " listed · ", listed_seen.size(), " met")
	weapon_armor_enchant_basis()
	await exercise_scrolls()
	world.queue_free()
	await process_frame
	print("ACCESSORY_ENCHANT_STATS_RESULT ", JSON.stringify({"checks":checks, "failures":failures.slice(0, 20), "failure_count":failures.size()}))
	quit(0 if failures.is_empty() else 1)

func sheet() -> Dictionary:
	world._invalidate_equipment_static()
	world._refresh_equipment_effects()
	var snap: Dictionary = world._character_stats_snapshot()
	return {"hp":world._effective_max_hp(), "mp":world._effective_max_mp(), "defense":-int(snap.ac),
		"reduction":int(snap.damage_reduction), "mr":int(snap.mr), "sp":world._spell_power_stat(),
		"melee_damage":int(snap.melee_damage), "ranged_damage":int(snap.ranged_damage),
		"melee_accuracy":int(snap.melee_accuracy), "ranged_accuracy":int(snap.ranged_accuracy),
		"magic_accuracy":int(snap.magic_accuracy), "stun_resistance":int(snap.stun_resistance),
		"mp_recovery":int(world.equipment_effects.mp_tick_amount),
		"xp_pct":int(round(world._experience_multiplier() * 100.0)),
		"potion_heal_flat":int(world._source_hp_potion_parameters(100).heal_amount),
		"potion_heal_pct":int(world._source_hp_potion_parameters(100).heal_amount), "capacity":int(world._carrying_capacity())}

## Where a worn accessory's enchant value enters the sheet, path by path.
func breakdown(slot: String, level_value: int, key: String, delta: int, expected: Dictionary) -> Dictionary:
	var worn: Dictionary = world.equipped_items.get(slot, {})
	var physical: Dictionary = world._physical_enhancement_record(worn)
	var resolved: Dictionary = world._equipment_record_for_stats(slot, worn)
	var bare: Dictionary = world._catalog_item_from_source_id(str(worn.get("sourceId", "")))
	var kind: String = "melee" if key.begins_with("melee") else ("ranged" if key.begins_with("ranged") else ("magic" if key.begins_with("magic") else ""))
	var out: Dictionary = {"slot":slot, "name":str(worn.get("name","")), "level":level_value, "key":key, "sheet_delta":delta,
		"expected":expected.get(key), "stats":ENCHANT.stats("accessory", level_value, physical).get(key),
		"extras":physical.get("enhancement_extra_options",{}).get(str(level_value),{}).get(key),
		"enhancement_options_rank":physical.get("enhancement_options",{}).get(str(level_value),{}).get(key),
		"record_field_bare":NATIVE_FIELDS.field_view(bare, key, null), "record_field_resolved":NATIVE_FIELDS.field_view(resolved, key, null),
		"enchant_path":world._enhancement_float_for_slots(world.EQUIPMENT_SLOT_ORDER, key),
		"equipment523_records":world._equipment523_bonus_records().map(func(r: Dictionary) -> Variant: return r.get(key, 0)).filter(func(v: Variant) -> bool: return float(v) != 0.0)}
	# Every term of the sheet sums that can carry an enchant-rank value, at this
	# rank and at +0 (the sheet delta is their difference).
	out["stats_all"] = ENCHANT.stats("accessory", level_value, physical)
	out["extras_all"] = physical.get("enhancement_extra_options",{}).get(str(level_value),{})
	out["terms"] = terms(kind)
	var uid: String = str(worn.get("instance_id", ""))
	if world.item_instances.has(uid):
		var kept: int = int(world.item_instances[uid].get("level", 0))
		world.item_instances[uid]["level"] = 0
		world._invalidate_equipment_static()
		out["terms_at_0"] = terms(kind)
		world.item_instances[uid]["level"] = kept
		world._invalidate_equipment_static()
	if kind != "":
		out["additional_damage_resolved"] = ITEM_OPTIONS.additional_damage(resolved, kind)
		out["additional_damage_bare"] = ITEM_OPTIONS.additional_damage(bare, kind)
		out["accuracy_resolved"] = ITEM_OPTIONS.accuracy(resolved, kind)
		out["accuracy_bare"] = ITEM_OPTIONS.accuracy(bare, kind)
		out["world_equipment_damage"] = world._equipment_additional_damage(kind)
		out["world_equipment_accuracy"] = world._equipment_accuracy_bonus(kind)
	return out

const ATTRIBUTES: Array[String] = ["STR", "DEX", "CON", "INT", "WIS", "CHA"]

## A rank's original attribute row: the rank extras' <stat>Flat
## (patch523_enchantment_projection EXTRA) or, for a row the rules table lacks
## (Constitution, Wisdom, Charisma), the native ItemEnchantBonus key that
## ENCHANT.stats merges (con, wis, cha …); one row is never both.
func attribute_flat(values: Dictionary, attribute: String) -> float:
	return float(values.get(attribute.to_lower() + "Flat", values.get(attribute.to_lower(), 0)))

## The item's original ItemEnchantBonus rows at `level` (BlessCode 0/1),
## read straight from the installed definitions through its enchant groups:
## the basis an enchant bonus needs. Each row names its BonusType and unit.
func original_enchant_rows(record: Dictionary, level: int) -> Array:
	var out: Array = []
	for group: Variant in NATIVE_FIELDS.field_view(record, "source_enchant_group_ids", []):
		if int(group) <= 0: continue
		for row: Dictionary in DEFINITIONS.related("ItemEnchantBonus", "ItemEnchantBonusGroupID", int(group)):
			if int(row.get("EnchantLevel", -1)) != level or int(row.get("BlessCode", 0)) not in [0, 1]: continue
			var bonus: Dictionary = DEFINITIONS.row("Bonus", int(row.get("BonusID", 0)))
			var kind: Dictionary = DEFINITIONS.row("BonusType", int(bonus.get("BonusTypeID", 0)))
			out.append({"row":int(row.get("ID", 0)), "bless":int(row.get("BlessCode", 0)), "bonus":int(row.get("BonusID", 0)), "type":str(kind.get("Name", "")), "unit":str(DEFINITIONS.row("Unit", int(kind.get("UnitID", 0))).get("Name", "")),
				"value":bonus.get("Value"), "application":[bonus.get("BonusApplicationTypeID"), bonus.get("BonusApplicationTargetID")]})
	return out

## Rows applied as stats (every application type except InvokeOption, 10).
func stat_rows(rows: Array) -> Array:
	return rows.filter(func(r: Dictionary) -> bool: return not (r.type == "InvokeOption" and int(r.application[0]) == 10))

## Original InvokeOption rows (application type 10): proc options, not stats.
func invoke_rows(rows: Array) -> Array:
	return rows.filter(func(r: Dictionary) -> bool: return r.type == "InvokeOption" and int(r.application[0]) == 10)

## Each original InvokeOption row of the rank is registered on the prepared
## record (patch523_invoke_options, read by PATCH523_EQUIPMENT_COMBAT) under
## its row ID with the original Bonus value as its probability, or is run by
## a runtime owner that reads the definition rows (enchant_attack_spell523
## type 1, enchant_aura523 type 38 always-on rows, debuff_time_decrease523
## type 26) at a worn bless (1; a BlessCode 0 row answers bless 1 only where
## the group authors no BlessCode 1 row, as the owners do).
## A row the runtime does not register yet must be listed in
## UNSUPPORTED_INVOKES (item class, enchant level, ItemEnchantBonus row) with
## its original application and probability; a listed row that is registered
## is a stale entry.
func invoke_checks(prepared: Dictionary, level_value: int, item_name: String, rows: Array) -> void:
	var registered: Array[Dictionary] = PATCH523_EQUIPMENT_COMBAT.level_effects(prepared, level_value)
	var class_id: int = int(prepared.get("source_item_class_id", 0))
	for owned: Dictionary in runtime_owned_invokes(class_id, level_value): registered.append(owned)
	for row: Dictionary in invoke_rows(rows):
		var found: Array = registered.filter(func(e: Dictionary) -> bool: return int(e.get("row_id", 0)) == int(row.row))
		var key: String = "%d:%d:%d" % [class_id, level_value, int(row.row)]
		var listed: Dictionary = unsupported_invokes.get(key, {})
		if not listed.is_empty():
			listed_seen[key] = true
			check(found.is_empty(), "+%d %s InvokeOption row %d is registered but still listed as unsupported (stale entry %s)" % [level_value, item_name, int(row.row), key])
			check(int(listed.application[0]) == int(row.application[0]) and int(listed.application[1]) == int(row.application[1]) and is_equal_approx(float(listed.probability), float(row.value)),
				"unsupported entry %s matches its original row (application %s, probability %s)" % [key, str(row.application), str(row.value)])
			continue
		if not check(found.size() == 1 and is_equal_approx(float(found[0].get("probability", -1)), float(row.value)),
				"+%d %s original InvokeOption row %d registered with probability %s" % [level_value, item_name, int(row.row), str(row.value)]):
			print("ACCESSORY_ENCHANT_INVOKE ", JSON.stringify({"item":item_name, "item_class_id":class_id, "level":level_value, "row":row, "option":DEFINITIONS.row("InvokeOption", int(row.application[1])), "registered":registered}))

## {row_id, probability, owner} rows the runtime owners run for one item rank.
func runtime_owned_invokes(class_id: int, level_value: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if class_id <= 0: return out
	for entry: Dictionary in ENCHANT_ATTACK_SPELL523.item_options(class_id, level_value, 1):
		out.append({"row_id":int(entry.row_id), "probability":int(entry.probability), "owner":"enchant_attack_spell523"})
	for entry: Dictionary in DEBUFF_TIME_DECREASE523.item_options(class_id, level_value, 1):
		out.append({"row_id":int(entry.row_id), "probability":int(entry.probability), "owner":"debuff_time_decrease523"})
	# An aura is cast on its own CastDelay, never rolled: only always-on rows count.
	for entry: Dictionary in ENCHANT_AURA523.item_options(class_id, level_value, 1):
		if int(entry.get("probability", 0)) == 1000000:
			out.append({"row_id":int(entry.get("row_id", 0)), "probability":1000000, "owner":"enchant_aura523"})
	return out

## data/equipment/original_invoke_unsupported523.json by "class:level:row".
func load_unsupported_invokes() -> Dictionary:
	var out: Dictionary = {}
	if not FileAccess.file_exists(UNSUPPORTED_INVOKES): return out
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(UNSUPPORTED_INVOKES))
	if not check(data is Dictionary and data.get("entries") is Array, "unsupported InvokeOption list parses"): return out
	for entry: Variant in data.entries:
		if entry is Dictionary:
			out["%d:%d:%d" % [int(entry.item_class_id), int(entry.enchant_level), int(entry.bonus_row)]] = entry
	return out

## world._effective_attribute's rule for one attribute without its other
## sources: base + equipment bonus, plus the equipment percent on the policy's
## basis (base_only: the base stat; otherwise the total), rounded as the
## policy says.
func effective_by_rule(base_stat: int, equipment_bonus: int, percent: float) -> int:
	var settings: Dictionary = world.PATCH523_ENHANCE.policy()
	var total: int = base_stat + equipment_bonus
	var basis: int = base_stat if settings.get("attribute_percent_basis", "") == "base_only" else total
	var increase: float = float(basis) * maxf(0.0, percent) / 100.0
	return total + (int(round(increase)) if settings.get("attribute_percent_rounding", "") == "nearest" else int(floor(increase)))

func attribute_bonus() -> Dictionary:
	world._invalidate_equipment_static()
	var out: Dictionary = {}
	for attribute: String in ATTRIBUTES: out[attribute] = world._equipment_attribute_bonus(attribute)
	return out

## Original Pierce{Melee,Range,Magic}DamageReduction of the worn rank: it is
## damage-reduction ignore, never damage (2026-12-10, "everything as in the
## original"). Against a fixture monster with flat reduction R the hit loses
## max(R - ignore, 0), and never more than the base when R < ignore.
func reduction_ignore_checks(slot: String, level_value: int, item_name: String, values: Dictionary) -> void:
	for kind: String in ["melee", "ranged", "magic"]:
		# Typed Pierce<Kind>DamageReduction plus the untyped PierceDamageReduction.
		var rank_ignore: int = int(values.get("source_" + kind + "_flat_reduction_ignore", 0)) + int(values.get("damage_reduction_ignore", 0))
		if rank_ignore <= 0: continue
		ignore_checked += 1
		# The item's own original option (e.g. 야히의 반지's PierceDamageReduction)
		# stays beside the rank's increment: measured at +0.
		var worn: Dictionary = world.equipped_items.get(slot, {})
		var uid: String = str(worn.get("instance_id", ""))
		var kept: int = int(world.item_instances.get(uid, {}).get("level", level_value))
		var own: int = 0
		if world.item_instances.has(uid):
			world.item_instances[uid]["level"] = 0
			world._invalidate_equipment_static()
			own = world._damage_reduction_ignore(kind)
			world.item_instances[uid]["level"] = kept
		world._invalidate_equipment_static()
		var ignore: int = own + rank_ignore
		check(world._damage_reduction_ignore(kind) == ignore, "+%d %s %s damage-reduction ignore is its own %d plus the original rank %d" % [level_value, item_name, kind, own, rank_ignore])
		# The damage stat itself is checked above: the sheet delta expectation
		# (stat_values + attribute rules) has no ignore term.
		var target: TwilightMonster = reduction_target()
		for reduction: int in [ignore + 3, maxi(0, ignore - 1)]:
			set_reduction(target, reduction)
			var hit: int = world.original_skills.target_damage(100, target, kind)
			PATCH523_EQUIPMENT_COMBAT.take_ignore(target)
			check(hit == 100 - maxi(reduction - ignore, 0), "+%d %s %s hit against reduction %d loses max(R - ignore, 0): %d" % [level_value, item_name, kind, reduction, hit])
			check(hit <= 100, "+%d %s %s ignore never adds damage beyond the base (R %d)" % [level_value, item_name, kind, reduction])
		target.queue_free()

func reduction_target() -> TwilightMonster:
	var target: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(target)
	target.setup({"name":"리덕션 무시 검증", "hp":999999, "lv":1, "ac":0, "crit":0}, world.player, world, null)
	target.set_physics_process(false)
	return target

## A flat status reduction R on the target (the step target_damage applies).
func set_reduction(target: TwilightMonster, reduction: int) -> void:
	world.original_skills.status.debuffs[target.get_instance_id()] = {"life_id":int(target.get("life_id")), "remaining":60.0, "values":{"reduction":reduction}}

func terms(kind: String) -> Dictionary:
	var out: Dictionary = {"sp":world._spell_power_stat(), "effective_attack":world._effective_attack()}
	if kind == "": return out
	out["typed_flat_ignore"] = PATCH523_EQUIPMENT_COMBAT.typed_flat_ignore(world, kind)
	out["enchant_slots_damage"] = world._enhancement_float_for_slots(world.EQUIPMENT_SLOT_ORDER, kind + "_damage")
	out["enchant_slots_accuracy"] = world._enhancement_float_for_slots(world.EQUIPMENT_SLOT_ORDER, kind + "_accuracy")
	out["inven_sum_pve_damage"] = world._equipment_inven_sum("pve_" + kind + "_damage")
	out["inven_sum_reduction_ignore"] = world._equipment_inven_sum(kind + "_reduction_ignore")
	out["equipped_evasion_ignore"] = world._equipped_numeric_sum(kind + "_evasion_ignore")
	out["bless_damage"] = world._equipped_bless_bonus("damage")
	out["bless_accuracy"] = world._equipped_bless_bonus("accuracy")
	out["equipment_damage"] = world._equipment_additional_damage(kind)
	out["equipment_accuracy"] = world._equipment_accuracy_bonus(kind)
	return out

func grant(item_name: String) -> String:
	world.inventory[item_name] = int(world.inventory.get(item_name, 0)) + 1
	world._sync_item_instances()
	for uid: String in world.item_instances:
		var row: Dictionary = world.item_instances[uid]
		if str(row.get("name", "")) == item_name and not world._is_instance_equipped(uid):
			return uid
	return ""

func worn_slot(uid: String) -> String:
	for slot: String in world.EQUIPMENT_SLOT_ORDER:
		var value: Variant = world.equipped_items.get(slot, {})
		if value is Dictionary and str((value as Dictionary).get("instance_id", "")) == uid:
			return slot
	return ""

func exercise_all_accessories() -> void:
	var seen: Dictionary = {}
	var tested: int = 0
	var broken_before: int = 0
	for record: Dictionary in world.catalog_db.get("아이템", []):
		if world._enhancement_kind_for_record(record) != "accessory" or record.get("source_m_native_item") != true: continue
		var item_name: String = str(record.name)
		if seen.has(item_name): continue
		seen[item_name] = true
		var uid: String = grant(item_name)
		if not check(not uid.is_empty(), "physical accessory " + item_name): continue
		var unworn: Dictionary = sheet()
		world._on_inventory_item_activated(item_name + "@@@" + uid)
		var slot: String = worn_slot(uid)
		if slot.is_empty():
			# Class/level-gated items: still verify the table itself is not empty.
			# Judged against the item's own original rows at +5, as when worn.
			world.item_instances[uid]["level"] = 5
			var prepared_only: Dictionary = world._physical_enhancement_record({"instance_id":uid})
			var rows5: Array = original_enchant_rows(prepared_only, 5)
			if stat_rows(rows5).is_empty():
				check(ENCHANT.stat_values("accessory", 5, prepared_only).is_empty(), "+5 %s has no original stat enchant row and no enchant bonus" % item_name)
			else:
				check(not ENCHANT.stat_values("accessory", 5, prepared_only).is_empty(), "+5 table not empty " + item_name)
			invoke_checks(prepared_only, 5, item_name, rows5)
			world.inventory.erase(item_name); world.item_instances.erase(uid)
			continue
		tested += 1
		world.item_instances[uid]["level"] = 0
		var base: Dictionary = sheet()
		base_sheet_keys = base
		# Enchant values are increments over +0: the sheet delta is measured
		# from the +0 sheet, so the expectation is stat_values(+L) - stat_values(+0)
		# (a seal already carries its +0 row, original ItemEnchantBonus rank 0).
		var values0: Dictionary = ENCHANT.stat_values("accessory", 0, world._physical_enhancement_record(world.equipped_items[slot]))
		var attributes0: Dictionary = attribute_bonus()
		var previous_total: int = 0
		for level_value: int in LEVELS:
			world.item_instances[uid]["level"] = level_value
			var now: Dictionary = sheet()
			var prepared: Dictionary = world._physical_enhancement_record(world.equipped_items[slot])
			var values: Dictionary = ENCHANT.stat_values("accessory", level_value, prepared)
			if level_value == 5 and values.is_empty(): broken_before += 1
			# An original item with no ItemEnchantBonus row of this rank has no
			# enchant bonus to show (its original basis, listed in evidence).
			var rows: Array = original_enchant_rows(prepared, level_value)
			# InvokeOption rows are proc options (patch523_invoke_options), not
			# stat bonuses: checked as registered, never on the stat sheet.
			invoke_checks(prepared, level_value, item_name, rows)
			if stat_rows(rows).is_empty():
				no_rows_ranks += 1
				check(values.is_empty(), "+%d %s has no original stat enchant row and no enchant bonus" % [level_value, item_name])
			else:
				if not check(not values.is_empty(), "+%d %s has an enchant bonus" % [level_value, item_name]) and breakdowns < 12:
					breakdowns += 1
					print("ACCESSORY_ENCHANT_ROWS ", JSON.stringify({"item":item_name, "level":level_value, "groups":NATIVE_FIELDS.field_view(prepared, "source_enchant_group_ids", []), "rows":rows}))
			var expected: Dictionary = {}
			for key: String in values: expected[key] = float(values[key]) - float(values0.get(key, 0))
			# Original attribute flats of the rank (strFlat, dexFlat, intFlat …)
			# reach the sheet through the game's own attribute rules
			# (world._effective_attribute -> _melee_damage_stat's STR/DEX step
			# bonus, _melee/_ranged_accuracy_stat, _spell_power_stat's INT):
			# measured by raising the base attribute by the same amount at +0.
			var flats: Dictionary = {}
			for attribute: String in ATTRIBUTES:
				var change: int = int(round(attribute_flat(values, attribute) - attribute_flat(values0, attribute)))
				if change != 0: flats[attribute] = change
			var attributes_now: Dictionary = attribute_bonus()
			for attribute: String in ATTRIBUTES:
				check(int(attributes_now[attribute]) - int(attributes0[attribute]) == int(flats.get(attribute, 0)), "+%d %s %s attribute bonus is its original flat %d" % [level_value, item_name, attribute, int(flats.get(attribute, 0))])
			# The rank's original <stat>Percent rows (extras strPercent …) act on
			# the effective attribute as world._effective_attribute applies them
			# (policy attribute_percent_basis / attribute_percent_rounding): the
			# base attribute is raised by the effective change at +0.
			var raises: Dictionary = {}
			for attribute: String in ATTRIBUTES:
				var lower: String = attribute.to_lower()
				var pct0: float = float(values0.get(lower + "Percent", 0))
				var pct_l: float = float(values.get(lower + "Percent", 0))
				if not flats.has(attribute) and is_equal_approx(pct0, pct_l): continue
				var base_stat: int = int(world.get(lower + "_stat"))
				var eff0: int = effective_by_rule(base_stat, int(attributes0[attribute]), pct0)
				var eff_l: int = effective_by_rule(base_stat, int(attributes_now[attribute]), pct_l)
				# Percent counted once: the runtime's effective attribute moves by
				# exactly the rule's change.
				world.item_instances[uid]["level"] = 0
				world._invalidate_equipment_static()
				var runtime0: int = world._effective_attribute(attribute)
				world.item_instances[uid]["level"] = level_value
				world._invalidate_equipment_static()
				check(world._effective_attribute(attribute) - runtime0 == eff_l - eff0, "+%d %s %s effective attribute moves by its original flat and percent once (%d)" % [level_value, item_name, attribute, eff_l - eff0])
				var raise: int = eff_l - eff0
				for candidate: int in range(eff_l - eff0, -1, -1):
					if effective_by_rule(base_stat + candidate, int(attributes0[attribute]), pct0) - eff0 == eff_l - eff0:
						raise = candidate
						break
				if raise != 0: raises[attribute] = raise
			if not raises.is_empty():
				world.item_instances[uid]["level"] = 0
				for attribute: String in raises: world.set(attribute.to_lower() + "_stat", int(world.get(attribute.to_lower() + "_stat")) + int(raises[attribute]))
				var raised: Dictionary = sheet()
				for attribute: String in raises: world.set(attribute.to_lower() + "_stat", int(world.get(attribute.to_lower() + "_stat")) - int(raises[attribute]))
				world.item_instances[uid]["level"] = level_value
				sheet()
				for key: String in raised:
					if int(raised[key]) != int(base[key]) and key not in ["hp", "mp", "capacity", "potion_heal_flat", "potion_heal_pct"]:
						expected[key] = float(expected.get(key, 0)) + float(int(raised[key]) - int(base[key]))
			var total: int = 0
			last_expected = expected
			for key: String in expected:
				if not now.has(key): continue
				var delta: int = int(now[key]) - int(base[key])
				total += absi(delta)
				if key in ["hp", "mp"]:
					# Max HP/MP % options on the same item scale the flat bonus too.
					check(delta >= int(expected[key]) and delta <= int(ceil(float(expected[key]) * 1.25)), "+%d %s %s: sheet delta %d expected %s" % [level_value, item_name, key, delta, str(expected[key])])
				elif key in ["defense", "sp", "melee_damage", "ranged_damage", "melee_accuracy", "ranged_accuracy", "magic_accuracy", "mp_recovery", "xp_pct", "capacity"]:
					if not check(delta == int(expected[key]), "+%d %s %s: sheet delta %d expected %s" % [level_value, item_name, key, delta, str(expected[key])]) and breakdowns < 12:
						breakdowns += 1
						print("ACCESSORY_ENCHANT_BREAKDOWN ", JSON.stringify(breakdown(slot, level_value, key, delta, expected)))
				else:
					check(delta > 0 or int(expected[key]) <= 0, "+%d %s %s applied (delta %d)" % [level_value, item_name, key, delta])
			check(total >= previous_total, "+%d %s bonus does not shrink" % [level_value, item_name])
			previous_total = total
			reduction_ignore_checks(slot, level_value, item_name, values)
		var rows8: Array = stat_rows(original_enchant_rows(world._physical_enhancement_record(world.equipped_items[slot]), 8))
		# Sheet keys the +8 rows change (expected increment over +0 non-zero):
		# the sheet must move. Stats the sheet does not show (resistances,
		# PvP terms …) are covered by "+8 … has an enchant bonus" above.
		var sheet_keys: Array = []
		for key: String in last_expected:
			if base_sheet_keys.has(key) and absf(float(last_expected[key])) >= 1.0: sheet_keys.append(key)
		if rows8.is_empty():
			print("VALIDATION_SCOPE %s has no original stat ItemEnchantBonus row at +8 (enchant groups %s; InvokeOption rows are checked as registered): no +8 stat bonus to show" % [item_name, str(NATIVE_FIELDS.field_view(world._physical_enhancement_record(world.equipped_items[slot]), "source_enchant_group_ids", []))])
		elif sheet_keys.is_empty():
			print("ACCESSORY_ENCHANT_OFFSHEET ", JSON.stringify({"item":item_name, "rows":rows8, "values":ENCHANT.stat_values("accessory", 8, world._physical_enhancement_record(world.equipped_items[slot]))}))
		else:
			check(previous_total > 0, "%s +8 changes the stat sheet (%s)" % [item_name, str(sheet_keys)])
		# Tooltip/detail text shows the same applied bonus.
		var summary_text: String = ENCHANT.summary("accessory", 8, world._physical_enhancement_record(world.equipped_items[slot]))
		if not rows8.is_empty(): check(summary_text != "추가 강화 옵션 없음", "tooltip summary for +8 " + item_name)
		world._unequip_item_reference(item_name + "@@@" + uid)
		check(worn_slot(uid).is_empty(), "unequipped " + item_name)
		var after: Dictionary = sheet()
		check(after.hp == unworn.hp and after.mp == unworn.mp and after.defense == unworn.defense, "unequip removes the enchant bonus " + item_name)
		world.inventory.erase(item_name)
		world.item_instances.erase(uid)
	check(tested >= 100, "equipped and measured %d catalog accessories" % tested)
	check(ignore_checked > 0, "an original accessory rank with damage-reduction ignore was checked (%d)" % ignore_checked)
	print("ACCESSORY_ENCHANT_STATS_MEASURED ", tested, " of ", seen.size(), " · ranks without an original enchant row ", no_rows_ranks)

func exercise_scrolls() -> void:
	world.enhancement_series_quiet = true
	world.gold = 100000000
	for pair: Array in [["장신구 마법 주문서 (각인)", "ring"], ["축복받은 오림의 장신구 마법 주문서 (각인)", "necklace"],
			["오림의 장신구 마법 주문서 (각인)", "belt"], ["장신구 마법 주문서 (각인)", "earring"]]:
		var scroll: String = pair[0]
		var mode: String = world._scroll_mode(scroll)
		# The live material-scroll route checks plain stock while finding
		# targets. Prepare the existing fixture before asking that route.
		var previous_count: int = int(world.inventory.get(scroll,0))
		world.inventory[scroll] = 50
		var scroll_record: Dictionary = world._find_catalog_item_record(scroll)
		var scroll_fields: Dictionary = {}
		for field: String in ["name","slot","source","sourceId","source_item_class_id","source_m_native_item","source_bless_raw","bless_state"]:
			if scroll_record.has(field): scroll_fields[field] = scroll_record[field]
		var diagnostic: Dictionary = {"scroll":scroll,"mode":mode,"target_slot":pair[1],
			"record":scroll_fields,"record_source_id":world.PATCH523_ENHANCE.item_id(scroll_record),
			"previous_count":previous_count,"prepared_count":int(world.inventory[scroll]),"rejected":[],"selected":{}}
		var item_name: String = ""
		for record: Dictionary in world.catalog_db.get("아이템", []):
			if record.get("slot") != pair[1] or record.get("source_m_native_item") != true: continue
			# With the original 523 definitions installed, anniversary/event
			# accessories (100일 기념 반지, 2주년 기념 목걸이, 7주년 기념 귀걸이 …)
			# have no ItemEnchantEquipGroup at all and dedicated-scroll families
			# (스냅퍼·룸티스·인장 …) reject this scroll: take a target the
			# active rules accept for this scroll, and prove the refusal.
			var rule: Dictionary = world._source_enhancement_rule(record, 0, mode, scroll)
			if rule.get("source_rule", false) and float(rule.get("success", 0.0)) <= 0.0:
				refused_by_source[str(record.name)] = [scroll, str(rule.get("reason", ""))]
				diagnostic.rejected.append({"item":record.name,"item_class_id":record.get("source_item_class_id",0),"reason":rule.get("reason",""),"group":rule.get("group",0)})
				continue
			if rule.is_empty() and not world._enhancement_level_allowed("accessory", mode, 0, record):
				diagnostic.rejected.append({"item":record.name,"item_class_id":record.get("source_item_class_id",0),"reason":"enhancement level not allowed without a source rule"})
				continue
			diagnostic.selected = {"item":record.name,"item_class_id":record.get("source_item_class_id",0),"rule":rule}
			item_name = str(record.name); break
		print("ACCESSORY_ENCHANT_SCROLL_CANDIDATES ",JSON.stringify(diagnostic))
		if not check(not item_name.is_empty(), "an enchantable %s target for %s" % [pair[1], scroll]): continue
		var uid: String = grant(item_name)
		world._on_inventory_item_activated(item_name + "@@@" + uid)
		var slot: String = worn_slot(uid)
		if not check(not slot.is_empty(), "equip %s for scroll test" % item_name): continue
		var base: Dictionary = sheet()
		var raised: bool = false
		for attempt: int in range(40):
			world.rng.seed = 1000 + attempt
			if not world.item_instances.has(uid): break
			world._attempt_enhancement(scroll, item_name + "@@@" + uid)
			if world.item_instances.has(uid) and int(world.item_instances[uid].get("level", 0)) > 0:
				raised = true; break
			if not world.item_instances.has(uid):
				uid = grant(item_name)
				world._on_inventory_item_activated(item_name + "@@@" + uid)
				slot = worn_slot(uid)
		if not check(raised, "%s raised %s above +0" % [scroll, item_name]): continue
		var level_value: int = int(world.item_instances[uid].level)
		var now: Dictionary = sheet()
		var reached: Dictionary = world._physical_enhancement_record(world.equipped_items[slot])
		var expected: Dictionary = ENCHANT.stat_values("accessory", level_value, reached)
		var reached_rows: Array = stat_rows(original_enchant_rows(reached, level_value))
		if expected.is_empty():
			# No original stat row at the reached rank: nothing to apply or show.
			check(reached_rows.is_empty(), "%s +%d via %s: original stat rows %s give an enchant bonus" % [item_name, level_value, scroll, JSON.stringify(reached_rows)])
		else:
			var key: String = "mp" if expected.has("mp") else "hp"
			if expected.has(key):
				var expected0: Dictionary = ENCHANT.stat_values("accessory", 0, reached)
				check(int(now[key]) - int(base[key]) == int(expected[key]) - int(expected0.get(key, 0)), "%s +%d via %s: %s %d -> %d (expected +%s over +0)" % [item_name, level_value, scroll, key, int(base[key]), int(now[key]), str(float(expected[key]) - float(expected0.get(key, 0)))])
			var lines: String = ENCHANT.summary("accessory", level_value, reached)
			check((lines.contains("Max HP") or lines.contains("Max MP")) if (expected.has("hp") or expected.has("mp")) else lines != "추가 강화 옵션 없음", "enchant summary lists the bonus: " + lines)
		# The bag detail panel (fallback item tooltip) prints the same effect.
		var bag: Variant = world.hud.get("lineage_inventory_ui") if is_instance_valid(world.hud) else null
		if bag != null and is_instance_valid(bag) and bag.has_method("_refresh_detail") and bag.get("detail_text") != null:
			bag._refresh_detail(item_name + "@@@" + uid)
			# The detail shows the applied effect exactly when the rank has one.
			check(str(bag.detail_text.text).contains("강화 효과") == not expected.is_empty(), "bag detail shows 강화 효과 for +%d %s (rank bonus %s): %s" % [level_value, item_name, str(not expected.is_empty()), str(bag.detail_text.text)])
		world._unequip_item_reference(item_name + "@@@" + uid)
	# Accessories the original definitions refuse for these scrolls must keep
	# both the item and the scroll (no level change, no destruction).
	var probed: int = 0
	for refused_name: String in refused_by_source:
		if probed >= 3: break
		probed += 1
		var scroll: String = str(refused_by_source[refused_name][0])
		var uid: String = grant(refused_name)
		world.inventory[scroll] = 5
		world._attempt_enhancement(scroll, refused_name + "@@@" + uid)
		check(world.item_instances.has(uid) and int(world.item_instances[uid].get("level", 0)) == 0 and int(world.inventory.get(scroll, 0)) == 5,
			"original data refuses %s (%s): item and scroll preserved" % [refused_name, str(refused_by_source[refused_name][1])])
	print("ACCESSORY_ENCHANT_STATS_SOURCE_REFUSED ", refused_by_source.size())
