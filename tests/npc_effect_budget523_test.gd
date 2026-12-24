extends SceneTree
## What one cooked effect charges the monster spell texture budget: the pages of
## its own facing, not of the eight facings its file holds. Counting all eight
## refused 51 boss spell effects whose file alone passed the 64 MB budget
## (발라카스 8664). Synthetic index, no private pack.
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const FORMAT = preload("res://scripts/resources/cooked_actor_format.gd")
const MB := 1024 * 1024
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
	actor.textures.resize(actor.index.pages.size())
	return [actor, {"tracks":{"idle":{"directions":directions}}}]

func _initialize() -> void:
	var large: Array = effect(5, 4 * MB)
	var plan: Dictionary = STORE.facing_plan(large[0], large[1], 3, 2)
	check(Array(plan.states) == [15, 16, 17, 18, 19], "one facing's own steps")
	check(plan.bytes == 20 * MB, "a 160 MB file holds 20 MB for its facing")
	check(plan.held == 12 * MB, "at most one step shown and two read ahead")
	check(plan.opened == [[15], [16], [17], [18], [19]], "each step names its new page")
	check(plan.passed == [[], [15], [16], [17], [18]], "each page is let go once it was passed")
	# A page used again later stays until its last use.
	var again: Array = effect(5, 4 * MB)
	again[1].tracks.idle.directions[0].seg_state = PackedInt32Array([0, 1, 0, 2, 3, 0, 4])
	plan = STORE.facing_plan(again[0], again[1], 0, 2)
	check(Array(plan.states) == [0, 1, 2, 3, 4], "a page shown again starts no step")
	check(plan.passed == [[], [], [1], [2], [3, 0]] or plan.passed == [[], [], [1], [2], [0, 3]], "nor is it let go before its last use")
	check(plan.held == 16 * MB, "and it counts all that time")
	# The passed page leaves the shared reserve; one still shown keeps its texture.
	var shown := PlaceholderTexture2D.new()
	STORE._install_page_texture(large[0], 15, shown, 4 * MB)
	var before: int = STORE._page_bytes
	STORE.release_page(large[0], 15)
	check(STORE._page_bytes == before - 4 * MB, "a passed page frees the reserve")
	check(STORE.cached_page_texture(large[0], 15) == shown, "a sprite still showing it shares it")
	STORE.reset_for_tests()
	print("NPC_EFFECT_BUDGET523_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
