extends RefCounted
## A confirmed arrival needs only some subimages of each verified atlas.
## Build immutable 384x384 pages of those subimages once on workers. The
## original draw order and coordinates still belong to the block renderer.
const PACK = preload("res://scripts/maps/current523_tile_pack.gd")
const PREPARED = preload("res://scripts/maps/current523_prepared_arrival.gd")
const RETIRED = preload("res://scripts/maps/current523_retired_map_jobs.gd")
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const WORKERS: int = 4
const FRAMES_PER_PAGE: int = 256
## At most 24 full pages plus one partial page per worker (~16 MiB).
const MAX_REFERENCES: int = 6144
const MAX_ATLASES: int = 128

var started: bool = false
var failed: bool = false
var prepared: Dictionary = {}
var prepared_batches: int = 0
var _workers: Array[Dictionary] = []
var _images: Array[Image] = []
var _textures: Array[Texture2D] = []
var _placements: Dictionary = {}

func begin(pack: RefCounted, blocks: Dictionary) -> bool:
	if started or failed or not RETIRED.accept_new_work(): return false
	var by_tile: Dictionary = {}
	var count: int = 0
	for block: Dictionary in blocks.values():
		var result: Dictionary = block.get("result", {})
		if result.is_empty() or not result.invalid.is_empty(): return false
		for reference: int in result.references:
			var tile: int = reference >> 8
			var frames: Dictionary = by_tile.get(tile, {})
			if frames.has(reference): continue
			frames[reference] = true
			by_tile[tile] = frames
			count += 1
			if count > MAX_REFERENCES or by_tile.size() > MAX_ATLASES: return false
	if by_tile.is_empty(): return false
	# Keep each logical atlas with one worker. Allow at most one partially
	# filled page per worker and only take this path if it saves uploads.
	var batches: Array[Array] = []
	batches.resize(WORKERS)
	var sizes := PackedInt32Array()
	sizes.resize(WORKERS)
	for i: int in WORKERS: batches[i] = []
	var index: int = 0
	var warm: Dictionary = {}
	var missing: int = 0
	var use_prepared: bool = not prepared.is_empty()
	var order: Variant = by_tile
	if use_prepared:
		var sorted_tiles: Array = by_tile.keys()
		sorted_tiles.sort()
		order = sorted_tiles
	for tile: int in order:
		var references: Array = by_tile[tile].keys()
		if use_prepared: references.sort()
		var resident: Texture2D = pack.resident_atlas(tile)
		if resident != null:
			warm[tile] = resident
			if not use_prepared: continue
		else:
			sizes[index] += references.size()
			missing += 1
		batches[index].append([tile, references])
		index = (index + 1) % WORKERS
	var pages: int = 0
	for size: int in sizes: pages += (size + FRAMES_PER_PAGE - 1) >> 8
	if pages == 0 or pages * 2 > missing: return false
	started = true
	HITCH.count("map.arrival_source_atlases", missing)
	HITCH.count("map.arrival_subimages", count)
	for tile: int in warm:
		for reference: int in by_tile[tile]:
			var pixel: Vector2i = Vector2i(PACK.source_rect(reference & 255).position)
			_placements[reference] = Vector3i(pixel.x, pixel.y, _textures.size())
		_textures.append(warm[tile])
	_images.resize(_textures.size())
	for i: int in batches.size():
		if sizes[i] == 0: continue
		var inputs: Array = []
		var resident_tiles: Dictionary = {}
		for entry: Array in batches[i]:
			inputs.append([pack._new_job(entry[0]), entry[1]])
			if warm.has(entry[0]): resident_tiles[entry[0]] = true
		var job: Dictionary = {"inputs":inputs}
		if use_prepared:
			job.prepared = prepared
			job.resident = resident_tiles
		job.task = WorkerThreadPool.add_task(_assemble.bind(job), true, "Current523 arrival tile pages")
		_workers.append(job)
	return true

static func _assemble(job: Dictionary) -> void:
	var resident: Dictionary = job.get("resident", {})
	if job.has("prepared"):
		var cooked: Dictionary = PREPARED.prepare_batch(job.prepared, job.inputs, resident)
		if not cooked.is_empty():
			job.result = cooked
			return
	var pages: Array[Image] = []
	var placements: Dictionary = {}
	var slot: int = 0
	var page: Image
	for input: Array in job.inputs:
		var tile: Dictionary = input[0]
		if resident.has(tile.get("tile_id", -1)): continue
		var image: Image = tile.get("image")
		if image == null:
			PACK._decode_job(tile)
			image = tile.image
		if image == null: return
		for reference: int in input[1]:
			if slot == 0:
				page = Image.create_empty(384, 384, false, Image.FORMAT_RGBA8)
				pages.append(page)
			var target := Vector2i((slot & 15) * 24, (slot >> 4) * 24)
			page.blit_rect(image, Rect2i(PACK.source_rect(reference & 255)), target)
			placements[reference] = Vector3i(target.x, target.y, pages.size() - 1)
			slot = (slot + 1) & 255
		tile.image = null
	job.result = {"pages":pages,"placements":placements}

func pump(pack: RefCounted) -> bool:
	if not started or failed: return false
	for i: int in range(_workers.size() - 1, -1, -1):
		var job: Dictionary = _workers[i]
		if not WorkerThreadPool.is_task_completed(int(job.task)): continue
		WorkerThreadPool.wait_for_task_completion(int(job.task))
		_workers.remove_at(i)
		if not job.has("result"):
			failed = true
			return false
		if job.result.get("prepared", false):
			prepared_batches += 1
			HITCH.count("map.arrival_prepared_batches")
		var offset: int = _images.size()
		_images.append_array(job.result.pages)
		for reference: int in job.result.placements:
			var location: Vector3i = job.result.placements[reference]
			location.z += offset
			_placements[reference] = location
	while _textures.size() < _images.size():
		var index: int = _textures.size()
		var texture: Texture2D = pack.upload_arrival_page(_images[index])
		if texture == null: return false
		_textures.append(texture)
		_images[index] = null
	return _workers.is_empty()

func view() -> Dictionary:
	return {"textures":_textures, "placements":_placements}

func cancel() -> void:
	failed = true
	for job: Dictionary in _workers: RETIRED.retire(int(job.task), job)
	_workers.clear()
