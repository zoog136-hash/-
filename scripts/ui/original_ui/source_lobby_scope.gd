extends RefCounted
## The account lobby's scoped original-UI cache (the original 523 character
## select/create screens), read at the lobby and written in the world.
##
## The lobby runs right after the boot loading screen, where opening the full
## original UI bake closed phones (523.1433). As the loading screen's scope
## (source_loading_scope.gd): the world writes this scope from the full bake
## the HUD already opened and verified (rebuild_from), the startup seed
## carries it (tools/boot/build_startup_bakes.py), and the lobby opens only
## these records. A missing, stale or damaged scope, or files on disk that no
## longer match, give null: the lobby keeps its own screen.
const PACK = preload("res://scripts/ui/original_ui/source_pack.gd")
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")
const PRODUCER = preload("res://scripts/ui/original_ui/source_lobby_scope_producer.gd")

static func name_for(manifest_sha: String) -> String:
	return PRODUCER.name_for(manifest_sha)

## The scope key: the full bake key (manifest pin and source_pack_manifest.gd)
## and this producer's declared inputs. "" when the bake is off.
static func key_for(manifest_sha: String) -> String:
	var bake_key: String = PACK.bake_key_for(manifest_sha) if PACK.bake_enabled else ""
	if bake_key.is_empty(): return ""
	return BAKE.producer_key(name_for(manifest_sha), PRODUCER.PRODUCER, PRODUCER.SCHEMA, bake_key)

## True when the scope for this pin is on the device under the current key.
static func present(manifest_sha: String) -> bool:
	var key: String = key_for(manifest_sha)
	return not key.is_empty() and BAKE.present(name_for(manifest_sha), key)

## Writes the scope from an opened, verified full-bake pack (the HUD's own
## source_pack instance). An incomplete or failed scope writes nothing.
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
	var scope: Dictionary = PRODUCER.produce(root, records, PACK._files_intact)
	if scope.has("error"): return {"ok": false, "reason": str(scope.error)}
	var stored: Dictionary = PRODUCER.records(scope)
	var written: bool = bool(BAKE.write_records(name_for(sha), key, stored.ids, stored.values))
	return {"ok": written, "written": written, "scenes": scope.scenes.size(), "files": scope.files.size()}

## A source_pack holding only the lobby scope, or {ok:false, reason}. The
## stored records are checked again (schema, every file's SHA-256 on disk,
## each scene's source SHA) before they are used.
static func open(pack_root: String, manifest_sha: String) -> Dictionary:
	if pack_root.is_empty() or manifest_sha.length() != 64: return {"ok": false, "reason": "selection_pair_required"}
	var key: String = key_for(manifest_sha)
	if key.is_empty(): return {"ok": false, "reason": "no_key"}
	if not BAKE.present(name_for(manifest_sha), key): return {"ok": false, "reason": "missing"}
	var records: Variant = BAKE.open_records(name_for(manifest_sha), key)
	if records == null: return {"ok": false, "reason": "unreadable"}
	var stored: Variant = records.read("meta") if records.has("meta") else null
	if not stored is Dictionary or stored.get("schema") != "twilight-original-ui-v1": return {"ok": false, "reason": "damaged"}
	# The stored records act as the bake the producer reads, so the same
	# checks run again: a scope that no longer matches the installed files
	# is refused.
	var scope: Dictionary = PRODUCER.produce(pack_root, records, PACK._files_intact)
	if scope.has("error"): return {"ok": false, "reason": "stale:" + str(scope.error)}
	scope.erase("complete")
	var pack = PACK.new()
	pack._adopt(scope, pack_root, manifest_sha)
	pack._records = null
	# Texture reads stay inside the scope (source_pack.texture()).
	pack._scoped_loading_fx = true
	return {"ok": true, "pack": pack, "scenes": scope.scenes.size()}
