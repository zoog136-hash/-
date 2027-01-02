extends RefCounted
## Explicit private source pack. Failed replacement preserves the prior pack.
const PMA_PIXELS=preload("res://scripts/ui/original_ui/cocos_premultiply_pixels.gd")
const FRAME_HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const PIXELS=preload("res://scripts/ui/original_ui/atlas_pixels.gd")
const FRAME_ROWS = preload("res://scripts/ui/original_ui/atlas_frame_rows.gd")
const SETTINGS_FRAMES = preload("res://scripts/ui/original_ui/source_settings_frames.gd")
# A cold PNG normally needs three opens (SHA, decoder, Cocos metadata).
# Cap the same-byte buffer so unusually large/non-PNG pages retain the
# existing streaming verification path instead of increasing memory unboundedly.
const BUFFERED_PNG_MAX_BYTES: int=8*1024*1024
const MENU_WARM_MAX_EDGE: int = 2048
const MENU_WARM_MAX_PAGES: int = 3
const MENU_WARM_PARALLEL_PAGES: int = 2
static var _warming_menu_pages: bool = false
## Decoded CPU pages and reconstructed frames are shared across instances that
## opened the same verified pack; see source_pack_page_cache.gd for identity,
## leases and the idle byte budget. This instance leases pages during
## texture builds. Displayed textures have their own lifetime.
const PAGE_CACHE=preload("res://scripts/ui/original_ui/source_pack_page_cache.gd")
const VERIFIED=preload("res://scripts/resources/verified_file_memo.gd")
## SHA-256 results kept across restarts (size + mtime stamp of a file that
## already hashed correctly on this device).
const STAMPED=preload("res://scripts/io/verified_stamps.gd")
## Device-local cooked pages: decoded once from verified bytes, pinned by their
## own SHA-256 and the original's (source_page_cook.gd).
const PAGE_COOK=preload("res://scripts/ui/original_ui/source_page_cook.gd")
## Frames cut before on this device, read without their page (source_frame_cook.gd).
const FRAME_COOK=preload("res://scripts/ui/original_ui/source_frame_cook.gd")
## Keep decoded pages together through clustered frame and staged UI builds.
## Afterward the shared reserve can drop them even while the UI stays open.
const PAGE_LEASE_BATCH_SECONDS: float = 0.75
## Cache ownership is bounded even when a HUD keeps this pack for the whole
## session. Active controls/fonts keep their own textures; weak hits reuse
## those exact objects after the cache drops its strong reserve.
const TEXTURE_CACHE=preload("res://scripts/resources/source523_texture_cache.gd")
## After the first verified open, the scene and layout trees (about 250 MB
## parsed for the main HUD pack) live in a device-local record bake keyed by
## the manifest pin and source_pack_manifest.gd; `manifest.scenes`/`layout_sources` keep
## their member names with empty values and scene()/layout_source() read one
## tree at a time. The manifest bytes are still hash-checked on every open.
const BAKE=preload("res://scripts/resources/current523_bake_cache.gd")
const MANIFEST=preload("res://scripts/ui/original_ui/source_pack_manifest.gd")
## The loading scope's producer (its key covers only that file's inputs).
const LOADING_SCOPE=preload("res://scripts/ui/original_ui/source_loading_scope_producer.gd")
const LOADING_FX_MEMBER := LOADING_SCOPE.LOADING_FX_MEMBER
const LOADING_FX_ATLAS := LOADING_SCOPE.LOADING_FX_ATLAS
const LOADING_FX_FONT := LOADING_SCOPE.LOADING_FX_FONT
const WORLD_LOADING_MEMBER := LOADING_SCOPE.WORLD_LOADING_MEMBER
const WORLD_LOADING_LAYOUT := LOADING_SCOPE.WORLD_LOADING_LAYOUT
const WORLD_LOADING_ATLAS := LOADING_SCOPE.WORLD_LOADING_ATLAS
const WORLD_LOADING_SHA := LOADING_SCOPE.WORLD_LOADING_SHA
const WORLD_LOADING_LAYOUT_SHA := LOADING_SCOPE.WORLD_LOADING_LAYOUT_SHA
const MANIFEST_MAX_BYTES := 128 * 1024 * 1024
static var bake_enabled: bool=true
var _scoped_loading_fx := false
var _records: RefCounted
var manifest: Dictionary={}
var root: String=""
var manifest_sha256: String=""
var last_error: String=""
var _pages: Dictionary={}
var _texture_cache=TEXTURE_CACHE.new()
var _settings_frames: RefCounted
var _settings_frames_checked := false
var _building_settings := false
var _fonts: Dictionary={}
var _bitmap_fonts: Dictionary={}
var _page_leases: Dictionary={}
var _page_release_scheduled: bool = false
var _menu_warm_generation: int = 0
var _menu_warm_requested: bool = false
# Captured at construction: a RefCounted cannot call its own methods during
# NOTIFICATION_PREDELETE, so the lease owner id must already be stored.
var _lease_owner: int=0

func _init() -> void:
	_lease_owner=get_instance_id()

func _notification(what: int) -> void:
	if what==NOTIFICATION_PREDELETE and not _page_leases.is_empty():
		# The engine empties the cache's script first when the game quits with a
		# pack still held; its pages are gone with it.
		if not (PAGE_CACHE as Object).has_method(&"release"):return
		PAGE_CACHE.release(_lease_owner,_page_leases.values())
		_page_leases.clear()

## The texture cache's resident decoded-payload estimate, and a trim of its
## strong references (oldest first) down to `target_bytes`. Textures still
## shown elsewhere stay valid and a later lookup re-admits them (weak hit).
func texture_cache_resident_bytes() -> int:
	return int(_texture_cache.metrics().resident_decoded_bytes_estimate)

func trim_texture_cache(target_bytes: int) -> void:
	_texture_cache.trim_to(target_bytes)
	_texture_cache.prune()

## Lets go of the texture of `reference` (as texture(reference, true) keeps it);
## one that is on the screen stays there and is found again.
func release_texture(reference: Dictionary) -> void:
	_texture_cache.release(_cocos_key(reference))

static func _cocos_key(reference: Dictionary) -> String:
	return str(reference.get("plistFile",""))+":"+str(reference.path)+":true"

## Screen/owner close: returns this instance's page leases so the pages become
## idle (evictable) unless another open screen still leases them. Textures
## already handed out stay valid; pages are re-acquired on the next decode.
func release_cache_leases() -> void:
	_settings_frames = null
	_settings_frames_checked = false
	_release_decoded_pages()

