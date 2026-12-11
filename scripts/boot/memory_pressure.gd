extends RefCounted
## Free device memory decides how much off-screen picture data the bounded
## caches keep. The phone records run with ~220-250 MB available (523.1005:
## memavailable 218,800 kB, cooked actor pages at their 96 MB budget), and the
## multi-second stalls between frames fall outside script time. Below LOW_KB
## the retained budgets halve and are trimmed at once; above HIGH_KB they are
## restored. Only idle cache entries go: pages and frames of actors and windows
## on screen stay alive (each cache already keeps live entries).
const LOW_KB: int = 400 * 1024
const HIGH_KB: int = 800 * 1024
const COOKED := "res://scripts/resources/cooked_actor_store.gd"
const PAGES := "res://scripts/ui/original_ui/source_pack_page_cache.gd"
const COMPOSITE := "res://scripts/resources/actor_frame_composite_cache.gd"
## Idle SP2 parses and rendered frames (64 MB textures + 32 MB parses):
## 523.1690 phone at memavailable 55 MB still kept them whole.
const SP2_ASSETS := "res://scripts/resources/reference_sp2_asset_service.gd"

static var low: bool = false
static var changes: int = 0

## MemAvailable from a BOOT_LOG field line ("... memavailable_kb=N ..."), or -1.
static func available_kb(line: String) -> int:
	for item: String in line.split(" ", false):
		if item.begins_with("memavailable_kb="):
			var value: String = item.trim_prefix("memavailable_kb=")
			return int(value) if value.is_valid_int() else -1
	return -1

## Updates the state from one sample; returns whether memory is low.
static func observe(kb: int) -> bool:
	if kb < 0: return low
	if not low and kb < LOW_KB:
		low = true
		_apply()
	elif low and kb > HIGH_KB:
		low = false
		_apply()
	return low

static func _budget(script: Script) -> int:
	return int(script.get_script_constant_map().get("DEFAULT_BUDGET_BYTES", 0)) / (2 if low else 1)

static func _apply() -> void:
	changes += 1
	var cooked: Script = load(COOKED)
	cooked.set("budget_bytes", _budget(cooked))
	cooked.call("trim_to_budget")
	var pages: Script = load(PAGES)
	pages.set("budget_bytes", _budget(pages))
	pages.call("trim_idle")
	var composite: Script = load(COMPOSITE)
	composite.set("budget_bytes", _budget(composite))
	composite.call("trim", _budget(composite))
	var sp2: Script = load(SP2_ASSETS)
	sp2.set("idle_budget_divisor", 2 if low else 1)
	for kind: String in ["parsed", "texture"]: sp2.call("trim_idle", kind)

## Tests only.
static func reset() -> void:
	if low:
		low = false
		_apply()
	changes = 0
