extends SceneTree
## Worn numbers of the original 523 data on actual Main with the original pack:
## 지배석 slots 2 and 3, weapon-type rows, 성배, 생명, 마법 관통, 성장 스톤,
## 최대 HP %, regeneration above half weight, 야히의 반지 and the always-on haste
## of 에바의 방패 / 광전사의 도끼. Expected values are read from the tables.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const GRANT = preload("res://scripts/loot/patch523_item_inventory.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const LIMIT = preload("res://scripts/loot/current523_equip_group_limit.gd")
const WEIGHT := "검증 무게"
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RULES523_WORN_FAIL: ", label)
	return ok

func same(got: float, wanted: float, label: String) -> void: check(absf(got - wanted) < 0.0001, "%s: %s, the original says %s" % [label, got, wanted])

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
			pack_ran = true
			stones()
			weapon_types()
			grails()
			life()
			magic_pierce()
			status_hits()
			growth_stone()
			maximum_hp()
			weight()
			weight_buffs()
			haste()
			yahi()
			kept_sums()
			hot_path()
			await old_save()
		world.queue_free()
		for i: int in 4: await process_frame
	print("RULES523_WORN_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "worn original numbers on actual Main")))
	quit(0 if failures.is_empty() else 1)

## Value of an item's ItemBonus rows of one BonusType (application 0, or `target`).
func row(id: int, type: String, target: int = 0) -> float:
	var total: float = 0.0
	for link: Dictionary in DEF.related("ItemBonus", "ItemClassID", id):
		var bonus: Dictionary = DEF.row("Bonus", int(link.BonusID))
		if str(DEF.row("BonusType", int(bonus.BonusTypeID)).Name) == type and int(bonus.BonusApplicationTargetID) == target: total += float(bonus.Value)
	check(total > 0.0, "#%d has a %s row" % [id, type])
	return total

func bare(job: String = "기사", level: int = 95) -> void:
	world.job_class = job
	world.level = level
	for slot: String in world.equipped_items: world.equipped_items[slot] = {}
	for category: String in world.equipped_catalog: world.equipped_catalog[category] = {}
	world.domination_stones.state.slots = ["", ""]
	world.active_item_buffs = {}
	world.active_skill_buffs = {}
	world.item_use_cooldowns = {}
	world.inventory = {}
	world.item_instances = {}
	world._invalidate_equipment_static()
	world._refresh_speed_modifiers()

func grant(id: int, enchant: int = 0) -> String:
	var before: Dictionary = world.item_instances.duplicate()
	var done: bool = GRANT.commit(world, [{"item_class_id":id, "amount":1, "bless_raw":1, "enchant":enchant}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	for uid: String in world.item_instances:
		if not before.has(uid): return uid
	check(false, "#%d granted (%s)" % [id, done])
	return ""

func wear(id: int, enchant: int = 0, slot: String = "") -> String:
	var uid: String = grant(id, enchant)
	if uid.is_empty(): return ""
	var record: Dictionary = world.item_instances[uid].record
	var classes: Array = FIELDS.full(record).get("source_class_names", [])
	if not classes.is_empty() and not classes.has(world.job_class): world.job_class = str(classes[0])
	world._equip_or_acquire_item(record, false, uid, slot)
	check(world._is_instance_equipped(uid), "#%d is worn by %s: %s" % [id, world.job_class, world.hud.message_label.text])
	return uid

func take_off(uid: String) -> void:
	for slot: String in world.equipped_items:
		if str(world.equipped_items[slot].get("instance_id", "")) == uid: world.equipped_items[slot] = {}
	world._invalidate_equipment_static()
	world._refresh_speed_modifiers()

func sheet() -> Dictionary:
	var out: Dictionary = {}
	var stats: Dictionary = world._character_stats_snapshot()
	for key: String in stats:
		if stats[key] is int or stats[key] is float: out[key] = float(stats[key])
	out.erase("inventory_weight")
	out["max_hp"] = world._effective_max_hp()
	out["sp"] = world._spell_power_stat()
	out["exp"] = world._experience_multiplier()
	out["pve_reduction"] = world._equipment_inven_sum("pve_damage_reduction")
	out["cast"] = world._skill_cooldown_factor()
	world._refresh_equipment_effects()
	for key: String in world.equipment_effects.source_item_passives: out["passive_" + key] = float(world.equipment_effects.source_item_passives[key])
	for kind: String in ["melee", "ranged", "magic"]:
		out[kind + "_hit"] = world.call("_%s_accuracy_stat" % kind)
		out[kind + "_damage"] = world.call("_%s_damage_stat" % kind)
		out[kind + "_ignore"] = world._damage_reduction_ignore(kind)
		out[kind + "_ignore_pct"] = world._damage_reduction_ignore_percent(kind)
	return out

func change(a: Dictionary, b: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: String in b:
		if absf(float(b[key]) - float(a.get(key, 0.0))) > 0.0001: out[key] = snappedf(float(b[key]) - float(a.get(key, 0.0)), 0.001)
	return out

## Every kind of stone gives the same in the three slots, and three stones add up.
func stones() -> void:
	bare()
	var best: Dictionary = {}
	var items: Dictionary = world.domination_stones.contract().get("items", {})
	for id: int in items:
		var info: Dictionary = items[id]
		if not best.has(info.group) or int(info.grade) > int(items[best[info.group]].grade): best[info.group] = id
	check(best.size() >= 10, "stone kinds: %d" % best.size())
	for group: Variant in best:
		bare()
		var id: int = best[group]
		var uid: String = grant(id)
		if uid.is_empty(): continue
		var before: Dictionary = sheet()
		var seen: Array = []
		for index: int in 3:
			check(world.domination_stones.equip(uid, index).get("ok", false), "#%d goes in slot %d" % [id, index + 1])
			seen.append(change(before, sheet()))
			world.domination_stones.unequip(index)
			world._invalidate_equipment_static()
		check(seen[0] == seen[1] and seen[0] == seen[2], "%s #%d gives the same in every slot: %s" % [items[id].get("name", ""), id, seen])
	bare()
	var damage: float = row(323783, "MeleeDamage")
	var base: Dictionary = sheet()
	for index: int in 3: check(world.domination_stones.equip(grant(323783), index).get("ok", false), "오만의 지배석 %d" % (index + 1))
	same(sheet().melee_damage - base.melee_damage, damage * 3.0, "three 오만의 지배석, melee damage")
	evidence["오만의 지배석 x3"] = change(base, sheet())
	bare()
	base = sheet()
	world.domination_stones.equip(grant(323813), 1)
	same(sheet().str - base.str, row(323813, "Strength"), "질투의 지배석 in slot 2, STR")

func type_row(item: int, weapon_type: int, type: String) -> float:
	for link: Dictionary in DEF.related("ItemAdditionalWeaponTypeBonus", "ItemClassID", item):
		var bonus: Dictionary = DEF.row("Bonus", int(link.BonusID))
		if int(link.WeaponTypeID) == weapon_type and str(DEF.row("BonusType", int(bonus.BonusTypeID)).Name) == type and int(bonus.BonusApplicationTargetID) == 0: return float(bonus.Value)
	check(false, "#%d has a %s row for weapon type %d" % [item, type, weapon_type])
	return 0.0

## The item's weapon-type rows: what the item adds with the weapon minus what
## it adds without one.
func typed(weapon: int, item: int) -> Array:
	bare()
	var without: Dictionary = sheet()
	var uid: String = wear(item)
	var alone: Dictionary = change(without, sheet())
	take_off(uid)
	bare()
	var held: String = wear(weapon)
	var type: int = int(world.equipped_items.weapon.get("source_weapon_type_id", 0))
	if type <= 0: type = preload("res://scripts/cards/polymorph_weapon_limit523.gd").weapon_type_id(world.equipped_items.weapon)
	var job: String = world.job_class
	var before: Dictionary = sheet()
	wear(item)
	check(world._is_instance_equipped(held), "#%d with #%d (%s, %s)" % [item, weapon, job, world.job_class])
	var together: Dictionary = change(before, sheet())
	var extra: Dictionary = {}
	for key: String in together: extra[key] = float(together[key]) - float(alone.get(key, 0.0))
	evidence["#%d + #%d" % [item, weapon]] = extra
	return [type, extra]

func weapon_types() -> void:
	var sword: Array = typed(3052, 263168)
	same(sword[1].get("str", 0.0), type_row(263168, sword[0], "Strength"), "에이르의 결의 + 일본도 STR")
	# STR adds to melee damage too: the same change without the row's STR.
	bare(); wear(3052)
	var plain: float = sheet().melee_damage
	world.str_stat += int(type_row(263168, sword[0], "Strength"))
	var by_strength: float = sheet().melee_damage - plain
	world.str_stat -= int(type_row(263168, sword[0], "Strength"))
	same(sword[1].get("melee_damage", 0.0), type_row(263168, sword[0], "MeleeDamage") + by_strength, "에이르의 결의 + 일본도 melee damage")
	var bow: Array = typed(451, 139951)
	same(bow[1].get("dex", 0.0), type_row(139951, bow[0], "Dexterity"), "이실로테의 보호 + 활 DEX")
	same(bow[1].get("ranged_hit", 0.0), type_row(139951, bow[0], "RangeHit") + bow[1].get("dex", 0.0), "이실로테의 보호 + 활 ranged hit (with its DEX)")
	var staff: Array = typed(487, 328364)
	same(staff[1].get("sp", 0.0), type_row(328364, staff[0], "SpellPower"), "글루딘의 환희 + 지팡이 SP")
	staff = typed(487, 245728)
	same(staff[1].get("int", 0.0), type_row(245728, staff[0], "Intelligence"), "아덴의 명예 + 지팡이 INT")
	same(-staff[1].get("cast", 0.0) * 100.0, type_row(245728, staff[0], "CastSpeedBonus") / 10000.0, "아덴의 명예 + 지팡이 cast speed")

func grails() -> void:
	for copies: int in [1, 2]:
		bare()
		world.unconfirmed523.advance_time()
		world.item_possession523.refresh_carried()
		var before: Dictionary = sheet()
		var melee: float = 0.0
		for i: int in copies: grant(338438); grant(338458)
		world.unconfirmed523.advance_time()
		world.item_possession523._carry_ms = -100000
		world._invalidate_equipment_static()
		var gained: Dictionary = change(before, sheet())
		evidence["성배 x%d" % copies] = gained
		same(gained.get("max_hp", 0.0), row(338438, "HPPlus") * copies, "기부의 성배 x%d max HP" % copies)
		same(gained.get("melee_damage", 0.0), row(338458, "MeleeDamage") * copies, "헌신의 성배 x%d melee damage" % copies)
		same(gained.get("exp", 0.0) * 100.0, (row(338438, "ExperienceAdditionPercent") + row(338458, "ExperienceAdditionPercent")) * copies / 10000.0, "both 성배 x%d exp" % copies)

func life() -> void:
	bare()
	var before: float = world.original_skills.stat("lfe")
	wear(292562)
	same(world.original_skills.stat("lfe") - before, row(292562, "KarmaLife"), "생명의 반지 LFE")
	bare("마검사")
	before = world.original_skills.stat("lfe")
	wear(362481)
	same(world.original_skills.stat("lfe") - before, row(362481, "KarmaLife"), "기르타스의 룬소드 LFE")
	world.active_skill_buffs["검증"] = {"skill_id":"검증", "skill_stats":{"lfe":100}}
	same(world.original_skills.stat("lfe"), float(DEF.row("ConstantData", 52701).Value), "LFE stops at MaxLifeAttribute")

func pierced() -> float: return 100000.0 - float(world.card_collections.magic_resistance_after_pierce(100000))

func magic_pierce() -> void:
	bare("마법사")
	var before: float = pierced()
	wear(487)
	same((pierced() - before) / 1000.0, row(487, "PierceMagicShieldPercent"), "제로스의 지팡이 마법 관통")
	wear(650)
	same((pierced() - before) / 1000.0, row(487, "PierceMagicShieldPercent") + row(650, "PierceMagicShieldPercent"), "with 현자의 목걸이")
	bare("마법사")
	wear(487)
	var both: float = pierced()
	wear(298048)
	same((pierced() - both) / 1000.0, type_row(298048, preload("res://scripts/cards/polymorph_weapon_limit523.gd").weapon_type_id(world.equipped_items.weapon), "PierceMagicShieldPercent"), "말하는 섬의 마력 with a staff")
	bare("마법사")
	before = pierced()
	wear(140721, 10)
	same((pierced() - before) / 1000.0, row(140721, "PierceMagicShieldPercent") + float(DEF.row("Bonus", int(DEF.row("ItemEnchantBonus", 108001).BonusID)).Value), "영웅의 빛나는 지식 견갑 +10")
	bare("마법사")
	before = pierced()
	var card: Dictionary = {}
	for record: Dictionary in world.catalog_db.get("성물", []):
		if int(record.get("source_card_id", 0)) == 24764: card = record
	if check(not card.is_empty(), "마리엘라의 지팡이 card"):
		var owned: Dictionary = world.card_draw_fusion.owned.get("성물", {})
		var id: String = preload("res://scripts/card_draw_fusion.gd").card_id(card)
		owned[id] = true
		world.card_draw_fusion.owned["성물"] = owned
		world.equipped_catalog["성물"] = card
		world._invalidate_equipment_static()
		same((pierced() - before) / 1000.0, 1.0, "마리엘라의 지팡이 card")
		owned.erase(id)
	# The half elixir's own points, by the same rule and once.
	bare("마법사")
	before = pierced()
	if check(world.half_elixir.link_bundled().get("ok", false), "하프 엘릭서 source"):
		var elixir: Dictionary = world.half_elixir.state.duplicate(true)
		var data: Variant = world.half_elixir.source_for(elixir)
		var points: Dictionary = elixir.duplicate(true)
		var wanted: float = 0.0
		for pair: String in data.pairs:
			if data.enabled("HalfElixir", pair) or str(points.context).is_empty(): points.context = pair
		points.points = 200
		for id: String in data.profile(points.context):
			if str(data.rules[id].type) == "PierceMagicShieldPercent":
				points.allocations[id] = 2
				wanted += 2.0 * float(data.rules[id].bonus.Value)
		before = pierced()
		world.half_elixir.accept(points)
		check(wanted > 0.0, "하프 엘릭서 has 마법 관통 points: %s" % [points.allocations])
		same((pierced() - before) / 1000.0, wanted, "하프 엘릭서 마법 관통")
		world.half_elixir.accept(elixir)
	bare()
	var pvp: float = world._pvp_stat("pvp_reduction_ignore_pct")
	wear(286641)
	same(world._pvp_stat("pvp_reduction_ignore_pct") - pvp, row(286641, "IgnorePVPDamageReductionPercent") / 10000.0, "발록의 핏빛 망토 PvP ignore %")
	evidence["마법 관통"] = "staff, necklace, weapon type, enchant, card"

## 글루딘의 환희: +5% of the player's stun, silence, hold and fear hits.
func status_hits() -> void:
	bare()
	world.max_hp = 100000
	world.hp = 100000
	var target: TwilightMonster = TwilightMonster.new()
	target.monster_level = 90
	var status: Object = world.original_skills.status
	var skill: Callable = func(kind: String) -> Dictionary: return {"id":"test", "status":kind, "status_chance":0.4}
	var before: Dictionary = {}
	for kind: String in ["stun","silence","hold","fear","slow","poison","bleed"]: before[kind] = status.chance(skill.call(kind), target, world)
	var stats: Dictionary = world._character_stats_snapshot()
	wear(328364)
	var scale: float = 1.0 + row(328364, "HitSpecialResistanceScale", 14) / 1000000.0
	same(scale, 1.05, "글루딘의 환희 상태 이상 적중 증폭")
	for kind: String in before: same(status.chance(skill.call(kind), target, world), before[kind] * (scale if kind in ["stun","silence","hold","fear"] else 1.0), "글루딘의 환희 and %s" % kind)
	var bounded: Dictionary = skill.call("stun").merged({"status_chance_bounds":[0.05,0.4]})
	same(status.chance(bounded, target, world), 0.4, "the skill's own original Max still holds")
	var worn: Dictionary = world._character_stats_snapshot()
	for kind: String in ["stun","silence","hold","fear"]: same(worn[kind + "_accuracy"], roundi(float(stats[kind + "_accuracy"]) * scale), "%s accuracy on the character sheet" % kind)
	bare()
	same(status.chance(skill.call("stun"), target, world), before.stun, "taken off again")
	target.free()

func growth_stone() -> void:
	bare()
	var charge: int = world._amount_with_ainhasad_charge_bonuses(1000)
	var adena: float = world._equipped_numeric_sum("adena_drop_pct")
	wear(333164)
	same(world._equipped_numeric_sum("adena_drop_pct") - adena, row(333164, "IncreaseNpcItemDropAmount"), "군터의 성장 스톤 아데나 드롭량")
	same((world._amount_with_ainhasad_charge_bonuses(1000) - charge) / 10.0, row(333164, "EinasadBlessAbsolutePercent"), "군터의 성장 스톤 축복 충전")

	bare()
	adena = world._equipped_numeric_sum("adena_drop_pct")
	wear(369102)
	same(world._equipped_numeric_sum("adena_drop_pct") - adena, row(369102, "IncreaseNpcItemDropAmount", 26), "찬란한 고대 목걸이 아데나 드롭량")

func maximum_hp() -> void:
	bare()
	world.max_hp = 10000
	var before: int = world._effective_max_hp()
	wear(245728)
	check(world._effective_max_hp() == int(round(before * (1.0 + row(245728, "HPPlusPercent") / 100.0))), "아덴의 명예 max HP: %d -> %d" % [before, world._effective_max_hp()])
	evidence["아덴의 명예 max HP"] = [before, world._effective_max_hp()]

func load_to(part: float) -> void:
	world.inventory.erase(WEIGHT)
	var more: int = int(ceil((world._carrying_capacity() * part - world._inventory_total_weight()) / 3.0))
	if more > 0: world.inventory[WEIGHT] = more
	world._invalidate_equipment_static()
	world._refresh_equipment_effects()

## HP and MP one 30-second recovery gives. The natural MP recovery of WIS and
## level (stat_effects523) has its own 15-second clock: held back unless asked.
func recovered(natural: bool = false) -> Array:
	world.hp = 1
	world.mp = 0
	world.source_item_regen_elapsed = 0.0
	world.hp_recovery_elapsed = 0.0
	world.mp_recovery_elapsed = 0.0
	world.natural_mp_elapsed = 0.0 if natural else -1000.0
	world._tick_catalog_recovery(30.0)
	return [world.hp - 1, world.mp]

func weight() -> void:
	bare("마법사")
	world.max_mp = 10000
	wear(479, 10)
	load_to(0.3)
	var light: Array = recovered()
	load_to(0.6)
	var heavy: Array = recovered()
	evidence["명상의 지팡이 +10 MP at 30%, 60%"] = [light[1], heavy[1]]
	check(light[1] > row(479, "RegenMP") and heavy[1] == 0, "명상의 지팡이 +10 stops above half weight, its rank part too: %s, %s" % [light, heavy])
	bare("마법사")
	wear(530)
	load_to(0.3)
	light = recovered()
	load_to(0.6)
	heavy = recovered()
	evidence["리치 로브 MP at 30%, 60%"] = [light[1], heavy[1]]
	same(light[1], row(530, "RegenMP"), "리치 로브 MP under half weight")
	same(heavy[1], floorf(row(530, "RegenMP") * row(530, "MPRegenOverWeightProbability") / 1000000.0), "리치 로브 keeps 20%% above half weight")
	# Both sources together. The kept share is of the character's MP recovery
	# (DescData 434874 "술자의 MP회복량 중 일부 회복"), natural part included.
	var natural: int = 2 * int(world._character_stats_snapshot().mp_regen)
	var both: Array = [recovered(true)[1]]
	load_to(0.3)
	both.push_front(recovered(true)[1])
	check(natural > 0 and both == [light[1] + natural, heavy[1] + int(floorf(natural * row(530, "MPRegenOverWeightProbability") / 1000000.0))], "리치 로브 and the natural MP %d of 30 s: %s, alone %s, %s" % [natural, both, light[1], heavy[1]])
	# A worn card's AbsoluteRegenMP has no weight limit (마법인형 아이리스).
	bare("마법사")
	var doll: Dictionary = {}
	for record: Dictionary in world.catalog_db.get("마법인형", []):
		if int(record.get("source_card_id", 0)) == 392: doll = record
	if check(not doll.is_empty(), "아이리스 card"):
		var owned: Dictionary = world.card_draw_fusion.owned.get("마법인형", {})
		var id: String = preload("res://scripts/card_draw_fusion.gd").card_id(doll)
		owned[id] = true
		world.card_draw_fusion.owned["마법인형"] = owned
		world.equipped_catalog["마법인형"] = doll
		var wanted: float = 0.0
		for link: Dictionary in DEF.related("BuffBonus", "BuffClassID", int(DEF.row("BuffCard", 392).BuffClassID)):
			var bonus: Dictionary = DEF.row("Bonus", int(link.BonusID))
			if str(DEF.row("BonusType", int(bonus.BonusTypeID)).Name) == "AbsoluteRegenMP": wanted += float(bonus.Value)
		load_to(0.6)
		heavy = recovered()
		check(wanted > 0.0 and heavy[1] == int(wanted), "아이리스 keeps its AbsoluteRegenMP %s above half weight: %s" % [wanted, heavy])
		owned.erase(id)
	# A collection's RegenHP/RegenMP and its AbsoluteRegenMP share the tick.
	bare("마법사")
	load_to(0.6)
	world.equipment_effects.hp_tick_amount = 9
	world.equipment_effects.hp_tick_always = 4
	world.equipment_effects.mp_tick_amount = 7
	world.equipment_effects.mp_tick_always = 3
	check(recovered() == [4, 3], "above half weight only the absolute part is paid: %s" % [recovered()])
	load_to(0.3)
	world.equipment_effects.hp_tick_amount = 9
	world.equipment_effects.mp_tick_amount = 7
	check(recovered() == [9, 7], "below it all of it: %s" % [recovered()])

## HP and MP ten recovery steps of the running item buff give.
func buff_recovered(buff: Dictionary) -> Array:
	world.hp = 1
	world.mp = 0
	buff.tick_elapsed = 0.0
	buff.remaining = 100000.0
	world._tick_item_buffs(float(buff.tick_interval) * 10.0)
	return [world.hp - 1, world.mp]

## The RegenHP / RegenMP rows of a running food, scroll and potion.
func weight_buffs() -> void:
	for case: Array in [[6431, 3, 4], [6451, 3, 3], [376, 0, 2]]:
		bare("마법사")
		world.max_mp = 10000
		world.active_item_buffs = {}
		load_to(0.3)
		var used: int = drink(case[0])
		var held: Array = world.active_item_buffs.values().filter(func(value: Dictionary) -> bool: return int(value.get("mp_regen_tick", 0)) > 0)
		if not check(used == 1 and held.size() == 1, "#%d runs with its recovery: %s" % [case[0], held]): continue
		var full: Array = [case[1] * 10, case[2] * 10]
		check(buff_recovered(held[0]) == full, "#%d under half weight: %s, %s" % [case[0], full, [world.hp - 1, world.mp]])
		load_to(0.6)
		check(buff_recovered(held[0]) == [0, 0], "#%d stops above it: %s" % [case[0], [world.hp - 1, world.mp]])
		check(not world.active_item_buffs.is_empty(), "#%d itself goes on" % case[0])
		world.active_item_buffs = {}
	# 리치 로브 keeps its share of the MP, as of every other RegenMP.
	bare("마법사")
	world.max_mp = 10000
	wear(530)
	load_to(0.3)
	drink(6431)
	load_to(0.6)
	for buff: Dictionary in world.active_item_buffs.values():
		if int(buff.get("mp_regen_tick", 0)) > 0:
			check(buff_recovered(buff) == [0, int(floorf(40.0 * row(530, "MPRegenOverWeightProbability") / 1000000.0))], "리치 로브 keeps 20%% of the food's MP: %s" % [[world.hp - 1, world.mp]])
	# A potion that heals at once has no weight limit.
	world.active_item_buffs = {}
	world.hp = 1
	drink(236)
	check(world.hp > 1 and world._inventory_total_weight() * 2 >= world._carrying_capacity(), "an HP potion heals above half weight: %d" % world.hp)
	world.active_item_buffs = {}

func speeds() -> Array:
	world._invalidate_equipment_static()
	world._refresh_speed_modifiers()
	return [snappedf((float(world.player.walk_speed_multiplier()) - 1.0) * 100.0, 0.01), snappedf(world._effective_attack_speed_bonus_percent(), 0.01)]

func drink(id: int) -> int:
	var uid: String = grant(id)
	var name: String = str(world.item_instances[uid].name) if world.item_instances.has(uid) else str(world.source_item_record(id).name)
	world.item_use_cooldowns = {}
	var before: int = int(world.inventory.get(name, 0))
	world._on_inventory_item_activated(name)
	return before - int(world.inventory.get(name, 0))

func haste() -> void:
	for id: int in [514, 474]:
		bare()
		if id == 474: wear(474); take_off(str(world.equipped_items.weapon.instance_id))
		var before: Array = speeds()
		var uid: String = wear(id)
		var with: Array = speeds()
		evidence["#%d speed" % id] = [before, with]
		same(with[0] - before[0], 25.0, "#%d move speed" % id)
		if id == 514: same(with[1] - before[1], 25.0, "#%d attack speed" % id)
		else: check(with[1] - before[1] >= 25.0, "#%d attack speed over its weapon type's own: %s" % [id, [before, with]])
		check(drink(380) == 0 and world.active_item_buffs.is_empty() and world.hud.message_label.text.contains("우선순위가 높은 버프"), "#%d: 초록 물약 is refused and kept: %s" % [id, world.hud.message_label.text])
		check(speeds() == with, "#%d: no second 1단 가속" % id)
		take_off(uid)
		check(speeds() == before, "#%d off: %s" % [id, speeds()])
	# The potion first, then the shield; and the other stages still add.
	bare()
	var plain: Array = speeds()
	check(drink(380) == 1, "초록 물약 without the shield")
	var potion: Array = speeds()
	var shield: String = wear(514)
	check(speeds() == potion and potion[1] == plain[1] + 25.0, "a running 초록 물약 and the shield give one 25%%: %s, %s" % [potion, speeds()])
	take_off(shield)
	check(speeds() == potion, "without the shield the potion counts again")
	wear(514)
	check(drink(335) == 1 and speeds()[1] == plain[1] + 50.0, "용기의 물약 (2단) still adds: %s" % [speeds()])
	# The 헤이스트 spell is the same group.
	bare()
	plain = speeds()
	var spell: Dictionary = world.original_skills.catalog.record_for("lmref_b772920cd4bea19f")
	world.active_skill_buffs["헤이스트"] = {"remaining":60.0, "skill_id":str(spell.id), "speed":1.17, "skill_stats":{"attackSpeed":16, "speed":1.17}}
	var cast: Array = speeds()
	check(cast[1] == plain[1] + 16.0, "the spell alone: %s" % [cast])
	shield = wear(514)
	same(speeds()[0], plain[0] + 25.0, "헤이스트 and the shield, move speed")
	same(speeds()[1], plain[1] + 25.0, "헤이스트 and the shield, attack speed")
	take_off(shield)
	check(speeds() == cast, "the spell counts again without it")

func yahi() -> void:
	bare()
	wear(178784, 0, "ring1")
	var second: String = grant(178784)
	world._equip_or_acquire_item(world.item_instances[second].record, false, second, "ring2")
	check(not world._is_instance_equipped(second), "a second 야히의 반지 is refused")
	check(int(row(178784, "MaxEquipCount")) == 1 and world.hud.message_label.text.contains("1개까지만"), "and says why: %s" % world.hud.message_label.text)

## A stat scope keeps the worn sums between hits: a stone of slot 2 or 3 and a
## weapon-type row must still count in the next one, and stop when gone.
func kept_sums() -> void:
	bare()
	var stone: String = grant(323783)
	var plain: int = scoped_damage()
	check(world.domination_stones.equip(stone, 2).get("ok", false), "오만의 지배석 in slot 3")
	same(scoped_damage() - plain, row(323783, "MeleeDamage"), "slot 3 counts in the next stat scope")
	world.domination_stones.unequip(2)
	world._invalidate_equipment_static()
	same(scoped_damage(), plain, "and stops when it is taken out")

func scoped_damage() -> int:
	world._all_equipped_records()
	world._stat_memo_begin()
	var damage: int = world._melee_damage_stat()
	world._stat_memo_end()
	return damage

## The sums are kept: reading them again rebuilds nothing.
func hot_path() -> void:
	bare("마법사")
	wear(487)
	world.original_skills.stat("lfe")
	world.card_collections.magic_resistance_after_pierce(1000)
	var built: int = world.equipment_record_rebuilds
	for i: int in 200:
		world.card_collections.magic_resistance_after_pierce(1000)
		world._amount_with_ainhasad_charge_bonuses(10)
		world._magic_damage_stat()
	check(world.equipment_record_rebuilds == built, "no rebuild while nothing changes")

## A save of before this change (same keys, two 야히의 반지 worn, equip limit
## already marked as applied): the gear counts and one ring goes to the bag.
func old_save() -> void:
	bare()
	world.max_hp = 1000
	wear(514)
	wear(333164)
	wear(178784, 0, "ring1")
	var second: String = grant(178784)
	var worn: Dictionary = world.equipped_items.ring1.duplicate(true)
	worn["instance_id"] = second
	world.equipped_items["ring2"] = worn
	world.equip_group_marker = {"schema":1, "applied":true, "released":[]}
	var stone: String = grant(323813)
	world.domination_stones.state.slots = [stone, ""]
	var held: int = world.item_instances.size()
	check(world._save_game(true) == OK, "saved in the old form")
	world._load_game(true)
	await QA.wait_for_aden_source(self, world)
	check(world.item_instances.size() == held, "every item is still there: %d of %d" % [world.item_instances.size(), held])
	check(str(world.equipped_items.ring1.get("source_item_class_id", "")) != "" and world.equipped_items.get("ring2", {}).is_empty() and world.item_instances.has(second), "one 야히의 반지 stays worn, the other is in the bag")
	check(world.equip_group_marker.get("item_limit") == true and world.equip_group_marker.released.size() == 1, "checked once: %s" % [world.equip_group_marker])
	same(world._equipped_numeric_sum("adena_drop_pct"), row(333164, "IncreaseNpcItemDropAmount"), "the worn 성장 스톤 counts after loading")
	var with: Array = [float(world.player.get("equipment_move_speed_multiplier")), world._effective_attribute("STR")]
	world.domination_stones.state.slots = ["", ""]
	for slot: String in world.equipped_items:
		if int(world.equipped_items[slot].get("source_item_class_id", 0)) == 514: world.equipped_items[slot] = {}
	world._invalidate_equipment_static()
	world._refresh_speed_modifiers()
	same(with[0] / float(world.player.get("equipment_move_speed_multiplier")), 1.25, "the worn shield's haste after loading")
	same(with[1] - world._effective_attribute("STR"), row(323813, "Strength"), "the stone of slot 2 after loading")
