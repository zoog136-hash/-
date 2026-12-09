extends RefCounted
## First-run verification of the installed 523 pack's big lists (images,
## original UI, map members, tiles, actor bank), done by the loading screen before the
## game scene loads.
##
## Each loader verifies its pinned manifest once and keeps the result in a
## device bake (current523_bake_cache.gd); that first verification needs a few
## hundred MB of temporary memory. Left to the game, it happened whenever a
## screen first asked, on top of everything already loaded (the UI pack at
## about 1.4 GB in use). Here it runs on a nearly empty heap and the freed
## memory is reused by the game afterwards. Maps/tiles retain only the opened
## compact metadata reader for one verified handoff to the game, so startup
## does not reopen the freshly baked index. The actor bank also hands over
## its opened shared reader, including on starts with an existing disk bake.
const IMAGE_PACK = preload("res://scripts/resources/source523_image_pack.gd")
const UI_PACK = preload("res://scripts/ui/original_ui/source_pack.gd")
const SOURCE_PACK = preload("res://scripts/maps/current523_source_pack.gd")
const TILE_PACK = preload("res://scripts/maps/current523_tile_pack.gd")
const OPTIONS = preload("res://scripts/maps/current523_aden_play_options.gd")
const BOOT_LOG = preload("res://scripts/boot/boot_progress_log.gd")
const HANDOFF = preload("res://scripts/boot/source523_prebake_handoff.gd")
const SOURCE_BANK = preload("res://scripts/resources/current523_source_bank.gd")
const BANK_INDEX = SOURCE_BANK.BANK.BANK_INDEX

## [{"id", "label"}] for the selected packs that are not baked yet.
## `log` (boot_progress_log.gd, optional): one flushed line per check, so a
## start that dies here names the check (phone 523.1447).
static func pending(log: Variant = null) -> Array[Dictionary]:
	var steps: Array[Dictionary] = []
	if log != null: log.mark("loading_pending_check", {"check": "sp2_manifest"})
	var selected: Dictionary = SOURCE_BANK.options()
	if selected.ok:
		var root: String = selected.options.manifest_path
		var sha: String = selected.options.manifest_sha256
		if FileAccess.file_exists(root) and not BANK_INDEX.ready(root, sha, SOURCE_BANK.BANK.MAX_MANIFEST_JSON):
			steps.append({"id":"sp2_manifest","label":"원본 스프라이트 목록","root":root,"sha":sha})
	if log != null: log.mark("loading_pending_check", {"check": "images"})
	var images: Dictionary = _pin("TWILIGHT_SOURCE523_IMAGES")
	if not images.is_empty() and not IMAGE_PACK.baked(images.sha): steps.append({"id":"images","label":"그림 목록","root":images.root,"sha":images.sha})
	if log != null: log.mark("loading_pending_check", {"check": "ui"})
	var ui: Dictionary = _pin("TWILIGHT_SOURCE_UI")
	if not ui.is_empty() and not UI_PACK.baked(ui.sha): steps.append({"id":"ui","label":"원작 UI","root":ui.root,"sha":ui.sha})
	if log != null: log.mark("loading_pending_check", {"check": "maps"})
	var maps: Dictionary = OPTIONS.read() if FileAccess.file_exists(OPTIONS.PATH) else {}
	if _usable(maps.get("raw_root"), maps.get("source_manifest_sha256")) and not SOURCE_PACK.baked(str(maps.source_manifest_sha256)):
		steps.append({"id":"maps","label":"지도 목록","root":str(maps.raw_root),"sha":str(maps.source_manifest_sha256)})
	if log != null: log.mark("loading_pending_check", {"check": "tiles"})
	if _usable(maps.get("tile_root"), maps.get("tile_manifest_sha256")) and not TILE_PACK.baked(str(maps.tile_manifest_sha256)):
		steps.append({"id":"tiles","label":"타일 목록","root":str(maps.tile_root),"sha":str(maps.tile_manifest_sha256)})
	return steps

