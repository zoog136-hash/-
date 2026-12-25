extends "res://tests/original_proc_main_base.gd"
## Effects of 죽음 / CON / INT / WIS on actual Main (user decision 2026-12-24,
## docs/STAT_EFFECTS523.md): a killer's 죽음 raises the loss and the wearer's
## own lowers nothing, CON potion recovery, the one INT-reduced MP cost behind
## every check, payment and text, natural MP every 15 s, on worn gear and
## after loading a save.
## The expected numbers are written out here, not read from the code under test.
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const POPUP = preload("res://scripts/ui/original_ui/source_main_death_popup.gd")
const POSITIONS = preload("res://tests/active_source_test_positions.gd")
const SHOP_AMMO = preload("res://scripts/shop/source523_ammo.gd")
const DETAIL = preload("res://scripts/ui/original_ui/source_main_skill_detail.gd")
const STATS_WINDOW = preload("res://scripts/ui/original_ui/source_main_stat_detail_window.gd")
const WEIGHTLESS = preload("res://tests/weightless_bag.gd")
const TRIPLE := "lm_b9f1605d690c64f7"
const TELEPORT := "텔레포트"
const CON_GAITERS: int = 603 # 체력 각반, CON +1
const HEAVY_WEAPON: int = 8011
var consumables: Dictionary = {}

func job() -> String: return "마법사"
func marker() -> String: return "RULES523_STATFX"

func cases() -> void:
	world.deferred_save_enabled = false
	POSITIONS.leave_village(world)
	consumables = world.consumable_service.export_state()
	con_potion()
	int_cost()
	special_payments()
	texts()
	natural_mp()
	death_loss()
	immune_statuses()
	# Last: a load puts the character on another map.
	worn_and_loaded()

## Sets the base stat so that the final one (gear included) is `value`.
func final_stat(stat: String, value: int) -> void:
	var field: String = stat.to_lower() + "_stat"
	world.set(field, int(world.get(field)) + value - int(world._effective_attribute(stat)))
	world._invalidate_equipment_static()

func fresh(class_text: String, level: int = 80) -> void:
	prepare([], level)
	world.job_class = class_text
	world.equipped_items = {}
	world.equipped_ammo = ""
	world.inventory = {}
	world.item_instances = {}
	world.consumable_service.import_state(consumables.duplicate(true))
	world.patch523_owner_state_problem = ""
	world.ammo_unequipped = false
	world.pending_attack = {}
	world.skill_global_cooldown = 0.0
	world.mark_ownership_changed()
	world._invalidate_equipment_static()
	world.max_mp = 5000
	world.mp = 5000

## The cost at INT 45: 30 % less, the saved part rounded down.
func cost45(raw: int) -> int:
	return maxi(1, raw - int(floor(raw * 0.3 + 0.000001)))

## --- CON ---------------------------------------------------------------------
func con_potion() -> void:
	fresh("기사")
	final_stat("CON", 19)
	var plain: int = world._potion_heal(1000)
	var source: int = int(world._source_hp_potion_parameters(1000).heal_amount)
	for step: Array in [[8, 0], [20, 50], [29, 50], [30, 100], [40, 150], [49, 150], [50, 200], [70, 200]]:
		final_stat("CON", step[0])
		check(world._potion_heal(1000) - plain == step[1], "CON %d adds %d to a 1000 potion: %d" % [step[0], step[1], world._potion_heal(1000) - plain])
		check(int(world._source_hp_potion_parameters(1000).heal_amount) - source == step[1], "CON %d adds %d to an original potion: %d" % [step[0], step[1], int(world._source_hp_potion_parameters(1000).heal_amount) - source])

