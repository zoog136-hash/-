extends SceneTree
## 잡화상인 shelves show only items the active class may use (user request
## 2026-12-05 "잡화상점도 직업에서 쓸수있는아이템만 보이게해"), as the spell
## and clan merchants already do for skill books. The class reading is the
## item's own original ItemClassLimit rows; an item without rows stays listed.
## Runs without the original pack: the merchant's title and the item's
## ItemClassLimit ClassIDs are given by fixture overrides of the two readers.
##   godot --headless --path <repo> --script res://tests/general_store_class_filter_test.gd
const RUNTIME = preload("res://scripts/shop/source523_shop_runtime.gd")
const BOOKS = preload("res://scripts/shop/source523_skill_books.gd")
const KNIGHT: int = 1
const ELF: int = 3
const WIZARD: int = 4
const GENERAL: int = 13
const OTHER: int = 40

class Classes:
	static func source_class_id(name: String) -> int:
		return {"기사":1, "요정":3, "마법사":4}.get(name, 0)

class FakeWorld:
	const BASE508 = Classes
	var job_class: String = "기사"

class FixtureRuntime:
	extends "res://scripts/shop/source523_shop_runtime.gd"
	var limits: Dictionary = {}
	var general_ids: Array = []
	func general_store_merchant(merchant_id: int) -> bool:
		return merchant_id in general_ids
	func item_class_limit_ids(item_id: int) -> Variant:
		return limits.get(item_id)

var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("GENERAL_STORE_CLASS_FILTER_FAIL: " + label)

func _initialize() -> void:
	_run.call_deferred()

func _sale(merchant: int, item: int, action: int = 1) -> Dictionary:
	return {"ID":item, "MerchantsID":merchant, "ItemClassID":item, "DialogActionTypeID":action}

func _run() -> void:
	# The merchant title of DescData_Korean ("title^name").
	check(RUNTIME.general_store_title("잡화상인^세린"), "잡화상인 title")
	check(not RUNTIME.general_store_title("마법상인^사이먼"), "spell merchant is not a general store")
	check(not RUNTIME.general_store_title("잡화상인"), "a bare name is not a title")
	check(not RUNTIME.general_store_title(""), "no name")
	# ItemClassLimit reading.
	check(RUNTIME.class_limit_problem(null, KNIGHT).is_empty(), "no ItemClassLimit row: every class")
	check(RUNTIME.class_limit_problem([KNIGHT, ELF], KNIGHT).is_empty(), "listed class may use")
	check(RUNTIME.class_limit_problem([ELF], KNIGHT) == RUNTIME.ITEM_CLASS_MISMATCH, "unlisted class may not")
	check(RUNTIME.class_limit_problem([0], WIZARD).is_empty(), "ClassID 0 is every class")
	check(RUNTIME.class_limit_problem([], KNIGHT) == RUNTIME.ITEM_CLASS_MISMATCH, "only excluded rows allow no class")
	check(RUNTIME.class_limit_problem([ELF], 0) == RUNTIME.ITEM_CLASS_MISMATCH, "an unresolved class is not admitted")
	check(RUNTIME.ITEM_CLASS_MISMATCH.contains("직업 조건"), "refusal names the class condition")

	var runtime := FixtureRuntime.new()
	var world := FakeWorld.new()
	runtime.world = world
	runtime.general_ids = [GENERAL]
	runtime.limits = {101: [ELF], 102: [KNIGHT, WIZARD], 104: [0]}
	var plain: Dictionary = {"CategoryID":1}
	var shelf: Array[int] = [101, 102, 103, 104]
	var expected: Dictionary = {"기사":[102, 103, 104], "요정":[101, 103, 104], "마법사":[102, 103, 104]}
	for job: String in expected:
		world.job_class = job
		var visible: Array[int] = []
		for id: int in shelf:
			if runtime.merchant_class_problem(_sale(GENERAL, id), plain).is_empty(): visible.append(id)
		check(visible == Array(expected[job], TYPE_INT, "", null), "general store shows only %s items: %s" % [job, str(visible)])
		var others: Array[int] = []
		for id: int in shelf:
			if runtime.merchant_class_problem(_sale(OTHER, id), plain).is_empty(): others.append(id)
		check(others == shelf, "a non-general merchant keeps its whole shelf as " + job)
	world.job_class = "기사"
	check(runtime.merchant_class_problem(_sale(GENERAL, 101, 2), plain).is_empty(), "buy rows (BuyList) are not filtered")
	# A book at the general store: an unresolved spell card does not hide it;
	# its own ItemClassLimit still does.
	var book: Dictionary = {"CategoryID":BOOKS.BOOK_CATEGORY_ID}
	check(runtime.merchant_class_problem(_sale(GENERAL, 103), book).is_empty() or BOOKS.sale_class_problem(103, KNIGHT) != BOOKS.UNRESOLVED_CLASS, "unresolved book stays listed at the general store")
	check(runtime.merchant_class_problem(_sale(GENERAL, 101), book) == RUNTIME.ITEM_CLASS_MISMATCH, "book with another class's ItemClassLimit is hidden")
	# The quote refuses what the shelf hides (same helper).
	var source: String = FileAccess.get_file_as_string("res://scripts/shop/source523_shop_runtime.gd")
	check(source.contains("var class_problem: String = merchant_class_problem(row, offer.get(\"item\", {}))"), "quote_merchant refuses with the shelf rule")
	for path: String in ["res://scripts/ui/original_ui/source_main_store_window.gd", "res://scripts/ui/source523_shop_panel.gd"]:
		check(FileAccess.get_file_as_string(path).contains("merchant_class_problem(row, item)"), "shelf uses the class rule: " + path)
	print("GENERAL_STORE_CLASS_FILTER_RESULT " + JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
