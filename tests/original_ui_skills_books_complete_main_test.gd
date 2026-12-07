extends SceneTree
## Real taps on original 523 skill / book controls that used to stay hidden
## (actual Main, the private 523 pack):
## - 스킬 카드 합성 (source_main_skill_card_window): Nd_Reward shows 실패 횟수 for
##   the compose grade (deck-41 merge failures recorded by the TJ feature, open
##   against all) and 보상 받기 answers: no record / no coupon says what it
##   needs; with a record the count follows it.
## Without the private pack only the scripts load.
const QA = preload("res://tests/qa_class_selection.gd")
const SKILL = preload("res://scripts/ui/original_ui/source_main_skill_card_window.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
var checks: int = 0
var failures: Array[String] = []
var w: Node
var hud: Node

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SKILLS_BOOKS_COMPLETE_FAIL ", label)
	return ok

func frames(n: int) -> void:
	for i: int in n: await process_frame

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 12; event.position = at; event.pressed = pressed
	root.push_input(event, true)

func tap_node(node: Node) -> bool:
	if not is_instance_valid(node) or not node.has_meta("source_button"): return false
	var area: Control = node.get_meta("source_button")._input_area
	if not is_instance_valid(area) or not area.is_visible_in_tree(): return false
	var at: Vector2 = area.get_global_transform_with_canvas() * (area.size * 0.5)
	touch(at, true); await process_frame
	touch(at, false); await frames(3)
	return true

func kit_node(window: RefCounted, suffix: String) -> Node:
	var located: Dictionary = window._locate(window._scene, window._out, suffix)
	return located.player.source_nodes.get(located.offset) if located.get("ok", false) else null

func kit_text(window: RefCounted, suffix: String) -> String:
	var node: Node = kit_node(window, suffix)
	return str(node.get_meta("source_text").original_options.text) if node != null and node.has_meta("source_text") else ""

func visible_node(node: Node) -> bool:
	return is_instance_valid(node) and node.is_visible_in_tree()

func message() -> String:
	return str(hud.message_label.text)

func run() -> void:
	check(SKILL != null, "scripts load")
	if not SOURCE.not_installed():
		w = load("res://Main.tscn").instantiate()
		root.add_child(w)
		current_scene = w
		w.save_timer = -100000.0
		hud = w.hud
		root.size = Vector2i(2048, 919)
		if check(QA.enter_game(w, "기사"), "actual Main entry"):
			await frames(8)
			w.set_process(false)
			w.player.set_physics_process(false)
			await skill_card_reward()
		w.queue_free()
		await frames(4)
	print("ORIGINAL_UI_SKILLS_BOOKS_COMPLETE_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)

func skill_window() -> RefCounted:
	return hud.original_main_ui_controller._feature_windows.get("skill_cards")

func skill_card_reward() -> void:
	hud.open_skill_cards()
	await frames(3)
	var window: RefCounted = skill_window()
	if not check(window != null and window.is_open(), "the original skill card window opens from the HUD"): return
	check(await tap_node(kit_node(window, "Nd_SkillCard_Tab/Btn_Compose_Off")), "합성 tab takes a real tap")
	await frames(2)
	window = skill_window()
	var c: String = SKILL.COMPOSE_INFO
	check(visible_node(kit_node(window, c + "Nd_Reward")), "실패 횟수 / 보상 받기 is drawn on the 합성 tab")
	check(kit_text(window, c + "Nd_Reward/Label_Title") == "실패 횟수", "the gauge is titled 실패 횟수")
	check(kit_text(window, c + "Nd_Reward/Label_Num") == "00" and kit_text(window, c + "Nd_Reward/Label_Num_1") == "00", "no recorded failure counts 00 / 00")
	check(await tap_node(kit_node(window, c + "Nd_Reward/Btn_Reward")) and message().contains("실패 기록이 없습니다"), "보상 받기 without a record says so: " + message())
	# A recorded deck-41 failure of the compose grade (TJ history type 31).
	var state: Dictionary = w.tj_coupons.core.state
	var before: Array = state.get("history", []).duplicate(true)
	state["history"] = before + [{"id": "test-skill-fail", "history_type": 31, "deck": 41, "grade": int(window.compose_grade), "time": 1}]
	window._stage()
	await frames(2)
	check(kit_text(window, c + "Nd_Reward/Label_Num") == "01" and kit_text(window, c + "Nd_Reward/Label_Num_1") == "01", "a recorded failure counts 01 / 01")
	check(await tap_node(kit_node(window, c + "Nd_Reward/Btn_Reward")) and message().contains("TJ의 쿠폰"), "보상 받기 without a coupon says what it needs: " + message())
	if window._set_fixed(true).get("ok", false):
		await frames(2)
		check(not visible_node(kit_node(window, c + "Nd_Reward")), "확정 합성 shows its own line instead of the gauge")
	state["history"] = before
	window.close()
