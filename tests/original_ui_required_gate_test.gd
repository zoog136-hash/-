extends SceneTree
## Original UI only (user decision 2026-12-08): without a bound original UI
## pack the game shows one notice ("원본 UI 팩이 필요합니다 — 다시 받기")
## and holds the world. A repository validation run is the only exception,
## and that check can never be true in an exported build.
const LEGACY = preload("res://scripts/maps/legacy_layout_policy.gd")
const GATE = preload("res://scripts/ui/original_ui_required_gate.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_UI_REQUIRED_GATE_FAIL: ", label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var test_args := PackedStringArray(["--headless", "--script", "res://tests/x.gd"])
	check(LEGACY.validation_script_for(test_args, false), "an editor-binary res://tests/ script is a validation run")
	check(not LEGACY.validation_script_for(test_args, true), "an exported build is never a validation run, even with --script res://tests/")
	check(not LEGACY.validation_script_for(PackedStringArray(["--png-review"]), false), "an ordinary launch is not a validation run")
	check(not LEGACY.validation_script_for(PackedStringArray(["--script", "res://other.gd"]), false), "a script outside res://tests/ is not a validation run")
	check(not OS.has_feature("template") and LEGACY.validation_script(), "this run is the editor binary with a tests script")
	check(not GATE.play_allowed(false, false), "no original UI and no validation run: play is held")
	check(GATE.play_allowed(true, false), "a bound original UI plays")
	check(GATE.play_allowed(false, true), "only a validation run continues without the original UI")
	var hud_source: String = FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(hud_source.contains("_bind_selected_original_main_ui_once()\n\t_require_original_ui_or_validation()"), "every HUD bind ends with the original UI requirement")
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000
	check(QA.enter_game(world), "actual Main entry")
	for i: int in 4: await process_frame
	var hud: Node = world.hud
	var ui_bound: bool = is_instance_valid(hud.original_main_ui_controller)
	check(ui_bound or not is_instance_valid(hud.original_ui_required_gate), "the validation run is not held by the notice")
	hud.show_original_ui_required("원작 메인 화면(UI) 추가 리소스가 설치·선택되지 않음")
	var gate: Control = hud.original_ui_required_gate
	check(is_instance_valid(gate) and gate.get_parent() == hud.get_node("Root") and gate.get_index() == hud.get_node("Root").get_child_count() - 1, "the notice covers the whole HUD")
	check(is_instance_valid(gate) and gate.mouse_filter == Control.MOUSE_FILTER_STOP and gate.process_mode == Node.PROCESS_MODE_ALWAYS, "the notice takes every touch and stays responsive")
	check(is_instance_valid(gate) and gate.find_child("Title", true, false) is Label and (gate.find_child("Title", true, false) as Label).text == GATE.TITLE and gate.retry_button.text == GATE.RETRY, "원본 UI 팩이 필요합니다 — 다시 받기")
	check(world.process_mode == Node.PROCESS_MODE_DISABLED, "the world is held: no play behind the notice")
	world.process_mode = Node.PROCESS_MODE_INHERIT
	world.queue_free()
	for i: int in 2: await process_frame
	print("ORIGINAL_UI_REQUIRED_GATE_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
