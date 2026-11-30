extends SceneTree
## A ground pickup is only validated (validate_only returns before
## observe_staged_owner, the one reader of authorizes()), so its candidate is
## the payload itself instead of a deep copy of the whole bag, and it is reset
## by assignment so the payload committed afterwards stays intact.
const ACQUISITION = preload("res://scripts/loot/source523_ground_acquisition.gd")

var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("PICKUP_CANDIDATE_ALIAS_FAIL: ", label)

func _initialize() -> void:
	var source: String = FileAccess.get_file_as_string("res://scripts/loot/source523_ground_acquisition.gd")
	check(source.contains("_busy=true;_candidate=payload\n") and not source.contains("_candidate=payload.duplicate(true)"), "the pickup candidate is the payload itself")
	check(source.contains("_candidate={}") and not source.contains("_candidate.clear()"), "the candidate is reset by assignment, never clearing the payload")
	var world: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	check(world.find("if validate_only: return OK") < world.find("unconfirmed523.observe_staged_owner(collection_override)"), "validate-only saves return before the only authorizes() reader")
	var acquisition = ACQUISITION.new()
	var payload: Dictionary = {"ground_drops": [], "inventory": {"a": 1}}
	acquisition._candidate = payload
	check(acquisition.authorizes(payload), "the held payload authorizes itself")
	acquisition._candidate = {}
	check(not acquisition.authorizes(payload) and payload.size() == 2, "a reset candidate authorizes nothing and leaves the payload")
	print("PICKUP_CANDIDATE_ALIAS_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
