extends SceneTree
## Boss marks are kept on a shelf for the next boss (source_main_hud.gd). The
## monster finds its own mark by name, and several marks lie on the shelf at
## once, so a mark taken back must carry its own name again: otherwise it stays
## above the next ordinary monster of a pooled body. Actual Main and
## monster.gd bodies through retire and reuse; stand-in marks, no pack bytes.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const HUD_UI = preload("res://scripts/ui/original_ui/source_main_hud.gd")
var checks: int = 0
var failures: Array[String] = []
var world: Node
var windows: Node

class Mark extends Node2D:
	var playing: bool = false
	func play(_clip: String, _loop: bool = false) -> Dictionary:
		playing = true
		return {"ok":true}
	func stop() -> void: playing = false

class Pack extends RefCounted:
	var manifest: Dictionary = {"scenes":{}}

func _initialize() -> void: call_deferred("run")

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("BOSS_MARK_REUSE_FAIL: " + label)

func shelve(rank: String) -> Mark:
	var mark := Mark.new()
	mark.name = "SourceBossOverhead"
	mark.set_meta("boss_mark_rank", rank)
	check(windows.return_boss_overhead(mark), "the shelf keeps a %s mark" % rank)
	return mark

func marks(actor: TwilightMonster) -> int:
	return actor.name_label.get_children().filter(func(child: Node) -> bool: return child is Mark and not child.is_queued_for_deletion()).size()

func live(actor: TwilightMonster, boss: bool) -> void:
	actor.setup({"name":"시험 보스" if boss else "시험 몬스터", "hp":100, "lv":1, "atk":0, "def":0}, world.player, world, null)
	actor.set_physics_process(false)
	actor.field_boss_presentation = boss
	if boss: actor._attach_boss_overhead(-1 if actor.source_m_npc_id >= 0 else 1)

## With the original UI mounted a monster's HP bar is NameCard_HP_Layout_Boss:
## a 66 x 9 back and a 62 x 5 fill two pixels inside it (it was Godot's grey
## default, which hid how much HP a boss had left).
func hp_bar_pictures() -> bool:
	if world.hud.original_overhead_pack() == null: return false
	for boss: bool in [true, false]:
		var body: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
		world.monsters_root.add_child(body)
		live(body, boss)
		var back: StyleBoxTexture = body.hp_bar.get_theme_stylebox("background") as StyleBoxTexture
		var fill: StyleBoxTexture = body.hp_bar.get_theme_stylebox("fill") as StyleBoxTexture
		check(back != null and fill != null, "the HP bar draws the original pictures (boss %s)" % boss)
		if back == null or fill == null: continue
		check(back.texture.get_size() == Vector2(66, 9) and fill.texture.get_size() == Vector2(62, 5), "their authored sizes")
		check(body.hp_bar.size.is_equal_approx(Vector2(66, 9) * (720.0 / 675.0)), "the bar has the authored size: %s" % body.hp_bar.size)
		check(is_equal_approx(fill.content_margin_left, -fill.expand_margin_left) and fill.expand_margin_left < 0.0, "the fill stays inside the back")
		body.queue_free()
	return true

## A boss whose head is above the screen keeps its name and HP bar below the
## HUD's top row; back in view, or without a mark, the stack is at its head.
func overhead_stays_in_view(boss: TwilightMonster) -> void:
	var top: float = 80.0
	var body_scale: float = boss.get_global_transform_with_canvas().get_scale().y
	boss.name_label.show()
	boss.place_overhead(-180.0)
	boss.global_position.y += (260.0 - boss.get_global_transform_with_canvas().origin.y) / body_scale
	var natural: Vector2 = boss.hp_bar.position
	boss.hold_overhead_below(top)
	var bar: float = boss.hp_bar.get_global_transform_with_canvas().origin.y
	check(bar > top and bar < 260.0 and boss.overhead_head == -180.0, "a tall boss's HP bar stays below the top row: %.0f" % bar)
	boss.global_position.y += 400.0 / body_scale
	boss.hold_overhead_below(top)
	check(boss.hp_bar.position.is_equal_approx(natural), "in view again, the bar returns to the head")
	boss.global_position.y -= 900.0 / body_scale
	boss.hold_overhead_below(top)
	check(boss.overhead_shown <= 0.0 and boss.hp_bar.get_global_transform_with_canvas().origin.y < 0.0, "a boss off the screen leaves no bar on it")
	var ordinary: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(ordinary)
	live(ordinary, false)
	ordinary.name_label.show()
	ordinary.global_position = boss.global_position
	var before: float = ordinary.overhead_shown
	ordinary.hold_overhead_below(top)
	check(ordinary.overhead_shown == before, "an ordinary monster's name never moves")
	ordinary.queue_free()
	boss.place_overhead(-150.0)

