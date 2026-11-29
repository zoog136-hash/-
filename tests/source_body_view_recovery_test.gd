extends SceneTree
## A live source-only actor whose original body view is missing (admission-time
## configuration failed) or hid itself after a frame failure retries the same
## admitted inputs with backoff, records why, and stops after its last attempt
## (2026-11-29 phone: 질풍의 거대 드레이크 with name/HP bar but no body).
## No private pack: the inputs here cannot select, so every attempt fails.
const MONSTER = preload("res://scripts/monster.gd")
const VIEW = preload("res://scripts/monsters/current523_source_bank_view.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SOURCE_BODY_VIEW_RECOVERY_FAIL: ", label)

func _initialize() -> void:
	var monster = MONSTER.new()
	check(not monster.source_view_missing(), "an actor without source-only admission inputs never retries")
	monster._source_view_inputs = [{"name":"probe"}, {"ok":true, "applied":false, "record":{}}]
	check(monster.source_view_missing(), "a source-only actor without a view is missing its body")
	# Backoff: nothing before the first delay, then one attempt per delay.
	monster._tick_source_view_recovery(0.5)
	check(monster._source_view_retry_attempts == 0, "no attempt before the first delay")
	monster._tick_source_view_recovery(0.6)
	check(monster._source_view_retry_attempts == 1, "the first attempt after 1 s")
	var recovery: Dictionary = monster.get_meta("current523_source_view_recovery", {})
	check(recovery.get("state") == "failed" and recovery.get("attempts") == 1 and recovery.has("reason"), "a failed attempt records its state, count and reason")
	check(not is_instance_valid(monster.source_m_view), "a failed attempt installs no view and keeps no old media")
	monster._tick_source_view_recovery(1.9)
	check(monster._source_view_retry_attempts == 1, "the second attempt waits for its longer delay")
	monster._tick_source_view_recovery(0.2)
	check(monster._source_view_retry_attempts == 2, "the second attempt after 2 s")
	for i: int in 200: monster._tick_source_view_recovery(1.0)
	check(monster._source_view_retry_attempts == MONSTER.SOURCE_VIEW_RETRY_SECONDS.size(), "attempts stop after the last scheduled delay")
	# A 523 view that hid itself after a failed frame is missing too.
	var view = VIEW.new()
	monster.source_m_view = view
	monster.add_child(view)
	check(not monster.source_view_missing(), "a visible 523 view is not missing")
	view.hide()
	check(monster.source_view_missing(), "a 523 view hidden by a frame failure is missing")
	monster.dead = true
	check(not monster.source_view_missing(), "a dead actor never retries")
	# The physics step drives recovery only for on/near-screen actors.
	var source: String = FileAccess.get_file_as_string("res://scripts/monster.gd")
	check(source.contains("if drawn and source_view_missing(): _tick_source_view_recovery(delta)"), "recovery runs from the drawn branch of the physics step")
	check(source.contains("if _source_only_native_visuals: _source_view_inputs = [source_record, admission]"), "recovery reuses the admitted record and admission only")
	monster.free()
	print("SOURCE_BODY_VIEW_RECOVERY_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
