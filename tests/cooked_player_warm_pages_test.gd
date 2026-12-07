extends SceneTree
## Player body page warming (cooked_actor_store.gd warm_entry): worker reads
## ahead of use, one upload per frame, pinned against reserve eviction, the
## same pixels as a synchronous read. Synthetic TWCA only; no source art.
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const FORMAT = preload("res://scripts/resources/cooked_actor_format.gd")
var checks: int = 0
var failures: Array[String] = []
var directory: String

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("COOKED_PLAYER_WARM_FAIL: ", label)

func _initialize() -> void: run.call_deferred()
func next_frame() -> void:
	var before: int = Engine.get_process_frames()
	while before == Engine.get_process_frames(): await process_frame

func selected(sprite: int) -> Dictionary:
	return {"ok":true,"consumer":"player","sprite_id":sprite,"manifest_path":directory.path_join("bank.json"),"manifest_sha256":"b".repeat(64),"role_actions":{"idle":3,"attack":4},"loop_policy":{"idle":true,"attack":false},"host_policy":"fixture"}

## Two roles over `pages` pages: idle draws pages 0..1, attack the rest (one
## page per direction pair), so warming must reach pages no idle pose uses.
func fixture(sprite: int, pages: int = 6, size: int = 32) -> Dictionary:
	var inputs: Dictionary = STORE.selection_inputs(selected(sprite))
	var path: String = directory.path_join(FORMAT.FORMAT_TAG).path_join(STORE.file_for(inputs))
	var images: Array = []
	var table := PackedInt32Array()
	var states: Array = []
	for page: int in pages:
		var image := Image.create_empty(size,size,false,Image.FORMAT_RGBA8)
		image.fill(Color(0.1 + page * 0.1,0.4,0.6,1.0 if page % 2 else 0.5))
		images.append(image)
		table.append_array(PackedInt32Array([page,0,0,size,size]))
		states.append(PackedInt32Array([page,page * 2,1,0,page,-1,0,0]))
	var idle: Array = []
	var attack: Array = []
	for d: int in 8:
		idle.append({"durations":PackedFloat64Array([0.05,0.05]),"source_frames":PackedInt32Array([0,1]),"source_groups":PackedInt32Array([0,0]),"seg_start":PackedInt32Array([0,1,2]),"seg_end":PackedFloat64Array([0.05,0.05]),"seg_state":PackedInt32Array([0,1]),"end_state":1})
		var s: int = 2 + (d % (pages - 2))
		attack.append({"durations":PackedFloat64Array([0.05]),"source_frames":PackedInt32Array([0]),"source_groups":PackedInt32Array([1]),"seg_start":PackedInt32Array([0,1]),"seg_end":PackedFloat64Array([0.05]),"seg_state":PackedInt32Array([s]),"end_state":s})
	var entry: Dictionary = {"inputs":inputs,"tracks":{"attack":{"loop":false,"static_pending_timing":false,"directions":attack},"idle":{"loop":true,"static_pending_timing":false,"directions":idle}}}
	var index: Dictionary = {"images":table,"states":states,"entries":[entry],"colors":PackedFloat32Array([1,1,1,1])}
	check(FORMAT.write(path,index,images).ok,"fixture writes")
	var found: Dictionary = STORE.lookup_inputs(inputs)
	check(not found.is_empty(),"fixture is accepted through the real lookup")
	return found

func loaded(actor: STORE.CookedActor) -> int:
	var n: int = 0
	for texture: Variant in actor.textures: if texture is Texture2D: n += 1
	return n

func drain(found: Dictionary) -> int:
	var frames: int = 0
	while loaded(found.actor) < found.actor.textures.size() and frames < 240:
		var before: int = int(STORE.stats().counters.get("page_warm_upload",0))
		STORE.warm_entry(found.actor,found.entry)
		STORE.warm_entry(found.actor,found.entry)
		check(int(STORE.stats().counters.get("page_warm_upload",0)) - before <= STORE.WARM_UPLOADS_PER_FRAME,"at most one warm upload per engine frame")
		await next_frame()
		frames += 1
	return frames

