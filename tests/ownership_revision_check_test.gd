extends SceneTree
## Structure step 2: on a world that counts ownership changes, an unchanged
## live bag and physical table skip the deep comparison/copy; any counted
## change (replacement or mark_ownership_changed) proves again. Since
## 2026-12-05 (user: no full check when only one or two values change) an
## unchanged bag is not re-proven on a periodic bound any more. Replacements
## count automatically. A staged (transaction) check of a new payload proves.
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("OWNERSHIP_REVISION_CHECK_FAIL: ", label)

func _initialize() -> void: call_deferred("run")

var _base: int = 0
func proofs() -> int:
	return STACK.ownership_proofs - _base

func run() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	STACK.clear_proof_cache()
	_base = STACK.ownership_proofs
	var before: int = world.ownership_revision
	world.inventory = world.inventory.duplicate()
	check(world.ownership_revision == before + 1, "replacing the bag counts")
	world.item_instances = world.item_instances.duplicate()
	check(world.ownership_revision == before + 2, "replacing the physical table counts")
	check(STACK.override_error(world, {}).is_empty() and proofs() == 1, "first check proves")
	check(STACK.override_error(world, {}).is_empty() and proofs() == 1, "an unchanged bag is not proved again")
	world.mark_ownership_changed()
	check(STACK.override_error(world, {}).is_empty() and proofs() == 2, "a marked edit proves again")
	world.inventory = world.inventory.duplicate()
	check(STACK.override_error(world, {}).is_empty() and proofs() == 3, "a replaced bag proves again")
	check(STACK.REVISION_FULL_EVERY >= 1 << 30, "no periodic full proof of an unchanged bag")
	for skip: int in 100:
		STACK.override_error(world, {})
	check(proofs() == 3, "repeated saves of an unchanged bag skip the full proof")
	world.mark_ownership_changed()
	STACK.override_error(world, {})
	check(proofs() == 4, "a counted change after many skips proves again")
	STACK.override_error(world, {"inventory": world.inventory.duplicate()})
	check(proofs() == 5, "a staged check of a new payload proves")
	var source: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	check(source.contains("var inventory: Dictionary = {}:\n\tset(value):\n\t\tinventory = value\n\t\townership_revision += 1"), "bag setter counts")
	world.queue_free()
	await process_frame
	print("OWNERSHIP_REVISION_CHECK_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
