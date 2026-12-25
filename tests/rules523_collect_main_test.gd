extends "res://tests/original_proc_main_base.gd"
## Effects of collections, cards and growth options that reached no reader, or
## the wrong one. Actual Main with the original pack; the expected number is
## always read from the original row.
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const TwilightAiUser = preload("res://scripts/ai_users/ai_user_actor.gd")
const Runtime = preload("res://scripts/collections/item_book523_runtime.gd")
const Growth96 = preload("res://scripts/progression/growth96_runtime.gd")
const Cards = preload("res://scripts/card_draw_fusion.gd")
const ORIGIN = {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}
const RAW: int = 100000
var book: RefCounted
var user: TwilightAiUser
var npc: TwilightMonster

class OpenField extends PlayableField:
	func _init() -> void:
		bounds = Rect2(0, 0, 4000, 4000)
		data = {"map_id":"rules523_collect_test", "map_name":"검증 필드"}
	func walkable(p: Vector2) -> bool: return bounds.has_point(p)
	func point_clear(_p: Vector2, _padding: float = 24.0) -> bool: return true
	func is_safe(_p: Vector2) -> bool: return false
	func line_clear(_from: Vector2, _to: Vector2) -> bool: return true
	func path(_from: Vector2, to: Vector2) -> PackedVector2Array: return PackedVector2Array([to])
	func region_at(_p: Vector2) -> Dictionary: return {"id":"field", "type":"combat"}

func job() -> String: return "기사"
func marker() -> String: return "RULES523_COLLECT"

func same(actual: float, expected: float, label: String) -> bool:
	return check(is_equal_approx(actual, expected), "%s: %s, original %s" % [label, actual, expected])

func cases() -> void:
	book = world.item_book523
	world.level = 92
	world.exp_need = world.EXP_PROGRESSION.required_for_level(92, 1)
	if not check(book.ready() and world.equipment_collections.problem.is_empty(), "item collections are loaded"): return
	fighters()
	item_collection_types()
	item_collections_one_by_one()
	card_collections()
	card_stats()
	# The worn cards are owned meanwhile, which could complete a collection.
	var owned: Dictionary = world.card_draw_fusion.owned.duplicate(true)
	card_procs()
	relic_pickup()
	world.card_draw_fusion.owned = owned
	reset()
	first_attack()
	pvp_evasion()
	dark_resistance()
	horn()
	magic_and_death()
	pve_only()
	unique_tokens()
	old_save()

func fighters() -> void:
	if world.current523_aden_play_active: world.close_current523_aden_play(false)
	world.field_map = OpenField.new()
	world.player.global_position = Vector2(2000, 2000)
	world.ai_users.state.reset()
	world.ai_users.on_map_changed()
	user = world.ai_users.actors.values()[0]
	user.set_physics_process(false)
	user.global_position = world.player.global_position + Vector2(30, 0)
	npc = spawn(Vector2(-30, 0))

func reset() -> void:
	world.equipped_items = {}
	world.inventory = {}
	world.item_instances = {}
	world.active_item_buffs = {}
	for category: String in ["변신", "마법인형", "성물"]: world.equipped_catalog[category] = {}
	book.import_state(null)
	book.prepare()
	refresh()

func refresh() -> void:
	book._refresh_stats()
	world._invalidate_equipment_static()
	world._refresh_equipment_effects()

func complete(ids: Array) -> void:
	var state: Dictionary = Runtime.fresh()
	for cid: Variant in ids:
		state.registered[str(cid)] = {}
		for card: Dictionary in book.source.collection(str(cid)).cards: state.registered[str(cid)][str(card.id)] = {}
	book.import_state(state)
	refresh()

func dealt(target: TwilightMonster, amount: int = 10000, kind: String = "melee") -> int:
	target.max_hp = 2000000000
	target.hp = target.max_hp
	if target is TwilightAiUser:
		target.damage_reduction = 0
		target.pvp_reduction = 0
	world._deal_successful_player_hit(target, amount, false, kind)
	return target.max_hp - target.hp

## ------------------------------------------------------------ item collections

