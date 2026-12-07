extends SceneTree

const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const PACK = preload("res://scripts/boot/source523_pack.gd")
const PINS = preload("res://scripts/boot/cooked_actor_pins.gd")
const FORMAT = preload("res://scripts/resources/cooked_actor_format.gd")
const DELIVERY = preload("res://scripts/boot/cooked_feedback_supplement.gd")
const COMPOSITOR = preload("res://scripts/animation/source_sp2_compositor.gd")
const BASE := "user://source523"
const BASE_STATE := BASE + "/cooked_actors.json"
var checks: int = 0
var failures: Array[String] = []

class TestDelivery extends "res://scripts/boot/cooked_feedback_supplement.gd":
	var cert: X509Certificate
	func _new_request() -> HTTPRequest:
		var request := HTTPRequest.new()
		if cert != null: request.set_tls_options(TLSOptions.client(cert))
		return request

func _initialize() -> void:
	_run.call_deferred()

func check(value: bool, label: String) -> bool:
	checks+=1
	if not value:
		failures.append(label)
		printerr("FAIL "+label)
	return value

func argument(prefix: String) -> String:
	for command: String in OS.get_cmdline_user_args():
		if command.begins_with(prefix): return command.trim_prefix(prefix)
	return ""

func _try_delivery(bank: String, url: String, cert: X509Certificate = null) -> String:
	var request := TestDelivery.new()
	request.cert = cert
	root.add_child(request)
	if not request.begin(BASE,bank,url):
		request.queue_free()
		await process_frame
		return "ineligible"
	var result: String = await request.finished
	await process_frame
	return result

func lookup(id: int) -> Dictionary:
	var keys: Dictionary = STORE.request_inputs("",PINS.SOURCE_BANK_MANIFEST_SHA256,id,{"idle":0},{"idle":false},"overlay",{})
	return STORE.lookup_inputs(keys)

