extends SceneTree
## User 523.1719: 상급 변신 뽑기 11회 bought in the 유료 상점 showed ten cards,
## then (after closing that page) one more: "10개 돌리고 닫고 1개 더". The
## original MarketPurchase 1331 / 57263 is titled "상급 변신 뽑기 11회" with one
## MarketProduct (Unit 35, GotChaClass 121, Amount 10); the shop adds the
## named 11th draw (_named_bonus_draw). That draw is the bonus card, as the
## 11th of a 10-card 뽑기팩 used from the bag (신비팩): BM_Gacha deals it into
## its bonus cell Card_10 beside the ten, in one reveal.
## Without arguments: the named draw is marked bonus and an 11-card result
## with that bonus last is one page. -- --source523-pack=<pack>: actual Main
## buys offer 1331 and the result window shows all 11 on one page.
const RUNTIME = preload("res://scripts/shop/source523_shop_runtime.gd")
const GACHA = preload("res://scripts/ui/original_ui/source_main_card_gacha_window.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const OFFER: int = 1331
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SHOP_DRAW_BONUS_FAIL: ", label)
	return ok

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var eleven: Array = [{"product_id": 1, "pool_id": 121, "count": 10}]
	RUNTIME._named_bonus_draw("상급 변신 뽑기 11회", eleven, 1)
	check(eleven.size() == 2 and int(eleven[1].count) == 1 and bool(eleven[1].get("bonus", false)), "the named 11th draw is the bonus card: " + str(eleven))
	var one: Array = [{"product_id": 1, "pool_id": 81, "count": 1}]
	RUNTIME._named_bonus_draw("상급 변신 뽑기 1회", one, 1)
	check(one.size() == 1, "1회 has no bonus")
	var window = GACHA.new()
	window.category = "변신"
	for index: int in range(11):
		window.results.append({"name": "카드 %d" % index, "grade": "일반", "bonus": index == 10})
	check(window.has_bonus() and window.pages() == 1 and window.page_cells().size() == 11, "ten cards and the bonus in one reveal")
	var ran: bool = false
	for argument: String in OS.get_cmdline_user_args(): ran = ran or argument.begins_with("--source523-pack=")
	if ran: await _live()
	print("SHOP_DRAW_BONUS_RESULT " + JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, ran, "actual Main shop draw 1331")))
	quit(0 if failures.is_empty() else 1)

func _live() -> void:
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w); current_scene = w; w.save_timer = -100000
	if not check(QA.enter_game(w), "actual Main entered"): return
	for i: int in range(30): await process_frame
	w.inventory["다이아"] = 1000000
	var bought: Dictionary = w.source_shop.buy(OFFER, 1)
	evidence["buy"] = str(bought.get("reason", bought.get("message", ""))).left(120)
	if not check(bought.get("ok", false), "offer 1331 (상급 변신 뽑기 11회) is bought: " + str(evidence.buy)): return
	for i: int in range(10): await process_frame
	var reveal: RefCounted = w.hud.original_main_ui_controller.feature_window("card_gacha_result")
	if not check(reveal != null and reveal.is_open(), "the original result window opens"): return
	evidence["results"] = reveal.results.size()
	evidence["pages"] = reveal.pages()
	check(reveal.results.size() == 11 and reveal.has_bonus() and reveal.pages() == 1, "all 11 cards in one reveal, the 11th in the bonus cell: %d results, %d pages" % [reveal.results.size(), reveal.pages()])
	reveal.close()
	w.queue_free()
	for i: int in range(2): await process_frame