## Gear already worn counts, before and after an old-format save is loaded.
func worn_and_loaded() -> void:
	world.death_recovery.state = world.death_recovery.fresh()
	world.death_recovery.pending = {}
	fresh("기사")
	final_stat("CON", 19)
	var before: int = world._potion_heal(1000)
	var gear: String = grant(CON_GAITERS, 1)
	if gear.is_empty(): return
	for uid: String in world.item_instances:
		if str(world.item_instances[uid].name) == gear: world._equip_or_acquire_item(world.item_instances[uid].record, false, uid)
	check(world._effective_attribute("CON") >= 20 and world._potion_heal(1000) - before >= 50, "worn %s takes CON over 20 and the potion with it: CON %d, +%d" % [gear, world._effective_attribute("CON"), world._potion_heal(1000) - before])
	complete_collections()
	final_stat("INT", 45); final_stat("WIS", 23); final_stat("CON", 20)
	# A death the former rule recorded, as an older build saved it.
	var service: Object = world.death_recovery
	var record: Dictionary = {"id":"1", "at":int(service.now()), "map":world.active_map_id, "cause":"시험", "level":80, "exp":97, "exp_base":100, "cost":1, "exp_claimed":false, "item":{}, "item_claimed":true, "revived":true, "full_revive":false, "exempt":false, "death_stat_policy":{"value":3, "exp_reduction":3.0, "item_reduction":3.0}}
	service.state = service.fresh()
	service.state.merge({"next_id":2, "last_time":int(service.now()), "records":[record]}, true)
	var worn: Array = [world._effective_attribute("CON"), world._potion_heal(1000), paid({"id":"x", "mp":40})]
	if not check(world._save_game(true) == OK, "the character is saved"): return
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(not saved.has("natural_mp_elapsed") and not JSON.stringify(saved).contains("mp_cost_reduction"), "the save keeps its former fields")
	world._load_game(true)
	world.set_process(false)
	catalog = skills.catalog
	check([world._effective_attribute("CON"), world._potion_heal(1000), paid({"id":"x", "mp":40})] == worn and int(worn[2]) == 28, "the loaded save has the same effects: %s" % [worn])
	check(service.state.records.size() == 1 and int(service.state.records[0].exp) == 97 and int(service.state.records[0].exp_base) == 100, "an older death record is loaded unchanged")
	# The completed collections of the loaded save carry the last CON point.
	check(world.item_book523.state.registered.size() == collections.size() and int(world.item_book523.effect_totals().totals.get("con:flat", collected)) == collected, "the save keeps its completed collections")
	world.item_book523.import_state(null)
	world.equipment_collections.refresh_item_book_totals()
	world._invalidate_equipment_static()
	check(world._effective_attribute("CON") == 20 - collected and world._potion_heal(1000) == int(worn[1]) - 50, "without the completed collection CON %d gives 5%% less: %d" % [world._effective_attribute("CON"), world._potion_heal(1000)])
	evidence["worn"] = {"item":gear, "collections":collections, "collection_con":collected, "con_potion_cost":worn}

## Completes original 아이템 컬렉션 that give CON, INT or WIS, one of each.
var collections: Array = []
var collected: int = 0
func complete_collections() -> void:
	var book: RefCounted = world.item_book523
	if not check(book.ready(), "the original item collections"): return
	var before: int = world._effective_attribute("CON")
	var next: Dictionary = {"schema":1, "revision":0, "registered":{}, "legacy_links":{}}
	var found: Dictionary = {}
	for cid: String in book.source.active_order:
		var types: Array = book.source.effects_of(cid).map(func(effect: Dictionary) -> String: return str(effect.get("type", "")) if not book.stat_key(effect).is_empty() else "")
		for type: String in ["Constitution", "Intelligence", "Wisdom"]:
			if found.has(type) or not types.has(type): continue
			found[type] = cid
			next.registered[cid] = {}
			for card: Dictionary in book.source.collection(cid).cards: next.registered[cid][str(card.id)] = {}
	next["schema"] = book.fresh().schema
	book.import_state(next)
	world.equipment_collections.refresh_item_book_totals()
	world._invalidate_equipment_static()
	collections = next.registered.keys()
	collected = world._effective_attribute("CON") - before
	check(found.size() == 3 and collected >= 1, "completed collections give CON, INT and WIS: %s, CON +%d" % [found, collected])