func _run() -> void:
	if OS.get_environment("TWILIGHT_COOKED_FEEDBACK_TEST") != "1" or OS.get_environment("XDG_DATA_HOME").is_empty() or FileAccess.file_exists(BASE_STATE):
		printerr("Feedback sidecar test requires a fresh isolated profile")
		quit(2)
		return
	COMPOSITOR.screen_copy_available = false
	var bank: String = PINS.SOURCE_BANK_MANIFEST_SHA256
	check(await _try_delivery(bank,"") == "ineligible","no verified complete base is ineligible")
	check(DirAccess.make_dir_recursive_absolute(BASE.path_join(PINS.COOKED_DIR).path_join(FORMAT.FORMAT_TAG)) == OK,"isolated r6 path")
	for part: int in [1,2]: PACK.record_cooked_part(BASE,{"part":part,"parts":2})
	STORE.reset_for_tests()
	check(await _try_delivery("other bank","") == "ineligible","wrong source bank is ineligible")
	check(STORE.set_setting_enabled(false) == OK,"disable cooked packs in isolated settings")
	check(await _try_delivery(bank,"") == "ineligible","disabled cooked packs skip the sidecar")
	check(STORE.set_setting_enabled(true) == OK,"restore cooked setting")
	var before: String = FileAccess.get_sha256(BASE_STATE)
	check(await _try_delivery(bank,"") == "no_authorized_release","unconfigured release skips without blocking")
	check(lookup(13411).is_empty(),"missing r6 exclusive overlay is memoized before the sidecar arrives")
	check_redirects()
	var host: String = argument("--feedback-https=")
	if not host.is_empty():
		var ca := X509Certificate.new()
		if check(ca.load(argument("--feedback-ca=")) == OK,"load isolated trusted HTTPS certificate"):
			await _transport_cases(host,ca,bank)
	var published: bool = "--feedback-published" in OS.get_cmdline_user_args()
	if published:
		check(host.is_empty(),"public origin test begins before installing any local test archive")
		check(await _try_delivery(bank,DELIVERY.RELEASE_URL)=="installed","official release redirects to and installs only the pinned Twm bytes")
		check(not lookup(13411).is_empty(),"public download admits the exact sword critical effect")
		STORE.reset_for_tests()
		check(await _try_delivery(bank,"")=="verified_existing","publicly installed overlays are reused offline")
	# The REST asset endpoint fallback delivers the same pinned bytes. Opt-in:
	# unauthenticated REST calls share a 60/hour limit per address.
	if published and "--feedback-published-rest" in OS.get_cmdline_user_args():
		check(DELIVERY._clear_generation(ProjectSettings.globalize_path(BASE.path_join(DELIVERY.DIR).path_join(DELIVERY.ARCHIVE_SHA))),"remove the public install to fetch it again")
		STORE.reset_for_tests()
		check(await _try_delivery(bank,DELIVERY.RELEASE_API_URL)=="installed","REST asset endpoint redirects to and installs only the pinned Twm bytes")
		check(not lookup(16019).is_empty(),"REST fallback admits the shared original Critical")
	check(FileAccess.get_sha256(BASE_STATE) == before,"base r6 part receipt is byte-identical")
	print("COOKED_FEEDBACK_SUPPLEMENT_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"real_archive":published or not host.is_empty(),"public_origin":published}))
	quit(0 if failures.is_empty() else 1)

func check_redirects() -> void:
	var official: String = DELIVERY.RELEASE_ASSET_PREFIX + "asset-id?sv=2026-01-01&sig=test"
	check(DELIVERY._release_redirect(PackedStringArray(["lOcAtIoN: " + official])) == official,"single HTTPS redirect remains in Twm's CDN namespace")
	for rejected: String in [official.replace("https:","http:"),official.replace("1457780358","1"),
			official.replace("release-assets.githubusercontent.com","release-assets.githubusercontent.com.invalid"),
			"https://release-assets.githubusercontent.com@invalid/", "/relative", official + "#fragment", official + "\r\nInjected: header"]:
		check(DELIVERY._release_redirect(PackedStringArray(["Location: " + rejected])).is_empty(),"unsafe release redirect is refused")
	check(DELIVERY._release_redirect(PackedStringArray(["Location: " + official,"Location: " + official])).is_empty(),"duplicate redirect headers are rejected")
	# GitHub's release page also redirects into the objects.* namespace of the
	# same repository (observed 2026-12-07); refusing it failed every phone
	# download and left the critical effects of the sidecar uninstalled.
	var objects: String = "https://objects.githubusercontent.com/github-production-release-asset-2e65be/1457780358/06595f66-3b9d-43b0-87cf-9687d3649229?X-Amz-Expires=1800&X-Amz-Signature=test"
	check(DELIVERY._release_redirect(PackedStringArray(["Location: " + objects])) == objects,"the objects.* CDN redirect of Twm's own release asset is followed")
	for rejected: String in [objects.replace("1457780358","1"),objects.replace("objects.githubusercontent.com","objects.githubusercontent.com.invalid"),
			objects.replace("release-asset-2e65be","release-asset-0"),objects.replace("06595f66","a/b")]:
		check(DELIVERY._release_redirect(PackedStringArray(["Location: " + rejected])).is_empty(),"unsafe objects.* redirect is refused: " + rejected.left(90))

func _transport_cases(host: String, ca: X509Certificate, bank: String) -> void:
	var approved_dir: String = BASE.path_join(DELIVERY.DIR).path_join(DELIVERY.ARCHIVE_SHA)
	check(await _try_delivery(bank,host+"/missing",ca)=="download_failed","missing response skips cleanly")
	check(await _try_delivery(bank,host+"/redirect",ca)=="download_failed","a non-release test origin cannot follow even a valid relative redirect")
	check(await _try_delivery(bank,host+"/oversize",ca)=="download_failed","response byte budget is enforced")
	check(await _try_delivery(bank,host+"/corrupt",ca)=="archive_sha256","same-size corrupt archive is rejected")
	check(lookup(13411).is_empty() and not DirAccess.dir_exists_absolute(approved_dir),"rejected archives never publish overlays")
	check(await _try_delivery(bank,host+"/valid",ca)=="installed","HTTPS installs the exact authorized archive")
	for member: String in DELIVERY.FILES:
		var id: int = int(member.trim_prefix("overlay_").trim_suffix(".twca"))
		var loaded: Dictionary = lookup(id)
		check(not loaded.is_empty(),"new approved overlay visible to cooked-only lookup: "+member)
		if not loaded.is_empty(): check(loaded.actor.path == ProjectSettings.globalize_path(approved_dir.path_join(member)),"overlay opens its isolated verified bundle")
	STORE.reset_for_tests()
	check(await _try_delivery(bank,host+"/missing",ca)=="verified_existing","next process can adopt matching files without downloading again")
	check(not lookup(13411).is_empty(),"restart cooked-only lookup opens the verified bundle")
	var changed: String = approved_dir.path_join("overlay_13411.twca")
	var file := FileAccess.open(changed,FileAccess.READ_WRITE)
	if not check(file != null,"open disposable supplement for same-size damage"): return
	var byte: int = file.get_8()
	file.seek(0)
	file.store_8(byte ^ 1)
	file.close()
	STORE.reset_for_tests()
	check(await _try_delivery(bank,host+"/missing",ca)=="download_failed","same-size changed installed member cannot be adopted")
	check(lookup(13411).is_empty(),"missing redownload leaves invalid supplement unselected")
	check(await _try_delivery(bank,host+"/valid",ca)=="installed","verified redownload replaces only invalid sidecar members")
	check(not lookup(13411).is_empty(),"repaired supplement opens exact sword critical again")