## Every effect line of the collections that can be registered is applied.
func item_collection_types() -> void:
	reset()
	var noted: Dictionary = {}
	for cid: String in book.source.active_order:
		for line: Dictionary in book.detail({"id":cid, "cards":[]}).effects:
			if str(line.display).ends_with("(미적용)"): noted[str(line.type)] = int(noted.get(str(line.type), 0)) + 1
	evidence["not applied"] = noted
	check(noted.is_empty() and book.source.active_order.size() == 989, "every type of the 989 collections has a reader: %s of %d" % [noted, book.source.active_order.size()])
	# AttackAbleOverWeight: the original 82% weight rule reads it.
	check(not world.WEIGHT_PENALTY.attacks_freely(world), "without 28172 the weight limit counts")
	complete([28172])
	check(world.WEIGHT_PENALTY.attacks_freely(world), "28172: attacks and casts above the weight limit")
	reset()

## Original BonusType -> the value the game itself uses.
func measured() -> Dictionary:
	world._refresh_equipment_effects()
	var cards: RefCounted = world.card_collections
	return {"PierceDamageReduction":world._damage_reduction_ignore("magic"), "PierceMeleeDamageReduction":world._damage_reduction_ignore("melee"),
		"PierceRangeDamageReduction":world._damage_reduction_ignore("ranged"), "PierceMagicDamageReduction":world._damage_reduction_ignore("magic"),
		"IgnoreDamageReductionPercent":world._damage_reduction_ignore_percent("magic"), "IgnoreMeleeDamageReductionPercent":world._damage_reduction_ignore_percent("melee"),
		"IgnoreRangeDamageReductionPercent":world._damage_reduction_ignore_percent("ranged"), "IgnoreMagicDamageReductionPercent":world._damage_reduction_ignore_percent("magic"),
		"HPPotionIncreaseStatic":world._potion_heal(100000) - 100000 * (1.0 + world._catalog_stat_sum("potionHealPct") / 100.0), "HPPotionIncreasePercent":world._catalog_stat_sum("potionHealPct"),
		"RegenMP":world.equipment_effects.mp_tick_amount, "MagicCritical":mage_critical(), "WeaponBlock":cards.weapon_block_chance(),
		"MeleeCriticalResist":world._critical_resistance_stat("melee"), "RangeCriticalResist":world._critical_resistance_stat("ranged"),
		"PVEDamageReductionPercent":world._pve_reduction_percent("", false), "DamageReductionPercent":world._pve_reduction_percent("", true) - world._pvp_stat("pvp_damage_reduction_pct"),
		"PVEPierceDamageReductionPercent":cards.damage_amplification("melee", false) - cards.damage_amplification("melee", true), "PierceDamageReductionPercent":cards.damage_amplification("melee", true),
		"PVPPierceDamageReductionPercent":world._pvp_stat("pvp_damage_pct"), "IgnorePVPDamageReductionPercent":world._pvp_stat("pvp_reduction_ignore_pct"),
		"PVPMeleeEvasion":world.pvp_evasion_stat("melee"), "PVPRangeEvasion":world.pvp_evasion_stat("ranged"),
		"PierceMeleeEvasion":world._evasion_ignore("melee"), "PierceRangeEvasion":world._evasion_ignore("ranged"),
		"EinasadBlessAbsolutePercent":cards.bonus("blessing_charge:percent"), "EinasadSavingPercent":world._blessing_consumption_reduction_percent(),
		"KarmaLife":cards.magic_heal(1000) - 1000, "KarmaDeath":cards.death_damage_bonus(), "ResistIgnoreDamageReductionPercent":cards.bonus("reduction_efficiency:percent"),
		"MeleeDamageReduction":RAW - cards.incoming_damage(RAW, "melee"), "MeleeDamageReductionPercent":RAW - cards.incoming_damage(RAW, "melee"),
		"RangeDamageReduction":RAW - cards.incoming_damage(RAW, "ranged"), "RangeDamageReductionPercent":RAW - cards.incoming_damage(RAW, "ranged"),
		"MagicDamageReduction":RAW - cards.incoming_damage(RAW, "magic"), "MagicDamageReductionPercent":RAW - cards.incoming_damage(RAW, "magic"),
		"PoisonDamageReductionPercent":RAW - cards.incoming_damage(RAW, "poison"), "CriticalDamageReduction":cards.incoming_damage(RAW, "melee") - cards.incoming_damage(RAW, "melee", true),
		"PotionConsumeDelayDecreasePercent":(1.0 - world._source_hp_potion_parameters(100).cooldown_seconds / world.HP_POTION_COOLDOWN_SECONDS) * 100.0,
		"SpecialResistance:8":world._fear_resistance_stat()}

