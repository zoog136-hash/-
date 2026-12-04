extends SceneTree
## Production validator with synthetic rows and preseeded SP2-independent
## ownership proof. No user items, real native definitions or Android timings.
const STACK := preload("res://scripts/loot/current523_native_stack.gd")
const SOURCE := preload("res://scripts/resources/current523_definition_rows.gd")
const CONSUMABLE := preload("res://scripts/consumable_service.gd")
const GROUND := preload("res://scripts/loot/ground_loot_manager.gd")
const WAREHOUSE := preload("res://scripts/warehouse/local_warehouse.gd")
const QA := preload("res://tests/qa_class_selection.gd")
const TJ := preload("res://scripts/tj/coupon_service.gd")
var checks: int=0
var failures: Array[String]=[]

class WorldFixture extends Node:
	var inventory: Dictionary={}
	var item_instances: Dictionary={}
	var dormant: Dictionary={}
	var warehouse := WAREHOUSE.new()
	var patch523_owner_state_problem: String=""
	var ground_loot := GROUND.new()
	var consumable_service := CONSUMABLE.new()
	func _ground_drops_snapshot() -> Array: return ground_loot.snapshot()
	func dormant_character_items() -> Dictionary: return dormant

class ReceiptFixture extends STACK.ReceiptDefinitions:
	var row: Dictionary = {"ID":137.0, "name":"fixture"}
	func identity() -> Dictionary: return {"fixture":true}
	func item_row(id: int) -> Dictionary: return row if id==137 else {}

func _initialize() -> void: run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:failures.append(label);printerr("NATIVE_STACK_VALIDATION_FAIL ",label)

func source_row(uid: String) -> Dictionary:
	var record: Dictionary={"name":"fixture","meta":{"nested":range(16)}}
	var receipt: Dictionary={"schema":1,"origin":{"kind":"fixture"},"granted_quantity":1}
	var entry: Dictionary={"name":"fixture","record":record,STACK.RECEIPT:receipt}
	STACK._proof_cache[uid]=[entry.duplicate(true),{"receipt":receipt,"remaining":1,"used":0,"transferred":0}]
	return {"id":uid,"map_id":"aden_world","item_name":"fixture","item_record":record,"quantity":1,"player_dropped":true,
		"physical_item":{"id":uid,"data":entry},"expires_at":4000000000.0}

func seed_fixture(owner: Node,native: int,legacy: int) -> void:
	owner.add_child(owner.consumable_service)
	owner.ground_loot.configure(owner)
	STACK.clear_proof_cache()
	STACK._proof_identity=SOURCE.identity()
	for i: int in range(legacy):
		var uid: String="legacy:%d"%i
		owner.ground_loot.records[uid]={"id":uid,"map_id":"aden_world","expires_at":4000000000.0,"item_record":{"meta":{"nested":range(20)}}}
	for i: int in range(native):
		var uid: String="native:%d"%i
		owner.ground_loot.records[uid]=source_row(uid)
	var enchants: Dictionary={}
	for i: int in range(native):
		enchants[str(i)]={"row":i,"meta":{"nested":range(20)}}
	owner.consumable_service.elemental_enchants=enchants
	owner.warehouse.stacks={"legal-legacy":1}
	owner.warehouse.instances={"legacy-uid":{"name":"legal-legacy","record":{"nested":range(12)}}}

