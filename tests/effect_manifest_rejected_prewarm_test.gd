extends SceneTree
## A bank manifest the effect selection read and rejected (the installed 523
## bank has no source_action_domains) is not prepared again on the next map
## entry. Each Land entry called current523_source_effect_selection.prewarm();
## the worker re-parsed the ~45 MB manifest, _bank() answered from its
## rejection record without taking the copy, and the unused parsed copy was
## freed on the main thread when the loader's ready pool evicted it
## (PC 440-590 ms in a later frame, often the first frame after arrival).
## Always: a rejected file stays known as rejected while unchanged and is
## known again as new once it changes; prewarm() checks it before requesting.
## With --source523-pack=<root> (actual Main): two map entries' prewarms leave
## no manifest job in flight or ready once the installed manifest is rejected.
##   godot --headless --path <repo> --script res://tests/effect_manifest_rejected_prewarm_test.gd [-- --source523-pack=<root>]
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const LOADER = preload("res://scripts/resources/sp2_background_loader.gd")
const SOURCE = preload("res://scripts/resources/current523_source_bank.gd")
const BANK = preload("res://scripts/resources/reference_sp2_bank.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("EFFECT_MANIFEST_REJECTED_PREWARM_FAIL: " + label)

func _initialize() -> void: _run.call_deferred()

func _write(path: String, text: String) -> String:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	return FileAccess.get_sha256(path)

func _run() -> void:
	# A manifest without source_action_domains is rejected and remembered.
	var path: String = "user://effect_manifest_rejected_prewarm_test.json"
	var text: String = JSON.stringify({"kind":"current523_reference_sp2_action_bank","source_snapshot":"patch523","actors":{}})
	var sha: String = _write(path, text)
	var saved: Array = [EFFECT._rejected_key, EFFECT._rejected]
	EFFECT._rejected_key = ""
	check(not EFFECT.known_rejected(path, sha), "an unread manifest is not known as rejected")
	var first: Dictionary = EFFECT._bank({"manifest_path":path, "manifest_sha256":sha})
	check(not first.get("ok", true) and first.get("reason") == "current523_effect_original_action_domain_required", "the manifest without action domains is rejected: " + str(first.get("reason")))
	check(EFFECT.known_rejected(path, sha), "the rejected unchanged manifest is known as rejected")
	check(EFFECT._bank({"manifest_path":path, "manifest_sha256":sha}) == first, "the next request answers with the same rejection")
	# The independent actor reader may have opened this file before any effect.
	check(not EFFECT._indexed_without_domains(path, sha), "a cold probe never opens a bank")
	check(BANK.BANK_INDEX.open(path, sha, BANK.MAX_MANIFEST_JSON, true).ok, "open the same verified actor bank")
	check(EFFECT._indexed_without_domains(path, sha), "the verified header can reject a missing domain")
	EFFECT._rejected_key = ""
	check(EFFECT._bank({"manifest_path":path, "manifest_sha256":sha}) == first, "shared and cold reads agree")
	check(not EFFECT._indexed_without_domains(path + ".absent", sha), "same SHA on another path is not enough")
	# A changed file is a new manifest again.
	var changed_sha: String = _write(path, text + " ")
	check(not EFFECT.known_rejected(path, changed_sha), "a changed manifest is read again")
	check(not EFFECT.known_rejected(path + ".absent", sha), "a missing file is not known as rejected")
	check(not EFFECT._indexed_without_domains(path, sha), "changing the length invalidates the actor header")
	check(EFFECT._bank({"manifest_path":path, "manifest_sha256":sha}).reason == "current523_effect_bank_pin_changed", "the old pin still fails")
	var complete := JSON.stringify({"kind":"current523_reference_sp2_action_bank","source_snapshot":"patch523",
		"actors":{},"members":{},"source_action_domains":{},"source_dummy_exclusion_policy":BANK.SOURCE_DUMMY_EXCLUSION_POLICY,"excluded_source_actors":{}})
	var full_sha := _write(path, complete)
	check(BANK.BANK_INDEX.open(path, full_sha, BANK.MAX_MANIFEST_JSON, true).ok, "actor index with domains")
	check(not EFFECT._indexed_without_domains(path, full_sha), "a complete domain must not be rejected")
	check(EFFECT._bank({"manifest_path":path, "manifest_sha256":full_sha}).ok, "the original full reader still admits it")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	EFFECT._rejected_key = saved[0]
	EFFECT._rejected = saved[1]
	var script_text: String = FileAccess.get_file_as_string("res://scripts/resources/current523_source_effect_selection.gd")
	var prewarm_at: int = script_text.find("static func prewarm(")
	var request_at: int = script_text.find("return LOADER.request_json(", prewarm_at)
	var guard_at: int = script_text.find("if known_rejected(path, expected): return false", prewarm_at)
	check(prewarm_at >= 0 and guard_at > prewarm_at and guard_at < request_at, "prewarm() checks the rejection before requesting the manifest")
	await _main_entries()
	print("EFFECT_MANIFEST_REJECTED_PREWARM_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, not str(evidence.get("runtime","")).ends_with("skipped"), "installed effect manifest map entries")))
	quit(0 if failures.is_empty() else 1)

## Installed pack: after the first rejection, further prewarms start nothing.
func _main_entries() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for frame: int in 30: await process_frame
	QA.enter_game(world)
	await QA.wait_for_aden_source(self, world)
	var configured: Dictionary = SOURCE.options({})
	if not LOADER.enabled or not configured.get("ok", false) or not world.current523_aden_source_active():
		evidence["runtime"] = "original bank not installed: map entries skipped"
		world.queue_free(); await process_frame; return
	var path: String = str(configured.options.manifest_path)
	var expected: String = str(configured.options.manifest_sha256)
	var key: String = LOADER.json_key(path, expected)
	# The first read (from boot or this prewarm) finishes and is judged.
	EFFECT.prewarm()
	var deadline: int = Time.get_ticks_msec() + 120000
	while LOADER.in_flight(key) and Time.get_ticks_msec() < deadline:
		LOADER.poll()
		await process_frame
	LOADER.poll()
	var adopted: bool = not EFFECT._manifest.is_empty() and EFFECT._manifest_path == path
	var rejected: bool = EFFECT.known_rejected(path, expected)
	evidence["runtime"] = {"adopted": adopted, "rejected": rejected}
	if not rejected:
		check(adopted, "the installed manifest is either adopted or known as rejected")
		world.queue_free(); await process_frame; return
	var requested: int = LOADER.requested
	for entry: int in 2:
		check(not EFFECT.prewarm(), "map entry %d: a rejected manifest is not prewarmed again" % entry)
		check(not LOADER.in_flight(key) and LOADER.state(key) == "none", "map entry %d: no manifest job runs or waits in the ready pool" % entry)
	check(LOADER.requested == requested, "no loader job was started for the rejected manifest")
	world.queue_free()
	await process_frame
