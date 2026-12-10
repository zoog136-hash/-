extends SceneTree
## A floor drop made right after an in-session reload, before the original 523
## Land re-attaches, must land on the live field and stay collectable.
##
## _load_game -> _set_map activates the floor on the 523 host map id
## ("aden_world"); the 523 play mode resumes later (_restore_current523_aden_play,
## deferred) and activates the floor on the Land's own id ("m523_land_4"). A
## drop spawned in between was kept under "aden_world" and was never shown or
## collectable again on the live field (found by title523_main_test,
## 2026-12-10). The host Aden and Land 4 are the same original Land, so the
## play mode now adopts host-floor records onto Land 4 when it attaches
## (current523_aden_play_controller._adopt_host_floor).
##
## Checks on actual Main with the original pack: the live floor map id before
## the reload, a real floor drop (an original consumable with its
## NpcItemDropView proof, the record a kill places) made in the gap, then after
## the play mode re-attaches: the record's map id is the live floor's, its view
## is shown, the actual pickup grants it once, and the save keeps it under the
## live map. Without the pack it reports skipped.
##   godot --headless --path . --script res://tests/reload_drop_map_id_main_test.gd -- --source523-pack=<root>
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const ACQUIRE = preload("res://scripts/loot/source523_ground_acquisition.gd")
const HOST = preload("res://scripts/maps/current523_host.gd")
## Original consumables proven as monster drops (hud_pickup_nearby_test).
const FLOOR_CANDIDATES: Array[int] = [233, 887, 35201, 32422]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RELOAD_DROP_MAP_ID_FAIL ", label)
	return ok

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var text: String = FileAccess.get_file_as_string("res://scripts/maps/current523_aden_play_controller.gd")
	check(text.contains("func _adopt_host_floor(") and text.contains("_adopt_host_floor(world,field)"), "the 523 play mode adopts host-floor records when it attaches a Land")
	var ran: bool = PRESENCE.definitions()
	if ran: await _runtime()
	print("RELOAD_DROP_MAP_ID_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, ran, "reload floor drop on actual Main")))
	quit(0 if failures.is_empty() else 1)

## A monster drop entry of ItemClass `id` (normal bless, no quest) with the
## proof an original NpcItemDropView row gives.
func proven_entry(id: int) -> Dictionary:
	for row: Dictionary in DEF.related("NpcItemDropView","ItemClassID",id):
		var npc: Dictionary = DEF.row("NpcClass",int(row.get("NpcClassID",0)))
		if npc.is_empty(): continue
		D._current_source_document({"source_input_identity":DEF.identity(),"current_source_admitted":true,"source_npc_id":int(npc.ID),"source_sprite_id":npc.get("Sprite"),"source_desc_id":npc.get("DescId"),"source_name":npc.get("Name")})
		for drop: Variant in D.data().get("drops",{}).get(str(int(npc.ID)),[]):
			if not drop is Dictionary or int(drop.get("ItemClassID",0)) != id or int(drop.get("Bless",0)) != 1 or int(drop.get("RequiredQuestID",-1)) != 0: continue
			var item: Dictionary = D.variant_item(D.definition_id(str(id)).get("native_record",{}),1)
			item["source_m_item_id"] = id; item["bless_state"] = "normal"
			var proof: Dictionary = {"source_snapshot":"patch523","source_npc_id":int(npc.ID),"source_item_class_id":id,"bless_raw":1,"bless_state":"normal","required_quest_id":0,"source_rows":[drop.duplicate(true)],"selection_policy":"host_uniform_distinct_items_then_distinct_variants","quantity_policy":"host_one"}
			item["source_m_drop_proof"] = proof
			if ACQUIRE._proof_problem(item,proof,1).is_empty(): return {"item_name":str(item.name),"quantity":1,"item_record":item,"source_m_drop_proof":proof}
	return {}

func live_ready(w: Node, live: String) -> bool:
	return w.current523_aden_source_active() and str(w.ground_loot.current_map) == live

func _runtime() -> void:
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w)
	for i: int in 30: await process_frame
	if not check(QA.enter_game(w), "actual Main entry"): return
	await QA.wait_for_aden_source(self, w)
	w.save_timer = -100000
	w.field_population.set_process(false)
	w.player.set_auto_enabled(false)
	var live: String = str(w.ground_loot.current_map)
	evidence["live_map_before"] = live
	if not check(w.current523_aden_source_active() and live != HOST.MAP_ID, "the 523 play mode owns the live floor (%s)" % live): w.queue_free(); return
	var entry: Dictionary = {}
	for id: int in FLOOR_CANDIDATES:
		entry = proven_entry(id)
		if not entry.is_empty():
			evidence["floor_item_class_id"] = id
			break
	if not check(not entry.is_empty(), "an original floor drop entry"): w.queue_free(); return
	var item: String = str(entry.item_name)
	if not check(w._save_game(true) == OK, "real save before the reload"): w.queue_free(); return
	var before: int = int(w.inventory.get(item, 0))
	w._load_game(true)
	# The gap: the reload put the floor on the host map; the play mode resumes
	# deferred. A kill here places its drop exactly like this.
	evidence["gap_floor_map"] = str(w.ground_loot.current_map)
	var view: Button = w._spawn_ground_drop(item, w.player.global_position, 1, "reload-gap", D.ground_metadata(entry))
	if not check(view != null, "a floor drop is placed during the reload gap"): w.queue_free(); return
	var id: String = str(view.get_meta("id"))
	evidence["gap_record_map"] = str(w.ground_loot.records[id].map_id)
	var waited: int = 0
	while not live_ready(w, live) and waited < 900:
		await process_frame
		waited += 1
	evidence["reattach_frames"] = waited
	check(live_ready(w, live), "the 523 play mode re-attaches %s after the reload" % live)
	var record: Dictionary = w.ground_loot.records.get(id, {})
	evidence["record_map_after"] = str(record.get("map_id", "<missing>"))
	evidence["floor_map_after"] = str(w.ground_loot.current_map)
	check(not record.is_empty() and str(record.map_id) == str(w.ground_loot.current_map), "the gap drop belongs to the live floor (%s vs %s)" % [evidence.record_map_after, evidence.floor_map_after])
	var shown: Button = w.ground_loot.views.get(id)
	if not check(is_instance_valid(shown) and w.ground_loot.valid_view(shown), "the gap drop is shown on the live field"): w.queue_free(); return
	var saved_map: String = ""
	for row: Dictionary in w._ground_drops_snapshot():
		if str(row.get("id", "")) == id: saved_map = str(row.get("map_id", ""))
	check(saved_map == live, "the save keeps the gap drop under the live map (%s)" % saved_map)
	shown.set("visible_since", Time.get_ticks_msec() - 900)
	var spot: Array = record.position
	w.player.global_position = Vector2(float(spot[0]), float(spot[1]))
	check(w._collect_ground_drop(shown) and int(w.inventory.get(item, 0)) == before + 1 and not w.ground_loot.records.has(id), "the actual pickup grants the gap drop once")
	w.queue_free()
	await process_frame
