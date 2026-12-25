extends "res://tests/original_proc_main_base.gd"
## 총사 아머 피어싱, 광전사 크리티컬 크래쉬 and 익스플로전 on actual Main: three
## skills of the original that did not exist here (combat_book_spells523.gd).
## Expected numbers are read from the original rows in this file.
const NEW_SKILLS = preload("res://scripts/skills/combat_book_spells523.gd")
const BOOK = preload("res://scripts/loot/patch523_skill_book.gd")
const HOST_BOOKS = preload("res://scripts/shop/host_skill_books523.gd")
const DETAIL = preload("res://scripts/ui/original_ui/source_main_skill_detail.gd")
const ICONS = preload("res://scripts/ui/source523_skill_buff_images.gd")
const AI_USER = preload("res://scripts/ai_users/ai_user_actor.gd")
const CLOCK = preload("res://tests/combat_test_clock.gd")
const PIERCING = "m523:spell:17584"
const CRASH = "m523:spell:48691"
const BLAST = "m523:spell:113702"
const LEAP = "lmref_0c3194d7420a7cb5"
const STONE = "인장석"
const CELL = 48.0
## [skill, spell, job, level, grade, card, book items, merchant row (0 = drop), dropped item]
const SKILLS = [
	[PIERCING, 17584, "총사", 65, "영웅", 14461, [75474, 98114, 98274, 163944], 0, 98274],
	[CRASH, 48691, "광전사", 70, "전설", 15301, [157871, 158081, 159211], 0, 158081],
	[BLAST, 113702, "광전사", 30, "일반", 24282, [335302, 335312, 335322], 51722, 0]]
var who: String = "광전사"
var held: String = "도끼"

func job() -> String: return who
func marker() -> String: return "MISSING_ORIGINAL_SKILLS"
func weapon() -> Dictionary: return {"name":"검증 무기", "slot":"weapon", "type":held, "small_damage":10, "large_damage":10, "str":50}

func cases() -> void:
	if not check(SKILLS.all(func(row: Array) -> bool: return catalog.by_id.has(row[0])), "the three skills exist"): return
	find_open_ground()
	for part: Callable in [rows, option_rows, books, armour_piercing, critical_crash, shield_crash, counters, explosion, pictures, switch_and_notices, leap, other_classes, window_text, save_and_load, damage_and_cost, payment]:
		print("PART ", part.get_method())
		await part.call()
		await create_timer(2.5).timeout

func find_open_ground() -> void:
	var start: Vector2 = world.player.global_position
	for i: int in 3000:
		var spot: Vector2 = world._random_walkable_position(start, 96, 3000) if i > 0 else start
		if not spot.is_finite(): continue
		world.player.global_position = spot
		if not world._skill_zone_blocked() and [Vector2(300, 0), Vector2(0, 100), Vector2(-100, 0), Vector2(0, -100), Vector2(300, 90)].all(func(to: Vector2) -> bool: return world._has_line_of_sight_world(spot, spot + to) and world._has_line_of_sight_world(spot + to, spot)): return
	check(false, "open ground")

func learn(ids: Array, level: int = 90) -> void:
	prepare([], level)
	skills.event_counts.clear()
	skills.status.clear()
	for id: String in ids: catalog.learned[id] = 1
	catalog.revision += 1
	world.skill_global_cooldown = 0.0
	world.pending_attack.clear()
	world.selected_monster = null
	world.hud.message_label.text = ""

func said() -> String: return str(world.hud.message_label.text)

## {type name: bonus rows} of a BuffClass or SpellClass at spell level 0.
func bonuses(id: int, buff: bool = true) -> Dictionary:
	var result: Dictionary = {}
	for link: Dictionary in SOURCE.related("BuffBonus" if buff else "SpellBonus", "BuffClassID" if buff else "SpellClassID", id):
		if int(link.MinSpellLevel) != 0: continue
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		var name: String = str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name)
		if not result.has(name): result[name] = []
		result[name].append(bonus)
	return result

func text(id: Variant) -> String:
	return str(SOURCE.row("DescData_Korean", int(id)).get("Description", "")).replace("\r\n", "\n").strip_edges()

func rows() -> void:
	for row: Array in SKILLS:
		var record: Dictionary = catalog.by_id[row[0]]
		var spell: Dictionary = SOURCE.row("SpellClass", row[1])
		var limit: Array = SOURCE.related("SpellLearnLimit", "SpellClassID", row[1])
		var card: Dictionary = SOURCE.row("BuffCard", row[5])
		check(record.name == text(spell.DescID) and record.desc == text(spell.EffectDescID) and str(record.desc).contains("획득처 : " + ("마법 상인" if row[7] > 0 else "몬스터 드롭")), "%s: original name and text" % record.name)
		check(limit.size() == 1 and int(limit[0].CharacterMinLevel) == row[3] and int(limit[0].ClassID) == int(catalog.source523.bindings.class_ids[row[2]]) and record.classes == [row[2]] and catalog.minimum_level_for(record) == row[3], "%s: %s, level %d" % [record.name, row[2], row[3]])
		check(int(card.SpellClassID) == row[1] and record.grade == row[4], "%s: grade %s of card %d" % [record.name, card.GradeID, row[5]])
		check(catalog.original_spell_bound(record) and not bool(record.get("runtime_blocked", false)), "%s runs" % record.name)
		check(int(spell.IconID) > 0 and ICONS.describe_skill(record).get("status", "") != "host_skill_binding_missing", "%s has its original picture: %s" % [record.name, ICONS.describe_skill(record).get("status", "")])
		check(catalog.records.filter(func(other: Dictionary) -> bool: return str(other.name) == str(record.name) and not other.has("equipment_spell523") and not other.has("map_spell523")).size() == 1, "%s once" % record.name)
	var crash: Dictionary = bonuses(int(bonuses(48691, false).BuffClassID[0].Value))
	check(catalog.by_id[CRASH].stats == {"meleeCrit":int(crash.MeleeCritical[0].Value), "meleeCritDamage":int(crash.CriticalMeleeDamage[0].Value)} and catalog.by_id[CRASH].stats == {"meleeCrit":50, "meleeCritDamage":5}, "critical rows: %s" % [catalog.by_id[CRASH].stats])
	check(str(catalog.by_id[PIERCING].activation) == "passive" and str(catalog.by_id[CRASH].activation) == "passive" and str(catalog.by_id[BLAST].mode) == "toggle_proc", "two passives, one ON/OFF")

