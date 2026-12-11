extends SceneTree
## Full private source validation is opt-in and never embeds source rows.
const Source = preload("res://scripts/growth/half_elixir_source.gd")
const Runtime = preload("res://scripts/growth/half_elixir_runtime.gd")
const Definitions = preload("res://scripts/resources/current523_definition_rows.gd")
var failures: Array = []

func verify_span_reader() -> void:
	# A multi-byte prefix makes character offsets wrong. Identical rows
	# at distinct source spans must remain separate and in table order.
	var first := '{"ID":9,"Description":"달💫"}'
	var second := '{"ID":2,"Description":"별"}'
	var prefix := '{"종류":"원본","rows":['
	var joined := prefix + first + "," + second + "," + first + "]}"
	var bytes := joined.to_utf8_buffer()
	var left: int = prefix.to_utf8_buffer().size()
	var middle: int = left + first.to_utf8_buffer().size()
	var right: int = middle + 1 + second.to_utf8_buffer().size()
	var layout := {"sha":joined.sha256_text(),"bytes":bytes.size(),"spans":[left,middle,middle+1,right,right+1,bytes.size()-2]}
	var result: Array[Dictionary] = Source._decode_span_rows(bytes,layout)
	if result.size() != 3 or result[0] != result[2] or result[0].Description != "달💫" or result[1].ID != 2:
		failures.append("byte offsets, UTF-8, source order or duplicate rows changed")
	var bad: Dictionary = layout.duplicate(true)
	bad.spans[2] = middle - 1
	if not Source._decode_span_rows(bytes,bad).is_empty(): failures.append("overlapping offsets were accepted")
	var modified: PackedByteArray = bytes.duplicate()
	modified[0] = 32
	if not Source._decode_span_rows(modified,layout).is_empty(): failures.append("source bytes without the pinned SHA were accepted")

func _initialize() -> void:
	verify_span_reader()
	var path: String = OS.get_environment("TWILIGHT_HALF_ELIXIR_SOURCE")
	if path.is_empty(): printerr("A user-supplied 523 ZIP is required."); quit(2); return
	var counted_before: Array = Definitions._tables.keys()
	var uses_common: bool = FileAccess.get_sha256(path) == Definitions.SOURCE_SHA and not Definitions.archive_path().is_empty()
	var source = Source.new()
	if not source.load_zip(path): printerr(source.problem); quit(1); return
	if uses_common:
		# Audits may read the SHA-pinned source index, not add every count-only
		# table to the runtime stores. Craft links do have a row consumer.
		for table: String in Source.COUNTED_TABLES:
			if table in Source.SUPPLY_TABLES or table in counted_before: continue
			if Definitions._tables.has(table): failures.append("count-only table loaded: " + table)
		var fallback = Source.new()
		if not fallback.load_definitions(false): failures.append("legacy verified subset failed: " + fallback.problem)
		else:
			for name: String in ["sha","rules","extensions","costs","pairs","memberships","constants","overrides","gates","items","charges","resets","currencies","audits"]:
				if JSON.stringify(source.get(name),"",true,true) != JSON.stringify(fallback.get(name),"",true,true): failures.append("pinned slices and legacy projection differ: " + name)
	var visited: Dictionary = {}
	var profiles: Dictionary = {}
	for pair: String in source.pairs:
		var rules: Dictionary = source.profile(pair)
		if rules.size() != 37: failures.append("profile size")
		var ids: Array = rules.keys(); ids.sort(); profiles[JSON.stringify(ids)] = true
		var base: int = 0
		for id: String in rules:
			visited[id] = true
			base += int(rules[id].raw.DefaultMaxPoint)
			for before: int in source.costs:
				var after: int = int(source.costs[before].AfterExtendPoint)
				if not source.extensions.has(id + ":" + str(after)): failures.append("missing source coordinate")
		if base != source.constant("DefaultHalfElixirMaxPoint", pair): failures.append("source capacity mismatch")
	var unreachable: int = 0
	for row: Dictionary in source.extensions.values():
		if int(row.ElixirExtendPoint) > 50: unreachable += 1
	for id: String in source.rules:
		var rule: Dictionary = source.rules[id]
		if source.memberships.get(str(int(rule.raw.ServerLimitSetID)), {}).is_empty() and visited.has(id): failures.append("empty membership became global")
		var effect: Dictionary = source.effect(id, 1)
		if effect.type.is_empty() or effect.value <= 0: failures.append("missing typed effect")
	if profiles.size() != 4 or visited.size() != 138 or unreachable != 10: failures.append("source coverage mismatch")
	# The bundled 523 archive goes through the cold row reader; it must build
	# the same source as parsing every table whole.
	if source.sha == Definitions.SOURCE_SHA:
		var whole = Source.new()
		if not whole.load_zip_whole(path): failures.append("whole parse failed: " + whole.problem)
		else:
			for field: String in ["sha", "pairs", "costs", "audits"]:
				if JSON.stringify(source.get(field)) != JSON.stringify(whole.get(field)): failures.append("cold " + field + " differs from whole parse")
			for group: String in ["rules", "charges", "resets", "currencies"]:
				var a: Dictionary = source.get(group)
				var b: Dictionary = whole.get(group)
				if JSON.stringify(a.keys()) != JSON.stringify(b.keys()): failures.append("cold " + group + " keys differ")
				for key: Variant in a:
					if JSON.stringify(a[key]) != JSON.stringify(b.get(key)): failures.append("cold " + group + " " + str(key) + " differs")
	print("HALF_ELIXIR_SOURCE_RESULT ", JSON.stringify({"audit":source.audits, "all_rules_checked":source.rules.size(), "reachable_rules":visited.size(), "unreachable_extra_coordinates":unreachable, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
