extends SceneTree
## Low free device memory halves the retained budgets of the cooked actor
## pages, the original UI page cache and the composite frame cache; enough
## free memory restores them. Readings in between keep the current state.
const PRESSURE = preload("res://scripts/boot/memory_pressure.gd")
const COOKED = preload("res://scripts/resources/cooked_actor_store.gd")
const PAGES = preload("res://scripts/ui/original_ui/source_pack_page_cache.gd")
const COMPOSITE = preload("res://scripts/resources/actor_frame_composite_cache.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("MEMORY_PRESSURE_BUDGETS_FAIL: ", label)

func _initialize() -> void:
	PRESSURE.reset()
	check(PRESSURE.available_kb("vmrss_kb=820496 memavailable_kb=218800 tex_kb=1") == 218800, "MemAvailable is read from the alive line")
	check(PRESSURE.available_kb("vmrss_kb=1") == -1, "a line without MemAvailable reads -1")
	check(not PRESSURE.observe(-1) and COOKED.budget_bytes == COOKED.DEFAULT_BUDGET_BYTES, "no reading keeps the default budgets")
	check(not PRESSURE.observe(2 * 1024 * 1024), "plenty of memory is not low")
	check(PRESSURE.observe(218800), "the phone record's 218 MB is low")
	check(COOKED.budget_bytes == COOKED.DEFAULT_BUDGET_BYTES / 2 and PAGES.budget_bytes == PAGES.DEFAULT_BUDGET_BYTES / 2 and COMPOSITE.budget_bytes == COMPOSITE.DEFAULT_BUDGET_BYTES / 2, "low memory halves the three retained budgets")
	check(PRESSURE.observe(600 * 1024) and COOKED.budget_bytes == COOKED.DEFAULT_BUDGET_BYTES / 2, "a reading between the thresholds keeps the low state")
	check(not PRESSURE.observe(900 * 1024), "enough free memory leaves the low state")
	check(COOKED.budget_bytes == COOKED.DEFAULT_BUDGET_BYTES and PAGES.budget_bytes == PAGES.DEFAULT_BUDGET_BYTES and COMPOSITE.budget_bytes == COMPOSITE.DEFAULT_BUDGET_BYTES, "the budgets are restored")
	check(PRESSURE.changes == 2, "one change per state switch")
	var probe: String = FileAccess.get_file_as_string("res://scripts/boot/frame_hitch_probe.gd")
	check(probe.contains("MEMORY_PRESSURE.observe(MEMORY_PRESSURE.available_kb(marked))"), "the alive sample feeds the policy")
	PRESSURE.reset()
	print("MEMORY_PRESSURE_BUDGETS_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