func option_rows() -> void:
	for id: String in [PIERCING, CRASH, BLAST]:
		var entry: Dictionary = PROCS.data()[id].duplicate(true)
		entry.options = entry.options.filter(func(option: Dictionary) -> bool: return option.has("option"))
		var option: Dictionary = entry.options[0]
		var row: Dictionary = SOURCE.row("InvokeOption", int(option.option))
		var link: Dictionary = bonus_of(int(option.link))
		check(entry.options.size() == 1 and int(link.BonusApplicationTargetID) == int(option.option) and is_equal_approx(float(link.Value) / 1000000.0, float(option.chance)), "%s chance %s" % [entry.name, option.chance])
		check(int(row.Param1) == int(option.spell) and row.BySpellAttack == false and not bool(row.Param4) and not bool(row.Param5) and int(row.AttackTypeID) == 0, "%s runs %d on any landed normal attack" % [entry.name, option.spell])
		check(is_equal_approx(float(SOURCE.row("SpellClass", int(option.spell)).CastDelay) / 1000.0, float(option.get("reuse", 0))), "%s reuse" % entry.name)
		check_waves(entry, option)
	var piercing: Dictionary = PROCS.data()[PIERCING].options[0]
	var groups: Callable = func(group: int) -> Array: return SOURCE.related("WeaponTypeForWeaponGroup", "WeaponGroupID", group).map(func(row: Dictionary) -> int: return int(row.WeaponTypeID))
	check(groups.call(int(SOURCE.row("InvokeOption", 18931).WeaponGroupID)) == piercing.weapons.map(func(type: float) -> int: return int(type)), "아머 피어싱 with guns")
	check(int(piercing.weaken.seconds) == read_value(105491, "SpellDebuffMinDuration") and read_value(105491, "SpellDebuffMinDuration") == read_value(105491, "SpellDebuffMaxDuration"), "for 16 s")
	check(int(piercing.weaken.reduction_percent) == int(bonuses(read_value(105491, "BuffClassID")).DamageReductionDecreasePercent[0].Value) / 10000 and int(piercing.weaken.reduction_percent) == 10, "10%")
	var crash: Dictionary = PROCS.data()[CRASH].options[0]
	check(groups.call(read_value(74202, "WeaponGroup")) == crash.weapons.map(func(type: float) -> int: return int(type)) and int(crash.strip) == read_value(74202, "SpellBuffGroup") and str(SOURCE.row("BuffGroup", int(crash.strip)).Name) == "buff_보호막", "실드 크래쉬: axe and spear, the shield group")
	var blast: Dictionary = PROCS.data()[BLAST].options[0]
	var invoke: Dictionary = SOURCE.row("InvokeOption", 19752)
	check(blast["items"] == {catalog.source523.bindings.material_inventory_keys[str(int(invoke.MaterialTypeID))].inventory_key:float(invoke.MaterialAmount)} and catalog.by_id[BLAST].proc_items == {STONE:7}, "7 인장석")
	check(read_value(113702, "ToggleOnSpellClassID") == 113772 and read_value(113772, "BuffClassID") == 89352, "OFF 113702, ON 113772")
	# 리프 어택 with it ON: 113642 -> 113792 -> 113802 -> 113302 (the leap) -> 113312.
	var landing: Dictionary = PROCS.data()[BLAST].options[1]
	var swap: Dictionary = bonus_of(int(landing.link))
	check(int(swap.Value) == 113792 and int(swap.BonusApplicationTargetID) == 113642 and read_value(113802, "NextSpellClassID") == 113302 and read_value(113302, "NextSpellClassID") == int(landing.spell) and int(catalog.source523.bindings.skills[LEAP].spell_id) == int(landing.leap[0]), "the leap of 리프 어택")
	check(int(SOURCE.row("SpellClass", 113312).SpellMaterialItemAmount) == 0 and int(SOURCE.row("SpellClass", 113302).CastRange) == 8, "no material of its own, 8 cells")
	check_waves(PROCS.data()[BLAST], landing)

## Every item whose use gives the card; shop, bag, drop, level and class.
func books() -> void:
	var card_items: Dictionary = {}
	for link: Dictionary in SOURCE.rows("ItemBonus"):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		if int(bonus.get("BonusTypeID", 0)) != 139 or int(bonus.Value) not in [14461, 15301, 24282]: continue
		if not card_items.has(int(bonus.Value)): card_items[int(bonus.Value)] = []
		card_items[int(bonus.Value)].append(int(link.ItemClassID))
	for row: Array in SKILLS:
		who = row[2]
		held = "라이플" if who == "총사" else "도끼"
		var record: Dictionary = catalog.by_id[row[0]]
		var items: Array = card_items[row[5]]
		items.sort()
		check(items == row[6], "%s is taught by %s" % [record.name, items])
		var usable: Array = []
		for item: int in items:
			var native: Dictionary = CASH.native_record(world, item)
			var spec: Dictionary = STACK.profile(native).get("spec", {}) if not native.is_empty() else {}
			if spec.is_empty(): continue
			usable.append(item)
			check(BOOK.resolve(catalog.source523, spec).get("local_skill_id") == row[0], "book %d teaches %s" % [item, record.name])
			# Below the level, then as another class: refused, kept.
			for refused: Array in [[row[2], row[3] - 1], ["기사", 90]]:
				who = refused[0]
				learn([], refused[1])
				world.inventory[native.name] = 1
				check(not BOOK.use(world, native, spec) and int(world.inventory[native.name]) == 1 and not catalog.learned.has(row[0]) and not said().is_empty(), "%d refused to %s %d: %s" % [item, refused[0], refused[1], said()])
			who = row[2]
			learn([], row[3])
			world.inventory[native.name] = 1
			check(BOOK.use(world, native, spec) and int(world.inventory.get(native.name, 0)) == 0 and catalog.owned(record), "%d is read at %d: %s" % [item, row[3], said()])
			world.inventory.erase(native.name)
		evidence["books " + str(record.name)] = usable
		check(usable.has(row[8] if row[8] > 0 else 335302), "%s: its ordinary book is usable" % record.name)
		learn([], row[3])
		var offer: Array = HOST_BOOKS.offers(world).filter(func(entry: Dictionary) -> bool: return entry.host_skill_id == row[0])
		if row[7] == 0:
			check(SOURCE.related("MerchantGoods", "ItemClassID", row[8]).is_empty() and not SOURCE.related("NpcItemDropView", "ItemClassID", row[8]).is_empty(), "%d is dropped, not sold" % row[8])
			if not check(offer.size() == 1 and int(offer[0].price) == 1000 + 450 * row[3], "the skill merchant sells its 교본: %s" % [offer]): continue
			learn([], row[3] - 1)
			check(HOST_BOOKS.reason(world, record) == "Lv.%d 필요" % row[3], "from level %d: %s" % [row[3], HOST_BOOKS.reason(world, record)])
			learn([], row[3])
			world.gold = int(offer[0].price)
			check(HOST_BOOKS.buy(world, row[0]).ok and world.gold == 0 and HOST_BOOKS.try_use(world, str(record.book_name)) and catalog.owned(record) and int(world.inventory.get(record.book_name, 0)) == 0, "bought, read, learned: %s" % said())
		else: await merchant_book(row, record, offer)

