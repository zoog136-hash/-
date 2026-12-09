extends RefCounted
## The boot loading screen's scoped original-UI cache (Fx_Loading and the
## world loading layout), checked and rebuilt from outside source_pack.gd.
##
## source_pack.open_loading_fx() falls back to the full original UI bake
## (about 108 MB: whole-file SHA256, then a zstd seed open) when this scope is
## missing or its key changed. 523.1433 phones closed about 2.6 s into boot
## on that fallback (original_ui_loading_* miss key_changed, no error line).
## The loading screen now asks usable() first and, when neither the current
## nor an earlier stored scope verifies, draws no original indicator for that
## boot instead of opening the full bake. The
## scope is written later in the world from the full bake the HUD already
## opened and verified (rebuild_from), so the next boot hits.
##
## name_for()/key_for() must equal open_loading_fx()'s scope_name/scope_key;
## tests/source_loading_scope_test.gd pins both against source_pack.gd.
## source_pack.gd itself is unchanged: its bytes are part of the key.
const PACK = preload("res://scripts/ui/original_ui/source_pack.gd")
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")
const SCOPE_CODE: Array[String] = ["res://scripts/ui/original_ui/source_pack.gd"]
const SCOPE_FORMAT: String = "loading_scope.v1"

static func name_for(manifest_sha: String) -> String:
	return "original_ui_loading_" + manifest_sha.left(16)

static func key_for(manifest_sha: String) -> String:
	if not PACK.bake_enabled: return ""
	var bake_key: String = PACK.bake_key_for(manifest_sha)
	if bake_key.is_empty(): return ""
	return BAKE.key([bake_key, BAKE.code_key(SCOPE_CODE), SCOPE_FORMAT])

## True when the scoped cache for this pin is on the device under the
## current key (no file is read beyond its metadata and size).
static func present(manifest_sha: String) -> bool:
	var key: String = key_for(manifest_sha)
	return not key.is_empty() and BAKE.present(name_for(manifest_sha), key)

## Whether open_loading_fx() can show the indicator without the full bake:
## the scope under the current key is on the device, or (source_pack #1456)
## a scope stored under an earlier key still verifies against this pack
## (the same _loading_scope check open_loading_fx() repeats before re-storing
## it). Anything else would make open_loading_fx() read the full bake.
static func usable(manifest_sha: String, pack_root: String) -> Dictionary:
	if present(manifest_sha): return {"ok": true, "via": "current_key"}
	var key: String = key_for(manifest_sha)
	if key.is_empty(): return {"ok": false, "reason": "no_key"}
	var name: String = name_for(manifest_sha)
	var meta: Variant = BAKE._meta_value(name)
	var stored_key: String = str(meta.get("key", "")) if meta is Dictionary and meta.get("schema") == BAKE.SCHEMA else ""
	if stored_key.is_empty(): return {"ok": false, "reason": "missing"}
	if stored_key == key: return {"ok": false, "reason": "current_key_unreadable"}
	var stored: Variant = BAKE.open_records(name, stored_key)
	if stored == null: return {"ok": false, "reason": "stored_unreadable"}
	var scope: Dictionary = PACK._loading_scope(pack_root, stored)
	if not scope.get("complete", false): return {"ok": false, "reason": "stored_mismatch:" + str(scope.get("error", "incomplete"))}
	return {"ok": true, "via": "stored_key"}

## Writes the scope from an opened, verified full-bake pack (the HUD's own
## source_pack instance after open()). Same ids and values as
## open_loading_fx(); an incomplete or failed scope writes nothing.
static func rebuild_from(pack: RefCounted) -> Dictionary:
	if pack == null or pack.get_script() != PACK: return {"ok": false, "reason": "not_a_source_pack"}
	var root: String = str(pack.root)
	var sha: String = str(pack.manifest_sha256)
	if root.is_empty() or sha.length() != 64: return {"ok": false, "reason": "pack_not_open"}
	if present(sha): return {"ok": true, "written": false, "reason": "present"}
	var key: String = key_for(sha)
	if key.is_empty(): return {"ok": false, "reason": "no_key"}
	var records: Variant = pack.get("_records")
	if records == null: return {"ok": false, "reason": "full_bake_not_open"}
	var scope: Dictionary = PACK._loading_scope(root, records)
	if scope.has("error"): return {"ok": false, "reason": str(scope.error)}
	if not scope.get("complete", false): return {"ok": false, "reason": "incomplete"}
	var ids := PackedStringArray(["meta"])
	var values: Array = [{"schema": scope.schema, "files": scope.files, "atlases": scope.atlases}]
	for member: String in scope.scenes:
		ids.append("s:" + member)
		values.append(scope.scenes[member])
	var written: bool = bool(BAKE.write_records(name_for(sha), key, ids, values))
	return {"ok": written, "written": written, "scenes": scope.scenes.size()}
