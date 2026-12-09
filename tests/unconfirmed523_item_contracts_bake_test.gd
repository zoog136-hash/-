extends SceneTree
## The 523 event item consume contracts (events_domain._item_contracts) are a
## device bake of the verified original (item_contracts523.gd): the ItemBonus
## scan took PC ~0.67 s on every start.
## Checks:
## - the producer "unconfirmed523_item_contracts" is declared with a narrow,
##   current file list (no world or UI script in it);
## - a fixture/test source never reads or writes the bake;
## With the original (--source523-pack): the production source gives a bake
## key; the first load builds and writes, the next one reads the bake; the
## baked value equals a fresh build (keys, order, pairs) and what
## events_domain.setup() keeps; a damaged bake is rebuilt.
##   godot --headless --path <repo> --script res://tests/unconfirmed523_item_contracts_bake_test.gd [-- --source523-pack=<root>]
const CONTRACTS = preload("res://scripts/unconfirmed523/item_contracts523.gd")
const SOURCE523 = preload("res://scripts/unconfirmed523/source523.gd")
const EVENTS = preload("res://scripts/unconfirmed523/events_domain.gd")
const PRODUCERS = preload("res://scripts/resources/current523_bake_producers.gd")
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

class FixtureSource extends RefCounted:
	func rows(_table: String) -> Array: return []
	func row(_table: String, _id: int) -> Dictionary: return {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("UNCONFIRMED523_ITEM_CONTRACTS_BAKE_FAIL: " + label)
	return ok

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var entry: Dictionary = PRODUCERS.PRODUCERS.get(CONTRACTS.BAKE_NAME, {})
	check(not entry.is_empty() and (entry.roots as Array).has("res://scripts/unconfirmed523/item_contracts523.gd"), "the producer is declared")
	var files: Array = entry.get("files", [])
	check(not files.is_empty() and not files.has("res://scripts/world.gd") and not files.has("res://scripts/unconfirmed523/events_domain.gd") and files.size() < 40, "the producer's inputs are narrow (%d files)" % files.size())
	check(BAKE.producer_code(entry).get("reason", "") == "narrow:verified", "the declared file list is current: " + str(BAKE.producer_code(entry).get("reason", "")))
	var fixture := FixtureSource.new()
	check(CONTRACTS.bake_key(fixture).is_empty(), "a fixture source has no bake key")
	CONTRACTS.load_or_build(fixture)
	check(CONTRACTS.last_origin == "built_unbaked", "a fixture source is always built")
	var source = SOURCE523.new()
	var loaded: Dictionary = source.load_zip()
	if not loaded.get("ok", false) or source.shared_column("ItemBonus", "BonusID") == null:
		evidence["runtime"] = "original not installed or not shared: bake checks skipped (" + str(loaded.get("error", loaded)) + ")"
		_finish(); return
	var key: String = CONTRACTS.bake_key(source)
	check(not key.is_empty(), "the production source gives a bake key")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(BAKE.ROOT.path_join(CONTRACTS.BAKE_NAME + ".bin")))
	var started: int = Time.get_ticks_usec()
	var fresh: Dictionary = CONTRACTS.build(source)
	var build_usec: int = Time.get_ticks_usec() - started
	var first: Dictionary = CONTRACTS.load_or_build(source)
	var first_origin: String = CONTRACTS.last_origin
	started = Time.get_ticks_usec()
	var second: Dictionary = CONTRACTS.load_or_build(source)
	var read_usec: int = Time.get_ticks_usec() - started
	var second_origin: String = CONTRACTS.last_origin
	var pairs: int = 0
	for item: String in fresh: pairs += (fresh[item] as PackedInt64Array).size() / 2
	evidence["contracts"] = {"items": fresh.size(), "pairs": pairs, "build_ms": snappedf(float(build_usec) / 1000.0, 0.1), "bake_read_ms": snappedf(float(read_usec) / 1000.0, 0.1), "first": first_origin, "second": second_origin}
	check(fresh.size() > 0, "the original has event item contracts")
	check(first_origin == "built" and second_origin == "bake", "the first start builds and writes, the next reads the bake (%s, %s)" % [first_origin, second_origin])
	check(var_to_str(first) == var_to_str(fresh) and var_to_str(second) == var_to_str(fresh) and first.keys() == fresh.keys() and second.keys() == fresh.keys(), "the baked contracts equal a fresh build, in the same order")
	var domain = EVENTS.new()
	domain.setup(source)
	check(var_to_str(domain._item_contracts) == var_to_str(fresh), "events_domain.setup keeps the same contracts")
	# A damaged bake is not used: the value is built again.
	check(not CONTRACTS.valid({"1": PackedInt64Array([110])}) and not CONTRACTS.valid({1: PackedInt64Array()}) and not CONTRACTS.valid([]), "malformed bake values are refused")
	check(BAKE.read(CONTRACTS.BAKE_NAME, "not-the-key") == null, "another key does not read this bake")
	_finish()

func _finish() -> void:
	print("UNCONFIRMED523_ITEM_CONTRACTS_BAKE_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "evidence": evidence}))
	quit(0 if failures.is_empty() else 1)