## A knight's original cap hides it (MaxBonusByCharacterClass).
func mage_critical() -> int:
	world.job_class = "마법사"
	var rate: int = world._player_critical_rate("magic")
	world.job_class = job()
	return rate

## Types whose reader also counts another type of the same collection.
const WITH: Dictionary = {"PierceMeleeDamageReduction":["PierceDamageReduction"], "PierceRangeDamageReduction":["PierceDamageReduction"], "PierceMagicDamageReduction":["PierceDamageReduction"], "PierceDamageReduction":["PierceMagicDamageReduction"],
	"IgnoreMeleeDamageReductionPercent":["IgnoreDamageReductionPercent"], "IgnoreRangeDamageReductionPercent":["IgnoreDamageReductionPercent"], "IgnoreMagicDamageReductionPercent":["IgnoreDamageReductionPercent"], "IgnoreDamageReductionPercent":["IgnoreMagicDamageReductionPercent"],
	"PVEDamageReductionPercent":["DamageReductionPercent"], "MeleeDamageReduction":["MeleeDamageReductionPercent"], "MeleeDamageReductionPercent":["MeleeDamageReduction"],
	"RangeDamageReduction":["RangeDamageReductionPercent"], "RangeDamageReductionPercent":["RangeDamageReduction"], "MagicDamageReduction":["MagicDamageReductionPercent"], "MagicDamageReductionPercent":["MagicDamageReduction"]}
## The value one original point is worth in `measured`.
const SCALE: Dictionary = {"MeleeDamageReductionPercent":1000.0, "RangeDamageReductionPercent":1000.0, "MagicDamageReductionPercent":1000.0, "PoisonDamageReductionPercent":1000.0}
var spare: Dictionary = {}

func item_collections_one_by_one() -> void:
	reset()
	var base: Dictionary = measured()
	var rows: Dictionary = {}
	var wrong: Array[String] = []
	for cid: String in book.source.active_order:
		var given: Dictionary = {}
		for line: Dictionary in book.source.effects_of(cid):
			var type: String = str(line.type) + (":%d" % int(line.application_target) if int(line.application_type) != 0 else "")
			given[type] = float(given.get(type, 0.0)) + float(line.value)
		if not given.keys().any(func(type: String) -> bool: return base.has(type)): continue
		complete([cid])
		var now: Dictionary = measured()
		for type: String in given:
			if not base.has(type): continue
			var expected: float = float(given[type]) * float(SCALE.get(type, 1.0))
			for other: String in WITH.get(type, []): expected += float(given.get(other, 0.0)) * float(SCALE.get(other, 1.0))
			rows[type] = int(rows.get(type, 0)) + 1
			spare[type] = cid
			if not is_equal_approx(float(now[type]) - float(base[type]), expected): wrong.append("%s %s: %s, original %s" % [cid, type, float(now[type]) - float(base[type]), expected])
	evidence["item rows"] = rows
	check(wrong.is_empty(), "each completed collection gives its rows once: %s" % [wrong.slice(0, 12)])
	evidence["types without an open collection"] = base.keys().filter(func(type: String) -> bool: return not rows.has(type))
	var all: int = 0
	for count: int in rows.values(): all += count
	check(all == 139, "rows measured: %d" % all)
	# Named in the audit.
	complete([28162])
	check(world._damage_reduction_ignore("melee") - int(base.PierceMeleeDamageReduction) == 5, "신화의 증표 I: ignore +5")
	reset()
	check(measured() == base, "nothing is left without them")

## ------------------------------------------------------------ card collections

func own_cards(id: String) -> Dictionary:
	for row: Dictionary in world.card_collections.core.definitions:
		if str(row.id) != "base508:collection:" + id: continue
		var before: Dictionary = world.card_draw_fusion.owned
		var next: Dictionary = before.duplicate(true)
		for member: Dictionary in row.requirements: next.get_or_add(str(member.category), {})[str(member.id)] = true
		world.card_draw_fusion.owned = next
		refresh()
		return before
	return {}

