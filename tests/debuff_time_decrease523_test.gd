extends SceneTree
## 강화 단계 방어 발동: 피격 스턴 시간 감소 (InvokeOption type 26
## Defence_DebuffTimeDecrease). Without the original definition ZIP: the
## owner accepts the original column shape (Param1 SpellClassID, Param2
## seconds, BySpellAttack true) and nothing else, a hit by another SpellClassID
## or by no spell keeps the duration, a matching row takes Param2 seconds off
## (never below 0) at its Bonus probability per million, and reduce() leaves
## every duration unchanged while no pack is installed. With the pack:
## 지휘관의 휘장 #183681 +8 (bless 1) answers its 94 original rows at
## probability 1000000, and +7 answers none.
const OWNER = preload("res://scripts/crafting/debuff_time_decrease523.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const COMMANDER := 183681
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

class FakeWorld extends Node:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("DEBUFF_TIME_DECREASE523_FAIL: ", label)
	return condition

func _initialize() -> void: call_deferred("run")

## InvokeOption 7961 as authored (원본 InvokeOption.json: 데스 샷 #44302).
func original_row() -> Dictionary:
	return {"ID":7961, "InvokeOptionTypeID":26, "BySpellAttack":true, "Param1":44302, "Param2":1, "Param3":0, "Param4":false, "Param5":false, "Param6":0,
		"AttackTypeID":0, "TargetEffectSpriteID":21520, "SuccessedInvokeOptionID":0}

func static_rules() -> void:
	check(OWNER.TYPE_ID == 26, "Defence_DebuffTimeDecrease InvokeOption type")
	var row: Dictionary = original_row()
	check(OWNER.supported(row), "the original type-26 column shape is run")
	var other: Dictionary = row.duplicate(); other.InvokeOptionTypeID = 2
	check(not OWNER.supported(other), "another InvokeOption type is not run")
	var melee: Dictionary = row.duplicate(); melee.BySpellAttack = false
	check(not OWNER.supported(melee), "BySpellAttack false is not run (no original row authors it)")
	var no_spell: Dictionary = row.duplicate(); no_spell.Param1 = 0
	check(not OWNER.supported(no_spell), "a row without a SpellClassID is not run")
	var no_seconds: Dictionary = row.duplicate(); no_seconds.Param2 = 0
	check(not OWNER.supported(no_seconds), "a row without seconds is not run")
	var world := FakeWorld.new()
	root.add_child(world)
	world.rng.seed = 26
	var always: Array = [{"option":row, "probability":1000000, "item_name":"지휘관의 휘장"}]
	check(is_equal_approx(OWNER.apply_rows(world, always, 44302, 3.0), 2.0), "a hit by Param1 loses Param2 seconds")
	check(OWNER.fired.size() == 1 and int(OWNER.fired[0].option) == 7961, "the fired row is recorded")
	check(is_equal_approx(OWNER.apply_rows(world, always, 44302, 0.5), 0.0), "the duration never goes below 0")
	check(is_equal_approx(OWNER.apply_rows(world, always, 82, 3.0), 3.0), "a hit by another SpellClassID keeps the duration")
	check(is_equal_approx(OWNER.apply_rows(world, [{"option":row, "probability":0, "item_name":"x"}], 44302, 3.0), 3.0), "probability 0 never fires")
	var landed: int = 0
	for attempt: int in 2000:
		if OWNER.apply_rows(world, [{"option":row, "probability":250000, "item_name":"x"}], 44302, 3.0) < 3.0: landed += 1
	evidence["quarter_rate"] = landed
	check(landed > 400 and landed < 600, "probability is Bonus.Value per million (250000 -> about 1 in 4, got %d/2000)" % landed)
	if SOURCE.not_installed():
		check(is_equal_approx(OWNER.reduce(world, 44302, 3.0), 3.0), "no pack: no row is read and the duration is unchanged")
	check(is_equal_approx(OWNER.reduce(world, 0, 3.0), 3.0), "a stun without a SpellClassID (monster melee, AI user) never matches")
	world.queue_free()

func pack_rows() -> void:
	var rows: Array = OWNER.item_options(COMMANDER, 8, 1)
	evidence["commander_plus8_rows"] = rows.size()
	check(rows.size() == 94, "지휘관의 휘장 +8 answers its 94 original type-26 rows (got %d)" % rows.size())
	var spells: Dictionary = {}
	for entry: Dictionary in rows:
		spells[int(entry.option.Param1)] = true
		check(int(entry.probability) == 1000000 and int(entry.option.Param2) == 1 and int(entry.row_id) > 0, "row %d: probability 1000000, 1 second" % int(entry.row_id))
	check(spells.has(116204) and spells.has(82), "얼티밋 스턴 #116204 and 쇼크 스턴 #82 are among the answered spells")
	check(OWNER.item_options(COMMANDER, 7, 1).is_empty(), "지휘관의 휘장 +7 has no type-26 row")

func run() -> void:
	static_rules()
	if not SOURCE.not_installed(): pack_rows()
	print("DEBUFF_TIME_DECREASE523_RESULT " + JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, not SOURCE.not_installed(), "지휘관의 휘장 +8 original type-26 rows")))
	quit(0 if failures.is_empty() else 1)
