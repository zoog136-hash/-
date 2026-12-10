extends RefCounted
## The r6 combat feedback files: every weapon's critical effect except Axe,
## DoubleSword and Claw, plus the shared original Critical the six incomplete
## weapon tracks use. They come inside the game pack
## (tools/pack/build_game_pack.py) at cooked-feedback/<ARCHIVE_SHA>/, the
## folder the former download put them in; nothing is downloaded any more.
## The shipped code pins every allowed file by size and SHA-256.
const FORMAT = preload("res://scripts/resources/cooked_actor_format.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const PINS = preload("res://scripts/boot/cooked_actor_pins.gd")
## Identity of the published sidecar the files were taken from (Twm release
## cooked-63fb1355-v2-r6-feedback); also the install folder name.
const ARCHIVE_SHA := "f75831a6f14d092e87a92ab7142f9f5b29b5693319744b3475f143af601787b0"
const PACK_ID := "5607705242e90d7550345505ca21211a7e2fc1b498ce5478671fdb6978acef64"
const DIR := "cooked-feedback"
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
