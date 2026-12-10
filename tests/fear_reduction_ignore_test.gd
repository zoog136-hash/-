extends SceneTree
## The original Fear8 conditional PierceDamageReduction
## (source_fear_flat_reduction_ignore) is a damage-reduction ignore, never
## extra damage (user policy a-2). While the policy's condition subject is
## feared, its amount joins the hit's reduction ignore at the reduction step
## (skill_service.target_damage): the target's flat reduction is lowered by it,
## never below 0, and whatever is left is carried to the target's own
## reduction. A target with no reduction takes exactly the same hit.
##
## Without the pack (CI): on actual Main with a fixture monster, the policy's
## subject/scope selection (patch523_equipment_combat.fear_condition_met) on
## real fear, and the reduction step with a synthetic amount for four targets.
## With the original pack (-- --source523-pack=<root>): an original enchant
## item whose rank carries the Fear8 row is worn and the full successful-hit
## path (world._deal_successful_player_hit) is compared with the same item
## worn under consumer=disabled and with no item worn.
const COMBAT = preload("res://scripts/crafting/patch523_equipment_combat.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
## Synthetic amount for the no-pack part (the original rows carry 4).
const FIXTURE_AMOUNT := 4
var checks: int = 0
var failures: Array[String] = []
var compared: int = 0

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("FEAR_REDUCTION_IGNORE_FAIL: ", label)
	return ok

func _initialize() -> void:
	_run.call_deferred()

func set_reduction(world: TwilightWorld, target: TwilightMonster, reduction: int) -> void:
	world.original_skills.status.debuffs[target.get_instance_id()] = {"life_id":int(target.get("life_id")), "remaining":600.0, "values":{"reduction":reduction}}

func set_feared(world: TwilightWorld, target: TwilightMonster, feared: bool) -> void:
	target.fear_remaining = 0.0
	world.player.fear_remaining = 0.0
	if feared: target.apply_fear(600.0, world.player.global_position)

## Expected extra HP lost by a target with flat reduction R to an ignore of
## `amount`: min(amount, R) for R > 0 (reduction never below 0), else 0.
static func expected_gain(reduction: int, amount: int) -> int:
	return mini(amount, reduction) if reduction > 0 else 0

## (case, feared, reduction): (a) feared, R > amount; (b) feared, R = 0;
## (c) feared, large R (still below the hit); (c_floor) feared, 0 < R < amount
## (reduction lowered to 0, never below); (d) not feared, R > amount.
static func cases(amount: int) -> Array:
	return [["a_feared_reduction_above_ignore", true, amount + 6], ["b_reduction_zero", true, 0],
		["c_feared_large_reduction", true, 60], ["c_floor_reduction_below_ignore", true, maxi(1, amount / 2)],
		["d_not_feared", false, amount + 6]]

func compare_line(mode: String, case_name: String, feared: bool, reduction: int, ignore: int, without: int, with_ignore: int, extra: Dictionary = {}) -> void:
	var line: Dictionary = {"mode":mode, "case":case_name, "feared":feared, "reduction":reduction, "ignore":ignore, "hp_delta_without":without, "hp_delta_with":with_ignore}
	line.merge(extra)
	print("FEAR_IGNORE_COMPARE ", JSON.stringify(line))
	compared += 1

func _run() -> void:
	var world: TwilightWorld = (load("res://Main.tscn") as PackedScene).instantiate() as TwilightWorld
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000.0
	check(QA.enter_game(world), "actual Main class confirmation")
	world.player.set_physics_process(false)
	world.field_population.configure(world, null)
	world.monsters_root.process_mode = Node.PROCESS_MODE_DISABLED
	var target: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(target)
	target.setup({"name":"공포 리덕션 무시 검증", "hp":1000000, "lv":1, "ac":0, "mr":0, "crit":0}, world.player, world, null)
	target.set_process(false)
	target.set_physics_process(false)
	target.max_hp = 1000000
	target.undead = false
	target.monster_type = "일반"
	target.global_position = world.player.global_position + Vector2(32, 0)
	world.active_skill_buffs = {}
	world.original_skills.proc_depth = 1
	world.original_skills.status.clear()
	var policy: Dictionary = world.PATCH523_ENHANCE.policy()
	var saved_policy: Dictionary = {}
	for key: String in ["source_fear_flat_ignore_consumer", "source_fear_condition_subject", "source_fear_flat_ignore_scope"]:
		saved_policy[key] = policy.get(key)
	# The shipped policy keeps its published consumer value (equipment_rules
	# startup model); every enabled value means the reduction-step ignore.
	check(str(policy.get("source_fear_flat_ignore_consumer")) in COMBAT.FEAR_IGNORE_ENABLED_VALUES, "shipped consumer enables the reduction ignore (%s)" % str(policy.get("source_fear_flat_ignore_consumer")))
	check(policy.get("source_fear_condition_subject") == "target_status" and policy.get("source_fear_flat_ignore_scope") == "all_successful_hits", "shipped subject/scope: the hit target's fear, all successful hits")

	# 1. Subject/scope selection on real fear (pack free).
	var selections: int = 0
	for subject: String in ["target_status", "self_status", "disabled"]:
		policy.source_fear_condition_subject = subject
		for feared: bool in [false, true]:
			target.fear_remaining = 0.0
			world.player.fear_remaining = 0.0
			if feared:
				if subject == "self_status": world.player.apply_fear(600.0, target.global_position)
				else: target.apply_fear(600.0, world.player.global_position)
			for by_spell: bool in [false, true]:
				for scope: String in ["all_successful_hits", "normal_only", "spell_hits_only", "disabled"]:
					policy.source_fear_flat_ignore_scope = scope
					for consumer: String in ["existing_flat_damage_projection", "reduction_step", "disabled", "unknown"]:
						policy.source_fear_flat_ignore_consumer = consumer
						var in_scope: bool = scope == "all_successful_hits" or (scope == "normal_only" and not by_spell) or (scope == "spell_hits_only" and by_spell)
						var expected: bool = consumer in COMBAT.FEAR_IGNORE_ENABLED_VALUES and subject != "disabled" and feared and in_scope
						check(COMBAT.fear_condition_met(world, target, by_spell) == expected, "Fear8 condition %s/%s/feared=%s/spell=%s/%s" % [subject, scope, str(feared), str(by_spell), consumer])
						selections += 1
	for key: String in saved_policy: policy[key] = saved_policy[key]
	set_feared(world, target, false)
	check(COMBAT.fear_reduction_ignore(world, target, false) == 0, "no worn Fear8 row: no ignore")

	# 2. The reduction step with a synthetic Fear8 amount: the hit path passes
	# the amount only when the condition holds for THIS target.
	for entry: Array in cases(FIXTURE_AMOUNT):
		var case_name: String = entry[0]
		var feared: bool = entry[1]
		var reduction: int = entry[2]
		set_feared(world, target, feared)
		set_reduction(world, target, reduction)
		for by_spell: bool in [false, true]:
			var kind: String = "magic" if by_spell else "melee"
			var ignore: int = FIXTURE_AMOUNT if COMBAT.fear_condition_met(world, target, by_spell) else 0
			check(ignore == (FIXTURE_AMOUNT if feared else 0), "%s: the condition follows this target's fear" % case_name)
			var without: int = world.original_skills.target_damage(100, target, kind)
			var carried_without: int = COMBAT.take_ignore(target)
			var with_ignore: int = world.original_skills.target_damage(100, target, kind, 0.0, ignore)
			var carried_with: int = COMBAT.take_ignore(target)
			var gain: int = expected_gain(reduction, ignore)
			check(with_ignore - without == gain, "%s %s: the hit gains exactly min(ignore, R) = %d (got %d)" % [case_name, kind, gain, with_ignore - without])
			check(with_ignore <= 100 and without <= 100, "%s %s: a reduction ignore never makes a hit above the base" % [case_name, kind])
			check(carried_without == 0, "%s %s: nothing carried without the ignore" % [case_name, kind])
			check(carried_with == maxi(0, ignore - maxi(0, reduction)), "%s %s: the ignore left after R reaches the target's own reduction (%d)" % [case_name, kind, carried_with])
			if not by_spell: compare_line("fixture_reduction_step", case_name, feared, reduction, ignore, without, with_ignore)
	# Without any Fear8 row worn, a feared target takes exactly the same full hit
	# as an unfeared one (no extra damage from fear itself).
	set_reduction(world, target, FIXTURE_AMOUNT + 6)
	var by_fear: Array = []
	for feared: bool in [false, true]:
		set_feared(world, target, feared)
		world.rng.seed = 4242
		target.hp = target.max_hp
		world._deal_successful_player_hit(target, 100, false, "melee", true, false)
		by_fear.append(target.max_hp - target.hp)
	check(by_fear[0] == by_fear[1] and by_fear[0] > 0, "full hit path: fear alone adds nothing (%s)" % str(by_fear))

	# 3. Pack: an original Fear8 enchant item on the full successful-hit path.
	var pack: bool = PRESENCE.definitions() and world.patch523_equipment != null and world.patch523_equipment.has_method("item_entry")
	var pack_item: Dictionary = {}
	if pack:
		pack_item = find_fear_item(world)
		check(not pack_item.is_empty(), "the original pack has an enchant item whose rank carries the Fear8 PierceDamageReduction row")
	if not pack_item.is_empty():
		var amount: int = int(pack_item.amount)
		print("FEAR_IGNORE_PACK_ITEM ", JSON.stringify(pack_item))
		for entry: Array in cases(amount):
			var case_name: String = entry[0]
			var feared: bool = entry[1]
			var reduction: int = entry[2]
			var deltas: Dictionary = {}
			for variant: String in ["unworn", "worn_disabled", "worn"]:
				world.equipped_items = {}
				world._invalidate_equipment_static()
				if variant != "unworn": wear(world, str(pack_item.id), int(pack_item.rank), int(pack_item.bless))
				policy.source_fear_flat_ignore_consumer = "disabled" if variant == "worn_disabled" else str(saved_policy.source_fear_flat_ignore_consumer)
				set_feared(world, target, feared)
				set_reduction(world, target, reduction)
				if variant == "worn": check(COMBAT.fear_reduction_ignore(world, target, false) == (amount if feared else 0), "%s: worn original row gives %d only on a feared target" % [case_name, amount])
				world.rng.seed = 4242
				target.hp = target.max_hp
				world._deal_successful_player_hit(target, 100, false, "melee", true, false)
				deltas[variant] = target.max_hp - target.hp
			policy.source_fear_flat_ignore_consumer = saved_policy.source_fear_flat_ignore_consumer
			var gain: int = expected_gain(reduction, amount) if feared else 0
			check(int(deltas.worn) - int(deltas.worn_disabled) == gain, "%s: actual target HP loss grows by exactly %d (got %d)" % [case_name, gain, int(deltas.worn) - int(deltas.worn_disabled)])
			check(int(deltas.worn) <= int(deltas.worn_disabled) + maxi(0, reduction), "%s: never more than the reduction it ignores" % case_name)
			compare_line("pack_full_hit", case_name, feared, reduction, amount if feared else 0, int(deltas.worn_disabled), int(deltas.worn), {"hp_delta_unworn":int(deltas.unworn), "item":str(pack_item.id), "rank":int(pack_item.rank), "bless":int(pack_item.bless)})
		world.equipped_items = {}
		world._invalidate_equipment_static()
	for key: String in saved_policy: policy[key] = saved_policy[key]
	world.original_skills.proc_depth = 0
	target.queue_free()
	world.queue_free()
	await process_frame
	var result: Dictionary = {"checks":checks, "failures":failures, "selections":selections, "compared":compared, "pack_item":pack_item}
	print("FEAR_REDUCTION_IGNORE_RESULT ", JSON.stringify(PRESENCE.partial(result, not pack_item.is_empty(), "original Fear8 enchant item on the full hit path")))
	quit(0 if failures.is_empty() else 1)

## The first original enchant item (213611 first, as in
## patch523_local_status_main_test) with a rank/blessing whose source-derived
## Fear8 reduction ignore is positive when worn.
func find_fear_item(world: TwilightWorld) -> Dictionary:
	var book: Object = world.patch523_equipment
	var ids: Array[String] = ["213611"]
	for id: Variant in book.data.get("items", {}):
		if str(id) != "213611": ids.append(str(id))
	for id: String in ids:
		var entry: Dictionary = book.item_entry(id)
		if entry.is_empty() or entry.get("item_class", {}).get("TestItem", false): continue
		var rows: Dictionary = {}
		for row: Dictionary in entry.get("enchant_effects", []):
			var bonus: Dictionary = book.bonus_row(str(int(row.BonusID)))
			if bonus.is_empty(): continue
			if str(book.bonus_type(str(int(bonus.BonusTypeID))).get("Name", "")) != "PierceDamageReduction": continue
			if int(bonus.BonusApplicationTypeID) != 2 or int(bonus.BonusApplicationTargetID) != 8: continue
			rows[[int(row.EnchantLevel), int(row.BlessCode)]] = true
		if rows.is_empty(): continue
		for key: Array in rows:
			for bless: int in ([1, 2] if int(key[1]) == 0 else [int(key[1])]):
				wear(world, id, int(key[0]), bless)
				var amount: int = COMBAT.source_integer(world, "source_fear_flat_reduction_ignore")
				world.equipped_items = {}
				world._invalidate_equipment_static()
				if amount > 0: return {"id":id, "rank":int(key[0]), "bless":bless, "amount":amount}
	return {}

## Same controlled QA ownership as patch523_enhancement_main_test.own() +
## patch523_local_status_main_test.wear().
func wear(world: TwilightWorld, id: String, rank: int, bless: int) -> void:
	var record: Dictionary = world.patch523_equipment.record(id).duplicate(true)
	record["bless_state"] = "blessed" if bless == 2 else "normal"
	if record.get("source_m_native_item", false): record["source_bless_raw"] = bless
	world.inventory = {str(record.name): 1}
	world.item_instances = {"90001":{"name":record.name, "record":record, "level":rank, "element":"", "element_level":0, "bless_state":record.bless_state, "source_bless_code":bless}}
	world.equipped_items.clear()
	world.next_item_instance_id = 90002
	world._sync_item_instances()
	var worn: Dictionary = world.item_instances["90001"].record
	worn["instance_id"] = "90001"
	var slot: String = world._equipment_slot_base(worn)
	if slot in ["ring", "earring", "seal"]: slot += "1"
	world.equipped_items = {slot: worn}
	world._invalidate_equipment_static()
