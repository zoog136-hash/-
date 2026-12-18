extends RefCounted
## Original gacha-craft graph for existing item/catalog readers only.
## Source weights and costs are retained without drawing or settling outcomes.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")

static func _id(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) and float(value)==floorf(float(value)) and absf(float(value))<=9007199254740991.0

static func _reference(blockers: Array[String], table: String, value: Variant) -> Dictionary:
	if not _id(value):
		blockers.append("invalid_source_reference:"+table)
		return {}
	var matches: Array[Dictionary] = SOURCE.related(table,"ID",int(value))
	if matches.size()!=1:
		blockers.append(("missing_source_reference:" if matches.is_empty() else "ambiguous_source_reference:")+table+":"+str(int(value)))
		return {}
	return matches[0]

static func _typed_reference(table: String, field: String, value: Variant, target: String) -> Dictionary:
	return {"source_table":table,"source_field":field,"raw_id":value,"target_table":target,"reference_only":true,"can_execute":false}

static func _item_input(value: Variant, blockers: Array[String]) -> Dictionary:
	# Only the explicit ItemClassID/BoundItemClassID namespaces are joined.
	# This leaf does not enter ItemData again or expand a crafting-book cycle.
	var item: Dictionary = _reference(blockers,"ItemClass",value)
	var result: Dictionary = {"item_class":item,"source":SOURCE.identity(),
		"reference_only":true,"can_activate":false,"excluded":false}
	if item.is_empty(): return result
	var exclusion: Dictionary = SOURCE.declared_exclusion("ItemClass",item)
	if not exclusion.is_empty():
		result.excluded = true
		result["declared_exclusion"] = exclusion
	var test: Variant = item.get("TestItem")
	result["test_declaration"] = {"field":"TestItem","present":item.has("TestItem"),"value":test}
	if typeof(test) == TYPE_BOOL and test:
		result.excluded = true
		result["test_exclusion_reason"] = "source_TestItem_true"
	elif typeof(test) != TYPE_BOOL:
		blockers.append("source_test_declaration_missing:ItemClass:"+str(value))
	return result

## The graph of one GachaCraft ID. It depends only on the verified original
## archive and the ID, so a built graph is kept (GRAPH_CACHE_LIMIT, per
## archive) and frozen read-only; each call gets its own top-level copy (the
## item reader adds calling_item_input there). A 523 crafting book (희귀 제작
## 비법서, GachaCraft 1: 1,703 outputs, ~8 MB) took ~105 ms (PC) per read.
## build_step() builds the same graph a bounded slice at a time (idle frames).
const GRAPH_CACHE_LIMIT: int = 4
static var _graphs: Dictionary = {}
static var _graphs_key: String = ""
static var _pending: Dictionary = {}

## Once an idle builder has finished all archive reads, one worker may take
## its private graph for the remaining read-only conversion and evidence
## walk. No archive handles, source tables, live caches or game nodes cross
## this boundary. Only the main thread can publish or consume the result.
static var _finishing: Dictionary = {}

static func finish_idle(id: int, inspect: Callable, publish: Callable) -> void:
	if not _finishing.is_empty() or not _pending.has("freeze") or int(_pending.id) != id: return
	if OS.get_thread_caller_id() != OS.get_main_thread_id() or OS.has_feature("web"): return
	if str(_pending.key).is_empty() or str(_pending.key) != SOURCE.verified_key(): return
	var answers: Array = []
	var task := WorkerThreadPool.add_task(_finish_private.bind(_pending.result, inspect, answers), false, "Drop book references")
	if task < 0: return
	_finishing = {"id":id, "key":_pending.key, "task":task, "builder":_pending, "answers":answers, "publish":publish}
	_pending = {}

static func _finish_private(graph: Dictionary, inspect: Callable, answers: Array) -> void:
	_freeze(graph)
	answers.append(inspect.call(graph))
	# Reap this task even if the player leaves the map. The callback can
	# arrive after a synchronous read has already joined the very same task.
	_reap.call_deferred(answers)

static func _reap(answers: Array) -> void:
	if _finishing.is_empty() or not is_same(_finishing.answers, answers): return
	var job: Dictionary = _finishing
	_finishing = {}
	if WorkerThreadPool.wait_for_task_completion(job.task) != OK or answers.size() != 1: return
	if not answers[0] is Dictionary or not job.builder.result.is_read_only(): return
	if str(job.key) != SOURCE.verified_key(): return
	var canonical := _keep(job.builder)
	if is_same(canonical, job.builder.result):
		job.publish.call(canonical.groups, answers[0])

static func idle_book_busy() -> bool:
	return not _finishing.is_empty()

static func _finishing_here(id: int) -> bool:
	return not _finishing.is_empty() and int(_finishing.id) == id and str(_finishing.key) == SOURCE.verified_key()

