extends SceneTree
## 토템 삭제 (사용자 결정 2026-12-08, docs/TOTEM523_REMOVAL.md). The totem
## modules stay (their baked input is part of the startup bake key), but the
## game no longer reads them: a totem object that would grant huge bonuses
## changes no stat, damage, accuracy, EXP or reduction; kills record nothing;
## conversion and actions are refused; the menu has no totem tile and the
## window does not open. The saved totem_state is written back unchanged.
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

class LoudTotems extends RefCounted:
	var save_blocked: bool = false
	var kills: int = 0
	func bonus(_name: String) -> int: return 9999
	func stat_record() -> Dictionary: return {"name":"loud totem","str":50,"hp":50000,"ac":-50,"source_m_native_item":false}
	func resonance() -> Dictionary: return {"pierce_reduction_fraction":0.9}
	func map_experience_fraction(_land: int, _path: String) -> float: return 5.0
	func record_kill(_id: int) -> bool: kills += 1; return true
	func recipes() -> Array: return [{"ID":1}]

class LoudCombat extends RefCounted:
	var settings_blocked: bool = false
	var calls: int = 0
	func tick(_delta: float) -> void: calls += 1
	func incoming(_a: Variant, _t: String, _d: int) -> int: calls += 1; return 0
	func on_hit(_a: Variant, _b: Variant, _c: Variant) -> void: calls += 1
	func barrier_flat() -> int: calls += 1; return 9999

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("TOTEM523_REMOVAL_FAIL: ",label)
	return condition

func _initialize() -> void: call_deferred("run")

func stats(world: Node) -> Dictionary:
	world._invalidate_equipment_static()
	if world.get("_stat_memo") is Dictionary: world._stat_memo.clear()
	return {"melee":world._catalog_damage_bonus("melee"),"magic":world._catalog_damage_bonus("magic"),
		"hit":world._catalog_accuracy_bonus("melee"),"magic_hit":world._magic_accuracy_stat(),
		"ac":world._effective_ac_uncached(),"reduction":world._damage_reduction_stat_uncached(),
		"max_hp":world._effective_max_hp(),"xp":world._experience_multiplier(),
		"pierce":world.totem_reduction_pierce(),"map_xp":world.totem_map_experience(),
		"str":world._effective_attribute("STR")}

func run() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	world.field_population.set_process(false); world.player.set_physics_process(false)
	check(world.TOTEMS_REMOVED523 == true, "totems are removed")
	var real_totems: Variant = world.totems
	var real_combat: Variant = world.totem_combat
	var before: Dictionary = stats(world)
	var loud := LoudTotems.new(); var loud_combat := LoudCombat.new()
	world.totems = loud; world.totem_combat = loud_combat
	var after: Dictionary = stats(world)
	check(after == before, "a totem object with huge bonuses changes nothing (%s vs %s)" % [JSON.stringify(after),JSON.stringify(before)])
	check(before.pierce == 0.0 and before.map_xp == 0.0, "no totem reduction pierce or map EXP")
	check(world._totem_bonus("MeleeDamage") == 0, "every totem bonus reads 0")
	check(not world.totem_conversion_quote(1).get("ok",true), "totem conversion is refused")
	world._totem_action_requested("grow",1,0,0)
	world._process(0.016)
	check(loud.kills == 0 and loud_combat.calls == 0, "kills, actions, ticks and hits never reach the totem modules (kills %d, combat %d)" % [loud.kills,loud_combat.calls])
	world.totems = real_totems; world.totem_combat = real_combat
	var hud: Node = world.hud
	var opened_section: String = str(hud.active_section)
	hud.open_totems()
	check(str(hud.active_section) == opened_section and str(hud.active_section) != "totems", "the totem window does not open")
	check(not hud.ORIGINAL_MENU_CELLS.has("totems") and hud.ORIGINAL_MENU_CELLS[23] == "", "the original menu cell 23 (토템) is an empty space")
	var saved_state: Variant = world.totems.export_state() if not world.totems.save_blocked else {}
	check(world._save_game(true) == OK, "save still works")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world.SAVE_PATH)) if FileAccess.file_exists(world.SAVE_PATH) else {}
	check(not data.is_empty() and data.has("totem_state"), "the totem_state save field is kept")
	evidence = {"before":before,"saved_state_keys":(saved_state as Dictionary).keys() if saved_state is Dictionary else []}
	world.queue_free()
	await process_frame
	print("TOTEM523_REMOVAL_RESULT " + JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	quit(0 if failures.is_empty() else 1)
