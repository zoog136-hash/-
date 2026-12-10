extends SceneTree
## The connected pack checks the r6 combat feedback files the game pack
## installed (every weapon's original critical effect except Axe/DoubleSword/
## Claw on the cooked-only Android path). Nothing is downloaded: no HTTP node
## is ever created and the check runs once per start. No original files.
const PACK = preload("res://scripts/boot/source523_pack.gd")
const DELIVERY = preload("res://scripts/boot/cooked_feedback_supplement.gd")
const BASE := "user://cooked_feedback_start_test"

var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("COOKED_FEEDBACK_START_FAIL: " + label)

func _initialize() -> void: _run.call_deferred()

func make_pack() -> Node:
	var pack: Node = PACK.new()
	pack.needed = false
	pack.addon_needed = false
	pack.configured = false
	pack.root = BASE
	root.add_child(pack)
	pack.configured = true
	return pack

func http_nodes(node: Node) -> int:
	var count: int = 0
	for child: Node in node.get_children():
		if child is HTTPRequest: count += 1
		count += http_nodes(child)
	return count

func _run() -> void:
	var pack: Node = make_pack()
	pack._start_cooked_feedback()
	check(pack.cooked_feedback_result == "ineligible", "no installed r6 cooked pack is ineligible: " + pack.cooked_feedback_result)
	pack.cooked_feedback_result = ""
	pack._configured_bank_sha = "other"
	pack._start_cooked_feedback()
	check(pack.cooked_feedback_result == "ineligible", "another bank is ineligible")
	pack.cooked_feedback_result = "missing"
	pack._start_cooked_feedback()
	check(pack.cooked_feedback_result == "missing", "the check runs once per start")
	check(http_nodes(root) == 0, "no download request is ever made")
	for method: Dictionary in (DELIVERY as Script).get_script_method_list():
		check(not str(method.name).contains("request") and not str(method.name).contains("download"), "the feedback check has no download path: " + str(method.name))
	check(not DELIVERY.installed(BASE), "an empty profile has no feedback files")
	check(DELIVERY.folder(BASE) == BASE.path_join("cooked-feedback").path_join(DELIVERY.ARCHIVE_SHA), "files live where the game pack puts them")
	check(PACK.cooked_feedback_status_line("verified_existing").contains("설치됨"), "settings show installed files")
	check(PACK.cooked_feedback_status_line("missing").contains("게임 팩"), "settings name the game pack for missing files")
	check(PACK.cooked_feedback_status_line("ineligible").contains("r6"), "settings name the r6 requirement")
	# "나중에" on the add-on prompt starts the game: no download starts either.
	pack._layer = CanvasLayer.new()
	root.add_child(pack._layer)
	pack._close_installer()
	for frame: int in range(4): await process_frame
	check(http_nodes(root) == 0, "closing the add-on prompt starts no download")
	pack.queue_free()
	paused = false
	print("COOKED_FEEDBACK_START_RESULT ", JSON.stringify({"result":"PASS" if failures.is_empty() else "FAIL","checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
