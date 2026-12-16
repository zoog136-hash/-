extends SceneTree
## Phone 2026-12-08: 아이템 컬렉션 → 던전 → 일반 → "또 다른 균열" (0/1) said
## "등록할 아이템이 없습니다: 이계의 파편 x5000" with 이계의 파편 in the bag,
## and the bag showed one item in two slots. With the original 523 pack the
## cause is in actual Main: the test 도감 grant put the legacy name-catalog row
## "이계의 파편" (inven 182244) in the bag as a bare name balance. It is
## exactly 523 ItemClass #182244 (the card's only alternative), but the legacy
## migration skipped it (it has an original icon route), so collections,
## crafting and stacking saw another key.
## Scene, through actual Main with the pack:
## 1. an already-migrated save (marker schema 2) holding the bare balance next
##    to a 523 stack loads as one 523 item: one bag key, one receipted stack
##    after the fold, the bare key and its quickslot reference renamed;
## 2. the card quotes and registers 5000 from it (the reported refusal);
## 3. the 도감 test grant now gives the 523 item itself;
## 4. a save without the bare key is untouched by the twin pass;
## 5. (user "쌍둥이 552종은 삭제해"; #1513 deleted catalog_v19) no legacy twin row
##    or twin map entry is left.
## Without the pack: SKIPPED (not a pass for the phone scene).
const QA=preload("res://tests/qa_class_selection.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const MIG=preload("res://scripts/loot/legacy_item_migration523.gd")
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const INVENTORY=preload("res://scripts/loot/patch523_item_inventory.gd")
const ORIGIN={"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}
const SHARD: int=182244
const COLLECTION: String="30364"
const CARD: String="83224"
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func _initialize() -> void:_run.call_deferred()

func ck(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("LEGACY_TWIN_COLLECTION_FAIL ",label)
	return ok

func finish(skipped: bool=false) -> void:
	print("LEGACY_TWIN_COLLECTION_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence,"skipped":skipped}))
	quit(0 if failures.is_empty() else 1)

func held(w: Node, needle: String) -> Array:
	var out: Array=[]
	for key: Variant in w.inventory:
		if str(key).begins_with(needle):out.append([str(key),int(w.inventory[key])])
	return out

func stacks(w: Node, name_value: String) -> Array:
	var out: Array=[]
	for uid: Variant in w.item_instances:
		var entry: Variant=w.item_instances[uid]
		if entry is Dictionary and entry.get("name")==name_value:out.append(int(entry.get(STACK.QUANTITY,1)))
	return out

func _run() -> void:
	if SOURCE.not_installed():
		await _compare_main()
		print("LEGACY_TWIN_COLLECTION SKIPPED: run with --source523-pack=<root>")
		finish(true)
		return
	var w: Node=load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer=-100000
	if not ck(QA.enter_game(w),"actual Main entry"):
		finish();return
	w.field_population.set_process(false); w.player.set_physics_process(false); w.player.auto_enabled=false
	# A shared profile may hold a dead hunter (its pending death blocks saves).
	if w.death_recovery.blocked(): w.death_recovery.resurrect()
	if "--compare-native-twins" in OS.get_cmdline_user_args():
		_compare_installed(w)
	var native: Dictionary=w._catalog_item_from_source_id("m523:item:%d" % SHARD)
	var native_name: String=str(native.get("name",""))
	ck(native_name=="이계의 파편 · 원본#%d" % SHARD,"the 523 item: "+native_name)
	# Original 523 only (#1513, 2026-12-09): the twin rows were Inven
	# catalog_v19 rows (source "inven"); with catalog_v19 deleted there is no
	# legacy row, so the bare name is no twin and no catalog record at all.
	ck(MIG.native_twin_id(w,"이계의 파편")==0 and w._find_catalog_item_record("이계의 파편").is_empty(),"no legacy row 이계의 파편 is left (523 #%d is the only item)" % SHARD)
	ck(MIG.native_twin_id(w,native_name)==0 and MIG.native_twin_id(w,"아데나")==0,"523 keys and wallets are no twins")
	# User 2026-12-08 "쌍둥이 552종은 삭제해": the catalog holds no twin row,
	# the bare name finds nothing, the 523 item stays.
	# Since #1513 the rows are gone from the catalog the startup models are
	# baked from too, so the map and the rows agree at zero.
	ck(MIG.twin_rows(w.catalog_db["아이템"]).size()==w.legacy_twin_ids.size(),"the catalog keeps the twin rows for the baked startup models")
	ck(w.legacy_twin_ids.is_empty(),"no Inven twin row is left to map: %d" % w.legacy_twin_ids.size())
	# The quickslot item search offers the 523 item, never the twin row.
	ck(not w._catalog_item_from_source_id("m523:item:%d" % SHARD).is_empty(),"the 523 item stays")
	evidence["twin_rows_removed"]=w.legacy_twin_ids.size()
	# 1. The phone state: a migrated save with a 523 stack and the bare
	# balance from the 도감 grant (+ its quickslot reference).
	w.inventory={}; w.item_instances={}
	# A shared profile may hold this card from an earlier run: start it open.
	w.item_book523.state.registered.erase(COLLECTION)
	w.item_book523.state.legacy_links.erase(COLLECTION)
	if w.item_book523.state.get("partial") is Dictionary:w.item_book523.state.partial.erase(COLLECTION)
	var staged: Dictionary=INVENTORY.stage(w,[{"item_class_id":SHARD,"amount":875,"bless_raw":1,"enchant":0}],ORIGIN)
	if not ck(staged.get("ok",false),"523 stack grant "+str(staged.get("error",""))):
		finish();return
	w.inventory=staged.overrides.inventory; w.item_instances=staged.overrides.item_instances
	w.legacy_item_marker={"schema":MIG.SCHEMA,"migrated_count":0,"unmatched_count":0,"migrated":[],"unmatched":[],"deleted":[],"backup":""}
	ck(w._save_game(true)==OK,"523-stack save")
	# The phone's file, as an older build wrote it: the bare 도감-grant balance
	# beside the 523 stack, a quickslot and the HUD potion choice on it. (The
	# catalog no longer has the bare row, so the game itself cannot write it.)
	var path: String=w.save_path()
	var data: Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not ck(data is Dictionary and data.get("inventory") is Dictionary,"readable save "+path):
		finish();return
	data.inventory["이계의 파편"]=4200
	if data.get("quickslots") is Array and not (data.quickslots as Array).is_empty():data.quickslots[0]={"kind":"item","id":"이계의 파편"}
	if not data.get("ui_preferences") is Dictionary:data["ui_preferences"]={}
	data.ui_preferences[w.HUD_POTION_KEY]="이계의 파편"
	var file:=FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	w.inventory={}; w.item_instances={}
	w._load_game(true)
	w._refresh_inventory_hud(true)
	evidence["after_load_keys"]=held(w,"이계의 파편")
	evidence["after_load_stacks"]=stacks(w,native_name)
	ck(not w.inventory.has("이계의 파편"),"the bare key is gone after load: "+str(held(w,"이계의 파편")))
	ck(int(w.inventory.get(native_name,0))==5075,"the 523 key holds all 5075: "+str(held(w,"이계의 파편")))
	ck(stacks(w,native_name)==[5075],"one receipted stack in the bag: "+str(stacks(w,native_name)))
	ck(str((w.quickslots[0] as Dictionary).get("id",""))==native_name,"the quickslot follows the item: "+str(w.quickslots[0]))
	ck(str(w.ui_preferences.get(w.HUD_POTION_KEY,""))==native_name,"a HUD slot choice follows the item: "+str(w.ui_preferences.get(w.HUD_POTION_KEY,"")))
	ck(w.patch523_owner_state_problem.is_empty(),"bag ownership validates: "+str(w.patch523_owner_state_problem))
	var twins: Variant=w.legacy_item_marker.get("source_id_twins",[])
	ck(twins is Array and (twins as Array).size()==1,"the marker records the twin pass: "+str(twins))
	# 2. The reported refusal: the card quotes and registers 5000.
	w.item_book523._bag_valid=false
	var quote: Dictionary=w.item_book523.quote(COLLECTION,CARD)
	evidence["quote"]=str(quote.get("message",""))
	ck(quote.get("ok",false) and int(quote.get("count",0))==5000,"또 다른 균열 offers 5000: "+str(quote.get("message","")))
	var done: Dictionary=w.item_book523.execute(COLLECTION,CARD,int(quote.get("revision",-1)))
	ck(done.get("ok",false),"registering succeeds: "+str(done.get("message","")))
	ck(w.item_book523.card_registered(COLLECTION,CARD),"the card is registered")
	ck(int(w.inventory.get(native_name,0))==75 and stacks(w,native_name)==[75],"75 stay in one stack: "+str(held(w,"이계의 파편"))+" "+str(stacks(w,native_name)))
	# 3. The 도감 test grant gives the 523 item (the 도감 lists only original
	# records since #1513, so it grants by the 523 key).
	w._grant_playtest_catalog_item(native_name,1000)
	ck(not w.inventory.has("이계의 파편") and int(w.inventory.get(native_name,0))==1075,"the 도감 grant adds to the 523 item: "+str(held(w,"이계의 파편")))
	# 4. A save without a bare twin key is left alone.
	var marker: Dictionary=w.legacy_item_marker.duplicate(true)
	var unchanged: Dictionary=MIG.run(w,marker,"",PackedByteArray())
	ck(unchanged.get("skipped","")=="already_migrated" and unchanged.marker==marker,"no twin key: the pass does nothing")
	w.queue_free()
	await process_frame
	finish()

const TWIN_PROBE = preload("res://tests/support/twin_boot_probe.gd")

func _compare_main() -> void:
	var old := {"source":"inven","sourceId":"182244","name":"sample","slot":"material"}
	var native := {"source_m_native_item":true,"sourceId":"m523:item:182244",
		"name":"sample · 원본#182244","slot":"material"}
	var wrong := native.duplicate()
	wrong["source_test_item"] = true
	var malformed := old.duplicate()
	malformed["sourceId"] = "0182244"
	var expected := {"sample":182244}
	for rows: Array in [[old,native], [native,old], [wrong,old,native], [null,old,native,old]]:
		ck(MIG.twin_rows(rows) == expected and TWIN_PROBE.previous(rows) == expected, "legacy match independent of input order")
	for rows: Array in [[], [old], [native], [native,old,wrong], [malformed,native]]:
		ck(MIG.twin_rows(rows).is_empty() and TWIN_PROBE.previous(rows).is_empty(), "missing, invalid and last duplicate are respected")
	var fixture: Array = []
	for id in range(1,30311):
		fixture.append({"source":"lineagem_patch523","source_m_native_item":true,
			"sourceId":"m523:item:%d" % id,"name":"sample%d" % id,"slot":"material"})
	var lookup := [[],[]]
	var startup := [[],[]]
	var scene: PackedScene = load("res://Main.tscn")
	var reference: PackedByteArray
	# A warm-up followed by alternating order. Use the same subclass on both
	# sides to leave script-identity guards unchanged between samples.
	for mode: int in [1,0,1,1,0,0,1,1,0]:
		var w: Node = scene.instantiate()
		w.set_script(TWIN_PROBE)
		w.potion_feedback_enabled = true
		w.control = mode == 0
		w.fixture = fixture
		var start := Time.get_ticks_usec()
		root.add_child(w)
		var total := Time.get_ticks_usec() - start
		w.set_process(false)
		w.save_timer = -100000
		ck(QA.enter_game(w), "Main entry after catalog scan")
		w.process_mode = Node.PROCESS_MODE_DISABLED
		ck(w.lookup_calls > 0 and w.legacy_twin_ids.is_empty(), "native-only scan, no legacy matches")
		var result := var_to_bytes([w.legacy_twin_ids, w.item_weight_index, w.catalog_item_variant_count])
		if reference.is_empty():
			reference = result
		else:
			ck(result == reference, "catalog projections unchanged after Main startup")
			lookup[mode].append(w.lookup_us)
			startup[mode].append(total)
		w.queue_free()
		await process_frame
	print("SHOP_LIST_BENCH ", JSON.stringify({"scope":"boot.catalog_twins","extra_rows":fixture.size(),
		"lookup_us":lookup,"main_ready_us":startup}))

# Compare the actual private-pack projection before this test adds or grants
# anything. Report only counts and timings, never original names or payloads.
func _compare_installed(w: Node) -> void:
	var rows: Array = w.catalog_db["아이템"]
	ck(rows.size() > 10000, "full 523 catalog for installed lookup comparison")
	var samples := [[], []]
	var same := true
	var before := var_to_bytes([w.item_weight_index, w.legacy_twin_ids, w.catalog_item_variant_count])
	for trial in range(4):
		for step in range(2):
			var mode := (trial + step) % 2
			var start := Time.get_ticks_usec()
			var result := TWIN_PROBE.previous(rows) if mode == 0 else MIG.twin_rows(rows)
			samples[mode].append(Time.get_ticks_usec() - start)
			same = same and result == w.legacy_twin_ids
	ck(same and before == var_to_bytes([w.item_weight_index, w.legacy_twin_ids, w.catalog_item_variant_count]),
		"installed twin lookup equals pre-change mapping and leaves weight and catalog indexes intact")
	print("SHOP_LIST_BENCH ", JSON.stringify({"scope":"boot.installed_twins","rows":rows.size(),
		"same":same,"lookup_us":samples}))
