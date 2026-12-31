extends "res://tests/original_proc_main_base.gd"
## The weight limit on actual Main: above 83% of the carrying capacity (user
## decision 2026-12-31; the original ConstantData 342 is 82) normal attacks and
## spells are refused with the original sentences saying 83%, potions, purchases,
## storage and sales go on, AUTO and the schedule end instead of standing
## still, and the owners of BonusType 331 / the spells of 6984 are exempt.
## Before: attacks and spells at any weight, movement x0.85/0.65/0.5 from
## 100/150/200% (no table row), the schedule stopped at 100%.
const LOAD = "검증 짐"
## Original items one may store (자동 보관 list) and sell (BuyList).
const STORED = "무기 마법 주문서 · 원본#137"
const SOLD = "다크엘프 병사의 배지 · 원본#118692"
const POTION_OFFER: int = 1930 # 잡화 상인 · 체력 회복제
const HERCULES = "헤라클레스"
const DECREASE = "디크리즈 웨이트"
const COLLECTION = "28172"
const RULE_PATH = "res://scripts/combat/weight_penalty523.gd"
const ATTACK_TEXT = "무게 게이지가 83%를 넘어 공격할 수 없습니다. 소지품을 정리해주세요."
const SPELL_TEXT = "무게 게이지가 83%를 넘어 마법 스킬을 사용할 수 없습니다. 소지품을 정리해주세요."

## Counts the bag sums.
class CountingWeight extends "res://scripts/loot/carried_weight523.gd":
	var sums: int = 0
	func total(bag: Dictionary, index: Dictionary) -> int:
		sums += 1
		return super(bag, index)

func job() -> String: return "마법사"
func marker() -> String: return "RULES523_WEIGHT"
func weightless() -> bool: return false

func cases() -> void:
	world.level = 90
	world.str_stat = 20
	world.con_stat = 20
	world.item_weight_index[LOAD] = 1
	catalog.learned.clear()
	for name: String in ["에너지 볼트", DECREASE]: catalog.learned[str(catalog.record_for(name).id)] = 1
	world.equipped_items = {}
	# The starting village is a safe zone without casts.
	check(not world.field_map.is_safe(preload("res://tests/active_source_test_positions.gd").leave_village(world, [Vector2(40, 0)])), "on combat ground")
	tables()
	limit()
	spells()
	everyday()
	no_bag_sums()
	movement()
	label()
	auto_stops()
	stale_sheet()
	await schedule()
	exempt()
	await old_save()

## Fills the bag to `percent` of the capacity and publishes it as a pickup does.
func carry(percent: float, extra: int = 0) -> void:
	world.inventory.erase(LOAD)
	world.mark_ownership_changed()
	world._update_hud()
	var room: float = world._carrying_capacity() * percent / 100.0 - float(world._inventory_weight_units()) / world.carried_weight.scale
	world.inventory[LOAD] = maxi(0, floori(room + 0.0001)) + extra
	world.mark_ownership_changed()
	world._refresh_inventory_hud()

func share() -> float:
	return float(world._inventory_weight_units()) * 100.0 / (world._carrying_capacity() * world.carried_weight.scale)

func message() -> String: return str(world.hud.message_label.text)

## The skill's refusal as the player reads it ("" = ready).
func refusal(skill: Dictionary) -> String:
	world.hud.show_message("")
	return "" if skills.ready(skill, true) else message()

func swing(target: TwilightMonster) -> bool:
	world.player.cancel_attack()
	world.pending_attack.clear()
	world.auto_attack_timer = 0.0
	world.selected_monster = target
	world.hud.show_message("")
	world._attack()
	return not world.pending_attack.is_empty()

func settle() -> void:
	world.player.cancel_attack()
	world.pending_attack.clear()
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0.0
	world.mp = world._effective_max_mp()
	world.hp = world._effective_max_hp()

