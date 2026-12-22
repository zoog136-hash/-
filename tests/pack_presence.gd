extends RefCounted
## Honest completion markers for checks that branch on the original 523 pack.
##
## CI runs the core checks WITHOUT the original pack; the optional pack
## workflow runs the same checks with `-- --source523-pack=<root>`. A check
## whose pack-only part did not run must not look like a full pass: its
## completion marker carries `"skipped": true` and a `"skip_reason"`, which
## tools/ci_core.py counts as SKIPPED (never as passed, never as a failure).
## Failures still come first: these helpers never touch "failures" or "checks".
##
##   const PRESENCE = preload("res://tests/pack_presence.gd")
##   # nothing meaningful runs without the pack; `ran` is the check's own condition:
##   print("X_RESULT ", JSON.stringify(PRESENCE.skipped({...}, ran, "Aden auto-hunt on actual Main")))
##   # the pack-free part ran; `ran` is the check's own condition for its pack part:
##   print("X_RESULT ", JSON.stringify(PRESENCE.partial({...}, ran, "original Aden spawn contexts")))
##
## With the pack present `ran` is true and the marker is left exactly as before.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")

## True when the original 523 definitions are installed (--source523-pack or an
## installed ZIP): the same test the checks already use (not SOURCE.not_installed()).
static func definitions() -> bool:
	return not SOURCE.not_installed()

## Category (a): no meaningful assertion runs without the pack; `ran` is the
## check's own condition for that part.
static func skipped(result: Dictionary, ran: bool, needs: String) -> Dictionary:
	if ran: return result
	result["skipped"] = true
	result["skip_reason"] = "needs --source523-pack (" + needs + ")"
	return result

## Category (b): the pack-free part ran and was asserted; the pack-only part
## `what` ran only when `ran` is true. `other` names a further input that part
## needs besides the pack (for example "-- --runtime" or a GL display): with the
## pack present and `other` missing, the reason names `other` instead.
static func partial(result: Dictionary, ran: bool, what: String, other: String = "") -> Dictionary:
	if ran: return result
	result["skipped"] = true
	if other.is_empty():
		result["skip_reason"] = "partial: pack-only part not run (" + what + ")"
	elif definitions():
		result["skip_reason"] = "partial: " + what + " not run (needs " + other + ")"
	else:
		result["skip_reason"] = "partial: pack-only part not run (" + what + "; also needs " + other + ")"
	return result

## For a check with no pack-free part: without the original definitions it
## prints a skipped marker, quits and returns true, before Main is even booted.
##   if PRESENCE.absent(self, "X_RESULT", "original boxes on actual Main"): return
static func absent(tree: SceneTree, marker: String, needs: String) -> bool:
	if definitions(): return false
	print(marker, " ", JSON.stringify(skipped({"checks":0,"failures":[]}, false, needs)))
	tree.quit(0)
	return true
