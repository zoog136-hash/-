extends RefCounted
## Prepares the frame textures of original windows before their first open,
## in idle time: each atlas page is read on a worker (the cooked page when
## this device has one, else the verified PNG, which is cooked for later
## sessions), then its frames are cut and uploaded on the main thread a few
## milliseconds per frame. The window's own open then finds every texture in
## the pack's texture cache instead of decoding pages in the tap's frame.
##
## Nothing here changes what a window shows: the same pack.texture() calls
## the window would make, earlier. Stops on memory pressure, pack change,
## cancel(), or when the frame budget (MAX_BYTES) is used.
const SOURCE_PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
const PAGE_CACHE=preload("res://scripts/ui/original_ui/source_pack_page_cache.gd")
const PAGE_COOK=preload("res://scripts/ui/original_ui/source_page_cook.gd")
const EXIT_TASKS=preload("res://scripts/boot/exit_task_drain.gd")
const PIXELS=preload("res://scripts/ui/original_ui/atlas_pixels.gd")
const MEMORY_PRESSURE=preload("res://scripts/boot/memory_pressure.gd")
const FRAME_HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
## Main-thread time per frame for cutting / uploading frames and reading scenes.
const FRAME_BUDGET_USEC: int=3000
## Decoded frame bytes one warm run may add (the texture cache keeps 32 MB).
const MAX_BYTES: int=12*1024*1024
## Larger frames (full backgrounds, one per symbol god) are left to the open
## that shows them: warming all of them would cost more memory than it saves.
const MAX_FRAME_BYTES: int=256*1024

static var _generation: int=0
static var _running: bool=false
static var _done: Dictionary={}
static var last_run: Dictionary={}

static func running() -> bool:
	return _running

static func cancel() -> void:
	_generation+=1
	_running=false

## Starts warming `members` (the scene members a window mounts on its first
## open; nested projects are not followed, so a window lists the members of
## its first page only).
## Members already warmed for this pack are skipped. Returns false when
## nothing was started. `largest`: the largest frame prepared (a caller that
## is about to show the whole scene takes its backgrounds too). `wanted`: given
## for a scene that opens in any case within moments, so little free memory does
## not stop it: the frame that opens it would take the same memory and decode
## every page (the death popup, 341 ms of one frame on the phone 523.2622). Its
## pages are cut on the worker too and never kept, and what an earlier run
## prepared is looked at again. Asked before every step: false ends the run and
## gives back what it prepared. Otherwise the caller says keep_due() once the
## scene is open, or release_due() when it will not open.
static func warm(pack: RefCounted, members: Array[String], largest: int=MAX_FRAME_BYTES, wanted: Callable=Callable()) -> bool:
	var due: bool=not wanted.is_null()
	if pack==null or (MEMORY_PRESSURE.low and not due) or not PAGE_CACHE.enabled or not Engine.get_main_loop() is SceneTree:return false
	if not pack.has_method("texture") or str(pack.get("manifest_sha256")).length()!=64:return false
	var pending: Array[String]=[]
	for member: String in members:
		if due or not _done.has(_done_key(pack,member)):pending.append(member)
	if pending.is_empty():return false
	if _running:cancel()
	_generation+=1
	_run(weakref(pack),_generation,pending,largest,wanted)
	return true

## `members` are prepared again by the next warm(): their pictures were let go.
static func forget(pack: RefCounted, members: Array[String]) -> void:
	for member: String in members:_done.erase(_done_key(pack,member))

static func _done_key(pack: RefCounted, member: String) -> String:
	return str(pack.get_instance_id())+"|"+member

static func _current(pack_ref: WeakRef, generation: int, wanted: Callable) -> RefCounted:
	if generation!=_generation or not PAGE_CACHE.enabled or (MEMORY_PRESSURE.low if wanted.is_null() else not is_wanted(wanted)):return null
	return pack_ref.get_ref()

static func is_wanted(wanted: Callable) -> bool:
	return wanted.is_valid() and bool(wanted.call())

## Pictures prepared for a due scene that has not opened yet: [pack, reference].
static var _due_made: Array=[]

static func keep_due() -> void:
	_due_made.clear()

static func release_due() -> void:
	for made: Array in _due_made:
		var pack: RefCounted=made[0].get_ref()
		if pack!=null:pack.release_texture(made[1])
	_due_made.clear()

