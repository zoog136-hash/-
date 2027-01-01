extends RefCounted
## Bosses a summoning item brings (user decision 2026-12-31): 신념의 소환 막대
## (1층, 2층) and 과거의 아르피어 / 커츠 소환석, used in the item's own area
## (ConsumeTerritoryClass). Original: the areas, the bosses' numbers, attacks and
## drops, and that the island's leave after 6 hours.
## TWILIGHT: the summon set (NpcSummonSetID 2821, 2874, 3272, 3282) names no class
## in the client, so each item brings the class named for it; that class has no
## spawn row, so it takes the level of the monsters that drop the item
## (npc_second_form523.SUMMONED); the sticks' bosses leave after 6 hours too; one
## of a kind at a time; 커츠's guards stay out, their number is not in the rows.
## The boss stands in a boss slot of the field population and its HP and place are
## saved with the other bosses, so leaving the place or the game does not lose it.
const FORMS = preload("res://scripts/monsters/npc_second_form523.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const SELECTION = preload("res://scripts/monsters/current523_source_bank_selection.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
## ItemClass -> NpcClass.
const BOSSES: Dictionary = {182531:71674, 198114:74754, 290082:92632, 290092:92652}
const STAY_SECONDS: float = 6.0 * 3600.0
const MARK: String = "summoned_boss"
const ALREADY: String = "이미 소환된 보스가 있습니다"
const NOT_NOW: String = "지금은 보스를 소환할 수 없습니다"

## The original region of a monster whose spawn row lends the boss its level.
static func _lender(population: Object, npc: int) -> Dictionary:
	for region: Dictionary in population.field.data.get("monster_spawn", []):
		if FORMS.npc_of(str(region.get("source_m_key", ""))) in FORMS.SUMMONED[npc] and region.get("source_rect") is Rect2i: return region
	return {}

static func _region(population: Object, npc: int, area: Rect2i) -> Dictionary:
	var lender: Dictionary = _lender(population, npc)
	if lender.is_empty(): return {}
	var key: String = FORMS.form_key(str(lender.source_m_key), npc)
	return {"id":"m523:" + key, "source_m_key":key, "monster_types":[key], "source_rect":area, "mode":"boss", "max_count":1,
		"source_npc_level":int(lender.get("source_npc_level", 0)), "respawn_time":1.0, "respawn_policy":"summoned_once", "roaming_radius":160.0, "min_spacing":24.0,
		"boss_id":"m523:boss:%d" % npc, MARK:npc}

## False on a phone whose picture pack has no prepared body of this class.
static func _has_body(npc: int) -> bool:
	var sprite: int = int(SOURCE.row("NpcClass", npc).get("Sprite", -1))
	if SELECTION.bodiless_spawn_held(sprite): return false
	if not STORE.phone_required: return true
	var selected: Dictionary = SELECTION.cook_selection(sprite, {})
	return selected.get("ok", false) and STORE.has_entry(STORE.selection_inputs(selected))

static func _slot(population: Object, npc: int) -> Dictionary:
	for slot: Dictionary in population._boss_slots():
		if int(slot.region.get(MARK, 0)) == npc: return slot
	return {}

static func _state(population: Object, npc: int) -> Dictionary:
	return population.boss_director.states.get("%s:m523:boss:%d" % [str(population.field.data.map_id), npc], {})

static func alive(population: Object, npc: int) -> bool:
	var state: Dictionary = _state(population, npc)
	return str(state.get("phase", "")) == "alive" and float(state.get("until", 0.0)) > Time.get_unix_time_from_system()

## Whether an item of the player brought this monster.
static func called(population: Object, monster: Node) -> bool:
	if not is_instance_valid(population) or population.field == null: return false
	return population._boss_slots().any(func(slot: Dictionary) -> bool: return slot.region.has(MARK) and is_same(slot.monster, monster))

## Why the item cannot bring its boss now; "" when it can. Nothing is changed.
static func refusal(world: Node, npc: int, area: Rect2i) -> String:
	var population: Object = world.field_population
	if not is_instance_valid(population) or population.field == null: return NOT_NOW
	if alive(population, npc): return ALREADY
	var region: Dictionary = _region(population, npc, area)
	if region.is_empty() or not _has_body(npc) or not population._form_ready(region, region.source_m_key): return NOT_NOW
	return ""

## Just before the item is paid; call_off() when the payment is refused.
static func call_boss(world: Node, npc: int, area: Rect2i) -> void:
	var population: Object = world.field_population
	var region: Dictionary = _region(population, npc, area)
	var state: Dictionary = population.boss_director.state_for(str(population.field.data.map_id), region)
	state.merge({"phase":"alive", "ready_at":0.0, "hp":-1, "position":[], "home":[], "until":Time.get_unix_time_from_system() + STAY_SECONDS}, true)
	state.erase("form")
	_place(population, region)

static func call_off(world: Node, npc: int) -> void:
	var slot: Dictionary = _slot(world.field_population, npc)
	if not slot.is_empty(): over(world.field_population, slot)

static func _place(population: Object, region: Dictionary) -> void:
	var slot: Dictionary = _slot(population, int(region[MARK]))
	if slot.is_empty():
		slot = {"region":region, "index":0, "slot_id":population.slots.size(), "monster":null, "has_spawned":false}
		population.slots.append(slot)
	slot.region = region
	slot.remaining = 0.0
	for key: String in ["patch523_spawn_hold", "admission_kept", "spawn_failures", "search_failed"]: slot.erase(key)
	var until: float = float(_state(population, int(region[MARK])).get("until", 0.0))
	population.summoned_until = until if population.summoned_until <= 0.0 else minf(until, population.summoned_until)

## The field was entered: a boss still called there stands again.
static func restore(population: Object) -> void:
	population.summoned_until = 0.0
	var land: int = int(population.field.data.get("source_land_id", -1))
	for item: int in BOSSES:
		var npc: int = BOSSES[item]
		var state: Dictionary = _state(population, npc)
		if state.is_empty(): continue
		var area: Dictionary = place(item)
		if int(area.get("land", 0)) != land: continue
		if not alive(population, npc):
			population.boss_director.states.erase("%s:m523:boss:%d" % [str(population.field.data.map_id), npc])
			continue
		var region: Dictionary = _region(population, npc, area.rect)
		if not region.is_empty() and population._form_ready(region, region.source_m_key): _place(population, region)

## {"land", "rect"} of the item's own area.
static func place(item: int) -> Dictionary:
	for row: Dictionary in load("res://scripts/loot/patch523_monster_drops.gd").definition_id(str(item)).get("item_bonus", []):
		if row.get("bonus_type", {}).get("Name") != "ConsumeTerritoryClassID": continue
		var areas: Variant = load("res://scripts/loot/source523_item_effects.gd").consume_areas([int(row.bonus.Value)])
		if areas is Array and areas.size() == 1: return areas[0]
	return {}

## Its hours are over: it leaves. No death, no reward.
static func expire(population: Object) -> void:
	population.summoned_until = 0.0
	for slot: Dictionary in population._boss_slots():
		if not slot.region.has(MARK): continue
		var npc: int = int(slot.region[MARK])
		if alive(population, npc):
			var until: float = float(_state(population, npc).until)
			population.summoned_until = until if population.summoned_until <= 0.0 else minf(until, population.summoned_until)
			continue
		var monster: Variant = slot.monster
		over(population, slot)
		if not is_instance_valid(monster) or monster.dead: continue
		population._clear_summons(monster.get_instance_id())
		if population.world.selected_monster == monster: population.world.selected_monster = null
		if population.world.auto_target == monster: population.world.auto_target = null
		monster.set_physics_process(false)
		monster.hide()
		monster.queue_free()

## Beaten or gone: the slot stays empty until the next summon.
static func over(population: Object, slot: Dictionary) -> void:
	slot.monster = null
	slot.remaining = INF
	population.boss_director.states.erase(population.boss_director.key(str(population.field.data.map_id), slot.region))