func card_collections() -> void:
	reset()
	var before: Dictionary = own_cards("12573")
	check(world.card_collections._completed.has("base508:collection:12573"), "악몽의 할로윈 completes with its cards")
	same(world.card_collections.incoming_damage(RAW, "melee"), RAW * 0.99, "DamageDampOption 1%")
	world.card_draw_fusion.owned = before
	refresh()
	var bare: int = dealt(user)
	before = own_cards("24833")
	check(world.card_collections._completed.has("base508:collection:24833"), "신화 : 라이징 스톰 completes with its cards")
	same(world._pvp_stat("pvp_damage_pct"), 1.0, "PVP 대미지 증가")
	check(world._pvp_stat("pvp_reduction_ignore_pct") == 0.0, "and is no reduction ignore")
	var monster_bare: int = dealt(npc)
	check(dealt(user) - bare == 100 and monster_bare == dealt(npc), "a real hit on an AI user is 1%% stronger: %d -> %d" % [bare, dealt(user)])
	world.card_draw_fusion.owned = before
	refresh()

## ----------------------------------------------------------------- card stats

func wear(category: String, card_id: int) -> bool:
	for record: Dictionary in world.catalog_db[category]:
		if int(record.get("source_card_id", 0)) != card_id: continue
		world.card_draw_fusion.owned.get_or_add(category, {})[Cards.card_id(record)] = true
		world.equipped_catalog[category] = record.duplicate(true)
		refresh()
		return true
	return check(false, "card %d is in the catalog" % card_id)

func card_stats() -> void:
	reset()
	var hp: int = world._effective_max_hp()
	var melee: int = world._melee_damage_stat()
	var hit: int = world._ranged_accuracy_stat()
	if wear("변신", 24071): check(world._effective_max_hp() - hp >= 100 and int(world._verified_catalog_record("변신", world.equipped_catalog["변신"]).get("hpFlat", 0)) == 100, "벚꽃 소녀 HP +100")
	if wear("변신", 22334): check(world._melee_damage_stat() - melee == 1, "알비노 악어거북 근거리 대미지 +1: %d" % (world._melee_damage_stat() - melee))
	reset()
	if wear("성물", 22172): check(world._ranged_accuracy_stat() - hit == 2, "가드리아의 활 원거리 명중 +2: %d" % (world._ranged_accuracy_stat() - hit))
	reset()

class ForcedProc extends "res://scripts/cards/native_option_combat.gd":
	func roll(_weight: int) -> bool: return true

## Procs of single cards, from their own rows; the invoke roll itself is forced.
func card_procs() -> void:
	var combat := ForcedProc.new()
	combat.configure(world.option_awakening)
	user.hp = 1000000; user.max_hp = 1000000
	npc.hp = 1000000; npc.max_hp = 1000000
	var strike: Callable = func(target: TwilightMonster) -> Array:
		world.skill_cooldowns.clear()
		var before: int = target.hp
		combat.on_hit(target)
		return [combat.fired.duplicate(), before - target.hp]
	# 할파스: 330 + 1 to the monsters around, by the usual magic hit roll.
	reset()
	if wear("변신", 24504):
		var landed: Array = []
		for i: int in 20: landed.append(strike.call(npc))
		var amounts: Array = landed.map(func(row: Array) -> int: return row[1]).filter(func(amount: int) -> bool: return amount > 0)
		evidence["halphas_crash"] = amounts
		check(landed.all(func(row: Array) -> bool: return row[0].has(20364)) and amounts.size() > 5 and amounts.all(func(amount: int) -> bool: return amount >= 250), "24504 어비스 크래시 strikes: %s" % [amounts])
	# 린드비오르: no spells, 30% slower, on a monster too.
	reset()
	if wear("마법인형", 19451):
		var held: int = 0
		for i: int in 20:
			npc.silence_remaining = 0.0
			var row: Array = strike.call(npc)
			if row[0].has(11811) and npc.silence_remaining >= 4.0 and npc.silence_remaining <= 6.0: held += 1
		evidence["lindvior_dispel"] = held
		check(held >= 15, "19451 린드비오르 디스펠 silences for 4 to 6 s: %d of 20" % held)
		npc.silence_remaining = 0.0
	# 카이저: only on an AI user, 210 to 300, then fear.
	reset()
	if wear("성물", 21908):
		check(not strike.call(npc)[0].has(15538), "카이저 spares monsters (TargetKind 52)")
		var feared: int = 0
		var amounts: Array = []
		for i: int in 40:
			user.fear_remaining = 0.0
			var row: Array = strike.call(user)
			if row[0].has(15538): amounts.append(row[1])
			if user.fear_remaining >= 4.0 and user.fear_remaining <= 6.0: feared += 1
		evidence["kaiser"] = {"damage":[amounts.min(), amounts.max()] if not amounts.is_empty() else [], "feared":feared}
		check(amounts.size() == 40 and amounts.min() > 0 and amounts.max() <= 300 and feared > 5 and feared < 40, "21908 카이저: %s" % evidence["kaiser"])
		user.fear_remaining = 0.0
	# 도펠겡어 그랩: the class's main stat +15 for 5 s.
	reset()
	if wear("변신", 12243):
		var aura: Script = preload("res://scripts/crafting/enchant_aura523.gd")
		var strength: int = world._effective_attribute("STR")
		check(not strike.call(npc)[0].has(1584) and world._effective_attribute("STR") == strength, "그랩 spares monsters")
		check(strike.call(user)[0].has(1584) and world._effective_attribute("STR") - strength == 15, "12243 그랩: STR +15 for a knight: %d" % (world._effective_attribute("STR") - strength))
		strike.call(user)
		check(world._effective_attribute("STR") - strength == 15, "renewed, never added twice")
		aura.tick(world, 5.1)
		check(world._effective_attribute("STR") == strength, "and gone after 5 s")
	reset()

