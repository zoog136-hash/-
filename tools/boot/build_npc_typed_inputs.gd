extends SceneTree
## Private build entry. Use the same Android PCK interpreter and verified
## definition archive as the game's typed NPC input owner.
const INPUTS = preload("res://scripts/monsters/current523_npc_input_projection.gd")
const PREPARED = preload("res://scripts/monsters/current523_npc_prepared_inputs.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var receipt: String = OS.get_environment("TWILIGHT_NPC_TYPED_RECEIPT")
	if receipt.is_empty() or SOURCE.identity().get("source_sha256") != INPUTS.SOURCE_SHA:
		printerr("Verified source and an output receipt are required")
		quit(1)
		return
	var result: Dictionary = _build()
	if not result.get("ok", false):
		printerr("NPC typed inputs: ", result.get("reason", "unavailable"))
		quit(1)
		return
	var file := FileAccess.open(receipt, FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_string(JSON.stringify(result))
	file.close()
	print("NPC_TYPED_BUILD_RESULT ", JSON.stringify(result))
	quit()

func _build() -> Dictionary:
	var source := SOURCE.verified_key()
	var projection := INPUTS.new()
	var pending: Array = [{"kind": "Enums", "id": 0}]
	for row: Dictionary in SOURCE.rows("NpcClass"):
		if INPUTS.integer(row.get("ID")): pending.append({"kind": "Npc", "id": int(row.ID)})
	var writers: Dictionary = {}
	var seen: Dictionary = {}
	var totals: Dictionary = {}
	var skipped: int = 0
	while not pending.is_empty():
		var request: Dictionary = pending.pop_back()
		var id: int = request.id
		var kind: String = request.kind
		var key := PREPARED.unit_key(kind, id)
		if seen.has(key): continue
		seen[key] = true
		var unit: Dictionary = projection.collect_build_unit(kind, id)
		if unit.is_empty():
			# Ambiguous, excluded or incomplete inputs retain their live rejection.
			skipped += 1
			continue
		var name := PREPARED.bake_name(id)
		if not writers.has(name):
			var writer := BAKE.record_writer(name, PREPARED.bake_key(name, source))
			if writer == null: return _abort(writers, "open:" + name)
			writer.add(PREPARED.HEADER, PREPARED.SCHEMA)
			writers[name] = writer
		var writer: Variant = writers[name]
		writer.add(key, unit)
		if not writer.ok or writer.file.get_position() > PREPARED.MAX_SHARD_BYTES:
			return _abort(writers, "size_or_write:" + name)
		totals[kind] = int(totals.get(kind, 0)) + 1
		pending.append_array(unit.edges)
	if int(totals.get("Npc", 0)) == 0 or int(totals.get("Enums", 0)) != 1:
		return _abort(writers, "missing_original_units")
	var names: Array = writers.keys()
	names.sort()
	var bytes: int = 0
	for name: String in names:
		var writer: Variant = writers[name]
		writers.erase(name)
		if not BAKE.finish_records(writer): return _abort(writers, "commit:" + name)
		var size := FileAccess.get_size(BAKE.data_path(name))
		if size <= 0 or size > PREPARED.MAX_SHARD_BYTES: return _abort(writers, "record_index_size:" + name)
		bytes += size
	return {"ok": true, "shards": names, "units": totals, "source": source, "logical_bytes": bytes, "live_only_units": skipped}

func _abort(writers: Dictionary, reason: String) -> Dictionary:
	for writer: Variant in writers.values(): writer.abort()
	return {"ok": false, "reason": reason}
