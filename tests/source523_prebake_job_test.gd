extends SceneTree
## Authored metadata fixture only, no original art or redistribution proof.
const JOB = preload("res://scripts/boot/source523_prebake_job.gd")
const PREBAKE = preload("res://scripts/boot/source523_prebake.gd")
const UI_PACK = preload("res://scripts/ui/original_ui/source_pack.gd")
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var job = JOB.new()
	check(job.poll().state == "idle" and job.result().is_empty(), "new worker is idle without completed work")
	check(job.start({}) == ERR_INVALID_PARAMETER and job.poll().state == "idle", "invalid work cannot start or count as complete")
	var base: String = "user://prebake_job_fixture"
	DirAccess.make_dir_recursive_absolute(base.path_join("originals/UI"))
	var member: String = "UI/Synthetic.csb"
	var raw: PackedByteArray = "metadata fixture only".to_utf8_buffer()
	var member_file := FileAccess.open(base.path_join("originals").path_join(member), FileAccess.WRITE)
	member_file.store_buffer(raw)
	member_file.close()
	var pin: String = "metadata fixture only".sha256_text()
	var value: Dictionary = {"schema":"twilight-original-ui-v1", "files":{member:{"sha256":pin,"bytes":raw.size()}},
		"scenes":{member:{"_source_sha256":pin,"_decode_blockers":[]}}, "atlases":{}, "blockers":[]}
	var manifest := FileAccess.open(base.path_join("original_ui.json"), FileAccess.WRITE)
	manifest.store_string(JSON.stringify(value))
	manifest.close()
	var sha: String = FileAccess.get_sha256(base.path_join("original_ui.json"))
	var name: String = UI_PACK.bake_name_for(sha)
	BAKE.clear(name)
	var step: Dictionary = {"id":"ui", "label":"fixture", "root":base, "sha":sha}
	check(not UI_PACK.baked(sha), "cold fixture has no committed bake")
	check(job.start(step) == OK, "valid metadata verification starts on worker")
	check(job.start(step) == ERR_BUSY, "active/unjoined thread cannot be replaced")
	# Mutating caller data after launch cannot change worker identity or pin.
	step.sha = "0".repeat(64)
	var waited: int = 0
	while not job.completed() and waited < 300:
		waited += 1
		await process_frame
	var result: Dictionary = job.finish()
	check(result.get("ok", false) and result.get("baked", false), "cold worker verifies and commits complete metadata")
	check(job.poll().state == "complete" and job.completed(), "poll only reports complete after joined result")
	check(result.get("id") == "ui" and result.get("ms", -1) >= 0, "worker reports actual verification identity and elapsed measurement")
	check(UI_PACK.baked(sha), "complete worker cache is available to later readers")
	OS.set_environment("TWILIGHT_SOURCE_UI", base)
	OS.set_environment("TWILIGHT_SOURCE_UI_SHA256", sha)
	var pending: Array[Dictionary] = PREBAKE.pending()
	check(not pending.any(func(entry: Dictionary) -> bool: return entry.id == "ui"), "warm boot skips the exact completed pin")
	check(job.start(step) == OK, "failed pin verification can launch after prior join")
	var failed: Dictionary = job.finish()
	check(not failed.get("ok", true) and not failed.get("baked", true), "wrong manifest pin never succeeds or accepts old cache")
	step.sha = sha
	check(job.start(step) == OK and job.finish().get("ok", false), "retry of correct pin succeeds after failure")
	# Storage failure must not be mislabeled as a persisted bake.
	BAKE.clear(name)
	BAKE.fault = name + "|create"
	check(job.start(step) == OK, "storage-failure fixture starts")
	var storage: Dictionary = job.finish()
	check(storage.get("ok", false) and not storage.get("baked", true), "verification success and storage failure remain distinct")
	check(not UI_PACK.baked(sha), "no failed or partial cache is accepted")
	BAKE.fault = ""
	check(job.start(step) == OK and job.finish().get("baked", false), "storage retry commits and verifies the fixture bake")
	BAKE.clear(name)
	# Releasing an active owner must join rather than destroying a live Thread.
	var closing = JOB.new()
	check(closing.start(step) == OK, "shutdown fixture starts")
	closing = null
	check(UI_PACK.baked(sha), "owner shutdown joins an atomic verification before returning")
	BAKE.clear(name)
	OS.set_environment("TWILIGHT_SOURCE_UI", "")
	OS.set_environment("TWILIGHT_SOURCE_UI_SHA256", "")
	_check_bank_handoff()
	print("SOURCE523_PREBAKE_JOB_RESULT " + JSON.stringify({"checks":checks,"failures":failures,"fixture":"synthetic_metadata_only"}))
	quit(0 if failures.is_empty() else 1)