## MP the payment of `skill` takes.
func paid(skill: Dictionary) -> int:
	world.mp = 4000
	return 4000 - int(world.mp) if skills.spend(skill) else -1

## --- INT ---------------------------------------------------------------------
## Check and payment agree on `cost`: one MP less is refused and takes nothing.
func boundary(label: String, skill: Dictionary, cost: int) -> void:
	world.mp = cost - 1
	check(skills.cost_reason(skill) == "MP 부족" and not skills.spend(skill) and int(world.mp) == cost - 1, "%s: %d MP is refused" % [label, cost - 1])
	world.mp = cost
	check(skills.cost_reason(skill).is_empty() and skills.spend(skill) and int(world.mp) == 0, "%s: exactly %d MP pays %s: %s, %d left" % [label, cost, skill.get("mp"), skills.cost_reason(skill), world.mp])

func int_cost() -> void:
	fresh("마법사")
	var rows: Dictionary = {}
	for step: Array in [[8, 5], [20, 13], [25, 16], [30, 20], [35, 23], [38, 25], [45, 30], [50, 30]]:
		final_stat("INT", step[0])
		check(paid({"id":"x", "mp":1000}) == 1000 - 10 * int(step[1]), "INT %d saves %d%%" % step)
		rows[step[0]] = paid({"id":"x", "mp":40})
	check(rows == {8:38, 20:35, 25:34, 30:32, 35:31, 38:30, 45:28, 50:28}, "a 40 MP cast: %s" % [rows])
	check(paid({"id":"x", "mp":1}) == 1 and paid({"id":"x", "mp":0}) == 0, "1 MP never becomes free, 0 stays 0")
	check(paid({"id":"x", "mp":100, "mp_exact":true}) == 100, "an upkeep payment is not reduced")
	# The pulse of a toggle aura pays its full MP.
	world.active_skill_buffs = {"유지":{"skill_id":"x", "remaining":99.0, "reference_pulse":{"interval":1.0, "mp":100}}}
	world.mp = 1000
	skills.PUBLIC_COMBAT.pulse(skills, "유지", world.active_skill_buffs["유지"], 1.0)
	check(int(world.mp) == 900, "the upkeep of an aura stays 100: %d left" % world.mp)
	world.active_skill_buffs.clear()
	# One ordinary original skill, through its real cast.
	var ordinary: Dictionary = {}
	var refused: Array = []
	var victim: TwilightMonster = spawn(Vector2(30, 0))
	world.selected_monster = victim
	for record: Dictionary in catalog.records:
		if str(record.get("class", "")) != "마법사" or bool(record.get("local_design", false)): continue
		learn(record)
		var skill: Dictionary = catalog.resolve(record)
		if str(skill.get("mode", "")) != "attack" or str(skill.get("shape", "single")) != "single" or int(skill.get("mp", 0)) < 10 or int(skill.get("hp", 0)) > 0 or not skill.get("items", {}).is_empty() or skill.has("spell_move523"): continue
		if skills.ready(record, true): ordinary = record; break
		refused.append([skill.name, world.hud.message_label.text])
	if check(not ordinary.is_empty(), "an original 마법사 skill that only costs MP: %s" % [refused]):
		var skill: Dictionary = catalog.resolve(ordinary)
		var cost: int = cost45(int(skill.mp))
		boundary(str(skill.name), skill, cost)
		world.mp = cost - 1
		check(not skills.ready(ordinary) and not skills.cast(ordinary, false) and int(world.mp) == cost - 1, "%s: AUTO and a press refuse one MP less" % skill.name)
		world.mp = cost
		check(skills.ready(ordinary) and skills.cast(ordinary, false) and int(world.mp) == 0, "%s: the cast pays %d of %d: %d left, %s" % [skill.name, cost, skill.mp, world.mp, world.hud.message_label.text])
		evidence["ordinary"] = [skill.name, skill.mp, cost]
		# AUTO's 최소 잔여 MP counts what the cast really takes.
		skills.auto_reserve_mp = 100
		world.mp = 100 + cost
		check(skills.cost_reason(skill).is_empty(), "%s leaves the 100 MP AUTO must keep" % skill.name)
		world.mp = 100 + cost - 1
		check(skills.cost_reason(skill) == "최소 잔여 MP", "%s: one MP less is under AUTO's reserve: %s" % [skill.name, skills.cost_reason(skill)])
		skills.auto_reserve_mp = 0
	world._clear_combat_actions()
	world._clear_monsters()
	# An existing job skill (world._skill_ready / _spend_skill_mp).
	var legacy: Dictionary = {"name":"statfx_job", "mp":40, "effect":"heal"}
	world.mp = 27
	check(not world._spend_skill_mp(legacy) and int(world.mp) == 27, "a job skill refuses 27 MP")
	world.mp = 28
	check(world._spend_skill_mp(legacy) and int(world.mp) == 0, "a job skill pays 28 of 40")

