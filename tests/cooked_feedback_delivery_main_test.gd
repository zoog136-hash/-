extends "res://tests/source523_combat_feedback_main_test.gd"

const DELIVERY_TEST = preload("res://tests/cooked_feedback_supplement_test.gd")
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
	var request := DELIVERY_TEST.TestDelivery.new()
	request.cert = X509Certificate.new()
	if not check(request.cert.load(feedback_arg("--feedback-ca=")) == OK,"test HTTPS server trust is valid"):
		quit(1)
		return
	root.add_child(request)
	if not check(request.begin("user://source523",PINS.SOURCE_BANK_MANIFEST_SHA256,feedback_arg("--feedback-https=")),"optional delivery starts on the installed r6 path"):
		quit(1)
		return
	var state: String = await request.finished
	if not check(state == "installed" and FileAccess.get_sha256(BASE_STATE)==before,"download publishes the approved bundle without replacing r6"):
		quit(1)
		return
	await super._run()

func feedback_arg(prefix: String) -> String:
	for item: String in OS.get_cmdline_user_args():
		if item.begins_with(prefix): return item.trim_prefix(prefix)
	return ""