## 지배자 기르타스의 뿔: items are picked up from 5 cells farther.
func relic_pickup() -> void:
	reset()
	world._relic_loot = [-1000000, 0]
	var bare: float = world._ground_pickup_radius()
	if wear("성물", 23531):
		world._relic_loot = [-1000000, 0]
		same(world._ground_pickup_radius() - bare, 5 * world.LOOT_CELL, "LootDistanceAbsolute 5")
	reset()
	world._relic_loot = [-1000000, 0]
	same(world._ground_pickup_radius(), bare, "without the relic")

## 선공 인식 불가: the group's monsters do not start; others do, and a fight goes on.
func first_attack() -> void:
	reset()
	var group: Array = SOURCE.related("NpcClassForNpcGroup", "NpcGroupID", 13121)
	check(group.size() == 9, "[특수] 화염의 웅덩이: 9 NPCs, %d" % group.size())
	var actor: TwilightMonster = spawn(Vector2(120, 0))
	actor.source_m_npc_id = int(group[0].NpcClassID)
	actor.ai = {"aggressive":true, "aggro_radius":550.0}
	var starts: Callable = func() -> bool:
		actor.aggro_remaining = 0.0
		actor.returning_home = false
		actor.home_position = actor.global_position
		for i: int in 40: actor._physics_process(0.05)
		return actor.aggro_remaining > 0.0
	check(starts.call(), "without the card it attacks first")
	for card: int in [281, 11954, 11964, 12092, 12131, 12141, 12243, 12342, 12362, 12392, 13304, 18122]:
		if wear("변신", card): check(actor._hidden_by_card(), "card %d hides from the group" % card)
	check(not starts.call(), "with the card it does not")
	var rebuilt: int = world.equipment_effect_rebuilds
	starts.call()
	check(world.equipment_effect_rebuilds == rebuilt, "and the check rebuilds nothing")
	actor.source_m_npc_id = 1
	check(starts.call(), "another monster still does")
	actor.free()
	reset()

## -------------------------------------------------------------------- growth

func half(id: String, times: int) -> void:
	var h: RefCounted = world.half_elixir
	if h.source == null: h.link_bundled()
	h.state.context = str(h.source.pairs[0])
	h.state.allocations = {id:times}
	refresh()

func pvp_evasion() -> void:
	reset()
	var h: RefCounted = world.half_elixir
	if h.source == null: h.link_bundled()
	var keep: Dictionary = h.state.duplicate(true)
	for row: Array in [["692", "melee", false], ["702", "ranged", false], ["712", "melee", true], ["722", "ranged", true]]:
		half(row[0], 0)
		h.state.allocations = {}
		var read: Callable = func() -> int: return world.pvp_evasion_ignore_stat(row[1]) if row[2] else world.pvp_evasion_stat(row[1])
		var before: int = read.call()
		half(row[0], 3)
		check(read.call() - before == 3, "half elixir %s: +1 a purchase, %d" % [row[0], read.call() - before])
		if not row[2]: check(world._pvp_evasion(user, row[1]) == world._pvp_evasion(npc, row[1]) + 3 + before, "against AI users only")
	h.accept(keep)
	for kind: String in ["melee", "ranged"]:
		var before: int = world.pvp_evasion_ignore_stat(kind)
		var code: String = "pvp_%s_evasion_ignore:flat" % kind
		var saved: Variant = world.growth.totals.get(code)
		world.growth.totals[code] = float(saved if saved != null else 0.0) + 2.0
		check(world.pvp_evasion_ignore_stat(kind) - before == 2, "실렌 grade 5: " + code)
		if saved == null: world.growth.totals.erase(code)
		else: world.growth.totals[code] = saved

