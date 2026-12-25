extends SceneTree
## Original effects that were shown but never reached the number that already
## reads them: rank rows of enchanted items, the cast speed of worn buff items,
## half elixir and guardian PvP rows, PvP rows of learned skills and one option
## awakening. A carried 불멸/파멸의 가호 counted twice. Actual Main with the
## original pack; every PvP value is pinned against an equal monster hit.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const TwilightAiUser = preload("res://scripts/ai_users/ai_user_actor.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const PROFILES = preload("res://scripts/crafting/current523_equipment_spell_profiles.gd")
const EQUIPMENT_SPELLS = preload("res://scripts/crafting/patch523_equipment_spells.gd")
const Cards = preload("res://scripts/card_draw_fusion.gd")
const KINDS: Array[String] = ["melee", "ranged", "magic"]
const RAW := 1000
var world: Node
var skills
var actor: TwilightAiUser
var npc: TwilightMonster
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

class OpenField extends PlayableField:
	func _init() -> void:
		bounds = Rect2(0, 0, 4000, 4000)
		data = {"map_id":"effect_links_test", "map_name":"검증 필드"}
	func walkable(p: Vector2) -> bool: return bounds.has_point(p)
	func point_clear(_p: Vector2, _padding: float = 24.0) -> bool: return true
	func is_safe(_p: Vector2) -> bool: return false
	func line_clear(_from: Vector2, _to: Vector2) -> bool: return true
	func path(_from: Vector2, to: Vector2) -> PackedVector2Array: return PackedVector2Array([to])
	func region_at(_p: Vector2) -> Dictionary: return {"id":"field", "type":"combat"}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("MISSED_EFFECT_LINKS_FAIL: ", label)
	return ok

