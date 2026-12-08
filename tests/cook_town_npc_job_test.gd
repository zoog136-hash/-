extends SceneTree
## The cook tool's "town" kind cooks exactly the selection a town NPC body
## asks the preview for (source523_town_npc_bodies.gd _selected()): consumer
## npc, idle only, the first of IDLE_ACTIONS the bank declares. The runtime
## lookup key is var_to_str of those inputs, so any difference is a cooked
## file the phone never uses. Synthetic bank manifest, no private pack.
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const TOWN_BODIES = preload("res://scripts/npc/source523_town_npc_bodies.gd")
const COOK_TOOL := "res://tools/cook/cook_actors.gd"
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("COOK_TOWN_NPC_JOB_FAIL: ", label)

func _initialize() -> void:
	var tool: Object = load(COOK_TOOL).new()
	tool.set("_bank_actors", {"sprite:1208":{"0":{}, "3":{}, "7":{}}, "sprite:12650":{"0":{}}, "sprite:77":{"2":{}, "8":{}}, "sprite:5":{"8":{}}, "sprite:9":{"3":{}}})
	tool.set("_bank_excluded", {"sprite:9":{}})
	var options: Dictionary = {"manifest_path":"res://tests/absent_manifest.json", "manifest_sha256":"a".repeat(64)}
	var bodies: Node2D = TOWN_BODIES.new()
	var expected := {1208: 3, 12650: 0, 77: 2, 5: 8}
	for sprite: int in expected:
		var job: Dictionary = tool.call("town_job", sprite, options)
		check(job.get("kind") == "town" and int(job.get("sprite", -1)) == sprite, "town job for sprite %d" % sprite)
		var runtime: Dictionary = bodies.call("_selected", sprite, int(expected[sprite]), options)
		check(job.get("selected") == runtime, "sprite %d cooks the runtime town selection (idle action %d)" % [sprite, expected[sprite]])
		check(STORE.entry_key(job.get("inputs", {})) == STORE.entry_key(STORE.selection_inputs(runtime)), "sprite %d entry key equals the runtime lookup key" % sprite)
		check(STORE.file_for(job.get("inputs", {})) == "actors/npc_%d.twca" % sprite, "sprite %d shares the field NPC bundle file" % sprite)
	check((tool.call("town_job", 4, options) as Dictionary).is_empty(), "a sprite the bank does not carry is not cooked")
	check((tool.call("town_job", 9, options) as Dictionary).is_empty(), "a declared dummy sprite is not cooked")
	bodies.free()
	tool.free()
	print("COOK_TOWN_NPC_JOB_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
