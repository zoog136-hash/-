extends RefCounted
## Device-local cooked frames of the original UI atlases ("쿠킹 조각").
##
## A window shows a few dozen frames. Each used to need its whole 2048 x 2048
## page (16 MB) decoded again whenever the page cache had let it go, then a
## script loop over the frame's pixels for Cocos' premultiplied colours. On a
## PC that was 290 ms of the guardian window's 396 ms first build, and the same
## pages were decoded again for the next window. A frame that was cut once is
## kept as it was cut; later it is read alone and its page is not touched.
##
## Integrity (docs/RESOURCE_INTEGRITY_POLICY.md, "변환 시 1회 검증 + 변환물 SHA
## 고정"), as source_page_cook.gd: a frame is cooked only from a page that
## source_pack.gd took from bytes verified against the pinned SHA-256. Its
## identity is that SHA-256, the manifest's cut (rect, trim, rotation, size)
## and the pixel mode; the folder is keyed by the code that cuts and converts.
## The file is used only while the original page keeps the size and time it had
## when it was cooked and the file's own SHA-256 (header and pixels, checked on
## every read) matches. Anything else keeps the original path unchanged.
##
## Files live beside the cooked pages in user://, never in the repository.
## One worker task writes them; it touches its own bytes and files only.
const PAGE_COOK=preload("res://scripts/ui/original_ui/source_page_cook.gd")
const BAKE=preload("res://scripts/resources/current523_bake_cache.gd")
const CODE: Array=["res://scripts/ui/original_ui/atlas_pixels.gd","res://scripts/ui/original_ui/cocos_premultiply_pixels.gd","res://scripts/ui/original_ui/source_frame_cook.gd"]
const MAGIC: int=0x46555754 # "TWUF" little-endian
const HEADER_BYTES: int=4*6+8*2+32
const DIGEST_BYTES: int=32
const FLAG_PMA: int=1
const MAX_EDGE: int=2048
## Pixels waiting for the worker; a frame over it is cooked another time.
const MAX_PENDING_BYTES: int=8*1024*1024
## Every frame of the pack is 196 MB; what a player opens is a few. Over this
## the oldest files go first, those shown in this session last of all.
const DEFAULT_MAX_BYTES: int=40*1024*1024
## A device with less room left than this gets no new files.
const MIN_FREE_BYTES: int=200*1024*1024
## An original page's size and time are read once per burst of frames.
const STAMP_MSEC: int=500

static var counters: Dictionary={}
static var _key: Variant=null
static var _stamps: Dictionary={}
static var _lock:=Mutex.new()
static var _queue: Array=[]
static var _queued: Dictionary={}
static var _pending_bytes: int=0
static var _working: bool=false
static var _task: int=-1
static var _swept: String=""
static var max_bytes: int=DEFAULT_MAX_BYTES
static var min_free_bytes: int=MIN_FREE_BYTES
## Frames read or cut in this session (guarded by _lock).
static var _used: Dictionary={}
## Bytes of all files; worker only, counted once per session (_sweep).
static var _stored: int=0

static func enabled() -> bool:
	return PAGE_COOK.enabled and not _code_key().is_empty()

static func _code_key() -> String:
	if _key==null:_key=BAKE.code_key(CODE).left(16)
	return _key

static func root() -> String:
	return (PAGE_COOK.root_override if not PAGE_COOK.root_override.is_empty() else PAGE_COOK.ROOT).path_join("frames")

static func path_for(identity: String) -> String:
	return root().path_join(_code_key()).path_join(identity.left(2)).path_join(identity+".twuf")

## The cut of `frame` ({} = the whole page) from the page pinned as `page_sha`.
static func identity(page_sha: String, frame: Dictionary, cocos_pixels: bool) -> String:
	if page_sha.length()!=64:return ""
	var parts: PackedStringArray=[page_sha,"cocos" if cocos_pixels else "straight","r" if frame.get("rotated",false) else "-"]
	for field: String in ["rect","source_rect","source_size"]:
		var values: Variant=frame.get(field,[])
		if not values is Array:return ""
		for value: Variant in values:parts.append(str(int(value)))
		parts.append("|")
	return ",".join(parts).sha256_text()

static func _count(name: String) -> void:
	counters[name]=int(counters.get(name,0))+1

