extends Node
## An optional OTA sidecar for the existing r6 actor pack. The shipped code
## pins its exact archive and every allowed overlay.
const FORMAT = preload("res://scripts/resources/cooked_actor_format.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const PINS = preload("res://scripts/boot/cooked_actor_pins.gd")
const LOG = preload("res://scripts/boot/boot_progress_log.gd")
const RELEASE_URL := "https://github.com/zoog136-hash/Twm/releases/download/cooked-63fb1355-v2-r6-feedback/twilight523-combat-feedback-r6-1of1.zip"
## The same pinned Twm asset through GitHub's REST asset endpoint. Tried when
## the release page download fails: it redirects into the release-assets CDN
## namespace with a different load balancer than the release page.
const RELEASE_API_URL := "https://api.github.com/repos/zoog136-hash/Twm/releases/assets/838746248"
const RELEASE_ASSET_PREFIX := "https://release-assets.githubusercontent.com/github-production-release-asset/1457780358/"
## GitHub's release download redirects into either CDN namespace of Twm's
## repository (2026-12-07 the release page answered with objects.* while the
## code only accepted release-assets.*, so every phone download failed and the
## critical effects of the sidecar never reached the phone). The archive bytes
## are SHA-256 pinned below whichever host serves them.
const RELEASE_ASSET_PREFIXES: Array[String] = [RELEASE_ASSET_PREFIX,
	"https://objects.githubusercontent.com/github-production-release-asset-2e65be/1457780358/"]
const DOWNLOAD_BUDGET_MS := 20000
const ARCHIVE_SHA := "f75831a6f14d092e87a92ab7142f9f5b29b5693319744b3475f143af601787b0"
const ARCHIVE_BYTES := 2117027
const PACK_ID := "5607705242e90d7550345505ca21211a7e2fc1b498ce5478671fdb6978acef64"
const DIR := "cooked-feedback"
const PART_INDEX := "source523/source523_part.json"
const PREFIX := "source523/cooked/v2/actors/"
const FILES := {
	"overlay_8132.twca": [14438, "792442e64bd3b47fd7eb2ca15bebc343786e0f37b0ae78d88c86d28351453e1a"],
	"overlay_10770.twca": [1952, "20b56f0e0e84249b9924cd7062106120d144afea30308ba671e24be3ac01a352"],
	"overlay_13409.twca": [116244, "741b56be93601e697725944c39288c88d934f32df29b828bb8eeb04304354f2c"],
	"overlay_13410.twca": [127571, "09127ad2c78ff25ce7356189433f21c2be4cd7f7fd2886e7288a370a187a943e"],
	"overlay_13411.twca": [95144, "a9fd64b662e07e165408fe8d34e57e895ebf810ab7d1aa028445cbcbbd982917"],
	"overlay_16019.twca": [112225, "6a1711cd78d31cc48dfd6bd5f1ce7862d553fb3ca9c35d08d440feca8b5ecaa5"],
	"overlay_16023.twca": [56599, "883eeb8dc4848d33dec5e2de8dcdebdc4357c4dfbe6e1d13617ca95021210703"],
	"overlay_16404.twca": [239193, "4b2666dca985e89ab2e81929c4f3337e5057d0051b49edad42464d4c9a379253"],
	"overlay_21831.twca": [79276, "51c62386b9e25df22e8383feb2d27ae4d70e294ccb0beca2311c0f4d6f277493"],
	"overlay_24259.twca": [1271763, "334266aeb4330ddeefa9c38c6b962834c7950a85d35e22db7e639ff205decc90"],
}

signal finished(result: String)

var status: String = "idle"
var _actor_root: String = ""
var _folder: String = ""
var _incoming: String = ""
var _release_url: String = ""
var _download_deadline_ms: int = 0
var _followed_release_redirect: bool = false
## Remaining sources of this attempt and the one being downloaded.
var _sources: Array[String] = []
var _source_url: String = ""
var _request: HTTPRequest
var _worker: int = -1
var _result: Array = [""]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)

