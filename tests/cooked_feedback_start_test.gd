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

## The real delivery node with a scripted transport: each send answers with
## the next scripted [result, code, headers]. No network, no original bytes.
class ScriptedTransport extends "res://scripts/boot/cooked_feedback_supplement.gd":
	var answers: Array = []
	var sent: Array = []
	func _send(url: String, headers: PackedStringArray) -> Error:
		sent.append([url, headers])
		var answer: Array = answers.pop_front() if not answers.is_empty() else [HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray()]
		_request.request_completed.emit.call_deferred(answer[0], answer[1], answer[2], PackedByteArray())
		return OK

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

	# The phone's download path (2026-12-07: "크리티컬 이펙트 여전히 안나옴"):
	# GitHub's release page redirects into objects.githubusercontent.com. The
	# delivery refused that host, so every attempt ended download_failed and
	# the sidecar holding the critical effects never installed. It now follows
	# Twm's own asset in either CDN namespace and, when the release page fails,
	# fetches the same pinned asset through the REST endpoint.
	var DELIVERY: GDScript = load("res://scripts/boot/cooked_feedback_supplement.gd")
	var objects: String = "https://objects.githubusercontent.com/github-production-release-asset-2e65be/1457780358/06595f66-3b9d-43b0-87cf-9687d3649229?X-Amz-Expires=1800&X-Amz-Signature=t"
	var assets: String = DELIVERY.RELEASE_ASSET_PREFIX + "06595f66-3b9d-43b0-87cf-9687d3649229?sp=r&sig=t"
	check(DELIVERY._release_redirect(PackedStringArray(["Location: " + objects])) == objects,"the release page's objects.* redirect to Twm's asset is accepted")
	check(DELIVERY._release_redirect(PackedStringArray(["Location: " + objects.replace("1457780358","1")])).is_empty(),"another repository's objects.* asset is refused")
	var transport := ScriptedTransport.new()
	transport._release_url = DELIVERY.RELEASE_URL
	transport._folder = ProjectSettings.globalize_path("user://cooked_feedback_start_test/sidecar")
	var redirect: int = HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED
	transport.answers = [[redirect,302,PackedStringArray(["Location: " + objects])],
		[HTTPRequest.RESULT_SUCCESS,401,PackedStringArray()],
		[redirect,302,PackedStringArray(["Location: " + assets])],
		[HTTPRequest.RESULT_SUCCESS,404,PackedStringArray()]]
	root.add_child(transport)
	# The delivery frees itself when it finishes; keep the log it fills.
	var sent: Array = transport.sent
	transport._request_archive()
	var outcome: Array = [""]
	transport.finished.connect(func(result: String) -> void: outcome[0] = result)
	var until: int = Time.get_ticks_msec() + 3000
	while outcome[0].is_empty() and Time.get_ticks_msec() < until: await process_frame
	var urls: Array = sent.map(func(row: Array) -> String: return row[0])
	check(urls == [DELIVERY.RELEASE_URL,objects,DELIVERY.RELEASE_API_URL,assets],"release page, its objects.* redirect, then the REST asset endpoint and its redirect are tried: %s" % str(urls).left(400))
	check(sent.size() >= 3 and Array(sent[2][1]).has("Accept: application/octet-stream"),"the REST asset endpoint is asked for the file itself")
	check(outcome[0] == "download_failed","every source failing still reports download_failed: " + str(outcome[0]))
	paused = false
	print("COOKED_FEEDBACK_START_RESULT ", JSON.stringify({"result":"PASS" if failures.is_empty() else "FAIL","checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
