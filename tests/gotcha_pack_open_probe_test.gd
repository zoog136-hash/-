extends SceneTree
## Pack-only (prints GOTCHA_OPEN_* lines; skips cleanly without the pack).
##
## 2026-12-10 probe on the original pack (market_package_visibility_probe_test,
## bag use through world._on_inventory_item_activated, 4 frames, no window
## closed between boxes):
##  - 원본#176972 "스킬 카드 뽑기팩 (기사)": the first use was debited with no
##    bag or 변신/마법인형/성물 card change, the second stayed with no message;
##  - 원본#326813 "신비한 변신 뽑기팩": stayed in the bag; its spec entries all
##    read item_class_id 0.
## What the code does (scripts/shop/source523_cash_packages.gd _gotcha):
##  - a skill card draw (BuffCard deck 41) is credited to the skill card deck
##    (skill_cards523 state.owned, saved with the debit) and shown in the
##    original 카드 뽑기 window; it never touches the bag or card_draw_fusion;
##  - a 변신/마법인형/성물 draw entry is the BuffCard id ("card_id") and its
##    item_class_id is 0 by design (no ItemClass is given: open() routes it on
##    card_id to card_draw_fusion);
##  - while that window is open every draw (cash pack or the shared inventory
##    ticket) is refused and kept; the refusal went through show_message,
##    which the open window holds like a grant line, so nothing was shown.
##    It is now shown over the window (hud.show_reveal_refusal).
## This test, on actual Main (기사), for each pack: the original spec, the
## owner the bag uses, the first use (what it credits and where), a second use
## while the result is open (kept, message shown), then the window closed and
## a third use. Draw entries whose BuffCard has no single catalog card are
## listed as "미해석" (unresolved), never guessed.
##   TWILIGHT_SOURCE_MAP_PACK=<pack> XDG_DATA_HOME=<fresh dir> godot --headless \
##     --path <staged repo> -s res://tests/gotcha_pack_open_probe_test.gd
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const CASH = preload("res://scripts/shop/source523_cash_packages.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const PACKS: Array[int] = [176972, 326813]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var w: Node
var hud: Node

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		failures.append(note)
		printerr("GOTCHA_OPEN_FAIL: ", note)
	return ok

func frames(n: int = 4) -> void:
	for i: int in n: await process_frame

func skill_total() -> int:
	var total: int = 0
	var owned: Dictionary = w.skill_cards523.state.get("owned", {})
	for key: String in owned: total += int(owned[key])
	return total

func card_total() -> int:
	var total: int = 0
	for category: String in CASH.CARD_CATEGORIES.values():
		total += w.card_draw_fusion.owned.get(category, {}).size()
		for value: Variant in w.card_draw_fusion.spare.get(category, {}).values(): total += int(value)
	return total

func gacha_window() -> RefCounted:
	var controller: Variant = hud.get("original_main_ui_controller")
	if not is_instance_valid(controller) or not controller.has_method("feature_window"): return null
	return controller.feature_window("card_gacha_result")

func reveal_open() -> bool:
	return hud.has_method("is_card_reveal_busy") and hud.is_card_reveal_busy()

func close_reveal() -> void:
	var window: RefCounted = gacha_window()
	if window != null and window.is_open(): window.close()
	await frames(4)

## The original spec of one pack, with every draw entry's owner.
func spec_line(id: int) -> Dictionary:
	var spec: Dictionary = CASH.definition(id)
	var line: Dictionary = {"id":id, "name":CASH.label(id), "bonus_keys":CASH.bonus_values(id).keys(), "kind":str(spec.get("kind", "")),
		"market_purchase_id":int(spec.get("market_purchase_id", 0))}
	var draws: Array = []
	var spell: int = 0
	var cards: int = 0
	var items: int = 0
	var decks: Dictionary = {}
	var unresolved: Array = []
	var other_class: Array = []
	var class_id: int = CASH.current_class(w)
	for draw: Dictionary in spec.get("draws", []):
		draws.append({"gotcha_class_id":int(draw.gotcha_class_id), "count":int(draw.count), "total":int(draw.total), "entries":draw.entries.size()})
		for entry: Dictionary in draw.entries:
			var spell_id: int = int(entry.get("spell_card_id", 0))
			var card_id: int = int(entry.get("card_id", 0))
			if spell_id > 0:
				spell += 1
				decks[CASH.SPELL_DECK] = int(decks.get(CASH.SPELL_DECK, 0)) + 1
				if not CASH.skill_draw_allows_class(SOURCE.row("BuffCard", spell_id), class_id): other_class.append(spell_id)
			elif card_id > 0:
				cards += 1
				var deck: int = int(SOURCE.row("BuffCard", card_id).get("BuffCardDeckID", 0))
				decks[deck] = int(decks.get(deck, 0)) + 1
				if CASH._card_target(w, card_id).is_empty(): unresolved.append(card_id)
			else: items += 1
	line.merge({"draws":draws, "spell_entries":spell, "card_entries":cards, "item_entries":items, "decks":decks,
		"bonus_draws":CASH.gotcha_bonus_draws(spec), "미해석_card_ids":unresolved, "other_class_spell_ids":other_class})
	return line

## The bag key the game holds the pack under: the shared native draw ticket
## when both original owners agree (shared_draw_pack), else the cash box.
func grant(id: int) -> Dictionary:
	var shared: Dictionary = CASH.shared_draw_pack(w, id)
	if not shared.is_empty():
		var staged: Dictionary = SUPPLY.stage(w, [{"item_class_id":id, "amount":3, "bless_raw":1, "enchant":0}], {"kind":"isolated_fixture"})
		if not staged.get("ok", false): return {"owner":"native_ticket", "error":str(staged.get("error", "stage"))}
		w.inventory = staged.overrides.inventory
		w.item_instances = staged.overrides.item_instances
		return {"owner":"native_ticket", "key":str(shared.name), "sourceId":str(shared.get("sourceId", ""))}
	var box: Dictionary = CASH.box_record(w, id)
	if box.is_empty(): return {"owner":"cash_box", "error":"no box record"}
	w.inventory[str(box.name)] = int(w.inventory.get(str(box.name), 0)) + 3
	return {"owner":"cash_box", "key":str(box.name), "sourceId":str(box.get("sourceId", ""))}

func use(key: String, step: String) -> Dictionary:
	var before: int = int(w.inventory.get(key, 0))
	var bag_before: Dictionary = w.inventory.duplicate()
	var skills_before: int = skill_total()
	var cards_before: int = card_total()
	var was_open: bool = reveal_open()
	hud.message_label.text = ""
	w.item_use_cooldowns = {}
	w._on_inventory_item_activated(key)
	await frames(4)
	var gained: Dictionary = {}
	for name: Variant in w.inventory:
		if str(name) == key: continue
		var delta: int = int(w.inventory[name]) - int(bag_before.get(name, 0))
		if delta > 0: gained[str(name)] = delta
	var window: RefCounted = gacha_window()
	var result: Dictionary = {"step":step, "key":key, "reveal_open_before":was_open, "debited":before - int(w.inventory.get(key, 0)),
		"skill_deck_cards":skill_total() - skills_before, "collection_cards":card_total() - cards_before, "bag_gained":gained,
		"message":str(hud.message_label.text), "reveal_open_after":reveal_open(),
		"window_results":window.results.size() if window != null and window.is_open() else 0}
	print("GOTCHA_OPEN_USE ", JSON.stringify(result))
	return result

func pack(id: int) -> void:
	await close_reveal()
	var line: Dictionary = spec_line(id)
	print("GOTCHA_OPEN_SPEC ", JSON.stringify(line))
	evidence[str(id)] = {"spec":line}
	if not check(line.kind == "gotcha", "#%d is an original draw pack (%s)" % [id, line.kind]): return
	check((line["미해석_card_ids"] as Array).is_empty(), "#%d: every 변신/마법인형/성물 entry names one catalog card (미해석 %s)" % [id, str(line["미해석_card_ids"])])
	var held: Dictionary = grant(id)
	print("GOTCHA_OPEN_OWNER ", JSON.stringify({"id":id, "owner":held}))
	evidence[str(id)]["owner"] = held
	if not check(not str(held.get("key", "")).is_empty(), "#%d is granted to the bag: %s" % [id, str(held)]): return
	var key: String = str(held.key)
	var first: Dictionary = await use(key, "first")
	var credited: int = int(first.skill_deck_cards) + int(first.collection_cards)
	check(int(first.debited) == 1 and credited > 0, "#%d: the first use debits one pack and credits its cards (%s)" % [id, JSON.stringify(first)])
	if int(line.spell_entries) > 0: check(int(first.skill_deck_cards) > 0 and first.bag_gained.is_empty(), "#%d: skill cards go to the skill card deck, not the bag" % id)
	if int(line.card_entries) > 0: check(int(first.collection_cards) > 0, "#%d: transform/doll/relic cards go to the card collection" % id)
	var second: Dictionary = await use(key, "second_result_open")
	if first.reveal_open_after:
		check(int(second.debited) == 0 and not str(second.message).is_empty(), "#%d: a use while the result is open is kept with a shown refusal (%s)" % [id, JSON.stringify(second)])
	await close_reveal()
	var third: Dictionary = await use(key, "third_after_close")
	check(int(third.debited) == 1, "#%d: after the result is closed the next pack opens (%s)" % [id, JSON.stringify(third)])
	await close_reveal()
	evidence[str(id)]["uses"] = [first, second, third]

func run() -> void:
	var ran: bool = not SOURCE.not_installed()
	if ran:
		root.size = Vector2i(1280, 720)
		w = load("res://Main.tscn").instantiate()
		root.add_child(w)
		hud = w.hud
		w.set_process(false)
		w.save_timer = -100000
		if check(QA.enter_game(w, "기사"), "actual Main starts the knight"):
			await frames(6)
			if w.get("player") != null: w.player.set_physics_process(false)
			for id: int in PACKS: await pack(id)
		w.queue_free()
		await frames()
	else:
		print("GOTCHA_OPEN_SKIPPED original 523 pack not installed")
	print("GOTCHA_OPEN_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, ran, "original 523 draw packs on actual Main")))
	quit(0 if failures.is_empty() else 1)
