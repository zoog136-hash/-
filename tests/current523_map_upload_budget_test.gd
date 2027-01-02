extends SceneTree
## Real worker completion + ImageTexture publication, using test pixels only.
const PACK = preload("res://scripts/maps/current523_tile_pack.gd")
const GPU = preload("res://scripts/maps/current523_tile_gpu.gd")
const ARRIVAL = preload("res://scripts/maps/current523_arrival_tiles.gd")
const RETIRED = preload("res://scripts/maps/current523_retired_map_jobs.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

class SlowPack extends PACK:
	func _publish(id: int, job: Dictionary) -> Texture2D:
		OS.delay_msec(3)
		return super._publish(id, job)

class ArrivalFixture extends PACK:
	var broken: int = -1
	var requests: Dictionary = {}
	var published_images: Dictionary = {}

	func _new_job(id: int) -> Dictionary:
		requests[id] = int(requests.get(id, 0)) + 1
		if id == broken:
			return {"image":null,"problem":"","tile_id":id,"row":{"original_path":"missing-fixture.ti2","source_bytes":1},
				"root":"user://compact-arrival-invalid","storage":"runtime_ti2"}
		var image := Image.create_empty(384, 384, false, Image.FORMAT_RGBA8)
		image.fill_rect(Rect2i(PACK.source_rect(129)), Color8(id, 100, 200, 129))
		image.set_pixel(24, 192, Color8(id, 20, 60, 0))
		return {"image":image,"tile_id":id}

	func upload_arrival_page(image: Image) -> Texture2D:
		var texture: Texture2D = super.upload_arrival_page(image)
		if texture != null: published_images[texture.get_instance_id()] = image
		return texture

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("MAP_UPLOAD_BUDGET_FAIL: ", label)

func _initialize() -> void: _run.call_deferred()

func next_frame() -> void:
	var frame: int = Engine.get_process_frames()
	while Engine.get_process_frames() == frame: await process_frame

static func pixels(id: int) -> Image:
	var out := Image.create_empty(384, 384, false, Image.FORMAT_RGBA8)
	out.fill(Color8(id * 13 % 255, 80, 190, 255))
	return out

static func completed() -> void: pass

func queue_decoded(pack: RefCounted, id: int, failed: bool = false) -> void:
	pack._blocks[id] = 256
	var decode: Dictionary = {"image":null if failed else pixels(id), "problem":"synthetic pinned decode failure" if failed else ""}
	pack._jobs[id] = {"task":WorkerThreadPool.add_task(completed), "decode":decode}

func wait_decoded(pack: RefCounted) -> void:
	for _step: int in 200:
		var ready: bool = true
		for job: Dictionary in pack._jobs.values(): ready = ready and WorkerThreadPool.is_task_completed(int(job.task))
		if ready: return
		await create_timer(0.001).timeout
	check(false, "test workers complete")

## A map arrival waiting with the tree paused (tile_pack arrival_burst):
## more uploads per frame, still bounded; off again, the normal cap returns.
func arrival_burst_frames() -> void:
	var pack := PACK.new()
	pack.loaded = true
	pack.background_only = true
	pack.hold_published = true
	pack.compress_for_gpu = false
	for id: int in 30: queue_decoded(pack, 100 + id)
	await wait_decoded(pack)
	await next_frame()
	pack.arrival_burst = true
	var before: int = pack.atlas_loads
	for _call: int in 20: pack.pump_jobs()
	var burst: int = pack.atlas_loads - before
	evidence["arrival_burst_first_frame"] = burst
	check(burst > PACK.MAX_PUBLISH_PER_FRAME and burst <= PACK.ARRIVAL_PUBLISH_PER_FRAME, "an arrival burst publishes more than the play cap and at most its own cap in one frame: %d" % burst)
	pack.arrival_burst = false
	await next_frame()
	before = pack.atlas_loads
	for _call: int in 20: pack.pump_jobs()
	check(pack.atlas_loads - before > 0 and pack.atlas_loads - before <= PACK.MAX_PUBLISH_PER_FRAME, "after the arrival the play cap applies again")

func publish_frames() -> void:
	var pack := PACK.new()
	pack.loaded = true
	pack.background_only = true
	pack.hold_published = true
	pack.compress_for_gpu = false
	for id: int in 8: queue_decoded(pack, id)
	await wait_decoded(pack)
	pack.prioritize(7)
	var start_frame: int = Engine.get_process_frames()
	var before: int = pack.atlas_loads
	for _call: int in 20:
		pack.pump_jobs()
		pack.pump_gpu()
		pack.texture_for(7)
	check(Engine.get_process_frames() == start_frame and pack.atlas_loads - before <= PACK.MAX_PUBLISH_PER_FRAME, "repeated pump_jobs/pump_gpu/texture_for calls share one engine-frame publication cap")
	check(pack.texture_for(7) != null and pack.atlas_loads > 0, "a ready visible atlas paints in the first eligible frame")
	check(pack.pending_jobs() > 0, "remaining completed decodes retain their images for later frames")
	var first_ids: PackedInt32Array = pack.completed_atlases_this_frame()
	check(first_ids.size()==pack.atlas_loads-before and first_ids[0]==7,"completion IDs follow publication order and share its cap")
	var held: Texture2D = pack.texture_for(7)
	var identity: int = held.get_instance_id()
	var frames: int = 1
	while pack.pending_jobs() > 0 and frames < 20:
		await next_frame()
		check(pack.completed_atlases_this_frame().is_empty(),"previous frame completion IDs never wake current retries")
		before = pack.atlas_loads
		for _call: int in 20: pack.pump_gpu()
		check(pack.atlas_loads - before > 0 and pack.atlas_loads - before <= PACK.MAX_PUBLISH_PER_FRAME, "each following frame progresses within the publication cap")
		frames += 1
	evidence["eight_ready_atlas_frames"] = frames
	check(pack.pending_jobs() == 0 and pack.atlas_loads == 8, "all completed atlases eventually publish")
	check(pack.texture_for(7).get_instance_id() == identity and pack.held_size() == 8, "publication preserves held texture identity and lifetime")
	# Check pixels via the actual publication method's job, not a replacement.
	var image: Image = pixels(11)
	queue_decoded(pack, 11)
	var supplied: Image = pack._jobs[11].decode.image
	check(supplied.get_data() == image.get_data(), "test supplies deterministic pixels")
	await wait_decoded(pack)
	await next_frame()
	pack.pump_jobs()
	check(supplied.get_data() == image.get_data() and pack.texture_for(11) != null, "publication scheduling does not modify source pixels")
	# Exceed cache capacity; an existing block/holder reference stays alive.
	for id: int in range(20, 60):
		queue_decoded(pack, id)
		await wait_decoded(pack)
		await next_frame()
		pack.pump_jobs()
	pack.release_held()
	check(is_instance_valid(held) and held.get_instance_id() == identity and held.get_size() == Vector2(384,384) and pack.cache_size() == PACK.MAX_CACHED_ATLASES, "cache eviction and held release do not invalidate a retained texture")

## The atlases held for blocks that wait: those only the baked blocks asked for
## go at once, a shared one and another renderer's stay.
func held_for_waiting_blocks() -> void:
	var pack := PACK.new()
	pack.loaded = true
	pack.background_only = true
	pack.hold_published = true
	pack.compress_for_gpu = false
	var walk := Node.new()
	var arrival := Node.new()
	# 1..40 for the block (0,0), 40..60 for (1,0), 60 and 61 for the arrival.
	var asked: Array = [[walk, Vector2i(0,0), range(1,41)], [walk, Vector2i(1,0), range(40,61)], [arrival, Vector2i(0,0), [60,61]]]
	for id: int in range(1,62): pack._cache[id] = null
	for row: Array in asked:
		for id: int in row[2]: pack.prefetch_for_block(id, row[0], row[1])
	pack._cache.clear()
	for id: int in range(1,62): pack._publish(id, {"image":Image.create_empty(384,384,false,Image.FORMAT_RGBA8)})
	check(pack.held_size() == 61, "every atlas a waiting block asked for is held past the recent %d" % PACK.MAX_CACHED_ATLASES)
	var waiting: Array[Vector2i] = [Vector2i(1,0)]
	pack.release_baked(walk, waiting)
	check(pack.held_size() == 22 and not pack._held.has(39) and range(40,62).all(func(id: int) -> bool: return pack._held.has(id)), "a baked block's own atlases go, a shared one stays: %d" % pack.held_size())
	waiting.clear()
	pack.release_baked(walk, waiting)
	check(pack._held.keys() == [60,61], "the other renderer's stay: %s" % [pack._held.keys()])
	pack.release_baked(arrival, waiting)
	check(pack.held_size() == 0 and pack._askers.is_empty() and pack.cache_size() == PACK.MAX_CACHED_ATLASES, "nothing is left but the recent ones")
	walk.free()
	arrival.free()

func fairness_and_time() -> void:
	var pack := PACK.new()
	pack.loaded = true
	pack.background_only = true
	pack.compress_for_gpu = false
	queue_decoded(pack, 0)
	var served: bool = false
	for frame: int in 8:
		for id: int in range(1 + frame * 2, 3 + frame * 2):
			queue_decoded(pack, id)
			pack.prioritize(id)
		await wait_decoded(pack)
		pack.pump_jobs()
		if pack._cache.has(0): served = true; break
		await next_frame()
	check(served and pack._publish_sequence <= 4, "continuous visible arrivals cannot starve the oldest completed atlas")
	pack._drop_jobs()
	var slow := SlowPack.new()
	slow.loaded = true
	slow.background_only = true
	slow.compress_for_gpu = false
	for id: int in 3: queue_decoded(slow, id)
	await wait_decoded(slow)
	var start: int = Time.get_ticks_usec()
	for _call: int in 10: slow.pump_jobs()
	evidence["slow_publication_slice_usec"] = Time.get_ticks_usec() - start
	check(slow.atlas_loads == 1 and slow.pending_jobs() == 2, "one slow upload uses the time allowance across repeated pumps")
	await next_frame()
	check(slow.pump_jobs() == 1, "the next engine frame gets a fresh time allowance")
	slow._drop_jobs()
	# Failures complete and retain their exact diagnostic instead of starving.
	await next_frame()
	queue_decoded(pack, 99, true)
	await wait_decoded(pack)
	pack.pump_jobs()
	check(pack.prefetch(99) and pack.texture_for(99) == null and pack.problem == "synthetic pinned decode failure", "a failed decode publishes the original error without a substitute texture")

func swaps() -> void:
	# Image compression is CPU-side and available in this editor test binary,
	# even when the headless renderer reports no supported GPU format.
	var gpu := GPU.new()
	var textures: Array[ImageTexture] = []
	var images: Array[Image] = []
	for id: int in 2:
		var image: Image = pixels(id)
		var texture := ImageTexture.create_from_image(image)
		textures.append(texture)
		var compressed: Image = image.duplicate()
		var result: Error = compressed.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_GENERIC)
		check(result == OK and compressed.is_compressed(), "test compression succeeds")
		images.append(compressed)
		gpu._running.append([WorkerThreadPool.add_task(completed), texture, compressed])
	for _step: int in 200:
		if WorkerThreadPool.is_task_completed(int(gpu._running[0][0])) and WorkerThreadPool.is_task_completed(int(gpu._running[1][0])): break
		await create_timer(0.001).timeout
	gpu.prioritize(textures[1])
	var identity: int = textures[1].get_instance_id()
	var frame: int = Engine.get_process_frames()
	for _call: int in 20: gpu.pump()
	check(frame == Engine.get_process_frames() and gpu.compressed == 1 and gpu.pending() == 1, "repeated compression pumps swap only one texture in the engine frame")
	check(textures[1].has_meta("gpu_bytes") and not textures[0].has_meta("gpu_bytes"), "ready visible compression swaps before older nonvisible work")
	check(textures[1].get_instance_id() == identity and textures[1].get_size() == Vector2(384,384), "the swap retains the exact texture object and geometry")
	await next_frame()
	gpu.pump()
	check(gpu.compressed == 2 and gpu.pending() == 0 and textures[0].has_meta("gpu_bytes"), "deferred compression swaps on a following frame without starvation")
	gpu.finish()
	# Keep a ready old swap waiting while new visible jobs arrive. The fourth
	# completion must serve that old texture, independent of pump frequency.
	var fair := GPU.new()
	var old := ImageTexture.create_from_image(pixels(20))
	fair._running.append([WorkerThreadPool.add_task(completed), old, images[0]])
	for step: int in 6:
		var fresh := ImageTexture.create_from_image(pixels(21 + step))
		fair._running.append([WorkerThreadPool.add_task(completed), fresh, images[1]])
		for _poll: int in 200:
			var all_done: bool = true
			for job: Array in fair._running: all_done = all_done and WorkerThreadPool.is_task_completed(int(job[0]))
			if all_done: break
			await create_timer(0.001).timeout
		fair.prioritize(fresh)
		for _call: int in 10: fair.pump()
		if old.has_meta("gpu_bytes"): break
		await next_frame()
	check(old.has_meta("gpu_bytes") and fair.compressed <= 4, "continuous visible compressions cannot starve an older ready swap")
	fair.finish()