func begin(base: String, bank_sha: String, release_url: String = RELEASE_URL) -> bool:
	if status != "idle" or bank_sha != PINS.SOURCE_BANK_MANIFEST_SHA256: return false
	var installed: Dictionary = STORE.installed_state()
	if installed.get("cooked_id") != PINS.COOKED_ID or int(installed.get("parts",0)) != 2: return false
	var parts: Variant = installed.get("done")
	if not parts is Array or parts.size() != 2 or parts[0] != 1 or parts[1] != 2: return false
	_actor_root = ProjectSettings.globalize_path(base.path_join(PINS.COOKED_DIR).path_join(FORMAT.FORMAT_TAG))
	if STORE.root() != _actor_root: return false
	_folder = ProjectSettings.globalize_path(base.path_join(DIR).path_join(ARCHIVE_SHA))
	# The only configured remote address comes from release code. No runtime
	# feed, setting or downloaded descriptor can supply an alternate address.
	_release_url = release_url
	status = "checking"
	_worker = WorkerThreadPool.add_task(_check_existing.bind(_folder, _result),false,"TWILIGHT verify feedback sidecar")
	set_process(true)
	return true

func _process(_delta: float) -> void:
	if not WorkerThreadPool.is_task_completed(_worker): return
	WorkerThreadPool.wait_for_task_completion(_worker)
	_worker = -1
	set_process(false)
	var result: String = _result[0]
	if status == "checking" and result == "missing_or_changed":
		_request_archive()
		return
	if result in ["verified_existing", "installed"]:
		# The setting may have changed during I/O. Base actors always win, and
		# only the ten authenticated overlay names are offered by the sidecar.
		if STORE.root() != _actor_root: result = "skipped"
		else: STORE.admit_feedback_overlays(_actor_root,_folder,FILES.keys())
	_finish(result)

func _request_archive() -> void:
	if not _release_url.begins_with("https://"):
		_finish("no_authorized_release")
		return
	if DirAccess.make_dir_recursive_absolute(_folder.get_base_dir()) != OK:
		_finish("storage_unavailable")
		return
	_incoming = _folder + ".download"
	DirAccess.remove_absolute(_incoming)
	_sources = [_release_url]
	if _release_url == RELEASE_URL: _sources.append(RELEASE_API_URL)
	_request_next_source()

## Starts the next configured source with its own time budget, or reports the
## failure once every source has been tried.
func _request_next_source() -> bool:
	if _sources.is_empty(): return false
	_source_url = _sources.pop_front()
	_followed_release_redirect = false
	DirAccess.remove_absolute(_incoming)
	_download_deadline_ms = Time.get_ticks_msec() + DOWNLOAD_BUDGET_MS
	_request_url(_source_url)
	return true

func _request_url(url: String) -> void:
	var remaining_ms: int = _download_deadline_ms - Time.get_ticks_msec()
	if remaining_ms <= 0:
		_source_failed("download_failed")
		return
	_request = _new_request()
	_request.process_mode = Node.PROCESS_MODE_ALWAYS
	_request.use_threads = true
	_request.timeout = float(remaining_ms) / 1000.0
	_request.max_redirects = 0
	_request.body_size_limit = ARCHIVE_BYTES
	_request.download_file = _incoming
	add_child(_request)
	_request.request_completed.connect(_downloaded,CONNECT_ONE_SHOT)
	status = "downloading"
	# The REST asset endpoint answers with the file only for this Accept.
	var headers: PackedStringArray = PackedStringArray(["Accept: application/octet-stream"]) if url == RELEASE_API_URL else PackedStringArray()
	if _send(url,headers) != OK:
		_request.queue_free()
		_request = null
		_source_failed("request_failed")

## This source cannot deliver the archive: try the next one, if any.
func _source_failed(result: String) -> void:
	if not _request_next_source(): _finish(result)

func _new_request() -> HTTPRequest:
	return HTTPRequest.new()

## Tests substitute the transport (no network in CI).
func _send(url: String, headers: PackedStringArray) -> Error:
	return _request.request(url,headers)

static func _release_redirect(headers: PackedStringArray) -> String:
	var location: String = ""
	for header: String in headers:
		var separator: int = header.find(":")
		if separator < 0 or header.left(separator).to_lower() != "location": continue
		if not location.is_empty(): return ""
		location = header.substr(separator + 1).strip_edges()
	var prefix: String = ""
	for allowed: String in RELEASE_ASSET_PREFIXES:
		if location.begins_with(allowed): prefix = allowed
	if prefix.is_empty(): return ""
	# The URL is a temporary GitHub CDN capability. Use it only for the
	# download, never record it in the boot log or accept further redirects.
	var asset: String = location.trim_prefix(prefix).get_slice("?",0)
	if asset.is_empty() or asset in [".",".."] or asset.contains("/") or asset.contains("%") or location.contains("\\") or location.contains("#"): return ""
	for index: int in range(location.length()):
		var code: int = location.unicode_at(index)
		if code < 33 or code > 126: return ""
	return location

