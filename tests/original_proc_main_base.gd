extends SceneTree
## Shared part of the tests/original_proc_*_main_test.gd suites: actual Main
## with the original pack, and data/skills/original_procs523.json against the
## original rows it names.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PROCS = preload("res://scripts/skills/original_procs523.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const ROWS = preload("res://scripts/skills/stackable_spell523.gd")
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
			skills = world.original_skills
			catalog = skills.catalog
			procs = skills.original_procs
			pack_ran = true
			world._clear_monsters()
			for id: String in skill_ids(): original_rows(id)
			cases()
		world.queue_free()
		for i: int in 4: await process_frame
	print(marker() + "_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "original procs on actual Main")))
	quit(0 if failures.is_empty() else 1)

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
			for cast: Variant in option.casts: check(read_value(int(cast), "SpellStackCount") == int(option.every) and read_value(int(cast), "SpellStackSpellClassID") == int(option.waves[0].spell), "%s: every %d casts of %d" % [entry.name, option.every, cast])
			continue
		var label: String = "%s InvokeOption %d" % [entry.name, option.option]
		var bonus: Dictionary = bonus_of(int(option.link))
		var row: Dictionary = SOURCE.row("InvokeOption", int(option.option))
		check(int(SOURCE.row("BuffBonus", int(option.link)).get("MinSpellLevel", 0)) == 0 and int(bonus.get("BonusApplicationTargetID", 0)) == int(option.option), label + " is linked by its row")
		check(is_equal_approx(float(bonus.get("Value", 0)) / 1000000.0, float(option.chance)), label + " chance %s" % option.chance)
		check(row.get("BySpellAttack") == false and (bool(row.get("Param4")) if option.has("attacked") else bool(row.get("Param5")) == bool(option.get("on_miss", false)) and bool(row.get("Param4")) == bool(option.get("main_target", false))), label + " normal attack, miss, main target")
		check(int(row.get("MaterialAmount", 0)) == int(option.get("items", {}).values()[0] if option.has("items") else 0), label + " material")
		if option.has("items"): check(catalog.source523.bindings.material_inventory_keys[str(int(row.MaterialTypeID))].inventory_key == option["items"].keys()[0], label + " material name")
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
	catalog.learned.clear()
	for name: String in names: catalog.learned[str(catalog.record_for(name).id)] = 1
	skills.toggles.clear()
	world.skill_cooldowns.clear()
	world.active_skill_buffs.clear()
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
