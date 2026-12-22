extends SceneTree
## User decision 2026-12-22 "원본대로": a 2단 가속 potion and a class speed
## passive share the original non-overlap BuffGroup 28, so only the passive
## (BuffGroupPriority 2 over 1) counts, and the potion is refused and kept
## (original item-use error 74). Actual Main with the original pack.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const GRANT = preload("res://scripts/loot/patch523_item_inventory.gd")
## class -> [2단 potion ItemClass, its BuffClass, the class speed passive].
const CLASSES: Dictionary = {"기사":[335,41,""], "군주":[317,43,"브레이브 스피드"], "요정":[321,42,"엘리멘탈 스피드"], "광전사":[335,41,"퀵 스피드"],
	"암흑기사":[335,41,"다크 러쉬"], "신성검사":[335,41,"세인트 브레이브"], "사신":[335,41,"고스트 스텝"], "뇌신":[335,41,"플라즈마 부스트"], "마검사":[335,41,"에테르 부스트"]}
var world: Node
var catalog: RefCounted
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SPEED_GROUP_FAIL: ", label)
	return ok

func run() -> void:
	if PRESENCE.definitions():
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		for i: int in 6: await process_frame
		if check(QA.enter_game(world, "광전사"), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			world.background_transactions_enabled = false
			catalog = world.original_skills.catalog
			pack_ran = true
			for job: String in CLASSES: speeds(job)
			other_groups()
			moments()
			auto_use()
			await reload()
		world.queue_free()
		for i: int in 4: await process_frame
	print("SPEED_GROUP_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "one speed buff of the 2단 group on actual Main")))
	quit(0 if failures.is_empty() else 1)

## [move, attack, cooldown] percent the character has now.
func now() -> Array:
	world._invalidate_equipment_static()
	return [snappedf((world._effective_move_speed_multiplier() - 1.0) * 100.0, 0.001), snappedf(world._effective_attack_speed_bonus_percent(), 0.001), snappedf((1.0 - world._skill_cooldown_factor()) * 100.0, 0.001)]

func original(buff_id: int) -> Array:
	var found: Dictionary = {}
	for link: Dictionary in DEF.related("BuffBonus", "BuffClassID", buff_id):
		if int(link.MinSpellLevel) != 0: continue
		var bonus: Dictionary = DEF.row("Bonus", int(link.BonusID))
		found[str(DEF.row("BonusType", int(bonus.BonusTypeID)).Name)] = float(bonus.Value) / 10000.0
	return [found.get("MoveSpeedBonus", 0.0), found.get("AttackSpeedBonus", 0.0), found.get("CastSpeedBonus", 0.0)]

func less(a: Array, b: Array) -> Array: return [snappedf(a[0] - b[0], 0.001), snappedf(a[1] - b[1], 0.001), snappedf(a[2] - b[2], 0.001)]

func reset(job: String) -> void:
	world.job_class = job
	world.level = 90
	world.equipped_items.clear()
	world.equipped_items["weapon"] = {"name":"검증 무기", "slot":"weapon", "type":{"사신":"사이드", "마검사":"마검", "요정":"활", "뇌신":"창"}.get(job, "한손검")}
	catalog.learned.clear()
	world.active_item_buffs = {}
	world.item_use_cooldowns = {}
	world._invalidate_equipment_static()

func grant(id: int, amount: int) -> String:
	var staged: Dictionary = GRANT.stage(world, [{"item_class_id":id, "amount":amount, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok", false) and world._save_game(true, staged.overrides) == OK, "item %d granted" % id): return ""
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	return str(world.source_item_record(id).name)

func drink(item: String) -> int:
	world.item_use_cooldowns = {}
	world.hud.message_label.text = ""
	var before: int = int(world.inventory.get(item, 0))
	world._on_inventory_item_activated(item)
	return before - int(world.inventory.get(item, 0))

func speeds(job: String) -> void:
	reset(job)
	var given: Array = CLASSES[job]
	var item: String = grant(given[0], 3)
	if item.is_empty(): return
	var bare: Array = now()
	check(drink(item) == 1, "%s drinks its 2단 potion before the passive" % job)
	var potion: Array = less(now(), bare)
	check(potion == original(given[1]), "%s, potion alone: %s, the original says %s" % [job, potion, original(given[1])])
	var row: Dictionary = {"potion":potion}
	if given[2] != "":
		world.active_item_buffs = {}
		catalog.learned[str(catalog.record_for(given[2]).id)] = 1
		var passive: Array = less(now(), bare)
		row["passive"] = passive
		check(passive.any(func(value: float) -> bool: return value > 0.0), "%s has its passive speed: %s" % [job, passive])
		var used: int = drink(item)
		var both: Array = less(now(), bare)
		row["both"] = both
		row["used"] = used
		if job == "군주":
			check(used == 1 and both == [25.0, 30.0, 25.0], "군주: another group, still added: %s" % [both])
		else:
			check(used == 0 and world.active_item_buffs.is_empty() and world.hud.message_label.text.contains("우선순위가 높은 버프"), "%s: the potion is refused and kept (%d used, %s)" % [job, used, world.hud.message_label.text])
			check(both == passive, "%s: only the passive counts: %s, not %s" % [job, both, passive])
	evidence[job] = row

## 1단 and 3단 are other groups.
func other_groups() -> void:
	reset("광전사")
	catalog.learned[str(catalog.record_for("퀵 스피드").id)] = 1
	var before: Array = now()
	var green: String = grant(380, 1)
	var pearl: String = grant(887, 1)
	check(drink(green) == 1 and less(now(), before)[1] == 25.0, "초록 물약 still adds 25: %s" % [less(now(), before)])
	check(drink(pearl) == 1 and less(now(), before)[1] == 35.0, "드래곤의 진주 still adds 10: %s" % [less(now(), before)])

## The player's own multipliers, which the movement and attacks use, without
## what the character has bare (weapon mastery).
var bare_attack: float = 0.0
func live() -> Array: return [snappedf(float(world.player.get("equipment_move_speed_multiplier")), 0.001), snappedf(float(world.player.get("attack_speed_multiplier")) - bare_attack, 0.001)]

func moments() -> void:
	reset("광전사")
	world.gold = 10000000
	bare_attack = now()[1] / 100.0
	var item: String = grant(335, 2)
	drink(item)
	check(live() == [1.25, 1.25], "the potion runs: %s" % [live()])
	var id: String = str(catalog.record_for("퀵 스피드").id)
	var book: String = str(catalog.record_for("퀵 스피드").book_name)
	world.inventory[book] = 1
	check(catalog.learn(id) and int(catalog.learned.get(id, 0)) == 1, "퀵 스피드 is learned from its book: %s" % world.hud.message_label.text)
	check(live() == [1.3, 1.3], "learned with the potion running, only the passive: %s" % [live()])
	check(world.active_item_buffs.size() == 1, "the running potion stays until it ends")
	# The passive going away gives the running potion back, and the other way.
	catalog.learned.erase(id)
	world._invalidate_equipment_static()
	world._refresh_speed_modifiers()
	check(live() == [1.25, 1.25], "without the passive the potion counts again: %s" % [live()])
	catalog.learned[id] = 1
	world._invalidate_equipment_static()
	world._refresh_speed_modifiers()
	check(live() == [1.3, 1.3], "and with it only the passive: %s" % [live()])
	world.active_item_buffs = {}
	world._refresh_speed_modifiers()
	check(live() == [1.3, 1.3], "the potion ending changes nothing: %s" % [live()])

func auto_use() -> void:
	for learned: bool in [false, true]:
		reset("광전사")
		if learned: catalog.learned[str(catalog.record_for("퀵 스피드").id)] = 1
		var item: String = grant(335, 5)
		var first: int = int(world.inventory[item])
		world.quickslots.fill({})
		world.quickslots[0] = {"kind":"item", "id":item, "auto":true}
		for i: int in 40:
			world.item_use_cooldowns = {}
			world._run_auto_item_quickslots(1.0)
		var used: int = first - int(world.inventory.get(item, 0))
		evidence["auto, passive %s" % learned] = used
		check(used == (0 if learned else 1), "AUTO with the passive %s drinks %d" % [learned, used])

func reload() -> void:
	reset("광전사")
	var item: String = grant(335, 2)
	drink(item)
	var held: int = int(world.inventory[item])
	catalog.learned[str(catalog.record_for("퀵 스피드").id)] = 1
	check(world._save_game(true) == OK, "saved with a running potion and the passive")
	world._load_game(true)
	await QA.wait_for_aden_source(self, world)
	# The reloaded character's own bare attack speed, then its loaded state.
	var loaded: Array = [float(world.player.get("equipment_move_speed_multiplier")), float(world.player.get("attack_speed_multiplier"))]
	var learned: Dictionary = catalog.learned.duplicate()
	var buffs: Dictionary = world.active_item_buffs
	catalog.learned.clear()
	world.active_item_buffs = {}
	bare_attack = now()[1] / 100.0
	catalog.learned = learned
	world.active_item_buffs = buffs
	world._invalidate_equipment_static()
	var got: Array = [snappedf(loaded[0], 0.001), snappedf(loaded[1] - bare_attack, 0.001)]
	check(world.active_item_buffs.size() == 1 and got == [1.3, 1.3], "after reconnecting only the passive: %s, %d buff" % [got, world.active_item_buffs.size()])
	check(drink(item) == 0 and int(world.inventory.get(item, 0)) == held, "and the potion is still refused")
