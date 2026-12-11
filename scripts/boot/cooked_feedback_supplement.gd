extends RefCounted
## The combat feedback files: every weapon's critical effect except Axe,
## DoubleSword and Claw, plus the shared original Critical the six incomplete
## weapon tracks use. They come inside the game pack
## (tools/pack/build_game_pack.py) at cooked-feedback/<ARCHIVE_SHA>/, the
## folder the former download put them in; nothing is downloaded any more.
## The shipped code pins every allowed file by size and SHA-256.
const FORMAT = preload("res://scripts/resources/cooked_actor_format.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const PINS = preload("res://scripts/boot/cooked_actor_pins.gd")
## Identity of the published sidecar the files were taken from (Twm release
## cooked-4d97efbf-v2-r10-feedback, cook run 48809603751 on bank 91a136fd; the
## same ten files are byte-identical in cooked r10); also the install folder name.
const ARCHIVE_SHA := "e045827c9a99ae6ebe1b138f30378b3b6044e3c7be16cfc55fc49e3813d9000a"
const PACK_ID := "619455e640f45399a594ca95544e6b18a3cc8780a76a827e42a989cecbf6ac30"
const DIR := "cooked-feedback"
const FILES := {
	"overlay_8132.twca": [11581, "38b187a4e5a03afaf4ef9c2ab99612177c3163a4f5bef13d1ec33466fa3b60ef"],
	"overlay_10770.twca": [1724, "00e2864139e11e6286a05246f38ae9ed6f2d92b9ccd4fdb7478b77dec8c6d837"],
	"overlay_13409.twca": [85661, "5ca527021e2ab0fb24f886286e20bbcc0641baaecd42ec3971660136d50a393c"],
	"overlay_13410.twca": [98894, "52ed622f468cb6dbe4c96da22a6e8388856d3befc3f603c3b600ebe76453b75c"],
	"overlay_13411.twca": [70154, "ebdbb912b7ec311956917e4bd50d57ba9636524a11fc984d68fc20643ff1a3f9"],
	"overlay_16019.twca": [69297, "62654eea1405dcf706ca5dc371f1619901404f1fdc01861647d492ac17b6dcc9"],
	"overlay_16023.twca": [36069, "933c83678ec2fd183ecf97caf5e9b5a6fb2e28f828c84fee63846206ae0459cb"],
	"overlay_16404.twca": [146987, "00730b09c9932a829cbb8a8be61ad1edb2b8cc51f1db1738d3fe57c8d5f45121"],
	"overlay_21831.twca": [59395, "0f5775ae753d9f57866fe66247a1b65b25173fefb99633025a80e3525d52b7b4"],
	"overlay_24259.twca": [766800, "c2d059fdfe3b240effdef2c155300996a12c30b9ecf71c87c9009031ff205f59"],
}

static func folder(base: String) -> String:
	return base.path_join(DIR).path_join(ARCHIVE_SHA)

## True when every pinned file is installed with its exact bytes.
static func installed(base: String) -> bool:
	return _files_match(folder(base))

## Admits the installed files to the cooked actor store when the r6 pack they
## belong to is the installed one. Returns "verified_existing", "missing" or
## "ineligible" (another bank or no complete r6 cooked pack).
static func admit(base: String, bank_sha: String) -> String:
	if bank_sha != PINS.SOURCE_BANK_MANIFEST_SHA256: return "ineligible"
	var state: Dictionary = STORE.installed_state()
	if state.get("cooked_id") != PINS.COOKED_ID: return "ineligible"
	var actor_root: String = ProjectSettings.globalize_path(base.path_join(PINS.COOKED_DIR).path_join(FORMAT.FORMAT_TAG))
	if STORE.root() != actor_root: return "ineligible"
	var files: String = ProjectSettings.globalize_path(folder(base))
	if not _files_match(files): return "missing"
	STORE.admit_feedback_overlays(actor_root, files, FILES.keys())
	return "verified_existing"

static func _files_match(path: String) -> bool:
	for name: String in FILES:
		var file: String = path.path_join(name)
		if not FileAccess.file_exists(file) or FileAccess.get_size(file) != FILES[name][0] or FileAccess.get_sha256(file) != FILES[name][1]: return false
	return true