func compact_arrival() -> void:
	var pack := ArrivalFixture.new()
	pack.loaded = true
	pack.compress_for_gpu = false
	var refs := PackedInt64Array()
	for id: int in 12: refs.append((id << 8) | 129)
	var blocks := {Vector2i.ZERO:{"result":{"invalid":[],"references":refs}},
		Vector2i.ONE:{"result":{"invalid":[],"references":refs}}}
	var build := ARRIVAL.new()
	check(build.begin(pack, blocks), "two blocks with the same subimages share one verified-atlas plan")
	for _poll: int in 200:
		if build.pump(pack): break
		await next_frame()
	var compact: Dictionary = build.view()
	check(not build.failed and compact.textures.size() == ARRIVAL.WORKERS and compact.placements.size() == refs.size(),
		"shared references publish once in compact pages")
	var exact: bool = true
	for reference: int in compact.placements:
		var location: Vector3i = compact.placements[reference]
		var image: Image = pack.published_images.get(compact.textures[location.z].get_instance_id())
		exact = exact and image != null and image.get_pixel(location.x, location.y).is_equal_approx(Color8(reference >> 8,20,60,0))
		exact = exact and image.get_pixel(location.x + 1, location.y).is_equal_approx(Color8(reference >> 8,100,200,129))
	check(exact, "subimages copy exact translucent and transparent RGBA")
	check(pack.atlas_loads == 0 and pack.cache_size() == 0,
		"temporary pages neither publish nor evict individual cached atlases")
	var warm := ImageTexture.create_from_image(pack._new_job(11).image)
	pack._cache[11] = warm
	var warmed := ARRIVAL.new()
	check(warmed.begin(pack, blocks), "compact pages can share a resident original atlas")
	for _poll: int in 200:
		if warmed.pump(pack): break
		await next_frame()
	var mixed: Dictionary = warmed.view()
	var warm_reference: int = (11 << 8) | 129
	var warm_location: Vector3i = mixed.placements[warm_reference]
	check(pack.requests[11] == 2 and mixed.textures[warm_location.z] == warm
		and Vector2i(warm_location.x, warm_location.y) == Vector2i(24, 192),
		"the resident subimage uses its original source rectangle without another decode")
	var oversize := PackedInt64Array()
	for index: int in range(ARRIVAL.MAX_REFERENCES + 1): oversize.append(index)
	check(not ARRIVAL.new().begin(pack,{Vector2i.ZERO:{"result":{"invalid":[],"references":oversize}}}),
		"large arrivals keep the original path before allocating pages")
	var refused := ARRIVAL.new()
	pack.broken = 0
	check(refused.begin(pack, blocks), "invalid source fixture starts an isolated batch")
	for _poll: int in 200:
		refused.pump(pack)
		if refused.failed: break
		await next_frame()
	check(refused.failed, "a failed original atlas rejects the compact preparation")
	refused.cancel()
	RETIRED.finish()
	var canceled := ARRIVAL.new()
	pack.broken = -1
	check(canceled.begin(pack, blocks), "arrival workers can be retired with the renderer")
	var published_before_cancel: int = pack.published_images.size()
	canceled.cancel()
	RETIRED.finish()
	check(not canceled.pump(pack) and pack.published_images.size() == published_before_cancel, "canceled results cannot publish")