static func describe(gacha_craft_id: int) -> Dictionary:
	if _finishing_here(gacha_craft_id): _reap(_finishing.answers)
	var cached: Variant = cached_graph(gacha_craft_id)
	if cached is Dictionary: return (cached as Dictionary).duplicate(false)
	var builder: Dictionary = _builder(gacha_craft_id)
	while not _builder_step(builder, 0x7fffffff): pass
	return _keep(builder).duplicate(false)

## The kept frozen graph of `gacha_craft_id` for this archive, or null.
static func cached_graph(gacha_craft_id: int) -> Variant:
	var key: String = SOURCE.verified_key()
	if key.is_empty() or key != _graphs_key: return null
	return _graphs.get(gacha_craft_id)

## Builds the graph of `gacha_craft_id` for at most `budget_usec`, keeping
## the partial build between calls; true once it is kept (or needs no build).
static func build_step(gacha_craft_id: int, budget_usec: int) -> bool:
	if _finishing_here(gacha_craft_id):
		if not WorkerThreadPool.is_task_completed(_finishing.task): return false
		_reap(_finishing.answers)
	if cached_graph(gacha_craft_id) != null: return true
	if SOURCE.verified_key().is_empty(): return true
	if _pending.is_empty() or int(_pending.id) != gacha_craft_id or str(_pending.key) != SOURCE.verified_key(): _pending = _builder(gacha_craft_id)
	var started: int = Time.get_ticks_usec()
	while not bool(_pending.finished):
		_builder_step(_pending, 8)
		if Time.get_ticks_usec() - started >= budget_usec: return false
	# The finished graph is frozen in slices too (post-order: a container is
	# frozen after its children), then kept.
	if not _pending.has("freeze"): _pending["freeze"] = [[_pending.result, 0]]
	var stack: Array = _pending.freeze
	while not stack.is_empty():
		var frame: Array = stack[-1]
		var container: Variant = frame[0]
		var values: Array = container.values() if container is Dictionary else container
		if int(frame[1]) < values.size():
			var child: Variant = values[int(frame[1])]
			frame[1] = int(frame[1]) + 1
			if (child is Dictionary or child is Array) and not child.is_read_only(): stack.append([child, 0])
			continue
		stack.pop_back()
		container.make_read_only()
		if Time.get_ticks_usec() - started >= budget_usec: return false
	_keep(_pending)
	_pending = {}
	return true

static func _keep(builder: Dictionary) -> Dictionary:
	var result: Dictionary = builder.result
	var key: String = str(builder.key)
	if key.is_empty() or key != SOURCE.verified_key(): return result
	if key != _graphs_key:
		_graphs.clear()
		_graphs_key = key
	if _graphs.has(int(builder.id)): return _graphs[int(builder.id)]
	_freeze(result)
	while _graphs.size() >= GRAPH_CACHE_LIMIT: _graphs.erase(_graphs.keys()[0])
	_graphs[int(builder.id)] = result
	return result

static func _freeze(value: Variant) -> void:
	if value is Dictionary:
		if value.is_read_only(): return
		for child: Variant in value.values(): _freeze(child)
		value.make_read_only()
	elif value is Array:
		if value.is_read_only(): return
		for child: Variant in value: _freeze(child)
		value.make_read_only()

## One graph build in source order: the head (craft row, group
## probabilities), then one group head or GachaCraftOutput per unit. The
## finished result is the value describe() always returned.
static func _builder(gacha_craft_id: int) -> Dictionary:
	var identity: Dictionary = SOURCE.identity()
	var blockers: Array[String] = []
	var unresolved: Array[Dictionary] = []
	var result: Dictionary = {
		"kind":"twilight.current523.gacha-craft-data.v1","ok":false,
		"reference_only":true,"can_execute":false,"can_activate":false,
		"ownership_authorized":false,"gacha_craft_id":gacha_craft_id,
		"source":identity,"gacha_craft":{},"group_probabilities":[],"groups":[],
		"unresolved_references":unresolved,"blockers":blockers,
		"remaining_contract":[
			"source_weights_are_raw_without_an_inferred_probability_scale",
			"ChangeCost_is_the_source_replacement_cost_without_a_settlement_contract",
			"MaterialClassID_MaterialAmount_and_GachaCraftCost_require_the_calling_item_bonus_context",
			"calling_ItemCategory_IsActivatable_ItemClass_TestItem_and_DeleteTime_scope_must_be_preserved",
			"candidate_generation_confirmation_and_retention_protocol_unresolved",
			"ownership_material_and_currency_settlement_save_and_reconnect_protocol_unresolved",
			"source_test_or_expired_items_are_not_activated"
		]}
	var builder: Dictionary = {"id":gacha_craft_id,"key":SOURCE.verified_key(),"result":result,"blockers":blockers,"unresolved":unresolved,
		"finished":false,"probabilities":[],"group_index":-1,"entry":{},"outputs":[],"output_index":0}
	if identity.is_empty():
		blockers.append("source_gacha_craft_unavailable")
		result["problem"] = SOURCE.problem()
		builder.finished = true
		return builder
	var craft: Dictionary = _reference(blockers,"GachaCraft",gacha_craft_id)
	result.gacha_craft = craft
	if craft.is_empty():
		builder.finished = true
		return builder
	# The book's typed GachaCraftID Bonus.Value selects this configuration.
	# Material and final craft cost bonuses remain in that same item context;
	# ChangeCost is not substituted for either of those source values.
	var probabilities: Array[Dictionary] = SOURCE.related("GachaCraftGroupProbability","GachaCraftID",gacha_craft_id)
	result.group_probabilities = probabilities
	builder.probabilities = probabilities
	if probabilities.is_empty(): blockers.append("missing_source_relation:GachaCraftGroupProbability.GachaCraftID")
	return builder

