extends SceneTree
## 아이템 컬렉션 등록: a card that completes no collection gives no stat, so the
## bag is published without deriving every stat again (phone 523.2576: 231 ms
## of stats after each registration). The card that completes the collection
## publishes everything and its effect counts.
## Actual Main with the 523 pack: what the HUD holds after each registration is
## what a full publish gives. Without the pack nothing runs (skipped marker).
const MARK := "ITEM_BOOK_REGISTER_PUBLISH_RESULT"
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const ORIGIN := {"kind": "twilight_debug_catalog", "initial_level_origin": "twilight_debug_default_zero"}
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var w: Node
var book: Variant

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ITEM_BOOK_REGISTER_PUBLISH_FAIL: ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	if PRESENCE.definitions(): await on_main()
	print(MARK, " ", JSON.stringify(PRESENCE.skipped({"checks": checks, "failures": failures, "evidence": evidence}, evidence.has("collection"), "registrations on actual Main")))
	quit(0 if failures.is_empty() else 1)

## A collection of two to four cards that plain copies of its items complete.
func prepare_collection() -> Dictionary:
	for raw: Dictionary in book.source.tab_rows("Btn_All"):
		if raw.cards.size() < 2 or raw.cards.size() > 4 or book.source.effects_of(str(raw.id)).is_empty(): continue
		if raw.cards.any(func(card: Dictionary) -> bool: return card.items.is_empty() or int(card.items[0].enchant) != 0 or int(card.items[0].amount) != 1): continue
		if book.stat_key(book.source.effects_of(str(raw.id))[0]).is_empty(): continue
		var granted: bool = true
		for card: Dictionary in raw.cards: granted = INV.commit(w, [{"item_class_id": int(card.items[0].item_class_id), "amount": 1, "bless_raw": maxi(1, int(card.items[0].bless)), "enchant": 0}], ORIGIN) and granted
		if granted and raw.cards.all(func(card: Dictionary) -> bool: return book.quote(str(raw.id), str(card.id)).get("ok", false)): return raw
	return {}

## The state the HUD holds, without what a publish may hold in another object.
func shown() -> Dictionary:
	var state: Dictionary = w.hud.character_state.duplicate()
	state["bag"] = w.hud.lineage_inventory_ui.inventory.duplicate()
	return state

func differences(a: Dictionary, b: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for key: Variant in a:
		if not b.has(key) or a[key] != b[key]: out.append("%s: %s / %s" % [key, str(a[key]).left(60), str(b.get(key)).left(60)])
	for key: Variant in b:
		if not a.has(key): out.append("%s only after" % key)
	return out

func on_main() -> void:
	w = load("res://Main.tscn").instantiate()
	root.add_child(w); current_scene = w; w.save_timer = -100000
	if not check(QA.enter_game(w, "기사"), "actual Main"): return
	w.set_process(false)
	for i: int in 10: await process_frame
	w.level = 90
	book = w.item_book523
	if not check(book.ready(), "the collection tables are read"): return
	var raw: Dictionary = prepare_collection()
	if not check(not raw.is_empty(), "a collection can be completed from the bag"): return
	var cid: String = str(raw.id)
	w._update_hud("test")
	evidence["collection"] = [cid, str(book.source.collection(cid).name), raw.cards.size()]
	var key: String = book.stat_key(book.source.effects_of(cid)[0])
	var start: float = float(w.equipment_collections.totals.get(key, 0.0))
	var times: Array = []
	for index: int in raw.cards.size():
		var last: bool = index == raw.cards.size() - 1
		var full: int = w.hud_publish_counts.full
		var bag: int = w.hud_publish_counts.bag_changes
		var started: int = Time.get_ticks_usec()
		var result: Dictionary = book.execute(cid, str(raw.cards[index].id), int(book.state.revision))
		times.append((Time.get_ticks_usec() - started) / 1000.0)
		check(result.get("ok", false) and book.complete(cid) == last, "card %d of %d is registered: %s" % [index + 1, raw.cards.size(), str(result.get("message", ""))])
		if last: check(w.hud_publish_counts.full > full, "the completed collection publishes the stats")
		else: check(w.hud_publish_counts.full == full and w.hud_publish_counts.bag_changes == bag + 1, "card %d: only the bag is published" % (index + 1))
		check(is_equal_approx(float(w.equipment_collections.totals.get(key, 0.0)), start) != last, "card %d: %s counts only when complete" % [index + 1, key])
		var held: Dictionary = shown()
		w._update_hud("test")
		var other: Array[String] = differences(held, shown())
		check(other.is_empty(), "card %d: the HUD holds what a full publish gives: %s" % [index + 1, str(other)])
	evidence["ms"] = times
	w.queue_free()
	for i: int in 3: await process_frame
