extends "res://tests/source523_combat_feedback_main_test.gd"

const DELIVERY_TEST = preload("res://tests/cooked_feedback_supplement_test.gd")
const DELIVERY = preload("res://scripts/boot/cooked_feedback_supplement.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const PINS = preload("res://scripts/boot/cooked_actor_pins.gd")
const COMPOSITOR = preload("res://scripts/animation/source_sp2_compositor.gd")
const BASE_STATE := "user://source523/cooked_actors.json"

func _run() -> void:
	if OS.get_environment("TWILIGHT_COOKED_FEEDBACK_TEST") != "1" or "--cooked-only" not in OS.get_cmdline_user_args():
		printerr("Expected isolated cooked-only original rendering test")
		quit(2)
		return
	COMPOSITOR.screen_copy_available = false
	EFFECT.raw_effects_in_play = false
	var installed: Dictionary = STORE.installed_state()
	if not check(installed.get("cooked_id") == PINS.COOKED_ID,"profile starts with its pinned r6 state"):
		quit(1)
		return
	var before: String = FileAccess.get_sha256(BASE_STATE)
	# The game pack carries the feedback files; place the pinned sidecar members.
	var source: String = feedback_arg("--feedback-zip=")
	if not check(DELIVERY_TEST.place_from_zip(source,"user://source523"),"pinned feedback members placed as the game pack does"):
		quit(1)
		return
	if not check(DELIVERY.admit("user://source523",PINS.SOURCE_BANK_MANIFEST_SHA256) == "verified_existing" and FileAccess.get_sha256(BASE_STATE)==before,"installed feedback files are admitted without replacing r6"):
		quit(1)
		return
	await super._run()

func feedback_arg(prefix: String) -> String:
	for item: String in OS.get_cmdline_user_args():
		if item.begins_with(prefix): return item.trim_prefix(prefix)
	return ""
