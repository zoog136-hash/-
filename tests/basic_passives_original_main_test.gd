extends SceneTree
## User decision 2026-12-22 "모두 원본대로": the basic class passives take the
## original BuffBonus numbers instead of made-up ones (광전사 기간틱 gave +120 HP,
## the original gives +1,950 at level 90), and 기간틱(라이징) gives +10% max HP,
## not 11 times. Actual Main with the original pack; the expected numbers are
## read here from the original tables, not from the code under test:
## each converted passive at levels 60 and 90, a group's effect counted once,
## relic increments on top, held passives unchanged, and a save whose HP is
## above the new maximum.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const CARDS = preload("res://scripts/card_draw_fusion.gd")
## Original bonus -> [stat, divisor of the raw value].
const UNITS: Dictionary = {"HPPlus":["hp",1.0],"MPPlus":["mp",1.0],"CarryPlus":["weight",100.0],"DamageReduction":["damageReduction",1.0],"PVEDamageReduction":["pveDamageReduction",1.0],"PVPDamageReduction":["pvpDamageReduction",1.0],
	"ArmorClass":["def",1.0],"ArmorClassBonus":["def",1.0],"MagicResist":["mr",1.0],"MeleeHit":["meleeHit",1.0],"MeleeDamage":["meleeDamage",1.0],"RuneSwordDamageBonus":["meleeDamage",1.0],"MeleeCritical":["meleeCrit",1.0],"RangeEvasion":["er",1.0],
	"Strength":["str",1.0],"Dexterity":["dex",1.0],"AttackSpeedBonus":["attackSpeed",10000.0],"CastSpeedBonus":["castSpeed",10000.0],"DamageReductionPercent":["receivedReductionPct",10000.0],"RangeDamageReductionPercent":["receivedRangedReductionPct",10000.0],
	"MeleeDamageReductionPercent":["receivedMeleeReductionPct",10000.0],"HPPotionIncreasePercent":["potionPct",10000.0],"KarmaLife":["lfe",1.0],"MPRegenOverWeightProbability":["mpRegenOverWeightPct",10000.0]}
