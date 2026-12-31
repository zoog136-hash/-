extends SceneTree
const REPORT_SESSION = preload("res://scripts/boot/performance_report_session.gd")
## The gameplay heartbeat names what holds memory.
##   godot --headless --path <repo> --script res://tests/frame_hitch_probe_alive_test.gd
const PROBE = preload("res://scripts/boot/frame_hitch_probe.gd")
const BOOT_LOG = preload("res://scripts/boot/boot_progress_log.gd")
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("FRAME_HITCH_PROBE_ALIVE_FAIL: " + label)

class Journals extends RefCounted:
	var source_native_stack_uses: Variant = {"a":{}, "b":{}, "c":{}}
	var source_native_stack_merges: Variant = {}
	var source_quest_craft_receipts: Variant = {"d":{}}
	var source_skill_book_receipts: Array = [{}, {}]
	var quest_equipment_receipts: Variant = "malformed"

class Owner extends Node:
	var item_instances: Dictionary = {"a":{}, "b":{}}
	var consumable_service: Variant = Journals.new()

## Counts of the bag and the use journals, numbers only, in the exported report.
func owned_rows() -> void:
	var owner := Owner.new()
	var rows: Dictionary = PROBE.world_fields(owner)
	check(rows == {"bag_rows":2, "use_rows":3, "journal_rows":3, "ain_hud":"-"} or rows == {"bag_rows":2, "use_rows":3, "journal_rows":3}, "the heartbeat counts bag and journal rows: " + str(rows))
	owner.free()
	var known: Array = (load("res://scripts/consumable_service.gd") as Script).get_script_property_list().map(func(property: Dictionary) -> String: return str(property.name))
	for name: String in PROBE.JOURNALS + ["source_native_stack_uses"]:
		check(name in known, "the consumable service still has " + name)
	var kept: Dictionary = REPORT_SESSION.clean_snapshot({"last_sample":{"bag_rows":2, "use_rows":3, "journal_rows":4}}).last_sample
	check(kept == {"bag_rows":2, "use_rows":3, "journal_rows":4}, "the phone report keeps the row counts: " + str(kept))

class Saver extends RefCounted:
	var path: String = ""
	func save_path() -> String: return path

## A character without a save yet: 0, and no engine error in the log (the check
## runner refuses every ERROR line).
func save_size() -> void:
	var saver := Saver.new()
	saver.path = "user://frame_hitch_probe_alive_no_save.json"
	DirAccess.remove_absolute(saver.path)
	check(PROBE.save_kb(saver) == 0 and PROBE.save_kb(null) == 0 and PROBE.save_kb(RefCounted.new()) == 0, "no save yet is 0 KB")
	saver.path = "user://frame_hitch_probe_alive_save.json"
	var file := FileAccess.open(saver.path, FileAccess.WRITE)
	file.store_string("x".repeat(5000))
	file.close()
	check(PROBE.save_kb(saver) == 4, "a save's size in KB: %d" % PROBE.save_kb(saver))
	DirAccess.remove_absolute(saver.path)

func _initialize() -> void:
	var fields: Dictionary = PROBE.alive_fields("aden_world")
	check(fields.get("map") == "aden_world", "the heartbeat names the map")
	for key: String in ["sp2_parsed_mb", "sp2_parsed_n", "sp2_texture_mb", "sp2_texture_n", "nodes", "resources", "tables"]:
		check(fields.has(key) and int(fields[key]) >= 0, "the heartbeat has " + key)
	var line: String = ""
	for key: Variant in fields: line += " %s=%s" % [key, fields[key]]
	var parsed: Dictionary = BOOT_LOG.parse_line("ev=alive t=1" + line)
	check(parsed.get("sp2_texture_mb") == str(fields.sp2_texture_mb), "heartbeat fields survive the log line format")
	check(PROBE.world_fields(null).is_empty(), "no world, no world fields")
	var stub := Node.new()
	check(PROBE.world_fields(stub).is_empty(), "a world without a field or renderer adds nothing")
	stub.free()
	owned_rows()
	save_size()
	check(fields.has("objects"), "the heartbeat counts objects")
	check(PROBE.frame_cap(20000, false, 0) == PROBE.IDLE_FPS, "no touch for 15 s and no auto hunting: idle frame cap")
	check(PROBE.frame_cap(20000, true, 0) == PROBE.ACTIVE_FPS, "auto hunting keeps the full frame cap")
	check(PROBE.frame_cap(20000, false, 10000) == PROBE.ACTIVE_FPS, "a recent touch keeps the full frame cap")
	check(PROBE.frame_cap(20000, false, 10000, 30) == 30, "설정 게임 프레임 조절 (낮음) caps the active frame rate at 30")
	check(PROBE.frame_cap(20000, true, 0, 60, 300000) == PROBE.ACTIVE_FPS, "절전 모드 5분: auto hunting untouched for 20 s keeps the active cap")
	check(PROBE.frame_cap(400000, true, 0, 60, 300000) == PROBE.IDLE_FPS, "절전 모드 5분: auto hunting untouched for 5 min drops to the idle cap")
	check(PROBE.frame_cap(400000, true, 0, 60, 0) == PROBE.ACTIVE_FPS, "절전 모드 Off: auto hunting never drops to the idle cap")
	var hitch = preload("res://scripts/boot/frame_hitch_log.gd")
	hitch.reset_for_test("user://frame_hitch_probe_alive_test")
	hitch.frame_at_for_test(1000000)
	hitch.add("quests", Time.get_ticks_usec() - 20000)
	hitch.add("hud", Time.get_ticks_usec() - 5000)
	hitch.frame_at_for_test(1100000)
	hitch.frame_at_for_test(1200000)
	var window: Dictionary = hitch.take_window()
	check(window.frames == 2 and window.fps == 10 and window.frame_ms == 100, "the CPU window counts frames, fps and average frame time: " + str(window))
	check(str(window.cpu_top).begins_with("quests:"), "the busiest section per second comes first: " + str(window.cpu_top))
	check(hitch.take_window().frames == 0, "reading the window clears it")
	# Draw time: frame_pre_draw -> frame_post_draw of each closed frame.
	hitch.frame_at_for_test(2000000)
	hitch.take_window()
	hitch.draw_at_for_test(true, 2010000)
	hitch.draw_at_for_test(false, 2016000)
	hitch.frame_at_for_test(2020000)
	hitch.frame_at_for_test(2040000)
	var drawn: Dictionary = hitch.take_window()
	check(is_equal_approx(float(drawn.render_ms), 3.0), "render_ms averages the main-thread draw over the window's frames: " + str(drawn))
	check(float(hitch.take_window().render_ms) == 0.0, "the draw total clears with the window")
	check("render_ms" in REPORT_SESSION.METRICS and "draw_calls" in REPORT_SESSION.METRICS, "the phone report keeps draw time and draw calls")
	print("FRAME_HITCH_PROBE_ALIVE_RESULT " + JSON.stringify({"checks":checks, "failures":failures, "fields":fields}))
	quit(0 if failures.is_empty() else 1)
