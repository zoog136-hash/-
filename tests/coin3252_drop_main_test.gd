extends SceneTree
## 마법인형 제작 코인 (ItemClass 3252) drops from its original NpcItemDropView
## rows. The catalog's record for 3252 is the exact original coin installed by
## native_card_acquisition (ItemClass.Name "[화폐] 마법인형 제작 코인"), and
## register_catalog keeps it rather than a second native record. The drop
## binding accepted only the native projection (another name), so every 3252
## row stayed "missing_current_native_record_projection" and the coin never
## dropped (1,416 rows on admitted NPCs, real 523 pack, 2026-12-10).
## Checks on actual Main with the original pack: every admitted NPC with a
## Bless 1 row of 3252 now has the coin as a currency candidate (row count
## before/after in evidence), and a rolled coin goes to the floor and its
## pickup joins the 마법인형 제작 코인 wallet (no "[화폐]" key).
##   godot --headless --path . --script res://tests/coin3252_drop_main_test.gd -- --source523-pack=<root>
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const COIN := 3252
const WALLET := "마법인형 제작 코인"
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("COIN3252_DROP_FAIL ", label)
	return ok

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var text: String = FileAccess.get_file_as_string("res://scripts/loot/patch523_monster_drops.gd")
	check(text.contains("static func _card_coin_owner(") and text.contains("not typed and not card_coin and not matches(item,current)"), "the drop binding accepts the exact card-acquisition coin record")
	var ran: bool = not SOURCE.not_installed()
	if ran: await _runtime()
	print("COIN3252_DROP_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, ran, "original 3252 drop rows on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _runtime() -> void:
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w)
	for i: int in 30: await process_frame
	if not check(QA.enter_game(w), "actual Main entry"): return
	await QA.wait_for_aden_source(self, w)
	w.save_timer = -100000
	w.field_population.set_process(false)
	w.player.set_auto_enabled(false)
	w._clear_monsters()
	w._clear_drops()
	var catalog: Variant = w.patch523_npc_spells.catalog
	var npcs: Dictionary = {}
	var table_rows: int = 0
	for row: Dictionary in SOURCE.rows("NpcItemDropView"):
		if int(row.ItemClassID) != COIN: continue
		table_rows += 1
		if int(row.Bless) == 1 and int(row.RequiredQuestID) == 0: npcs[int(row.NpcClassID)] = int(npcs.get(int(row.NpcClassID), 0)) + 1
	var admitted: int = 0
	var bound_rows: int = 0
	var admitted_rows: int = 0
	var missing: Array = []
	var sample: Dictionary = {}
	var sample_identity: Dictionary = {}
	for npc_id: int in npcs:
		var record: Dictionary = w.BASE508.npc_record(npc_id, {"is_boss":false,"atk":8,"speed":70.0,"drop":[]})
		var projected: Variant = catalog.project_actor_record(record)
		if projected is Dictionary: record = projected
		var identity: Dictionary = DROPS.identity(record, catalog)
		if not DROPS.native(identity) or identity.get("current_source_admitted") != true: continue
		identity["source_clock_offset_minutes"] = 540
		var groups: Dictionary = DROPS.candidates(identity, w.loot_catalog, true)
		if DROPS.diagnostics.get("status") == "current523_drop_input_unavailable": continue
		admitted += 1
		admitted_rows += int(npcs[npc_id])
		var group: Dictionary = groups.get(str(COIN), {})
		if not group.is_empty() and group.kind == "currency" and (group.variants as Dictionary).has("1:0"):
			bound_rows += int(npcs[npc_id])
			if sample.is_empty(): sample = {str(COIN):group}; sample_identity = identity
		elif missing.size() < 10: missing.append(npc_id)
	evidence["rows"] = {"table_rows":table_rows, "bless1_npcs":npcs.size(), "admitted_npcs":admitted, "admitted_bless1_rows":admitted_rows, "bound_bless1_rows":bound_rows, "missing_npcs":missing}
	check(admitted > 0 and bound_rows == admitted_rows, "every admitted NPC's Bless 1 coin row is a drop candidate (%d of %d rows; missing %s)" % [bound_rows, admitted_rows, str(missing)])
	if not check(not sample.is_empty(), "a coin candidate group"): return
	var rng := RandomNumberGenerator.new(); rng.seed = 3252
	var entry: Dictionary = DROPS.pick(sample, "currency", "", rng)
	check(not entry.is_empty() and int(entry.get("source_m_drop_proof", {}).get("source_item_class_id", -1)) == COIN, "the coin is picked with its drop proof")
	if entry.is_empty(): return
	var before: int = int(w.inventory.get(WALLET, 0))
	var view: Button = w._spawn_ground_drop(str(entry.item_name), w.player.global_position, 1, "coin3252", DROPS.ground_metadata(entry))
	check(view != null and int(w.inventory.get(WALLET, 0)) == before, "the coin lands on the floor before ownership")
	if view == null: return
	view.set("visible_since", Time.get_ticks_msec() - 900)
	check(w._collect_ground_drop(view), "the coin is picked up")
	evidence["wallet"] = {"before":before, "after":int(w.inventory.get(WALLET, 0)), "item_name":str(entry.item_name)}
	check(int(w.inventory.get(WALLET, 0)) == before + 1, "the pickup joins the 마법인형 제작 코인 wallet")
	check(not w.inventory.has("[화폐] " + WALLET) or int(w.inventory.get("[화폐] " + WALLET, 0)) == 0, "no second [화폐] key")
	w.queue_free()
	await process_frame