func layout(sprites: Array[Sprite2D]) -> Array:
	var rows: Array = []
	for sprite: Sprite2D in sprites:
		rows.append([sprite.texture.get_image().get_data(),sprite.position,sprite.region_rect,sprite.z_index,sprite.modulate,sprite.visible])
	return rows

func run() -> void:
	directory = OS.get_user_data_dir().path_join("cooked_player_warm_test_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory.path_join(FORMAT.FORMAT_TAG))
	STORE.reset_for_tests()
	STORE.root_override = directory
	var found: Dictionary = fixture(1)
	var actor: STORE.CookedActor = found.actor
	var order: Array = STORE.entry_pages(actor,found.entry)
	check(order.size() == 6 and int(order[0][0]) == 0 and int(order[1][0]) == 1,"idle pages come first, then every other role's pages once")
	check(STORE.warm_entry(actor,found.entry) == 6 and STORE.stats().pinned_pages == 6,"the whole entry is pinned")
	check(loaded(actor) == 0,"warming never reads on the calling frame")
	var frames: int = await drain(found)
	check(loaded(actor) == 6 and frames >= 6,"every page arrives within bounded frames, one upload each")
	check(int(STORE.stats().counters.get("page_demand_read",0)) == 0,"no synchronous main-thread read was needed")
	# Pixels are the synchronous read's (same file, same decoder).
	var file := FileAccess.open(actor.path,FileAccess.READ)
	for page: int in actor.textures.size():
		var direct: Image = FORMAT.read_page(file,actor.index.pages[page],actor.data_start)
		check(direct != null and (actor.textures[page] as Texture2D).get_image().get_data() == direct.get_data(),"page %d matches the synchronous decode" % page)
	file = null
	for state: int in actor.index.states.size():
		var owner := Node2D.new(); var sprites: Array[Sprite2D] = []
		check(STORE.apply_state(owner,sprites,actor,state) and sprites[0].texture == actor.textures[state],"state %d applies the warm page" % state)
		owner.free()
	check(int(STORE.stats().counters.get("page_demand_read",0)) == 0,"applying any warm pose reads nothing")
	# Pinned pages survive a reserve that is too small; other actors' do not.
	var other: Dictionary = fixture(2,4)
	for page: int in 4: STORE.page_texture(other.actor,page)
	STORE.budget_bytes = 1
	STORE.trim_to_budget()
	check(loaded(actor) == 6,"pinned player pages are never evicted by the reserve")
	check(loaded(other.actor) <= 1,"unpinned pages still leave oldest first (newest one kept)")
	# A different entry releases the old pins.
	STORE.warm_entry(other.actor,other.entry)
	check(STORE.stats().pinned_pages == 4,"a new warm request replaces the previous pins")
	STORE.trim_to_budget()
	check(loaded(actor) <= 1,"released player pages are evictable again")
	await drain(other)
	check(loaded(other.actor) == 4,"the new entry warms completely")
	STORE.release_warm_pages()
	check(STORE.stats().pinned_pages == 0 and STORE.stats().warm_queue == 0,"release drops pins and queue")
	# A finished warm read is reused by a demand read instead of re-reading.
	STORE.budget_bytes = STORE.DEFAULT_BUDGET_BYTES
	var third: Dictionary = fixture(3,3)
	STORE.warm_entry(third.actor,third.entry)
	for _i: int in 120:
		var done: bool = true
		for job: Dictionary in STORE._warm_jobs.values(): done = done and WorkerThreadPool.is_task_completed(int(job.task))
		if done: break
		OS.delay_msec(2)
	var reads: int = int(STORE.stats().counters.get("page_demand_read",0))
	var texture: Texture2D = STORE.page_texture(third.actor,0)
	check(texture != null and int(STORE.stats().counters.get("page_demand_read",0)) == reads,"a demand read takes the finished warm image")
	STORE.reset_for_tests()
	STORE.root_override = ""
	print("COOKED_PLAYER_WARM_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
