extends SceneTree
## The r6 combat feedback files installed by the game pack (no network).
## Manual: TWILIGHT_COOKED_FEEDBACK_TEST=1 in a fresh XDG_DATA_HOME profile.
## With --feedback-zip=<twilight523-combat-feedback-r6-1of1.zip> its pinned
## members are placed where the game pack puts them and must be admitted.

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

func lookup(id: int) -> Dictionary:
	var keys: Dictionary = STORE.request_inputs("",PINS.SOURCE_BANK_MANIFEST_SHA256,id,{"idle":0},{"idle":false},"overlay",{})
	return STORE.lookup_inputs(keys)

## Places the pinned sidecar members where the game pack installs them.
static func place_from_zip(zip_path: String, base: String) -> bool:
	var zip := ZIPReader.new()
	if zip.open(zip_path) != OK: return false
	var folder: String = DELIVERY.folder(base)
	DirAccess.make_dir_recursive_absolute(folder)
	for name: String in DELIVERY.FILES:
		var bytes: PackedByteArray = zip.read_file("source523/cooked/v2/actors/" + name)
		var file := FileAccess.open(folder.path_join(name), FileAccess.WRITE)
		if file == null: return false
		file.store_buffer(bytes)
		file.close()
	zip.close()
	return true

func _run() -> void:
	if OS.get_environment("TWILIGHT_COOKED_FEEDBACK_TEST") != "1" or OS.get_environment("XDG_DATA_HOME").is_empty() or FileAccess.file_exists(BASE_STATE):
		printerr("Feedback test requires a fresh isolated profile")
		quit(2)
		return
	COMPOSITOR.screen_copy_available = false
	var bank: String = PINS.SOURCE_BANK_MANIFEST_SHA256
	check(DELIVERY.admit(BASE,bank) == "ineligible","no verified complete base is ineligible")
	check(DirAccess.make_dir_recursive_absolute(BASE.path_join(PINS.COOKED_DIR).path_join(FORMAT.FORMAT_TAG)) == OK,"isolated r6 path")
	for part: int in [1,2]: PACK.record_cooked_part(BASE,{"part":part,"parts":2})
	STORE.reset_for_tests()
	check(DELIVERY.admit(BASE,"other bank") == "ineligible","wrong source bank is ineligible")
	check(STORE.set_setting_enabled(false) == OK,"disable cooked packs in isolated settings")
	check(DELIVERY.admit(BASE,bank) == "ineligible","disabled cooked packs skip the feedback files")
	check(STORE.set_setting_enabled(true) == OK,"restore cooked setting")
	STORE.reset_for_tests()
	var before: String = FileAccess.get_sha256(BASE_STATE)
	check(DELIVERY.admit(BASE,bank) == "missing","no installed files report missing without any download")
	check(lookup(13411).is_empty(),"missing r6 exclusive overlay stays unselected")
	var source: String = argument("--feedback-zip=")
	if not source.is_empty():
		check(place_from_zip(source,BASE),"place the pinned members as the game pack does")
		STORE.reset_for_tests()
		check(DELIVERY.admit(BASE,bank) == "verified_existing","installed pinned files are admitted")
		check(not lookup(13411).is_empty(),"admitted files open the exact sword critical effect")
		check(not lookup(16019).is_empty(),"admitted files open the shared original Critical")
		var changed: String = DELIVERY.folder(BASE).path_join("overlay_13411.twca")
		var file := FileAccess.open(changed,FileAccess.READ_WRITE)
		if check(file != null,"open disposable member for same-size damage"):
			var byte: int = file.get_8()
			file.seek(0)
			file.store_8(byte ^ 1)
			file.close()
			STORE.reset_for_tests()
			check(DELIVERY.admit(BASE,bank) == "missing","a same-size changed member is not admitted")
			check(lookup(13411).is_empty(),"the damaged member stays unselected")
	check(FileAccess.get_sha256(BASE_STATE) == before,"base r6 part receipt is byte-identical")
	print("COOKED_FEEDBACK_SUPPLEMENT_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"real_files":not source.is_empty()}))
	quit(0 if failures.is_empty() else 1)