func merchant_book(row: Array, record: Dictionary, offer: Array) -> void:
	var goods: Dictionary = SOURCE.row("MerchantGoods", row[7])
	var item: Dictionary = SOURCE.row("ItemClass", int(goods.ItemClassID))
	check(offer.is_empty() and not HOST_BOOKS.is_book(record) and int(goods.MerchantsID) == 10 and int(goods.LimitRepeatedBuyCardID) == row[5], "sold only as the original book of the 마법 상인")
	check(not catalog.buy_book(row[0]) and not catalog.learn(row[0]) and not catalog.owned(record), "not from the self-made window: %s" % said())
	var shop = world.source_shop
	check(shop.book_own_skill_problem(int(item.ID)).is_empty() and shop.merchant_class_problem(goods, item).is_empty(), "listed to a 광전사")
	who = "총사"
	learn([], 90)
	check(not shop.merchant_class_problem(goods, item).is_empty() and not shop.quote_merchant(row[7], 1).ok, "not to a 총사")
	who = row[2]
	learn([], row[3] - 1)
	world.gold = 2000000000
	check(not shop.quote_merchant(row[7], 1).ok, "not below level %d: %s" % [row[3], shop.quote_merchant(row[7], 1).get("reason", "")])
	learn([], row[3])
	var quote: Dictionary = shop.quote_merchant(row[7], 1)
	var price: Dictionary = shop.merchant_price(row[7])
	evidence["merchant price"] = [price.get("amount"), int(item.Cost) * int(goods.Percentage) / 100, quote.get("reason", "")]
	if not check(quote.ok and int(price.amount) == int(item.Cost) * int(goods.Percentage) / 100, "on sale for %s: %s" % [price.get("amount"), quote.get("reason", "")]): return
	var bought: Dictionary = shop.buy_merchant(row[7], 1, shop.Delivery.BAG)
	var name: String = str(quote.name)
	if not check(bought.ok and world.gold == 2000000000 - int(price.amount) and int(world.inventory.get(name, 0)) == 1, "bought into the bag: %s %s" % [name, bought.get("reason", "")]): return
	# The bag's own use of the item.
	world._on_inventory_item_activated(name)
	await process_frame
	check(catalog.owned(record) and int(world.inventory.get(name, 0)) == 0, "read from the bag: %s" % said())
	check(not shop.quote_merchant(row[7], 1).ok, "not sold again: %s" % shop.quote_merchant(row[7], 1).get("reason", ""))

func ai_user(at: Vector2, reduction: int) -> AI_USER:
	if world.ai_users.actors.is_empty():
		world.ai_users.state.reset()
		world.ai_users.on_map_changed()
	if world.ai_users.actors.is_empty(): return null
	var user: AI_USER = world.ai_users.actors.values()[0]
	user.set_process(false)
	user.set_physics_process(false)
	user.global_position = world.player.global_position + at
	user.max_hp = 2000000000
	user.hp = user.max_hp
	user.pvp_reduction = 0
	user.damage_reduction = reduction
	return user

func armour_piercing() -> void:
	who = "총사"
	held = "라이플"
	var key: String = PIERCING + ":0"
	learn([PIERCING])
	var target: TwilightMonster = spawn(Vector2(60, 0))
	# The debuff is not renewed while it lasts: each roll starts without it.
	var landed: int = 0
	for i: int in 3000:
		skills.status.clear()
		attack(target, "ranged")
		if skills.status.modifier(target, "source_reduction_decrease_pct") > 0.0: landed += 1
	evidence["rate " + key] = [landed, 3000]
	check(landed == fired(key) and absf(landed - 150.0) < 5.0 * sqrt(150.0), "5%% of the attacks: %d" % landed)
	skills.status.clear()
	check(not until(key, target, 300, "ranged", false), "not on a miss")
	var amount: Callable = func(actor: TwilightMonster) -> int: return skills.status.effective_reduction(actor)
	skills.status.set_modifiers(target, "검증", 100.0, {"reduction":40})
	check(amount.call(target) == 40, "reduction 40")
	check(until(key, target, 2000, "ranged") and is_equal_approx(skills.status.effective_reduction(target), 36.0), "a tenth less: %s" % skills.status.effective_reduction(target))
	var plain: int = lost([target], func() -> void: world._deal_successful_player_hit(target, 1000, false, "ranged", true, false, {}, true))[0]
	skills.status.remove_modifiers(target, "proc523:" + key)
	var before: int = lost([target], func() -> void: world._deal_successful_player_hit(target, 1000, false, "ranged", true, false, {}, true))[0]
	evidence["1000 damage against reduction 40"] = [before, plain]
	check(plain - before == 4, "4 more of 1000 pass: %d, %d" % [before, plain])
	check(until(key, target, 2000, "ranged"), "again")
	skills.status.tick(15.9)
	check(skills.status.modifier(target, "source_reduction_decrease_pct") == 10.0, "still at 15.9 s")
	skills.status.tick(0.2)
	check(skills.status.modifier(target, "source_reduction_decrease_pct") == 0.0 and amount.call(target) == 40, "over after 16 s")
	skills.status.set_modifiers(target, "검증", 100.0, {"reduction":-20})
	skills.status.set_modifiers(target, "proc", 16.0, {"source_reduction_decrease_pct":10.0})
	check(skills.status.effective_reduction(target) == -20.0, "a negative reduction stays")
	# An AI user's own reduction and that of an original monster buff.
	var user: AI_USER = ai_user(Vector2(60, 40), 300)
	if check(user != null, "an AI user"):
		var hit: Callable = func() -> int: return lost([user], func() -> void: user.take_damage(1000))[0]
		var whole: int = hit.call()
		skills.status.set_modifiers(user, "proc", 16.0, {"source_reduction_decrease_pct":10.0})
		var cut: int = hit.call()
		evidence["1000 damage against an AI user, reduction 300"] = [whole, cut]
		check(whole == 700 and cut == 730, "an AI user: %d, %d" % [whole, cut])
		world.ai_users.set_enabled(false)
		world.ai_users.clear_actors()
	var npc = world.patch523_npc_spells
	var kept: Array = [npc.host_enabled, npc.extensions.enabled]
	var buff: Dictionary = {}
	for link: Dictionary in SOURCE.rows("BuffBonus"):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		if int(bonus.BonusTypeID) == int(_type("DamageReduction")) and int(bonus.Value) >= 50 and int(link.MinSpellLevel) == 0:
			buff = SOURCE.row("BuffClass", int(link.BuffClassID))
			break
	npc.host_enabled = true
	npc.extensions.enabled = true
	give(target, buff)
	skills.status.clear()
	var own: int = 5000 - npc.extensions.before_damage(target, 5000, "ranged")
	skills.status.set_modifiers(target, "proc", 16.0, {"source_reduction_decrease_pct":10.0})
	var less: int = 5000 - npc.extensions.before_damage(target, 5000, "ranged")
	evidence["monster buff %d reduction" % int(buff.ID)] = [own, less]
	check(own >= 50 and less == roundi(own * 0.9), "a monster's buff: %d, %d" % [own, less])
	npc.host_enabled = kept[0]
	npc.extensions.enabled = kept[1]
	npc.extensions.actor_buffs.clear()
	held = "핸드캐넌"
	learn([PIERCING])
	check(until(key, spawn(Vector2(60, 0)), 1000, "ranged"), "with a 핸드캐넌")
	held = "활"
	learn([PIERCING])
	check(not until(key, spawn(Vector2(60, 0)), 500, "ranged"), "not with a bow")
	check(procs.weapon_need(PIERCING) == "라이플, 핸드캐넌, 바주카 착용 필요", "and says so: %s" % procs.weapon_need(PIERCING))

func _type(name: String) -> int:
	for row: Dictionary in SOURCE.rows("BonusType"): if row.Name == name: return int(row.ID)
	return -1