func shared_page_budget() -> void:
	var pack := PACK.new()
	pack.loaded = true
	pack.compress_for_gpu = false
	queue_decoded(pack, 31)
	queue_decoded(pack, 32)
	await wait_decoded(pack)
	await next_frame()
	var page := pack.upload_arrival_page(pixels(0))
	for _call: int in 10: pack.pump_jobs()
	check(page != null and pack.atlas_loads <= 1 and pack.upload_arrival_page(pixels(1)) == null,
		"individual atlases and packed pages share the original per-frame upload cap")
	check(pack.completed_atlases_this_frame().size() == pack.atlas_loads and not pack.completed_atlases_this_frame().has(0),
		"temporary page publication does not report an unrelated original atlas")
	await next_frame()
	check(pack.upload_arrival_page(pixels(2)) != null, "temporary pages progress in the next frame")
	for _frame: int in 3:
		await next_frame()
		pack.pump_jobs()
	check(pack.atlas_loads == 2, "original atlases progress after packed page publication")

func _run() -> void:
	await publish_frames()
	held_for_waiting_blocks()
	await arrival_burst_frames()
	await fairness_and_time()
	await swaps()
	await compact_arrival()
	await shared_page_budget()
	print("MAP_UPLOAD_BUDGET_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence,"synthetic_only":true}))
	quit(0 if failures.is_empty() else 1)