const MADE_UP: Array[String] = ["hpFlat","atk","rangedReduction","receivedReduction","counterReduction","potionFlat"]
const WEAPONS: Dictionary = {11:"체인소드", 84:"사이드", 102:"마검"}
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
		printerr("BASIC_PASSIVE_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func run() -> void:
	if PRESENCE.definitions():
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		await frames(6)
		if check(QA.enter_game(world, "광전사"), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			world.background_transactions_enabled = false
			catalog = world.original_skills.catalog
			pack_ran = true
			await saved_hp()
			passives()
			once()
			relic()
		world.queue_free()
		await frames()
	print("BASIC_PASSIVE_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "basic passives on actual Main")))
	quit(0 if failures.is_empty() else 1)

func section() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/skills/source_approx523.json")).get("basic_passives", {})

func reset(job: String, level: int) -> void:
	world.job_class = job
	world.level = level
	world.equipped_items.clear()
	world.equipped_catalog["성물"] = {}
	catalog.learned.clear()
	world._invalidate_equipment_static()

func wear(type_id: int) -> void:
	world.equipped_items["weapon"] = {"name":"검증 무기", "slot":"weapon", "type":WEAPONS[type_id]}
	world._invalidate_equipment_static()

## {stat: value} and the weapon rows of a passive at `level`, from the tables:
## the highest CharacterLevel reached per bonus, base spell level only.
func original(spell_id: int, level: int) -> Dictionary:
	var best: Dictionary = {}
	var out: Dictionary = {"stats":{}, "weapons":[], "speed":0.0, "unread":[]}
	for link: Dictionary in DEF.related("SpellBonus", "SpellClassID", spell_id):
		var bonus: Dictionary = DEF.row("Bonus", int(link.BonusID))
		if int(link.MinSpellLevel) != 0 or str(DEF.row("BonusType", int(bonus.BonusTypeID)).Name) != "BuffClassID": continue
		for row: Dictionary in DEF.related("BuffBonus", "BuffClassID", int(bonus.Value)):
			if int(row.MinSpellLevel) != 0 or int(row.CharacterLevel) > level: continue
			var given: Dictionary = DEF.row("Bonus", int(row.BonusID))
			var name: String = str(DEF.row("BonusType", int(given.BonusTypeID)).Name)
			if name == "WeaponType": out.weapons.append(int(given.Value)); continue
			if not best.has(name) or int(row.CharacterLevel) > int(best[name][0]): best[name] = [int(row.CharacterLevel), float(given.Value)]
	for name: String in best:
		if name == "MoveSpeedBonus": out.speed = best[name][1] / 1000000.0
		elif UNITS.has(name): out.stats[UNITS[name][0]] = float(out.stats.get(UNITS[name][0], 0.0)) + best[name][1] / float(UNITS[name][1])
		else: out.unread.append(name)
	return out

func passives() -> void:
	var list: Dictionary = section().get("ids", {})
	check(list.size() == 41, "41 basic passives are converted: %d" % list.size())
	var bindings: Dictionary = catalog.source523.bindings.skills
	for id: String in list:
		var entry: Dictionary = list[id]
		for level: int in [60, 90]:
			var label: String = "%s %s Lv.%d" % [entry["class"], entry.name, level]
			var expected: Dictionary = original(int(bindings[id].spell_id), level)
			for stat: String in entry.get("keep", {}): expected.stats[stat] = float(entry.keep[stat])
			if not check(not expected.stats.is_empty() or expected.speed > 0.0, label + ": the original has numbers"): continue
			reset(str(entry["class"]), level)
			# A 요정 passive of one element needs that school.
			var school: String = str(catalog.by_id[id].get("school", ""))
			if school in ["water", "earth", "wind", "fire"]: catalog.schools["요정"] = school
			if not expected.weapons.is_empty():
				catalog.learned[id] = 1
				check(catalog.stat(str(expected.stats.keys()[0])) == 0.0, label + ": nothing without its weapon")
				catalog.learned.clear()
				wear(int(expected.weapons[0]))
			var before: Dictionary = {}
			for stat: String in expected.stats.keys() + MADE_UP: before[stat] = catalog.stat(stat)
			catalog.learned[id] = 1
			var got: Dictionary = {}
			for stat: String in expected.stats: got[stat] = snappedf(catalog.stat(stat) - float(before[stat]), 0.001)
			var right: bool = expected.stats.keys().all(func(stat: String) -> bool: return is_equal_approx(float(got[stat]), float(expected.stats[stat])))
			check(right, "%s: %s, the original says %s" % [label, got, expected.stats])
			for stat: String in MADE_UP.filter(func(made: String) -> bool: return not entry.get("keep", {}).has(made)): check(is_equal_approx(catalog.stat(stat), float(before[stat])), "%s: the made-up %s is gone" % [label, stat])
			check(is_equal_approx(catalog.speed(), 1.0 + expected.speed), "%s: move speed %s, the original says %s" % [label, catalog.speed(), 1.0 + expected.speed])
	for id: String in section().get("held", {}):
		var record: Dictionary = catalog.by_id[id]
		check(not record.has("basic_original523") and str(record.get("source_direct523", {}).get("kind", "")) == "", "%s is held as it was" % section().held[id].name)

func once() -> void:
	reset("마법사", 90)
	catalog.learned[catalog.record_for("홀리 스위프트").id] = 1
	check(is_equal_approx(catalog.stat("attackSpeed"), 10.0), "홀리 스위프트 alone: %s" % catalog.stat("attackSpeed"))
	catalog.learned[catalog.record_for("홀리 스위프트 (에이션트)").id] = 1
	check(is_equal_approx(catalog.stat("attackSpeed"), 20.0) and is_equal_approx(catalog.stat("castSpeed"), 20.0), "에이션트 replaces it (one buff group): attack %s, cast %s" % [catalog.stat("attackSpeed"), catalog.stat("castSpeed")])
	reset("마검사", 90)
	wear(102)
	catalog.learned[catalog.record_for("룬 마스터리").id] = 1
	check(is_equal_approx(catalog.stat("meleeDamage"), 5.0) and is_equal_approx(catalog.stat("lfe"), 1.0), "룬 마스터리: %s, LFE %s" % [catalog.stat("meleeDamage"), catalog.stat("lfe")])
	catalog.learned[catalog.record_for("룬 마스터리(에이스)").id] = 1
	check(is_equal_approx(catalog.stat("meleeDamage"), 5.0) and is_equal_approx(catalog.stat("lfe"), 2.0), "에이스 replaces it: %s, LFE %s" % [catalog.stat("meleeDamage"), catalog.stat("lfe")])
	reset("광전사", 90)
	catalog.learned[catalog.record_for("기간틱").id] = 1
	var plain: int = world._effective_max_hp()
	catalog.learned[catalog.record_for("기간틱(라이징)").id] = 1
	world._invalidate_equipment_static()
	evidence["rising"] = [plain, world._effective_max_hp()]
	check(absi(world._effective_max_hp() - roundi(plain * 1.1)) <= 1, "기간틱(라이징) is +10%% max HP: %d -> %d" % [plain, world._effective_max_hp()])

## A relic of the original raises the spell level: its increment (level 1 minus
## level 0 rows) comes on top of the original base, once.
func relic() -> void:
	reset("군주", 90)
	var id: String = str(catalog.record_for("브레이브 바이탈").id)
	catalog.learned[id] = 1
	check(is_equal_approx(catalog.stat("hp"), 500.0), "브레이브 바이탈 at 90: %s" % catalog.stat("hp"))
	for row: Dictionary in world.catalog_db["성물"]:
		if int(row.get("source_card_id", 0)) != 21428: continue
		world.card_draw_fusion.owned["성물"][CARDS.card_id(row)] = true
		world.equipped_catalog["성물"] = row.duplicate(true)
		break
	check(is_equal_approx(catalog.stat("hp"), 550.0), "with a relic of its grade: %s, the original level 1 says 550" % catalog.stat("hp"))
	world.equipped_catalog["성물"] = {}
	check(is_equal_approx(catalog.stat("hp"), 500.0), "and back: %s" % catalog.stat("hp"))

## 기간틱(라이징) let HP reach 11 times the maximum; such a save must load.
func saved_hp() -> void:
	world.level = 85
	catalog.learned[catalog.record_for("기간틱").id] = 1
	catalog.learned[catalog.record_for("기간틱(라이징)").id] = 1
	world._invalidate_equipment_static()
	world.hp = world._effective_max_hp()
	world.gold = 123456
	check(world._save_game(true) == OK, "saved")
	var path: String = world.save_path()
	for value: int in [50000, 700, 0]:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		data["hp"] = value
		var out := FileAccess.open(path, FileAccess.WRITE)
		out.store_string(JSON.stringify(data))
		out.close()
		world._load_game(true)
		await QA.wait_for_aden_source(self, world)
		var most: int = world._effective_max_hp()
		evidence["loaded %d" % value] = [world.hp, most]
		if value > most: check(world.hp == most, "HP %d loads as the maximum %d: %d" % [value, most, world.hp])
		elif value > 0: check(world.hp == value, "HP %d stays: %d" % [value, world.hp])
		else: check(world.hp >= 0 and world.hp <= most, "HP 0 loads: %d" % world.hp)
		check((world.hp > 0) == (value > 0) or value == 0, "nobody dies of the new maximum")
		check(not world.source_save_blocked and world.gold == 123456 and world._save_game(true) == OK, "HP %d: the game saves on (%s)" % [value, world.patch523_owner_state_problem])