func tables() -> void:
	check(int(SOURCE.row("ConstantData", 342).get("Value", 0)) == 82 and SOURCE.row("ConstantData", 342).get("Name") == "WeightPenaltyLevel2", "ConstantData 342 is 82")
	for id: int in [1231, 1261]: check(str(SOURCE.row("UIErrorTextData_Korean", id).get("Description", "")).strip_edges() == ATTACK_TEXT.replace("83%", "82%"), "UIErrorTextData %d" % id)
	check(str(SOURCE.row("UIErrorTextData_Korean", 1381).get("Description", "")).strip_edges() == SPELL_TEXT.replace("83%", "82%"), "UIErrorTextData 1381")
	if not check(ResourceLoader.exists(RULE_PATH, "Script"), "the original weight rule is present"): return
	var rule: Script = load(RULE_PATH)
	check(rule.LIMIT_PERCENT == 83 and not rule.above(83.0, 100.0) and rule.above(83.01, 100.0), "the user's 83, not the constant: exactly 83% is allowed")
	check([rule.ATTACK, rule.RANGED_ATTACK, rule.SPELL].map(rule.sentence) == [ATTACK_TEXT, ATTACK_TEXT, SPELL_TEXT] and rule.unable_text() == "소지품 무게가 83%를 넘어 행동 불능 상태입니다.", "every sentence says 83%")
	for spell: int in rule.IGNORING_SPELLS: check(read_value(spell, "IgnoreWeightOver") == 1, "spell %d ignores the weight" % spell)
	check(rule.IGNORING_SPELLS.size() == 12, "all twelve")
	check(int(SOURCE.row("BuffBonus", 343962).get("BuffClassID", 0)) == 89372 and int(bonus_of(343962).get("BonusTypeID", 0)) == 331, "헤라클레스 BuffClass 89372 carries AttackAbleOverWeight")
	check(read_value(113962, "BuffClassID") == 89372, "헤라클레스 passive 113962 gives that buff")
	check(world.original_skills.catalog.source523.record_for_spell(113902) == str(catalog.record_for(HERCULES).id), "헤라클레스 is spell 113902")

func limit() -> void:
	var target: TwilightMonster = spawn(Vector2(40, 0))
	carry(82.5)
	settle()
	check(swing(target) and share() > 82.0, "an attack registers between 82 and 83%%: %.3f%%" % share())
	carry(83.0)
	var at_limit: float = share()
	settle()
	check(swing(target) and at_limit <= 83.0 and at_limit > 82.9, "an attack registers at %.3f%%" % at_limit)
	carry(83.0, 1)
	evidence["limit"] = [at_limit, share()]
	settle()
	check(share() > 83.0 and not swing(target), "no attack registers at %.3f%%" % share())
	check(message() == ATTACK_TEXT, "the original sentence: " + message())
	check(world.auto_attack_timer >= 1.0 and world._player_attack_refused(target, "melee", true) and not world._auto_offense_ready(target), "the next try waits, AUTO's own check agrees")
	carry(160.0)
	settle()
	check(not swing(target), "nor at 160%")
	carry(50.0)
	settle()
	check(swing(target), "attacks return at 50%")
	settle()
	target.free()

func spells() -> void:
	var target: TwilightMonster = spawn(Vector2(40, 0))
	world.selected_monster = target
	var bolt: Dictionary = catalog.record_for("에너지 볼트")
	var lighter: Dictionary = catalog.record_for(DECREASE)
	carry(50.0)
	settle()
	check(refusal(bolt).is_empty(), "에너지 볼트 is ready at 50%: " + message())
	carry(97.0)
	settle()
	world.hud.show_message("")
	var mana: int = world.mp
	check(refusal(bolt) == SPELL_TEXT and not skills.auto_wants(bolt, target), "not at 97%, for AUTO neither")
	check(not world._cast_job_skill("에너지 볼트", true) and world.mp == mana and world.pending_attack.is_empty(), "the cast is refused and free")
	check(message() == SPELL_TEXT, "the original sentence: " + message())
	world.hud.show_message("")
	check(not world._cast_job_skill("에너지 볼트", false) and message().is_empty(), "AUTO's refusal is silent")
	settle()
	world.active_skill_buffs.clear()
	check(refusal(lighter).is_empty(), "디크리즈 웨이트 stays castable: " + message())
	# The other three exempt skills a player casts; an ordinary one is refused.
	if world.has_method("skill_weight_refusal"):
		for name: String in ["고스트 셰이프", "고스트 마리오네트", "고스트 렐릭"]:
			var ghost: Dictionary = catalog.record_for(name)
			check(not ghost.is_empty() and world.skill_weight_refusal(ghost).is_empty(), name + " ignores the weight")
		check(world.skill_weight_refusal(catalog.record_for("에너지 볼트")) == SPELL_TEXT, "에너지 볼트 does not")
	var before: float = share()
	check(world._cast_job_skill(DECREASE, true), "and is cast: " + message())
	evidence["decrease"] = [before, share()]
	check(share() < before, "it lightens the bag: %.1f -> %.1f" % [before, share()])
	world.active_skill_buffs.clear()
	target.free()

