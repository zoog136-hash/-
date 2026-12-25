extends SceneTree
## tests/support/phone_drawing.gd: the game's own values stay the PC's without
## it, it sets all three phone values and puts them back, and with the pack an
## actual Main entered under it draws no character or UI part with a shader that
## reads the screen, and draws the world in its own 0.8 viewport.
const QA := preload("res://tests/qa_class_selection.gd")
const PHONE := preload("res://tests/support/phone_drawing.gd")
const PRESENCE := preload("res://tests/pack_presence.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("PHONE_DRAWING_SWITCH_FAIL: ", label)
	return ok

## Ends by itself: a wait that never returns is a reported failure, not a hang.
const DEADLINE_SECONDS := 420.0
var finished: bool = false

func _initialize() -> void:
	run.call_deferred()
	create_timer(DEADLINE_SECONDS).timeout.connect(func() -> void:
		if finished: return
		failures.append("not finished after %d s" % int(DEADLINE_SECONDS))
		finish(PRESENCE.definitions()))

func finish(pack: bool) -> void:
	if finished: return
	finished = true
	print("PHONE_DRAWING_SWITCH_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, pack, "actual Main drawn as on the phone")))
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	var pc: bool = not OS.has_feature("android")
	var plain: Dictionary = {"ui_copies": pc, "actor_copies": pc, "world_scale": not pc}
	var phone: Dictionary = {"ui_copies": false, "actor_copies": false, "world_scale": true}
	if PHONE.requested():
		check(PHONE.on() and PHONE.state() == phone, "the argument is applied before the test runs: " + str(PHONE.state()))
		PHONE.restore()
	check(not PHONE.on() and PHONE.state() == plain, "without it the game's own values hold: " + str(PHONE.state()))
	PHONE.apply()
	check(PHONE.on() and PHONE.state() == phone, "all three phone values are set: " + str(PHONE.state()))
	PHONE.apply()
	PHONE.restore()
	check(not PHONE.on() and PHONE.state() == plain, "applied twice, put back once: " + str(PHONE.state()))
	var pack: bool = PRESENCE.definitions()
	if pack: await main()
	finish(pack)

func main() -> void:
	PHONE.apply()
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	if check(QA.enter_game(world), "actual Main map entry"):
		await QA.wait_for_aden_source(self, world)
		for index: int in 60: await process_frame
		var reading: Array[String] = []
		var drawn: int = 0
		for node: Node in root.find_children("*", "CanvasItem", true, false):
			var item: CanvasItem = node
			if not item.is_visible_in_tree(): continue
			drawn += 1
			if item.material is ShaderMaterial and item.material.shader != null and item.material.shader.code.contains("hint_screen_texture"): reading.append(str(item.get_path()).right(100))
		evidence["visible_items"] = drawn
		check(drawn > 100 and reading.is_empty(), "nothing drawn reads the screen: " + str(reading.slice(0, 5)))
		var scaled: Node = world.find_child("WorldRenderScaleViewport", true, false)
		check(scaled is SubViewport and (scaled as SubViewport).size.x < root.get_visible_rect().size.x * root.get_stretch_transform().get_scale().x, "the world is drawn smaller in its own viewport")
	world.queue_free()
	for index: int in 4: await process_frame
	PHONE.restore()
