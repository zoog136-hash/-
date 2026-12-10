extends SceneTree
## 우편 (사용자 결정 2026-12-10): the original PostScene / Post_All (ui51) over
## the offline 우편함. Attendance and pass rewards are mailed, then received.
## Without the pinned 523 archive and the ui51 pack: the mailbox rules only.
## With them, on actual Main (the private common ZIP copied to the isolated
## profile like unconfirmed523_main_test):
##  - an attendance claim posts one mail and grants nothing yet,
##  - the menu's 우편 tile (original cell 4,3) opens Post_All on the 우편 tab
##    with that mail (title, From 출석) and 남은 우편 1개,
##  - 받기 applies the reward (Ain blessing) once and empties the box; the
##    notice shows and 모두 받기 is disabled; the save keeps the empty box.
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE = preload("res://scripts/unconfirmed523/source523.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const WINDOW = preload("res://scripts/ui/original_ui/source_main_post_window.gd")
const NOW: int = 1793800800 # 2026-11-04 14:00 UTC (as unconfirmed523_main_test).
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("POST_MAILBOX523_FAIL: ", label)
	return condition

func _initialize() -> void: call_deferred("run")

func frames(count: int = 3) -> void:
	for frame: int in count: await process_frame

func rules() -> void:
	var domain: Object = load("res://scripts/unconfirmed523/events_domain.gd").new()
	var state: Dictionary = domain.initial_state()
	check(domain.validate_state(state).is_empty() and domain.mailbox(state).is_empty(), "a new state has an empty, valid mailbox")
	var mailed: Dictionary = state.duplicate(true)
	domain._post(mailed, "attendance", "출석 1일차 보상", [{"kind":"blessing","id":0,"amount":1000}], {"now":NOW})
	check(domain.validate_state(mailed).is_empty() and domain.mailbox(mailed).size() == 1 and str(domain.mailbox(mailed)[0].id) == "attendance:1", "posting adds one numbered mail")
	var got: Dictionary = domain.propose({"action":"mail_claim","mail_id":"attendance:1"}, {"now":NOW}, mailed)
	check(got.ok and got.rewards == [{"kind":"blessing","id":0,"amount":1000}] and domain.mailbox(got.state).is_empty(), "receiving returns the rewards and removes the mail")
	check(not domain.propose({"action":"mail_claim_all"}, {"now":NOW}, got.state).ok, "모두 받기 on an empty box is refused")
	var forged: Dictionary = mailed.duplicate(true)
	forged.mailbox[0].source = "shop"
	check(not domain.validate_state(forged).is_empty(), "a mail from an unknown source is corrupt")
	var ahead: Dictionary = mailed.duplicate(true)
	ahead.mail_seq = 0
	check(not domain.validate_state(ahead).is_empty(), "a mail numbered past the counter is corrupt")

func source_zip() -> String:
	var zip: String = OS.get_environment("TWILIGHT_523_SOURCE_ZIP")
	if zip.is_empty():
		for arg: String in OS.get_cmdline_user_args():
			if arg.begins_with("--source523-pack="): zip = arg.trim_prefix("--source523-pack=").path_join("tables/source.zip")
	return zip if FileAccess.get_sha256(zip) == SOURCE.SOURCE_SHA256 else ""

func runtime(zip: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SOURCE.SOURCE_PATH).get_base_dir())
	if not check(DirAccess.copy_absolute(zip, ProjectSettings.globalize_path(SOURCE.SOURCE_PATH)) == OK, "private common ZIP copied to the isolated profile"): return
	root.size = Vector2i(2048, 919)
	var world: Node = load("res://Main.tscn").instantiate()
	world.unconfirmed523.test_now = NOW
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	if not check(QA.enter_game(world), "actual Main new character (기사)"): return
	await frames(10)
	var rt: Object = world.unconfirmed523
	var hud: Node = world.hud
	if not check(hud.original_main_ui_controller != null and hud.original_main_ui_controller.feature_window_available("post"), "the original 우편 window is available (ui51)"):
		world.queue_free(); await frames(); return
	var bless_before: int = int(world.ain_service.blessing)
	var claimed: Dictionary = rt.execute("events", {"action":"attendance_claim","version_id":8,"index":1})
	var box: Array = rt.domains.events.mailbox(rt.state.domains.events)
	evidence["claim"] = [claimed.get("ok", false), str(claimed.get("error", "")), box.size()]
	check(claimed.get("ok", false) and box.size() == 1 and int(world.ain_service.blessing) == bless_before, "attendance posts its reward to the mailbox, nothing granted yet: " + str(evidence.claim))
	# The menu's 우편 tile (original cell 4,3).
	hud.toggle_menu(); await frames(5)
	var tile: Button = hud.menu_page.find_child("MenuTile_post", true, false) as Button
	if check(tile != null and tile.is_visible_in_tree(), "the original menu has the 우편 tile"):
		tile.pressed.emit(); await frames(6)
	var window: RefCounted = hud.original_main_ui_controller.feature_window("post")
	if not check(window != null and window.is_open(), "the 우편 tile opens the original Post_All"):
		world.queue_free(); await frames(); return
	var title: String = "%s · %s" % [str(box[0].label), window.reward_text(box[0].rewards)] if not box.is_empty() else ""
	evidence["title"] = title
	check(window.last_result.get("filled", {}).get("mails", -1) == 1 and title.contains("출석 1일차") and title.contains("아인하사드의 축복"), "the 우편 tab lists the mail with what it holds: " + title)
	var received: Dictionary = window._receive(str(box[0].id) if not box.is_empty() else "")
	await frames(4)
	evidence["received"] = [received.get("ok", false), int(world.ain_service.blessing) - bless_before]
	check(received.get("ok", false) and int(world.ain_service.blessing) > bless_before and rt.domains.events.mailbox(rt.state.domains.events).is_empty(), "받기 applies the reward once and empties the box: " + str(evidence.received))
	check(window.is_open() and window.last_result.get("filled", {}).get("mails", -1) == 0 and not window._receive_all().get("ok", true), "the window shows the empty box and 모두 받기 has nothing to receive")
	var saved: String = FileAccess.get_file_as_string(world.save_path())
	check(saved.contains("\"mail_seq\"") and not saved.contains("\"attendance:1\""), "the save keeps the received (empty) mailbox")
	window.close()
	world.queue_free()
	await frames(4)

func run() -> void:
	rules()
	var zip: String = source_zip()
	var installed: bool = not zip.is_empty() and not ROWS.not_installed()
	if installed: await runtime(zip)
	print("POST_MAILBOX523_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, installed, "attendance mail received in the original Post_All on actual Main")))
	quit(0 if failures.is_empty() else 1)