static func _stamp(page_path: String) -> Array:
	var now: int=Time.get_ticks_msec()
	var known: Variant=_stamps.get(page_path)
	if known is Array and now-int(known[1])<STAMP_MSEC:return known[0]
	var stamp: Array=PAGE_COOK._stamp(page_path)
	if _stamps.size()>256:_stamps.clear()
	_stamps[page_path]=[stamp,now]
	return stamp

static func has(identity: String) -> bool:
	return not identity.is_empty() and enabled() and FileAccess.file_exists(path_for(identity))

## The cooked frame (RGBA8, meta "cocos_png_pma" of its page), or null.
static func read(identity: String, page_path: String) -> Image:
	if identity.is_empty() or not enabled():return null
	var path: String=path_for(identity)
	var bytes: PackedByteArray=FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():return null
	var stamp: Array=_stamp(page_path)
	if stamp.is_empty():return null
	var body: int=HEADER_BYTES+DIGEST_BYTES
	if bytes.size()<=body or bytes.decode_u32(0)!=MAGIC or bytes.slice(40,72).hex_encode()!=identity:return _reject(path,"header")
	if PAGE_COOK._sha256(bytes.slice(0,HEADER_BYTES)+bytes.slice(body))!=bytes.slice(HEADER_BYTES,body):return _reject(path,"sha")
	if [bytes.decode_s64(24),bytes.decode_s64(32)]!=stamp:
		# The page changed since it was verified: the original path decides.
		_count("original_changed")
		return null
	var width: int=bytes.decode_u32(4)
	var height: int=bytes.decode_u32(8)
	var raw_size: int=bytes.decode_u32(16)
	if width<=0 or height<=0 or width>MAX_EDGE or height>MAX_EDGE or raw_size!=width*height*4 or bytes.decode_u32(20)!=bytes.size()-body:return _reject(path,"size")
	var pixels: PackedByteArray=bytes.slice(body).decompress(raw_size,FileAccess.COMPRESSION_ZSTD)
	if pixels.size()!=raw_size:return _reject(path,"pixels")
	var image:=Image.create_from_data(width,height,false,Image.FORMAT_RGBA8,pixels)
	if image==null or image.is_empty():return _reject(path,"image")
	image.set_meta("cocos_png_pma",(bytes.decode_u32(12)&FLAG_PMA)!=0)
	_count("hit")
	_lock.lock()
	_used[identity]=true
	_lock.unlock()
	return image

static func _reject(path: String, reason: String) -> Image:
	DirAccess.remove_absolute(path)
	_count(reason)
	return null

## Worker-safe: the whole file of one frame, empty on unusable input.
static func encode(identity: String, pixels: PackedByteArray, width: int, height: int, pma: bool, stamp: Array) -> PackedByteArray:
	if identity.length()!=64 or stamp.size()!=2 or width<=0 or height<=0 or width>MAX_EDGE or height>MAX_EDGE or pixels.size()!=width*height*4:return PackedByteArray()
	var payload: PackedByteArray=pixels.compress(FileAccess.COMPRESSION_ZSTD)
	if payload.is_empty():return PackedByteArray()
	var head:=PackedByteArray()
	head.resize(40)
	for field: Array in [[0,MAGIC],[4,width],[8,height],[12,FLAG_PMA if pma else 0],[16,pixels.size()],[20,payload.size()]]:head.encode_u32(field[0],field[1])
	head.encode_s64(24,int(stamp[0]))
	head.encode_s64(32,int(stamp[1]))
	head.append_array(identity.hex_decode())
	return head+PAGE_COOK._sha256(head+payload)+payload

## Main thread, after `image` was cut from a page verified at `page_path`.
static func submit(identity: String, image: Image, pma: bool, page_path: String) -> void:
	if identity.is_empty() or not enabled() or image==null or image.is_empty() or image.get_format()!=Image.FORMAT_RGBA8 or image.has_mipmaps():return
	if maxi(image.get_width(),image.get_height())>MAX_EDGE:return
	var stamp: Array=_stamp(page_path)
	if stamp.is_empty():return
	var bytes: int=image.get_data_size()
	_lock.lock()
	var wanted: bool=not _queued.has(identity) and _pending_bytes+bytes<=MAX_PENDING_BYTES
	if wanted:
		_queued[identity]=true
		_used[identity]=true
		_pending_bytes+=bytes
		_queue.append([identity,image.get_data(),image.get_width(),image.get_height(),pma,stamp,path_for(identity)])
	var start: bool=wanted and not _working
	if start:_working=true
	_lock.unlock()
	if not start:return
	# The last task has nothing left to do; its id is given back here.
	if _task>=0:WorkerThreadPool.wait_for_task_completion(_task)
	_task=WorkerThreadPool.add_task(_drain.bind(root(),_code_key()),false,"Cook original UI frames")