## Texture references of `tree` (node pictures and texture keyframes).
static func _collect(value: Variant, refs: Dictionary) -> void:
	if value is Dictionary:
		var path: Variant=value.get("path")
		if path is String and (path as String).get_extension().to_lower()=="png" and (value.has("plistFile") or value.has("resourceType")):
			var key: String=str(value.get("plistFile",""))+":"+str(path)
			if not refs.has(key):refs[key]=value
		for item: Variant in value.values():
			if item is Dictionary or item is Array:_collect(item,refs)
	elif value is Array:
		for item: Variant in value:
			if item is Dictionary or item is Array:_collect(item,refs)

## Decoded size of an atlas frame from the manifest; for a file page an
## estimate from its PNG size (its pixel size is only known once read).
static func _frame_bytes(pack: RefCounted, reference: Dictionary) -> int:
	var plist: String=str(reference.get("plistFile",""))
	if plist.is_empty():return int(pack.manifest.get("files",{}).get(SOURCE_PACK._member(str(reference.path)),{}).get("bytes",0))*4
	var size: Variant=SOURCE_PACK.FRAME_ROWS.row(pack.manifest.get("atlases",{}).get(SOURCE_PACK._member(plist),{}),str(reference.path)).get("source_size")
	return int(size[0])*int(size[1])*4 if size is Array and size.size()==2 else 0

static func _page_member(pack: RefCounted, reference: Dictionary) -> String:
	var plist: String=str(reference.get("plistFile",""))
	if plist.is_empty():return SOURCE_PACK._member(str(reference.path))
	return str(pack.manifest.get("atlases",{}).get(SOURCE_PACK._member(plist),{}).get("page",""))

