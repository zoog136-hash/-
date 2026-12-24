extends SceneTree
## What one cooked effect charges the monster spell texture budget: the pages of
## its own facing, not of the eight facings its file holds. Counting all eight
## refused 51 boss spell effects whose file alone passed the 64 MB budget
## (발라카스 8664). Synthetic index, no private pack.
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const FORMAT = preload("res://scripts/resources/cooked_actor_format.gd")
const MB := 1024 * 1024
const LIMIT := 64 * MB
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("NPC_EFFECT_BUDGET523_FAIL: ", label)

## `pages` pages of `raw` bytes for each facing, one state on each page.
func effect(pages: int, raw: int) -> Array:
	var actor := STORE.CookedActor.new()
	actor.index = {"pages":[], "images":[], "states":[]}
	var directions: Array = []
	for direction: int in 8:
		var states: PackedInt32Array = []
		for page: int in pages:
			var item: PackedInt32Array = []
			item.resize(FORMAT.ITEM_STRIDE)
			item[0] = actor.index.pages.size()
			states.append(actor.index.states.size())
			actor.index.states.append(item)
			actor.index.images.append_array([actor.index.pages.size(), 0, 0, 1, 1])
			actor.index.pages.append({"raw":raw})
		directions.append({"seg_state":states, "end_state":states[-1]})
	return [actor, {"tracks":{"idle":{"directions":directions}}}]

func _initialize() -> void:
	var large: Array = effect(5, 4 * MB)
	check(STORE.facing_pages(large[0], large[1], 3).map(func(page: Array) -> int: return page[0]) == [15, 16, 17, 18, 19], "one facing's own pages, each once")
	check(STORE.effect_charge(large[0], large[1], 3, LIMIT, 0) == 20 * MB, "a 160 MB file charges the 20 MB of its facing")
	check(STORE.effect_charge(large[0], large[1], 3, LIMIT, 44 * MB) == 20 * MB, "it fits beside others")
	check(STORE.effect_charge(large[0], large[1], 3, LIMIT, 45 * MB) == -1, "until the budget is full")
	var huge: Array = effect(22, 4 * MB)
	check(STORE.effect_charge(huge[0], huge[1], 0, LIMIT, 0) == LIMIT, "an effect over the whole budget plays alone and fills it")
	check(STORE.effect_charge(huge[0], huge[1], 0, LIMIT, 1) == -1, "but not beside another")
	print("NPC_EFFECT_BUDGET523_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
