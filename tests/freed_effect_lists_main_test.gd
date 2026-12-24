extends SceneTree
## A monster freed with an effect or marker on it leaves a freed node in the
## combat's lists. A filter or loop with a typed node refuses it, and the rest of
## that frame's combat work was skipped, every frame. Actual Main, no pack bytes.
##   godot --headless --path <repo> --script res://tests/freed_effect_lists_main_test.gd
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("FREED_EFFECT_LISTS_FAIL: ", label)

func _initialize() -> void: run.call_deferred()

class Effect extends Node2D:
	var cleared: bool = false
	func clear() -> void: cleared = true

## The list a script fills while monsters come and go: gone, leaving, alive.
func fill(list: Array, parent: Node) -> Node2D:
	list.clear()
	for index: int in 3:
		var node := Effect.new()
		parent.add_child(node)
		list.append(node)
	list[0].free()
	list[1].queue_free()
	return list[2]

func spawn(world: Node) -> TwilightMonster:
	var mob: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(mob)
	mob.setup({"name":"시험 몬스터", "hp":1000, "lv":50, "atk":0, "def":0}, world.player, world, null)
	mob.set_physics_process(false)
	return mob

func run() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main entry")
	world.field_population.set_process(false); world.player.set_physics_process(false)
	var combat: RefCounted = world.patch523_npc_spells
	combat.tick(0.01)
	# Without the original rows both are off and only clear their lists.
	combat.host_enabled = true
	combat.compatibility.enabled = true
	# The end of the tick: before, nothing after the list ran any more.
	var alive: Node2D = fill(combat.effects, world)
	var marked: Node2D = fill(combat.compatibility.markers, world)
	combat.tick(0.01)
	check(combat.effects == [alive], "only the living effect stays: %d" % combat.effects.size())
	check(combat.compatibility.markers == [marked], "the marker list after it is reached and cleaned too: %d" % combat.compatibility.markers.size())
	# A monster leaves: its own effects go, a freed one is passed over.
	var mob: TwilightMonster = spawn(world)
	alive = fill(combat.effects, world)
	alive.set_meta("patch523_owner_id", mob.get_instance_id())
	marked = fill(combat.compatibility.markers, world)
	marked.set_meta("owner_id", mob.get_instance_id())
	combat.forget(mob)
	check(alive.cleared and alive.is_queued_for_deletion() and not combat.effects.has(alive), "its effect is cleared past a freed one")
	check(marked.is_queued_for_deletion() and not combat.compatibility.markers.has(marked), "and its marker")
	alive = fill(combat.effects, world)
	combat.clear()
	check(combat.effects.is_empty() and alive.cleared, "a new life clears the list")
	# A target freed between the hits of one bundle.
	var targets: Array[TwilightMonster] = [spawn(world), spawn(world), spawn(world)]
	targets[0].free()
	targets[1].dead = true
	var before: int = targets[2].hp
	var service: RefCounted = world.original_skills
	var skill: Dictionary = {}
	for record: Dictionary in service.catalog.records:
		if str(record.get("mode", "")) == "attack" or str(record.get("mode", "")) == "damage": skill = service.catalog.resolve(record); break
	if not skill.is_empty():
		service.requiem_genocide_strikes(skill, targets, true)
		check(service.requiem_last_bundles == 1 and targets[2].hp <= before, "the bundle goes to the living target")
	# No list of nodes that can be freed is filtered through a typed parameter.
	for path: String in ["res://scripts/monsters/patch523_npc_combat.gd", "res://scripts/monsters/patch523_boss_compat.gd", "res://scripts/monsters/base508_boss_combat.gd", "res://scripts/skills/skill_service.gd"]:
		var typed := RegEx.create_from_string("\\.filter\\(func\\(\\w+: ?(Node|Node2D|TwilightMonster)\\)")
		check(typed.search(FileAccess.get_file_as_string(path)) == null, path.get_file() + ": filters take any object")
	world.queue_free(); await process_frame
	print("FREED_EFFECT_LISTS_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
