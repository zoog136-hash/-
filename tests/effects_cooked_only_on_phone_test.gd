extends SceneTree
## Android (no SP2 background loader) never builds a skill/hit effect from the
## raw bank during play: no ~45 MB manifest read/hash/parse at selection and no
## raw SP2 decode when the overlay is made. Other platforms keep the raw path.
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const MISSING := "user://effects_phone_rule_absent_manifest.json"
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		printerr(message)

func selected() -> Dictionary:
	return {"ok":true,"source_snapshot":"patch523","consumer":"spell_effect","source_reference":{},
		"manifest_path":MISSING,"manifest_sha256":"a".repeat(64),"sprite_id":4242,
		"role_actions":{"idle":0},"loop_policy":{"idle":false},"request_key":"test","host_policy":"test"}

func run() -> void:
	var previous: bool = EFFECT.raw_effects_in_play
	var options: Dictionary = {"manifest_path":MISSING,"manifest_sha256":"a".repeat(64)}
	check(not FileAccess.file_exists(MISSING), "fixture manifest must not exist")

	# Phone rule: selection stops before opening the bank manifest.
	EFFECT.raw_effects_in_play = false
	var phone_action: Dictionary = EFFECT._action(options, 4242)
	check(not phone_action.ok and str(phone_action.reason) == EFFECT.COOKED_REQUIRED, "android selection must require the cooked pack: %s" % str(phone_action))
	var phone_preview: Node2D = PREVIEW.new()
	root.add_child(phone_preview)
	var phone_overlay: Variant = phone_preview._make_selected_current_source_effect(selected(), 0)
	check(phone_overlay == null, "android effect overlay must not be built without cooked frames")
	check(str(phone_preview.source_effect_status.get("reason", "")).contains("cooked"), "android overlay refusal names the cooked pack: %s" % str(phone_preview.source_effect_status))

	# Other platforms: the raw path is still taken (here it fails on the
	# missing manifest, which proves the bank was consulted).
	EFFECT.raw_effects_in_play = true
	var pc_action: Dictionary = EFFECT._action(options, 4242)
	check(not pc_action.ok and str(pc_action.reason) == "current523_effect_bank_missing_or_oversized", "raw selection path kept off android: %s" % str(pc_action))
	var pc_overlay: Variant = phone_preview._make_selected_current_source_effect(selected(), 0)
	check(pc_overlay == null, "missing raw bank yields no overlay")
	check(not str(phone_preview.source_effect_status.get("reason", "")).contains("cooked"), "raw overlay path consulted the bank: %s" % str(phone_preview.source_effect_status))

	EFFECT.raw_effects_in_play = previous
	phone_preview.queue_free()
	print("EFFECTS_COOKED_ONLY_RESULT " + JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