## The monster runtime holds the buffs of its own spells only; one more.
func admit(buff: Dictionary) -> void:
	var catalog523 = world.patch523_npc_spells.catalog
	var links: Array = SOURCE.related("BuffBonus", "BuffClassID", int(buff.ID))
	var put: Callable = func(table: String, id: int) -> Dictionary:
		if not catalog523.content.tables.has(table): catalog523.content.tables[table] = {}
		catalog523.content.tables[table][str(id)] = {"row":SOURCE.row(table, id)}
		return SOURCE.row(table, id)
	put.call("BuffClass", int(buff.ID))
	for link: Dictionary in links:
		var bonus: Dictionary = put.call("Bonus", int(link.BonusID))
		put.call("Unit", int(put.call("BonusType", int(bonus.BonusTypeID)).UnitID))
		if int(bonus.BonusApplicationTypeID) == 10: put.call("AttackType", int(put.call("InvokeOption", int(bonus.BonusApplicationTargetID)).AttackTypeID))
	if not catalog523.indexes.has("BuffBonus"): catalog523.indexes["BuffBonus"] = {}
	catalog523.indexes.BuffBonus[str(int(buff.ID))] = links

func give(target: TwilightMonster, buff: Dictionary) -> void:
	admit(buff)
	world.patch523_npc_spells.extensions.actor_buffs[target.get_instance_id()] = [{"actor":weakref(target), "life":target.life_id, "generation":world.combat_generation, "source":buff, "id":int(buff.ID), "remaining":30.0}]

func critical_crash() -> void:
	who = "광전사"
	held = "도끼"
	learn([])
	var chance: float = skills.stat("meleeCrit")
	var damage: int = world._player_critical_damage(1000, "melee")
	var other: Array = [world._player_critical_damage(1000, "ranged"), world._player_critical_damage(1000, "magic"), world._player_critical_rate("ranged")]
	learn([CRASH])
	check(skills.stat("meleeCrit") - chance == 50.0 and world._player_critical_damage(1000, "melee") - damage == 5, "melee critical +50, critical damage +5: %s, %s" % [skills.stat("meleeCrit") - chance, world._player_critical_damage(1000, "melee") - damage])
	check([world._player_critical_damage(1000, "ranged"), world._player_critical_damage(1000, "magic"), world._player_critical_rate("ranged")] == other, "melee only")
	var shown: Dictionary = catalog.passive_detail_values(CRASH).get("skill_stats", {})
	check(int(shown.get("meleeCrit", 0)) == 50 and int(shown.get("meleeCritDamage", 0)) == 5, "the detail shows both: %s" % [shown])

func shield_crash() -> void:
	who = "광전사"
	held = "창"
	learn([CRASH])
	var key: String = CRASH + ":0"
	var target: TwilightMonster = spawn(Vector2(60, 0))
	rate(key, target, 0.4, 2000)
	check(not until(key, target, 100, "melee", false), "not on a miss")
	var shield: Dictionary = SOURCE.row("BuffClass", 73381)
	var other: Dictionary = SOURCE.row("BuffClass", 81821)
	check(int(shield.BuffGroupID) == 2552 and int(other.BuffGroupID) != 2552, "소울 배리어 is a shield, 카운터 배리어 is not")
	var buffs: Dictionary = world.patch523_npc_spells.extensions.actor_buffs
	give(target, shield)
	var entry: Dictionary = buffs[target.get_instance_id()][0]
	buffs[target.get_instance_id()] = [entry, entry.merged({"source":other, "id":81821}, true)]
	check(until(key, target, 200) and buffs[target.get_instance_id()].map(func(kept: Dictionary) -> int: return kept.id) == [81821], "the shield is gone, the rest stays")
	buffs.clear()
	held = "양손검"
	learn([CRASH])
	check(not until(key, spawn(Vector2(60, 0)), 300) and skills.stat("meleeCrit") >= 50.0, "axe or spear; the critical with any")

func counters() -> void:
	held = "도끼"
	learn([CRASH])
	var table: Dictionary = {}
	for bonus: Dictionary in bonuses(61481).IgnoreCounterBarrierProbability: table[int(bonus.BonusApplicationTargetID)] = float(bonus.Value) / 1000000.0
	check(table == NEW_SKILLS.counter_ignore() and table.size() == bonuses(61481).IgnoreCounterBarrierProbability.size() and table[861] == 0.017 and table[12492] == 0.066, "%d counters" % table.size())
	check(table.keys().all(func(id: int) -> bool: return int(SOURCE.row("InvokeOption", id).InvokeOptionTypeID) == 11), "all of them counters")
	for id: int in [861, 9294, 12492]:
		var passed: int = range(20000).filter(func(_i: int) -> bool: return procs.ignores_counter(id)).size()
		evidence["counter %d ignored" % id] = [passed, 20000]
		check(absf(passed - 20000 * table[id]) < 5.0 * sqrt(20000 * table[id]), "counter %d: %d of 20000" % [id, passed])
	check(not range(5000).any(func(_i: int) -> bool: return procs.ignores_counter(2363)), "no other counter")
	# The original 카운터 어택 on a monster, answered by the monster runtime.
	var npc = world.patch523_npc_spells
	var kept: Array = [npc.host_enabled, npc.extensions.enabled, npc.extensions.reaction_enabled, npc.extensions.reaction_scale]
	npc.host_enabled = true
	npc.extensions.enabled = true
	npc.extensions.reaction_enabled = true
	npc.extensions.reaction_scale = 0.0
	var target: TwilightMonster = spawn(Vector2(60, 0))
	give(target, SOURCE.row("BuffClass", 55571))
	var count: Callable = func() -> int: return int(skills.event_counts.get("proc523:" + CRASH + ":counter", 0))
	var before: int = count.call()
	var stopped: int = 0
	for i: int in 6000:
		npc.extensions.begin_incoming(target, 100, "melee", false)
		if npc.extensions.before_damage(target, 100, "melee") == 0: stopped += 1
	evidence["카운터 어택: stopped, ignored"] = [stopped, count.call() - before]
	check(stopped > 400 and stopped < 800 and absf(count.call() - before - 60.0) < 40.0, "it still counters at 10%%, 1%% are ignored: %d, %d" % [stopped, count.call() - before])
	learn([])
	target = spawn(Vector2(60, 0))
	give(target, SOURCE.row("BuffClass", 55571))
	before = count.call()
	for i: int in 500:
		npc.extensions.begin_incoming(target, 100, "melee", false)
		npc.extensions.before_damage(target, 100, "melee")
	check(count.call() == before and not procs.ignores_counter(12492), "not without the skill")
	npc.host_enabled = kept[0]
	npc.extensions.enabled = kept[1]
	npc.extensions.reaction_enabled = kept[2]
	npc.extensions.reaction_scale = kept[3]
	npc.extensions.actor_buffs.clear()
	barrier_spells()

## Every direct hit's spell number, and whether the barrier stopped it.
class Heard extends "res://scripts/monsters/patch523_npc_extensions.gd":
	var hits: Array = []
	func begin_incoming(actor: Node, amount: int, channel: String, by_spell: bool, spell: int = 0) -> Dictionary:
		hits.append([spell, by_spell, false])
		return super(actor, amount, channel, by_spell, spell)
	func before_damage(actor: Node, amount: int, kind: String) -> int:
		last_event = {}
		var left: int = super(actor, amount, kind)
		if last_event.get("kind", "") == "area_counter":
			if kind in OTHER_HITS: hits.append([kind, false, true])
			else: hits.back()[2] = true
		return left

func learn_all(job_name: String, weapon_type: String, without: Array = []) -> void:
	who = job_name
	held = weapon_type
	learn(catalog.records.filter(func(record: Dictionary) -> bool: return str(record.get("class", "")) == job_name and str(record.get("name", "")) not in without).map(func(record: Dictionary) -> String: return str(record.id)))