func _downloaded(result: int, code: int, headers: PackedStringArray, _body: PackedByteArray) -> void:
	_request.queue_free()
	_request = null
	if result == HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED and code in [302,307] and _source_url in [RELEASE_URL,RELEASE_API_URL] and not _followed_release_redirect:
		var location: String = _release_redirect(headers)
		if not location.is_empty():
			_followed_release_redirect = true
			_request_url(location)
			return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or FileAccess.get_size(_incoming) != ARCHIVE_BYTES:
		_source_failed("download_failed")
		return
	status = "installing"
	_worker = WorkerThreadPool.add_task(_install_archive.bind(_incoming,_folder,_result),false,"TWILIGHT install feedback sidecar")
	set_process(true)

func _finish(result: String) -> void:
	if is_instance_valid(_request):
		_request.cancel_request()
		_request.queue_free()
		_request = null
	if not _incoming.is_empty(): DirAccess.remove_absolute(_incoming)
	status = result
	LOG.mark("cooked_feedback", {"result":result})
	finished.emit(result)
	queue_free()

func _exit_tree() -> void:
	if is_instance_valid(_request): _request.cancel_request()
	if _worker >= 0: WorkerThreadPool.wait_for_task_completion(_worker)
	if not _incoming.is_empty(): DirAccess.remove_absolute(_incoming)

static func _check_existing(folder: String, output: Array) -> void:
	output[0] = "verified_existing" if _files_match(folder) else "missing_or_changed"

static func _files_match(folder: String) -> bool:
	for name: String in FILES:
		var path: String = folder.path_join(name)
		if not FileAccess.file_exists(path) or FileAccess.get_size(path) != FILES[name][0] or FileAccess.get_sha256(path) != FILES[name][1]: return false
	return true

static func _install_archive(path: String, folder: String, output: Array) -> void:
	if FileAccess.get_size(path) != ARCHIVE_BYTES or FileAccess.get_sha256(path) != ARCHIVE_SHA:
		output[0] = "archive_sha256"
		return
	var zip := ZIPReader.new()
	if zip.open(path) != OK:
		output[0] = "archive_zip"
		return
	var stage: String = folder + ".staging"
	var result: String = _extract(zip,stage)
	zip.close()
	if result.is_empty():
		if _files_match(folder): result = "verified_existing"
		elif _clear_generation(folder) and DirAccess.rename_absolute(stage,folder) == OK: result = "installed"
		else: result = "storage_unavailable"
	_clear_generation(stage)
	output[0] = result

static func _extract(zip: ZIPReader, stage: String) -> String:
	var names: PackedStringArray = zip.get_files()
	if names.size() != FILES.size()+1 or not PART_INDEX in names: return "archive_members"
	var part: Variant = JSON.parse_string(zip.read_file(PART_INDEX).get_string_from_utf8())
	if not part is Dictionary or part.get("schema") != "twilight-client523-resource-pack-part-v1" or part.get("pack_id") != PACK_ID \
			or part.get("format") != FORMAT.FORMAT or part.get("cooked") != true or part.get("part") != 1 or part.get("parts") != 1:
		return "archive_index"
	var members: Variant = part.get("members")
	if not members is Array or members.size() != FILES.size(): return "archive_members"
	var indexed: Dictionary = {}
	for row: Variant in members:
		if not row is Array or row.size()!=2 or not row[0] is String: return "archive_members"
		var name: String = row[0].get_file()
		if not FILES.has(name) or row[0] != (PREFIX + name).trim_prefix("source523/") \
				or row[1] != FILES[name][0] or indexed.has(name) or not (PREFIX + name) in names: return "archive_members"
		indexed[name] = true
	if not _clear_generation(stage) or DirAccess.make_dir_recursive_absolute(stage) != OK: return "storage_unavailable"
	for name: String in FILES:
		var bytes: PackedByteArray = zip.read_file(PREFIX + name)
		if bytes.size() != FILES[name][0]: return "member_size"
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(bytes)
		if digest.finish().hex_encode() != FILES[name][1]: return "member_sha256"
		var file := FileAccess.open(stage.path_join(name),FileAccess.WRITE)
		if file == null: return "storage_unavailable"
		file.store_buffer(bytes)
		file.flush()
		if file.get_error() != OK: return "storage_unavailable"
		file.close()
	return ""

## Never remove any other file, user pack, or old actor index.
static func _clear_generation(folder: String) -> bool:
	if not DirAccess.dir_exists_absolute(folder): return true
	for name: String in FILES:
		if FileAccess.file_exists(folder.path_join(name)) and DirAccess.remove_absolute(folder.path_join(name)) != OK: return false
	return DirAccess.remove_absolute(folder) == OK