## Optional first-open preparation for authored menu pages. A tap keeps the
## normal synchronous miss path even if the background read is still running.
func warm_menu_pages(members: Array[String]) -> void:
	if _menu_warm_requested or _warming_menu_pages or _scoped_loading_fx or not PAGE_CACHE.enabled: return
	if manifest_sha256.length()!=64 or not Engine.get_main_loop() is SceneTree: return
	var plans: Array[Dictionary] = []
	for member: String in members:
		var plan := _cold_png_plan(member)
		if not plan.is_empty(): plans.append(plan)
		if plans.size()>=MENU_WARM_MAX_PAGES: break
	_menu_warm_requested = true
	if not plans.is_empty(): _warm_menu_pages(weakref(self),_menu_warm_generation,plans)

func _cold_png_plan(member: String) -> Dictionary:
	var entry: Dictionary = manifest.get("files",{}).get(member,{})
	var length: int = int(entry.get("bytes",0))
	var digest: String = str(entry.get("sha256",""))
	if member.get_extension().to_lower()!="png" or not _safe_member(member) or digest.length()!=64 or length<33 or length>BUFFERED_PNG_MAX_BYTES: return {}
	var key: String = PAGE_CACHE.page_key(manifest_sha256,root,member,digest)
	if PAGE_CACHE.page_leases(key)>=0: return {}
	var path: String = root.path_join("originals").path_join(member)
	return {"key":key,"path":path,"bytes":length,"sha":digest,"modified":FileAccess.get_modified_time(path)}

## Prepare the required pages alongside independent, synchronous main-thread work.
## The workers only read and verify bytes and decode private Images. Join them
## here, before the caller constructs any controls, even if the pack changed.
func with_required_pages(members: Array[String], prepare: Callable) -> void:
	var jobs: Array[Dictionary] = []
	var generation := _menu_warm_generation
	if not _scoped_loading_fx and PAGE_CACHE.enabled and manifest_sha256.length()==64:
		for member: String in members:
			if _pages.has(member): continue
			var work := _cold_png_plan(member)
			if work.is_empty() or (PAGE_COOK.enabled and FileAccess.file_exists(PAGE_COOK.path_for(work.sha))): continue
			var task := WorkerThreadPool.add_task(_decode_menu_page.bind(work,false),true,"Decode required original UI page")
			if task>=0: jobs.append({"task":task,"work":work})
			if jobs.size()>=2: break
	prepare.call()
	if jobs.is_empty(): return
	var started: int = FRAME_HITCH.now()
	for job: Dictionary in jobs:
		if WorkerThreadPool.wait_for_task_completion(job.task)!=OK: continue
		var work: Dictionary = job.work
		var image: Image = work.get("image")
		if image==null or generation!=_menu_warm_generation or not PAGE_CACHE.enabled: continue
		if PAGE_CACHE.page_leases(work.key)>=0 or image.get_data_size()>PAGE_CACHE.budget_bytes: continue
		if FileAccess.get_modified_time(work.path)!=work.modified or FileAccess.get_size(work.path)!=work.bytes: continue
		image.set_meta(PIXELS.OPAQUE_CROPS,{})
		PAGE_COOK.submit(image,work.sha,work.path)
		PAGE_CACHE.store_page(work.key,_lease_owner,image)
		PAGE_CACHE.release(_lease_owner,[work.key])
	FRAME_HITCH.detail("ui.page_join",started)

func cancel_menu_warmup() -> void:
	_menu_warm_generation += 1
	_menu_warm_requested = false

static func _warm_menu_pages(pack_ref: WeakRef, generation: int, plans: Array[Dictionary]) -> void:
	_warming_menu_pages = true
	var tree: SceneTree = Engine.get_main_loop()
	var next: int = 0
	var jobs: Array[Dictionary] = []
	# A menu hint returns before any decode is published: results are only
	# collected from the next frame on. Checking completion in the call's own
	# pass published a page synchronously whenever a worker finished before
	# the main thread got there (a busy CI runner: "a menu hint returns before
	# decode and publication", and a pack switched right after the hint could
	# still receive the retired pack's page).
	var collect: bool = false
	while next<plans.size() or not jobs.is_empty():
		var pack: RefCounted = pack_ref.get_ref()
		var current: bool = pack!=null and pack._menu_warm_generation==generation and PAGE_CACHE.enabled
		if not current: next = plans.size()
		while next<plans.size() and jobs.size()<MENU_WARM_PARALLEL_PAGES:
			var work: Dictionary = plans[next].duplicate()
			var task: int = WorkerThreadPool.add_task(_decode_menu_page.bind(work),false,"Original menu PNG")
			if task>=0: jobs.append({"id":task,"work":work})
			next += 1
		for index: int in range(jobs.size()-1,-1,-1):
			if not collect: break
			var job: Dictionary = jobs[index]
			if not WorkerThreadPool.is_task_completed(job.id): continue
			WorkerThreadPool.wait_for_task_completion(job.id)
			jobs.remove_at(index)
			var work: Dictionary = job.work
			var image: Image = work.get("image")
			if not current or image==null or PAGE_CACHE.page_leases(work.key)>=0: continue
			if image.get_data_size()>PAGE_CACHE.budget_bytes or FileAccess.get_modified_time(work.path)!=work.modified or FileAccess.get_size(work.path)!=work.bytes: continue
			image.set_meta(PIXELS.OPAQUE_CROPS,{})
			PAGE_CACHE.store_page(work.key,pack._lease_owner,image)
			PAGE_CACHE.release(pack._lease_owner,[work.key])
		pack = null
		collect = true
		if not jobs.is_empty() or next<plans.size(): await tree.process_frame
	_warming_menu_pages = false

## Each worker owns its input/result and never touches the pack, scene tree,
## verified-file memo, shared cache or rendering server.
static func _decode_menu_page(work: Dictionary, cook: bool=true) -> void:
	var file := FileAccess.open(work.path,FileAccess.READ)
	if file==null or file.get_length()!=work.bytes: return
	var raw: PackedByteArray = file.get_buffer(work.bytes)
	file.close()
	if raw.size()!=work.bytes: return
	# Bound native PNG allocations before invoking the decoder. IHDR is big-endian.
	for offset: int in [16,20]:
		var edge: int = (int(raw[offset])<<24)|(int(raw[offset+1])<<16)|(int(raw[offset+2])<<8)|int(raw[offset+3])
		if edge<=0 or edge>MENU_WARM_MAX_EDGE: return
	if _sha256(raw)!=work.sha: return
	var image: Image = _decode_rgba_png(raw)
	work["image"] = image
	# Already off the main thread and verified: cook it here for later sessions.
	if cook and image!=null and PAGE_COOK.enabled:
		PAGE_COOK.cook_now(image.get_data(),image.get_width(),image.get_height(),bool(image.get_meta("cocos_png_pma",false)),work.sha,[work.bytes,work.modified])

func _release_decoded_pages() -> void:
	var keys: Array=_page_leases.values()
	_page_leases.clear()
	_pages.clear()
	if not keys.is_empty():PAGE_CACHE.release(_lease_owner,keys)

func _schedule_decoded_page_release() -> void:
	if _page_release_scheduled: return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null: return
	_page_release_scheduled = true
	tree.create_timer(PAGE_LEASE_BATCH_SECONDS, true, false, true).timeout.connect(_on_page_lease_timeout)

