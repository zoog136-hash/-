extends SceneTree
## Hunt experience and paid experience recovery on actual Main with the
## original pack (user approval 2026-12-24): tower multipliers by the 523 Land,
## growth potions outside the blessing, the +150 % cap per class and the 70 %
## adena recovery. Every number is compared with the original row it comes from.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const BASE = preload("res://scripts/lineagem_base508.gd")
const DEATH_WINDOW = preload("res://scripts/ui/original_ui/source_main_death_window.gd")
const RULES: String = "res://scripts/combat/hunt_experience523.gd"
const ABSOLUTE: int = 2542
const ORDINARY: int = 133
const MILLION: float = 1000000.0
const POTION: int = 258463 # 연금술사의 성장 비약, BuffClass 75683
## Land, arrival, an ordinary monster of that Land, multiplier.
const PLACES: Array = [
	["아덴 필드", 4, [33265,32412,33269,32416], 322, 1.0],
	["오만의 탑 4층", 22822, [32593,32740,32789,32994], 18161, 5.0],
	["지배의 탑 정상", 47223, [32621,32853,32812,33141], 63022, 20.0],
	["에스카로스", 47964, [32750,32758,33031,32960], 71904, 20.0],
]
var world: Node
var rules: Script
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

class FakeHud extends Node:
	var body: String = ""
	var accept: Callable
	func confirm_action(_title: String, text: String, _action: String, call_back: Callable) -> void:
		body = text
		accept = call_back

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RULES523_EXP523_FAIL: ", label)
	return ok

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
			world.background_transactions_enabled = false
			world.level = 90
			world.exp_need = world.EXP_PROGRESSION.required_for_level(90, world.exp_need)
			world.hp = world._effective_max_hp()
			if ResourceLoader.exists(RULES): rules = load(RULES)
			pack_ran = true
			original_rows()
			await places()
			running_potion_reloads()
			bonus_cap()
			recovery()
		world.queue_free()
		for i: int in 4: await process_frame
	print("RULES523_EXP523_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "hunt experience rules on actual Main")))
	quit(0 if failures.is_empty() else 1)

func original_rows() -> void:
	if not check(rules != null, "the hunt experience rules exist"): return
	# The three places by the original Land names; nothing else is listed.
	var lands: Dictionary = rules.LAND_MULTIPLIERS
	var expected: Dictionary = {}
	for land: Dictionary in SOURCE.rows("Land"):
		var name: String = str(land.get("Name", ""))
		var id: int = int(land.ID)
		if name.begins_with("[오만의 탑 리뉴얼]"): expected[id] = 5.0
		elif name.begins_with("[이벤트][마스터던전] 지배의 탑") or name.begins_with("[에스카로스]"): expected[id] = 20.0
	check(lands.size() == expected.size() and expected.keys().all(func(id: int) -> bool: return lands.get(id) == expected[id]), "Lands %s against the original names %s" % [lands, expected])
	for id: int in lands: check(is_equal_approx(rules.map_multiplier("m523_land_%d" % id), lands[id]), "Land %d" % id)
	for id: int in [4, 47914, 48274, 47981]: check(rules.map_multiplier("m523_land_%d" % id) == 1.0, "Land %d is no such place" % id)
	# The absolute buffs by BonusType 2542, none of them mixed with 133.
	var absolute: Dictionary = {}
	var ordinary: Dictionary = {}
	for bonus: Dictionary in SOURCE.rows("Bonus"):
		if int(bonus.BonusTypeID) == ABSOLUTE: absolute[int(bonus.ID)] = true
		elif int(bonus.BonusTypeID) == ORDINARY: ordinary[int(bonus.ID)] = true
	var buffs: Dictionary = {}
	var mixed: Dictionary = {}
	for link: Dictionary in SOURCE.rows("BuffBonus"):
		if absolute.has(int(link.BonusID)): buffs[int(link.BuffClassID)] = true
		elif ordinary.has(int(link.BonusID)): mixed[int(link.BuffClassID)] = true
	check(buffs.size() == rules.ABSOLUTE_BUFFS.size() and rules.ABSOLUTE_BUFFS.has_all(buffs.keys()), "every BuffClass of BonusType 2542: %d of %d" % [rules.ABSOLUTE_BUFFS.size(), buffs.size()])
	check(buffs.keys().all(func(id: int) -> bool: return not mixed.has(id)), "no BuffClass has both kinds of experience bonus")
	for id: int in [444512, 444552]: check(str(SOURCE.row("DescData_Korean", id).get("Description", "")).contains("소모하지 않"), "DescData %d" % id)

func bless(points: int) -> void:
	world.ain_service.blessing = points
	world.ain_service.spend_remainder = 0.0
	world.ain_service.last_regen_at = int(Time.get_unix_time_from_system())

func blessing_left() -> float:
	return float(world.ain_service.blessing) - float(world.ain_service.spend_remainder)

func spawn(npc_id: int, boss: bool = false) -> TwilightMonster:
	var actor: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":"검증 대상", "lv":1, "hp":1000, "atk":0, "ac":0, "mr":0, "sprite_id":"", "exp":int(SOURCE.row("NpcClass", npc_id).Exp), "boss":boss}, world.player, world, null)
	actor.is_boss = boss
	actor._hunt_scaled = false
	actor.apply_hunt_balance()
	actor.set_process(false)
	actor.set_physics_process(false)
	return actor

## Experience one kill gives, through Main's own death reward.
func kill(npc_id: int, boss: bool = false) -> int:
	var actor: TwilightMonster = spawn(npc_id, boss)
	var before: int = world.experience
	actor.dead = true
	world._on_monster_died(actor)
	actor.queue_free()
	return world.experience - before

func drink() -> bool:
	world.active_item_buffs = {}
	world.item_use_cooldowns = {}
	var staged: Dictionary = SUPPLY.stage(world, [{"item_class_id":POTION, "amount":1, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok", false), "growth potion granted: %s" % staged.get("error", "")): return false
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	var record: Dictionary = DROPS.variant_item(DROPS.definition_id(str(POTION)).get("native_record", {}), 1)
	var used: Dictionary = STACK.try_use(world, str(record.name))
	return check(used.get("ok", false) and world._active_item_buff_total("xp") == 500, "growth potion +500%%: %s" % used.get("reason", ""))

func places() -> void:
	var table: Array = []
	var waive: Array = world.ITEM523_TELEPORT_WAIVE + world.DUNGEON523_ENTRY_WAIVE + ["MinLevel", "LandCondition", "CompetitionDungeonLand", "PccheckLog"]
	var spent_field: float = -1.0
	for place: Array in PLACES:
		world.active_item_buffs = {}
		var moved: Dictionary = world.content523_enter_land(place[1], place[2], waive)
		if not check(moved.ok and world._kill_map_id() == "m523_land_%d" % place[1], "%s entered: %s" % [place[0], moved.reason]): continue
		await placed_monster()
		world.level = 90
		world.experience = 0
		var base: int = int(SOURCE.row("NpcClass", place[3]).Exp)
		var scaled: float = base * 2.0 * place[4]
		var ordinary: float = world._experience_multiplier()
		var row: Dictionary = {"place":place[0], "land":place[1], "npc":place[3], "source_exp":base}
		bless(99999)
		row["blessing"] = kill(place[3])
		row["blessing_boss"] = kill(place[3], true)
		bless(0)
		world.ain_service.dragon_orb_expires_at = 0
		row["none"] = kill(place[3])
		if drink():
			check(is_equal_approx(world._experience_multiplier(), ordinary), "the potion is no ordinary bonus")
			bless(99999)
			row["blessing_potion"] = kill(place[3])
			bless(0)
			row["none_potion"] = kill(place[3])
			check(absi(int(row.blessing_potion) - roundi(scaled * ordinary * 7.0 + scaled * 5.0)) <= 1, "%s potion with blessing: %d" % [place[0], row.blessing_potion])
			check(absi(int(row.none_potion) - roundi(scaled * ordinary + scaled * 5.0)) <= 1, "%s potion without blessing: %d" % [place[0], row.none_potion])
		check(absi(int(row.blessing) - roundi(scaled * ordinary * 7.0)) <= 1, "%s x%d applied once: %d" % [place[0], place[4], row.blessing])
		check(absi(int(row.none) - roundi(scaled * ordinary)) <= 1, "%s without blessing: %d" % [place[0], row.none])
		check(absi(int(row.blessing_boss) - roundi(scaled / 2.0 * ordinary * 7.0)) <= 1, "%s boss, not doubled: %d" % [place[0], row.blessing_boss])
		# The same monster costs the same blessing everywhere.
		bless(99999)
		world.active_item_buffs = {}
		kill(PLACES[0][3])
		var spent: float = 99999.0 - blessing_left()
		if spent_field < 0.0: spent_field = spent
		check(is_equal_approx(spent, spent_field), "%s blessing use %.4f, field %.4f" % [place[0], spent, spent_field])
		# A monster the field itself placed.
		var actor: Variant = placed()
		if actor != null:
			var before: int = world.experience
			bless(99999)
			var due: int = roundi(actor.hunt_base_experience() * place[4] * ordinary * 7.0)
			actor.dead = true
			world._on_monster_died(actor)
			check(absi(world.experience - before - due) <= 1, "%s own monster %s: %d, due %d" % [place[0], actor.monster_name, world.experience - before, due])
			row["own"] = [actor.monster_name, world.experience - before]
		check(row.has("own"), "%s has monsters" % place[0])
		table.append(row)
	evidence["one_kill_lv90"] = table

func placed() -> Variant:
	for slot: Dictionary in world.field_population.slots:
		var actor: Variant = slot.get("monster")
		if is_instance_valid(actor) and not actor.dead and actor.exp_reward > 0: return actor
	return null

## Lets the game run until the field has placed a monster of its own.
func placed_monster() -> void:
	world.set_process(true)
	for i: int in 900:
		world.hp = world._effective_max_hp()
		await process_frame
		if i > 30 and placed() != null: break
	world.set_process(false)

## A potion drunk before the update: its saved buff has no new field.
func running_potion_reloads() -> void:
	if not drink(): return
	var saved: Dictionary = world.active_item_buffs.values()[0]
	check(not saved.has("absolute"), "the save format is unchanged")
	check(world._save_game(true) == OK, "saved with a running potion")
	world.active_item_buffs = {}
	world._load_game(true)
	check(world._active_item_buff_total("xp") == 500 and world.has_method("_absolute_experience_bonus") and is_equal_approx(world._absolute_experience_bonus(), 5.0), "the loaded potion is absolute")
	check(is_equal_approx(world._experience_multiplier(), 1.0), "and not multiplied: %s" % world._experience_multiplier())
	world.active_item_buffs = {}

func bonus_cap() -> void:
	var caps: Dictionary = {}
	for row: Dictionary in SOURCE.rows("MaxBonusByCharacterClass"):
		if int(row.BonusTypeID) == ORDINARY: caps[int(row.CharacterClassID)] = float(row.Value) / MILLION
	check(caps.size() == 11 and caps.values().all(func(cap: float) -> bool: return cap == 1.5), "11 classes at +150%%: %s" % caps)
	var worn: Dictionary = world.equipped_items
	var job: String = world.job_class
	var seen: Dictionary = {}
	for name: String in ["군주","기사","요정","마법사","다크엘프","총사","투사","암흑기사","신성검사","광전사","사신","뇌신","마검사"]:
		var id: int = BASE.source_class_id(name)
		if not check(id > 0, name + " is an original class"): continue
		world.job_class = name
		for bonus: float in [1.4, 2.0]:
			world.equipped_items = {"weapon":{"name":"검증 검", "slot":"weapon", "type":"한손검", "xp":bonus}}
			world._invalidate_equipment_static()
			var due: float = 1.0 + (minf(bonus, caps[id]) if caps.has(id) else bonus)
			check(is_equal_approx(world._experience_multiplier(), due), "%s +%d%%: x%.2f, due x%.2f" % [name, bonus * 100.0, world._experience_multiplier(), due])
		seen[name] = world._experience_multiplier()
	check(is_equal_approx(seen.get("뇌신", 0.0), 3.0) and is_equal_approx(seen.get("마검사", 0.0), 3.0), "뇌신 and 마검사 have no row and no cap")
	evidence["cap_at_200_percent"] = seen
	world.job_class = job
	world.equipped_items = worn
	world._invalidate_equipment_static()

func loss(id: int, lost: int) -> Dictionary:
	return {"id":str(id), "at":world.death_recovery.now(), "map":world.active_map_id, "cause":"검증", "level":90, "exp":lost, "cost":1000, "exp_claimed":false, "item":{}, "item_claimed":true, "revived":true}

func recovery() -> void:
	var service: RefCounted = world.death_recovery
	service.state = service.fresh()
	service.state.next_id = 5
	# Records as an older save holds them; 1003 has no whole 70 %.
	service.state.records = [loss(1, 1003), loss(2, 1003), loss(3, 1003), loss(4, 1003)]
	service.state.last_time = int(service.state.records[-1].at)
	world.gold = 1000000
	world.inventory["다이아"] = 1000
	world.experience = 0
	check(world._save_game(true) == OK, "saved with open losses")
	world._load_game(true)
	check(service.state.records.size() == 4 and not service.save_blocked, "an old save with open losses loads")
	world.experience = 0
	var got: Dictionary = {}
	for pair: Array in [["1","free",1003], ["2","adena",702], ["3","gem",1003]]:
		var quote: Dictionary = service.quote(pair[0], "exp", pair[1])
		if not check(quote.ok, "%s offered: %s" % [pair[1], quote.message]): continue
		check(int(quote.get("restored", -1)) == pair[2], "%s shows %d before paying" % [pair[1], int(quote.get("restored", -1))])
		var before: int = world.experience
		var gold: int = world.gold
		check(service.recover(quote).ok and world.experience - before == pair[2], "%s returns %d of 1003" % [pair[1], world.experience - before])
		check(gold - world.gold == (1000 if pair[1] == "adena" else 0), "%s price unchanged" % pair[1])
		got[pair[1]] = world.experience - before
	check(service._entry("2").exp_claimed and not service.quote("2", "exp", "gem").ok, "the rest is not offered again")
	evidence["recovery_of_1003"] = got
	# The window asks with the original question and shows the amount.
	var texts: Dictionary = {"free":10952, "adena":10962, "certificate":10972, "gem":10982}
	for mode: String in texts:
		var text: String = service.exp_confirm_text({"mode":mode, "lost":1003, "restored":702 if mode == "adena" else 1003}) if service.has_method("exp_confirm_text") else ""
		check(text.begins_with(str(SOURCE.row("UITextData_Korean", texts[mode]).get("Description", "?")).replace("\r", "").replace("\\n", "\n")), "%s asks with UIText %d: %s" % [mode, texts[mode], text])
	var hud := FakeHud.new()
	var window = DEATH_WINDOW.new()
	window._service = service
	window._hud = weakref(hud)
	window._tab = "exp"
	window._selected = "4"
	window._recover("adena")
	check(hud.body.contains("70%") and hud.body.contains("702") and hud.body.contains("1,000 아데나"), "the original window's question: " + hud.body)
	hud.free()
