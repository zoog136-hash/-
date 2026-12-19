extends SceneTree
## Audit 2026-12-10 combat group D (original only):
## - one weapon-block / final-blow model on ConstantData 52843 / 53021, with no
##   local fallback numbers (titles 50%/2.0x and collections 100%/1.5x removed);
## - equipment blessing: no per-grade bonus table and no placeholder success
##   rate; only the record's original ItemBlessBonus and BlessSuccessRate;
## - a native NPC's positive original AC is worse armor (easier to hit);
## - ItemAdditionalWeaponTypeBonus applies an item's rows only for the worn
##   weapon's original WeaponTypeID.
## Without the original pack the pure rules run; with it the two constants are
## printed and range-checked (their unit reading is confirmed there) and the
## 489 weapon-type rows are resolved.
const BLOCK_FINAL = preload("res://scripts/combat/original_block_final_blow.gd")
const BLESSING = preload("res://scripts/equipment_blessing.gd")
const RESOLVE = preload("res://scripts/combat/physical_resolution.gd")
const PROJECTION = preload("res://scripts/loot/current523_native_item_projection.gd")
const POLICY = preload("res://scripts/cards/collection_policy.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("ORIGINAL_COMBAT_MISC523_FAIL: ", label)
	return condition

func _initialize() -> void: call_deferred("run")

func static_rules() -> void:
	# Block / final-blow arithmetic for a given original constant.
	check(BLOCK_FINAL.divided(100, 2.0) == 50 and BLOCK_FINAL.divided(100, 0.5) == 100 and BLOCK_FINAL.divided(7, 4.0) == 1, "a blocked hit is damage / the original divider (a divider below 1 does nothing)")
	check(BLOCK_FINAL.final_blow_damage(100, 0.0, 0, 0.0) == 100 and BLOCK_FINAL.final_blow_damage(100, 0.0, 10, 10.0) == 121 and BLOCK_FINAL.final_blow_damage(100, 0.5, 10, 10.0) == 176, "final blow = (damage x (1 + extra scale) + flat) x (1 + amplification)")
	# The original FinalBlowScale is 0: a triggered final blow is never weaker than the hit.
	for amount: int in [1, 7, 100, 9999]:
		check(BLOCK_FINAL.final_blow_damage(amount, 0.0, 0, 0.0) >= amount and BLOCK_FINAL.final_blow_damage(amount, 0.0, 5, 20.0) > amount, "a final blow with extra scale 0 is never weaker than the %d hit and grows with its bonuses" % amount)
	var policy: Dictionary = POLICY.validate({"final_blow_multiplier":3.0, "weapon_block_reduction":40.0})
	check(policy.ok and not policy.values.has("final_blow_multiplier") and not policy.values.has("weapon_block_reduction"), "the local final-blow multiplier and weapon-block % settings are gone")
	var titles: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/titles/local_policy523.json"))
	check(titles is Dictionary and not titles.has("weapon_block_remaining_damage_scale") and not titles.has("final_blow_base_multiplier"), "the title policy has no local block/final-blow numbers")
	# Blessing: original rows only.
	for kind: String in ["weapon", "armor", "accessory"]:
		check(BLESSING.bonus_for("신화", kind, {}).is_empty(), "no %s blessing bonus without the record's original ItemBlessBonus" % kind)
	check(BLESSING.bonus_for("", "weapon", {"patch523_blessing_bonus":{"damage":2}}) == {"damage":2}, "the projected original ItemBlessBonus is the bonus")
	# AC is signed: a positive original AC is worse armor than 0.
	check(is_equal_approx(RESOLVE.physical_hit_chance(0, 10, 0), 0.82) and is_equal_approx(RESOLVE.physical_hit_chance(0, 0, 0), 0.75) and is_equal_approx(RESOLVE.physical_hit_chance(0, -10, 0), 0.68), "positive AC is easier to hit than 0, negative harder (0.82 / 0.75 / 0.68)")
	check(PROJECTION.weapon_type_bonus_fields(0, 4).is_empty() and PROJECTION.weapon_type_bonus_fields(1, 0).is_empty(), "no weapon-type bonus without an item class and a weapon type")
	if SOURCE.not_installed():
		var rng := RandomNumberGenerator.new(); rng.seed = 7; var state: int = rng.state
		check(not BLOCK_FINAL.weapon_block(100, "melee", 100.0, rng).blocked and not BLOCK_FINAL.final_blow(100, 100.0, 0, 0.0, rng).triggered and rng.state == state, "no pack: no block and no final blow, and no roll")
		check(BLESSING.success_chance("일반") == 0.0 and not BLESSING.roll_succeeds("일반", 0.0) and BLESSING.success_basis("일반") == BLESSING.NOT_INSTALLED_BASIS, "no pack: nothing can be blessed (no placeholder rate)")
		check(PROJECTION.weapon_type_bonus_fields(183681, 4).is_empty(), "no pack: no weapon-type bonus")

func pack_rows() -> void:
	var divider: Dictionary = BLOCK_FINAL.constant(BLOCK_FINAL.WEAPON_BLOCK_DIVIDER_ID)
	var scale: Dictionary = BLOCK_FINAL.constant(BLOCK_FINAL.FINAL_BLOW_BASE_SCALE_ID, true)
	evidence["constant_52843"] = divider
	print("ORIGINAL_COMBAT_MISC523_CONSTANTS ", JSON.stringify({"52843":divider, "53021":scale}))
	check(divider.ok and float(divider.value) >= 1.0, "ConstantData 52843 (weapon-block divider) is a value of at least 1")
	var extra_scale: Dictionary = BLOCK_FINAL.constant(BLOCK_FINAL.FINAL_BLOW_BASE_SCALE_ID, true)
	evidence["constant_53021"] = extra_scale
	check(extra_scale.ok and BLOCK_FINAL.final_blow_extra_scale() >= 0.0 and BLOCK_FINAL.final_blow_extra_scale() <= 10.0 and BLOCK_FINAL.available(), "ConstantData 53021 (FinalBlowScale) reads as an extra scale of 0..x10 and keeps final blows available (got %s)" % str(BLOCK_FINAL.final_blow_extra_scale()))
	var roll := RandomNumberGenerator.new(); roll.seed = 11
	var blow: Dictionary = BLOCK_FINAL.final_blow(100, 100.0, 0, 0.0, roll)
	check(blow.triggered and int(blow.damage) >= 100, "with the original constants a 100%% final blow triggers and is not weaker than the hit (got %s)" % JSON.stringify(blow))
	var rows: Array[Dictionary] = SOURCE.rows("ItemAdditionalWeaponTypeBonus")
	var classes: Dictionary = {}; var pairs: Dictionary = {}
	for row: Dictionary in rows:
		classes[int(row.ItemClassID)] = true; pairs[str(int(row.ItemClassID)) + ":" + str(int(row.WeaponTypeID))] = true
	evidence["weapon_type_rows"] = rows.size(); evidence["weapon_type_item_classes"] = classes.size()
	check(rows.size() == 489 and classes.size() == 17, "ItemAdditionalWeaponTypeBonus has 489 rows over 17 items (got %d / %d)" % [rows.size(), classes.size()])
	var resolved: int = 0; var empty: Array = []
	for key: String in pairs:
		var parts: PackedStringArray = key.split(":")
		var fields: Dictionary = PROJECTION.weapon_type_bonus_fields(int(parts[0]), int(parts[1]))
		if fields.is_empty(): empty.append(key)
		else: resolved += 1
	evidence["weapon_type_pairs"] = pairs.size(); evidence["weapon_type_pairs_resolved"] = resolved; evidence["weapon_type_pairs_without_fields"] = empty
	check(resolved > 0, "weapon-type bonus rows resolve to record fields (%d of %d item/weapon pairs)" % [resolved, pairs.size()])
	var first: PackedStringArray = (pairs.keys()[0] as String).split(":")
	check(PROJECTION.weapon_type_bonus_fields(int(first[0]), 999999).is_empty(), "another weapon type gets none of an item's weapon-type rows")

func run() -> void:
	static_rules()
	if not SOURCE.not_installed(): pack_rows()
	print("ORIGINAL_COMBAT_MISC523_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, not SOURCE.not_installed(), "ConstantData 52843/53021 and ItemAdditionalWeaponTypeBonus rows")))
	quit(0 if failures.is_empty() else 1)