func _on_page_lease_timeout() -> void:
	_page_release_scheduled = false
	_release_decoded_pages()

## Decoded RGBA payload reserve only, not a cap on externally held textures,
## FontFile allocations, GPU memory or RSS. Does not change any source pixels.
func configure_texture_cache(budget_bytes: int, max_entries: int=TEXTURE_CACHE.DEFAULT_MAX_ENTRIES) -> void:
	_texture_cache.configure(budget_bytes,max_entries)

func cache_stats() -> Dictionary:
	var result: Dictionary=PAGE_CACHE.stats()
	var textures: Dictionary=_texture_cache.metrics()
	result["instance_pages"]=_pages.size()
	result["instance_page_leases"]=_page_leases.size()
	result["instance_textures"]=textures.resident_entries
	result["instance_texture_cache"]=textures
	result["instance_fonts"]=_fonts.size()
	result["instance_bitmap_font_metadata"]=_bitmap_fonts.size()
	return result

func open(pack_root: String, expected_sha256: String) -> Dictionary:
	var manifest_path: String=pack_root.path_join("original_ui.json")
	if not FileAccess.file_exists(manifest_path): return _fail("manifest_missing")
	var file:=FileAccess.open(manifest_path,FileAccess.READ)
	if file==null or file.get_length()>MANIFEST_MAX_BYTES: return _fail("manifest_size_or_access")
	if expected_sha256.length()!=64: return _fail("manifest_hash_mismatch")
	var bake_name: String=bake_name_for(expected_sha256)
	var bake_key: String=bake_key_for(expected_sha256) if bake_enabled else ""
	if not bake_key.is_empty() and BAKE.present(bake_name,bake_key):
		# Authenticate every manifest byte without retaining a second large
		# buffer while the already-verified bake and member hashes are read.
		if not STAMPED.matches(manifest_path,expected_sha256): return _fail("manifest_hash_mismatch")
		var baked: RefCounted=BAKE.open_records(bake_name,bake_key)
		if baked!=null:
			var slim: Variant=baked.read("meta")
			if slim is Dictionary and slim.get("schema")=="twilight-original-ui-v1" and slim.get("scenes") is Dictionary and slim.get("files") is Dictionary and _files_intact(pack_root,slim.files).is_empty():
				_adopt(slim,pack_root,expected_sha256)
				_records=baked
				STAMPED.flush()
				return {"ok":true,"scene_count":manifest.scenes.size(),"rendered":false}
	# A stale/damaged bake still falls back to the exact pinned original bytes.
	# Hash this buffer independently of the earlier streaming check.
	var raw: PackedByteArray=file.get_buffer(file.get_length())
	if _sha256(raw)!=expected_sha256: return _fail("manifest_hash_mismatch")
	var value: Variant=JSON.parse_string(raw.get_string_from_utf8())
	raw=PackedByteArray()
	var problem: String=MANIFEST.verify(value,pack_root)
	if not problem.is_empty(): return _fail(problem)
	# The bake stores the pack's own content only; code-declared texture nodes
	# are merged by _adopt() after every load (fresh or baked).
	if not bake_key.is_empty():
		var writer: RefCounted=BAKE.record_writer(bake_name,bake_key)
		if writer!=null:
			var slim: Dictionary=MANIFEST.write_records(writer,value)
			if BAKE.finish_records(writer):
				var records: RefCounted=BAKE.open_records(bake_name,bake_key)
				if records!=null:
					_adopt(slim,pack_root,expected_sha256)
					_records=records
					return {"ok":true,"scene_count":manifest.scenes.size(),"rendered":false}
	_adopt(value,pack_root,expected_sha256)
	_records=null
	return {"ok":true,"scene_count":manifest.scenes.size(),"rendered":false}

static func _loading_manifest_problem(pack_root: String, expected_sha256: String) -> String:
	var manifest_path := pack_root.path_join("original_ui.json")
	var manifest_size := FileAccess.get_size(manifest_path)
	if manifest_size <= 0 or manifest_size > MANIFEST_MAX_BYTES:
		return "manifest_size_or_access"
	if expected_sha256.length() != 64 or not STAMPED.matches(manifest_path, expected_sha256):
		return "manifest_hash_mismatch"
	return ""

## Hand off only verified loading metadata. Textures and leases stay here.
func copy_loading_fx_scope() -> RefCounted:
	if not _scoped_loading_fx: return null
	var copy: RefCounted = get_script().new()
	copy._adopt(manifest.duplicate(true), root, manifest_sha256)
	copy._scoped_loading_fx = true
	return copy

## The full HUD reader still authenticates its complete pack independently.
func can_reuse_loading_fx(pack_root: String, expected_sha256: String) -> bool:
	return _scoped_loading_fx and root == pack_root and manifest_sha256 == expected_sha256 \
		and _loading_manifest_problem(pack_root, expected_sha256).is_empty() \
		and _files_intact(pack_root, manifest.files).is_empty()

## The loading indicator uses one authored CSB, one atlas and one font.
## Keep its view confined to those verified originals. The HUD still opens
## the complete pack and checks all of its original files before binding.
## allow_full_bake=false (the boot loading screen): when neither the current
## nor an earlier stored scope verifies, refuse ("original_ui_loading_scope_missing")
## instead of opening the ~108 MB full bake; the world HUD or the prebaked
## seed writes the scope.
func open_loading_fx(pack_root: String, expected_sha256: String, allow_full_bake: bool = true) -> Dictionary:
	var manifest_problem := _loading_manifest_problem(pack_root, expected_sha256)
	if not manifest_problem.is_empty(): return _fail(manifest_problem)
	var bake_key := bake_key_for(expected_sha256) if bake_enabled else ""
	if bake_key.is_empty(): return _fail("original_ui_pack_not_baked")
	# The loading screens consume only these scenes. Authenticate the same
	# source manifest and member closure without scanning the full HUD bake.
	var scope_name := LOADING_SCOPE.name_for(expected_sha256)
	var scope_key := loading_scope_key(expected_sha256)
	var records := BAKE.open_records(scope_name, scope_key) if not scope_key.is_empty() else null
	var scope: Dictionary = _loading_scope(pack_root, records) if records != null else {}
	# Phone 523.1433 (2026-12-08): after a change of this file the key above
	# misses and the rebuild below opened and verified the full 108 MB HUD
	# bake at the loading screen; the phone died there on every start. The
	# scope stored by an earlier build is opened under its own key instead:
	# _loading_scope re-verifies its schema, every source file SHA-256 and
	# the scene source SHA, so only a scope that still matches this pack is
	# used, and it is re-stored under the current key (no full bake read).
	if not scope.get("complete", false) and not scope_key.is_empty():
		# (current523_bake_cache.gd is a sealed startup-model input: read its
		# stored metadata from here rather than changing it.)
		var stored_meta: Variant = BAKE._meta_value(scope_name)
		var stored_key: String = str(stored_meta.get("key", "")) if stored_meta is Dictionary and stored_meta.get("schema") == BAKE.SCHEMA else ""
		if not stored_key.is_empty() and stored_key != scope_key:
			var stored := BAKE.open_records(scope_name, stored_key)
			var reused: Dictionary = _loading_scope(pack_root, stored) if stored != null else {}
			if reused.get("complete", false):
				scope = reused
				_store_loading_scope(scope_name, scope_key, scope)
	if not scope.get("complete", false) and not allow_full_bake:
		return _fail("original_ui_loading_scope_missing")
	if not scope.get("complete", false):
		records = BAKE.open_records(bake_name_for(expected_sha256), bake_key)
		if records == null: return _fail("original_ui_pack_not_baked")
		scope = _loading_scope(pack_root, records)
		if scope.has("error"): return _fail(scope.error)
		# Do not cache an incomplete optional scope. A repaired installation
		# must be able to expose its world loading layout at the next open.
		if scope.complete and not scope_key.is_empty(): _store_loading_scope(scope_name, scope_key, scope)
	scope.erase("complete")
	_adopt(scope, pack_root, expected_sha256)
	_records = null
	_scoped_loading_fx = true
	return {"ok": true, "scene_count": scope.scenes.size(), "rendered": false}

