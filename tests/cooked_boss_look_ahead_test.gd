extends SceneTree
## Look-ahead of a boss body (cooked_actor_store.gd look_ahead): the pages of the
## next pictures are read on workers, one upload per frame, inside the reserve's
## byte budget and shared between bosses; a page needed first is read at once.
## Synthetic TWCA only; no source art.
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const FORMAT = preload("res://scripts/resources/cooked_actor_format.gd")
var checks: int = 0
var failures: Array[String] = []
var directory: String

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("COOKED_BOSS_AHEAD_FAIL: ", label)

func _initialize() -> void: run.call_deferred()
func next_frame() -> void:
	var before: int = Engine.get_process_frames()
	while before == Engine.get_process_frames(): await process_frame

func selected(sprite: int) -> Dictionary:
	return {"ok":true,"consumer":"player","sprite_id":sprite,"manifest_path":directory.path_join("bank.json"),"manifest_sha256":"b".repeat(64),"role_actions":{"idle":3,"attack":4},"loop_policy":{"idle":true,"attack":false},"host_policy":"fixture"}

## idle: 8 pictures, one page each (0..7); attack: 6 pictures (8..13 for every
## facing); walk: one page per facing (14..21).
const PAGES: int = 22
func fixture(sprite: int, size: int = 32) -> Dictionary:
	var inputs: Dictionary = STORE.selection_inputs(selected(sprite))
	var path: String = directory.path_join(FORMAT.FORMAT_TAG).path_join(STORE.file_for(inputs))
	var images: Array = []
	var table := PackedInt32Array()
	var states: Array = []
	for page: int in PAGES:
		var image := Image.create_empty(size,size,false,Image.FORMAT_RGBA8)
		image.fill(Color(page / 32.0,0.4,0.6,1.0))
		images.append(image)
		table.append_array(PackedInt32Array([page,0,0,size,size]))
		states.append(PackedInt32Array([page,0,1,0,page,-1,0,0]))
	var tracks: Dictionary = {}
	for role: Array in [["idle",range(0,8),true],["attack",range(8,14),false],["walk",[],true]]:
		var directions: Array = []
		for d: int in 8:
			var shown: Array = role[1] if role[0] != "walk" else [14 + d]
			var times := PackedFloat64Array(); var starts := PackedInt32Array([0]); var zeros := PackedInt32Array()
			for at: int in shown.size():
				times.append(0.05); starts.append(at + 1); zeros.append(0)
			directions.append({"durations":times,"source_frames":PackedInt32Array(range(shown.size())),"source_groups":zeros,"seg_start":starts,"seg_end":times,"seg_state":PackedInt32Array(shown),"end_state":shown[-1]})
		tracks[role[0]] = {"loop":role[2],"static_pending_timing":false,"directions":directions}
	var index: Dictionary = {"images":table,"states":states,"entries":[{"inputs":inputs,"tracks":tracks}],"colors":PackedFloat32Array([1,1,1,1])}
	check(FORMAT.write(path,index,images).ok,"fixture writes")
	var found: Dictionary = STORE.lookup_inputs(inputs)
	check(not found.is_empty(),"fixture is accepted through the real lookup")
	return found

func here(actor: STORE.CookedActor) -> Array:
	var out: Array = []
	for page: int in actor.textures.size(): if actor.textures[page] is Texture2D: out.append(page)
	return out

func count(name: String) -> int: return int(STORE.stats().counters.get(name,0))

func settle() -> void:
	for turn: int in 400:
		if STORE._ahead_queue.is_empty() and STORE._ahead_jobs.is_empty(): return
		var before: int = count("page_ahead_upload")
		STORE.pump_ahead_pages()
		STORE.pump_ahead_pages()
		check(count("page_ahead_upload") - before <= 1 and STORE._ahead_jobs.size() <= STORE.AHEAD_MAX_JOBS,"one upload a frame, a bounded number of reads")
		await next_frame()