func pass_row(spell: int) -> int: return read_value(spell, "IgnoreCounterBarriorProb")

## SpellBonus IgnoreCounterBarriorProb (BonusType 6964) against the 20 % barrier
## of 기란 감옥 1층 (Land 53, BuffClass 62333), here laid over the whole test map.
func barrier_spells() -> void:
	var values: Dictionary = {}
	var type: int = _type("IgnoreCounterBarriorProb")
	for link: Dictionary in SOURCE.rows("SpellBonus"):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		if int(bonus.BonusTypeID) == type: values[int(link.SpellClassID)] = int(bonus.Value)
	check(type == 6964 and values.size() == 64 and values.values().count(1000000) == 48 and values.values().count(250000) == 16, "64 spells, 48 always and 16 by a quarter: %d" % values.size())
	check(values.keys().all(func(spell: int) -> bool: return is_equal_approx(skills._read_counter_pass(spell), values[spell] / 1000000.0)), "each spell's own row is read")
	var npc = world.patch523_npc_spells
	var kept: Array = [npc.host_enabled, npc.extensions, world.field_map.definition.get("source_map_id")]
	var heard := Heard.new()
	npc.host_enabled = true
	npc.extensions = heard
	heard.configure(npc)
	world.field_map.definition["source_map_id"] = 53
	if check(not heard._counter_area().is_empty(), "the barrier of Land 53"):
		heard._area.box = Rect2i(-1000000, -1000000, 2000000, 2000000)
		_barrier_rates(heard)
		_barrier_hits(heard)
	world.field_map.definition["source_map_id"] = kept[2]
	npc.extensions = kept[1]
	npc.host_enabled = kept[0]
	skills.stages.clear()

func _barrier_rates(heard: Heard) -> void:
	learn([]) # no skill that passes counters by itself
	var target: TwilightMonster = spawn(Vector2(60, 0))
	var stopped: Callable = func(spell: int, by_spell: bool, times: int) -> int:
		var count: int = 0
		for i: int in times:
			heard.begin_incoming(target, 100, "melee", by_spell, spell)
			if heard.before_damage(target, 100, "melee") == 0: count += 1
		return count
	world.rng.seed = 6964
	var plain: int = 82 # 쇼크 스턴: no row of its own
	check(pass_row(62804) == 1000000 and pass_row(35372) == 250000 and pass_row(plain) == 0, "파이널 데스 62804, 다크 스턴(어벤져) 35372, 쇼크 스턴 82")
	var seen: Dictionary = {}
	for row: Array in [["62804", 62804, true, 0.0], ["35372", 35372, true, 0.15], ["82", plain, true, 0.2], ["a skill without a number", 0, true, 0.2], ["a normal attack", 0, false, 0.2]]:
		seen[row[0]] = stopped.call(row[1], row[2], 4000)
		check(absf(seen[row[0]] - 4000 * row[3]) <= 5.0 * sqrt(4000 * row[3] * (1.0 - row[3])), "%s: %d of 4000 stopped" % [row[0], seen[row[0]]])
	evidence["barrier: stopped of 4000"] = seen
	# A hit the barrier does not catch reads and rolls nothing more; a caught
	# normal attack rolls as before.
	var rolls: Callable = func(spell: int, caught: bool) -> bool:
		for i: int in 1000:
			world.rng.seed = i
			if (world.rng.randf() < 0.2) != caught: continue
			var after: int = world.rng.state
			skills._counter_pass.clear()
			world.rng.seed = i
			stopped.call(spell, spell > 0, 1)
			return world.rng.state == after and skills._counter_pass.has(spell) == (caught and spell > 0)
		return false
	check(rolls.call(35372, false) and rolls.call(62804, false) and rolls.call(0, false), "no reading and no second roll for a hit it does not catch")
	check(rolls.call(0, true) and rolls.call(62804, true) and not rolls.call(35372, true), "a second roll for the quarter only")
	target.free()

## The number each real path gives, and that none is left for the next hit.
func _barrier_hits(heard: Heard) -> void:
	var table: Dictionary = {}
	var held_target: Array = [null] # a lambda keeps the value of a local
	var normal: Array = [0, 0]
	# Runs `act` until it has struck; then its numbers, one normal attack each time.
	var path: Callable = func(label: String, act: Callable, expected: Array, times: int = 60) -> void:
		var numbers: Dictionary = {}
		var caught: int = 0
		for i: int in times:
			world.skill_cooldowns.clear()
			var target: TwilightMonster = held_target[0]
			target.hp = target.max_hp
			heard.hits.clear()
			act.call()
			for hit: Array in heard.hits:
				if not hit[1]: continue
				numbers[hit[0]] = int(numbers.get(hit[0], 0)) + 1
				if hit[2] and hit[0] is int and values_of(hit[0]) >= 1.0: caught += 1
			heard.hits.clear()
			world._deal_successful_player_hit(target, 1, false, "melee", true, false, {}, true)
			normal[0] += heard.hits.size()
			if heard.hits.size() != 1 or heard.hits[0][0] != 0: normal[1] += 1
		table[label] = numbers
		check(not numbers.is_empty() and numbers.keys().all(func(spell: Variant) -> bool: return spell in expected) and caught == 0, "%s strikes as %s: %s, %d stopped" % [label, expected, numbers, caught])
	var cast: Callable = func(skill: Dictionary) -> void:
		if skill.has("approx_child"): skills.run_chain(str(skill.id), skill.approx_child, held_target[0])
		elif int(skill.get("hits", 1)) > 1: skills._reference_hit_series(skill, held_target[0])
		else: skills.deal_damage(skill, held_target[0])
	var named: Callable = func(name: String) -> Dictionary: return catalog.resolve(catalog.record_for(name))
	var fresh: Callable = func() -> void: held_target[0] = spawn(Vector2(60, 0))
	# A child spell of its own.
	fresh.call()
	path.call("파이널 데스", cast.bind(named.call("파이널 데스")), [62804, 92983])
	# The record's own hit, its stage after a success, and the bundle's area hit.
	learn_all("암흑기사", "양손검")
	fresh.call()
	path.call("다크 스턴(어벤져)", cast.bind(named.call("다크 스턴")), [35372])
	learn_all("기사", "양손검")
	fresh.call()
	var stun: Dictionary = named.call("쇼크 스턴")
	path.call("쇼크 스턴", cast.bind(stun), [55434])
	skills._open_stage(stun, int(stun.stages523.success[0]), [])
	path.call("쇼크 스턴 연계", cast.bind(skills.stages[str(stun.id)].skill), [55664])
	# A bundle that only carries the striking spell.
	learn_all("마검사", "마검")
	fresh.call()
	path.call("트리니티", cast.bind(named.call("트리니티")), [96042])
	# Several hits; the two shots without a link in the tables.
	learn([])
	learn_all("뇌신", "창", ["기가 드라이브"])
	fresh.call()
	path.call("썬더 플릭", cast.bind(named.call("썬더 플릭")), [107273])
	# 기가 드라이브 puts 107403 in its place, which has no row: stopped as any other.
	learn_all("뇌신", "창")
	fresh.call()
	check(pass_row(107273) == 1000000 and pass_row(107403) == 0, "썬더 플릭 107273 passes, 107403 has no row")
	path.call("썬더 플릭 (기가 드라이브)", cast.bind(named.call("썬더 플릭")), [107403])
	learn_all("총사", "라이플")
	fresh.call()
	path.call("데스 샷", cast.bind(catalog.resolve(catalog.by_id["lmref_22200cabe52e4206"])), [44262])
	path.call("빙결 폭발", func() -> void: skills.gunner._strike(catalog.by_id[skills.gunner.SPELLS.skill_id(skills.gunner.SPELLS.ZERO)], 104781, held_target[0], "ranged", true), [104781])
	# A proc's wave, not the passive that starts it.
	learn([])
	learn_all("뇌신", "창")
	fresh.call()
	catalog._refresh_resolved_cache()
	var strike: Array = procs.options().filter(func(option: Dictionary) -> bool: return str(option.record.name) == "라이트닝 스트라이크" and option.has("waves"))
	if check(not strike.is_empty(), "라이트닝 스트라이크"): path.call("라이트닝 스트라이크", func() -> void: procs._run(strike[0], held_target[0]), [69531, 70791])
	# 과열 stage of 선 버스트.
	who = "요정"
	held = "한손검"
	var school: Variant = catalog.schools.get("요정")
	catalog.schools["요정"] = "fire"
	learn([skills.elf_fire.OVERHEAT, skills.elf_fire.PHOENIX, skills.elf_fire._sunburst_id])
	fresh.call()
	var sun: Dictionary = named.call("선 버스트")
	path.call("선 버스트 과열", func() -> void:
		skills.elf_fire.add_heat(held_target[0], 20)
		skills.deal_damage(skills.elf_fire.sunburst(sun, held_target[0]), held_target[0]), [120092, 120102, 120112, 120122])
	if school == null: catalog.schools.erase("요정")
	else: catalog.schools["요정"] = school
	evidence["spell numbers"] = table
	evidence["normal attacks after a skill, with a number"] = normal
	check(normal[0] > 500 and normal[1] == 0, "no number is left for the next normal attack: %s" % [normal])
	# Right after a hit that always passes: damage over time, a summon, a guardian.
	var target: TwilightMonster = held_target[0]
	heard.hits.clear()
	skills.gunner._strike(catalog.by_id[skills.gunner.SPELLS.skill_id(skills.gunner.SPELLS.ZERO)], 104781, target, "ranged", true)
	heard.hits.clear()
	var state: int = world.rng.state
	for kind: String in ["poison", "bleed", "skill_pulse", "skill_counter"]: target.take_damage(1, false, kind)
	check(heard.hits.is_empty() and world.rng.state == state, "damage over time is no direct hit")
	for i: int in 1000: target.take_damage(1, false, "skill_summon")
	check(absi(heard.hits.size() - 200) <= 64, "a summon's hits are stopped as before: %d of 1000" % heard.hits.size())
	evidence["barrier: summon hits stopped of 1000"] = heard.hits.size()

