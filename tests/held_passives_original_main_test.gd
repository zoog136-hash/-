extends SceneTree
## User decision 2026-12-22 "모두 원본대로", second part: the class passives
## whose original effect had no receiver in the game. Actual Main with the
## original pack; expected numbers are read from the original tables here.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const GRANT = preload("res://scripts/loot/patch523_item_inventory.gd")
var world: Node
var skills: RefCounted
var catalog: RefCounted
var target: TwilightMonster
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("HELD_PASSIVE_FAIL: ", label)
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
			skills = world.original_skills
			catalog = skills.catalog
			target = load("res://scenes/Monster.tscn").instantiate()
			world.monsters_root.add_child(target)
			target.setup({"name":"검증 대상","lv":1,"hp":100000000,"atk":3,"ac":0,"mr":0,"sprite_id":"","exp":0}, world.player, world, null)
			target.set_process(false)
			target.set_physics_process(false)
			pack_ran = true
			recovery_armor()
			bash()
			mental_focus()
			double_potion()
			saint_vital()
			dark_eye()
			prime_order()
			valkyrie()
			assassin()
			giga_drive()
			earth_shield()
			unity()
			blood_to_soul()
		world.queue_free()
		for i: int in 4: await process_frame
	print("HELD_PASSIVE_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "held class passives on actual Main")))
	quit(0 if failures.is_empty() else 1)

func reset(job: String, level: int = 90, weapon: String = "") -> void:
	world.job_class = job
	world.level = level
	world.equipped_items.clear()
	if not weapon.is_empty(): world.equipped_items["weapon"] = {"name":"검증 무기", "slot":"weapon", "type":weapon}
	world.equipped_catalog["성물"] = {}
	catalog.learned.clear()
	skills.status.debuffs.erase(target.get_instance_id())
	target.remove_meta("is_player_combatant")
	world._invalidate_equipment_static()

func learn(name: String) -> String:
	var id: String = str(catalog.record_for(name).get("id", ""))
	check(not id.is_empty(), name + " exists")
	catalog.learned[id] = 1
	world._invalidate_equipment_static()
	return id

## Base-stage value of a buff's bonus at `level` (highest bracket reached).
func original(buff_id: int, name: String, level: int = 90, target_id: int = 0) -> float:
	var reached: int = -1
	var value: float = 0.0
	for link: Dictionary in DEF.related("BuffBonus", "BuffClassID", buff_id):
		if int(link.MinSpellLevel) != 0 or int(link.CharacterLevel) > level or int(link.CharacterLevel) < reached: continue
		var bonus: Dictionary = DEF.row("Bonus", int(link.BonusID))
		if str(DEF.row("BonusType", int(bonus.BonusTypeID)).Name) != name or int(bonus.BonusApplicationTargetID) != target_id: continue
		reached = int(link.CharacterLevel)
		value = float(bonus.Value)
	check(reached >= 0, "the original has %s in buff %d" % [name, buff_id])
	return value

func same(got: float, wanted: float, label: String) -> void: check(is_equal_approx(got, wanted), "%s: %s, the original says %s" % [label, got, wanted])

func reduce(percent: float) -> void:
	skills.status.debuffs[target.get_instance_id()] = {"life_id":int(target.get("life_id")), "remaining":600.0,
		"values":{"source_melee_reduction_pct":percent}} if percent > 0.0 else {"life_id":int(target.get("life_id")), "remaining":600.0, "values":{}}

func recovery_armor() -> void:
	for level: int in [80, 82, 90]:
		reset("기사", level)
		learn("리커버리 아머")
		same(catalog.stat("potionPct"), original(52981, "HPPotionIncreasePercent", level) / 10000.0, "리커버리 아머 %% Lv.%d" % level)
		same(catalog.stat("potionFlat"), original(52981, "HPPotionIncreaseStatic", level), "리커버리 아머 flat Lv.%d" % level)
	var with: int = world._source_hp_potion_parameters(100).heal_amount
	catalog.learned.clear()
	check(with - int(world._source_hp_potion_parameters(100).heal_amount) == 35, "a 100 potion heals 20%% + 15 more: %d" % with)

func bash() -> void:
	reset("광전사")
	reduce(30.0)
	var plain: int = skills.target_damage(1000, target, "melee")
	learn("배쉬")
	same(catalog.stat("reductionIgnorePct"), original(61461, "IgnoreDamageReductionPercent") / 10000.0, "배쉬")
	same(catalog.stat("meleeHit") + catalog.stat("referenceReductionIgnore"), 0.0, "배쉬: the made-up numbers are gone")
	check(plain == 700 and skills.target_damage(1000, target, "melee") == 900, "30%% reduction becomes 10%%: %d -> %d" % [plain, skills.target_damage(1000, target, "melee")])
	reduce(0.0)
	check(skills.target_damage(1000, target, "melee") == 1000, "nothing extra without a percent reduction")

func mental_focus() -> void:
	const PASSIVE = preload("res://scripts/loot/patch523_passive_items.gd")
	reset("마법사")
	var gained: Array = []
	for learned: bool in [false, true]:
		if learned: learn("멘탈 포커스")
		world._refresh_equipment_effects()
		world.equipment_effects["source_item_passives"] = {"RegenMP":10}
		var stub := Heavy.new(world, world._carrying_capacity())
		PASSIVE.tick(stub, 30.0)
		gained.append(stub.mp - 1)
		stub.free()
	same(catalog.stat("mpRegenOverWeightPct"), original(52534, "MPRegenOverWeightProbability") / 10000.0, "멘탈 포커스")
	same(catalog.stat("mpRegen"), 0.0, "멘탈 포커스: the made-up MP regeneration is gone")
	same(catalog.stat("magicPenetration"), 5.0, "멘탈 포커스 keeps its unsettled part")
	check(gained == [0, 6], "over half weight 60%% of the regeneration stays: %s" % [gained])

## The carried weight at the limit, everything else from the actual world.
class Heavy extends Node:
	var hp: int = 10
	var mp: int = 1
	var ui_preferences: Dictionary = {"patch523_item_regen_interval_seconds":30.0}
	var source_item_regen_elapsed: float = 0.0
	var equipment_effects: Dictionary = {}
	var original_skills: Variant
	var hud: Variant
	var capacity: float
	func _init(real: Node, most: float) -> void:
		original_skills = real.original_skills
		equipment_effects = real.equipment_effects
		hud = real.hud
		capacity = most
	func _inventory_total_weight() -> float: return capacity
	func _carrying_capacity() -> float: return capacity
	func _effective_max_hp() -> int: return 100
	func _effective_max_mp() -> int: return 100
	func _refresh_combat_hud() -> void: pass
	func _request_deferred_save() -> void: pass

func bag() -> int:
	var total: int = 0
	for entry: Dictionary in world.item_instances.values(): total += int(entry.get(STACK.QUANTITY, 1))
	return total

func drink(item_name: String) -> Array:
	world.item_use_cooldowns = {}
	world.hp = 1
	var before: int = int(world.inventory.get(item_name, 0))
	world._use_healing_item(item_name, 0)
	return [before - int(world.inventory.get(item_name, 0)), world.hp - 1]

func double_potion() -> void:
	reset("광전사")
	world.inventory = {}
	world.item_instances = {}
	var granted: Dictionary = GRANT.stage(world, [{"item_class_id":236, "amount":600, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	if not check(granted.get("ok", false), "potions granted: %s" % str(granted.get("error", ""))): return
	if not check(world._save_game(true, granted.overrides) == OK, "potions saved"): return
	world.inventory = granted.overrides.inventory
	world.item_instances = granted.overrides.item_instances
	var item_name: String = str(world.source_item_record(236).name)
	var plain: Array = []
	for i: int in 20: plain.append(drink(item_name))
	check(plain.all(func(row: Array) -> bool: return row[0] == 1), "without the passive one potion a use: %s" % [plain.slice(0, 5)])
	var most: int = plain.map(func(row: Array) -> int: return row[1]).max()
	var cooldown: float = world.item_use_cooldowns[world.HP_POTION_COOLDOWN_KEY]
	learn("더블 포션")
	same(catalog.stat("dualPotionPct"), original(61381, "DualPotionProbability") / 10000.0, "더블 포션 chance")
	same(catalog.stat("dualPotion236"), original(61381, "DualPotion", 90, 236), "더블 포션 count")
	same(catalog.stat("potionFlat") + catalog.stat("potionPct"), 0.0, "더블 포션: the made-up heal is gone")
	world.rng.seed = 5
	var twice: int = 0
	var wrong: int = 0
	for i: int in 300:
		var row: Array = drink(item_name)
		if row[0] == 2: twice += 1
		if row[0] not in [1, 2] or (row[0] == 1 and row[1] > most + 12) or (row[0] == 2 and row[1] < 150): wrong += 1
		if int(world.inventory.get(item_name, 0)) != bag(): wrong += 1
	evidence["double potion"] = [twice, 300, world.inventory.get(item_name, 0)]
	check(wrong == 0, "every use takes as many potions as it heals, and the stack agrees: %d wrong" % wrong)
	check(twice > 75 and twice < 125, "about 33%%: %d of 300" % twice)
	check(world.item_use_cooldowns.values().all(func(left: float) -> bool: return left <= 0.951), "and nothing else keeps the full second: %s" % [world.item_use_cooldowns])
	same(world.item_use_cooldowns[world.HP_POTION_COOLDOWN_KEY], cooldown * (1.0 - original(61381, "PotionConsumeDelayDecreasePercent") / 1000000.0), "더블 포션 cooldown")
	while int(world.inventory.get(item_name, 0)) > 0:
		if drink(item_name)[0] <= 0: break
	check(not world.inventory.has(item_name) and bag() == 0, "the last potions go to nothing, never below: %s" % [world.inventory])
	check(world._save_game(true) == OK and world.patch523_owner_state_problem.is_empty(), "the game saves after it: " + world.patch523_owner_state_problem)
	check(world._dual_potion_count(236, 1, world.rng) == 1 and world._dual_potion_count(245, 9, world.rng) == 1, "one left, or a potion not on the original list, is one")

func saint_vital() -> void:
	reset("신성검사")
	learn("세인트 바이탈")
	same(catalog.stat("weight"), original(65294, "CarryPlus") / 100.0, "세인트 바이탈 weight")
	same(catalog.stat("hpFlat"), 80.0, "세인트 바이탈 keeps its HP (no original number)")

func dark_eye() -> void:
	reset("암흑기사")
	check(catalog.critical_ignore_chance() == 0.0, "nothing before 다크 아이")
	learn("다크 아이")
	same(catalog.critical_ignore_chance(), original(77172, "InvokeOption", 90, 16482) / 1000000.0, "다크 아이")
	reduce(50.0)
	var full: int = 0
	var half: int = 0
	for i: int in 200:
		var before: int = target.hp
		world._deal_successful_player_hit(target, 1000, true, "melee")
		if before - target.hp > 750: full += 1
		before = target.hp
		world._deal_successful_player_hit(target, 1000, false, "melee")
		if before - target.hp < 750: half += 1
	evidence["dark eye"] = [full, half]
	check(full > 160 and full < 200, "about 90%% of critical hits pass a 50%% reduction: %d of 200" % full)
	check(half == 200, "a hit that is not critical never does: %d of 200" % half)

func prime_order() -> void:
	reset("군주")
	learn("프라임 오더")
	same(catalog.stat("stunResistance"), original(64351, "SpecialResistance", 90, 6) / 10000.0, "프라임 오더 stun resistance")
	same(catalog.stat("damageReduction"), original(64351, "DamageReduction"), "프라임 오더 reduction")

func valkyrie() -> void:
	reset("뇌신", 90, "창")
	var stun: Dictionary = catalog.record_for("썬더 스턴")
	var reach: float = float(catalog.resolve(stun).range)
	var chance: float = skills.status.chance({"status":"stun", "status_chance":0.3}, target, world)
	learn("발키리")
	check(world._current_attack_range_cells() == int(original(70171, "ChangeWeaponAttackRange", 90, 4)), "발키리 spear range: %d" % world._current_attack_range_cells())
	same(catalog.stat("reductionIgnorePct"), original(70171, "IgnoreDamageReductionPercent") / 10000.0, "발키리 ignore")
	same(catalog.stat("stunAccuracy"), original(70171, "HitSpecialResistance", 90, 6) / 10000.0, "발키리 stun")
	same(skills.status.chance({"status":"stun", "status_chance":0.3}, target, world) - chance, 0.05, "발키리 stun chance")
	same(float(catalog.resolve(stun).range) - reach, 32.0 * original(70171, "SpellRangeBonus", 90, 69571), "썬더 스턴 range")
	same(catalog.stat("meleeHit") + catalog.stat("stunHit") + catalog.stat("referenceReach") + catalog.stat("referenceReductionIgnore"), 0.0, "발키리: the made-up numbers are gone")
	world.equipped_items["weapon"]["type"] = "한손검"
	world._invalidate_equipment_static()
	check(world._current_attack_range_cells() == 1, "a sword keeps its range: %d" % world._current_attack_range_cells())

func assassin() -> void:
	for weapon: Array in [["크로우", 9], ["이도류", 8], ["단검", 0]]:
		reset("다크엘프", 90, weapon[0])
		var before: int = world._current_attack_range_cells()
		learn("어쌔신")
		var wanted: int = maxi(before, int(original(68501, "ChangeWeaponAttackRange", 90, weapon[1]))) if weapon[1] > 0 else before
		check(world._current_attack_range_cells() == wanted, "어쌔신 with %s: %d -> %d, the original says %d" % [weapon[0], before, world._current_attack_range_cells(), wanted])
	same(catalog.stat("meleeDamage") + catalog.stat("dg") + catalog.stat("referenceReach"), 0.0, "어쌔신: the made-up numbers are gone")
	same(catalog.stat("pvpDg"), 0.0, "PvP evasion waits for 언케니 닷지(데스티니)")
	learn("언케니 닷지")
	learn("언케니 닷지(데스티니)")
	same(catalog.stat("pvpDg"), original(83611, "PVPMeleeEvasion"), "어쌔신 PvP DG")
	same(catalog.stat("pvpEr"), original(83611, "PVPRangeEvasion"), "어쌔신 PvP ER")
	check(world._pvp_evasion(target, "melee") == 0, "not against a monster")
	target.set_meta("is_player_combatant", true)
	check(world._pvp_evasion(target, "melee") == 10 and world._pvp_evasion(target, "ranged") == 10, "against another player")

func giga_drive() -> void:
	reset("뇌신", 90, "창")
	var flick: Dictionary = catalog.resolve(catalog.record_for("썬더 플릭"))
	check(skills.source_reference_hits(flick) == 2 and not skills._transformed_passes_reduction(flick), "썬더 플릭 alone: %d hits" % skills.source_reference_hits(flick))
	learn("기가 드라이브")
	same(catalog.stat("sp") + catalog.stat("meleeDamage"), 0.0, "기가 드라이브: the made-up numbers are gone")
	flick = catalog.resolve(catalog.record_for("썬더 플릭"))
	check(skills.source_reference_hits(flick) == 3 and skills._transformed_passes_reduction(flick), "with 기가 드라이브 3 hits that pass the reduction: %d" % skills.source_reference_hits(flick))
	for given: Array in [[{"reduction":30, "source_melee_reduction_pct":40}, 1000], [{"reduction":-8}, 1008]]:
		skills.status.debuffs[target.get_instance_id()] = {"life_id":int(target.get("life_id")), "remaining":600.0, "values":given[0]}
		var before: int = target.hp
		world._deal_successful_player_hit(target, 1000, false, "melee", true, true, {"pass_reduction":true})
		var plain: int = before - target.hp
		skills.status.debuffs[target.get_instance_id()].values = {}
		before = target.hp
		world._deal_successful_player_hit(target, 1000, false, "melee", true, true, {"pass_reduction":true})
		check(plain - (before - target.hp) == given[1] - 1000, "a passing hit with %s: %d, without %d" % [given[0], plain, before - target.hp])

func earth_shield() -> void:
	var shield: Dictionary = {"name":"검증 방패", "slot":"offhand", "type":"방패"}
	for row: Array in [["한손검", 95032, 95052], ["활", 59382, 95042]]:
		reset("요정", 90, row[0])
		catalog.schools["요정"] = "earth"
		if row[0] == "활": check(not world._can_equip_offhand(shield), "a bow alone takes no shield")
		learn("어스 실드")
		same(catalog.stat("receivedMeleeReductionPct"), original(row[1], "MeleeDamageReductionPercent") / 10000.0, "어스 실드 melee, " + row[0])
		same(catalog.stat("receivedRangedReductionPct"), original(row[1], "RangeDamageReductionPercent") / 10000.0, "어스 실드 ranged, " + row[0])
		learn("피닉스")
		same(catalog.stat("receivedMeleeReductionPct"), original(row[2], "MeleeDamageReductionPercent") / 10000.0, "with 피닉스 melee, " + row[0])
		same(catalog.stat("receivedRangedReductionPct"), original(row[2], "RangeDamageReductionPercent") / 10000.0, "with 피닉스 ranged, " + row[0])
	same(catalog.stat("physicalReduction") + catalog.stat("rangedReduction") + catalog.stat("referenceArmor"), 0.0, "어스 실드: the made-up numbers are gone")
	check(world._can_equip_offhand(shield), "a bow takes a shield with it")
	world.equipped_items["offhand"] = shield.duplicate()
	world._enforce_shield_weapon_compatibility(true)
	check(not world.equipped_items["offhand"].is_empty(), "and keeps it")
	catalog.schools["요정"] = "water"
	world._invalidate_equipment_static()
	same(catalog.stat("receivedMeleeReductionPct"), 0.0, "only with the earth element")
	world._enforce_shield_weapon_compatibility(true)
	check(world.equipped_items["offhand"].is_empty(), "another element takes the shield off")

func unity() -> void:
	reset("신성검사")
	learn("유니티")
	for link: Dictionary in DEF.related("SpellBonus", "SpellClassID", int(catalog.source523.bindings.skills["lmref_35d2b9f657ded45c"].spell_id)):
		var bonus: Dictionary = DEF.row("Bonus", int(link.BonusID))
		if int(link.ID) == 498402: same(catalog.stat("xpBonus"), float(bonus.Value) / 10000.0, "유니티 alone")

func blood_to_soul() -> void:
	reset("요정")
	var skill: Dictionary = catalog.record_for("블러드 투 소울")
	var before: Dictionary = catalog.resolve(skill)
	check(int(before.hp) == int(DEF.row("SpellClass", 349).HPCost) and int(before.mana) == 96, "블러드 투 소울 alone: HP %s, MP %s" % [before.hp, before.mana])
	learn("엘리멘탈 마스터")
	var after: Dictionary = catalog.resolve(skill)
	check(int(after.hp) == int(DEF.row("SpellClass", 71368).HPCost) and int(after.mana) == 130, "with 엘리멘탈 마스터: HP %s, MP %s, the original says 120 and 130" % [after.hp, after.mana])
	check(int(catalog.resolve(skill).hp) == int(after.hp) and after.cooldown == before.cooldown, "the rest stays")