func run() -> void:
	check_shared_definition_receipts()
	check_coupon_history()
	check_legacy_pickup_proof_scope()
	var owner := WorldFixture.new()
	seed_fixture(owner,6,4)
	var before: Array=owner.ground_loot.snapshot()
	var detached: Dictionary=owner.consumable_service.export_state()
	var old_warehouse: Dictionary=owner.warehouse.snapshot()
	check(STACK.override_error(owner,{}).is_empty(),"live floor and warehouse save passes")
	var live_proof: Array=STACK._last_valid_inputs
	check(STACK.override_error(owner,{"gold":777,"hp":37}).is_empty(),"unrelated staged save keeps native ownership")
	check(not live_proof.is_empty() and is_same(STACK._last_valid_inputs,live_proof),"unrelated staged save reuses exact ownership proof")
	owner.dormant["native:5"]=before[-1].physical_item.data
	check(not STACK.override_error(owner,{"gold":777}).is_empty(),"new dormant duplicate invalidates unrelated save proof")
	owner.dormant.clear()
	check(STACK.override_error(owner,{"gold":777}).is_empty(),"removing dormant duplicate restores unrelated save")
	owner.consumable_service.source_native_stack_partitions_present=true
	owner.consumable_service.source_native_stack_partitions=[]
	check(not STACK.override_error(owner,{"gold":777}).is_empty(),"malformed live partition journal invalidates unrelated save proof")
	owner.consumable_service.source_native_stack_partitions_present=false
	owner.consumable_service.source_native_stack_partitions={}
	var staged_journal: Dictionary=detached.duplicate(true)
	staged_journal[STACK.AMMO_RNG]={"schema":1,"seed":"1","state":"2"}
	check(not STACK.override_error(owner,{"consumable_state":staged_journal}).is_empty(),"valid staged journal shape still requires exact ammo transaction")
	check(STACK.override_error(owner,{"ground_drops":before}).is_empty(),"detached identical candidate keeps all floor rows")
	check(owner.ground_loot.snapshot()==before and owner.consumable_service.export_state()==detached and owner.warehouse.snapshot()==old_warehouse,"validation never edits live/snapshot rows")
	detached.elemental_enchants["0"].meta.nested[0]=-1
	old_warehouse.instances["legacy-uid"].record.nested[0]=-1
	check(owner.consumable_service.elemental_enchants["0"].meta.nested[0]==0 and owner.warehouse.instances["legacy-uid"].record.nested[0]==0,"durable snapshots remain detached")
	var missing: Array=before.duplicate(true)
	missing.pop_back()
	check(not STACK.override_error(owner,{"ground_drops":missing}).is_empty(),"unowned removal still fails")
	# Same atomic ownership handoff through the real validator: only the
	# exact sealed floor-pickup candidate can move the receipt into the bag.
	var staged: Dictionary={"ground_drops":missing,"inventory":{"fixture":1},"item_instances":{"native:5":before[-1].physical_item.data}}
	check(not STACK.override_error(owner,staged).is_empty(),"unsealed exact floor-to-bag transition still fails")
	STACK.busy=true;STACK._candidate_kind="floor_pickup";STACK._candidate=staged.duplicate(true)
	check(STACK.override_error(owner,staged).is_empty(),"sealed exact floor-pickup still admits correct matching ownership")
	STACK._clear_floor_candidate()
	check(owner.ground_loot.snapshot()==before and owner.item_instances.is_empty(),"validation does not publish the pickup")
	var wrong_type: Array=before.duplicate(true)
	wrong_type[-1].physical_item.id=47
	check(not STACK.override_error(owner,{"ground_drops":wrong_type}).is_empty(),"numeric ID cannot match")
	var corrupted: Array=before.duplicate(true)
	corrupted[-1].physical_item.data.record.meta.nested[0]=-1
	check(not STACK.override_error(owner,{"ground_drops":corrupted}).is_empty(),"malformed/mutated physical receipt still fails")
	source_row("native:5") # restore the synthetic proof after the negative-path cache miss
	var repeated: Array=before.duplicate(true)
	repeated.append(before[-1])
	check(not STACK.override_error(owner,{"ground_drops":repeated}).is_empty(),"duplicate receipted principal rejected")
	var earlier_legacy: Array=before.duplicate(true)
	earlier_legacy.push_front({"physical_item":{"id":"native:5","data":{"name":"wrong-first"}}})
	check(not STACK.override_error(owner,{"ground_drops":earlier_legacy}).is_empty(),"earlier matching legacy ID still blocks shadowed native floor row")
	earlier_legacy.pop_front()
	earlier_legacy.append({"physical_item":{"id":"native:5","data":{"name":"wrong-later"}}})
	check(STACK.override_error(owner,{"ground_drops":earlier_legacy}).is_empty(),"later same legacy ID does not overwrite original first-match result")
	owner.ground_loot.records["legacy:0"].expires_at=0.0
	check(STACK.override_error(owner,{}).is_empty() and not owner.ground_loot.records.has("legacy:0"),"same live floor expiry boundary before validating")
	owner.patch523_owner_state_problem="fixture: blocked durable owner"
	owner.ground_loot.records["native:0"].expires_at=0.0
	check(STACK.override_error(owner,{}).is_empty() and owner.ground_loot.records.has("native:0"),"expired native floor row remains when its durable owner rejects removal")
	owner.ground_loot.records["native:1"].physical_item.data.record.meta.nested[0]=999
	check(not STACK.override_error(owner,{"gold":777}).is_empty(),"in-place live floor mutation cannot reuse cached proof on unrelated save")
	owner.free()
	STACK.clear_proof_cache()
	var evidence: Dictionary={}
	if "--benchmark" in OS.get_cmdline_user_args(): evidence=benchmark()
	if "--main" in OS.get_cmdline_user_args(): await main_write()
	print("NATIVE_STACK_SAVE_VALIDATION_BUDGET_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func check_legacy_pickup_proof_scope() -> void:
	var owner := WorldFixture.new()
	var legacy: Dictionary = {"name":"ordinary equipment"}
	var take_inputs := func(state: Dictionary, stored: Dictionary, floor: Array, dormant: Dictionary) -> Array:
		return STACK._play_ownership_inputs(owner,state,{"instances":stored},floor,dormant,{"fixture":true})
	var before: Array = take_inputs.call({},{},[],{}).duplicate(true)
	owner.item_instances["pickup"] = legacy
	check(take_inputs.call({},{},[],{}) == before,"an unlinked legacy pickup does not invalidate native ownership")
	var ledger: Dictionary = {STACK.USES:{"pickup":{"remaining_quantity":0}}}
	check(take_inputs.call(ledger,{},[],{})[2].has("pickup"),"a legacy bag ID shadowing the use ledger stays in the proof")
	check(take_inputs.call({},{"pickup":legacy},[],{})[2].has("pickup"),"a possible warehouse collision stays in the proof")
	check(take_inputs.call({},{},[],{"pickup":legacy})[2].has("pickup"),"a possible offline-account collision stays in the proof")
	var on_floor: Array = [{"physical_item":{"id":"pickup","data":legacy}}]
	check(take_inputs.call({},{},on_floor,{})[2].has("pickup"),"a physical floor row keeps bag ID reservations")
	for key: String in [STACK.AMMO_EQUIPPED,STACK.MERGES,STACK.PARTITIONS]:
		check(take_inputs.call({key:{"link":{}}},{},[],{})[2].has("pickup"),"a journal linking owner IDs keeps legacy reservations for "+key)
	owner.item_instances["pickup"] = {"name":"ordinary equipment",STACK.RECEIPT:{}}
	check(take_inputs.call({},{},[],{}) != before,"a newly receipted bag item still invalidates the witness")
	owner.consumable_service.free()
	owner.free()

func check_coupon_history() -> void:
	var service := TJ.new()
	for i: int in 40:
		service.state.history.append({"id": str(i), "history_type": 1, "deck": 1, "grade": 2,
			"time": 1780000000, "account": "fixture", "character": "fixture",
			"context": {}, "success_candidates": ["101", "102"], "fail_candidates": ["201"]})
	check(service.validate_for_save().is_empty() and not service._saved_validation_digest.is_empty(),
		"a valid coupon history establishes a checked digest")
	check(service.validate_for_save().is_empty(), "repeat save accepts identical typed history")
	service.state.history[-1].success_candidates[0] = &"101"
	check(not service.validate_for_save().is_empty(), "an in-place candidate type change cannot reuse the save digest")
	service.state.history[-1].success_candidates[0] = "102"
	check(not service.validate_for_save().is_empty(), "an in-place duplicate candidate still fails")
	service.state.history[-1].success_candidates[0] = "101"
	check(service.validate_for_save().is_empty(), "the unchanged valid history remains usable after a bad edit is removed")
	service.state.used["unknown"] = "1"
	check(not service.validate_for_save().is_empty(), "a changed use ledger cannot reuse the history check")

func check_shared_definition_receipts() -> void:
	var source := ReceiptFixture.new()
	var parent: Dictionary = {"schema":1,"issued_physical_id":"parent","item_class_id":137,"bless_raw":1,
		"granted_quantity":6,"origin":{"kind":"fixture"},"source_definition_archive":{"fixture":true},
		"source_original_item":source.row.duplicate()}
	check(STACK.receipt_valid(parent,"parent",0,source),"full receipt matches its exact definition")
	var child: Dictionary = parent.duplicate(true)
	child.merge({"schema":2,"issued_physical_id":"child","granted_quantity":2,
		"origin":{"kind":"owned_quantity_partition","partition_id":"a".repeat(32),
			"parent_physical_id":"parent","parent_receipt":parent}},true)
	child.erase("source_original_item")
	child[STACK.NATIVE_FIELDS.MARK]=true
	child["source_item_class_id"]=137
	check(STACK.receipt_valid(child,"child",0,source),"a compact child and a full parent share a definition")
	var changed: Dictionary = parent.duplicate(true)
	changed.source_original_item.name="other"
	check(not STACK.receipt_valid(changed,"parent",0,source),"sharing a definition never admits a mismatched full row")
	check(not STACK.receipt_valid(child,"other_id",0,source),"the physical owner is still checked for every receipt")
	child.source_definition_archive={"fixture":false}
	check(not STACK.receipt_valid(child,"child",0,source),"the declared source identity is still checked")
	child.source_definition_archive=source.identity()
	child.granted_quantity=7
	check(not STACK.receipt_valid(child,"child",0,source),"a partition still cannot exceed the proven parent quantity")

func benchmark() -> Dictionary:
	return {"ordinary":benchmark_size(32,128),"stress":benchmark_size(450,900)}

func benchmark_size(native: int,legacy: int) -> Dictionary:
	var owner := WorldFixture.new()
	seed_fixture(owner,native,legacy)
	var snapshot: Array=owner.ground_loot.snapshot()
	var cases: Dictionary={"live":{},"unrelated":{"gold":777,"hp":37},"staged_floor":{"ground_drops":snapshot}}
	var times: Dictionary={}
	for kind: String in cases:
		# Both revisions measure the same real validation entry point.
		var times_ms: Array=[]
		check(STACK.override_error(owner,cases[kind]).is_empty(),kind+" benchmark seeded")
		for _run: int in range(9):
			var started: int=Time.get_ticks_usec()
			var verdict: String=STACK.override_error(owner,cases[kind])
			times_ms.append(float(Time.get_ticks_usec()-started)/1000.0)
			check(verdict.is_empty(),kind+" measured validation accepted")
		times_ms.sort()
		times[kind]={"median_ms":times_ms[4],"samples_ms":times_ms}
	owner.free()
	STACK.clear_proof_cache()
	return times

func main_write() -> void:
	for name: String in DirAccess.get_files_at("user://"):
		if name.begins_with("twilight_v20_save"):
			check(false,"Main test requires isolated user directory")
			return
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world);world.set_process(false);world.save_timer=-100000
	check(QA.enter_game(world),"Main enters through class selection")
	world.field_population.set_process(false);world.player.set_physics_process(false)
	world.player.auto_enabled=false
	world.inventory={"fixture":13}
	world.rng.seed=12345
	var path: String=world.save_path()
	check(world._save_game(true)==OK,"Main production atomic save")
	var original: String=FileAccess.get_file_as_string(path)
	var original_sha: String=FileAccess.get_sha256(path)
	var stored: Variant=JSON.parse_string(original) if not original.is_empty() else null
	check(stored is Dictionary and int(stored.inventory.get("fixture",-1))==13,"Main file owns fixture bag")
	world.equipment_collections.test_save_writer=func(_p: String,_d: Dictionary)->Error:return ERR_CANT_CREATE
	check(world._save_game(true,{"inventory":{"fixture":12}})!=OK and FileAccess.get_sha256(path)==original_sha and world.inventory=={"fixture":13},"failed staged write leaves disk and gameplay state alone")
	world.equipment_collections.test_save_writer=Callable()
	check(world._save_game(true,{"inventory":{"fixture":13}})==OK and FileAccess.get_file_as_string(path)==original,"unchanged staged write keeps exact bytes")
	check(world._save_game(true,{"gold":world.gold})==OK and FileAccess.get_file_as_string(path)==original,"unrelated staged write keeps exact bytes")
	world.tj_coupons.core.state.history.append({})
	check(world._save_game(true,{"gold":world.gold})==ERR_FILE_CORRUPT and FileAccess.get_sha256(path)==original_sha,"malformed live coupon history still refuses write")
	world.tj_coupons.core.state.history.clear()
	var invalid_coupon_state: Dictionary=world.tj_coupons.core.export_state()
	invalid_coupon_state.history.append({})
	check(world._save_game(true,{"tj_coupons523":invalid_coupon_state})==ERR_INVALID_DATA and FileAccess.get_sha256(path)==original_sha,"malformed staged coupon history still refuses write")
	print("NATIVE_STACK_BUDGET_MAIN_SHA ",original_sha)
	world.queue_free()
	await process_frame