## Key of the scoped loading records: the full bake's key (manifest pin and
## source_pack_manifest.gd) and the declared inputs of the scope producer
## (source_loading_scope_producer.gd), by the bake producer key rule. This
## file's own bytes are not part of it. "" when the bake is off.
static func loading_scope_key(manifest_sha: String) -> String:
	var bake_key := bake_key_for(manifest_sha) if bake_enabled else ""
	if bake_key.is_empty(): return ""
	return BAKE.producer_key(LOADING_SCOPE.name_for(manifest_sha), LOADING_SCOPE.PRODUCER, LOADING_SCOPE.SCHEMA, bake_key)

static func _store_loading_scope(scope_name: String, scope_key: String, scope: Dictionary) -> bool:
	var stored: Dictionary = LOADING_SCOPE.records(scope)
	return bool(BAKE.write_records(scope_name, scope_key, stored.ids, stored.values))

static func _loading_scope(pack_root: String, baked: RefCounted) -> Dictionary:
	return LOADING_SCOPE.produce(pack_root, baked, _files_intact)

static func bake_name_for(manifest_sha: String) -> String:
	return "original_ui_pack_"+manifest_sha.left(16)

static func bake_key_for(manifest_sha: String) -> String:
	return BAKE.key([MANIFEST.FORMAT,manifest_sha,BAKE.code_key(["res://scripts/ui/original_ui/source_pack_manifest.gd"])])

## True when this device already holds the scene trees for this pin.
static func baked(manifest_sha: String) -> bool:
	return BAKE.present(bake_name_for(manifest_sha),bake_key_for(manifest_sha))

## Original nodes whose texture the game supplies at run time (item, skill
## and NPC portrait pictures from the 523 image pack). Installed packs built
## before these windows were connected declare only the map area image, so
## the inventory, character equipment, quickslot and NPC portrait slots were
## refused ("source_asset_slot_declaration_required"). Declared here by the
## code that binds them; the pack's own declarations are kept.
const CODE_EXTERNAL_TEXTURE_NODES := {
	# Schedule report Sp_Item is a sample blessing icon, not the payment.
	"UI/Schedule/Schedule_List_Popup_Report.csb":[1904],
	"UI/CommonUi/Common_Slot.csb":[15012],
	"UI/MainFloating/Slot_Skill.csb":[18488],
	"UI/NpcDialogue/NpcDialogue_All.csb":[4912],
	"UI/Map/Map_Tab_Area.csb":[44440],
	# The product picture, and Btn_Buy/Icon: its authored gold coin is a sample
	# of the payment currency's own picture (source_main_shop_window).
	"UI/Shop/Shop_List_Slot.csb":[10376,11964],
	# Original weapon icons (source_main_mastery_window): MasteryWeaponType.AssetID.
	"UI/Mastery/Mastery_List_Weapon.csb":[3640],
	# The authored gold coin beside each cost is a sample of Currency.AssetID.
	"UI/Mastery/Mastery_All.csb":[15764,13980,11236,4112,1116],
	# 작위: SubTitle.BadgeIconID, MainTitle.SymbolID and the donated currency.
	"UI/Title/Title_List_Badge.csb":[680],
	"UI/Title/Title_List_Symbol.csb":[228,984,1712,2060],
	"UI/Title/Title_List_Upgrade_Donation.csb":[252],
	# Original card pictures (source_main_change_window): CardSample sprites.
	"UI/Change/Change_DetailView.csb":[38328],
	# 용병 파견 buff icons and the pictures of the currencies they cost.
	"UI/Change/Change_Popup_Dispatch_Set.csb":[31344,30600,26580,25836,21904,21160],
	"UI/Change/Change_List_Explore_Buff.csb":[1436],
	"UI/Change/Change_Card_A_Common.csb":[2256],
	"UI/Change/Change_Card_A_Rare.csb":[2260],
	"UI/Change/Change_Card_A_Unique.csb":[2304],
	"UI/Change/Change_Card_A_Epic.csb":[2304],
	"UI/Change/Change_Card_A_Legend.csb":[2304],
	"UI/Change/Change_Card_A_Myth.csb":[2300],
	"UI/Change/Change_Card_A_Sole.csb":[2332],
	# Original 혈맹 문장 pictures (source_main_emblem_window): Icn_Mark_Dummy.
	"UI/Clan/Clan_Mark_FlagSlot.csb":[6308],
	"UI/Clan/Clan_Popup_Symbol.csb":[1208],
	# Original 오림의 흔적 buff icons (source_main_dungeon_window): BuffClass OnIconID.
	# and the picture of the price's currency (Sp_Icon_TokenOfOrim is a sample).
	"UI/Mission/Mission_Dungeon_TracesOrim_SlotBtn.csb":[4196,3380],
	# The 오림의 흔적 chapter backgrounds and the chosen hero's picture.
	"UI/Mission/Mission_Dungeon_PanelOrim.csb":[2008,1564],
	"UI/Mission/Mission_Dungeon_TracesOrim.csb":[22996],
	# Original attendance reward pictures (source_main_attendance_window):
	# the slots' Sp_IconSample (a serialized sample, never the reward's art).
	"UI/Attendance/Attendance_Slot.csb":[2972],
	"UI/Attendance/Attendance_SlotBig.csb":[2524],
	# Original pass tier reward pictures (source_main_pass_window).
	"UI/Pass/Pass_Slot_Common.csb":[5724],
	"UI/Pass/Pass_Slot_Premium.csb":[6728],
	# 수호성 (source_main_guardian_parts): the slots' skill icons (closed and
	# opened face), the found card's painting and icon, the 강화 card's.
	"UI/SkillTree/SkillTree_Icon_Skill.csb":[7060,3964],
	"UI/SkillTree/SkillTree_Card_Result.csb":[1764,1128],
	"UI/SkillTree/SkillTree_Card_Enchant_Result.csb":[1828,1184],
}

