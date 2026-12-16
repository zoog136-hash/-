extends SceneTree
## Bag stacking (scripts/loot/native_stack_merge.gd, user request 2026-11-17).
## Synthetic receipt-shape rules always run. With the original definition ZIP,
## actual Main: separate receipted stacks from an old save fold into one slot
## on load (counts and weight kept; since a9dfd3b71 each survivor holds a flat
## receipt of its count and no merge journal or use-ledger row stays); repeated floor pickups
## of one original material end in one slot; potions/scrolls stack; equipment
## stays per instance; the original MaxStackAmount caps a stack; the same item
## picked up from different monsters and granted by the shop/quest path still
## ends in one slot (2026-11-19 regression: 공성 포인트 2·1·8·2, 가죽 4·2); a floor
## drop/re-pickup (partition) and a later use still save and reload.
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const MERGE = preload("res://scripts/loot/native_stack_merge.gd")
const COMPACT = preload("res://scripts/loot/native_stack_compact.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const ACQUIRE = preload("res://scripts/loot/source523_ground_acquisition.gd")
const CASH = preload("res://scripts/shop/source523_cash_packages.gd")
const RUNTIME_RETIRED = preload("res://scripts/loot/retired_runtime_items523.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const FOLD_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const LEATHER := 366 ## [재료] 가죽, MaxStackAmount 10000
const HALPAS := 767 ## [재료] 할파스의 집념 (red flame icon), MaxStackAmount 10000
const MIXED_MATERIAL := HALPAS ## #195371 공성 포인트 was explicitly removed on 2026-12-10.
const POTION := 237 ## [물약-회복] 고급 체력 회복제 (각인)
const SCROLL := 313 ## [주문서-이동] 순간이동 주문서 (각인)
const ARMOR := 377 ## [방어구-갑옷] 징박힌 가죽 갑옷, MaxStackAmount 1
const FINE_LEATHER := 3642 ## [재료] 고급 가죽: another item ID, never merged with 가죽
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

## The published test package can boot Main without the external terrain.
## Only navigation comes from this bounded fixture; drops, views and
## ownership still run through Main and the exact installed 523 tables.
class WalkableTestArea extends PlayableField:
	var area: Rect2
	func walkable(point: Vector2) -> bool: return area.has_point(point)
	func line_clear(from: Vector2,to: Vector2) -> bool: return walkable(from) and walkable(to)

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("ITEM_STACKING523_FAIL: ",label)
	return condition

func _initialize() -> void: call_deferred("run")

class StackStateFixture extends RefCounted:
	var records: Dictionary = {}
	var instances: Dictionary = {}
	func snapshot() -> Dictionary: return {"instances":instances,"stacks":{}}
	func export_state() -> Dictionary: return {}

class PickupProofFixture extends Node:
	var inventory: Dictionary = {"fixture":1}
	var item_instances: Dictionary = {}
	var warehouse := StackStateFixture.new()
	var ground_loot := StackStateFixture.new()
	var consumable_service := StackStateFixture.new()
	func _ground_drops_snapshot() -> Array: return []

func staged_transition_rules() -> void:
	var owner := PickupProofFixture.new()
	var uid: String = "fixture-id"
	var receipt: Dictionary = {"schema":1}
	var entry: Dictionary = {"name":"fixture",STACK.RECEIPT:receipt}
	# Seed only this fixture's decoded receipt result. The state and transition
	# checks are production; this does not simulate original tables or issuance.
	STACK.clear_proof_cache()
	STACK._proof_identity = SOURCE.identity()
	STACK._proof_cache[uid] = [entry.duplicate(true),{"remaining":1,"used":0,"transferred":0}]
	owner.item_instances[uid] = entry
	var returned: Dictionary = STACK.proof_entry(entry,uid)
	returned.remaining = 99
	check(STACK.proof_entry(entry,uid).remaining == 1,
		"public receipt proof output cannot mutate cached top-level values")
	var pending: Dictionary = {"inventory":{"fixture":2},"item_instances":owner.item_instances.duplicate(false)}
	check(is_same(pending.item_instances[uid],entry) and STACK.override_error(owner,pending).is_empty(),
		"staged pickup can reuse exact candidate-validated shared inventory entry")
	pending["inventory"] = {"fixture":0}
	check(not STACK.override_error(owner,pending).is_empty(), "shared receipt does not bypass candidate count validation")
	pending["inventory"] = {"fixture":2}
	owner.item_instances[uid] = {"name":"forged",STACK.RECEIPT:receipt}
	check(not STACK.override_error(owner,pending).is_empty(), "replacing a live receipt still requires the prior proof")
	STACK.clear_proof_cache()
	owner.free()

func ledger_comparison_rules() -> void:
	var uid: String = "active-ledger-fixture"
	var receipt: Dictionary = {"schema":1,"granted_quantity":7,"issued_physical_id":uid,"origin":{"kind":"fixture","nested":[{"n":1}]}}
	for transfer: int in [0,1]:
		var owned: Dictionary = {"receipt":receipt,"used":1,"transferred":transfer,"remaining":6-transfer}
		for discard: int in [0,2]:
			var original: Dictionary = STACK.ledger_row(owned,1,6-transfer-discard,discard)
			check(STACK._ledger_row_matches(original,owned,1,6-transfer-discard,discard), "exact native ledger row matches without copying")
			check(not is_same(original.receipt,receipt), "published row still owns its own receipt")
			for mutation: String in ["extra","missing","number_type","wrong_count","receipt_changed","nested_type","wrong_receipt_type"]:
				var modified: Dictionary = original.duplicate(true)
				match mutation:
					"extra": modified["extra"] = 1
					"missing": modified.erase("used_quantity")
					"number_type": modified.used_quantity = 1.0
					"wrong_count": modified.used_quantity = -1
					"receipt_changed": modified.receipt.origin.nested[0].n = 2
					"nested_type": modified.receipt.origin.nested[0].n = 1.0
					"wrong_receipt_type": modified.receipt = null
				check(STACK._ledger_row_matches(modified,owned,1,6-transfer-discard,discard) == (modified==original),
					"ledger matcher preserves Dictionary equality: "+mutation)
	var row: Dictionary = STACK.ledger_row({"receipt":receipt},1,6)
	var active: Dictionary = {"name":"fixture",STACK.RECEIPT:receipt}
	var journal: Dictionary = {STACK.USES:{uid:row}}
	# Inject the output of the first proof only. With no source pack the
	# fabricated receipt must still fail wherever no physical proof exists.
	STACK.clear_proof_cache()
	STACK._proof_identity = SOURCE.identity()
	STACK._proof_cache[uid] = [active.duplicate(true),{"receipt":receipt,"used":1,"transferred":0,"remaining":6}]
	check(STACK.state_error({"fixture":6},{uid:active},journal).is_empty(), "exact active ledger row reuses current ownership proof")
	check(not STACK.state_error({"fixture":5},{uid:active},journal).is_empty(), "native inventory sum remains enforced")
	check(not STACK.state_error({"fixture":6},{uid:{"name":"fixture"}},journal).is_empty(), "non-native entries do not prove native ledger rows")
	var spent: Dictionary = {STACK.USES:{uid:STACK.ledger_row({"receipt":receipt},7,0)}}
	check(not STACK.state_error({}, {}, spent).is_empty(), "ledger-only spent receipt still requires source proof")
	var changed: Dictionary = journal.duplicate(true)
	changed[STACK.USES][uid].receipt.origin.nested[0].n = 2
	check(not STACK.state_error({"fixture":6},{uid:active},changed).is_empty(), "changed active ledger receipt rejected")
	check(not STACK.state_error({"fixture":6},{uid:active},journal,{},[],{uid:active}).is_empty(), "duplicate ownership across characters still rejected")
	STACK.clear_proof_cache()

func _ledger_compare_benchmark() -> void:
	var fixtures: Array[Dictionary] = []
	for i: int in range(512):
		var receipt: Dictionary = {"schema":1,"origin":{"kind":"fixture","nested":{"n":i}}}
		for level: int in range(i%9):
			receipt = {"schema":2,"origin":{"parent_receipt":receipt,"level":level}}
		var owned: Dictionary = {"receipt":receipt,"transferred":int(i%4==0)}
		fixtures.append({"owned":owned,"row":STACK.ledger_row(owned,3,7)})
	var before: Array[int] = []
	var after: Array[int] = []
	for trial: int in range(9):
		for fast: bool in [trial%2!=0,trial%2==0]:
			var started: int = Time.get_ticks_usec()
			var matched: int = 0
			for repeat: int in range(12):
				for fixture: Dictionary in fixtures:
					matched += int(STACK._ledger_row_matches(fixture.row,fixture.owned,3,7) if fast else fixture.row==STACK.ledger_row(fixture.owned,3,7))
			var elapsed: int = Time.get_ticks_usec()-started
			(after if fast else before).append(elapsed)
			check(matched == fixtures.size()*12, "timed comparison accepts all expected rows")
	before.sort()
	after.sort()
	evidence["ledger_compare"] = {"rows":512,"baseline_ms":float(before[4])/12000.0,"without_copy_ms":float(after[4])/12000.0}

func singleton_proof_pruning() -> void:
	var items: Dictionary={}
	for i: int in range(300):
		items[str(i)]={"name":"fixture-"+str(i),"level":0,STACK.RECEIPT:{}}
	items["same-name"]={"name":"fixture-77","level":0,STACK.RECEIPT:{}}
	items["wrong-level"]={"name":"fixture-88","level":1,STACK.RECEIPT:{}}
	items["not-receipted"]={"name":"fixture-99","level":0}
	var candidates: Dictionary=MERGE.possible_names(items)
	check(candidates=={"fixture-77":true},"only actual receipt peers can enter original stack proof")
	STACK.clear_proof_cache()
	var plan: Dictionary=MERGE.plan(items,{},{})
	check(not plan.changed and STACK._proof_cache.size()==2 and STACK._proof_cache.has("77")
		and STACK._proof_cache.has("same-name"),"only the two candidate receipts are proven in a 303-entry bag")
	items["new-peer"]={"name":"fixture-99","level":0,STACK.RECEIPT:{}}
	check(MERGE.possible_names(items)=={"fixture-77":true,"fixture-99":true},
		"a later bag change recomputes qualification and is never skipped")
	STACK.clear_proof_cache()

## Native proof data is not shipped with public CI. Substitute only this proof
## boundary; exercise the real cap/group/plan/journal copying code with it.
func lazy_merge_owner_snapshot() -> void:
	STACK.clear_proof_cache()
	STACK._select_proof_archive()
	var calls: Array[int]=[0]
	var inputs: Dictionary={}
	var source_state: Dictionary={"opaque":{"history":[{"uses":17}]}}
	for uid: String in ["a","b"]:
		var projected: Dictionary={"name":"same","slot":"material","source_item_class_id":11}
		var receipt: Dictionary={"schema":1,"issued_physical_id":uid,"item_class_id":11,"bless_raw":1,
			"granted_quantity":2,"source_original_item":{"MaxStackAmount":4}}
		var entry: Dictionary={"name":"same","level":0,"record":projected,STACK.RECEIPT:receipt,STACK.QUANTITY:2}
		inputs[uid]=entry
		STACK._proof_cache[uid]=[entry.duplicate(true),{"record":projected,"receipt":receipt,"remaining":2,"used":0,"transferred":0}]
	var snapshot := func() -> Dictionary:
		calls[0]+=1
		return {"state":source_state,"reserved":{"occupied-id":true}}
	var no_bin: Dictionary=MERGE.plan(inputs,{},{"same@@@a":true},{},null,snapshot)
	check(not no_bin.changed and calls[0]==0,"incompatible locked peers don't copy any owner snapshots")
	for uid: String in inputs:
		var entry: Dictionary=inputs[uid]
		entry[STACK.QUANTITY]=4
		entry[STACK.RECEIPT].granted_quantity=4
		STACK._proof_cache[uid][0]=entry.duplicate(true)
		STACK._proof_cache[uid][1].remaining=4
	no_bin=MERGE.plan(inputs,{},{},{},null,snapshot)
	check(not no_bin.changed and calls[0]==0,"same-name capped peers don't copy any owner snapshots")
	for uid: String in inputs:
		var entry: Dictionary=inputs[uid]
		entry[STACK.QUANTITY]=2
		entry[STACK.RECEIPT].granted_quantity=2
		STACK._proof_cache[uid][0]=entry.duplicate(true)
		STACK._proof_cache[uid][1].remaining=2
	var before: Dictionary=inputs.duplicate(true)
	var result: Dictionary=MERGE.plan(inputs,{},{},{},null,snapshot)
	check(result.changed and calls[0]==1 and result.merged_slots==1,"positive bin requests exactly one owner snapshot")
	if result.changed:
		var journal: Dictionary=result.consumable_state.get(MERGE.MERGES,{})
		# 영수증 단순화 (user 2026-12-05): no merge journal; the survivor holds a
		# flat first-grant receipt of the merged total.
		check(result.item_instances.keys()==["a"] and result.item_instances.a[STACK.QUANTITY]==4
			and journal.is_empty() and result.item_instances.a[STACK.RECEIPT].get("schema")==1
			and result.item_instances.a[STACK.RECEIPT].get("granted_quantity")==4 and result.item_instances.a[STACK.RECEIPT].get("issued_physical_id")=="a",
			"cap, survivor order and units; the survivor's flat receipt holds the total")
		check(inputs==before and result.consumable_state.opaque==source_state.opaque
			and not is_same(result.consumable_state.opaque,source_state.opaque),"plan has no input mutation or state alias")
	var bad_snapshot := func() -> Dictionary: return {"state":{STACK.USES:[]},"reserved":{}}
	check(not MERGE.plan(inputs,{},{},{},null,bad_snapshot).changed,"malformed late ownership rejects the plan before adoption")
	STACK.clear_proof_cache()

func interleaved_acquisition_batches() -> void:
	STACK.clear_proof_cache()
	STACK._select_proof_archive()
	var inputs: Dictionary = {}
	var record: Dictionary = {"name":"same","slot":"material","source_item_class_id":11}
	for spec: Array in [["a",6,"quest"],["b",6,"shop"],["c",4,"pickup"],["d",4,"warehouse"],["e",10,"pickup"]]:
		var uid: String = spec[0]
		var quantity: int = spec[1]
		var receipt: Dictionary = {"schema":1,"issued_physical_id":uid,"item_class_id":11,"bless_raw":1,
			"granted_quantity":quantity,"source_original_item":{"MaxStackAmount":10},"origin":{"kind":spec[2]}}
		var entry: Dictionary = {"name":"same","level":0,"record":record,STACK.RECEIPT:receipt,STACK.QUANTITY:quantity}
		inputs[uid] = entry
		STACK._proof_cache[uid] = [entry.duplicate(true),{"record":record,"receipt":receipt,"remaining":quantity,"used":0,"transferred":0}]
	var before: Dictionary = inputs.duplicate(true)
	var plan: Dictionary = MERGE.plan(inputs, {}, {})
	if check(plan.changed and plan.merged_slots == 2, "interleaved quest, shop, pickup and warehouse grants fill both partial slots"):
		check(plan.item_instances.keys() == ["a","b","e"] and plan.item_instances.a[STACK.QUANTITY] == 10
			and plan.item_instances.b[STACK.QUANTITY] == 10 and plan.item_instances.e == before.e,
			"fills the original cap, keeps acquisition anchors and preserves a full stack")
		# Acquisition source is not kept (user 2026-12-05): item ID, bless and count only.
		var flat: bool = plan.consumable_state.get(MERGE.MERGES,{}).is_empty()
		for uid: String in ["a","b"]:
			var receipt: Dictionary = plan.item_instances[uid][STACK.RECEIPT]
			flat = flat and receipt.get("schema") == 1 and receipt.get("granted_quantity") == 10 and receipt.get("item_class_id") == 11 and receipt.origin == {"kind":"owned_quantity_grant"}
		check(flat and inputs == before, "merged stacks hold flat receipts without acquisition source; inputs are unchanged")
	STACK.clear_proof_cache()

func rules() -> void:
	lazy_merge_owner_snapshot()
	interleaved_acquisition_batches()
	singleton_proof_pruning()
	check(STACK.stage_floor_grant({"name":"unsupported fixture"},1,{})=={"handled":false},
		"unsupported floor item is not claimed by physical grant owner")
	staged_transition_rules()
	ledger_comparison_rules()
	var good: Dictionary = {"granted_quantity":3,"origin":{"kind":"owned_quantity_merge","merge_id":"0123456789abcdef0123456789abcdef","components":[{"physical_id":"a","quantity":1},{"physical_id":"b","quantity":2}]}}
	check(MERGE.receipt_shape_valid(good), "a merge receipt whose parts add up is well formed")
	var wrong: Dictionary = good.duplicate(true); wrong.granted_quantity = 4
	check(not MERGE.receipt_shape_valid(wrong), "parts must add up to the granted quantity")
	var twice: Dictionary = good.duplicate(true); twice.origin.components[1].physical_id = "a"
	check(not MERGE.receipt_shape_valid(twice), "one physical ID may not be absorbed twice")
	check(MERGE.max_stack({"source_original_item":{"MaxStackAmount":10000.0}}) == 10000, "original MaxStackAmount is the cap")
	check(MERGE.max_stack({"source_original_item":{}}) == MERGE.APPROX_MAX_STACK, "TWILIGHT 근사 cap when the row has no MaxStackAmount")
	check(not MERGE.plan({}, {}, {}).get("changed", true), "an empty bag plans nothing")
	check(MERGE.merges_error({}, {}, {}, {}).is_empty(), "no journal is valid")
	var a: Dictionary = {"name":"x","level":0,"record":{"slot":"material","source_item_class_id":1,"source_m_drop_proof":{"source_npc_id":1}}}
	var b: Dictionary = {"name":"x","level":0,"record":{"slot":"material","source_item_class_id":1,"source_m_drop_proof":{"source_npc_id":2}}}
	var c: Dictionary = {"name":"x","level":0,"record":{"slot":"material","source_item_class_id":1,"source_m_reward_proof":{"quest":3}}}
	check(MERGE.stack_identity(a) == MERGE.stack_identity(b) and MERGE.stack_identity(a) == MERGE.stack_identity(c), "drop/reward provenance (which monster or reward) does not split a stack")
	var loaded: Dictionary = a.duplicate(true); loaded.level = 0.0; loaded.record.source_item_class_id = 1.0
	check(MERGE.stack_identity(a) == MERGE.stack_identity(loaded), "a stack read back from the save (JSON 1.0) matches a fresh grant (1)")
	var d: Dictionary = a.duplicate(true); d.record["source_delete_time"] = 60
	var e: Dictionary = a.duplicate(true); e["element"] = "fire"
	check(MERGE.stack_identity(a) != MERGE.stack_identity(d) and MERGE.stack_identity(a) != MERGE.stack_identity(e), "any other record or instance field still keeps stacks apart")

func counts(world: Node) -> Dictionary:
	var result: Dictionary = {}
	for key: Variant in world.inventory:
		if int(world.inventory[key]) != 0: result[str(key)] = int(world.inventory[key])
	return result

func diff(left: Dictionary, right: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key: String in left.keys() + right.keys():
		if left.get(key) != right.get(key): result[key] = [left.get(key), right.get(key)]
	return result

func record(id: int) -> Dictionary:
	return D.variant_item(D.definition_id(str(id)).get("native_record",{}),1)

func slots(world: Node, id: int) -> Array:
	var name_value: String = str(record(id).name)
	var result: Array = []
	for uid: String in world.item_instances:
		var entry: Variant = world.item_instances[uid]
		if entry is Dictionary and entry.get("name") == name_value:
			result.append(int(entry.get("source_native_stack_quantity", 1)))
	return result

func grant(world: Node, id: int, amount: int) -> bool:
	var staged: Dictionary = INVENTORY.stage(world,[{"item_class_id":id,"amount":amount,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok",false), "grant #%d: %s" % [id, str(staged.get("error",""))]): return false
	if not check(world._save_game(true,staged.overrides) == OK, "grant #%d save" % id): return false
	world.inventory = staged.overrides.inventory; world.item_instances = staged.overrides.item_instances
	return true

func reload(world: Node) -> void:
	world.item_instances = {}; world.inventory = {}
	world._load_game(true)
	if world.field_map==null:
		var terrain := WalkableTestArea.new()
		terrain.area=Rect2(world.player.global_position-Vector2(800,800),Vector2(1600,1600))
		world.field_map=terrain
		evidence["floor_on_test_terrain"]=true

## An unconditional original drop row of a stackable material: #767 when the
## installed drop membership has one, else the first such material.
## Drop membership is read per admitted NPC (as a real kill does); admit the
## original NPCs whose NpcItemDropView rows name this item.
func admit_droppers(id: int) -> void:
	var count: int = 0
	for row: Dictionary in SOURCE.related("NpcItemDropView","ItemClassID",id):
		var npc: Dictionary = SOURCE.row("NpcClass",int(row.get("NpcClassID",0)))
		if npc.is_empty(): continue
		D._current_source_document({"source_input_identity":SOURCE.identity(),"current_source_admitted":true,"source_npc_id":int(npc.ID),"source_sprite_id":npc.get("Sprite"),"source_desc_id":npc.get("DescId"),"source_name":npc.get("Name")})
		count += 1
		if count >= 40: break

func floor_entry(id: int) -> Dictionary:
	admit_droppers(id)
	var found: Dictionary = _floor_entry(id)
	if not found.is_empty(): return found
	var document: Dictionary = D.data()
	var tried: Dictionary = {}
	for npc_key: Variant in document.get("drops",{}):
		for row: Variant in document.drops[npc_key]:
			if not row is Dictionary: continue
			var other: int = int(row.get("ItemClassID",0))
			if tried.has(other): continue
			tried[other] = true
			var item: Dictionary = record(other)
			if item.is_empty() or item.get("slot") != "material" or STACK.supply_profile(item).is_empty() or MERGE.max_stack(item) < 100: continue
			found = _floor_entry(other)
			if not found.is_empty(): return found
	return {}

func _floor_entry(id: int) -> Dictionary:
	var document: Dictionary = D.data()
	var item: Dictionary = record(id)
	if item.is_empty(): return {}
	item["source_m_item_id"] = id; item["bless_state"] = "normal"
	for npc_key: Variant in document.get("drops",{}):
		for row: Variant in document.drops[npc_key]:
			if not row is Dictionary or int(row.get("ItemClassID",0)) != id or int(row.get("Bless",0)) != 1 or int(row.get("RequiredQuestID",-1)) != 0: continue
			var proof: Dictionary = {"source_snapshot":"patch523","source_npc_id":int(npc_key),"source_item_class_id":id,"bless_raw":1,"bless_state":"normal","required_quest_id":0,"source_rows":[row.duplicate(true)],"selection_policy":"host_uniform_distinct_items_then_distinct_variants","quantity_policy":"host_one"}
			var candidate: Dictionary = item.duplicate(true); candidate["source_m_drop_proof"] = proof
			if ACQUIRE._proof_problem(candidate,proof,1).is_empty():
				return {"item_name":str(item.name),"quantity":1,"item_record":candidate,"source_m_drop_proof":proof}
	return {}

## Choose distinct monsters from original rows and current policy first.
## Membership/proof failures of a chosen row are failures, never a reason
## to keep searching until the runtime accepts another candidate.
func floor_entries(id: int, limit: int) -> Array:
	var found: Array = []
	var original: Dictionary = SOURCE.row("ItemClass",id)
	var retired: bool = RUNTIME_RETIRED.item(id)
	var selected: Array = []
	var seen: Dictionary = {}
	var trace: Dictionary = {"item_class_id":id,"original_name":original.get("Name"),"test_item":original.get("TestItem"),"runtime_retired":retired,"selected":[],"proofs":[]}
	evidence["mixed_source_selection_%d" % id] = trace
	if not check(original.get("TestItem")==false and SOURCE.declared_exclusion("ItemClass",original).is_empty() and not retired,"mixed-source item is allowed by original metadata and runtime policy #%d: %s" % [id,str(trace)]):return found
	for raw: Dictionary in SOURCE.related("NpcItemDropView","ItemClassID",id):
		if raw.get("Bless")!=1 or raw.get("RequiredQuestID")!=0 or not SOURCE.declared_exclusion("NpcItemDropView",raw).is_empty():continue
		var npc: Dictionary = SOURCE.row("NpcClass",int(raw.get("NpcClassID",0)))
		var category: Dictionary = SOURCE.row("NpcCategory",int(npc.get("Category",0)))
		if npc.get("TestNPC")!=false or not SOURCE.declared_exclusion("NpcClass",npc).is_empty() or category.get("IsAttackable")!=true or not category.get("IsShowDropInfo") is bool:continue
		if seen.has(npc.ID):continue
		seen[npc.ID] = true
		selected.append({"npc":npc,"row":raw})
		trace.selected.append({"npc_id":npc.ID,"drop_row_id":raw.ID,"bless":raw.Bless,"required_quest_id":raw.RequiredQuestID})
		if selected.size()>=limit:break
	var item: Dictionary = record(id)
	if not check(not item.is_empty(),"selected original item has its native record #%d" % id):return found
	item["source_m_item_id"] = id; item["bless_state"] = "normal"
	for choice: Dictionary in selected:
		var npc: Dictionary = choice.npc
		var document: Dictionary = D._current_source_document({"source_input_identity":SOURCE.identity(),"current_source_admitted":true,"source_npc_id":int(npc.ID),"source_sprite_id":npc.get("Sprite"),"source_desc_id":npc.get("DescId"),"source_name":npc.get("Name")})
		if not check(not document.is_empty(),"selected original NPC membership #%d: %s" % [int(npc.ID),D._current_input_problem]):return []
		var rows: Array = document.get("drops",{}).get(str(int(npc.ID)),[]).filter(func(row: Dictionary) -> bool: return row.get("ID")==choice.row.ID)
		if not check(rows.size()==1,"selected original drop row reaches membership #%d" % int(choice.row.ID)):return []
		var proof: Dictionary = {"source_snapshot":"patch523","source_npc_id":int(npc.ID),"source_item_class_id":id,"bless_raw":1,"bless_state":"normal","required_quest_id":0,"source_rows":[rows[0].duplicate(true)],"selection_policy":"host_uniform_distinct_items_then_distinct_variants","quantity_policy":"host_one"}
		var candidate: Dictionary = item.duplicate(true); candidate["source_m_drop_proof"] = proof
		var problem: String = ACQUIRE._proof_problem(candidate,proof,1)
		trace.proofs.append({"npc_id":npc.ID,"drop_row_id":choice.row.ID,"problem":problem})
		if not check(problem.is_empty(),"selected original floor proof #%d / NPC #%d: %s" % [id,int(npc.ID),problem]):return []
		found.append({"item_name":str(item.name),"quantity":1,"item_record":candidate,"source_m_drop_proof":proof})
	return found

## The bag state a real floor pickup leaves (source523_ground_acquisition
## stages exactly this grant: the drop record with its monster proof), saved.
func floor_grant(world: Node, entry: Dictionary) -> bool:
	var instances: Dictionary = world.item_instances.duplicate(true)
	var staged: Dictionary = STACK.stage_grant(entry.item_record, 1, instances, {"kind":"source523_floor","floor_id":Crypto.new().generate_random_bytes(8).hex_encode(),"drop":entry.source_m_drop_proof.duplicate(true)})
	if not check(staged.get("ok",false), "floor grant staged"): return false
	var inventory: Dictionary = world.inventory.duplicate(true)
	inventory[str(entry.item_name)] = int(inventory.get(str(entry.item_name),0)) + 1
	if not check(world._save_game(true,{"inventory":inventory,"item_instances":staged.item_instances}) == OK, "floor grant save"): return false
	world.inventory = inventory; world.item_instances = staged.item_instances
	return true

## 2026-11-19 recording: the same original item from different monsters (and
## from the shop/quest grant path) sat in separate slots, because each stored
## record carries its own drop proof. Interleaved as in a real hunt.
func mixed_sources(world: Node) -> void:
	var materials: Array = floor_entries(MIXED_MATERIAL, 3)
	var hides: Array = floor_entries(LEATHER, 2)
	var fine: Array = floor_entries(FINE_LEATHER, 1)
	evidence["mixed_npcs"] = {"material_id":MIXED_MATERIAL,"material":materials.map(func(e: Dictionary) -> int: return int(e.source_m_drop_proof.source_npc_id)),"leather":hides.map(func(e: Dictionary) -> int: return int(e.source_m_drop_proof.source_npc_id))}
	if not check(materials.size() >= 2 and hides.size() >= 2, "original drop rows of allowed materials #%d/가죽 from at least two monsters" % MIXED_MATERIAL): return
	var before_material: int = int(world.inventory.get(str(record(MIXED_MATERIAL).name),0))
	var before_leather: int = int(world.inventory.get(str(record(LEATHER).name),0))
	for entry: Dictionary in [materials[0], materials[0], hides[0], materials[1], hides[1], materials[materials.size()-1], materials[0]]:
		if not floor_grant(world, entry): return
		world._refresh_inventory_hud() # what a pickup publishes
	evidence["mixed_after_pickups"] = {"material_id":MIXED_MATERIAL,"material":slots(world,MIXED_MATERIAL),"leather":slots(world,LEATHER)}
	var leather_entries: Array = world.item_instances.values().filter(func(e: Variant) -> bool: return e is Dictionary and e.get("name") == record(LEATHER).name)
	if leather_entries.size() > 1:
		var left: Dictionary = MERGE.stack_identity(leather_entries[0]); var right: Dictionary = MERGE.stack_identity(leather_entries[1])
		var keys: Array = []
		for key: Variant in left.keys() + right.keys():
			if left.get(key) != right.get(key): keys.append(str(key))
		if left.get("record") is Dictionary and right.get("record") is Dictionary:
			for key: Variant in left.record.keys() + right.record.keys():
				if left.record.get(key) != right.record.get(key): keys.append("record." + str(key))
		evidence["leather_identity_diff"] = keys
	check(slots(world,MIXED_MATERIAL) == [before_material+5], "material #%d from %d monsters adds 5 into one slot (%s)" % [MIXED_MATERIAL,materials.size(),str(slots(world,MIXED_MATERIAL))])
	check(slots(world,LEATHER).size() == 1 and slots(world,LEATHER)[0] == before_leather+2, "가죽 from 2 monsters joins the existing slot (%s)" % str(slots(world,LEATHER)))
	# Shop/quest/debug grants (patch523_item_inventory.stage, no drop proof).
	if grant(world, MIXED_MATERIAL, 3):
		world._update_hud()
		check(slots(world,MIXED_MATERIAL) == [before_material+8], "a granted (shop/quest path) stack joins the picked-up one (%s)" % str(slots(world,MIXED_MATERIAL)))
	if not fine.is_empty() and floor_grant(world, fine[0]):
		world._refresh_inventory_hud()
		check(slots(world,FINE_LEATHER).size() == 1 and slots(world,LEATHER).size() == 1, "고급 가죽 (another ID) never joins 가죽 (%s / %s)" % [str(slots(world,FINE_LEATHER)), str(slots(world,LEATHER))])
	check(world.patch523_owner_state_problem.is_empty() and STACK.state_error(world.inventory,world.item_instances,world.consumable_service.export_state(),world.warehouse.snapshot(),world._ground_drops_snapshot(),world.dormant_character_items()).is_empty(), "mixed-source merge validates")
	check(world._save_game(true) == OK, "mixed-source save")
	reload(world)
	check(slots(world,MIXED_MATERIAL) == [before_material+8] and slots(world,LEATHER).size() == 1, "mixed-source stacks survive a reload (%s / %s)" % [str(slots(world,MIXED_MATERIAL)), str(slots(world,LEATHER))])

func pick_up(world: Node, entry: Dictionary) -> bool:
	var spawned: Button = world._spawn_ground_drop(str(entry.item_name), world.player.global_position, 1, "", D.ground_metadata(entry))
	if not check(is_instance_valid(spawned), "floor drop spawned"): return false
	var collected: bool = await collect_id(world, str(spawned.get_meta("id")))
	return check(collected, "actual Main floor pickup")

## The existing pickup action on a live floor view: stand on it and respect
## its minimum visible lifetime (views can be re-created, so look it up by id).
func collect_id(world: Node, id: String) -> bool:
	var view: Button = null
	for step: int in range(80):
		await process_frame
		view = world.ground_loot.views.get(id)
		if is_instance_valid(view) and Time.get_ticks_msec() - int(view.get("visible_since")) >= world.ground_loot.MIN_VISIBLE_MS + 20: break
		await create_timer(0.05).timeout
	var floor: Dictionary = world.ground_loot.records.get(id, {})
	if not is_instance_valid(view) or floor.is_empty():
		evidence["pickup_problem_"+id] = "no live view"
		return false
	world.player.global_position = Vector2(float(floor.position[0]), float(floor.position[1]))
	var visible_since: int = int(view.get("visible_since"))
	view.pressed.emit()
	var selected: bool = world.loot_pickup.selected_id == id
	world.loot_pickup.pickup_button.pressed.emit()
	var ok: bool = selected and not world.ground_loot.records.has(id)
	if not ok: evidence["pickup_problem_"+id] = {"since_ms":Time.get_ticks_msec()-visible_since,"on_floor":world.ground_loot.records.has(id),"selected":selected}
	return ok

func shared_shop_materials(world: Node) -> void:
	var ids: Array[int] = [6241,129274,216053]
	# The old name-keyed shop amount (an Inven catalog record bound as
	# source_shop.legacy_material_keys) can no longer exist: 3f83d4ac4
	# (original 523 only, 2026-12-09) deleted catalog_v19, so no "inven"
	# shop record is registered and legacy_material_keys stays empty. The
	# earlier 2 units now come from a first receipted grant (the cash/shop
	# owner below), the 3 from a second; both still end in one slot.
	for id: int in ids:
		var native: Dictionary = record(id)
		if not check(not str(native.get("name","")).is_empty() and CASH.resolve(world,id).get("name") == native.name,
			"cash and registered shop use the exact source material #" + str(id)): return
		check(not world.source_shop.legacy_material_keys.has(id), "no Inven shop key is bound for #%d after the catalog deletion" % id)
		var bound: Dictionary = world.source_shop._resolve({"unit_id":4,"class_id":id,"amount":1},true,world.inventory,world.gold)
		check(bound.get("ok",false) and bound.binding.get("native_supply",false), "direct shop quote uses the receipted owner #" + str(id))
		if not grant(world,id,2): return
		if not grant(world,id,3): return
	var quest_row: Dictionary = SOURCE.row("Reward",81803).duplicate()
	quest_row["source_item"] = SOURCE.row("ItemClass",6241)
	var links: Array[Dictionary] = SOURCE.related("QuestReward","QuestID",75513)
	var quest: Dictionary = world.quest_item_provider.resolve(quest_row)
	check(links.any(func(row: Dictionary) -> bool: return row.RewardID == 81803) and quest.get("record",{}).get("name") == record(6241).name,
		"the original quest reward #81803 uses the same native material owner")
	var owned_before: Dictionary = world.item_instances.duplicate(true)
	var inventory_before: Dictionary = world.inventory.duplicate(true)
	var prev_protection: bool = world.source_item_save_blocked
	world.source_item_save_blocked = true
	check(not world.source_shop.reconcile_material_stacks() and world.inventory == inventory_before and world.item_instances == owned_before,
		"a blocked save cannot move or duplicate any legacy amount")
	world.source_item_save_blocked = prev_protection
	check(world._save_game(true) == OK, "both receipted grants are saved beside each other on disk")
	reload(world)
	var restored: Dictionary = {}
	for id: int in ids:
		var count: Array = slots(world,id)
		restored[id] = {"slots":count,"total":world.inventory.get(record(id).name)}
		check(count == [5] and int(world.inventory.get(record(id).name,0)) == 5, "the earlier and the current grant share one slot on load #%d: %s" % [id,str(restored[id])])
	evidence["materials_after_load"] = restored
	var chosen: Dictionary = {}
	var box_id: int = 151853
	for entry: Dictionary in CASH.definition(box_id).get("entries",[]):
		if entry.get("item_class_id") == 129274 and entry.get("bless",1) == 1 and entry.get("enchant",0) == 0:
			chosen = entry
			break
	if check(not chosen.is_empty(), "the actual 523 cash-box row supplies Pandora collection pieces"):
		var box: Dictionary = CASH.resolve(world,box_id)
		world.inventory[str(box.name)] = 1
		var opened: Dictionary = CASH.open(world,str(box.name),[chosen])
		check(opened.get("ok",false) and not world.inventory.has(str(box.name)), "committed cash-box result consumes one box")
		world._refresh_inventory_hud()
		check(slots(world,129274) == [5 + int(chosen.amount)], "cash-box reward joins the restored exact stack")
	check(world._save_game(true) == OK, "mixed material stacks preserve the ownership ledger on save")
	reload(world)
	check(slots(world,6241) == [5] and slots(world,216053) == [5], "both other exact stacks survive a fresh load")
	check(not world.source_shop.reconcile_material_stacks(), "no old stock can be reassigned twice")

func old_arc_quest_reward(world: Node) -> void:
	var quest_id: String = "m523:quest:75513"
	var quest: Dictionary = world.quest_service.full_quest(quest_id)
	if not check(not quest.is_empty(), "the actual resource registers the original Arc quest"): return
	var plan: Dictionary = world.quest_service.source.reward_plan(quest, {"class_id":0})
	var candidates: Array = plan.get("items", []).filter(func(item: Dictionary) -> bool: return item.source_reward_id == 81803)
	if not check(candidates.size() == 1 and candidates[0].record.get("source_pending_use", false),
		"the real reward planner creates the old held form of #81803"): return
	var pending: Dictionary = candidates[0].record
	var quantity: int = int(candidates[0].quantity)
	var uid: String = str(world.next_item_instance_id)
	world.next_item_instance_id += 1
	var receipt: Dictionary = {"schema":1,"quest_id":quest_id,"reward_id":81803,"item_class_id":6241,
		"bless_code_id":1,"source_sha256":world.quest_service.source.SOURCE_SHA,"quantity":quantity}
	world.quest_service.claimed[quest_id] = true
	world.item_instances[uid] = {"name":pending.name,"level":0,"record":pending,
		"source_reward_quantity":quantity,"quest_reward_receipt":receipt}
	world.inventory[pending.name] = quantity
	world.ui_preferences.item_locks[pending.name + "@@@" + uid] = true
	check(not world.quest_item_provider.reconcile_held_arc_material(world) and slots(world,6241) == [5] and world.item_instances.has(uid),
		"a locked held reward keeps its original item and quantity")
	world.ui_preferences.item_locks.erase(pending.name + "@@@" + uid)
	check(world._save_game(true) == OK, "the legacy held reward can be read from a real save")
	var original_save: String = FileAccess.get_sha256(world.save_path())
	world.source_item_save_blocked = true
	check(not world.quest_item_provider.reconcile_held_arc_material(world) and slots(world,6241) == [5]
		and world.item_instances.has(uid) and FileAccess.get_sha256(world.save_path()) == original_save,
		"a rejected save boundary preserves both kinds of inventory and the saved file")
	world.source_item_save_blocked = false
	reload(world)
	var merged_count: Array = slots(world,6241)
	check(not world.inventory.has(pending.name) and not world.item_instances.has(uid) and merged_count == [5 + quantity],
		"load folds the old quest item into the existing exact Arc stack: " + str(merged_count))
	# 영수증 단순화 (a9dfd3b71, user 2026-12-05): loading keeps no merge
	# journal. The quest ledger owns the acquisition identity; the surviving
	# stack's flat receipt holds the exact item and the merged count.
	var journal: Dictionary = world.consumable_service.export_state().get(MERGE.MERGES, {})
	var retained: bool = journal.is_empty()
	var arc_stacks: int = 0
	for held_id: String in world.item_instances:
		var held: Dictionary = world.item_instances[held_id]
		if held.get("name") != record(6241).name: continue
		arc_stacks += 1
		retained = retained and COMPACT.is_flat(held_id,held) and int(held[STACK.RECEIPT].item_class_id) == receipt.item_class_id \
			and int(held[STACK.RECEIPT].granted_quantity) == 5 + quantity
	retained = retained and arc_stacks == 1
	var claims: Array = world.quest_service.item_grants.get(quest_id, [])
	check(retained and claims.size() == 1 and claims[0].reward_id == receipt.reward_id and claims[0].item_class_id == receipt.item_class_id
		and claims[0].quantity == receipt.quantity and claims[0].bless_raw == receipt.bless_code_id and world.quest_service.claimed[quest_id],
		"the same quest and exact reward quantity are retained in the existing claim ledger")
	check(world._save_game(true) == OK, "the moved reward and its provenance persist atomically")
	reload(world)
	check(slots(world,6241) == [5 + quantity] and not world.quest_item_provider.reconcile_held_arc_material(world),
		"the transferred reward survives a second load without being reissued")
	evidence["old_arc_quest_stack"] = merged_count

func runtime() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	# CI Core tests share user://: put back whatever save this test found.
	var save_file: String = world.save_path()
	var had_save: bool = FileAccess.file_exists(save_file)
	var saved_bytes: PackedByteArray = FileAccess.get_file_as_bytes(save_file) if had_save else PackedByteArray()
	world.field_population.set_process(false); world.player.set_physics_process(false); world.player.auto_enabled = false
	world._clear_monsters(); world._clear_drops()
	world.inventory = {}; world.item_instances = {}
	var save_result: Error = world._save_game(true)
	if not check(save_result == OK, "clean bag save: " + error_string(save_result)):
		await _restore_fixture_save(world,save_file,had_save,saved_bytes)
		return
	shared_shop_materials(world)
	old_arc_quest_reward(world)
	if "--shared-material-sources-only" in OS.get_cmdline_user_args():
		await _restore_fixture_save(world,save_file,had_save,saved_bytes)
		return
	# Old save shape: one receipted stack per grant (as the bag showed it).
	for index: int in range(3):
		if not grant(world, LEATHER, 2): break
	for index: int in range(3):
		if not grant(world, POTION, 2): break
	for index: int in range(2):
		if not grant(world, SCROLL, 5): break
	for index: int in range(2):
		if not grant(world, ARMOR, 1): break
	if not grant(world, FINE_LEATHER, 2): pass
	evidence["old_save_slots"] = {"leather":slots(world,LEATHER),"potion":slots(world,POTION),"scroll":slots(world,SCROLL),"armor":slots(world,ARMOR)}
	check(slots(world,LEATHER).size() == 3 and slots(world,POTION).size() == 3 and slots(world,SCROLL).size() == 2, "old shape: one slot per grant")
	# One split stack is partly used (use-ledger row) before the merge.
	var leather_ids: Array = []
	for uid: String in world.item_instances:
		if world.item_instances[uid].get("name") == record(LEATHER).name: leather_ids.append(uid)
	var used_id: String = str(leather_ids[1])
	var owned: Dictionary = STACK.proof(world,used_id)
	var debit: Dictionary = STACK.stage_debit(world,[{"physical_id":used_id,"quantity":1,"expected_quantity":owned.remaining,"expected_remaining":int(owned.remaining)-1,"source_native_stack_receipt":owned.receipt}])
	check(debit.get("ok",false), "debit staged: %s" % str(debit.get("reason",debit.get("error",""))))
	if debit.get("ok",false):
		check(world._save_game(true,debit.overrides) == OK, "debit save")
		world.inventory = debit.overrides.inventory; world.item_instances = debit.overrides.item_instances; world.consumable_service.import_state(debit.overrides.consumable_state)
	var potion_ids: Array = []
	for uid: String in world.item_instances:
		if world.item_instances[uid].get("name") == record(POTION).name: potion_ids.append(uid)
	var potion_owned: Dictionary = STACK.proof(world,str(potion_ids[1]))
	var potion_debit: Dictionary = STACK.stage_debit(world,[{"physical_id":str(potion_ids[1]),"quantity":1,"expected_quantity":potion_owned.remaining,"expected_remaining":int(potion_owned.remaining)-1,"source_native_stack_receipt":potion_owned.receipt}])
	if check(potion_debit.get("ok",false), "potion debit staged"):
		check(world._save_game(true,potion_debit.overrides) == OK, "potion debit save")
		world.inventory = potion_debit.overrides.inventory; world.item_instances = potion_debit.overrides.item_instances; world.consumable_service.import_state(potion_debit.overrides.consumable_state)
	world.ui_preferences.item_locks[str(record(SCROLL).name)+"@@@"+str(world.item_instances.keys().filter(func(id: String) -> bool: return world.item_instances[id].get("name")==record(SCROLL).name)[1])] = true
	var counts_before: Dictionary = counts(world)
	var weight_before: int = world._inventory_total_weight()
	var ledger_before: Dictionary = world.consumable_service.export_state().get(STACK.USES,{}).duplicate(true)
	var receipts_before: Dictionary = {}
	for uid: String in world.item_instances:
		if world.item_instances[uid].has(STACK.RECEIPT): receipts_before[uid] = world.item_instances[uid][STACK.RECEIPT].duplicate(true)
	check(world._save_game(true) == OK, "old-shape save")
	reload(world)
	var after_load: Dictionary = {"leather":slots(world,LEATHER),"potion":slots(world,POTION),"scroll":slots(world,SCROLL),"armor":slots(world,ARMOR)}
	evidence["after_load_slots"] = after_load
	check(after_load.leather == [5], "3 leather grants of 2 (1 used) -> one slot of 5")
	check(after_load.potion == [5], "3 potion grants of 2 (1 used) -> one slot of 5")
	check(after_load.scroll == [5,5], "a locked scroll stack and an unlocked one keep their separate quantities")
	check(after_load.armor == [1,1], "2 pieces of the same equipment item ID stay 2 separate instances")
	var armor_ids: Array = world.item_instances.keys().filter(func(id: String) -> bool: return world.item_instances[id].get("name")==record(ARMOR).name)
	check(armor_ids.size() == 2 and armor_ids[0] != armor_ids[1], "each equipment piece keeps its own physical ID")
	check(slots(world,FINE_LEATHER) == [2] and record(FINE_LEATHER).name != record(LEATHER).name, "a different item ID (고급 가죽) never merges into 가죽")
	var foreign: Dictionary = MERGE.plan({"a":{"name":"x","level":0,"record":{"slot":"weapon"},"source_native_stack_receipt":{}},"b":{"name":"x","level":0,"record":{"slot":"weapon"},"source_native_stack_receipt":{}}},{},{})
	check(not foreign.get("changed",true), "unproven/equipment-shaped entries are never merged")
	evidence["count_diff_after_load"] = diff(counts_before, counts(world))
	check(diff(counts_before, counts(world)).is_empty(), "bag counts unchanged by the merge")
	check(world._inventory_total_weight() == weight_before, "carried weight unchanged (%d)" % weight_before)
	check(world.patch523_owner_state_problem.is_empty(), "no owner problem after merge: " + world.patch523_owner_state_problem)
	# 영수증 단순화 (a9dfd3b71 "Receipts hold only item ID, bless and count;
	# drop ledger, merge and partition history", user 2026-12-05,
	# scripts/loot/native_stack_compact.gd): loading flattens every receipted
	# stack to a first-grant receipt of its remaining count and keeps no merge
	# journal and no use-ledger row of a flattened stack. The absorbed stacks'
	# receipts and the used stack's history are no longer kept; what is kept
	# is each survivor's item, bless and exact remaining count.
	var journal: Dictionary = world.consumable_service.export_state().get(MERGE.MERGES,{})
	check(journal.is_empty(), "no merge journal is kept after the load (%d events)" % journal.size())
	var all_flat: bool = true
	var receipt_units: Dictionary = {}
	var before_units: Dictionary = {}
	for uid: String in world.item_instances:
		var held: Dictionary = world.item_instances[uid]
		if not held.has(STACK.RECEIPT): continue
		if not COMPACT.is_flat(uid,held): all_flat = false
		var key: String = "%d:%d" % [int(held[STACK.RECEIPT].item_class_id), int(held[STACK.RECEIPT].bless_raw)]
		receipt_units[key] = int(receipt_units.get(key,0)) + int(held[STACK.QUANTITY])
	for uid: String in receipts_before:
		var key: String = "%d:%d" % [int(receipts_before[uid].item_class_id), int(receipts_before[uid].bless_raw)]
		before_units[key] = true
	check(all_flat, "every surviving stack holds a flat receipt of its remaining count")
	check(receipt_units.get("%d:1" % LEATHER) == 5 and receipt_units.get("%d:1" % POTION) == 5 and before_units.keys().all(func(key: String) -> bool: return receipt_units.has(key)),
		"each absorbed stack's item and bless survive in the merged receipts, used units not restored: " + str(receipt_units))
	var ledger_after: Dictionary = world.consumable_service.export_state().get(STACK.USES,{})
	check(not ledger_after.has(used_id) and ledger_after.keys().all(func(uid: Variant) -> bool: return not world.item_instances.has(str(uid))),
		"no use-ledger row is kept for a flattened stack (%d before, %d after)" % [ledger_before.size(), ledger_after.size()])
	var scroll_locks: Array[bool] = []
	for uid: String in world.item_instances:
		if world.item_instances[uid].get("name") == record(SCROLL).name: scroll_locks.append(world._item_locked(str(record(SCROLL).name), uid))
	check(scroll_locks.size()==2 and scroll_locks[0]!=scroll_locks[1], "only the selected scroll stack is locked")
	evidence["journal_events"] = journal.size()
	check(STACK.state_error(world.inventory,world.item_instances,world.consumable_service.export_state(),world.warehouse.snapshot(),world._ground_drops_snapshot(),world.dormant_character_items()).is_empty(), "merged state validates")
	check(world._save_game(true) == OK, "merged save")
	reload(world)
	check(slots(world,LEATHER) == [5] and slots(world,POTION) == [5] and slots(world,SCROLL) == [5,5] and diff(counts_before, counts(world)).is_empty(), "merged and separately locked stacks survive another reload")
	# Floor pickups of one original material end in one slot. Let the reload's
	# deferred map/floor restoration settle first.
	for frame: int in range(30): await process_frame
	var entry: Dictionary = floor_entry(HALPAS)
	if entry.is_empty():
		var document: Dictionary = D.data()
		var sample: Dictionary = {"drop_npcs":document.get("drops",{}).size(),"npcs":document.get("npcs",{}).size(),"pack":D.pack_identity().get("schema")}
		for npc_key: Variant in document.get("drops",{}):
			var rows: Array = document.drops[npc_key]
			if rows.is_empty(): continue
			sample["npc_key"] = str(npc_key); sample["row"] = rows[0]; sample["npc"] = document.get("npcs",{}).get(str(npc_key),{}).keys()
			var id: int = int(rows[0].get("ItemClassID",0)); var item: Dictionary = record(id); item["source_m_item_id"] = id
			var proof: Dictionary = {"source_snapshot":"patch523","source_npc_id":int(npc_key),"source_item_class_id":id,"bless_raw":int(rows[0].get("Bless",0)),"required_quest_id":0,"source_rows":[rows[0]],"selection_policy":"host_uniform_distinct_items_then_distinct_variants","quantity_policy":"host_one"}
			item["source_bless_raw"] = item.get("source_bless_raw")
			sample["problem"] = ACQUIRE._proof_problem(item,proof,1)
			break
		evidence["floor_debug"] = sample
	if check(not entry.is_empty(), "an unconditional original drop row of a stackable material"):
		var dropped_id: int = int(entry.item_record.source_item_class_id)
		evidence["floor_item"] = {"id":dropped_id,"name":str(entry.item_name),"npc":int(entry.source_m_drop_proof.source_npc_id)}
		var seen: Array = []
		for index: int in range(4):
			if not await pick_up(world, entry): break
			seen.append(slots(world,dropped_id))
		evidence["floor_pickups"] = seen
		check(seen == [[1],[2],[3],[4]], "4 floor pickups -> one slot growing 1..4")
	# Drop one leather to the floor (partition) and pick it back up.
	var leather_uid: String = ""
	for uid: String in world.item_instances:
		if world.item_instances[uid].get("name") == record(LEATHER).name: leather_uid = uid
	var dropped: Dictionary = STACK.drop(world, str(record(LEATHER).name)+"@@@"+leather_uid, world.player.global_position)
	if check(dropped.get("ok",false), "drop 1 leather: %s" % str(dropped.get("reason",""))):
		check(slots(world,LEATHER) == [4], "4 leather left in the bag")
		var floor_id: String = ""
		for id: String in world.ground_loot.records:
			if world.ground_loot.records[id].get("item_name") == record(LEATHER).name: floor_id = id
		check(await collect_id(world, floor_id), "re-pickup of the dropped leather (%s)" % str(evidence.get("pickup_problem_"+floor_id,"")))
		check(slots(world,LEATHER) == [5], "re-picked leather merges back into one slot of 5 (%s)" % str(slots(world,LEATHER)))
	mixed_sources(world)
	# Original MaxStackAmount caps one stack.
	var halpas_before: int = int(world.inventory.get(str(record(HALPAS).name),0))
	if grant(world, HALPAS, 9999) and grant(world, HALPAS, 3) and grant(world, HALPAS, 1):
		world._update_hud()
		evidence["cap_slots"] = slots(world,HALPAS)
		# The later 3 and 1 fit the existing partial stack. The 9999-unit receipt
		# needs its own slot because these receipts are folded as whole units.
		var capped: Array = slots(world,HALPAS)
		capped.sort()
		check(capped == [halpas_before+4,9999], "later small stacks fill the first partial slot without exceeding the source cap (%s)" % str(capped))
		check(slots(world,HALPAS).all(func(amount: int) -> bool: return amount <= 10000) and int(world.inventory.get(str(record(HALPAS).name),0)) == halpas_before+9999+3+1, "no slot passes the original cap and the total is kept")
	var final_counts: Dictionary = counts(world)
	check(world._save_game(true) == OK, "final save")
	reload(world)
	evidence["final_slots"] = {"leather":slots(world,LEATHER),"potion":slots(world,POTION),"scroll":slots(world,SCROLL),"armor":slots(world,ARMOR),"halpas":slots(world,HALPAS)}
	evidence["count_diff_final"] = diff(final_counts, counts(world))
	check(diff(final_counts, counts(world)).is_empty() and world.patch523_owner_state_problem.is_empty(), "final reload keeps counts and ownership")
	await _restore_fixture_save(world,save_file,had_save,saved_bytes)

func _restore_fixture_save(world: Node, path: String, had_save: bool, bytes: PackedByteArray) -> void:
	world.queue_free()
	await process_frame
	if had_save:
		var restore := FileAccess.open(path, FileAccess.WRITE)
		if restore != null: restore.store_buffer(bytes); restore.close()
	elif FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

## Exercise the actual World fold boundary even without a private pack.
## Only candidate proof is substituted; write/validate/commit are real.
func public_world_fold_path() -> void:
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.ground_loot.records["plain-expired"]={"id":"plain-expired","map_id":"not-current","position":[0,0],"expires_at":0.0}
	var old_instances: Dictionary=world.item_instances
	var old_inventory: Dictionary=world.inventory
	var old_locks: Dictionary=world.ui_preferences.get("item_locks",{})
	var save_path: String=world.save_path()
	var save_hash: String=FileAccess.get_sha256(save_path) if FileAccess.file_exists(save_path) else ""
	var expiry_count: int=world.ground_loot.revision
	world.inventory={"fixture":4}
	world.item_instances={}
	world.ui_preferences["item_locks"]={"fixture@@@a":true}
	STACK.clear_proof_cache()
	STACK._select_proof_archive()
	for uid: String in ["a","b"]:
		var projected: Dictionary={"name":"fixture","slot":"material","source_item_class_id":11}
		var receipt: Dictionary={"schema":1,"issued_physical_id":uid,"item_class_id":11,"bless_raw":1,
			"granted_quantity":2,"source_original_item":{"MaxStackAmount":4}}
		var entry: Dictionary={"name":"fixture","level":0,"record":projected,STACK.RECEIPT:receipt,STACK.QUANTITY:2}
		world.item_instances[uid]=entry
		STACK._proof_cache[uid]=[entry.duplicate(true),{"record":projected,"receipt":receipt,"remaining":2,"used":0,"transferred":0}]
	var before: Dictionary=world.item_instances.duplicate(true)
	FOLD_HITCH._details.clear()
	check(world._merge_native_stacks()==0 and FOLD_HITCH._details.has("loot.fold_plan")
		and not FOLD_HITCH._details.has("loot.fold_owner_snapshot") and world.ground_loot.revision==expiry_count+1,
		"world no-op fold keeps the existing floor prune but skips owner snapshots")
	world.ui_preferences["item_locks"].clear()
	FOLD_HITCH._details.clear()
	check(world._merge_native_stacks()==0 and FOLD_HITCH._details.has("loot.fold_owner_snapshot")
		and FOLD_HITCH._details.has("loot.fold_validate") and world.item_instances==before,
		"changed inputs in the same frame are evaluated; unproven real commit is rejected")
	check((FileAccess.get_sha256(save_path) if FileAccess.file_exists(save_path) else "")==save_hash,
		"failed owner proof does not change the save")
	world.item_instances=old_instances
	world.inventory=old_inventory
	world.ui_preferences["item_locks"]=old_locks
	STACK.clear_proof_cache()
	world.queue_free()
	await process_frame

func run() -> void:
	rules()
	if OS.get_environment("TWILIGHT_CHECK_FOLD_WORLD")=="1":
		await public_world_fold_path()
	if OS.get_environment("TWILIGHT_BENCH_LEDGER_COMPARE")=="1": _ledger_compare_benchmark()
	if not SOURCE.not_installed():
		await runtime()
	print("ITEM_STACKING523_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed(), "original stacks on actual Main")))
	quit(0 if failures.is_empty() else 1)