## Up to `units` units of `builder`. True when the graph is complete.
static func _builder_step(builder: Dictionary, units: int) -> bool:
	var left: int = units
	var blockers: Array[String] = builder.blockers
	while not bool(builder.finished) and left > 0:
		left -= 1
		if int(builder.output_index) < (builder.outputs as Array).size():
			_build_output(builder, builder.outputs[int(builder.output_index)])
			builder.output_index = int(builder.output_index) + 1
			continue
		builder.group_index = int(builder.group_index) + 1
		if int(builder.group_index) >= (builder.probabilities as Array).size():
			builder.result.ok = blockers.is_empty()
			builder.finished = true
			break
		_build_group(builder, builder.probabilities[int(builder.group_index)])
	return bool(builder.finished)

static func _build_group(builder: Dictionary, probability: Dictionary) -> void:
	var blockers: Array[String] = builder.blockers
	builder.outputs = []
	builder.output_index = 0
	var group_value: Variant = probability.get("GachaCraftGroupID")
	var group: Dictionary = _reference(blockers,"GachaCraftGroup",group_value)
	var entry: Dictionary = {"group_probability":probability,"group":group,"outputs":[]}
	builder.entry = entry
	builder.result.groups.append(entry)
	if group.is_empty(): return
	var outputs: Array[Dictionary] = SOURCE.related("GachaCraftOutput","GachaCraftGroupID",int(group_value))
	builder.outputs = outputs
	if outputs.is_empty(): blockers.append("missing_source_relation:GachaCraftOutput.GachaCraftGroupID:"+str(group_value))

static func _build_output(builder: Dictionary, output: Dictionary) -> void:
	var blockers: Array[String] = builder.blockers
	var unresolved: Array[Dictionary] = builder.unresolved
	# ClassID has no confirmed target namespace in the supplied contract.
	# Keep it distinct from the explicit ItemClassID and group joins.
	var class_reference: Dictionary = _typed_reference("GachaCraftOutput","ClassID",output.get("ClassID"),"")
	class_reference["unresolved"] = true
	class_reference["reason"] = "source_target_namespace_unconfirmed"
	unresolved.append(class_reference)
	var output_entry: Dictionary = {
		"output":output,"bound_items":[],"item_input":{},
		"bless_code":_reference(blockers,"ItemBlessCode",output.get("ItemBlessCodeID")),
		"typed_references":[
			_typed_reference("GachaCraftOutput","ItemClassID",output.get("ItemClassID"),"ItemClass"),
			_typed_reference("GachaCraftOutput","ItemBlessCodeID",output.get("ItemBlessCodeID"),"ItemBlessCode"),
			class_reference
		]}
	builder.entry.outputs.append(output_entry)
	var item_value: Variant = output.get("ItemClassID")
	if not _id(item_value):
		blockers.append("invalid_source_reference:GachaCraftOutput.ItemClassID")
		return
	output_entry.item_input = _item_input(item_value,blockers)
	# Preserve every matching row, including repeated source mappings.
	# BoundItemProbability, Probability, ItemAmount, ItemEnchant and
	# ItemBlessCodeID stay unchanged in output; no candidate is selected.
	for mapping: Dictionary in SOURCE.related("GachaCraftBoundItem","ItemClassID",int(item_value)):
		output_entry.bound_items.append({
			"row":mapping,
			"item_input":_item_input(mapping.get("ItemClassID"),blockers),
			"bound_item_input":_item_input(mapping.get("BoundItemClassID"),blockers),
			"typed_references":[
				_typed_reference("GachaCraftBoundItem","ItemClassID",mapping.get("ItemClassID"),"ItemClass"),
				_typed_reference("GachaCraftBoundItem","BoundItemClassID",mapping.get("BoundItemClassID"),"ItemClass")
			]})