## Potion, purchase, storage and sale at 90%.
func everyday() -> void:
	world.gold = 1000000
	world.inventory[STORED] = 10
	world.inventory[SOLD] = 4
	carry(90.0)
	var potion: String = world.hud_potion_name()
	if check(not potion.is_empty(), "an HP potion of the starter kit"):
		var held: int = int(world.inventory[potion])
		world.hp = 50
		world._use_quick_item(potion)
		check(world.hp > 50 and int(world.inventory[potion]) == held - 1, "%s is drunk: %d HP, %s" % [potion, world.hp, message()])
	var gold: int = world.gold
	var before: Dictionary = world.inventory.duplicate()
	var bought: Dictionary = world.source_shop.buy_merchant(POTION_OFFER, 1, 1)
	check(bought.get("ok", false) and world.gold < gold and world.inventory.keys().any(func(key: String) -> bool: return int(world.inventory[key]) > int(before.get(key, 0))), "a potion is bought into the bag: " + str(bought.get("reason", "")))
	var auto = world.inventory_automation
	var registered: Dictionary = auto.set_target("deposit", STORED, "", true, 6)
	check(registered.get("ok", false), "storage registered: " + str(registered.get("reason", "")))
	check(auto.execute("deposit", auto._stamp("deposit")).get("ok", false) and int(world.inventory[STORED]) == 6 and int(world.warehouse.stacks.get(STORED, 0)) == 4, "four are stored")
	check(auto.set_target("deposit", STORED, "", false).get("ok", false), "storage cleared")
	gold = world.gold
	world._sell_shop_item(SOLD, 1, "")
	check(int(world.inventory[SOLD]) == 3 and world.gold > gold, "one is sold: " + message())
	check(share() > 83.0, "all of it above the limit: %.1f%%" % share())

## The checks read the published sheet.
func no_bag_sums() -> void:
	var target: TwilightMonster = spawn(Vector2(40, 0))
	carry(95.0)
	settle()
	var original: RefCounted = world.carried_weight
	var counting := CountingWeight.new()
	for property: Dictionary in original.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE: counting.set(property.name, original.get(property.name))
	world.carried_weight = counting
	var bolt: Dictionary = catalog.record_for("에너지 볼트")
	for i: int in 200:
		skills.ready(bolt)
		world._player_attack_refused(target, "melee", true)
		world._auto_offense_ready(target)
	check(counting.sums == 0, "no bag sum in 600 checks: %d" % counting.sums)
	world.carried_weight = original
	target.free()

func movement() -> void:
	var seen: Array = []
	for percent: float in [10.0, 90.0, 120.0, 160.0, 220.0]:
		carry(percent)
		world._refresh_speed_modifiers()
		seen.append([world._effective_move_speed_multiplier(), world.player.equipment_move_speed_multiplier, world._effective_attack_speed_multiplier()])
	evidence["speeds"] = seen
	check(seen.all(func(row: Array) -> bool: return row == seen[0]), "the weight changes no speed: %s" % [seen])