## No Dark status reaches the player, so the resistance is recorded and shown
## like the worn items' (user decision 2026-12-10).
func dark_resistance() -> void:
	reset()
	var keep: Dictionary = world.half_elixir.state.duplicate(true)
	var before: int = world._character_stats_snapshot().dark_resistance
	half("503", 3)
	check(world._character_stats_snapshot().dark_resistance - before == 3, "암흑 내성 1%% a purchase is shown: %d" % (world._character_stats_snapshot().dark_resistance - before))
	world.half_elixir.accept(keep)
	refresh()

## ------------------------------------------------------------------ item buffs

func buff(id: int, values: Dictionary = {}) -> void:
	world.active_item_buffs = {"검증 버프":{"remaining":600.0, "duration":600.0, "source_buff_class":SOURCE.row("BuffClass", id).duplicate(true)}.merged(values)}

func horn() -> void:
	reset()
	var bare: Array = [dealt(user), dealt(npc)]
	buff(93312, {"pvp_damage_reduction_pct":3})
	same(world._pvp_stat("pvp_damage_pct"), 3.0, "전투의 뿔피리 PVP 대미지 증가")
	var after: Array = [dealt(user), dealt(npc)]
	check(after[0] - bare[0] == 300 and after[1] == bare[1], "3%% more to an AI user, nothing to a monster: %s -> %s" % [bare, after])
	world.active_item_buffs = {}

func magic_and_death() -> void:
	reset()
	var before: int = world._magic_damage_stat()
	buff(62813, {"melee_damage":1, "ranged_damage":1, "magic_damage":1})
	check(world._magic_damage_stat() - before == 1, "강화 드래곤의 진주 (대미지): 마법 대미지 +1, %d" % (world._magic_damage_stat() - before))
	world.active_item_buffs["검증 버프"]["source_buff_weapon_types"] = {"999":true}
	check(world._magic_damage_stat() == before, "a weapon buff only with its weapon")
	world.active_item_buffs = {}
	var bare: int = dealt(npc)
	var combination: Dictionary = {}
	for id: int in world.combinations.rows:
		for effect: Dictionary in world.combinations.rows[id].effects:
			if str(effect.type) == "KarmaDeath": combination = {"id":id, "value":int(effect.value)}
	if not check(not combination.is_empty(), "a combination gives 죽음"): return
	var active: Dictionary = world.combinations.rows[combination.id]
	var record: Dictionary = preload("res://scripts/combinations/effects.gd").record(active.effects)
	var coefficient: float = float(world.equipment523.policy.get("death_damage_per_point", 0.0))
	var saved: Dictionary = world.combinations._record
	var saved_active: Dictionary = world.combinations._active
	world.combinations._active = active
	world.combinations._record = record
	world.combinations._dirty = false
	world.equipment_records_dirty = true
	var parts: Array = world._all_equipped_records()
	var extra: int = preload("res://scripts/equipment523/combat.gd").death_extra(parts, coefficient)
	check(combination.value == 3 and coefficient > 0.0 and extra == int(round(3 * coefficient)), "죽음 +3 is damage like the cards': %d" % extra)
	evidence["death"] = [bare, extra]
	world.combinations._record = saved
	world.combinations._active = saved_active
	refresh()

## ---------------------------------------------------------------- PvE only

func give(id: int, level: int = 0) -> bool:
	reset()
	var staged: Dictionary = INVENTORY.stage(world, [{"item_class_id":id, "amount":1, "bless_raw":1, "enchant":0}], ORIGIN)
	if not check(staged.get("ok", false), "item %d: %s" % [id, staged.get("error", "")]): return false
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	for uid: String in world.item_instances:
		world.item_instances[uid]["level"] = level
		var worn: Dictionary = world.item_instances[uid].record.duplicate(true)
		worn["instance_id"] = uid
		var slot: String = str(worn.slot)
		world.equipped_items = {slot if slot in world.EQUIPMENT_SLOT_ORDER else slot + "1":worn}
	refresh()
	return true

func taken(from_user: bool) -> int:
	return world._pve_damage_after_item_buffs(RAW, 0.0, "", from_user)