func values_of(spell: int) -> float: return skills._read_counter_pass(spell)

## Mean extra damage of one option on `target`, with and without its own rows.
func adds(key: String, target: TwilightMonster, spell: int) -> void:
	var option: Dictionary = {}
	for row: Dictionary in procs.options(): if row.key == "proc523:" + key: option = row
	if not check(not option.is_empty(), key + " option"): return
	var bare: Dictionary = option.duplicate(true)
	bare.record = option.record
	bare.waves[0].merge({"base":0, "dice":0}, true)
	var totals: Array = [0, 0]
	for index: int in 2:
		world.rng.seed = 7
		for i: int in 200: totals[index] += lost([target], procs._run.bind([option, bare][index], target))[0]
	var mean: float = (totals[0] - totals[1]) / 200.0
	var expected: int = read_value(spell, "SpellDamageBase") + read_value(spell, "SpellDamageDiceNumber")
	evidence[key + " adds"] = [mean, expected]
	check(absf(mean - expected) < 12.0 and totals[1] > 0, "%s adds %.1f to the weapon attack, rows %d" % [key, mean, expected])

func explosion() -> void:
	who = "광전사"
	held = "도끼"
	learn([BLAST])
	var key: String = BLAST + ":0"
	world.inventory[STONE] = 1000000
	var target: TwilightMonster = spawn(Vector2(50, 0))
	check(not until(key, target, 300) and int(world.inventory[STONE]) == 1000000, "OFF: nothing")
	skills.toggles[BLAST] = true
	rate(key, target, 0.05, 3000)
	check(1000000 - int(world.inventory[STONE]) == 7 * fired(key), "seven 인장석 each: %d for %d" % [1000000 - int(world.inventory[STONE]), fired(key)])
	check(not until(key, target, 300, "melee", false), "not on a miss")
	# Two cells around the caster, monsters only.
	var cells: float = float(SOURCE.row("SpellClass", 113722).TargetAreaRadius)
	var ring: Array = [target, spawn(Vector2(-cells * CELL + 2, 0)), spawn(Vector2(0, 60)), spawn(Vector2(cells * CELL + 4, 0)), spawn(Vector2(0, -60))]
	ring[4].set_meta("is_player_combatant", true)
	var hits: Array = []
	var before: int = fired(key)
	while fired(key) == before: hits = lost(ring.slice(1), attack.bind(target))
	check(hits[0] > 150 and hits[1] > 150 and hits[2] == 0 and hits[3] == 0, "2 cells, monsters only: %s" % [hits])
	before = fired(key)
	for i: int in 2000:
		attack(ring[4])
		if fired(key) > before: break
	check(fired(key) > before, "an attack on a player still bursts among monsters")
	# At most the usual eight, and once per 2 s.
	for actor: TwilightMonster in ring: actor.free()
	var crowd: Array = range(12).map(func(i: int) -> TwilightMonster: return spawn(Vector2(50, 0).rotated(TAU * i / 12.0)))
	before = fired(key)
	while fired(key) == before: hits = lost(crowd.slice(1), attack.bind(crowd[0]))
	check(hits.filter(func(hit: int) -> bool: return hit > 0).size() in [7, 8], "eight targets: %s" % [hits])
	before = fired(key)
	world.skill_cooldowns.clear()
	for i: int in 1000: attack(crowd[0], "melee", true)
	check(fired(key) == before + 1 and is_equal_approx(float(world.skill_cooldowns["proc523:" + key]), 2.0), "once, then 2 s: %s" % [world.skill_cooldowns.get("proc523:" + key)])
	for actor: TwilightMonster in crowd: actor.free()
	adds(key, spawn(Vector2(50, 0)), 113722)
	# Any weapon: neither option nor spell names a group.
	for type: String in ["창", "양손검", "활"]:
		held = type
		learn([BLAST])
		skills.toggles[BLAST] = true
		check(int(SOURCE.row("InvokeOption", 19752).WeaponGroupID) == 0 and until(key, spawn(Vector2(50, 0)), 1000), "with a %s" % type)
	world.inventory.erase(STONE)

## The original stack of the shops; last, for it leaves a few in the bag.
func payment() -> void:
	who = "광전사"
	held = "도끼"
	learn([BLAST])
	skills.toggles[BLAST] = true
	pays_from_a_stack(BLAST + ":0", spawn(Vector2(50, 0)), STONE, 7)