func _adopt(value: Dictionary, pack_root: String, expected_sha256: String) -> void:
	cancel_menu_warmup()
	var external: Dictionary=value.get("externally_bound_texture_nodes",{}).duplicate(true) if value.get("externally_bound_texture_nodes") is Dictionary else {}
	for member: String in CODE_EXTERNAL_TEXTURE_NODES:
		if not value.get("files",{}).has(member):continue
		var offsets: Array=external.get(member,[])
		for offset: int in CODE_EXTERNAL_TEXTURE_NODES[member]:
			if offset not in offsets:offsets.append(offset)
		external[member]=offsets
	if not external.is_empty():value["externally_bound_texture_nodes"]=external
	# Frame rows as numbers (FRAME_ROWS.row reads one); the bake keeps the original form.
	if value.get("atlases") is Dictionary:value["atlases"]=FRAME_ROWS.pack(value.atlases)
	manifest=value
	_scoped_loading_fx = false
	root=pack_root
	manifest_sha256=expected_sha256
	release_cache_leases()
	_pages.clear()
	_texture_cache.clear(true)
	_fonts.clear()
	_bitmap_fonts.clear()
	last_error=""

## "" when every original file of the pack is present with its declared size
## and SHA-256 (and bitmap fonts have their pages); else the failure code.
## Every original file is present with its pinned size and SHA-256. Same
## checks and failure codes as MANIFEST._files_intact (which the manifest
## verification of a fresh bake still uses); the SHA-256 of a file that
## already hashed correctly on this device is taken from its unchanged stamp
## (verified_stamps.gd) instead of re-reading all ~182 MB on every boot.
static func _files_intact(pack_root: String, files: Dictionary) -> String:
	var members := files.keys()
	var lanes := mini(4, OS.get_processor_count())
	var problem: String = ""
	if members.size() < 128 or lanes < 2:
		problem = _check_stamped_files(pack_root, files, members, 0, members.size())
	else:
		var results: Array[String] = []
		results.resize(lanes)
		var slice_size := ceili(float(members.size()) / lanes)
		var task := WorkerThreadPool.add_group_task(func(lane: int) -> void:
			var first := lane * slice_size
			results[lane] = _check_stamped_files(pack_root, files, members, first, mini(first + slice_size, members.size()))
		, lanes, lanes)
		WorkerThreadPool.wait_for_group_task_completion(task)
		for result: String in results:
			if not result.is_empty():
				problem = result
				break
	STAMPED.flush()
	return problem

static func _check_stamped_files(pack_root: String, files: Dictionary, members: Array, first: int, end: int) -> String:
	for index: int in range(first, end):
		var member: String = members[index]
		if not MANIFEST._safe_member(member): return "unsafe_source_path"
		var entry: Variant=files[member]
		if not entry is Dictionary or not entry.get("sha256") is String or not entry.get("bytes") is float and not entry.get("bytes") is int:
			return "invalid_source_entry"
		var path: String=pack_root.path_join("originals").path_join(member)
		if not FileAccess.file_exists(path): return "source_missing:"+member
		if FileAccess.get_size(path)!=int(entry.bytes) or not STAMPED.matches(path,str(entry.sha256)):
			return "source_hash_or_size:"+member
		if member.ends_with(".fnt") and not MANIFEST._font_pages_present(path,member,files):
			return "bitmap_font_page_dependencies:"+member
	return ""

static func _offsets(values: Variant) -> Array:
	return MANIFEST._offsets(values)

static func _font_pages_present(path: String, member: String, files: Dictionary) -> bool:
	return MANIFEST._font_pages_present(path, member, files)

func scene(member: String) -> Dictionary:
	if _records!=null:
		var tree: Variant=_records.read("s:"+member)
		return tree if tree is Dictionary else {}
	return manifest.get("scenes",{}).get(member,{}).duplicate(true)

## Read for an immediately following node-scope projection. get_var returns
## a fresh Variant graph; the in-memory manifest is borrowed and must never
## be pruned in place. Never feed the borrowed tree to a scene instance.
func scope_input(member: String) -> Dictionary:
	if _records!=null:
		var started: int=FRAME_HITCH.now()
		var record: Variant=_records.read("s:"+member)
		FRAME_HITCH.detail("ui.scene_record_read",started)
		return {"tree":record if record is Dictionary else {},"owned":true}
	return {"tree":manifest.get("scenes",{}).get(member,{}),"owned":false}

func layout_source(member: String) -> Dictionary:
	# Parent reference geometry is not an entry scene or gameplay use. Its
	# optional siblings are neither loaded nor marked dependency-complete.
	if _records!=null:
		var layout: Variant=_records.read("l:"+member)
		return layout if layout is Dictionary else {}
	return manifest.get("layout_sources",{}).get(member,{}).duplicate(true)

func nodes_named(member: String, source_name: String) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	var tree: Dictionary=scene(member)
	if not tree.is_empty(): _find(tree.get("nodeTree",{}),source_name,result)
	return result

func _find(node: Dictionary, source_name: String, result: Array[Dictionary]) -> void:
	var options: Dictionary=node.get("options",{}) if node.get("options") is Dictionary else {}
	var widget: Dictionary=options.get("widgetOptions",options.get("nodeOptions",options))
	if widget.get("name")==source_name: result.append(node)
	for child: Dictionary in node.get("children",[]): _find(child,source_name,result)

## Only a cache miss during a synchronous settings build needs the optional file.
func set_settings_frame_scope(active: bool) -> bool:
	var previous := _building_settings
	_building_settings = active
	return previous

func _load_settings_frames() -> void:
	_settings_frames_checked = true
	var selected_root := OS.get_environment("TWILIGHT_SOURCE_UI").simplify_path().trim_suffix("/")
	if root.simplify_path().trim_suffix("/") != selected_root or manifest_sha256 != OS.get_environment("TWILIGHT_SOURCE_UI_SHA256").to_lower():
		return
	var reader := SETTINGS_FRAMES.new()
	if reader.load_bundle(root, manifest_sha256, OS.get_environment("TWILIGHT_SOURCE_UI_SETTINGS_FRAMES_SHA256").to_lower()):
		_settings_frames = reader

