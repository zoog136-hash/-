extends SceneTree
## Original NPC shop pricing (user decision 2026-12-09): price =
## ceil(ItemClass.Cost × MerchantGoods.Percentage × Amount / 100); an item with
## no original Cost is not sold (no TWILIGHT default base price); merchants with
## no original NPC link (EarthObjectUnit) are not opened or sold from.
const Economy = preload("res://scripts/shop/source523_shop_economy.gd")
const Runtime = preload("res://scripts/shop/source523_shop_runtime.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_SHOP_PRICE_RULES_FAIL: ", label)

func _initialize() -> void:
	var config: Dictionary = Economy.defaults()
	var light: Dictionary = Economy.price({"ID":40001,"Cost":1000}, {"Percentage":100,"Amount":1}, config)
	check(light.get("ok", false) and int(light.amount) == 1000, "Cost 1000 × 100%% × 1 = 1000 (%s)" % str(light))
	var half: Dictionary = Economy.price({"ID":40002,"Cost":1000}, {"Percentage":50,"Amount":3}, config)
	check(half.get("ok", false) and int(half.amount) == 1500, "Cost 1000 × 50%% × 3 = 1500 (%s)" % str(half))
	var rounded: Dictionary = Economy.price({"ID":40003,"Cost":7}, {"Percentage":34,"Amount":1}, config)
	check(rounded.get("ok", false) and int(rounded.amount) == 3, "ceil(7 × 34 / 100) = 3 (%s)" % str(rounded))
	var no_cost: Dictionary = Economy.price({"ID":40004,"Cost":0}, {"Percentage":100,"Amount":1}, config)
	check(not no_cost.get("ok", true), "an item with no original Cost is not sold (%s)" % str(no_cost))
	var economy_text: String = FileAccess.get_file_as_string("res://scripts/shop/source523_shop_economy.gd")
	check(not economy_text.contains("base=int(config.missing_base_price)"), "the TWILIGHT default base price is not used")
	var runtime_text: String = FileAccess.get_file_as_string("res://scripts/shop/source523_shop_runtime.gd")
	check(not runtime_text.contains("NPC 명시 가격 정책 오류\")\n\t\tif not profile.get(\"origin\")") and not runtime_text.contains("\"amount\":int(profile.amount)"), "a policy file's explicit amount no longer replaces the original price")
	var runtime = Runtime.new()
	check(not runtime.merchant_has_npc(10), "without the original NPC definitions no merchant sells")
	runtime.npc_definitions.loaded_sha256 = "0".repeat(64)
	runtime.npc_definitions.records = {"10": {"merchant_id":10}}
	check(runtime.merchant_has_npc(10) and not runtime.merchant_has_npc(999), "only merchants linked to an original NPC sell")
	check(not FileAccess.file_exists("res://scripts/shop/consumable_stock.gd"), "the local catalog_v19 consumable stock is removed")
	print("ORIGINAL_SHOP_PRICE_RULES_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