func run() -> void:
	directory = OS.get_user_data_dir().path_join("cooked_boss_ahead_test_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory.path_join(FORMAT.FORMAT_TAG))
	STORE.reset_for_tests()
	STORE.root_override = directory
	var pressure: Script = load("res://scripts/boot/memory_pressure.gd")
	var found: Dictionary = fixture(1)
	var actor: STORE.CookedActor = found.actor
	var entry: Dictionary = found.entry
	check(STORE.next_pages(actor,entry,"idle",3,6,4) == PackedInt32Array([7,0,1,2]),"a loop goes on at its start")
	check(STORE.next_pages(actor,entry,"attack",3,12,4) == PackedInt32Array([13]),"a single motion ends")
	check(STORE.next_pages(actor,entry,"attack",3,-1,3) == PackedInt32Array([8,9,10]) and STORE.next_pages(actor,entry,"hit",3,-1,3).is_empty(),"another motion starts at its first picture; an absent one has none")
	check(not STORE.large_body(actor) and actor.raw_bytes == PAGES * 32 * 32 * 4,"a small body is read ahead only for a boss")
	actor.raw_bytes = STORE.AHEAD_BODY_BYTES
	check(STORE.large_body(actor),"a large one whoever wears it")
	# The boss stands facing 3.
	check(STORE.page_texture(actor,0) != null and count("page_demand_read") == 1,"the shown picture is read at once")
	STORE.look_ahead(actor,entry,"idle",3,0)
	check(here(actor) == [0],"asking reads nothing on the calling frame")
	await settle()
	var expected: Array = [0,1,2,3,4,5,8,9,10,14 + 2,14 + 3,14 + 4]
	check(here(actor) == expected,"the next pictures, the attack and walk of its facing and the walk beside it: %s" % [here(actor)])
	var file := FileAccess.open(actor.path,FileAccess.READ)
	for page: int in here(actor):
		check((actor.textures[page] as Texture2D).get_image().get_data() == FORMAT.read_page(file,actor.index.pages[page],actor.data_start).get_data(),"page %d is the synchronous read's" % page)
	file = null
	# Its attack starts: no read on the main thread, and the rest follows.
	for state: int in range(8,14):
		STORE.page_texture(actor,state)
		STORE.look_ahead(actor,entry,"attack",3,state)
		await settle()
	check(count("page_demand_read") == 1,"the whole attack drew without a main-thread read")
	# A page still on its way is not waited for.
	STORE.look_ahead(actor,entry,"idle",3,5)
	STORE.page_texture(actor,7)
	check(actor.textures[7] is Texture2D,"a page needed first is there at once")
	await settle()
	# The reserve keeps its byte budget; the running motion comes first.
	STORE.budget_bytes = 6 * 32 * 32 * 4
	STORE.trim_to_budget()
	STORE.look_ahead(actor,entry,"walk",6,20)
	await settle()
	check(STORE._page_bytes <= STORE.budget_bytes,"never more than the reserve's budget")
	STORE.budget_bytes = STORE.DEFAULT_BUDGET_BYTES
	# A body whose pages just fit loses them to the reads ahead: they stop, and go
	# on for good when drawing needs its own reads anyway.
	var tight: Dictionary = fixture(4)
	var body: STORE.CookedActor = tight.actor
	STORE.budget_bytes = 9 * 32 * 32 * 4
	var stopped: int = -1
	for turn: int in 40:
		STORE.look_ahead(body,tight.entry,["idle","attack"][turn % 2],turn % 8,[0,8][turn % 2])
		await settle()
		if body.ahead_state < 0:
			stopped = turn
			break
	check(stopped >= 0 and body.ahead_again > 0 and count("ahead_stopped") == 1,"reading the same dropped pages again stops the reads ahead: %s" % [[stopped,body.ahead_read,body.ahead_again]])
	STORE.look_ahead(body,tight.entry,"walk",6,20)
	check(STORE._ahead_queue.is_empty() and STORE._ahead_jobs.is_empty(),"nothing more is asked for it")
	for turn: int in 200:
		if body.ahead_state > 0: break
		STORE.page_texture(body,turn % PAGES)
	check(body.ahead_state == 1 and body.ahead_own == STORE.AHEAD_RESUME_READS,"its own reads bring them back")
	for turn: int in 10:
		STORE.look_ahead(body,tight.entry,["idle","attack"][turn % 2],turn % 8,[0,8][turn % 2])
		await settle()
	check(body.ahead_state == 1,"and they are not stopped twice")
	STORE.budget_bytes = STORE.DEFAULT_BUDGET_BYTES
	var fields: Dictionary = load("res://scripts/boot/frame_hitch_probe.gd").alive_fields("fixture")
	check(int(fields.cook_ahead) == count("page_ahead_upload") and int(fields.cook_read) == count("page_demand_read") and int(fields.cook_ahead_late) > 0 and int(fields.cook_ahead_again) > 0 and int(fields.cook_ahead_stopped) == 1,"the phone's record counts them")
	var metrics: Array = load("res://scripts/boot/performance_report_session.gd").METRICS
	check(["cook_read","cook_ahead","cook_ahead_late","cook_ahead_unseen","cook_ahead_again","cook_ahead_stopped"].all(func(key: String) -> bool: return key in metrics and fields.has(key)),"and the report exports them")
	STORE._ahead_active.erase(body.path)
	STORE._ahead_motion.clear()
	STORE.look_ahead(actor,entry,"walk",6,20)
	await settle()
	# Two bosses share the look-ahead bytes; one that is gone asks for nothing.
	var second: Dictionary = fixture(2)
	STORE.look_ahead(second.actor,second.entry,"idle",0,0)
	check(STORE._ahead_active.size() == 2,"both count while they are shown")
	STORE._ahead_active[actor.path] -= STORE.AHEAD_ACTIVE_MSEC + 1
	STORE.look_ahead(second.actor,second.entry,"idle",0,1)
	check(STORE._ahead_active.size() == 1 and not STORE._ahead_motion.has(actor.path),"one that left gives its share back")
	await settle()
	var third: Dictionary = fixture(3)
	STORE.look_ahead(third.actor,third.entry,"idle",0,0)
	STORE._cache.erase(third.actor.path)
	third.clear()
	STORE.finish_ahead_pages()
	check(STORE._ahead_queue.is_empty() and STORE._ahead_jobs.is_empty(),"teardown joins its reads")
	# Little memory: only what is shown.
	pressure.low = true
	STORE.look_ahead(actor,entry,"idle",1,3)
	check(STORE._ahead_queue.is_empty() and STORE._ahead_jobs.is_empty(),"nothing ahead while memory is low")
	pressure.low = false
	var drain: String = FileAccess.get_file_as_string("res://scripts/boot/exit_task_drain.gd")
	check(drain.contains("finish_ahead_pages"),"closing the game joins the reads")
	STORE.reset_for_tests()
	STORE.root_override = ""
	print("COOKED_BOSS_AHEAD_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