func texture(reference: Dictionary, cocos_pixels: bool=false) -> Texture2D:
	if manifest.is_empty() or str(reference.get("path","")).is_empty(): return null
	var plist: String=str(reference.get("plistFile",""))
	# A shared cache hit may come from a complete pack. The loading view must
	# enforce its file scope before asking either texture cache for a hit.
	if _scoped_loading_fx:
		if plist.is_empty() and not manifest.files.has(_member(str(reference.path))): return null
		if not plist.is_empty() and not manifest.atlases.has(_member(plist)): return null
	var key: String=plist+":"+str(reference.path)+":"+str(cocos_pixels)
	var cached: Texture2D=_texture_cache.lookup(key)
	if cached!=null:return cached
	var shared_key: String=""
	# Same early rejection as the decode path below, before any shared lookup.
	if plist.is_empty() and int(reference.get("resourceType",0))!=0: return null
	if PAGE_CACHE.enabled:
		shared_key=PAGE_CACHE.frame_key(manifest_sha256,root,"page" if plist.is_empty() else "atlas",plist,str(reference.path),cocos_pixels)
		var shared: Texture2D=PAGE_CACHE.shared_frame(shared_key)
		if shared!=null:
			_texture_cache.remember(key,shared,shared.get_width()*shared.get_height()*4)
			return shared
	var original: Image
	var premultiplied: bool=false
	if plist.is_empty():
		if int(reference.get("resourceType",0))!=0: return null
		var member: String=_member(str(reference.path))
		var cook: Array=_frame_cook(member,{},true) if cocos_pixels else ["",""]
		original=_cooked_frame(cook)
		if original!=null:premultiplied=true
		else:original=_page(member)
		if original!=null and not premultiplied:
			premultiplied=bool(original.get_meta("cocos_png_pma",false))
			if cocos_pixels and premultiplied:
				original=cocos_premultiply(original)
				FRAME_COOK.submit(cook[0],original,true,cook[1])
	else:
		var atlas: Dictionary=manifest.atlases.get(_member(plist),{})
		var frame: Dictionary=FRAME_ROWS.row(atlas,str(reference.path))
		if frame.is_empty(): return null
		if cocos_pixels and _building_settings:
			if not _settings_frames_checked:
				_load_settings_frames()
			if _settings_frames != null:
				original = _settings_frames.frame_image(_member(plist), str(reference.path), atlas, frame, self)
				premultiplied = original != null
		var cook: Array=_frame_cook(str(atlas.get("page","")),frame,cocos_pixels) if original==null else ["",""]
		if original == null:
			original=_cooked_frame(cook)
			if original!=null:premultiplied=bool(original.get_meta("cocos_png_pma",false))
		if original == null:
			var page: Image=_page(str(atlas.get("page","")))
			if page==null: return null
			premultiplied=bool(page.get_meta("cocos_png_pma",false))
			var decoded: Dictionary=PIXELS.decode(page,frame,cocos_pixels and premultiplied)
			if not str(decoded.get("error","")).is_empty():
				last_error=str(decoded.error); return null
			original=decoded.image
			FRAME_COOK.submit(cook[0],original,premultiplied,cook[1])
	if original==null: return null
	return _keep_texture(key,shared_key,original,cocos_pixels and premultiplied)

func _keep_texture(key: String, shared_key: String, original: Image, premultiplied: bool) -> Texture2D:
	# Each new UI frame texture is its own GPU upload: its time and count go
	# to the phone record (menus open slowly on 523.691; upload cost unknown).
	var upload_started: int=FRAME_HITCH.now()
	var result:=ImageTexture.create_from_image(original)
	FRAME_HITCH.detail("ui.texture_new",upload_started)
	result.set_meta("cocos_premultiplied",premultiplied)
	_texture_cache.remember(key,result,original.get_data_size())
	if not shared_key.is_empty():PAGE_CACHE.register_frame(shared_key,result)
	return result

## Worker: the pictures texture(reference, true) cuts from `page`, one per
## cut_spec(), null where it would refuse.
static func cut_frames(page: Image, specs: Array) -> Array:
	var cuts: Array=[]
	var pma: bool=bool(page.get_meta("cocos_png_pma",false))
	for spec: Dictionary in specs:
		if spec.has("whole_page"):cuts.append(cocos_premultiply(page) if pma else page)
		else:cuts.append(PIXELS.decode(page,spec,pma).get("image"))
	return cuts

## The atlas frame of `reference` for cut_frames(); {} when there is none.
func cut_spec(reference: Dictionary) -> Dictionary:
	var plist: String=str(reference.get("plistFile",""))
	return {"whole_page":true} if plist.is_empty() else FRAME_ROWS.row(manifest.get("atlases",{}).get(_member(plist),{}),str(reference.get("path","")))

## Takes one cut_frames() picture as texture(reference, true) would have made it.
func adopt_cut(reference: Dictionary, original: Image, page_premultiplies: bool) -> Texture2D:
	var plist: String=str(reference.get("plistFile",""))
	var path: String=str(reference.path)
	var key: String=_cocos_key(reference)
	var cached: Texture2D=_texture_cache.lookup(key)
	if cached!=null:return cached
	if not plist.is_empty() or page_premultiplies:
		var page: String=_member(path) if plist.is_empty() else str(manifest.atlases[_member(plist)].get("page",""))
		var cook: Array=_frame_cook(page,{} if plist.is_empty() else cut_spec(reference),true)
		FRAME_COOK.submit(cook[0],original,page_premultiplies,cook[1])
	return _keep_texture(key,PAGE_CACHE.frame_key(manifest_sha256,root,"page" if plist.is_empty() else "atlas",plist,path,true) if PAGE_CACHE.enabled else "",original,page_premultiplies)

## [identity, original page path] of one cooked frame; ["", ""] without a pin.
func _frame_cook(member: String, frame: Dictionary, cocos_pixels: bool) -> Array:
	if not FRAME_COOK.enabled() or not _safe_member(member) or not manifest.files.has(member): return ["",""]
	return [FRAME_COOK.identity(str(manifest.files[member].sha256),frame,cocos_pixels),root.path_join("originals").path_join(member)]

func _cooked_frame(cook: Array) -> Image:
	if str(cook[0]).is_empty(): return null
	var started: int=FRAME_HITCH.now()
	var original: Image=FRAME_COOK.read(cook[0],cook[1])
	FRAME_HITCH.detail("ui.frame_cook_read",started)
	return original

## Whether texture(reference, true) can do without the frame's page.
func frame_is_cooked(reference: Dictionary) -> bool:
	var plist: String=str(reference.get("plistFile",""))
	if plist.is_empty(): return FRAME_COOK.has(_frame_cook(_member(str(reference.get("path",""))),{},true)[0])
	var atlas: Dictionary=manifest.get("atlases",{}).get(_member(plist),{})
	var frame: Dictionary=FRAME_ROWS.row(atlas,str(reference.get("path","")))
	return not frame.is_empty() and FRAME_COOK.has(_frame_cook(str(atlas.get("page","")),frame,true)[0])