func _write_text(path: String, contents: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(contents)
	file.close()

func _check_bank_handoff() -> void:
	var path := "user://prebake_job_fixture/bank.json"
	var original := JSON.stringify({"actors":{"sprite:1":{"3":{"source":"idle"}}},"members":{"one":{"bytes":17}}})
	_write_text(path, original)
	var sha := FileAccess.get_sha256(path)
	var bank = PREBAKE.SOURCE_BANK.BANK
	var index = PREBAKE.BANK_INDEX
	var settings: String = PREBAKE.SOURCE_BANK.SETTINGS
	var had_settings := FileAccess.file_exists(settings)
	var previous := FileAccess.get_file_as_string(settings) if had_settings else ""
	var selected := {"schema":1,"source_snapshot":"patch523","enabled":true,"manifest_path":path,"manifest_sha256":sha,"tables_zip":"unused"}
	_write_text(settings, JSON.stringify(selected))
	var steps := PREBAKE.pending().filter(func(task: Dictionary) -> bool: return task.id == "sp2_manifest")
	check(steps.size() == 1, "the active bank adds a single metadata preparation task")
	if not steps.is_empty():
		var step: Dictionary = steps[0]
		var job = JOB.new()
		check(job.start(step) == OK, "actor registry starts in the existing worker")
		var result: Dictionary = job.finish()
		check(result.get("ok", false) and result.get("baked", false), "worker verifies and bakes both actor registries")
		check(not index.ready(path, sha, bank.MAX_MANIFEST_JSON), "join leaves the live reader untouched until adoption")
		selected.manifest_path = path + ".other"
		_write_text(settings, JSON.stringify(selected))
		check(not PREBAKE.publish_bank(result), "a changed active selection cannot adopt the result")
		selected.manifest_path = path
		_write_text(settings, JSON.stringify(selected))
		_write_text(path, original + "\n")
		check(not PREBAKE.publish_bank(result), "a replaced source cannot adopt a verified reader for the old bytes")
		check(job.start(step) == OK and not job.finish().get("ok", true), "source SHA is checked even with matching bakes on disk")
		_write_text(path, original)
		_write_text(BAKE.data_path("sp2_manifest_members"), "damaged cache")
		check(job.start(step) == OK, "replaced cache can be verified again")
		result = job.finish()
		check(result.get("baked", false) and PREBAKE.publish_bank(result), "corrupt records are rebuilt and adopted before game entry")
		var opened: Dictionary = index.open(path, sha, bank.MAX_MANIFEST_JSON, true)
		check(opened.get("ok", false) and is_same(opened.index, result.index), "member consumers reuse the exact opened reader")
		check(bank.declared_action(path, sha, 1, 3) == 1 and bank.declared_action(path, sha, 1, 4) == 0,
			"ordinary actor discovery preserves declared and absent actions")
		check(opened.index.lookup("members", "one") == {"bytes":17.0}, "the prepared reader returns the exact member metadata")
		check(not PREBAKE.pending().any(func(task: Dictionary) -> bool: return task.id == "sp2_manifest"), "the same process skips repeated loader entry")
	if had_settings: _write_text(settings, previous)
	else: DirAccess.remove_absolute(settings)
	for name: String in ["sp2_manifest_top", "sp2_manifest_members", "sp2_manifest_actors"]: BAKE.clear(name)
