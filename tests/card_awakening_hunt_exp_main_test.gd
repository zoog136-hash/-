extends SceneTree
## A kill's experience on a worn card's awakened skill (user report 2026-12-31,
## phone records 12-28: 0.2-0.5 s for each kill): the worn, card and collection
## values are added up again only when the skill gains a level; the sums, the
## experience and the save are the same as with a full recount.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const Growth = preload("res://scripts/cards/skill_awakening_growth.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("CARD_AWAKENING_HUNT_FAIL: ", label)

func _initialize() -> void: run.call_deferred()

func finish() -> void:
	print("CARD_AWAKENING_HUNT_RESULT ", JSON.stringify(PRESENCE.skipped({"checks": checks, "failures": failures}, checks > 0, "awakened cards on actual Main")))
	quit(0 if failures.is_empty() else 1)

## Everything a kill or a hit reads from the worn records.
func sums(world: Node) -> Array:
	return [world._all_equipped_records().duplicate(true), world._effective_max_hp(), world._blessing_consumption_reduction_percent(), world._experience_multiplier(), world.skill_awakening.bonus_records()]

## With many awakened cards a kill checks the ones it changed; the state, the
## answer and a refusal are those of checking every card.
func many_cards(world: Node, service: Variant, worn: Array[String]) -> void:
	var state: Dictionary = service.export_state()
	for category: String in ["변신", "마법인형"]:
		for record: Dictionary in world.catalog_db.get(category, []):
			var id: String = world.CARD_DRAW_FUSION.card_id(record)
			if state.cards.size() >= 40 or state.cards.has(id) or not service.core.cards.has(id) or not service.core.eligibility(id).ok or service.core.candidates(id).is_empty(): continue
			state.cards[id] = {"spell_id": service.core.candidates(id)[0].spell_id, "level": 3, "experience": str(int(service.core.profile(id, 2).experience_row.CumExp))}
	check(state.cards.size() >= 20 and service.core.validate_state(state).is_empty(), "%d awakened cards" % state.cards.size())
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var amounts: Array = range(60).map(func(turn: int) -> int: return [0, 1, random.randi_range(1, 5000), random.randi_range(1, 50000000) * 1000, 1 << 44][turn % 5])
	var results: Array = []
	var times: Array = []
	for every: bool in [true, false]:
		service.changed_cards_only = not every
		service.progress = state.duplicate(true)
		var answers: Array = []
		var started: int = Time.get_ticks_usec()
		for amount: int in amounts: answers.append(service.on_hunt_experience(amount))
		times.append((Time.get_ticks_usec() - started) / 1000.0 / amounts.size())
		results.append(var_to_bytes([answers, service.export_state()]))
	check(results[0] == results[1], "sixty kills give the same states and answers either way")
	check(int(service.progress.cards[worn[0]].level) > 5, "with new levels among them: %d" % int(service.progress.cards[worn[0]].level))
	print("CARD_AWAKENING_HUNT_BENCH ", JSON.stringify({"cards": state.cards.size(), "every_card_ms": times[0], "changed_cards_ms": times[1]}))

func run() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for turn: int in 10: await process_frame
	var service: Variant = world.skill_awakening
	if not service.problem.is_empty():
		print("CARD_AWAKENING_HUNT needs the original definitions: ", service.problem)
		world.queue_free()
		await process_frame
		finish()
		return
	QA.enter_game(world, "요정")
	world.deferred_save_enabled = false
	service._context()
	var worn: Array[String] = []
	var state: Dictionary = service.progress.duplicate(true)
	for category: String in ["변신", "마법인형"]:
		for record: Dictionary in world.catalog_db.get(category, []):
			var id: String = world.CARD_DRAW_FUSION.card_id(record)
			if not service.core.cards.has(id) or not service.core.eligibility(id).ok or service.core.candidates(id).is_empty(): continue
			world.card_draw_fusion.owned[category][id] = true
			world.equipped_catalog[category] = record.duplicate(true)
			state.cards[id] = {"spell_id": service.core.candidates(id)[0].spell_id, "level": 5, "experience": str(int(service.core.profile(id, 4).experience_row.CumExp)), "kept": {"by": "hand"}}
			worn.append(id)
			break
	check(worn.size() == 2 and service.core.validate_state(state).is_empty(), "a transformation and a doll with an awakened skill: %s" % [worn])
	service.progress = state
	service._has_cache = false
	world._invalidate_equipment_static()
	var before: Array = sums(world)
	var rebuilds: int = world.equipment_record_rebuilds
	var shadow: Dictionary = service.export_state()
	for kill: int in 5:
		var hunted: Dictionary = service.on_hunt_experience(7 + kill)
		shadow = Growth.prepare_hunt(service.core, shadow, world.card_draw_fusion.owned, world.equipped_catalog, 7 + kill).state
		check(bool(hunted.changed) and hunted.grants.size() == 2 and service.progress == shadow, "kill %d gives both cards its experience, as with the full checks" % kill)
	check(not world.equipment_records_dirty and world.equipment_record_rebuilds == rebuilds, "experience alone adds nothing up again")
	var kept: Array = sums(world)
	world._invalidate_equipment_static()
	check(kept == before and sums(world) == kept, "and a full recount gives the same")
	# One point short of the next level, then the kill that reaches it.
	var short: Dictionary = service.export_state()
	for id: String in worn: short.cards[id].experience = str(int(service.core.profile(id, 5).experience_row.CumExp) - 1)
	service.progress = short
	service._has_cache = false
	world._invalidate_equipment_static()
	var low: Array = sums(world)
	var raised: Dictionary = service.on_hunt_experience(1)
	check(raised.grants.all(func(grant: Dictionary) -> bool: return int(grant.levels_gained) == 1) and world.equipment_records_dirty, "a new level marks the records")
	var high: Array = sums(world)
	world._invalidate_equipment_static()
	check(high == sums(world) and high[4] != low[4] and int(high[4][0].hpFlat) == int(service.core.profile(worn[0], 6).hp), "its HP counts at once: %s -> %s" % [low[4], high[4]])
	# A state from elsewhere is checked before it grows.
	var broken: Dictionary = service.export_state()
	broken.cards[worn[0]].experience = "07"
	service.progress = broken
	check(service.on_hunt_experience(3).get("code") == "invalid_state" and is_same(service.progress, broken), "a damaged state is refused, not continued")
	service.progress = shadow
	var amount: int = int(shadow.cards[worn[0]].experience)
	check(service.on_hunt_experience(9).changed and int(service.progress.cards[worn[0]].experience) == amount + 9 and service.export_state().cards[worn[0]].kept == {"by": "hand"}, "and a good one goes on, its other fields kept")
	many_cards(world, service, worn)
	world.queue_free()
	await process_frame
	finish()