func _page(member: String) -> Image:
	if _pages.has(member):
		# A page borrowed once can supply many later frames in the same
		# burst. Order the idle reserve by its actual latest decode use.
		if _page_leases.has(member): PAGE_CACHE.touch_page(_page_leases[member])
		return _pages[member]
	if not _safe_member(member) or not manifest.files.has(member): return null
	var cache_key: String=""
	if PAGE_CACHE.enabled:
		cache_key=PAGE_CACHE.page_key(manifest_sha256,root,member,str(manifest.files[member].sha256))
		var shared: Image=PAGE_CACHE.acquire_page(cache_key,_lease_owner)
		if shared!=null:
			_page_leases[member]=cache_key
			_pages[member]=shared
			_schedule_decoded_page_release()
			return shared
	var path: String=root.path_join("originals").path_join(member)
	var started: int=FRAME_HITCH.now()
	var original: Image=_read_verified_page(path, str(manifest.files[member].sha256), member)
	FRAME_HITCH.detail("ui.page_verified_decode",started)
	if original==null: return null
	original.set_meta(PIXELS.OPAQUE_CROPS, {})
	if not cache_key.is_empty():
		original=PAGE_CACHE.store_page(cache_key,_lease_owner,original)
		_page_leases[member]=cache_key
		_pages[member]=original
		_schedule_decoded_page_release()
	return original

## Verify and decode exactly the same bytes for ordinary PNGs. The first
## branch never falls back after a bad read or hash; doing so could render a
## different version of a file from the one just verified.
func _read_verified_page(path: String, expected_sha: String, member: String) -> Image:
	# A page cooked on this device from these pinned original bytes (its own
	# payload SHA-256 checked) skips the PNG hash and decode.
	var cooked: Image=PAGE_COOK.read(expected_sha,path)
	if cooked!=null:
		FRAME_HITCH.count("ui.page_cooked_hit")
		return cooked
	var original: Image=_read_original_page(path,expected_sha,member)
	if original!=null: PAGE_COOK.submit(original,expected_sha,path)
	return original

func _read_original_page(path: String, expected_sha: String, member: String) -> Image:
	var original: Image
	var pma: bool
	if member.get_extension().to_lower()=="png":
		var file:=FileAccess.open(path,FileAccess.READ)
		if file==null:
			last_error="source_hash_or_size:"+member; return null
		var length: int=file.get_length()
		if length<=BUFFERED_PNG_MAX_BYTES:
			var raw: PackedByteArray=file.get_buffer(length)
			file.close()
			if raw.size()!=length:
				last_error="source_hash_or_size:"+member; return null
			if not VERIFIED.known(path,expected_sha):
				if _sha256(raw)!=expected_sha:
					VERIFIED.forget(path)
					last_error="source_hash_or_size:"+member; return null
				VERIFIED.remember(path,expected_sha)
			return _decode_rgba_png(raw)
		file.close()
	if not FileAccess.file_exists(path):
		last_error="source_hash_or_size:"+member; return null
	if not VERIFIED.known(path,expected_sha):
		if FileAccess.get_sha256(path)!=expected_sha:
			VERIFIED.forget(path)
			last_error="source_hash_or_size:"+member; return null
		VERIFIED.remember(path,expected_sha)
	original=Image.load_from_file(path)
	if original==null or original.is_empty(): return null
	original.convert(Image.FORMAT_RGBA8)
	original.set_meta("cocos_png_pma",_png_premultiplies(path))
	return original

static func _decode_rgba_png(raw: PackedByteArray) -> Image:
	var decoded := Image.new()
	if decoded.load_png_from_buffer(raw)!=OK or decoded.is_empty(): return null
	decoded.convert(Image.FORMAT_RGBA8)
	decoded.set_meta("cocos_png_pma",_png_bytes_premultiplies(raw))
	return decoded

static func _png_bytes_premultiplies(raw: PackedByteArray) -> bool:
	if raw.size()<33 or raw.decode_u64(0)!=0x0a1a0a0d474e5089: return false
	var color_type: int=raw[25]
	if color_type==6: return true
	if color_type not in [2,3]: return false
	var at: int=8
	while at+12<=raw.size():
		var length: int=(int(raw[at])<<24)|(int(raw[at+1])<<16)|(int(raw[at+2])<<8)|int(raw[at+3])
		var kind: int=raw.decode_u32(at+4)
		if kind==0x534e5274: return true # tRNS
		if kind in [0x54414449,0x444e4549]: return false # IDAT, IEND
		if length>raw.size()-at-12: return false
		at+=length+12
	return false

## Cocos (channel*(alpha+1))>>8 for every frame/page this pack decodes. The
## two-lane form (cocos_premultiply_pixels.gd) gives the same bytes
## (tests/original_ui_premultiply_exact_test.gd keeps the scalar equation as
## reference) with fewer GDScript operations per pixel: 136 ms -> 84 ms for a
## 1024x1024 page on desktop; 지배석/문양 spent 2.4 s / 0.9 s here (Twm diag
## 2026-11-19).
static func cocos_premultiply(original: Image) -> Image:
	return PMA_PIXELS.convert(original)

static func _png_premultiplies(path: String) -> bool:
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()<33:return false
	var head: PackedByteArray=file.get_buffer(26)
	if head.slice(0,8)!=PackedByteArray([137,80,78,71,13,10,26,10]):return false
	var color_type: int=head[25]
	if color_type==6:return true
	if color_type not in [2,3]:return false
	# Cocos expands palette/RGB tRNS to RGBA before premultiplication.
	file.big_endian=true
	file.seek(8)
	while file.get_position()+12<=file.get_length():
		var length: int=file.get_32()
		var kind: String=file.get_buffer(4).get_string_from_ascii()
		if kind=="tRNS":return true
		if kind in ["IDAT","IEND"]:return false
		if length>file.get_length()-file.get_position()-4:return false
		file.seek(file.get_position()+length+4)
	return false

static func _member(path: String) -> String:
	return path if path.begins_with("UI/") else "UI/"+path

static func _safe_member(path: String) -> bool:
	return MANIFEST._safe_member(path)

static func _sha256(raw: PackedByteArray) -> String:
	var context:=HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(raw)
	return context.finish().hex_encode()

func _fail(reason: String) -> Dictionary:
	last_error=reason
	return {"ok":false,"error":reason}

func font(reference: Dictionary) -> FontFile:
	if int(reference.get("resourceType",0))!=0 or not str(reference.get("plistFile","")).is_empty(): return null
	var member: String=_member(str(reference.get("path","")))
	if not _safe_member(member) or not manifest.get("files",{}).has(member): return null
	if _fonts.has(member): return _fonts[member]
	var path: String=root.path_join("originals").path_join(member)
	if FileAccess.get_sha256(path)!=manifest.files[member].sha256:
		last_error="source_font_hash:"+member; return null
	var original:=FontFile.new()
	original.data=FileAccess.get_file_as_bytes(path)
	original.allow_system_fallback=false
	if original.get_supported_chars().is_empty():
		last_error="source_font_invalid:"+member; return null
	_fonts[member]=original
	return original