## The original pictures: [spell, stage, sprite column, sprite]. A pack whose
## bank admits no effect at all answers them as it answers 에너지 볼트.
func pictures() -> void:
	var preview = world.player.original_source_preview
	var shown: Dictionary = {}
	var any: Dictionary = skills.CURRENT523_EFFECT.select_spell_row(SOURCE.row("SpellClass", 1), "impact", "patch523", preview._reference_request_context)
	for row: Array in [[113722, "effect", "EffectSpriteID", 28214], [113722, "impact", "EffectExplosionSpriteID", 28212], [113312, "effect", "EffectSpriteID", 28214], [113312, "impact", "EffectExplosionSpriteID", 28212],
			[105491, "impact", "EffectExplosionSpriteID", 16456], [105491, "success", "SuccessEffectSpriteID", 27753], [74202, "success", "SuccessEffectSpriteID", 24035]]:
		var spell: Dictionary = SOURCE.row("SpellClass", row[0])
		var selected: Dictionary = skills.CURRENT523_EFFECT.select_spell_row(spell, row[1], "patch523", preview._reference_request_context)
		shown["%d %s" % [row[0], row[1]]] = selected.get("ok", false)
		check(int(spell[row[2]]) == row[3] and bool(selected.get("ok", false)) == bool(any.get("ok", false)) and selected.get("reason", "") == any.get("reason", "") and int(selected.get("sprite_id", row[3])) == row[3], "%d %s shows %d: %s" % [row[0], row[1], row[3], selected.get("reason", "")])
	evidence["pictures"] = shown
	who = "광전사"
	held = "도끼"
	learn([BLAST])
	skills.toggles[BLAST] = true
	world.inventory[STONE] = 1000
	for i: int in 3: spawn(Vector2(50, 0).rotated(i))
	skills._rows_with_original_effect[113722] = true
	skills._explosion_key = ""
	skills._hit_effect_key = ""
	check(until(BLAST + ":0", spawn(Vector2(60, 20)), 1000), "a burst")
	var at: Vector2 = world.player.global_position
	for key: String in [skills._explosion_key, skills._hit_effect_key]: check(key.begins_with(BLAST) and key.ends_with("|%d|%d" % [roundi(at.x), roundi(at.y)]), "drawn once, at the caster: %s" % key)
	world.inventory.erase(STONE)

func switch_and_notices() -> void:
	learn([BLAST])
	var record: Dictionary = catalog.by_id[BLAST]
	world.mp = 77
	check(world._quickslot_registration_error("skill", BLAST).is_empty() and not world._quickslot_registration_error("skill", CRASH).is_empty(), "the ON/OFF skill goes into a quick slot, a passive does not")
	world.quickslots[0] = {"kind":"skill", "id":record.name, "skill_id":BLAST, "auto":false}
	for stock: int in [0, 6, 7]:
		skills.toggles.clear()
		world.skill_global_cooldown = 0.0
		world.skill_cooldowns.clear()
		world.inventory[STONE] = stock
		world._on_quickslot_pressed(0)
		check(bool(skills.toggles.get(BLAST, false)) and (said() == "익스플로전 ON" if stock == 7 else said().begins_with("익스플로전 ON · 인장석") and said().contains("(%d/7)" % stock)), "%d 인장석: %s" % [stock, said()])
	check(int(world.inventory[STONE]) == 7 and world.mp == 77, "switching is free")
	check(not skills.auto_wants(record) and not world._run_auto_combat_quickslots(), "AUTO leaves it as it is")
	world.skill_global_cooldown = 0.0
	world.skill_cooldowns.clear()
	world._on_quickslot_pressed(0)
	check(not bool(skills.toggles.get(BLAST, false)) and said() == "익스플로전 OFF", "OFF: %s" % said())
	world._sync_quickslot_toggle(world.quickslots[0], true)
	check(bool(skills.toggles.get(BLAST, false)) and world._quickslot_toggle_state(record) == 1, "pulled down: ON")
	# Bows and swords do not end it, and no weapon is asked for.
	check(procs.weapon_need(BLAST, true).is_empty(), "no weapon needed")
	world.inventory[STONE] = 6
	world.skill_cooldowns.clear()
	world.hud.message_label.text = "-"
	var target: TwilightMonster = spawn(Vector2(50, 0))
	for i: int in 400:
		if said() != "-": break
		attack(target)
	check(said().begins_with("익스플로전 · ") and said().contains(STONE) and int(world.inventory[STONE]) == 6 and fired(BLAST + ":0") == 0, "too little at a proc: %s" % said())
	world.quickslots[0] = {}

func leap() -> void:
	held = "도끼"
	var key: String = BLAST + ":landing"
	var from: Vector2 = world.player.global_position
	var cast: Callable = func(target: TwilightMonster) -> bool:
		world.skill_cooldowns.clear()
		world.skill_global_cooldown = 0.0
		world.pending_attack.clear()
		world.selected_monster = target
		var done: bool = skills.cast(catalog.by_id[LEAP])
		if done: CLOCK.settle(world)
		return done
	for on: bool in [false, true]:
		world.player.global_position = from
		learn([LEAP, BLAST])
		# The leap is the ON form of 리프 어택 (113642); 익스플로전 ON changes it.
		skills.toggles[LEAP] = on
		skills.toggles[BLAST] = on
		world.inventory[STONE] = 70000
		var target: TwilightMonster = spawn(Vector2(220, 0))
		var beside: TwilightMonster = spawn(Vector2(220, 60))
		var hits: Array = lost([beside], func() -> void: check(cast.call(target), "리프 어택: %s" % said()))
		check(fired(key) == (1 if on else 0) and (hits[0] > 150) == on, "ON %s: beside the target %s" % [on, hits])
		check((world.player.global_position.distance_to(target.global_position) < 30.0) == on and (world.player.global_position == from) == (not on), "it leaps only when ON")
		check(70000 - int(world.inventory[STONE]) == 7, "its own seven 인장석 only")
		if not on: continue
		var casts: int = 0
		for i: int in 60:
			world.player.global_position = from
			if cast.call(target): casts += 1
		check(casts == 60 and fired(key) == 61, "on every landing: %d of %d" % [fired(key) - 1, casts])
		adds(key, target, 113312)
		# Killed by the landing: the burst still happened.
		world.player.global_position = from
		target.hp = 1
		var last: int = fired(key)
		hits = lost([beside], func() -> void: cast.call(target))
		check(target.dead and fired(key) == last + 1 and hits[0] > 150, "a target killed at the landing")
		# A player is struck from afar, as before.
		world.player.global_position = from
		var player: TwilightMonster = spawn(Vector2(220, 0))
		player.set_meta("is_player_combatant", true)
		last = fired(key)
		check(cast.call(player) and world.player.global_position == from and fired(key) == last, "no leap to a player")
		player.free()
		# No free way: the strike without the leap, not a refusal.
		var monster: TwilightMonster = spawn(Vector2(220, 0))
		var skill: Dictionary = {"source523":{"spell_id":74042.0}}
		procs.prepare_leap(skill, monster)
		check(skill.has("landing523"), "a free way")
		monster.global_position = Vector2(-1000000, -1000000)
		skill = {"source523":{"spell_id":74042.0}}
		procs.prepare_leap(skill, monster)
		check(not skill.has("reference_dash"), "no way: no leap")
		monster.global_position = from + Vector2(220, 0)
		world.player.hold_remaining = 5.0
		procs.prepare_leap(skill, monster)
		check(not skill.has("reference_dash"), "held in place: no leap")
		world.player.hold_remaining = 0.0
	world.player.global_position = from
	learn([LEAP])
	skills.toggles[BLAST] = true
	world.inventory[STONE] = 100
	# 리프 어택 starts ON: it leaps by itself, without the burst.
	check(cast.call(spawn(Vector2(220, 0))) and world.player.global_position != from and fired(key) == 0, "not learned: the leap only")
	world.inventory.erase(STONE)

