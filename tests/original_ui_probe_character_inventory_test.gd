extends SceneTree
## Runtime probe (tests/original_ui_probe.gd) over the original inventory and
## character windows as the phone opens them: no visible original Button may
## be left without an action and no visible original Text may still show
## authored placeholder copy (user 2026-12-07 "세부 UI까지 전부 적용해").
## Findings that are known and documented are listed in ALLOWED with why.
##   godot --headless --path <repo> --script res://tests/original_ui_probe_character_inventory_test.gd
##   [-- --source523-pack=<installed pack with the UI add-on>]  real windows
const PROBE = preload("res://tests/original_ui_probe.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PACK = preload("res://scripts/boot/source523_pack.gd")
const HOST = preload("res://scripts/maps/current523_host.gd")
## "member@offset" -> reason a finding is accepted.
const ALLOWED: Dictionary = {}
var checks: int = 0
var failures: Array[String] = []
var report: Dictionary = {}

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("ORIGINAL_UI_PROBE_FAIL: " + label)

func arg(prefix: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with(prefix): return value.trim_prefix(prefix)
	return ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_rules()
	var base: String = arg("--source523-pack=")
	if not base.is_empty(): await _windows(base)
	print("ORIGINAL_UI_PROBE_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"report":report,"real_input_checked":not base.is_empty()}, not base.is_empty(), "original character/inventory windows on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _rules() -> void:
	for text: String in ["9,999,999,999", "00", "888회", "(00/100)", "버프텍스트", "호칭은여덟글자요", "Text Label", "555"]:
		check(PROBE.is_placeholder(text), "placeholder copy is recognised: " + text)
	for text: String in ["1,000", "12", "장비 정보", "STR", "120/150", "0", "0.0%", "+0", "5"]:
		check(not PROBE.is_placeholder(text), "real values are not placeholders: " + text)

func frames(n: int) -> void:
	for i: int in n: await process_frame

func _record(name: String) -> void:
	var found: Dictionary = PROBE.probe(root)
	report[name] = found
	check(int(found.visible_nodes) > 0, name + ": original nodes are drawn")
	for kind: String in ["inert_buttons", "placeholder_texts"]:
		for entry: String in found[kind]:
			var key: String = entry.get_slice(" ", 0)
			if ALLOWED.has(key): continue
			check(false, "%s: %s %s" % [name, kind, entry])

func _windows(base: String) -> void:
	var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
	check(read.ok and PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base))).ok, "installed pack applied")
	HOST.refresh()
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	var hud: Node = null
	for _frame: int in 1500:
		hud = world.get("hud")
		if bool(world.get("current523_aden_play_active")) and is_instance_valid(hud) and is_instance_valid(hud.get("original_main_ui_controller")) and bool(hud.get("original_main_ui_controller").get("_has_player_values")): break
		await process_frame
	var controller: Node = hud.get("original_main_ui_controller") if is_instance_valid(hud) else null
	check(is_instance_valid(controller), "the original main UI is bound")
	if not is_instance_valid(controller):
		world.free()
		return
	if bool(hud.get("class_picker_initial")): hud.call("complete_class_selection")
	await frames(30)
	_record("hud")
	hud.call("_navigate", "inventory")
	await frames(10)
	check(controller.inventory_is_open(), "the inventory opens")
	_record("inventory")
	hud.call("_close_workspace")
	controller.close_inventory()
	await frames(5)
	hud.call("_navigate", "character")
	await frames(10)
	check(controller.character_is_open(), "the character window opens")
	_record("character")
	var side: Node = hud.get("lineage_side_ui")
	side.call("_show_stats_page")
	controller.try_open_character_stats()
	await frames(5)
	_record("character_stats")
	var view: RefCounted = controller.get("_character_view")
	if view != null:
		view.call("_stat_tapped", 1)
		await frames(3)
		_record("character_stat_card")
		view.call("open_nickname", view.get("_parent").get_ref())
		await frames(5)
		_record("character_nickname")
	hud.call("_close_workspace")
	controller.close_character()
	await frames(3)
	hud.call("open_detailed_status")
	await frames(10)
	_record("stat_detail")
	hud.call("_close_workspace")
	world.free()
	await frames(3)