static func _drain(frames_root: String, code_key: String) -> void:
	_sweep(frames_root,code_key)
	var room: bool=_has_room(frames_root)
	while true:
		_lock.lock()
		if _queue.is_empty():
			_working=false
			_lock.unlock()
			return
		var work: Array=_queue.pop_front()
		_lock.unlock()
		var file: PackedByteArray=encode(work[0],work[1],work[2],work[3],work[4],work[5]) if room else PackedByteArray()
		if not file.is_empty():
			if _stored+file.size()>max_bytes:_evict(frames_root.path_join(code_key),max_bytes*3/4)
			# Still full: this session alone shows more than the limit.
			if _stored+file.size()<=max_bytes:
				var before: int=int(FileAccess.get_size(work[6])) if FileAccess.file_exists(work[6]) else 0
				# A write that fails (full storage) leaves no file and stops this run.
				if PAGE_COOK.write_file(work[6],file):_stored+=file.size()-before
				else:room=false
			else:room=false
		_lock.lock()
		_pending_bytes-=(work[1] as PackedByteArray).size()
		_queued.erase(work[0])
		_lock.unlock()

## False when the device is short of storage (unknown counts as enough).
static func _has_room(frames_root: String) -> bool:
	DirAccess.make_dir_recursive_absolute(frames_root)
	var dir:=DirAccess.open(frames_root)
	var free: int=dir.get_space_left() if dir!=null else 0
	return free<=0 or free>=min_free_bytes

## [time, size, path] of every cooked file; a write cut off by the end of the
## process is removed on the way.
static func _files(folder: String) -> Array:
	var found: Array=[]
	for part: String in DirAccess.get_directories_at(folder) if DirAccess.dir_exists_absolute(folder) else PackedStringArray():
		for name: String in DirAccess.get_files_at(folder.path_join(part)):
			var path: String=folder.path_join(part).path_join(name)
			if name.get_extension()!="twuf":DirAccess.remove_absolute(path)
			else:found.append([int(FileAccess.get_modified_time(path)),int(FileAccess.get_size(path)),path])
	return found

static func _evict(folder: String, target: int) -> void:
	_lock.lock()
	var used: Dictionary=_used.duplicate()
	_lock.unlock()
	var files: Array=_files(folder)
	files.sort_custom(func(a: Array, b: Array) -> bool:return a[0]<b[0])
	_stored=0
	for file: Array in files:_stored+=int(file[1])
	for file: Array in files:
		if _stored<=target:return
		if used.has(str(file[2]).get_file().get_basename()):continue
		if DirAccess.remove_absolute(file[2])==OK:_stored-=int(file[1])

## Counts what is stored. Frames another version of the cutting code left are
## never read again and go.
static func _sweep(frames_root: String, code_key: String) -> void:
	if _swept==frames_root:return
	_swept=frames_root
	_stored=0
	for file: Array in _files(frames_root.path_join(code_key)):_stored+=int(file[1])
	if not DirAccess.dir_exists_absolute(frames_root):return
	for name: String in DirAccess.get_directories_at(frames_root):
		if name==code_key or name.length()!=16 or not name.is_valid_hex_number():continue
		var folder: String=frames_root.path_join(name)
		for part: String in DirAccess.get_directories_at(folder):
			for file: String in DirAccess.get_files_at(folder.path_join(part)):DirAccess.remove_absolute(folder.path_join(part).path_join(file))
			DirAccess.remove_absolute(folder.path_join(part))
		DirAccess.remove_absolute(folder)

## Teardown and tests: waits for the frames that are being written.
static func finish() -> void:
	if _task>=0:WorkerThreadPool.wait_for_task_completion(_task)
	_task=-1