func learn(record: Dictionary) -> void:
	catalog.learned = {str(record.id):1}
	catalog.revision += 1

func grant(id: int, amount: int, bless: int = 1) -> String:
	if not check(SUPPLY.commit(world, [{"item_class_id":id, "amount":amount, "bless_raw":bless, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}), "item %d x%d is granted: %s" % [id, amount, world.hud.message_label.text]): return ""
	for uid: String in world.item_instances:
		if int(world.item_instances[uid].get("record", {}).get("source_item_class_id", 0)) == id: return str(world.item_instances[uid].name)
	return ""

func special_payments() -> void:
	# Material: a receipted 마력의 돌 stack, paid by spend_original_skill_materials.
	fresh("마법사")
	final_stat("INT", 45)
	var stone: String = grant(254, 50)
	var material: Dictionary = {}
	for record: Dictionary in catalog.records:
		if str(record.get("class", "")) != "마법사": continue
		var skill: Dictionary = catalog.resolve(record)
		if skill.get("items", {}).keys() == ["마력의 돌"] and int(skill["items"]["마력의 돌"]) <= 20 and int(skill.get("mp", 0)) >= 10 and int(skill.get("hp", 0)) == 0 and str(skill.get("source523_block_reason", "")).is_empty() and not bool(skill.get("runtime_blocked", false)):
			material = skill; break
	if check(not stone.is_empty() and not material.is_empty(), "a 마법사 skill paid with a stone stack"):
		check(not skills.material_plan(material).get("physical_materials", []).is_empty(), "%s is paid from the receipted stack" % material.name)
		boundary("재료 " + str(material.name), material, cost45(int(material.mp)))
		check(in_stacks(stone) == 50 - int(material["items"]["마력의 돌"]), "one payment takes the stones once: %d" % in_stacks(stone))
		evidence["material"] = [material.name, material.mp, cost45(int(material.mp))]
	# Ammunition and toggle: 트리플 애로우 fires the shop's worn arrows. (No arrow is a
	# receipted native stack today: patch523_ammo.current_profile leaves items
	# with an equipment slot out.)
	fresh("요정")
	final_stat("INT", 45)
	var bow: Dictionary = {}
	for record: Dictionary in world.catalog_db.get("아이템", []):
		if str(record.get("slot", "")) == "weapon" and world._normalized_weapon_type(str(record.get("type", ""))) == "활" and not bool(record.get("source_test_item", false)): bow = record; break
	var arrow: String = ""
	for id: String in SHOP_AMMO._items():
		var spec: Dictionary = SHOP_AMMO._items()[id]
		if str(spec.family) == "화살" and not SHOP_AMMO.definition(world._find_catalog_item_record(str(spec.name))).is_empty(): arrow = str(spec.name); break
	world.inventory[arrow] = 30
	world.equipped_ammo = arrow
	world.mark_ownership_changed()
	world.equipped_items["weapon"] = bow.duplicate(true)
	world._invalidate_equipment_static()
	var triple: Dictionary = catalog.record_for(TRIPLE)
	learn(triple)
	var firing: Dictionary = skills.progression.repeat_skill(triple)
	if check(not arrow.is_empty() and not firing.is_empty() and world._current_ammo_name() == arrow, "a bow, the shop's worn arrows and 트리플 애로우: %s" % arrow):
		check(skills.material_plan(firing).get("spent", {}).get(arrow, 0) == 3, "the shot is paid with the worn arrows: %s" % [skills.material_plan(firing)])
		world.mp = 1
		check(skills.cast(triple, true) and skills.progression.is_on(triple) and int(world.mp) == 1, "switching it ON costs nothing")
		boundary("탄약 트리플 애로우", firing, cost45(int(firing.mp)))
		check(int(world.inventory[arrow]) == 27, "one shot takes its 3 arrows once: %d left" % world.inventory[arrow])
		check(skills.cast(triple, true) and not skills.progression.is_on(triple), "and OFF again")
		evidence["ammunition"] = [firing.mp, cost45(int(firing.mp))]
	# A toggle whose own cast costs MP.
	fresh("기사")
	final_stat("INT", 45)
	var toggle: Dictionary = {}
	var refused: Array = []
	for record: Dictionary in catalog.records:
		var skill: Dictionary = catalog.resolve(record)
		if str(skill.get("mode", "")) not in ["toggle_proc", "local_toggle"] or int(skill.get("mp", 0)) < 4 or not skill.get("items", {}).is_empty() or bool(skill.get("runtime_blocked", false)): continue
		if str(record.get("class", "")) in ["", "공용"]: continue
		world.job_class = str(record["class"])
		learn(record)
		if skill.get("weapons", []).is_empty(): world.equipped_items = {}
		else:
			for item: Dictionary in world.catalog_db.get("아이템", []):
				if str(item.get("slot", "")) == "weapon" and world._normalized_weapon_type(str(item.get("type", ""))) == str(skill.weapons[0]): world.equipped_items = {"weapon":item.duplicate(true)}; break
		world._invalidate_equipment_static()
		final_stat("INT", 45)
		world.mp = 4000
		if skills.ready(record, true): toggle = record; break
		refused.append([world.job_class, skill.name, world._current_weapon_type(), world.hud.message_label.text])
	# Most toggles switch for free (their procs take a material); 트리플 애로우
	# above is the toggle that pays MP. One whose switch costs MP pays the same.
	check(refused.is_empty() or not toggle.is_empty(), "the toggles whose switch costs MP can be used: %s" % [refused])
	if not toggle.is_empty():
		var skill: Dictionary = catalog.resolve(toggle)
		var cost: int = cost45(int(skill.mp))
		world.mp = cost - 1
		check(not skills.cast(toggle, true) and int(world.mp) == cost - 1, "토글 %s: %d MP is refused" % [skill.name, cost - 1])
		world.mp = cost
		check(skills.cast(toggle, true) and int(world.mp) == 0, "토글 %s: ON pays %d of %d: %d left" % [skill.name, cost, skill.mp, world.mp])
		evidence["toggle"] = [world.job_class, skill.name, skill.mp, cost]
	# Teleport to a remembered place.
	fresh("마법사")
	final_stat("INT", 45)
	var teleport: Dictionary = catalog.record_for(TELEPORT)
	learn(teleport)
	var skill: Dictionary = catalog.resolve(teleport)
	var travel: Object = world.growth.travel
	var state: Dictionary = world.growth.state.duplicate(true)
	state.emblems["eva"] = {"stage":30, "attempts":10, "spent":0, "guaranteed":false, "absolute":0, "absolute_grades":[1, 2, 3, 4, 5]}
	world.growth.restore(state)
	var marked: Dictionary = travel.remember("기억", int(world.growth.state.revision))
	var offer: Dictionary = travel.quote(0, {"kind":"original", "id":str(teleport.id)}, world.active_map_id, int(world.growth.state.revision))
	if check(int(skill.get("mp", 0)) > 0 and bool(offer.get("ok", false)), "텔레포트 to a remembered place is offered: %s %s" % [marked.get("message"), offer.get("message")]):
		var cost: int = cost45(int(skill.mp))
		check(int(offer.mana) == cost and str(offer.message).contains("MP %d" % cost), "텔레포트 costs %d of %d: %s" % [cost, skill.mp, offer.message])
		world.mp = cost
		var used: Dictionary = travel.travel(0, {"kind":"original", "id":str(teleport.id)}, world.active_map_id, int(world.growth.state.revision))
		check(bool(used.get("ok", false)) and int(world.mp) == 0, "and pays it: %s, %d left" % [used.get("message"), world.mp])
		evidence["teleport"] = [skill.mp, cost]

## --- Texts -------------------------------------------------------------------
func texts() -> void:
	fresh("마법사")
	final_stat("INT", 45); final_stat("CON", 30); final_stat("WIS", 25)
	world._update_hud()
	var state: Dictionary = world.hud.character_state
	var lines: Dictionary = {}
	for card: Dictionary in STATS_WINDOW.groups(state).left:
		for row: Array in card.rows: lines[str(card.code) + ":" + str(row[0])] = str(row[1])
	check(lines.get("CON:물약 HP 회복") == "10%" and lines.get("INT:MP 소모 감소") == "30%" and lines.get("WIS:MP 회복(틱)") == "7", "the stat window shows the three effects: %s" % [lines])
	var sheet: Dictionary = world.investment_sheet({"CON":10})
	check(sheet.get("물약 HP 회복") == 15 and sheet.get("MP 소모 감소") == 30 and sheet.get("MP 회복(틱)") == 7, "and the stat investment preview")
	# A published stat change is the next cast's cost.
	world.int_stat -= 25
	world._update_hud()
	check(paid({"id":"x", "mp":100}) == 87, "INT 20 after a publish costs 87 of 100")
	var record: Dictionary = {"name":"statfx", "mp":40, "hp":0, "activation":"active"}
	check((DETAIL as Script).call("readout", record, record, [], 30).has(["MP", "28"]), "the original skill detail shows the final cost")

## --- WIS ---------------------------------------------------------------------
func recovered(seconds: float, step: float = 1.0) -> int:
	world.set("natural_mp_elapsed", 0.0)
	world.mp = 100
	var left: float = seconds
	while left > 0.0:
		world._tick_catalog_recovery(minf(step, left))
		left -= step
	return int(world.mp) - 100

func natural_mp() -> void:
	for row: Array in [["마법사", 80, 25, 7], ["마검사", 80, 25, 9], ["기사", 39, 9, 1], ["기사", 40, 10, 3], ["요정", 92, 4, 2]]:
		fresh(row[0], row[1])
		final_stat("WIS", row[2])
		check(recovered(14.0) == 0, "%s: nothing before 15 s" % row[0])
		check(recovered(15.0) == row[3], "%s Lv.%d WIS %d: %d every 15 s, not %d" % [row[0], row[1], row[2], row[3], recovered(15.0)])
	fresh("마법사")
	final_stat("WIS", 25)
	world.hud.log_history.clear()
	world.deferred_save_enabled = true
	world.deferred_save.cancel()
	check(recovered(60.0) == 28 and world.hud.log_history.is_empty() and not world.deferred_save.pending(), "a minute gives 28 MP without a log line or a save: %s" % [world.hud.log_history])
	world.deferred_save_enabled = false
	world.mp = world._effective_max_mp() - 2
	world._tick_catalog_recovery(15.0)
	check(int(world.mp) == world._effective_max_mp(), "it stops at the maximum")
	world.hp = 0
	check(recovered(15.0) == 0, "a dead character recovers nothing")
	world.hp = 1000
	# The 30 s clock of the item recovery is its own.
	world._refresh_equipment_effects()
	world.equipment_effects.mp_tick_amount = 5
	world.mp_recovery_elapsed = 0.0
	check(recovered(30.0) == 14 + 5, "item recovery adds its own 5 at 30 s: %d" % recovered(30.0))
	world.equipment_effects_dirty = true
	# Half the carried weight stops it.
	WEIGHTLESS.weigh(world)
	var heavy: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % HEAVY_WEAPON)
	var count: int = 0
	while world._inventory_total_weight() * 2 < world._carrying_capacity() and count < 4000:
		count += 50
		world.inventory[str(heavy.name)] = count
		world.mark_ownership_changed()
	check(world._inventory_total_weight() * 2 >= world._carrying_capacity() and recovered(15.0) == 0, "from half the carried weight there is no recovery: %d / %d" % [world._inventory_total_weight(), world._carrying_capacity()])
	world.inventory = {}
	world.mark_ownership_changed()
	WEIGHTLESS.apply(world)