## True only for a complete declared metadata verification step. The worker
## accepts no callable or engine-resource operation from its caller.
static func valid_step(step: Dictionary) -> bool:
	return step.get("id") in ["sp2_manifest", "images", "ui", "maps", "tiles"] and _usable(step.get("root"), step.get("sha")) and str(step.sha).is_valid_hex_number(false)

## A worker may finish after the active pack has changed. Only the joined
## result for the current selection may populate the live SP2 reader.
static func publish_bank(result: Dictionary) -> bool:
	if not result.get("ok", false): return false
	var selected: Dictionary = SOURCE_BANK.options()
	return selected.ok and selected.options.manifest_path == result.root and selected.options.manifest_sha256 == result.sha and BANK_INDEX.publish(result)

## Compatibility entry point for existing synchronous callers.
static func run(step: Dictionary) -> bool:
	return bool(run_result(step).ok)

## Metadata only: no scene tree, image decoding, textures or renderer calls.
## The scripts above are preloaded on the main thread before a job starts.
## A verifier can succeed even if device-cache storage fails; report those
## separately so a failure cannot be mistaken for a completed persistent bake.
static func run_result(step: Dictionary) -> Dictionary:
	if not valid_step(step): return {"id":str(step.get("id", "")), "ok":false, "baked":false, "ms":0, "reason":"invalid_step"}
	var id: String = str(step.id)
	var started: int = BOOT_LOG.begin("prebake_" + id)
	if id == "sp2_manifest":
		var prepared: Dictionary = BANK_INDEX.prepare(str(step.root), str(step.sha), SOURCE_BANK.BANK.MAX_MANIFEST_JSON)
		prepared["id"] = id
		prepared["ms"] = Time.get_ticks_msec() - started
		BOOT_LOG.end("prebake_" + id, started, {"ok":prepared.ok, "baked":prepared.get("baked", false)})
		return prepared
	var ok: bool = false
	var reason: String = ""
	match id:
		"images":
			var opened: Dictionary = IMAGE_PACK.open(str(step.root), str(step.sha))
			ok = bool(opened.get("ok", false))
			reason = str(opened.get("error", ""))
		"ui":
			var opened: Dictionary = UI_PACK.new().open(str(step.root), str(step.sha))
			ok = bool(opened.get("ok", false))
			reason = str(opened.get("error", ""))
		"maps":
			var reader: RefCounted = SOURCE_PACK.new()
			ok = reader.load_catalog(str(step.root), str(step.sha))
			reason = reader.problem
			if ok: HANDOFF.put(id, str(step.root), str(step.sha), reader)
		"tiles":
			var reader: RefCounted = TILE_PACK.new()
			ok = reader.load_pack(str(step.root), str(step.sha))
			reason = reader.problem
			if ok: HANDOFF.put(id, str(step.root), str(step.sha), reader)
	var persisted: bool = false
	if ok:
		match id:
			"images": persisted = IMAGE_PACK.baked(str(step.sha))
			"ui": persisted = UI_PACK.baked(str(step.sha))
			"maps": persisted = SOURCE_PACK.baked(str(step.sha))
			"tiles": persisted = TILE_PACK.baked(str(step.sha))
	var result: Dictionary = {"id":id, "ok":ok, "baked":persisted, "ms":Time.get_ticks_msec() - started, "reason":reason if not ok else ("" if persisted else "cache_unavailable")}
	BOOT_LOG.end("prebake_" + id, started, {"ok":ok, "baked":persisted})
	return result

static func _pin(variable: String) -> Dictionary:
	var root: String = OS.get_environment(variable)
	var sha: String = OS.get_environment(variable + "_SHA256").to_lower()
	return {"root":root,"sha":sha} if _usable(root, sha) else {}

static func _usable(root: Variant, sha: Variant) -> bool:
	return root is String and not (root as String).is_empty() and sha is String and (sha as String).length() == 64
