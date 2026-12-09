extends SceneTree
## 텔레포트 안내인 on the actual Main (#1399 follow-up, 2026-12-08): the
## TWILIGHT 지역 이동 window (renewal_teleport.gd) still loaded when the
## original 523 teleport window was not handled, and it referred to the
## removed teleport_policy, so the open failed with a script error. Travel is
## the original window only: with it the original tab is handled; without it
## nothing opens, no adena is charged, the map is unchanged and the player is
## told the original screen is unavailable.
const QA := preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("NPC_TELEPORT_ORIGINAL_ONLY_FAIL: ", label)
	return ok

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	check(not FileAccess.file_exists("res://scripts/ui/renewal_teleport.gd"), "the TWILIGHT 지역 이동 window script is gone")
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000
	check(QA.enter_game(world), "actual Main entry")
	for i: int in 6: await process_frame
	var hud: Node = world.hud
	var gold: int = int(world.gold)
	var map_before: String = str(world.active_map_id)
	hud.message_label.text = ""
	hud.open_npc_teleport()
	for i: int in 4: await process_frame
	var status: Dictionary = hud.original_main_ui_status.get("teleport_window", {})
	var original: bool = bool(status.get("handled", false))
	check(hud.workspace.find_child("NpcTeleportDestinations", true, false) == null, "no TWILIGHT destination list is mounted")
	check(int(world.gold) == gold and str(world.active_map_id) == map_before, "opening charges nothing and keeps the map")
	if original:
		check(not hud.workspace.visible, "the original teleport tab is handled (TWILIGHT workspace hidden)")
	else:
		check(not hud.workspace.visible, "without the original window no workspace stays open")
		check(str(hud.message_label.text).contains("원본 지역 이동 화면을 열 수 없습니다"), "the player is told the original window is unavailable: " + str(hud.message_label.text))
		print("VALIDATION_SCOPE original teleport window not available here: refusal path checked; the original tab needs the 523 UI pack")
	world.queue_free()
	for i: int in 2: await process_frame
	print("NPC_TELEPORT_ORIGINAL_ONLY_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "original_window":original}))
	quit(0 if failures.is_empty() else 1)