func run() -> void:
	if PRESENCE.definitions():
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		for i: int in 6: await process_frame
		if check(QA.enter_game(world), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			preload("res://tests/weightless_bag.gd").apply(world)
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			world.background_transactions_enabled = false
			skills = world.original_skills
			pack_ran = true
			stage()
			enchant_ranks()
			cast_speed()
			protection_items()
			half_elixir()
			guardian()
			learned_skills()
			debuffs()
			option_awakening()
			no_percent_receiver()
		world.queue_free()
		for i: int in 4: await process_frame
	print("MISSED_EFFECT_LINKS_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "original effect links on actual Main")))
	quit(0 if failures.is_empty() else 1)

func stage() -> void:
	if world.current523_aden_play_active: world.close_current523_aden_play(false)
	world._clear_monsters()
	world._clear_drops()
	world.field_map = OpenField.new()
	world.player.global_position = Vector2(1600, 1600)
	world.level = 95
	world.ai_users.state.reset()
	world.ai_users.on_map_changed()
	actor = world.ai_users.actors.values()[0]
	actor.global_position = world.player.global_position + Vector2(30, 0)
	npc = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(npc)
	npc.setup({"name":"검증 대상", "lv":1, "hp":100000000, "atk":RAW, "ac":0, "mr":0, "sprite_id":"", "exp":0}, world.player, world, null)
	npc.set_process(false)
	npc.set_physics_process(false)
	npc.global_position = world.player.global_position + Vector2(-30, 0)
	bare()

## Nothing worn, carried or learned.
func bare() -> void:
	world.equipped_items = {}
	world.inventory = {}
	world.item_instances = {}
	world.active_item_buffs = {}
	skills.clear()
	skills.catalog.learned.clear()
	refresh()

func refresh() -> void:
	world.item_possession523.refresh_carried()
	world.equipment_buff523.invalidate()
	world._invalidate_equipment_static()
	# Reads the skill set once: that trims HP to the maximum.
	skills.stat("mr")

## HP the player loses to one real strike; the seed fixes every draw.
func suffered(attacker: TwilightMonster, seed_value: int = 20261222) -> int:
	attacker.melee_accuracy = 100000
	actor.attack_power = RAW
	actor.pvp_damage = 0
	world.rng.seed = seed_value
	world.hp = 1000000
	if attacker == actor: world.ai_users._strike_player(actor, "melee")
	else: world._on_player_hit(npc, RAW, "melee")
	return 1000000 - int(world.hp)

## HP a target loses to one real player hit of 1000.
func dealt(target: TwilightMonster, kind: String = "melee") -> int:
	world.rng.seed = 20261222
	target.max_hp = 100000000
	target.hp = target.max_hp
	if target == actor:
		actor.damage_reduction = 100
		actor.pvp_reduction = 100
	world._deal_successful_player_hit(target, RAW, false, kind)
	return target.max_hp - target.hp

func numbers() -> Dictionary:
	return {"ai":suffered(actor), "npc":suffered(npc), "to_ai":dealt(actor), "to_npc":dealt(npc)}

func wear(id: int, rank: int, bless: int = 1) -> bool:
	var staged: Dictionary = INVENTORY.stage(world, [{"item_class_id":id, "amount":1, "bless_raw":bless, "enchant":rank}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok", false), "granted %d: %s" % [id, str(staged.get("error", ""))]): return false
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	for uid: String in world.item_instances:
		var physical: Dictionary = world.item_instances[uid]
		if int(physical.get("record", {}).get("source_item_class_id", 0)) != id: continue
		physical["level"] = rank
		var worn: Dictionary = physical.record.duplicate(true)
		worn["instance_id"] = uid
		var slot: String = str(worn.slot)
		world.equipped_items = {slot if slot in world.EQUIPMENT_SLOT_ORDER else slot + "1":worn}
	refresh()
	return check(world.equipped_items.size() == 1, "worn %d" % id)

## 라: ItemEnchantBonus ElementalCriticalResistance (dragon crystals) and
## Ignore*DamageReductionPercent. [item, rank, resistance, melee, ranged, magic, bless code (1 when left out)]
func enchant_ranks() -> void:
	for row: Array in [[213481,0,0,0,0,0], [213481,3,1,0,0,0], [213481,8,10,0,0,0], [213611,8,10,0,0,0], [213631,8,10,0,0,0], [213621,8,10,5,5,5],
			[226348,0,0,0,0,0], [226348,8,0,8,8,8], [228533,6,0,2,0,0], [228533,10,0,6,0,0],
			[213481,8,12,0,0,0,2], [213621,8,12,6,6,6,2], [228533,10,0,6,0,0,2]]:
		bare()
		var bless: int = row[6] if row.size() > 6 else 1
		if not wear(row[0], row[1], bless): continue
		var resistance: float = world.EQUIPMENT523_COMBAT.elemental_critical_resistance(world._all_equipped_records())
		var ignore: Array = KINDS.map(func(kind: String) -> float: return world._damage_reduction_ignore_percent(kind))
		evidence["enchant_%d_%d_%d" % [row[0], row[1], bless]] = [resistance, ignore]
		check(is_equal_approx(resistance, row[2]), "%d +%d elemental critical resistance %s, original %d" % [row[0], row[1], resistance, row[2]])
		check(ignore == [float(row[3]), float(row[4]), float(row[5])], "%d +%d ignore %s, original %s" % [row[0], row[1], str(ignore), str(row.slice(3, 6))])
	# A fire hit is critical less often; the physical one is not touched.
	bare()
	npc.melee_critical_rate = 40
	var fire: Array = criticals("fire")
	var plain: Array = criticals("")
	if not wear(213481, 8): return
	var guarded: Array = criticals("fire")
	evidence["fire_criticals"] = [fire.count(true), guarded.count(true), plain.count(true), criticals("").count(true)]
	check(guarded.count(true) < fire.count(true) and range(400).all(func(i: int) -> bool: return fire[i] or not guarded[i]), "a +8 dragon crystal takes 10%%p off elemental criticals: %s" % str(evidence.fire_criticals))
	check(criticals("") == plain, "and nothing off physical ones")
	npc.melee_critical_rate = 0
	# The ignore lowers a target's percent reduction and is never damage.
	if not wear(226348, 8): return
	var whole: int = dealt(npc)
	skills.status.set_modifiers(npc, "fixture", 60, {"source_melee_reduction_pct":50.0})
	var reduced: int = dealt(npc)
	skills.status.remove_modifiers(npc, "fixture")
	evidence["rune_hit"] = [whole, reduced]
	check(absi(reduced - roundi(whole * 0.58)) <= 1, "지배의 룬 +8 leaves 42%% of a 50%% reduction: %d -> %d" % [whole, reduced])

func criticals(element: String) -> Array:
	npc.attack_element = element
	var out: Array = []
	var least: int = 1000000
	var taken: Array = []
	for index: int in 400:
		taken.append(suffered(npc, 3000 + index))
		if taken[-1] > 0: least = mini(least, taken[-1])
	for amount: int in taken: out.append(amount > least * 1.25)
	npc.attack_element = ""
	return out

## 마: BuffBonus CastSpeedBonus of ten worn buff items.
func cast_speed() -> void:
	bare()
	for row: Array in [[143491,10], [143501,10], [143511,10], [143521,10], [143531,10], [143541,10], [54793,15], [245704,-1], [286632,-1], [320404,20]]:
		var value: int = int(world.equipment_buff523.buff_of(world.source_item_definition(row[0]).native_record).get("values", {}).get("cast_speed", 0))
		evidence["cast_%d" % row[0]] = value
		check(value > 0 if row[1] < 0 else value == row[1], "%d cast speed %d" % [row[0], value])
	world.equipped_catalog["변신"] = {}
	var before: float = world._skill_cooldown_factor()
	if not wear(54793, 0): return
	var after: float = world._skill_cooldown_factor()
	evidence["cooldown_factor"] = [before, after]
	check(is_equal_approx(world._active_item_buff_percent("cast_speed"), 15.0) and after < before, "영웅 변신 반지 shortens skill cooldowns: %s" % str(evidence.cooldown_factor))
	world.equipped_catalog["변신"] = world.catalog_db["변신"][0]
	refresh()
	check(world.equipment_buff523.buff_value("cast_speed") == 0 and world.equipment_buff523.buff_value("attack_speed") == 0, "a worn form card replaces the ring's form speeds")
	world.equipped_catalog["변신"] = {}

## Carried 가호: each original row once, whoever owns it.
func protection_items() -> void:
	bare()
	var base: Dictionary = numbers()
	var flat: int = int(world._pvp_stat("pvp_damage_reduction"))
	for row: Array in [[[96004],1,0], [[75764],2,0], [[123373],3,0], [[200723],5,0], [[245718],6,0], [[297828],7,1], [[328254],8,2], [[346911],9,3], [[371108],10,4], [[245718,371108],10,4]]:
		bare()
		var lines: Array = (row[0] as Array).map(func(id: int) -> Dictionary: return {"item_class_id":id, "amount":1, "bless_raw":1, "enchant":0})
		var staged: Dictionary = INVENTORY.stage(world, lines, {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
		if not check(staged.get("ok", false), "granted 가호 %s: %s" % [str(row[0]), str(staged.get("error", ""))]): continue
		world.inventory = staged.overrides.inventory
		world.item_instances = staged.overrides.item_instances
		refresh()
		var now: Dictionary = numbers()
		var expected: int = roundi((base.ai - row[1]) * (1.0 - row[2] / 100.0))
		evidence["protection_%s" % str(row[0])] = [base.ai, now.ai, expected]
		check(absi(now.ai - expected) <= 1, "가호 %s: a real AI hit %d -> %d, original -%d and -%d%% once = %d" % [str(row[0]), base.ai, now.ai, row[1], row[2], expected])
		check(int(world._pvp_stat("pvp_damage_reduction")) - flat == row[1] and is_equal_approx(world._pvp_stat("pvp_damage_reduction_pct"), row[2]), "its PvP numbers are the original ones")
		check(now.npc == base.npc and now.to_npc == base.to_npc and now.to_ai == base.to_ai, "가호 %s: monster combat unchanged" % str(row[0]))

## 바: half elixir PvP rows for an AI user, PvE rows for a monster.
func half_elixir() -> void:
	bare()
	var runtime = world.half_elixir
	if not check(runtime.link_bundled().get("ok", false), "half elixir source linked"): return
	var kept: Dictionary = runtime.state.duplicate(true)
	var data = runtime.source_for(runtime.state)
	var context: String = ""
	for pair: String in data.pairs:
		if data.enabled("HalfElixir", pair) or context.is_empty(): context = pair
	var base: Dictionary = numbers()
	for group: Array in [["PVPDamageReduction", "PVPDamageReductionPercent"], ["PVEDamageReduction"]]:
		var state: Dictionary = kept.duplicate(true)
		state.context = context
		state.points = 200
		for id: String in data.profile(context):
			if str(data.rules[id].type) in group: state.allocations[id] = 20
		if not check(state.allocations.size() == group.size(), "original rows of %s: %s" % [str(group), str(state.allocations)]): continue
		runtime.accept(state)
		var now: Dictionary = numbers()
		var pvp: bool = group.size() == 2
		var hit: String = "ai" if pvp else "npc"
		var other: String = "npc" if pvp else "ai"
		var expected: int = runtime.incoming(base[hit], "melee", false, pvp)
		evidence["half_elixir_" + hit] = [base[hit], now[hit], expected]
		check(expected < base[hit] and absi(now[hit] - expected) <= 1, "%s: a real hit %d -> %d, original %d" % [str(group), base[hit], now[hit], expected])
		check(now[other] == base[other] and now.to_ai == base.to_ai and now.to_npc == base.to_npc, "%s changes nothing else: %s -> %s" % [str(group), str(base), str(now)])
	runtime.accept(kept)

## 바: guardian Pierce*DamageReduction lowers the target's own reduction.
func guardian() -> void:
	bare()
	var growth = world.growth
	var kept: Array = growth.state.nodes.duplicate()
	var base: Dictionary = {}
	for kind: String in KINDS: base[kind] = [dealt(actor, kind), dealt(npc, kind)]
	# nodes -> gain on an AI user with both reductions, by kind
	for row: Array in [[["source523_2192"],1,1,1], [["source523_2192","source523_2752"],2,2,2], [["source523_2862"],2,2,2], [["source523_2282"],1,1,0]]:
		growth.state.nodes = kept + (row[0] as Array)
		growth._rebuild()
		world._invalidate_equipment_static()
		for index: int in 3:
			var kind: String = KINDS[index]
			var now: Array = [dealt(actor, kind), dealt(npc, kind)]
			evidence["guardian_%s_%s" % [str(row[0]), kind]] = [base[kind], now]
			check(now[0] - base[kind][0] == row[index + 1], "%s %s: an AI user takes %d more, original %d" % [str(row[0]), kind, now[0] - base[kind][0], row[index + 1]])
			check(now[1] == base[kind][1], "%s %s: a monster without a reduction takes the same" % [str(row[0]), kind])
		# Once also with a status reduction, and PvP ignore never on a monster.
		for target: TwilightMonster in [actor, npc]:
			skills.status.set_modifiers(target, "fixture", 60, {"reduction":50.0})
			var opened: int = dealt(target)
			var nodes: Array = growth.state.nodes
			growth.state.nodes = kept
			growth._rebuild()
			var closed: int = dealt(target)
			growth.state.nodes = nodes
			growth._rebuild()
			skills.status.remove_modifiers(target, "fixture")
			var gain: int = 0 if target == npc and str(row[0][0]) == "source523_2192" else int(row[1])
			check(opened - closed == gain, "%s through a status reduction: %d -> %d" % [str(row[0]), closed, opened])
	growth.state.nodes = kept
	growth._rebuild()
	refresh()

func learn(job: String, ids: Array, level: int) -> void:
	bare()
	world.job_class = job
	world.level = level
	for id: String in ids: skills.catalog.learned[id] = 1
	refresh()

## 사: PvP rows of learned skills.
func learned_skills() -> void:
	var saved: Array = [world.job_class, world.level]
	learn("요정", [], 95)
	var before: Dictionary = numbers()
	learn("요정", ["lmref_7f6f015b59980628"], 95)
	var after: Dictionary = numbers()
	evidence["엘리멘탈 실드"] = [before, after]
	check(int(world._pvp_stat("pvp_damage_reduction")) == 2, "엘리멘탈 실드: PvP reduction +2")
	check(before.npc - after.npc == 2 and before.ai - after.ai == 4, "its ordinary 2 against both, its PvP 2 against an AI user only: %s -> %s" % [before, after])
	for row: Array in [[79,0], [80,1], [85,2], [90,3]]:
		learn("다크엘프", [], row[0])
		before = numbers()
		learn("다크엘프", ["lm_888a50500b32fd03"], row[0])
		after = numbers()
		evidence["쉐도우 팽 %d" % row[0]] = [before, after]
		check(after.to_ai - before.to_ai == row[1] and world._pvp_outgoing_bonus("ranged") == 0, "쉐도우 팽 at %d: %d more melee damage to an AI user, original %d" % [row[0], after.to_ai - before.to_ai, row[1]])
		check(after.to_npc == before.to_npc and after.npc == before.npc and after.ai == before.ai, "쉐도우 팽 at %d: nothing against a monster" % row[0])
	learn("마법사", ["lm_b1922663d36bc890", "lmref_ff2bd7296caefb95"], 90)
	world.mp = 100000
	for stone: String in ["마력의 돌", "마력의 돌 (각인)"]: world.inventory[stone] = 100000
	var immune: Dictionary = skills.catalog.record_for("lm_b1922663d36bc890")
	check(skills.cast(immune), "이뮨 투 함(에이션트) is cast")
	check(int(world._pvp_stat("pvp_damage_reduction")) == 5 and is_equal_approx(world._pvp_stat("pvp_damage_reduction_pct"), 20.0), "it gives 5 and 20%% against an AI user: %s / %s" % [world._pvp_stat("pvp_damage_reduction"), world._pvp_stat("pvp_damage_reduction_pct")])
	check(world._pve_damage_after_item_buffs(10000, 0.0, "melee", true) == 7996 and world._pve_damage_after_item_buffs(10000, 0.0, "melee", false) == 10000, "and nothing at that stage against a monster")
	after = numbers()
	evidence["이뮨 투 함(에이션트)"] = after
	check(after.ai < after.npc * 0.85, "a real AI hit is weaker than an equal monster hit: %s" % str(after))
	bare()
	world.job_class = saved[0]
	world.level = saved[1]

## 사: debuffs that lower the target's PvP reduction.
func debuffs() -> void:
	var saved: Array = [world.job_class, world.level]
	learn("투사", ["lmref_579e8150f3948c93"], 90)
	var requires: Array = skills.catalog.record_for("lmref_579e8150f3948c93").source_approx523.requires
	for id: String in requires: skills.catalog.learned[id] = 1
	refresh()
	for target: TwilightMonster in [actor, npc]:
		for index: int in 200:
			world.rng.seed = 7000 + index
			world.skill_cooldowns.clear() # 87008 CastDelay 1500
			skills.approx_attack_spells(target, skills.attack_context("melee", false, true))
			if skills.status.modifier(target, "pvp_damage_reduction") != 0.0: break
		check(skills.status.modifier(target, "pvp_damage_reduction") == -10.0, "피어(임팩트) leaves its PvP reduction -10")
		var held: Dictionary = skills.status.debuffs[target.get_instance_id()].sources
		var name: String = ""
		for source: String in held:
			if held[source].get("values", {}).has("pvp_damage_reduction"): name = source
		var values: Dictionary = held[name].values.duplicate(true)
		var lowered: int = dealt(target)
		values.erase("pvp_damage_reduction")
		skills.status.remove_modifiers(target, name)
		skills.status.set_modifiers(target, "fixture", 60, values)
		var same: int = dealt(target)
		skills.status.remove_modifiers(target, "fixture")
		evidence["피어(임팩트) %s" % ("ai" if target == actor else "npc")] = [same, lowered]
		check(lowered - same == (10 if target == actor else 0), "피어(임팩트): %d -> %d" % [same, lowered])
	bare()
	world.job_class = saved[0]
	world.level = saved[1]
	# 그림리퍼의 저주 (item spell 63104, BuffBonus 177384).
	var curse: Dictionary = EQUIPMENT_SPELLS.buff_values(PROFILES.profile(63104))
	var found: float = 0.0
	for value: Variant in curse.values():
		if value is Dictionary: found += float(value.get("pvp_damage_reduction", 0.0))
	evidence["curse"] = curse
	check(found == -3.0, "그림리퍼의 저주 lowers PvP reduction by 3")
	for target: TwilightMonster in [actor, npc]:
		var clean: int = dealt(target)
		skills.status.set_modifiers(target, "fixture", 60, {"pvp_damage_reduction":found})
		check(dealt(target) - clean == (3 if target == actor else 0), "그림리퍼의 저주: %d -> %d" % [clean, dealt(target)])
		skills.status.remove_modifiers(target, "fixture")

## 아: BuffCardOptionAwakenLevelBonus 26913 (card 25293 아가씨) DamageReduction +2.
func option_awakening() -> void:
	bare()
	const ID := "source:m523:1:25293"
	var runtime = world.option_awakening
	var category: String = ""
	for name: String in runtime.core.definitions:
		if runtime.core.definitions[name].has(ID): category = name
	if not check(not category.is_empty(), "아가씨 has an option awakening"): return
	var row: Dictionary = runtime.core.definition(category, ID)
	evidence["아가씨"] = [row.stats, row.pending_options]
	check(int(row.stats.get("damageReduction", 0)) == 2 and row.pending_options.all(func(label: String) -> bool: return not label.contains("리덕션")), "its line is applied: %s, waiting %s" % [str(row.stats), str(row.pending_options)])
	for record: Dictionary in world.catalog_db[category]:
		if Cards.card_id(record) != ID: continue
		check(world.card_draw_fusion.receive_source_card(category, record, {"card_id":int(record.source_card_id)}).get("ok", false), "아가씨 owned")
		world.equipped_catalog[category] = record
	refresh()
	var before: int = world._damage_reduction_stat()
	runtime.progress.cards[category][ID] = {"experience":0, "awakened":true, "attempts":1, "failures":0}
	runtime.progress.revision = int(runtime.progress.revision) + 1
	refresh()
	check(world._damage_reduction_stat() - before == 2, "the awakened card adds 2 once: %d -> %d" % [before, world._damage_reduction_stat()])
	runtime.progress.cards[category].erase(ID)
	runtime.progress.revision = int(runtime.progress.revision) + 1
	world.equipped_catalog[category] = {}
	refresh()

## 룬 스트라이크's percent row (268692) has no receiver on an AI user: it stays
## listed as not applied.
func no_percent_receiver() -> void:
	var record: Dictionary = skills.catalog.record_for("lmref_8a3b534218ff7cbf")
	check(JSON.stringify(record).contains("PVPDamageReductionPercent"), "룬 스트라이크 still lists its percent row as not applied")