func other_classes() -> void:
	for row: Array in [["기사", "창"], ["총사", "라이플"], ["광전사", "도끼"]]:
		who = row[0]
		held = row[1]
		learn([])
		var before: Array = [skills.stat("meleeCrit"), world._player_critical_damage(1000, "melee")]
		learn([PIERCING, CRASH, BLAST].filter(func(id: String) -> bool: return not catalog.by_id[id].classes.has(who)))
		skills.toggles[BLAST] = true
		world.inventory[STONE] = 1000
		var target: TwilightMonster = spawn(Vector2(50, 0))
		var kind: String = "ranged" if who == "총사" else "melee"
		for i: int in 300: attack(target, kind)
		check(skills.event_counts.keys().all(func(key: String) -> bool: return not key.begins_with("proc523:m523")) and [skills.stat("meleeCrit"), world._player_critical_damage(1000, "melee")] == before and int(world.inventory[STONE]) == 1000, "%s gets nothing from another class's" % who)
	world.inventory.erase(STONE)

func window_text() -> void:
	for row: Array in SKILLS:
		who = row[2]
		learn([], 90)
		var record: Dictionary = catalog.by_id[row[0]]
		world.hud.open_skills_workspace(row[0])
		var view: Variant = world.hud.get("skills_view")
		check(is_instance_valid(view) and str(view.selected.get("id", "")) == row[0], "the skill window shows %s" % record.name)
		if world.hud.workspace.visible: world.hud._close_workspace()
		var skill: Dictionary = catalog.resolve(record)
		var lines: Array = DETAIL.readout(record, skill, DETAIL.learning_rows(record, catalog))
		var body: String = DETAIL.description(record, skill)
		evidence["detail " + str(record.name)] = [lines, body]
		check(body == record.desc and lines.has(["클래스", row[2]]), "%s: the original text, nothing cut: %s" % [record.name, body])
		check(lines.any(func(line: Array) -> bool: return line[1] == "마법 상인") == (row[7] == 0), "%s: where its 교본 is sold" % record.name)
		check(DETAIL.merchant_rows(record, catalog) == ([["구입", "마법 상인"]] if row[7] > 0 else []), "%s: the original book it sells is named" % record.name)
		check(HOST_BOOKS.is_book(record) == (row[7] == 0), "%s: 교본 only without a merchant book" % record.name)

func save_and_load() -> void:
	who = "광전사"
	held = "도끼"
	learn([CRASH, BLAST, LEAP])
	skills.toggles[BLAST] = true
	world.inventory[STONE] = 5000
	world.quickslots[3] = {"kind":"skill", "id":"익스플로전", "skill_id":BLAST, "auto":true}
	var state: Dictionary = catalog.export_state()
	check(state.keys().all(func(key: String) -> bool: return key in ["schema_version", "learned", "archived", "class_slots", "schools", "source_quest_knowledge"]), "no new save field")
	world.save_timer = -100000
	if not check(world._save_game(true) == OK, "saved: %s" % said()): return
	catalog.learned = {}
	skills.toggles.clear()
	world.quickslots[3] = {}
	await world._load_game(true)
	world.save_timer = -100000
	check(int(catalog.learned.get(CRASH, 0)) == 1 and int(catalog.learned.get(BLAST, 0)) == 1 and bool(skills.toggles.get(BLAST, false)) and str(world.quickslots[3].get("skill_id", "")) == BLAST, "learned, ON and in its slot after loading")
	world.equipped_items = {"weapon":weapon()}
	world._invalidate_equipment_static()
	for child: Node in world.monsters_root.get_children(): child.free()
	check(until(BLAST + ":0", spawn(Vector2(50, 0)), 1000), "and it bursts right after loading")
	# A save of the version before: other skills only.
	world.quickslots[3] = {}
	skills.toggles.clear()
	catalog.import_state({"original_skill_state":{"schema_version":1, "learned":{LEAP:1}, "archived":{}, "class_slots":{}, "schools":{"요정":"water"}}})
	check(catalog.learned.has(LEAP) and [PIERCING, CRASH, BLAST].all(func(id: String) -> bool: return not catalog.learned.has(id)), "an old save learns nothing by itself")
	catalog.stat("hp")
	check(procs.options().all(func(option: Dictionary) -> bool: return not str(option.record.id).begins_with("m523")), "and rolls nothing new")
	world.inventory.erase(STONE)

## The same 300 normal attacks before (not learned) and after, and the time of
## a hit.
func damage_and_cost() -> void:
	for row: Array in [["총사", "라이플", PIERCING], ["광전사", "도끼", CRASH], ["광전사", "도끼", BLAST]]:
		for size: int in [3, 20]:
			who = row[0]
			held = row[1]
			var totals: Array = []
			var times: Array = []
			var kind: String = "ranged" if who == "총사" else "melee"
			for known: bool in [false, true]:
				learn([row[2]] if known else [])
				skills.toggles[BLAST] = known
				world.inventory[STONE] = 100000
				await create_timer(0.5).timeout
				var crowd: Array = range(size).map(func(i: int) -> TwilightMonster: return spawn(Vector2(50 + 20 * (i / 6), 0).rotated(TAU * i / size)))
				if row[2] == PIERCING:
					for actor: TwilightMonster in crowd: skills.status.set_modifiers(actor, "검증", 9999.0, {"reduction":40})
				world.rng.seed = 11
				var act := func() -> void:
					for i: int in 300:
						world.skill_cooldowns.erase("proc523:" + BLAST + ":0") if i % 3 == 0 else null
						var roll: Dictionary = world._normal_hit_damage_roll(crowd[0], kind, {}, -1)
						world._deal_successful_player_hit(crowd[0], int(roll.damage), bool(roll.critical), kind, true, false, {}, true)
						world._try_trigger_passives("on_hit", crowd[0], kind, true, false)
				totals.append(lost(crowd, act).reduce(func(sum: int, part: int) -> int: return sum + part, 0))
				if known: evidence["procs %s %d" % [catalog.by_id[row[2]].name, size]] = fired(row[2] + ":0")
				# The time of one hit's rolls, without a burst.
				var best: int = 1 << 60
				world.skill_cooldowns["proc523:" + BLAST + ":0"] = 1000.0
				for batch: int in 8:
					var t0: int = Time.get_ticks_usec()
					for i: int in 100: world._try_trigger_passives("on_hit", crowd[0], kind, true, false)
					best = mini(best, Time.get_ticks_usec() - t0)
				times.append(best / 100.0)
			evidence["300 attacks %s, %d monsters" % [catalog.by_id[row[2]].name, size]] = {"damage":totals, "us per hit":times}
			check(totals[1] > totals[0], "%s, %d monsters: %s" % [row[2], size, totals])
			check(times[1] < times[0] + 400.0, "%s: %s us" % [row[2], times])
	world.inventory.erase(STONE)