func pve_only() -> void:
	reset()
	var bare: Array = [taken(false), taken(true)]
	# item, rank
	for row: Array in [[517, 0], [158761, 8], [158771, 8], [259541, 8], [213631, 8], [236712, 10]]:
		if not give(row[0], row[1]): continue
		var general: float = world._pve_reduction_percent("", true)
		var monsters: float = world._pve_reduction_percent("", false)
		evidence["reduction %d +%d" % [row[0], row[1]]] = [monsters, general]
		check(monsters == float(original_percent(row[0], row[1], ["DamageReductionPercent", "PVEDamageReductionPercent"])) and general == float(original_percent(row[0], row[1], ["DamageReductionPercent"])), "#%d +%d: monsters %s%%, AI users %s%%" % [row[0], row[1], monsters, general])
	for row: Array in [[13763, "마법인형", 3.0, 3.0], [24992, "변신", 2.0, 2.0], [23831, "변신", 5.0, 0.0]]:
		reset()
		if not wear(row[1], row[0]): continue
		same(world._pve_reduction_percent("", false), row[2], "card %d against monsters" % row[0])
		same(world._pve_reduction_percent("", true), row[3], "card %d against AI users" % row[0])
	# "PVE 대미지 증가" of an enchant.
	if give(313554, 8):
		var expected: float = original_percent(313554, 8, ["PVEPierceDamageReductionPercent"])
		same(world.equipment_effects.pve_damage_amp_pct, expected, "스냅퍼의 성장 반지 +8 PVE 대미지 증가")
		same(world.equipment_effects.damage_amp_pct, 0.0, "and no general increase")
		check(expected > 0.0 and dealt(npc) - dealt(user) == int(10000 * expected / 100.0), "only a monster takes more: %d, %d" % [dealt(npc), dealt(user)])
	# Flat reduction, additional damage and hit.
	reset()
	world.card_collections.current_revision()
	var totals: Dictionary = world.card_collections.totals.duplicate()
	var melee: int = world._melee_damage_stat()
	var chance: Array = [chances(npc), chances(user)]
	world.card_collections.totals = totals.merged({"pve_damage_reduction:flat":7, "pve_melee_damage:flat":40, "pve_ranged_damage:flat":40, "pve_melee_hit:flat":9, "pve_ranged_hit:flat":9, "pve_magic_hit:flat":9}, true)
	check(int(totals.get("pve_damage_reduction:flat", 0)) == 0 and bare[0] - taken(false) == 7 and taken(true) == bare[1], "PVE 대미지 리덕션 7: %d, %d" % [bare[0] - taken(false), bare[1] - taken(true)])
	check(world._melee_damage_stat() - melee == 40 and rolled(npc) - rolled(user) == 40, "PVE 추가 대미지 40 in the shown stat and on monsters only: %d" % (rolled(npc) - rolled(user)))
	var after: Array = [chances(npc), chances(user)]
	evidence["hit chance"] = [chance, after]
	for kind: int in 3: check(after[0][kind] > chance[0][kind] and is_equal_approx(after[1][kind], chance[1][kind]), "PVE 명중 on monsters only: %s -> %s" % [chance, after])
	area_skill(totals)
	world.card_collections.totals = totals
	refresh()

## One area that holds a monster and an AI user: each takes its own share,
## whichever of them was aimed at.
func area_skill(totals: Dictionary) -> void:
	world.card_collections.totals = totals.merged({"pve_melee_damage:flat":400}, true)
	for aimed: TwilightMonster in [npc, user]:
		var lost: Dictionary = {}
		for i: int in 60:
			if lost.size() == 2: break
			for target: TwilightMonster in [npc, user]:
				target.max_hp = 2000000000
				target.hp = target.max_hp
				target.critical_resistance = 1000
			user.damage_reduction = 0
			user.pvp_reduction = 0
			world._apply_job_skill_damage({"name":"검증 범위", "attack_style":"melee", "area_radius":300.0, "_volley_runtime":{"total_damage":1000}}, aimed)
			if npc.hp < npc.max_hp: lost["monster"] = npc.max_hp - npc.hp
			if user.hp < user.max_hp: lost["user"] = user.max_hp - user.hp
		check(int(lost.get("monster", 0)) - int(lost.get("user", 0)) == 400, "PVE 추가 대미지 400 in an area reaches the monster only: %s" % [lost])

