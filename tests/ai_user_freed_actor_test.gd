extends SceneTree
## An AI user freed (despawn, map change) while its entry is still in the
## service's `actors` must not break a save: export_state() and the body
## loops read every entry. A typed TwilightAiUser variable rejected the freed
## instance with "Trying to assign invalid previously freed instance" before
## its is_instance_valid check (ai_user_service.gd:76), on every save while
## the entry lingered (523 pack: 992 errors in skill_window_player_view_test).
## Headless, no pack: ci_core fails this check on any SCRIPT ERROR line.
const SERVICE = preload("res://scripts/ai_users/ai_user_service.gd")
var checks: int = 0
var failures: Array[String] = []

func ck(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("AI_USER_FREED_ACTOR_FAIL ", label)

func _initialize() -> void:
	var service = SERVICE.new()
	var live: Node = SERVICE.AI_SCENE.instantiate()
	var gone: Node = SERVICE.AI_SCENE.instantiate()
	root.add_child(live)
	live.set_process(false); live.set_physics_process(false)
	live.set("potions", 7)
	service.actors = {"live": live, "gone": gone}
	service.state.state.roster["live"] = {"potions": 0}
	service.state.state.roster["gone"] = {"potions": 3}
	gone.free()
	var exported: Variant = service.export_state()
	ck(exported is Dictionary, "export_state returns the state with a freed actor listed")
	ck(int(service.state.state.roster["live"].potions) == 7, "a live actor's potions are still exported")
	ck(int(service.state.state.roster["gone"].potions) == 3, "the freed actor's saved potions are kept")
	ck(service.source_body_count() == 0, "body count skips the freed actor")
	# An actor whose foe was freed (killed and removed) while still referenced:
	# foe_valid answers false instead of a SCRIPT ERROR on its typed parameter.
	var foe: Node = SERVICE.AI_SCENE.instantiate()
	live.set("foe", foe)
	live.set("foe_kind", "monster")
	foe.free()
	for kind: String in ["monster", "ai", "player"]:
		ck(not service.foe_valid(live, live.get("foe"), kind), "a freed %s foe is not a valid foe" % kind)
	# Loading a game or changing the map clears the list: the freed one (first
	# here) stopped the loop, so the others stayed listed and on the field.
	service.actors = {"gone": service.actors.gone, "live": live}
	service.clear_actors()
	ck(service.actors.is_empty() and live.is_queued_for_deletion() and live.get_parent() == null, "clear_actors goes past a freed actor")
	print("AI_USER_FREED_ACTOR_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
