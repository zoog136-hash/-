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
## cooked-bdc7c281-v2-r11-feedback, cook run 50489299921 on bank 9c95ea69; the
## same ten files are byte-identical in cooked r11); also the install folder name.
const ARCHIVE_SHA := "80a6b8e572b536bcd0831b892deed800642a823168f68edd72fe6b09ecc23991"
const PACK_ID := "ae1b011d8218d7abaa031f5e9bc4198dbf374bd62af53901b49338179815ddfc"
const DIR := "cooked-feedback"
const FILES := {
	"overlay_8132.twca": [11581, "9262f0d481bd1800cb75ac4bf67edecd0bc5c1c4d608a3900a4240a208f1e87b"],
	"overlay_10770.twca": [1726, "f9206cabaded795de1264622e73d9e277c177098226b3cb32ccaa9571c081720"],
	"overlay_13409.twca": [85660, "fb2e5a0b8163eaa6eb5659ad67384a1d939e4cc26ee6f2346dd38eeb97f233d2"],
	"overlay_13410.twca": [98892, "7023a086b5f2e743bbe98a1dc711a4a910d3bde70b06dbd36c5c05bae3841dd5"],
	"overlay_13411.twca": [70152, "fa34c1704302ca0cd2bc5be54249c389b4dd91dec425a4c4a70d3b9e2beb4fcf"],
	"overlay_16019.twca": [69294, "b727cb69b25ed33bccc4c752c4e68c4cf623b1fb226ba13e0cc395a3b45d8ca0"],
	"overlay_16023.twca": [36065, "06741c5e03735ea18c16c828a884ac02981f43454809e93041a485d96c10d9e1"],
	"overlay_16404.twca": [146986, "d6058b6522720dd1d5dea09c1e898622d40b691529fd3ae5c53a164a57d5fb8a"],
	"overlay_21831.twca": [59392, "56f5390380d2ae52c123d8056f9c2529b4dddf93f76c3d35d2c56acc01966964"],
	"overlay_24259.twca": [766802, "fc46bdaaaebda03ae1e32deb4e1c0adbf5a13348897bc64348e3d26b726d28f5"],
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
