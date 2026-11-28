extends SceneTree
## Real TemplateStore format fixtures: optional binding expansion must match
## the old full() bytes/order/copies and retain every generic/cache fallback.
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const NATIVE = preload("res://scripts/loot/current523_native_item_projection.gd")
const RULES = preload("res://scripts/crafting/patch523_rules.gd")
const CURRENT = preload("res://scripts/crafting/patch523_rules_projection.gd")
const OLD = preload("res://tests/fixtures/rules_cold_legacy/legacy_projection.gd")
var checks: int = 0
var failures: Array[String] = []
class OverrideStore extends NATIVE.TemplateStore:
	var record_calls: int = 0
	func record(_id: String) -> Variant:
		record_calls += 1
		return {"name":"override provider","source_item_class_id":7,"source_class_ids":[99]}
class Generic extends RefCounted:
	var records: Dictionary = {}
	var calls: int = 0
	func record(id: String) -> Variant:
		calls += 1
		return records.get(id)
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)
func same(a: Variant, b: Variant) -> bool:
	return typeof(a) == typeof(b) and var_to_bytes(a) == var_to_bytes(b)
func put(file: FileAccess, offsets: Dictionary, id: String, light: Variant, heavy: Variant) -> void:
	offsets[id] = file.get_position()
	file.store_var(light); file.store_var(heavy)
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var path: String = "user://equipment-binding-fusion-fixture.bin"
	var output := FileAccess.open(path,FileAccess.WRITE)
	var offsets: Dictionary = {}
	var light: Dictionary = {"name":"light name","source_item_class_id":7,"source_use_spec":{"from":"light","nested":[1,2]}}
	var heavy: Dictionary = {"keys":["name","source_use_spec","source_class_ids","not_heavy","source_item_class_id"],
		"fields":{"source_use_spec":{"from":"heavy"},"source_class_ids":[1,2],"not_heavy":"must not leak"}}
	put(output,offsets,"7",light,heavy)
	put(output,offsets,"8",{}, {"keys":[],"fields":{}})
	put(output,offsets,"9",{"unused_nonheavy":1}, {"keys":["unused_nonheavy"],"fields":{}})
	put(output,offsets,"10",{FIELDS.MARK:false,"source_item_class_id":10}, {"keys":[FIELDS.MARK,"source_use_spec","source_item_class_id"],"fields":{"source_use_spec":{"v":[1]}}})
	put(output,offsets,"11",{"name":"duplicate"}, {"keys":["name","source_class_ids","name","source_class_ids"],"fields":{"source_class_ids":[6]}})
	put(output,offsets,"12","malformed light", {"keys":[],"fields":{}})
	put(output,offsets,"13",{}, {"keys":"malformed keys","fields":{}})
	put(output,offsets,"14",{}, {"keys":[],"fields":"malformed fields"})
	var typed: Array[Dictionary] = [{"nested":[4]}]
	var readonly: Array = [{"nested":[5]}]
	readonly.make_read_only()
	var shared: Dictionary = {"nested":[{"values":[6]}]}
	shared.make_read_only()
	put(output,offsets,"15",{"source_use_spec":{"nested":[{"values":[3]}]}},
		{"keys":["source_use_spec","source_class_ids","source_equip_slot_ids","source_original_item","source_unhandled_bonuses","source_mapped_bonuses"],
		"fields":{"source_class_ids":typed,"source_equip_slot_ids":readonly,"source_original_item":shared,"source_unhandled_bonuses":shared,"source_mapped_bonuses":PackedInt32Array([7,8])}})
	put(output,offsets,"16",{"name":"weight","source_weight_unit":"unverified_source_units","source_weight":5}, {"keys":["name","source_weight_unit","source_original_item","source_weight"],"fields":{"source_original_item":{"ID":16,"Weight":5,"nested":[1]}}})
	for id: int in range(100,240):
		put(output,offsets,str(id),{"name":"item"+str(id),"source_item_class_id":id}, {"keys":["name","source_class_ids","source_item_class_id"],"fields":{"source_class_ids":[id]}})
	# IDs past the template cache limit for the eviction check (CACHE_LIMIT + 12).
	for id: int in range(5000,5000+FIELDS.CACHE_LIMIT+12):
		put(output,offsets,str(id),{"name":"item"+str(id),"source_item_class_id":id}, {"keys":["name","source_class_ids","source_item_class_id"],"fields":{"source_class_ids":[id]}})
	output.close()
	var store := NATIVE.TemplateStore.new()
	store.file = FileAccess.open(path,FileAccess.READ)
	store.offsets = offsets
	store.interning = false
	check(store.get_script().get_base_script() == null, "actual nested builtin-based TemplateStore is eligible")
	var own: Dictionary = {FIELDS.MARK:true,"source_item_class_id":7,"name":"own name","own_extra":{"v":[3]}}
	var edited: Dictionary = own.duplicate(true)
	edited.source_class_ids = [99]
	var cases: Array[Dictionary] = [own,edited]
	for id: int in [8,9,10,11,12,13,14,404]: cases.append({FIELDS.MARK:true,"source_item_class_id":id,"name":"own"+str(id),"extra":id})
	for record: Dictionary in cases:
		FIELDS.bind(store)
		var before: Dictionary = FIELDS.full(record)
		FIELDS.bind(store)
		var after: Dictionary = FIELDS._full_for_binding(record)
		check(same(before,after), "exact full bytes for "+str(record.source_item_class_id))
		if int(record.source_item_class_id) in [7,10,11]:
			check(not FIELDS._cache.has(str(record.source_item_class_id)), "real uncached template fused without a duplicate template dictionary "+str(record.source_item_class_id))
		else:
			check(FIELDS._cache.has(str(record.source_item_class_id)), "unusable template retains generic record read/cache "+str(record.source_item_class_id))
		check(not after.has("not_heavy"), "absent nonheavy fields remain absent")
	FIELDS.bind(store)
	var full: Dictionary = FIELDS._full_for_binding(own)
	check(full.keys() == ["name","source_use_spec","source_class_ids","source_item_class_id","own_extra"], "template key order then own extras")
	check(full.source_use_spec.from == "light", "light value wins over duplicate heavy value")
	(full.source_class_ids as Array).append(77)
	check(store.record("7").source_class_ids == [1,2], "heavy returned values remain isolated")
	(full.own_extra.v as Array).append(8)
	check(own.own_extra.v == [3,8], "own override references remain shared as historical full")
	own.own_extra.v.pop_back()
	# FileAccess var decoding owns each container; mutations of one expansion
	# cannot reach another expansion, a cached public read, or the input fixture.
	var nested_own: Dictionary = {FIELDS.MARK:true,"source_item_class_id":15}
	FIELDS.bind(store)
	var nested_before: Dictionary = FIELDS.full(nested_own)
	FIELDS.bind(store)
	var nested_after: Dictionary = FIELDS._full_for_binding(nested_own)
	var decoded_before: Dictionary = store.record("15")
	check(same(nested_before,nested_after), "fresh nested/typed/readonly values preserve exact legacy bytes")
	check(nested_after.source_class_ids.is_typed() and nested_after.source_class_ids.get_typed_builtin() == TYPE_DICTIONARY, "decoded typed arrays retain their element type")
	check(nested_before.source_equip_slot_ids.is_read_only() == nested_after.source_equip_slot_ids.is_read_only(), "read-only array flags match legacy decoded copy")
	check(nested_before.source_original_item.is_read_only() == nested_after.source_original_item.is_read_only(), "read-only dictionary flags match legacy decoded copy")
	check(not is_same(nested_after.source_original_item,nested_after.source_unhandled_bonuses), "FileAccess decodes repeated serialized containers independently")
	check(not is_same(nested_before.source_original_item,nested_after.source_original_item), "fresh FileAccess read does not alias the public template cache")
	nested_after.source_use_spec.nested[0].values.append(30)
	nested_after.source_class_ids[0].nested.append(40)
	nested_after.source_equip_slot_ids[0].nested.append(50)
	nested_after.source_original_item.nested[0].values.append(60)
	nested_after.source_mapped_bonuses.append(70)
	check(nested_after.source_unhandled_bonuses.nested[0].values == [6], "decoded sibling fields remain independent")
	check(same(FIELDS._full_for_binding(nested_own),nested_before), "second uncached expansion owns independent nested containers")
	check(same(store.record("15"),decoded_before), "fresh record read is unchanged after expansion mutation")
	check(typed[0].nested == [4] and readonly[0].nested == [5] and shared.nested[0].values == [6], "source typed/readonly/nested fixture containers remain unchanged")
	check(not FIELDS._cache.has("15"), "fresh expansion never installs decoded fields into public cache")
	var nested_override: Dictionary = {FIELDS.MARK:true,"source_item_class_id":15,"source_use_spec":{"values":[9]}}
	var override_result: Dictionary = FIELDS._full_for_binding(nested_override)
	override_result.source_use_spec.values.append(10)
	check(nested_override.source_use_spec.values == [9,10], "own heavy-field override retains historical nested alias")
	check(readonly.is_read_only() and shared.is_read_only(), "input read-only containers retain their protection")
	# Existing cache entries, including an empty miss, are authoritative.
	FIELDS.bind(store)
	var cached: Dictionary = FIELDS.full(own)
	var saved_file: FileAccess = store.file
	store.file = null
	check(same(FIELDS._full_for_binding(own),cached), "existing cached template is never bypassed")
	store.file = saved_file
	var missing: Dictionary = {FIELDS.MARK:true,"source_item_class_id":404,"name":"missing"}
	var cached_missing: Dictionary = FIELDS.full(missing)
	store.offsets["404"] = offsets["7"]
	store.file = null
	check(same(FIELDS._full_for_binding(missing),cached_missing), "cached empty miss retains snapshot semantics")
	store.file = saved_file
	store.offsets.erase("404")
	# Public full, normal records and generic/mock stores remain unchanged.
	FIELDS.bind(store)
	store.file = null
	var ordinary: Dictionary = {FIELDS.MARK:false,"source_item_class_id":7,"name":"plain"}
	check(FIELDS._full_for_binding(ordinary) == ordinary, "marker false remains ordinary")
	check(FIELDS._full_for_binding(null) == null and FIELDS._full_for_binding([1,2]) == [1,2], "non-record values remain unchanged")
	store.file = saved_file
	var generic := Generic.new(); generic.records["7"] = store.record("7")
	FIELDS.bind(generic)
	check(same(FIELDS._full_for_binding(own),FIELDS.full(own)) and generic.calls == 1, "generic store stays on original full cache path")
	FIELDS.bind(null)
	check(not FIELDS._full_for_binding(own).has(FIELDS.MARK), "unbound store retains orphan behavior")
	var subclass := OverrideStore.new()
	subclass.interning = false; subclass.file = store.file; subclass.offsets = offsets
	check(subclass.get_script().get_base_script() != null, "record override subclass is ineligible")
	FIELDS.bind(subclass)
	check(FIELDS._full_for_binding(own).source_class_ids == [99] and subclass.record_calls == 1, "inherited optimization never bypasses subclass record override")
	# Interning has observable pool side effects and uses the old reader.
	store.interning = true; store.strings.clear()
	FIELDS.bind(store)
	var interned: Dictionary = FIELDS._full_for_binding(own)
	check(FIELDS._cache.has("7") and not store.strings.is_empty(), "interning keeps original record/string pooling")
	FIELDS.bind(store)
	check(same(interned,FIELDS.full(own)), "interning values/order unchanged")
	store.interning = false
	# The public CACHE_LIMIT-entry cache remains bounded and existing hot IDs win.
	FIELDS.bind(store)
	var last_id: int = 5000 + FIELDS.CACHE_LIMIT + 11
	for id: int in range(5000,last_id+1): FIELDS.full({FIELDS.MARK:true,"source_item_class_id":id,"name":"item"+str(id)})
	check(FIELDS._cache.size() == FIELDS.CACHE_LIMIT and not FIELDS._cache.has("5000") and FIELDS._cache.has(str(last_id)), "public full cache eviction contract retained")
	store.file = null
	check(FIELDS._full_for_binding({FIELDS.MARK:true,"source_item_class_id":last_id,"name":"item"+str(last_id)}).source_class_ids == [last_id], "cached ID after boundary stays on cache")
	store.file = saved_file
	check(FIELDS._full_for_binding({FIELDS.MARK:true,"source_item_class_id":5000,"name":"item5000"}).source_class_ids == [5000] and not FIELDS._cache.has("5000"), "evicted valid ID can use bounded fusion")
	check(FIELDS._cache.size() <= FIELDS.CACHE_LIMIT, "fusion introduces no unbounded field cache")
	check(RULES._binding_thread_values_safe({"values":[null,true,1,1.5,"한글",PackedInt32Array([1,2])]}),"immutable JSON-like worker inputs")
	check(not RULES._binding_thread_values_safe([RefCounted.new()]),"foreign object stays sequential")
	check(not RULES._binding_thread_values_safe({1:"foreign key"}),"foreign key stays sequential")
	var cycle: Array=[];cycle.append(cycle)
	check(not RULES._binding_thread_values_safe(cycle),"cyclic input stays sequential")
	cycle.clear()
	# Exact whole binding JSON identity and parsed/packed results.
	var items: Array = [own,edited,{FIELDS.MARK:true,"source_item_class_id":10,"name":"mark"},ordinary,{},null,[1,2]]
	var contract: Dictionary = {"fixture_only":true,"values":[1,2]}
	for parse: bool in [false,true]:
		FIELDS.bind(store)
		var before: Dictionary = OLD.binding_document(items,contract,parse)
		FIELDS.bind(store)
		var after: Dictionary = CURRENT.binding_document(items,contract,parse,false)
		check(before.sha256 == after.sha256 and before.bytes == after.bytes and same(before.binding,after.binding), "full JSON SHA/bytes and parsed binding parse="+str(parse))
		FIELDS.bind(store)
		var packed: Dictionary = CURRENT.binding_document(items,contract,parse,true)
		check(before.sha256 == packed.sha256 and before.bytes == packed.bytes, "packed full identity parse="+str(parse))
		if parse:
			for i: int in items.size(): check(same(before.binding["아이템"][i],packed.binding["아이템"].fetch(i)), "packed values isolate and match "+str(i))
			(packed.binding["아이템"].fetch(0).source_class_ids as Array).append(88)
			check(FIELDS.field(own,"source_class_ids") == [1,2], "parsed binding cannot mutate template")
	FIELDS.bind(store)
	check(not FIELDS._weight_store_exact, "default public binding does not opt in")
	# Weight-only projection must preserve every selected value and provider path.
	var weight_cases: Array[Dictionary] = cases.duplicate()
	weight_cases.append({FIELDS.MARK:true,"source_item_class_id":16})
	weight_cases.append({FIELDS.MARK:true,"source_item_class_id":16,"source_weight":null,"source_original_item":{"own":[3]}})
	weight_cases.append({"source_weight":0,"source_original_item":{},"source_weight_unit":"own"})
	for record: Dictionary in weight_cases:
		FIELDS.bind(store,NATIVE.TemplateStore)
		var old_weight: Dictionary = FIELDS._full_for_binding(record)
		var expected: Dictionary = {}
		for key: String in ["source_weight_unit","source_original_item","source_weight"]:
			if old_weight.has(key): expected[key] = old_weight[key]
		FIELDS.bind(store,NATIVE.TemplateStore)
		check(same(FIELDS._weight_fields_for_binding(record),expected), "weight fields equal full projection "+str(record.get("source_item_class_id",0)))
	var weight_own: Dictionary = {FIELDS.MARK:true,"source_item_class_id":16}
	FIELDS.bind(store,NATIVE.TemplateStore)
	check(FIELDS._weight_store_exact, "exact real TemplateStore enables weight projection")
	var weight_fresh: Dictionary = FIELDS._weight_fields_for_binding(weight_own)
	weight_fresh.source_original_item.nested.append(9)
	check(FIELDS._weight_fields_for_binding(weight_own).source_original_item.nested == [1], "fresh weight nested data independent")
	check(not FIELDS._cache.has("16"), "weight projection adds no retained template cache")
	FIELDS.bind(store,NATIVE.TemplateStore)
	var weight_cached: Dictionary = FIELDS.full(weight_own)
	store.file = null
	check(FIELDS._weight_fields_for_binding(weight_own).source_weight == weight_cached.source_weight, "weight projection respects existing cached snapshot")
	store.file = saved_file
	FIELDS.bind(generic); generic.calls = 0
	FIELDS._weight_fields_for_binding(own)
	check(generic.calls == 1, "weight generic provider read count unchanged")
	FIELDS.bind(store,NATIVE.TemplateStore); FIELDS._store = generic; generic.calls = 0
	FIELDS._weight_fields_for_binding(own)
	check(generic.calls == 1, "replaced provider cannot inherit an old fast-path token")
	FIELDS.bind(subclass); subclass.record_calls = 0
	FIELDS._weight_fields_for_binding(own)
	check(subclass.record_calls == 1 and not FIELDS._weight_store_exact, "weight subclass override cannot be bypassed")
	store.interning = true; store.strings.clear(); FIELDS.bind(store,NATIVE.TemplateStore)
	FIELDS._weight_fields_for_binding(weight_own)
	check(not store.strings.is_empty() and FIELDS._cache.has("16"), "weight interning retains pool and cache semantics")
	store.interning = false
	var projection_items: Array=items+[nested_own,weight_own]
	FIELDS.bind(store,NATIVE.TemplateStore)
	var expected_projection: Dictionary=CURRENT.binding_document(projection_items,contract,true,true)
	FIELDS.bind(store,NATIVE.TemplateStore)
	var selected_projection: Dictionary=CURRENT.binding_projection(projection_items,contract)
	check(same(expected_projection.binding.patch523_crafting_catalog_contract,selected_projection.patch523_crafting_catalog_contract),"selected contract JSON types/order")
	for i: int in projection_items.size():check(same(expected_projection.binding["아이템"].fetch(i),selected_projection["아이템"].fetch(i)),"selected complete binding values "+str(i))
	var fork:=NATIVE.TemplateStore.new();fork.file=FileAccess.open(path,FileAccess.READ);fork.offsets=offsets.duplicate(false);fork.interning=false
	FIELDS.bind(store,NATIVE.TemplateStore)
	var expected_hash: Dictionary=CURRENT.binding_document(projection_items,contract,false)
	FIELDS.bind(store,NATIVE.TemplateStore)
	var reader: Object=FIELDS._binding_reader(fork)
	check(reader!=null,"private independent reader")
	var cursor: int=store.file.get_position()
	var worker:=Thread.new();check(worker.start(CURRENT.binding_document.bind(projection_items,contract,false,false,reader))==OK,"worker starts")
	var actual_hash: Variant=worker.wait_to_finish()
	check(actual_hash is Dictionary and actual_hash.sha256==expected_hash.sha256 and actual_hash.bytes==expected_hash.bytes,"unchanged complete binding hash/bytes on worker")
	check(store.file.get_position()==cursor,"worker never seeks live handle")
	check(FIELDS._cache.is_empty(),"worker leaves live cache untouched")
	check(reader.read_error==OK,"worker completed every template read")
	var failed_job:=RULES.BindingHash.new();failed_job.reader=reader;failed_job.items=[{"plain":true}];failed_job.contract={}
	reader.read_error=ERR_FILE_CORRUPT
	check(failed_job.run().is_empty(),"read failure cannot supply accepted binding hash")
	failed_job=null;reader=null;fork.file.close()
	FIELDS.bind(generic);check(FIELDS._binding_reader(fork)==null,"generic reader cannot opt in")
	FIELDS.bind(subclass,NATIVE.TemplateStore);check(FIELDS._binding_reader(fork)==null,"subclass reader cannot opt in")
	FIELDS.bind(null)
	store.file.close()
	DirAccess.remove_absolute(path)
	print("EQUIPMENT_BINDING_FUSION_RESULT " + JSON.stringify({"checks":checks,"failures":failures,"scope":"synthetic_actual_template_format_json_cache_alias_fallback"}))
	quit(0 if failures.is_empty() else 1)
