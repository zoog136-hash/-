extends SceneTree

const PACK := preload("res://scripts/ui/original_ui/source_pack.gd")
const BAKE := preload("res://scripts/resources/current523_bake_cache.gd")
const SELECT := preload("res://scripts/ui/original_ui/source_main_selection.gd")
const ATLAS_PAGE := "UI/atlas.png"
const UNRELATED_PAGE := "UI/other.png"

var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)

func _write(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()

func _fixture(directory: String) -> Dictionary:
	var image := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	image.fill(Color8(30, 60, 90, 255))
	var payloads := {
		PACK.LOADING_FX_MEMBER: "authored CSB fixture".to_utf8_buffer(),
		PACK.LOADING_FX_ATLAS: "authored plist fixture".to_utf8_buffer(),
		PACK.LOADING_FX_FONT: "authored TTF fixture".to_utf8_buffer(),
		ATLAS_PAGE: image.save_png_to_buffer(),
		UNRELATED_PAGE: image.save_png_to_buffer(),
	}
	var files := {}
	for member: String in payloads:
		var file := directory.path_join("originals").path_join(member)
		_write(file, payloads[member])
		files[member] = {"sha256": FileAccess.get_sha256(file), "bytes": FileAccess.get_size(file)}
	var manifest := {
		"schema": "twilight-original-ui-v1", "blockers": [], "files": files,
		"atlases": {PACK.LOADING_FX_ATLAS: {"page": ATLAS_PAGE}},
		"scenes": {PACK.LOADING_FX_MEMBER: {
			"_source_sha256": files[PACK.LOADING_FX_MEMBER].sha256,
			"_decode_blockers": [], "nodeTree": {},
		}},
	}
	_write(directory.path_join("original_ui.json"), JSON.stringify(manifest).to_utf8_buffer())
	return payloads

func _changed_bytes(bytes: PackedByteArray) -> PackedByteArray:
	var corrupt := bytes.duplicate()
	corrupt[0] = corrupt[0] ^ 0xff
	return corrupt

func _run() -> void:
	var directory := "user://ui_loading_scope_test/%d" % Time.get_ticks_usec()
	var originals := directory.path_join("originals")
	var manifest_path := directory.path_join("original_ui.json")
	var payloads := _fixture(directory)
	var sha := FileAccess.get_sha256(manifest_path)
	var full := PACK.new()
	var scoped := PACK.new()
	_check(full.open(directory, sha).ok and PACK.baked(sha), "full verification establishes a bake")
	_check(scoped.open_loading_fx(directory, sha).ok, "selected bake can expose the loading scene")
	_check(scoped.scene(PACK.LOADING_FX_MEMBER) == full.scene(PACK.LOADING_FX_MEMBER), "same verified authored scene")
	_check(scoped.manifest.files.size() == 4 and not scoped.manifest.files.has(UNRELATED_PAGE), "only exact source dependencies")
	var handoff := scoped.copy_loading_fx_scope()
	_check(handoff != null and handoff.can_reuse_loading_fx(directory, sha), "roster can hand off a verified loading scope")
	_check(full.copy_loading_fx_scope() == null, "full UI pack cannot cross the scoped handoff")
	_check(not handoff.can_reuse_loading_fx(directory + "/different", sha) and not handoff.can_reuse_loading_fx(directory, "0".repeat(64)), "the handoff requires the same selection")
	_check(handoff.scene(PACK.LOADING_FX_MEMBER) == scoped.scene(PACK.LOADING_FX_MEMBER) and handoff._records == null, "handoff carries only decoded loading data")
	OS.set_environment("TWILIGHT_SOURCE_UI", directory)
	OS.set_environment("TWILIGHT_SOURCE_UI_SHA256", sha)
	var selected := SELECT.selected_pack(true, handoff)
	_check(selected.get("reused_loading_scope", false) and selected.pack == handoff, "the actual selector uses a valid handed-off scope")
	var outside := {"path": UNRELATED_PAGE, "resourceType": 0}
	var texture := full.texture(outside)
	_check(texture != null and scoped.texture(outside) == null and handoff.texture(outside) == null, "full-pack shared texture cannot cross the loading scope")

	var outside_path := originals.path_join(UNRELATED_PAGE)
	_write(outside_path, _changed_bytes(payloads[UNRELATED_PAGE]))
	_check(PACK.new().open_loading_fx(directory, sha).ok, "a separate screen's unused page does not block the indicator")
	_check(PACK.new().open(directory, sha).get("error") == "source_hash_or_size:" + UNRELATED_PAGE, "HUD still rejects same-size corruption outside the loading scope")
	_write(outside_path, payloads[UNRELATED_PAGE])

	for member: String in [PACK.LOADING_FX_MEMBER, PACK.LOADING_FX_ATLAS, PACK.LOADING_FX_FONT, ATLAS_PAGE]:
		var path := originals.path_join(member)
		_write(path, _changed_bytes(payloads[member]))
		_check(PACK.new().open_loading_fx(directory, sha).get("error") == "source_hash_or_size:" + member, "scoped verification rejects changed bytes in " + member)
		_check(not handoff.can_reuse_loading_fx(directory, sha), "handoff still rejects changed bytes in " + member)
		_write(path, payloads[member])
	_check(PACK.new().open_loading_fx(directory, sha).ok, "retry after restoring originals")

	var manifest_bytes := FileAccess.get_file_as_bytes(manifest_path)
	_write(manifest_path, _changed_bytes(manifest_bytes))
	_check(PACK.new().open_loading_fx(directory, sha).get("error") == "manifest_hash_mismatch", "scope requires the pinned original manifest")
	_check(not handoff.can_reuse_loading_fx(directory, sha), "handoff still authenticates the selected manifest")
	_check(not SELECT.selected_pack(true, handoff).get("ok", false), "selector cannot fall back to reusing a scope after manifest tampering")
	_check(PACK.new().open(directory, sha).get("error") == "manifest_hash_mismatch", "full baked HUD path also authenticates the manifest")
	_write(manifest_path, manifest_bytes)

	var bake_key := PACK.bake_key_for(sha)
	var scope_name := PACK.LOADING_SCOPE.name_for(sha)
	var scope_key := PACK.loading_scope_key(sha)
	_check(scope_name == "original_ui_loading_" + sha.left(16) and not scope_key.is_empty(), "loading scope name and producer key")
	var compact := BAKE.verified_file(scope_name, scope_key)
	var bake := BAKE.verified_file(PACK.bake_name_for(sha), bake_key)
	_check(not compact.is_empty() and compact != bake, "verified compact scene is persisted separately")
	var compact_bytes := FileAccess.get_file_as_bytes(compact)
	_write(compact, _changed_bytes(compact_bytes))
	_check(PACK.new().open_loading_fx(directory, sha).ok, "damaged compact bake falls back to the verified full bake")
	compact = BAKE.verified_file(scope_name, scope_key)
	_check(FileAccess.get_file_as_bytes(compact) == compact_bytes, "fallback restores the same compact bytes")
	_write(bake, _changed_bytes(FileAccess.get_file_as_bytes(bake)))
	_check(PACK.new().open_loading_fx(directory, sha).ok, "verified scope does not depend on an unrelated damaged bake")
	_write(compact, _changed_bytes(compact_bytes))
	_check(PACK.new().open_loading_fx(directory, sha).get("error") == "original_ui_pack_not_baked", "scoped reader rejects both damaged bakes")
	_check(handoff.can_reuse_loading_fx(directory, sha), "verified in-memory scope does not re-read the changed baked files")
	_check(PACK.new().open(directory, sha).ok, "full reader can recover from the verified original")
	_check(PACK.new().open_loading_fx(directory, sha).ok, "scoped reader recovers from the repaired full bake")
	_check(scoped.open(directory, sha).ok and scoped.texture(outside) != null, "successful full open releases the prior scope")
	print("ORIGINAL_UI_LOADING_FX_SCOPE_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
