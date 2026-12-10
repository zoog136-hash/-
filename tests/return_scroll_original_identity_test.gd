extends SceneTree
## The return scrolls are identified only by their exact original Normal stack
## (#239 귀환 주문서 (각인), #282783 유일한, #295514 무한한, #126424 잊혀진).
## The name-only TWILIGHT records (incl. the plain "귀환 주문서", which has no
## original row) were removed 2026-12-10. Runs without the original pack: it
## checks only that no bare name, local rule or shop binding identifies them.
const RULE = preload("res://scripts/quickslots/regional_return.gd")
const RULES = preload("res://scripts/consumable_rules.gd")
const EFFECTS = preload("res://scripts/loot/source523_item_effects.gd")
const ORIGINAL_IDS: Array[int] = [239, 282783, 295514, 126424]
const BARE_NAMES: Array[String] = ["귀환 주문서", "귀환 주문서 (각인)", "유일한 귀환 주문서 (각인)", "무한한 귀환 주문서 (각인)", "잊혀진 귀환 주문서 (각인)"]
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RETURN_SCROLL_IDENTITY_FAIL ", label)

func _initialize() -> void:
	for name: String in BARE_NAMES:
		check(RULE.stack_identity(name).is_empty() and RULE.stack_identity(name, {"name":name}).is_empty(), "bare name never identifies a return stack: " + name)
		check(RULE.item_id(name) == 0, "bare name claims no original id: " + name)
		check(RULES.definition(name).is_empty(), "no local use rule for: " + name)
	for id: int in ORIGINAL_IDS:
		check(RULE.DATA.data.items.has(str(id)), "original return scroll listed: %d" % id)
		var key: String = RULE.native_key(id)
		check(key.ends_with(" · 원본#%d" % id) and RULE.item_id(key) == id, "original key names its id: %d" % id)
		check(not (RULE.DATA.data.items[str(id)] as Dictionary).has("aliases"), "no name alias for %d" % id)
	# A record without the original definition has no return contract, and an
	# empty contract always refuses (the scroll is kept).
	check(EFFECTS.return_contract({}).is_empty(), "no contract without the original definition")
	check(not EFFECTS.return_refusal(null, {}).is_empty(), "an empty contract refuses")
	var shop: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/shop/source523_npc_consumables.json"))
	for id: int in ORIGINAL_IDS:
		check(not (shop.get("items", {}) as Dictionary).has(str(id)), "no TWILIGHT shop name binding for %d" % id)
	var source: String = FileAccess.get_file_as_string("res://scripts/quickslots/regional_return.gd")
	check(not source.contains("func catalog_items"), "regional return adds no catalog records")
	print("RETURN_SCROLL_IDENTITY_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