func run() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000
	check(QA.enter_game(world, "기사"), "actual Main class selection")
	if PRESENCE.definitions():
		# The HUD mounts the original UI some frames after the class is chosen.
		for _i: int in 600:
			if world.hud.original_overhead_pack() != null: break
			await process_frame
		check(world.hud.original_overhead_pack() != null, "the original UI is mounted")
	var pictures: bool = hp_bar_pictures()
	windows = HUD_UI.new()
	var stage := Node2D.new()
	root.add_child(stage)
	windows._pack = Pack.new()
	windows._coordinates = stage
	var before: Variant = world.hud.original_main_ui_controller
	world.hud.original_main_ui_controller = windows
	# Two of one rank and two others lie on the shelf together.
	var rank: String = "Nd_Level_0"
	var made: Array[Mark] = [shelve("Nd_Level_2"), shelve(rank), shelve("Nd_Level_3"), shelve(rank)]
	var bodies: Array[TwilightMonster] = []
	for _i: int in 2:
		var body: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
		world.monsters_root.add_child(body)
		bodies.append(body)
		live(body, true)
	for body: TwilightMonster in bodies:
		check(marks(body) == 1 and body.name_label.get_node_or_null("SourceBossOverhead") != null, "a boss carries one mark under its own name")
	check(made[1].get_parent() == bodies[0].name_label and made[3].get_parent() == bodies[1].name_label, "both came from the shelf, by rank")
	# Something changed how this life's mark looked.
	made[1].scale = Vector2(3, 3); made[1].modulate = Color.RED; made[1].z_index = 40; made[1].rotation = 1.0; made[1].visible = false
	bodies[0].place_overhead(-150.0)
	check(made[1].position == Vector2(bodies[0].name_label.size.x * 0.5, 0.0), "the name layout moves the mark with it")
	overhead_stays_in_view(bodies[0])
	for body: TwilightMonster in bodies: body.retire_for_pool()
	check(marks(bodies[0]) == 0 and marks(bodies[1]) == 0, "a retired body keeps no mark")
	check(not made[1].playing and not made[3].playing, "shelved marks are stopped")
	for body: TwilightMonster in bodies: live(body, false)
	check(marks(bodies[0]) == 0 and marks(bodies[1]) == 0, "an ordinary monster in a boss's body has no mark")
	for round_index: int in 3:
		for body: TwilightMonster in bodies:
			live(body, true)
			live(body, true)
			check(marks(body) == 1 and body.name_label.get_node_or_null("SourceBossOverhead") != null, "a boss again has exactly one mark, round %d" % round_index)
			var mark: Mark = body.name_label.get_node_or_null("SourceBossOverhead")
			if mark != null: check(mark.scale == Vector2.ONE and mark.modulate == Color.WHITE and mark.z_index == 0 and mark.rotation == 0.0 and mark.visible and mark.playing, "nothing of the previous boss is left on it")
		for body: TwilightMonster in bodies: body.retire_for_pool()
	world.hud.original_main_ui_controller = before
	print("BOSS_MARK_REUSE_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures}, pictures, "the original overhead HP bar")))
	windows.free(); stage.queue_free(); world.queue_free()
	await process_frame
	quit(1 if not failures.is_empty() else 0)
