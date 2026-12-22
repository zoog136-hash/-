extends SceneTree
## User report 2026-12-07 (build 523.1260): "코인류, 다이아, 아데나 만개 단위 표기".
## Adena, diamonds and coin currencies read in 만/억 units like the original
## amount texts ("999만9999") on the HUD wallet, the bag header, the 재화 정보
## window, bag slot badges of currency stacks, shop/NPC store/거래소 prices.
## Item counts and typed quantities keep their exact digits.
const AMOUNT = preload("res://scripts/ui/korean_amount.gd")
const WALLET = preload("res://scripts/ui/original_ui/source_main_wallet_bindings.gd")
const SLOTS = preload("res://scripts/ui/original_ui/source_main_inventory_slots.gd")
const TRADE = preload("res://scripts/ui/original_ui/source_main_trade_window.gd")
const STORE = preload("res://scripts/ui/original_ui/source_main_store_window.gd")
const UI = preload("res://scripts/ui/renewal_theme.gd")
var checks: int = 0
var failures: Array[String] = []

class FakeWalletScene extends Node2D:
	var source_member: String = WALLET.MEMBER
	var texts: Dictionary = {}
	func set_bound_text(offset: int, value: String) -> Dictionary:
		texts[offset] = value
		return {"ok": true}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var expected: Dictionary = {0: "0", 9999: "9,999", 10000: "1만", 500000: "50만", 1234567: "123만4567",
		99999999: "9999만9999", 100000000: "1억", 100000001: "1억1", 123456789: "1억2345만6789", 200000000: "2억", -1234567: "-123만4567"}
	for value: int in expected:
		check(AMOUNT.full(value) == expected[value], "full %d -> %s (got %s)" % [value, expected[value], AMOUNT.full(value)])
	check(AMOUNT.compact(1234567) == "123만" and AMOUNT.compact(123456789) == "1억" and AMOUNT.compact(9999) == "9999" and AMOUNT.compact(15000) == "1만",
		"slot badges truncate to the largest unit")
	check(AMOUNT.is_currency_name("아데나") and AMOUNT.is_currency_name("다이아") and AMOUNT.is_currency_name("명예 코인")
		and AMOUNT.is_currency_name("변신 제작 코인") and AMOUNT.is_currency_name("혈맹 코인") and not AMOUNT.is_currency_name("화살")
		and not AMOUNT.is_currency_name("축복의 가루"), "currency names: adena, diamonds and every coin")
	# HUD wallet (Hud_PayLayout Text_Money / Text_Jewel), the phone's top bar.
	var scene := FakeWalletScene.new()
	var refreshed: Dictionary = WALLET.refresh(scene, 1234567, {"다이아": 25000})
	check(refreshed.get("ok", false) and scene.texts.get(WALLET.GOLD_TEXT) == "123만4567" and scene.texts.get(WALLET.JEWEL_TEXT) == "2만5000",
		"the HUD wallet writes adena and diamonds in 만 units: " + str(scene.texts))
	# From 1억 up the HUD wallet alone shortens to 억/만 (user decision 2026-12-22, not
	# from the original): rounded down, a zero 만 part dropped, the 만 part unpadded.
	refreshed = WALLET.refresh(scene, 2999999000, {"다이아": 999999999})
	check(refreshed.get("ok", false) and scene.texts.get(WALLET.GOLD_TEXT) == "29억9999만" and scene.texts.get(WALLET.JEWEL_TEXT) == "9억9999만",
		"the HUD wallet shortens amounts from 1억: " + str(scene.texts))
	check(WALLET.hud_amount(99999999) == "9999만9999" and WALLET.hud_amount(100000000) == "1억" and WALLET.hud_amount(3000000000) == "30억"
		and WALLET.hud_amount(100010000) == "1억1만" and WALLET.hud_amount(100009999) == "1억", "HUD short form boundaries")
	check(AMOUNT.full(2999999000) == "29억9999만9000", "other windows keep the full amount")
	scene.free()
	# Bag slot badges: currency stacks in 만, other stacks keep the count.
	check(SLOTS.amount_text({"name": "명예 코인", "amount": 1234567}) == "123만" and SLOTS.amount_text({"name": "아데나", "amount": 30000}) == "3만"
		and SLOTS.amount_text({"name": "화살", "amount": 15000}) == "15000" and SLOTS.amount_text({"name": "명예 코인", "amount": 12}) == "12",
		"bag slot badges: coins in 만 units, other items exact")
	# Bag header / renewal HUD readouts share the bag formatter.
	var bag: Object = (load("res://scripts/ui/lineage_inventory_ui.gd") as Script).new()
	check(bag.call("_format_number", 1234567) == "123만4567" and bag.call("_format_number", 4000) == "4,000", "bag wallet header in 만 units")
	bag.free()
	check(UI.money_text(1234567) == "123만4567" and UI.number_text(1234567) == "1,234,567", "money text is 만 units; item counts stay grouped")
	# 거래소 keeps its 9만9999 format and continues past 1억.
	check(TRADE._money(9999) == "9999" and TRADE._money(99999) == "9만9999" and TRADE._money(1234567) == "123만4567" and TRADE._money(123456789) == "1억2345만6789",
		"trade prices: original 만 format, now with 억")
	check(STORE.price_label(1234567, "") == "123만4567" and STORE.price_label(160000, "혈맹 코인") == "16만 혈맹 코인" and STORE.price_label(1500, "") == "1,500"
		and STORE.price_text(1234567) == "1,234,567", "NPC store prices in 만 units; owned counts stay grouped")
	# The original windows pass their amounts through the same formatter.
	var currency: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_currency_window.gd")
	check(currency.contains("\"text\":AMOUNT.full(int(amounts[name]))"), "재화 정보 rows use 만 units")
	var shop: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_shop_window.gd")
	check(shop.contains("korean_amount.gd\").full(int(quote.total))"), "the original shop card price uses 만 units")
	var bag_view: String = FileAccess.get_file_as_string("res://scripts/ui/renewal_inventory.gd")
	check(bag_view.contains("is_currency_name(item_name)") and bag_view.contains("UI.money_text(amount) if currency"), "renewal bag counts and tooltips of currencies use 만 units")
	print("KOREAN_AMOUNT_FORMAT_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