func original_percent(id: int, level: int, types: Array) -> float:
	var total: float = 0.0
	var groups: Array = []
	for row: Dictionary in SOURCE.related("ItemBonus", "ItemClassID", id):
		var bonus: Dictionary = SOURCE.row("Bonus", int(row.BonusID))
		var type: Dictionary = SOURCE.row("BonusType", int(bonus.BonusTypeID))
		if str(type.Name) in types: total += float(bonus.Value) / 10000.0
		if str(type.Name) == "EnchantBonusGroupID": groups.append(int(bonus.Value))
	for group: int in groups:
		for row: Dictionary in SOURCE.related("ItemEnchantBonus", "ItemEnchantBonusGroupID", group):
			if int(row.EnchantLevel) != level or int(row.BlessCode) not in [0, 1]: continue
			var bonus: Dictionary = SOURCE.row("Bonus", int(row.BonusID))
			if str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name) in types: total += float(bonus.Value) / 10000.0
	return total

func chances(target: TwilightMonster) -> Array:
	target.armor_class = -180
	target.magic_resistance = 150
	return ["melee", "ranged", "magic"].map(func(kind: String) -> float: return world._normal_attack_hit_chance(target, kind))

func rolled(target: TwilightMonster) -> int:
	world.rng.seed = 20261224
	target.critical_resistance = 1000
	return int(world._normal_hit_damage_roll(target, "melee", {}, -1).damage)

## ----------------------------------------------------------------- 유일의 증표

const TOKEN_KEYS: Dictionary = {"local_reduction_efficiency:percent":5.0, "local_melee_ignore:percent":5.0, "local_ranged_ignore:percent":5.0, "local_magic_ignore:percent":5.0,
	"pvp_reduction_ignore:percent":5.0, "pvp_damage_amplification:percent":5.0, "local_status_scale:percent":5.0}

func unique_tokens() -> void:
	reset()
	var service: Object = world.growth96
	if not check(service.source.ready, "growth96 source: " + str(service.source.problem)): return
	var keep: Dictionary = service.state.duplicate(true)
	world.level = 96
	var bare: float = world._pvp_stat("pvp_damage_pct")
	var old: Dictionary = {"schema":1, "revision":0, "claims":{}, "point_versions":{}, "registrations":{}, "policy":"latest_available", "effects_policy":"source_only"}
	for id: String in service.source.cards: old.registrations[id] = true
	service.restore(old)
	for key: String in TOKEN_KEYS: same(service.bonus(key), TOKEN_KEYS[key], "complete at once in a save that never chose: " + key)
	same(world._pvp_stat("pvp_damage_pct") - bare, 5.0, "PVP 대미지 증가 reaches the hit")
	check(service.state == old and service.validate(service.state).is_empty(), "and the saved record is not rewritten")
	var chosen: Dictionary = old.duplicate(true)
	chosen["effects_policy_chosen"] = true
	service.restore(chosen)
	for key: String in TOKEN_KEYS: same(service.bonus(key), 0.0, "the player's own choice is kept: " + key)
	service.restore(keep)
	world.level = 92
	refresh()

## -------------------------------------------------------------------- old save

## Collections completed and gear worn before this change count after a load.
func old_save() -> void:
	reset()
	var base: Dictionary = measured()
	if not give(158761, 8): return
	var ids: Array = [28112, 28162, 33738]
	for type: String in ["RegenMP", "MagicCritical", "PVPPierceDamageReductionPercent", "DamageReductionPercent", "SpecialResistance:8"]:
		if spare.has(type) and int(spare[type]) not in ids: ids.append(int(spare[type]))
	complete(ids)
	var expected: Dictionary = measured()
	check(expected != base, "they change the character")
	world.hp = world._effective_max_hp()
	check(world._save_game(true) == OK, "saved")
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(int(file[Runtime.SAVE_KEY].schema) == 1 and not JSON.stringify(file[Runtime.SAVE_KEY]).contains("percent"), "the save holds registrations only, as before")
	reset()
	world._load_game(true)
	world.level = 92
	world._refresh_equipment_effects()
	var loaded: Dictionary = measured()
	var wrong: Array = expected.keys().filter(func(type: String) -> bool: return not is_equal_approx(float(loaded[type]), float(expected[type])))
	check(wrong.is_empty(), "after the load each counts once: %s" % [wrong.map(func(type: String) -> String: return "%s %s -> %s" % [type, expected[type], loaded[type]])])
	evidence["old save"] = ids
