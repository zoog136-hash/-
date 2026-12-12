extends SceneTree
## The phone performance report's gameplay heartbeat (frame_hitch_probe
## world_fields) carries the original HUD 아인하사드 slot build result as
## "ain_hud": "ok", the failure code with its member / offset, or "-" without
## the original HUD. 523.1719: the slot showed without its icon on the phone
## while the same ui52 pack mounts it on desktop; this names the reason.
##   godot --headless --path <repo> --script res://tests/ain_hud_report_field_test.gd
const PROBE = preload("res://scripts/boot/frame_hitch_probe.gd")
const BOOT_LOG = preload("res://scripts/boot/boot_progress_log.gd")
var checks: int = 0
var failures: Array[String] = []

class Controller extends RefCounted:
	var status: Dictionary = {}
	func source_blessing_status() -> Dictionary: return status.duplicate(true)

class Hud extends Node:
	var original_main_ui_controller: Variant = null

class World extends Node:
	var hud: Variant = null

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("AIN_HUD_FIELD_FAIL: " + label)

func _initialize() -> void:
	var world := World.new()
	var hud := Hud.new()
	world.hud = hud
	check(PROBE.world_fields(world).get("ain_hud") == "-", "no original HUD: ain_hud is -")
	var controller := Controller.new()
	hud.original_main_ui_controller = controller
	controller.status = {"ok": true, "amount_connected": true}
	check(PROBE.world_fields(world).get("ain_hud") == "ok", "a mounted slot reports ok")
	controller.status = {"ok": false, "code": "source_blessing_original_identity_unavailable", "member": "UI/Main/Hud_EinSlot.csb"}
	var failed: String = str(PROBE.world_fields(world).get("ain_hud", ""))
	check(failed == "source_blessing_original_identity_unavailable:Hud_EinSlot.csb", "a failed build reports its code and member: " + failed)
	controller.status = {"ok": false, "code": "source_blessing_actual_integer_required"}
	check(PROBE.world_fields(world).get("ain_hud") == "source_blessing_actual_integer_required", "a refused state reports its code")
	var parsed: Dictionary = BOOT_LOG.parse_line("ev=alive t=1 ain_hud=" + failed)
	check(parsed.get("ain_hud") == failed, "the field survives the heartbeat line format")
	var stub := Node.new()
	check(PROBE.world_fields(stub).is_empty(), "a world without a HUD adds nothing")
	stub.free()
	hud.free()
	world.free()
	print("AIN_HUD_FIELD_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