static func _run(pack_ref: WeakRef, generation: int, members: Array[String], largest: int, wanted: Callable) -> void:
	_running=true
	var due: bool=not wanted.is_null()
	var tree: SceneTree=Engine.get_main_loop()
	var stats: Dictionary={"members":0,"pages":0,"textures":0,"bytes":0,"frames":0,"slice_max_usec":0,"stopped":""}
	last_run=stats
	var owner: int=hash("source_window_prewarm")
	# 1. Scene texture references (one record read per slice).
	var pages: Dictionary={}
	var order: Array[String]=[]
	var seen: Dictionary={}
	var started: int=Time.get_ticks_usec()
	for member: String in members:
		var pack: RefCounted=_current(pack_ref,generation,wanted)
		if pack==null:break
		if seen.has(member):continue
		seen[member]=true
		var phase: int=FRAME_HITCH.now()
		var source: Dictionary=pack.scene(member)
		FRAME_HITCH.detail("ui.window_prewarm_scene",phase)
		var refs: Dictionary={}
		_collect(source,refs)
		for key: String in refs:
			var page: String=_page_member(pack,refs[key])
			if page.is_empty() or _frame_bytes(pack,refs[key])>largest:continue
			if not pages.has(page):
				pages[page]=[]
				order.append(page)
			(pages[page] as Array).append(refs[key])
		stats.members+=1
		pack=null
		stats.slice_max_usec=maxi(int(stats.slice_max_usec),Time.get_ticks_usec()-started)
		if Time.get_ticks_usec()-started>FRAME_BUDGET_USEC:
			stats.frames+=1
			await tree.process_frame
			started=Time.get_ticks_usec()
	# 2. Pages on a worker, frames cut on the main thread within the budget.
	for page: String in order:
		var pack: RefCounted=_current(pack_ref,generation,wanted)
		if pack==null or int(stats.bytes)>=MAX_BYTES:break
		var entry: Dictionary=pack.manifest.get("files",{}).get(page,{})
		var digest: String=str(entry.get("sha256",""))
		if digest.length()!=64 or not SOURCE_PACK._safe_member(page):continue
		var key: String=PAGE_CACHE.page_key(pack.manifest_sha256,pack.root,page,digest)
		var refs: Array=pages[page]
		var missing: Array=refs.filter(func(reference: Dictionary) -> bool:return not _cached(pack,reference))
		if missing.is_empty():continue
		# Frames cut before on this device need no page at all.
		var needs_page: bool=missing.any(func(reference: Dictionary) -> bool:return not pack.frame_is_cooked(reference))
		var leased: bool=not needs_page or PAGE_CACHE.acquire_page(key,owner)!=null
		if not leased:
			var path: String=pack.root.path_join("originals").path_join(page)
			var work: Dictionary={"key":key,"path":path,"bytes":int(entry.get("bytes",0)),"sha":digest,"modified":FileAccess.get_modified_time(path)}
			if due:work["cut"]=missing.map(pack.cut_spec)
			pack=null
			var task: int=WorkerThreadPool.add_task(_load_page.bind(work),false,"Original window page")
			if task<0:break
			# Awaited across frames: a quit in between leaves it to the
			# teardown drain (exit_task_drain.gd).
			EXIT_TASKS.track(task)
			while not WorkerThreadPool.is_task_completed(task):
				stats.frames+=1
				await tree.process_frame
			EXIT_TASKS.untrack(task)
			WorkerThreadPool.wait_for_task_completion(task)
			pack=_current(pack_ref,generation,wanted)
			var image: Image=work.get("image")
			if pack==null:break
			if due:
				if image==null or FileAccess.get_modified_time(work.path)!=work.modified:continue
				stats.pages+=1
				image=null
				work.erase("image")
				started=Time.get_ticks_usec()
				for index: int in range(missing.size()):
					var cut: Image=work.cuts[index]
					work.cuts[index]=null
					if cut==null:continue
					pack=_current(pack_ref,generation,wanted)
					if pack==null or int(stats.bytes)>=MAX_BYTES:break
					var phase: int=FRAME_HITCH.now()
					pack.adopt_cut(missing[index],cut,bool(work.pma))
					_due_made.append([pack_ref,missing[index]])
					FRAME_HITCH.detail("ui.window_prewarm_texture",phase)
					stats.textures+=1
					stats.bytes+=cut.get_data_size()
					pack=null
					stats.slice_max_usec=maxi(int(stats.slice_max_usec),Time.get_ticks_usec()-started)
					if Time.get_ticks_usec()-started>FRAME_BUDGET_USEC:
						stats.frames+=1
						await tree.process_frame
						started=Time.get_ticks_usec()
				continue
			if image==null or FileAccess.get_modified_time(work.path)!=work.modified or image.get_data_size()>PAGE_CACHE.budget_bytes:continue
			image.set_meta(PIXELS.OPAQUE_CROPS,{})
			PAGE_CACHE.store_page(key,owner,image)
			stats.pages+=1
		started=Time.get_ticks_usec()
		for reference: Dictionary in missing:
			pack=_current(pack_ref,generation,wanted)
			if pack==null or int(stats.bytes)>=MAX_BYTES:break
			var phase: int=FRAME_HITCH.now()
			var texture: Texture2D=pack.texture(reference,true)
			FRAME_HITCH.detail("ui.window_prewarm_texture",phase)
			if texture!=null:
				if due:_due_made.append([pack_ref,reference])
				stats.textures+=1
				stats.bytes+=texture.get_width()*texture.get_height()*4
			pack=null
			stats.slice_max_usec=maxi(int(stats.slice_max_usec),Time.get_ticks_usec()-started)
			if Time.get_ticks_usec()-started>FRAME_BUDGET_USEC:
				stats.frames+=1
				await tree.process_frame
				started=Time.get_ticks_usec()
		PAGE_CACHE.release(owner,[key])
	var pack: RefCounted=_current(pack_ref,generation,wanted)
	if pack!=null:
		for member: String in members:_done[_done_key(pack,member)]=true
		stats.stopped="done"
	elif due and not is_wanted(wanted):stats.stopped="unwanted"
	else:stats.stopped="cancelled" if generation!=_generation else "memory_or_pack"
	if generation!=_generation:return
	_running=false
	if stats.stopped=="unwanted":release_due()

static func _cached(pack: RefCounted, reference: Dictionary) -> bool:
	return pack._texture_cache.lookup(SOURCE_PACK._cocos_key(reference))!=null

## Worker: the cooked page when it matches, else the verified original PNG
## (cooked on the way, as the menu warm-up does). Touches no shared state.
static func _load_page(work: Dictionary) -> void:
	_read_page(work)
	var page: Image=work.get("image")
	if page==null or not work.has("cut"):return
	page.set_meta(PIXELS.OPAQUE_CROPS,{})
	work["pma"]=bool(page.get_meta("cocos_png_pma",false))
	work["cuts"]=SOURCE_PACK.cut_frames(page,work.cut)

static func _read_page(work: Dictionary) -> void:
	var cooked: Image=PAGE_COOK.read(work.sha,work.path,false)
	if cooked!=null:
		work["image"]=cooked
		return
	if int(work.bytes)>=33 and int(work.bytes)<=SOURCE_PACK.BUFFERED_PNG_MAX_BYTES:
		# A due scene waits for these pages: packing the whole page for later
		# sessions took longer than decoding it, and its pictures are kept one
		# by one (source_frame_cook.gd).
		SOURCE_PACK._decode_menu_page(work,not work.has("cut"))
