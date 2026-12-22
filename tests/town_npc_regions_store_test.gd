extends SceneTree
## source523_town_npc_inputs.gd: a device without matching stored town NPC
## regions stores every region on its first miss (prepare()) instead of
## projecting the Land again at every map entry and keeping nothing. Each
## stored region must equal the direct projection, and the next process reads
## the stored records without preparing again.
const INPUTS := preload("res://scripts/npc/source523_town_npc_inputs.gd")
const DEF := preload("res://scripts/resources/current523_definition_rows.gd")
const BAKE := preload("res://scripts/resources/current523_bake_cache.gd")
const ADEN := 4
var failures: Array[String] = []
var checks := 0
var skip := ""

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
		printerr("TOWN_NPC_REGIONS_STORE_FAIL: ", label)
	return condition

func _initialize() -> void:
	if DEF.verified_key().is_empty():
		INPUTS._prepare_tried = ""
		check(INPUTS.region(ADEN) == null and INPUTS._prepare_tried.is_empty(), "without the definitions nothing is prepared")
		skip = "partial: needs the installed 523 definitions ZIP (" + DEF.problem() + ")"
		return finish()
	var key: String = INPUTS._selection()
	BAKE.clear(INPUTS.NAME)
	INPUTS._selection_key = ""
	INPUTS._prepared = null
	INPUTS._prepare_tried = ""
	var started: int = Time.get_ticks_usec()
	var direct: Array = INPUTS.project_regions(ADEN).get(ADEN, [])
	var direct_ms: float = (Time.get_ticks_usec() - started) / 1000.0
	started = Time.get_ticks_usec()
	var first: Variant = INPUTS.region(ADEN)
	var first_ms: float = (Time.get_ticks_usec() - started) / 1000.0
	check(INPUTS._prepare_tried == key and INPUTS._prepared != null, "the first miss stores the regions")
	check(first is Array and first == direct, "Aden's stored region equals the direct projection (%d rows)" % direct.size())
	var lands: Array = INPUTS._prepared.section_keys(INPUTS.SECTION)
	check(lands.size() > 1, "regions stored: %d" % lands.size())
	# Every stored region equals the projection of all Lands in one pass.
	var all: Dictionary = INPUTS.project_regions()
	var same: int = 0
	for land: Variant in lands:
		if INPUTS.region(int(land)) == all.get(int(land), []): same += 1
	check(same == lands.size() and all.size() == lands.size(), "all %d stored regions equal the projection (%d equal, %d projected)" % [lands.size(), same, all.size()])
	check(INPUTS.region(999999) == [], "a Land without town spawns reads as an empty region")
	# The next process opens the stored records and does not prepare again.
	INPUTS._selection_key = ""
	INPUTS._prepared = null
	INPUTS._prepare_tried = ""
	started = Time.get_ticks_usec()
	var again: Variant = INPUTS.region(ADEN)
	var hit_ms: float = (Time.get_ticks_usec() - started) / 1000.0
	check(again == direct and INPUTS._prepare_tried.is_empty(), "a later process reads the stored regions without preparing")
	print("TOWN_NPC_REGIONS_STORE_TIMES ", JSON.stringify({"direct_aden_ms": direct_ms, "first_miss_prepare_ms": first_ms, "stored_hit_ms": hit_ms, "regions": lands.size(), "aden_rows": direct.size()}))
	finish()

func finish() -> void:
	var result: Dictionary = {"checks": checks, "failures": failures}
	if not skip.is_empty(): result.merge({"skipped": true, "skip_reason": skip})
	print("TOWN_NPC_REGIONS_STORE_RESULT ", JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