func label() -> void:
	var menu: Script = load("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
	check(not menu.penalty_for(49, 100).shown and menu.penalty_for(83, 100).text == "무게패널티 없음", "no penalty label up to 83%")
	check(menu.penalty_for(8301, 10000).text == "행동불가", "행동불가 above it: " + str(menu.penalty_for(8301, 10000)))

func auto_stops() -> void:
	carry(95.0)
	settle()
	world.hud.show_message("")
	world.player.set_auto_enabled(true)
	world._run_auto_hunt(100000)
	check(world.player.auto_enabled and message().is_empty(), "AUTO waits a moment for 디크리즈 웨이트")
	world._run_auto_hunt(101000)
	check(world.player.auto_enabled, "still inside the wait")
	world._run_auto_hunt(102500)
	check(not world.player.auto_enabled and message() == ATTACK_TEXT, "then AUTO ends with the reason: " + message())
	world.player.set_auto_enabled(true)
	world._run_auto_hunt(102600)
	check(world.player.auto_enabled, "AUTO switched on again waits its moment again")
	world.player.set_auto_enabled(false)
	# The bag was emptied in time: AUTO goes on and the next wait starts anew.
	world.player.set_auto_enabled(true)
	world._run_auto_hunt(200000)
	carry(40.0)
	world._run_auto_hunt(203000)
	carry(95.0)
	world._run_auto_hunt(204000)
	check(world.player.auto_enabled, "a lightened bag keeps AUTO on")
	world.player.set_auto_enabled(false)

## A debit that publishes nothing (a proc's material) while the limit refuses
## attacks: the once-a-second check frees the character and AUTO goes on by
## itself. The check adds up no bag below the limit.
func stale_sheet() -> void:
	var target: TwilightMonster = spawn(Vector2(40, 0))
	carry(83.0, 1)
	settle()
	world.auto_over_weight() # the earlier wait is over
	world.player.set_auto_enabled(true)
	world._run_auto_hunt(300000)
	check(not world._auto_offense_ready(target) and world.over_attack_weight(), "AUTO does not attack above the limit")
	world.inventory[LOAD] -= 20
	world.mark_ownership_changed()
	check(share() <= 83.0 and world.over_attack_weight(), "the bag is light, the sheet not yet: %.2f%%" % share())
	world._recheck_over_weight()
	check(not world.over_attack_weight(), "the check publishes the bag's own weight")
	world._run_auto_hunt(301000)
	settle()
	check(world.player.auto_enabled and world._auto_offense_ready(target) and swing(target), "AUTO is still on and attacks again")
	# One bag unit is enough: exactly the limit is not left refused.
	carry(83.0, 1)
	var exact: float = float(world._inventory_weight_units()) / world.carried_weight.scale
	world.hud.character_state["carried_points"] = exact + 1.0 / world.carried_weight.scale
	world._recheck_over_weight()
	check(is_equal_approx(float(world.hud.character_state.carried_points) * world.carried_weight.scale, float(world._inventory_weight_units())), "a sheet one bag unit too heavy is corrected")
	# The capacity too, as when a carry buff starts without a publish.
	carry(84.0)
	world.active_item_buffs["검증 무게"] = {"remaining":60.0, "carry":int(world._carrying_capacity())}
	check(world.over_attack_weight(), "the old capacity is still shown")
	world._recheck_over_weight()
	check(not world.over_attack_weight(), "the new capacity is published")
	world.active_item_buffs.erase("검증 무게")
	world._update_hud()
	carry(50.0)
	var published: int = world.hud_publish_counts.items
	world._recheck_over_weight()
	carry(95.0)
	world._recheck_over_weight()
	check(world.hud_publish_counts.items == published + 1, "a correct sheet is not published again")
	carry(50.0)
	settle()
	world.player.set_auto_enabled(false)
	target.free()

func schedule() -> void:
	var m = world.inventory_automation.maintenance
	var definitions: Dictionary = m.schedule_definitions()
	if not check(definitions.get("ok", false), "original schedule tables"): return
	if not check(m.has_method("schedule_start_problem") and m.has_method("schedule_stock_pending"), "the schedule knows the weight before its start"): return
	carry(50.0)
	if world.has_method("auto_over_weight"): world.auto_over_weight()
	world.hp = world._effective_max_hp()
	var scroll: String = m.schedule_scroll_key(int(definitions.scroll_id))
	while not scroll.is_empty():
		world.inventory.erase(scroll)
		world.mark_ownership_changed()
		scroll = m.schedule_scroll_key(int(definitions.scroll_id))
	check(m.schedule_start_problem(11) == "", "a schedule may start at 50%: " + m.schedule_start_problem(11))
	carry(90.0)
	check(m.schedule_start_problem(11) == "행동 불가로 스케줄이 중단됩니다. · 소지품 무게가 83%를 넘어 행동 불능 상태입니다.", "not at 90%, before any fare: " + m.schedule_start_problem(11))
	# Nothing to store or sell: the original cancel, at 90% as at 100%.
	check(m.enable_schedule(true, true).get("ok", false), "route on")
	world.player.set_auto_enabled(true)
	world._run_auto_hunt()
	await create_timer(2.6).timeout
	m.next_automatic_check_ms = 0
	world._run_auto_hunt()
	check(not world.player.auto_enabled and m.schedule_machine.status == "행동 불가로 스케줄이 중단됩니다.", "CancelByOverWeight: " + str(m.schedule_machine.status))
	# Something to store: home first, not a cancel.
	var auto = world.inventory_automation
	world.inventory[STORED] = 10
	check(auto.set_target("deposit", STORED, "", true, 2).get("ok", false), "storage registered")
	carry(90.0)
	check(m.schedule_stock_pending(m.schedule_settings()), "the town step has work")
	world.player.set_auto_enabled(true)
	world._run_auto_hunt()
	await create_timer(2.6).timeout
	var steps: Array = []
	m.schedule_step_listener = func(name: String, _detail: Dictionary) -> void: steps.append(name)
	m.next_automatic_check_ms = 0
	world._run_auto_hunt()
	# No return scroll in the bag: the same original cancel after the try.
	check(steps == ["cancel"] and m.schedule_machine.status.begins_with("행동 불가로"), "without a return scroll it ends: %s %s" % [steps, m.schedule_machine.status])
	world.player.set_auto_enabled(false)
	auto.set_target("deposit", STORED, "", false)
	m.disable_schedule()
	m.schedule_step_listener = Callable()

func exempt() -> void:
	var target: TwilightMonster = spawn(Vector2(40, 0))
	carry(97.0)
	settle()
	check(not swing(target), "refused at 97%")
	# 헤라클레스 learned: 무게 제약 해제.
	world.job_class = "광전사"
	world.equipped_items = {"weapon":{"name":"검증 도끼", "type":"도끼", "slot":"weapon", "atk":20}}
	world._invalidate_equipment_static()
	catalog.learned[str(catalog.record_for(HERCULES).id)] = 1
	catalog.learned[str(catalog.record_for("하울").id)] = 1
	world.inventory["인장석"] = 100 # its material
	carry(97.0)
	settle()
	check(swing(target) and share() > 83.0, "헤라클레스 attacks at %.1f%%" % share())
	settle()
	check(refusal(catalog.record_for("하울")).is_empty(), "and casts: " + message())
	catalog.learned.erase(str(catalog.record_for(HERCULES).id))
	carry(97.0)
	settle()
	check(not swing(target) and refusal(catalog.record_for("하울")) == SPELL_TEXT, "without it neither, a physical skill included")
	world.job_class = job()
	world.equipped_items = {}
	world._invalidate_equipment_static()
	# Item collection 28172 신화의 증표 I (무게 패널티 감소).
	var book = world.item_book523
	check(book.prepare() and book.source.collections.has(COLLECTION), "collection 28172 is listed")
	var lines: Array = book.detail({"id":COLLECTION, "cards":[]}).effects
	check(lines.size() == 1 and str(lines[0].display) == "무게 83% 이상일 때 공격 가능", "its line is applied: " + str(lines))
	check(load("res://scripts/ui/original_ui/source_main_item_book_filters.gd").new(book.source).name_of_effect(331) == "무게 83% 이상일 때 공격 가능", "and the effect filter lists the same sentence")
	fill_collection()
	book._refresh_stats()
	carry(97.0)
	settle()
	check(book.complete(COLLECTION) and swing(target), "its owner attacks at 97%")
	settle()
	check(refusal(catalog.record_for("에너지 볼트")).is_empty(), "and casts: " + message())
	check(book.completion_lines(book.source.effects_of(COLLECTION), {}, world.equipment_collections.totals) == PackedStringArray(["무게 83% 이상일 때 공격 가능"]), "the completion shows the sentence")
	target.free()

func fill_collection() -> void:
	var book = world.item_book523
	var cards: Dictionary = {}
	for card: Dictionary in book.source.collection(COLLECTION).cards: cards[str(card.id)] = {}
	book.state.registered[COLLECTION] = cards

## A save written before this rule, with the collection already complete.
func old_save() -> void:
	settle()
	carry(97.0)
	check(world._save_game(true) == OK, "saved")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(not JSON.stringify(saved).contains("attack_over_weight"), "the rule adds nothing to the save")
	world.item_book523.import_state(null)
	world.item_book523._refresh_stats()
	carry(97.0)
	world._load_game(true)
	world.set_process(false)
	await process_frame
	world.item_weight_index[LOAD] = 1
	world._update_hud()
	var target: TwilightMonster = spawn(Vector2(40, 0))
	settle()
	check(int(world.inventory.get(LOAD, 0)) > 0 and share() > 83.0 and world.item_book523.complete(COLLECTION), "the old save opens with its bag and collection: %.1f%%" % share())
	check(swing(target), "and its owner attacks")
	target.free()
