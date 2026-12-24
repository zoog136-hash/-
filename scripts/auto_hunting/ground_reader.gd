extends RefCounted
## Reads the ground AUTO's far search is about to enter on a worker. The first
## look at a chunk (64 x 64 cells) reads and checks its original bytes and works
## out its edges: 8-15 ms on a PC when a route search ran into it. Same worker
## functions and the same checks as the map renderer's own reads; one at a time.
const JOBS = preload("res://scripts/maps/current523_retired_map_jobs.gd")
const CHUNK: int = 64
var _task: int = -1
var _job: Dictionary = {}
var _field: int = 0
## Chunks a worker could not read: the field reads them itself, as before.
var _tried: Dictionary[String, bool] = {}

func stop() -> void:
	if _task >= 0: JOBS.retire(_task, _job)
	_task = -1
	_job = {}

## True when the field holds the chunk of this field cell and the ones around
## it that lie within `margin` cells.
func ready(field: Current523AdenSourceField, cell: Vector2i, margin: int) -> bool:
	if not field.has_method("offer_renderer_collision") or not field._raw.has_method("read_member_job"): return true
	if _field != field.get_instance_id():
		stop()
		_tried.clear()
		_field = field.get_instance_id()
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task): return false
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_take(field)
		return false
	var source: Vector2i = field.coordinates.origin + cell
	for offset: Vector2i in [Vector2i.ZERO, Vector2i(margin, 0), Vector2i(-margin, 0), Vector2i(0, margin), Vector2i(0, -margin),
			Vector2i(margin, margin), Vector2i(-margin, margin), Vector2i(margin, -margin), Vector2i(-margin, -margin)]:
		var member: String = field._source_chunks.get(field._source_origin(source + offset), "")
		if member.is_empty() or field._raw_cache.has(member) or field._raw_failures.has(member) or _tried.has(member): continue
		if JOBS.accept_new_work():
			_job = {"member":member, "sources":field._raw, "asset":str(field.source_asset), "inputs":field.small_obstacle_inputs(member)}
			_task = WorkerThreadPool.add_task(_read.bind(_job), false, "AUTO far ground")
		return false
	return true

static func _read(job: Dictionary) -> void:
	var decoded: Dictionary = (job.sources as Object).call("read_member_job", str(job.member))
	if decoded.has("_problem"): return
	var found: Dictionary = {"member":decoded.member, "asset_path":decoded.asset_path, "source_sha256":decoded.source_sha256,
		"sections":{"floor":decoded.sections.floor, "attributes":decoded.sections.attributes}}
	if not (job.inputs as Dictionary).is_empty():
		found["small_obstacle_job"] = Current523AdenSourceField.small_obstacle_job(job.sources, decoded.sections, job.inputs)
	job["found"] = found

func _take(field: Current523AdenSourceField) -> void:
	var member: String = _job.member
	if not _job.has("found") or not field.offer_renderer_collision(member, field.catalog_root, field.catalog_sha256, _job.asset, _job.found):
		if not field._raw_cache.has(member): _tried[member] = true
	elif field.source_origins.has(member): field.prepare_navigation_chunk(field.source_origins[member])
	_job = {}