## --- Status immunity ---------------------------------------------------------
## A job status skill on an immune monster never lands and never logs 성공; on
## any other monster it still does.
func immune_statuses() -> void:
	fresh("마법사")
	var casts: Dictionary = {
		"poison":func(target: TwilightMonster) -> bool: return world._cast_poison_skill(target, 0),
		"fear":func(target: TwilightMonster) -> bool: return world._cast_fear_skill(target, 0),
		"hold":func(target: TwilightMonster) -> bool: return world._cast_hold_skill(target, 0),
		"silence":func(target: TwilightMonster) -> bool: return world._cast_silence_skill(target, 0)}
	evidence["immune"] = {}
	world.resolving_combat_action = true
	for kind: String in casts:
		var seen: Array = []
		for immune: bool in [true, false]:
			var target: TwilightMonster = spawn(Vector2(60, 0))
			target.status_immunities = [kind] if immune else []
			var landed: int = 0
			var logged: int = 0
			for i: int in 60:
				world.hud.log_history.clear()
				if casts[kind].call(target): landed += 1
				if str(world.hud.log_history).contains("성공"): logged += 1
			seen.append([landed, logged])
			target.free()
		evidence["immune"][kind] = seen
		check(seen[0] == [0, 0] and seen[1][0] > 0 and seen[1][0] == seen[1][1], "%s: 60 casts on an immune and an ordinary monster [landed, logged 성공]: %s" % [kind, seen])
	world.resolving_combat_action = false
	world._clear_combat_actions()
	world.selected_monster = null

