extends SceneTree
## Shared part of the tests/original_proc_*_main_test.gd suites: actual Main
## with the original pack, and data/skills/original_procs523*.json against the
## original rows it names.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PROCS = preload("res://scripts/skills/original_procs523.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const ROWS = preload("res://scripts/skills/stackable_spell523.gd")
const CASH = preload("res://scripts/shop/source523_cash_packages.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
var world: Node
var skills
var catalog
var procs
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func job() -> String: return ""
func marker() -> String: return ""
func weapon() -> Dictionary: return {}
func skill_ids() -> Array: return []
func cases() -> void: pass
## Suites carry more material than the 83% weight allows.
func weightless() -> bool: return true

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr(marker() + "_FAIL: ", label)
	return ok

func run() -> void:
	if PRESENCE.definitions():
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		for i: int in 6: await process_frame
		if check(QA.enter_game(world, job()), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			world.background_transactions_enabled = false
			if weightless(): preload("res://tests/weightless_bag.gd").apply(world)
			skills = world.original_skills
			catalog = skills.catalog
			procs = skills.original_procs
			# These suites measure a whole proc at once; area_proc_frames_main_test
			# covers how the hits are spread over frames.
			procs.hits_per_frame = 1000
			pack_ran = true
			world._clear_monsters()
			for id: String in skill_ids(): original_rows(id)
			await cases()
		world.queue_free()
		for i: int in 4: await process_frame
	print(marker() + "_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "original procs on actual Main")))
	quit(0 if failures.is_empty() else 1)

## Without a cooked pack the bank itself lists no action domains, so every
## effect is refused: build them from the pack's evidence as the cook tool does.
func original_domains() -> void:
	var bank: Dictionary = load("res://scripts/resources/current523_source_bank.gd").options()
	var tool: Object = load("res://tools/cook/cook_actors.gd").new()
	tool.call("_bank_manifest", bank.options)
	load("res://scripts/resources/current523_source_effect_selection.gd").cooked_domain_index = tool.call("effect_domain_index", str(bank.options.manifest_path).get_base_dir(), bank.options)
	tool.free()

func bonus_of(link: int, table: String = "BuffBonus") -> Dictionary:
	return SOURCE.row("Bonus", int(SOURCE.row(table, link).get("BonusID", -1)))

## chance, material, miss and main target of each option, and base, dice,
## radius and target limit of each wave.
func original_rows(id: String) -> void:
	var entry: Dictionary = PROCS.data()[id]
	var rows: Array = entry.get("options", []).duplicate()
	for tier: Dictionary in entry.get("tiers", []): rows.append_array(tier.options)
	for option: Dictionary in rows:
		check_waves(entry, option)
		if option.has("casts"):
			for part: Dictionary in [option] + option.get("with", {}).values():
				for cast: Variant in part.get("cast_rows", part.get("casts", [])): check(read_value(int(cast), "SpellStackCount") == int(part.get("every", option.every)) and read_value(int(cast), "SpellStackSpellClassID") == int(part.waves[0].spell), "%s: every %d casts of %d" % [entry.name, part.get("every", option.every), cast])
			continue
		var label: String = "%s InvokeOption %d" % [entry.name, option.option]
		var bonus: Dictionary = bonus_of(int(option.link))
		var row: Dictionary = SOURCE.row("InvokeOption", int(option.option))
		check(int(SOURCE.row("BuffBonus", int(option.link)).get("MinSpellLevel", 0)) == 0 and int(bonus.get("BonusApplicationTargetID", 0)) == int(option.option), label + " is linked by its row")
		check(is_equal_approx(float(bonus.get("Value", 0)) / 1000000.0, float(option.chance)), label + " chance %s" % option.chance)
		check(row.get("BySpellAttack") == false and (bool(row.get("Param4")) if option.has("attacked") else bool(row.get("Param5")) == bool(option.get("on_miss", false)) and bool(row.get("Param4")) == bool(option.get("main_target", false))), label + " normal attack, miss, main target")
		# The option's own material, or the one of the spell it runs.
		var price: Array = [int(row.get("MaterialAmount", 0)), int(row.get("MaterialTypeID", 0))]
		if price[0] == 0 and option.has("waves"):
			var spell: Dictionary = SOURCE.row("SpellClass", int(option.waves[0].get("spell", 0)))
			price = [int(spell.get("SpellMaterialItemAmount", 0)), int(spell.get("SpellMaterialTypeID", 0))]
		check(price[0] == int(option.get("items", {}).values()[0] if option.has("items") else 0), label + " material")
		if option.has("items"): check(catalog.source523.bindings.material_inventory_keys[str(price[1])].inventory_key == option["items"].keys()[0], label + " material name")
		if option.has("multiplier"): check(is_equal_approx(float(row.Param1) / 1000000.0, float(option.multiplier)), label + " multiplier")

func read_value(spell: int, name: String) -> int:
	var value: Variant = ROWS._first(ROWS._bonus_rows(spell), name)
	return int(value) if value != null else 0

func check_waves(entry: Dictionary, option: Dictionary) -> void:
	var waves: Array = option.get("waves", []).duplicate()
	for upgrade: Dictionary in option.get("with", {}).values(): waves.append_array(upgrade.get("waves", []))
	for wave: Dictionary in waves:
		if not wave.has("spell"): continue # its amount is another row, checked by the suite
		var id: int = int(wave.spell)
		var spell: Dictionary = SOURCE.row("SpellClass", id)
		check([read_value(id, "SpellDamageBase"), read_value(id, "SpellDamageDiceNumber"), read_value(id, "SpellDamageDiceSpotCount"), read_value(id, "SpellWeaponBasedDamage") == 1] == [int(wave.base), int(wave.dice), int(wave.sides), bool(wave.get("weapon", false)) or bool(wave.get("weapon_large_max", false))], "%s spell %d damage" % [entry.name, id])
		check(read_value(id, "SpellAttackType") in {"melee":[1], "ranged":[2], "magic":[0, 42]}[wave.get("attack_type", "melee")], "%s spell %d attack type" % [entry.name, id])
		check(int(spell.TargetAreaRadius) == int(wave.get("cells", 0)) and (int(spell.TargetLimitCount) == 0 or int(spell.TargetLimitCount) == int(wave.get("targets", 0))), "%s spell %d area" % [entry.name, id])
		check((int(spell.TargetAreaRadius) == 0 or read_value(id, "ShiftedCircularSectorAngle") == int(wave.get("angle", 0))) and [read_value(id, "SampleTargetMinCount"), read_value(id, "SampleTargetMaxCount")] == wave.get("sample", [0, 0]).map(func(count: Variant) -> int: return int(count)), "%s spell %d sector and sample" % [entry.name, id])
		check(read_value(id, "IgnoreDamageReductionPercent") == int(float(wave.get("ignore_percent", 0)) * 10000.0), "%s spell %d reduction ignore" % [entry.name, id])

func prepare(names: Array, level: int = 90) -> void:
	for child: Node in world.monsters_root.get_children(): child.free()
	world.job_class = job()
	world.level = level
	world.hp = 1000
	world.equipped_items = {"weapon":weapon()}
	skills.clear()
	skills.summons.clear() # clear() alone lets a living one follow
	catalog.learned.clear()
	for name: String in names: catalog.learned[str(catalog.record_for(name).id)] = 1
	skills.toggles.clear()
	world.skill_cooldowns.clear()
	world.active_skill_buffs.clear()
	world.patch523_npc_spells.player_buffs.clear() # 임페리얼 배리어 holds the hands for 4 s
	world._invalidate_equipment_static()

func spawn(offset: Vector2) -> TwilightMonster:
	var actor: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":"검증 대상", "lv":1, "hp":2000000000, "atk":0, "ac":0, "mr":0, "sprite_id":"", "exp":0}, world.player, world, null)
	actor.set_process(false)
	actor.set_physics_process(false)
	actor.global_position = world.player.global_position + offset
	return actor

## HP each of `actors` loses while `act` runs.
func lost(actors: Array, act: Callable) -> Array:
	var before: Array = actors.map(func(actor: TwilightMonster) -> int: return actor.hp)
	act.call()
	return range(actors.size()).map(func(index: int) -> int: return int(before[index]) - int(actors[index].hp))

func fired(key: String) -> int: return int(skills.event_counts.get("proc523:" + key, 0))

## One landed normal attack; the reuse time is skipped unless kept.
func attack(target: TwilightMonster, kind: String = "melee", keep_reuse: bool = false, landed: bool = true) -> void:
	if not keep_reuse: world.skill_cooldowns.clear()
	if not landed:
		skills.trigger_relic_miss(target, kind)
		return
	world._deal_successful_player_hit(target, 1, false, kind, true, false, {}, true)
	world._try_trigger_passives("on_hit", target, kind, true, false)

## Attacks until `key` fires once more; false after `limit`.
func until(key: String, target: TwilightMonster, limit: int = 2000, kind: String = "melee", landed: bool = true) -> bool:
	var before: int = fired(key)
	for i: int in limit:
		attack(target, kind, false, landed)
		if fired(key) > before: return true
	return false

## Whether `count` attacks fire `key` about as often as its chance says.
func rate(key: String, target: TwilightMonster, chance: float, count: int = 4000, kind: String = "melee") -> void:
	var before: int = fired(key)
	for i: int in count: attack(target, kind)
	var seen: int = fired(key) - before
	evidence["rate " + key] = [seen, count]
	check(absf(seen - count * chance) < 5.0 * sqrt(count * chance), "%s fires at %.1f%%: %d of %d" % [key, chance * 100.0, seen, count])

func in_stacks(name: String) -> int:
	var total: int = 0
	for uid: String in world.item_instances:
		if world.item_instances[uid].get("name") == name: total += int(STACK.proof(world, uid).get("remaining", 0))
	return total

## The material as the original shops give it, a receipted stack: each proc
## pays it once and never below zero, in memory like a shot arrow (the
## coalesced save writes it, no save per proc), and a refused payment changes
## nothing and starts nothing. `key` is ON and `cost` its price.
func pays_from_a_stack(key: String, target: TwilightMonster, item: String, cost: int, kind: String = "melee") -> void:
	var amount: int = cost * 3 + cost - 1
	var ids: Array = catalog.source523.bindings.material_inventory_keys.values().filter(func(row: Variant) -> bool: return row is Dictionary and row.get("inventory_key") == item).map(func(row: Dictionary) -> int: return int(row.native_item_id))
	var record: Dictionary = CASH.native_record(world, ids[0]) if not ids.is_empty() else {}
	var granted: Dictionary = STACK.stage_grant(record, amount, world.item_instances, {"kind":"source523_existing_shop_material", "item_class_id":ids[0] if not ids.is_empty() else 0, "inventory_key":item}) if not record.is_empty() else {}
	if not check(bool(granted.get("ok", false)), "%s as its original stack %s: %s" % [item, ids, granted.get("reason", granted.keys())]): return
	var name: String = str(record.name)
	world.inventory.erase(item)
	world.inventory[name] = amount
	world.item_instances = granted.item_instances
	world.mark_ownership_changed()
	world.deferred_save_enabled = true
	world.deferred_save.cancel()
	var written: String = FileAccess.get_md5(world.save_path())
	world.quest_service.save_blocked = true
	world.hud.message_label.text = ""
	check(not until(key, target, 400, kind) and in_stacks(name) == amount and int(world.inventory[name]) == amount, "a refused payment: no proc, nothing taken")
	check(world.hud.message_label.text.is_empty(), "and no shortage told with the material held: " + world.hud.message_label.text)
	world.quest_service.save_blocked = false
	check(not world.deferred_save.pending(), "and nothing to write")
	for left: int in [cost * 3 - 1, cost * 2 - 1, cost - 1]:
		check(until(key, target, 2000, kind) and in_stacks(name) == left and int(world.inventory.get(name, 0)) == left, "%d left: %d, %d" % [left, in_stacks(name), int(world.inventory.get(name, 0))])
	check(not until(key, target, 400, kind) and in_stacks(name) == cost - 1 and int(world.inventory.get(name, 0)) == cost - 1, "too little left: no proc, nothing taken")
	check(world.deferred_save.pending() and FileAccess.get_md5(world.save_path()) == written, "one save later, none per proc")
	world.deferred_save.cancel()
	world.deferred_save_enabled = false