func bitmap_font(reference: Dictionary) -> Dictionary:
	var started: int=FRAME_HITCH.now()
	var result: Dictionary=_bitmap_font(reference)
	FRAME_HITCH.detail("ui.bitmap_font",started)
	return result

func _bitmap_font(reference: Dictionary) -> Dictionary:
	if int(reference.get("resourceType",0))!=0 or not str(reference.get("plistFile","")).is_empty():return {"ok":false,"error":"source_bitmap_resource_type"}
	var member: String=_member(str(reference.get("path","")))
	if not _safe_member(member) or not member.ends_with(".fnt") or not manifest.get("files",{}).has(member):return {"ok":false,"error":"source_bitmap_descriptor_missing"}
	var data: Dictionary
	if _bitmap_fonts.has(member):data=_bitmap_fonts[member]
	else:
		var path: String=root.path_join("originals").path_join(member)
		if FileAccess.get_sha256(path)!=manifest.files[member].sha256:return {"ok":false,"error":"source_bitmap_descriptor_hash"}
		var parsed: Dictionary=preload("res://scripts/ui/original_ui/source_bitmap_font_data.gd").parse(FileAccess.get_file_as_bytes(path))
		if not parsed.get("ok",false):return parsed
		data=parsed.font_data
	var pages: Dictionary={}
	for page_id: int in data.pages:
		var page_member: String=member.get_base_dir().path_join(str(data.pages[page_id].file))
		if not _safe_member(page_member) or not manifest.files.has(page_member):return {"ok":false,"error":"source_bitmap_page_missing"}
		var original: Texture2D=texture({"path":page_member,"resourceType":0},true)
		if original==null:return {"ok":false,"error":"source_bitmap_page_unavailable"}
		if original.get_width()!=int(data.common.scaleW) or original.get_height()!=int(data.common.scaleH):return {"ok":false,"error":"source_bitmap_page_dimensions"}
		pages[page_id]=original
	# Newly parsed dictionaries have no external owner. Commit them only after
	# every page passed validation. A hit is read-only until the one detached
	# caller snapshot below; do not recopy/reinstall unchanged glyph metadata.
	if not _bitmap_fonts.has(member):
		data["member"]=member
		_bitmap_fonts[member]=data
	# The metadata cache never owns textures. Only the caller snapshot gets
	# page owners; public configure still takes its own independent snapshot.
	var supplied: Dictionary=data.duplicate(true)
	supplied["page_textures"]=pages
	return {"ok":true,"font_data":supplied}

func particle(reference: Dictionary) -> Dictionary:
	if int(reference.get("resourceType",0))!=0 or not str(reference.get("plistFile","")).is_empty():return {"ok":false,"error":"particle_resource_type"}
	var member: String=_member(str(reference.get("path","")))
	if not _safe_member(member) or not manifest.get("files",{}).has(member):return {"ok":false,"error":"particle_source_missing"}
	var path: String=root.path_join("originals").path_join(member)
	if FileAccess.get_sha256(path)!=manifest.files[member].sha256:return {"ok":false,"error":"particle_source_hash"}
	var decoded: Dictionary=preload("res://scripts/ui/original_ui/source_particle_data.gd").parse(FileAccess.get_file_as_bytes(path))
	if not decoded.ok:return decoded
	var texture_member: String=member.get_base_dir().path_join(str(decoded.values.get("textureFileName","")))
	var original: Texture2D
	if _safe_member(texture_member) and manifest.files.has(texture_member):
		original=texture({"path":texture_member},true)
	if original==null and not str(decoded.values.get("textureImageData","")).is_empty():
		original=_embedded_particle_texture(member,str(decoded.values.textureImageData))
		texture_member=member+"#textureImageData"
	if original==null:return {"ok":false,"error":"particle_texture_missing_or_unsupported:"+texture_member}
	return {"ok":true,"values":decoded.values,"texture":original,"member":member,"texture_member":texture_member}

func _embedded_particle_texture(member: String, encoded: String) -> Texture2D:
	var key: String="embedded_particle:"+member
	var cached: Texture2D=_texture_cache.lookup(key)
	if cached!=null:return cached
	var shared_key: String=""
	if PAGE_CACHE.enabled:
		shared_key=PAGE_CACHE.frame_key(manifest_sha256,root,"embedded_particle","",member,true)
		var shared: Texture2D=PAGE_CACHE.shared_frame(shared_key)
		if shared!=null:
			_texture_cache.remember(key,shared,shared.get_width()*shared.get_height()*4)
			return shared
	var compressed: PackedByteArray=Marshalls.base64_to_raw(encoded)
	if compressed.size()<2:return null
	var mode: int=FileAccess.COMPRESSION_GZIP if compressed[0]==31 and compressed[1]==139 else FileAccess.COMPRESSION_DEFLATE
	var png: PackedByteArray=compressed.decompress_dynamic(32*1024*1024,mode)
	# The supplied embedded original is RGBA8 PNG. Other formats stay explicit
	# until their original Cocos decode semantics have been verified.
	if png.size()<33 or png.slice(0,8)!=PackedByteArray([137,80,78,71,13,10,26,10]) or png[24]!=8 or png[25]!=6:return null
	var width: int=(int(png[16])<<24)|(int(png[17])<<16)|(int(png[18])<<8)|int(png[19])
	var height: int=(int(png[20])<<24)|(int(png[21])<<16)|(int(png[22])<<8)|int(png[23])
	if width<=0 or height<=0 or width>8192 or height>8192 or width*height>16*1024*1024:return null
	var original:=Image.new()
	if original.load_png_from_buffer(png)!=OK:return null
	original.convert(Image.FORMAT_RGBA8)
	var result:=ImageTexture.create_from_image(cocos_premultiply(original))
	result.set_meta("cocos_premultiplied",true)
	result.set_meta("original_embedded_png_sha256",_sha256(png))
	_texture_cache.remember(key,result,original.get_data_size())
	if not shared_key.is_empty():PAGE_CACHE.register_frame(shared_key,result)
	return result


func declared_system_font(family: String) -> FontFile:
	# Cocos uses the serialized fontName when no fontResource was declared.
	# Resolve only that exact installed family; never choose a replacement.
	if family.is_empty() or not OS.get_system_fonts().has(family):
		last_error="declared_system_font_unavailable:"+family
		return null
	var key: String="declared_system_font:"+family
	if _fonts.has(key):return _fonts[key]
	var path: String=OS.get_system_font_path(family)
	if path.is_empty() or not FileAccess.file_exists(path):
		last_error="declared_system_font_unavailable:"+family
		return null
	var original:=FontFile.new()
	original.data=FileAccess.get_file_as_bytes(path)
	original.allow_system_fallback=false
	if original.get_font_name()!=family or original.get_supported_chars().is_empty():
		last_error="declared_system_font_identity_mismatch:"+family
		return null
	original.set_meta("source_font_kind","declared_host_system_font")
	original.set_meta("original_declared_system_font",family)
	_fonts[key]=original
	return original