## --- 죽음 ---------------------------------------------------------------------
func die(killer: int = -1) -> Dictionary:
	var service: Object = world.death_recovery
	service.state = service.fresh()
	service.pending = {}
	world.exp_need = 10000000
	world.experience = 5000000
	world.hp = 1
	if killer >= 0:
		service.pvp_killer = "상대"
		service.set("pvp_killer_death", killer)
	service.begin_death("시험")
	service.pvp_killer = ""
	service.set("pvp_killer_death", 0)
	var entry: Dictionary = service.state.records[-1] if not service.state.records.is_empty() else {}
	if service.state.records.is_empty(): service.pending = {}
	check(not entry.is_empty() and int(world.experience) == 5000000 - int(entry.get("exp", 0)), "the recorded loss is taken")
	return entry

func death_loss() -> void:
	fresh("기사")
	var service: Object = world.death_recovery
	var origin: Vector2 = world.player.global_position
	for radius: int in range(0, 6000, 192):
		if not bool(service.death_policy().exempt): break
		for step: int in 8:
			world.player.global_position = origin + Vector2.from_angle(TAU * step / 8.0) * radius
			if world._is_walkable_world(world.player.global_position) and not bool(service.death_policy().exempt): break
	if not check(not bool(service.death_policy().exempt), "a place where a death costs experience"): return
	service.popup_delay_override = 0.0
	var base: int = int(die().get("exp", 0))
	check(absi(base - 500000) <= 5000, "a monster's kill costs the fixed 5%%: %d" % base)
	# The wearer's own 죽음 changes neither kind of death.
	var worn: Dictionary = {}
	for record: Dictionary in world.catalog_db.get("아이템", []):
		var key: String = service.source.death_stat_item_id(record, str(record.get("sourceId", "")))
		if not key.is_empty() and int(service.source.item_death_stats.get(key, 0)) >= 3 and int(world.catalog_item_variant_count.get(str(record.name), 0)) == 1 and not bool(service.source.items[key].TestItem): worn = record; break
	if check(not worn.is_empty(), "an original item with 죽음"):
		world.inventory[str(worn.name)] = 1
		world.item_instances["970010"] = {"name":str(worn.name), "record":worn.duplicate(true), "level":0, "locked":true}
		world.equipped_items["ring1"] = {"name":str(worn.name), "instance_id":"970010"}
		var stats: Dictionary = service.death_stats()
		check(int(stats.value) >= 3 and not stats.has("exp_reduction") and not stats.has("item_reduction"), "%s gives 죽음 and no relief: %s" % [worn.name, stats])
		check(int(die().get("exp", 0)) == base and int(die(0).get("exp", 0)) == base, "worn 죽음 %d: the same loss" % int(stats.value))
	# The killer's 죽음: +0.3 percentage points per 3.
	var rows: Dictionary = {}
	for step: Array in [[0, 0], [2, 0], [3, 30000], [5, 30000], [6, 60000], [9, 90000], [12, 120000], [50, 480000], [500, 480000]]:
		var entry: Dictionary = die(step[0])
		rows[step[0]] = int(entry.get("exp", 0)) - base
		check(rows[step[0]] == step[1] and int(entry.get("exp_base", base)) == base, "killer 죽음 %d adds %d: %d" % [step[0], step[1], rows[step[0]]])
	evidence["death"] = {"base":base, "extra":rows}
	die(9)
	var popup: RefCounted = POPUP.new()
	popup._service = service
	popup._entry_id = str(service.state.dead_id)
	var model: Dictionary = popup.model()
	check(model.get("extra_text") == "추가 손실 0.9%" and bool(model.get("raised", false)) and not bool(model.reduced) and str(model.text_after) == "-%d (5.9%%)" % (base + 90000) and str(model.text_before) == "-%d (5.0%%)" % base, "the death window names the raised loss: %s" % [model])
	# A death recorded by the former rule still opens with its reduction.
	if service.state.records.is_empty(): return
	var old: Dictionary = service.state.records[-1]
	old.exp = 97; old["exp_base"] = 100
	old["death_stat_policy"] = {"value":3, "exp_reduction":3.0, "item_reduction":3.0}
	model = popup.model()
	check(bool(model.reduced) and str(model.defense_text) == "손실 방어 3.0%", "an old record keeps its own text")
	# An AI user's strike hands over its 죽음 (none has one today).
	service.state = service.fresh()
	var actor: Node = load("res://scripts/ai_users/ai_user_actor.gd").new()
	actor.user_id = "statfx"; actor.monster_name = "강자"
	actor.set("death_stat", 9)
	var seen: Array = []
	actor.player_hit.connect(func(_a: Variant, _b: Variant, _c: Variant) -> void: seen.append([service.pvp_killer, service.get("pvp_killer_death")]))
	world.hp = 1000
	var available: bool = world.ai_users._player_available(actor)
	if available: world.ai_users._strike_player(actor, "melee")
	check(not available or (seen == [["강자", 9]] and service.get("pvp_killer_death") == 0), "an AI user's strike carries its 죽음: %s" % [seen])
	evidence["ai_strike"] = [available, seen]
	actor.free()
	var zero: bool = true
	for entry: Dictionary in world.ai_users.state.state.roster.values(): zero = zero and int(world.ai_users.stats_for(entry).get("death_stat", -1)) == 0
	check(zero, "no AI user has a 죽음 value yet")
