extends SceneTree
## When the connected pack asks for the optional r6 combat feedback sidecar
## (every weapon's original critical effect except Axe/DoubleSword/Claw on the
## cooked-only Android path). No network and no original files: the delivery
## node is a scripted stand-in for cooked_feedback_supplement.gd.
const PACK = preload("res://scripts/boot/source523_pack.gd")

var checks: int = 0
var failures: Array[String] = []

class FakeDelivery extends Node:
	signal finished(result: String)
	var host: Node
	func begin(_base: String, _bank_sha: String) -> bool:
		host.begun += 1
		if host.results.is_empty(): return false
		var result: String = host.results.pop_front()
		_finish.call_deferred(result)
		return true
	func _finish(result: String) -> void:
		finished.emit(result)
		queue_free()

class TestPack extends "res://scripts/boot/source523_pack.gd":
	var begun: int = 0
	var results: Array = []
	func cooked_feedback_eligible_host() -> bool: return true
	func _new_cooked_feedback() -> Node:
		var delivery := FakeDelivery.new()
		delivery.host = self
		return delivery

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("COOKED_FEEDBACK_START_FAIL: " + label)

func _initialize() -> void: _run.call_deferred()

func settle(pack: TestPack) -> void:
	for frame: int in range(4): await process_frame
	var deadline: int = Time.get_ticks_msec() + 3000
	while pack.cooked_feedback_result == "running" and Time.get_ticks_msec() < deadline: await process_frame

func make_pack(results: Array) -> TestPack:
	var pack := TestPack.new()
	pack.needed = false
	pack.addon_needed = false
	pack.configured = false
	root.add_child(pack)
	pack.configured = true
	pack.results = results
	pack.cooked_feedback_retry_seconds = 0.05
	return pack

func _run() -> void:
	# A startup download that ran out of budget (long loading frame) is tried
	# again in the same run, and an installed sidecar is not requested again.
	var pack: TestPack = make_pack(["download_failed","installed"])
	pack._start_cooked_feedback()
	check(pack.cooked_feedback_result == "running","the first attempt is running")
	await settle(pack)
	var waited: int = Time.get_ticks_msec() + 3000
	while pack.begun < 2 and Time.get_ticks_msec() < waited: await process_frame
	await settle(pack)
	check(pack.begun == 2 and pack.cooked_feedback_result == "installed","a failed startup download is retried and installs: %d %s" % [pack.begun,pack.cooked_feedback_result])
	pack._start_cooked_feedback()
	await settle(pack)
	check(pack.begun == 2,"an installed sidecar is not downloaded again")
	check(PACK.cooked_feedback_status_line(pack.cooked_feedback_result).contains("설치됨"),"settings show the installed sidecar")
	check(pack.status_lines().has(PACK.cooked_feedback_status_line("installed")),"the pack status lists the sidecar state")
	pack.queue_free()

	# Retries are bounded.
	pack = make_pack(["download_failed","download_failed","download_failed","installed"])
	pack._start_cooked_feedback()
	var bounded: int = Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < bounded and pack.begun < PACK.COOKED_FEEDBACK_ATTEMPTS: await process_frame
	await settle(pack)
	for frame: int in range(20): await process_frame
	check(pack.begun == PACK.COOKED_FEEDBACK_ATTEMPTS and pack.cooked_feedback_result == "download_failed","attempts stop at the bound: %d" % pack.begun)
	check(PACK.cooked_feedback_status_line(pack.cooked_feedback_result).contains("download_failed"),"settings name the failed sidecar result")
	pack.queue_free()

	# An ineligible profile (no r6 receipt) is not retried.
	pack = make_pack([])
	pack._start_cooked_feedback()
	await settle(pack)
	check(pack.begun == 1 and pack.cooked_feedback_result == "ineligible","an ineligible profile reports once")
	pack.queue_free()

	# "나중에" on the add-on prompt starts the game with the pack connected;
	# the sidecar still starts.
	pack = make_pack(["verified_existing"])
	pack._layer = CanvasLayer.new()
	root.add_child(pack._layer)
	pack._close_installer()
	await settle(pack)
	check(pack.begun == 1 and pack.cooked_feedback_result == "verified_existing","closing the add-on prompt starts the sidecar")
	pack.queue_free()
	paused = false
	print("COOKED_FEEDBACK_START_RESULT ", JSON.stringify({"result":"PASS" if failures.is_empty() else "FAIL","checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
