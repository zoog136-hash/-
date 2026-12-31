extends SceneTree
## What a dead boss left on the floor can still be taken after the app was
## restarted. The rows of a monster are read when it appears; a boss that is
## away for days had none after a restart, and its original drops were refused
## ("원본 드랍 몬스터 제공 조건 확인 필요") until they vanished.
##
## Actual Main with the original pack: drops of a tower boss and a master boss,
## read as at their death; then what the app holds of every monster is emptied,
## as at a start. Each piece is granted once by the actual pickup. A changed
## row, another monster's row and an unknown monster stay refused. Without the
## pack it reports skipped.
##   godot --headless --path . --script res://tests/ground_drop_after_restart_main_test.gd -- --source523-pack=<root>
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const ACQUIRE = preload("res://scripts/loot/source523_ground_acquisition.gd")
## 왜곡의 제니스 퀸 (tower), 76822 (master dungeon).
const BOSSES: Array[int] = [17152, 76822]
const PIECES: int = 6
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var world: Node

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("GROUND_DROP_AFTER_RESTART_FAIL ", label)
	return ok

func _initialize() -> void: call_deferred("run")

func run() -> void:
	check(ACQUIRE._proof_problem({}, {}, 1) != "", "a record without a proof is refused")
	var ran: bool = PRESENCE.definitions()
	if ran: await _runtime()
	print("GROUND_DROP_AFTER_RESTART_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, ran, "floor drops of a boss after a restart on actual Main")))
	quit(0 if failures.is_empty() else 1)

## Floor entries of `boss` with the proof its death gives them.
func left_by(boss: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var npc: Dictionary = ROWS.row("NpcClass", boss)
	D._current_source_document({"source_input_identity":ROWS.identity(), "current_source_admitted":true, "source_npc_id":boss, "source_sprite_id":npc.get("Sprite"), "source_desc_id":npc.get("DescId"), "source_name":npc.get("Name")})
	var seen: Dictionary = {}
	for row: Dictionary in D.data().get("drops", {}).get(str(boss), []):
		var id: int = int(row.ItemClassID)
		if out.size() >= PIECES or seen.has(id) or int(row.RequiredQuestID) != 0 or int(row.Bless) not in [1, 2, 3]: continue
		seen[id] = true
		var item: Dictionary = D.variant_item(D.definition_id(str(id)).get("native_record", {}), int(row.Bless))
		if item.is_empty(): continue
		item["source_m_item_id"] = id
		item["bless_state"] = ["normal", "blessed", "cursed"][int(row.Bless) - 1]
		var proof: Dictionary = {"source_snapshot":"patch523", "source_npc_id":boss, "source_item_class_id":id, "bless_raw":int(row.Bless), "bless_state":item.bless_state, "required_quest_id":0, "source_rows":[row.duplicate(true)], "selection_policy":"host_uniform_distinct_items_then_distinct_variants", "quantity_policy":"host_one"}
		item["source_m_drop_proof"] = proof
		if ACQUIRE._proof_problem(item, proof, 1).is_empty(): out.append({"item_name":str(item.name), "quantity":1, "item_record":item, "source_m_drop_proof":proof})
	return out

## What is held of the monsters since the start of the app, gone.
func restarted() -> void:
	for held: Dictionary in [D._current_reference_data, D._current_documents, D._current_resolved, D._current_drop_positions]: held.clear()

func _runtime() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for i: int in 30: await process_frame
	if not check(QA.enter_game(world), "actual Main entry"): return
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -100000
	world.field_population.set_process(false)
	world.player.set_auto_enabled(false)
	for boss: int in BOSSES:
		var entries: Array[Dictionary] = left_by(boss)
		if not check(entries.size() >= 3, "%d leaves original pieces: %d" % [boss, entries.size()]): continue
		# The save keeps them as JSON.
		entries.assign(ROWS.normalize_loaded_integers(JSON.parse_string(JSON.stringify(entries))))
		var taken: int = 0
		for entry: Dictionary in entries:
			restarted()
			check(not D.data().npcs.has(str(boss)), "%d is not read after the start" % boss)
			var view: Button = world._spawn_ground_drop(str(entry.item_name), world.player.global_position, 1, "restart", D.ground_metadata(entry))
			if not check(view != null, "%s lies on the floor" % entry.item_name): continue
			var id: String = str(view.get_meta("id"))
			view.set("visible_since", Time.get_ticks_msec() - 900)
			var spot: Array = world.ground_loot.records[id].position
			world.player.global_position = Vector2(spot[0], spot[1])
			var before: Array = owned()
			restarted()
			world.hud.message_label.text = ""
			var ok: bool = world._collect_ground_drop(view)
			check(ok and not world.ground_loot.records.has(id) and owned() != before, "%d: %s is taken after a restart (%s)" % [boss, entry.item_name, world.hud.message_label.text])
			taken += int(ok)
		evidence[str(boss)] = [entries.size(), taken]
		refused(boss, entries[0])
	world.queue_free()
	await process_frame

## A coin joins its wallet, under another name than the piece on the floor.
func owned() -> Array: return [world.inventory.duplicate(), world.item_instances.size(), world.gold]

## The answer after a restart is the one of the session of the kill.
func refused(boss: int, entry: Dictionary) -> void:
	for kind: String in ["item of the row", "position of the row", "unknown row", "another monster", "unknown monster"]:
		var proof: Dictionary = entry.source_m_drop_proof.duplicate(true)
		match kind:
			"item of the row": proof.source_rows[0].ItemClassID += 1
			"position of the row": proof.source_rows[0].source_row_1based += 1
			"unknown row": proof.source_rows[0].ID = 9007199254740000
			"another monster": proof.source_npc_id = BOSSES[0] if boss != BOSSES[0] else BOSSES[1]
			"unknown monster": proof.source_npc_id = 999999999
		restarted()
		var after: String = ACQUIRE._proof_problem(entry.item_record, proof, 1)
		check(not after.is_empty(), "%d: %s changed is refused: %s" % [boss, kind, after])
