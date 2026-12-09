extends RefCounted
## Produces the boot loading screen's scoped original-UI records (Fx_Loading
## and the world loading layout) from the full original UI bake.
##
## This file is the bake producer "original_ui_loading_scope"
## (scripts/resources/current523_bake_producers.gd). The scope key is
## BAKE.producer_key() over the full bake's own key (which already covers the
## manifest pin and source_pack_manifest.gd) plus exactly this file's
## transitive inputs, so a change elsewhere in source_pack.gd no longer
## changes it (523.1433: every source_pack.gd edit missed the scope and the
## boot fell back to the ~108 MB full bake). Everything that decides which
## records the scope holds and what they contain therefore lives here.
##
## Keep this file free of preloads and global class names: anything it
## reaches becomes a key input (tests/source_loading_scope_test.gd checks it).
## The file-integrity gate is passed in by the caller: it re-checks the
## installed originals on every open and never shapes a stored record.

const PRODUCER := "original_ui_loading_scope"
const SCHEMA := "loading_scope.v2"
const NAME_PREFIX := "original_ui_loading_"

const LOADING_FX_MEMBER := "UI/CommonUi/Fx_Loading.csb"
const LOADING_FX_ATLAS := "UI/UI_Resource/Atlas_Common.plist"
const LOADING_FX_FONT := "UI/Font/font_B.ttf"
const WORLD_LOADING_MEMBER := "UI/LoadingScene.csb"
const WORLD_LOADING_LAYOUT := "UI/Intro/LoadSceneLayout.csb"
const WORLD_LOADING_ATLAS := "UI/UI_Resource/Atlas_Loading.plist"
const WORLD_LOADING_SHA := "4c0c85349a26bebbfa19419d96a6ccda34024a007845da74fa379d34b208692a"
const WORLD_LOADING_LAYOUT_SHA := "fdefa8a7511102d80be44e9a5c5a88a181e41dfb48fd43b9585cd93eb4baaf05"

static func name_for(manifest_sha: String) -> String:
	return NAME_PREFIX + manifest_sha.left(16)

## Record ids and values to store for a complete scope.
static func records(scope: Dictionary) -> Dictionary:
	var ids := PackedStringArray(["meta"])
	var values: Array = [{"schema": scope.schema, "files": scope.files, "atlases": scope.atlases}]
	for member: String in scope.scenes:
		ids.append("s:" + member)
		values.append(scope.scenes[member])
	return {"ids": ids, "values": values}

## The scope read from `baked` (the full bake or a stored scope; anything
## with has()/read()). `intact` is (files: Dictionary) -> String, "" when the
## installed files still match their SHA-256.
static func produce(pack_root: String, baked: RefCounted, intact: Callable) -> Dictionary:
	var meta: Variant = baked.read("meta")
	if not meta is Dictionary or meta.get("schema") != "twilight-original-ui-v1" or not meta.get("files") is Dictionary or not meta.get("atlases") is Dictionary:
		return {"error": "manifest_fields"}
	var atlas: Variant = meta.atlases.get(LOADING_FX_ATLAS)
	if not atlas is Dictionary or not atlas.get("page") is String:
		return {"error": "fx_loading_atlas_missing"}
	var files := {}
	for member: String in [LOADING_FX_MEMBER, LOADING_FX_ATLAS, atlas.page, LOADING_FX_FONT]:
		var entry: Variant = meta.files.get(member)
		if not entry is Dictionary:
			return {"error": "fx_loading_dependency_missing:" + member}
		files[member] = entry
	var problem: String = str(intact.call(pack_root, files))
	if not problem.is_empty():
		return {"error": problem}
	var scene: Variant = baked.read("s:" + LOADING_FX_MEMBER)
	if not scene is Dictionary or scene.get("_source_sha256") != files[LOADING_FX_MEMBER].sha256:
		return {"error": "scene_source_mismatch"}
	var scenes := {LOADING_FX_MEMBER: scene}
	var atlases := {LOADING_FX_ATLAS: atlas}
	var world := _world_loading(pack_root, baked, meta, intact)
	if not world.is_empty():
		scenes.merge(world.scenes)
		files.merge(world.files)
		atlases.merge(world.atlases)
	# A pack with neither world scene can safely cache just the indicator.
	# If the pinned bake declares both, preserve a retry for a missing member.
	var declares_world: bool = baked.has("s:" + WORLD_LOADING_MEMBER) and baked.has("s:" + WORLD_LOADING_LAYOUT)
	return {"schema": meta.schema, "scenes": scenes, "files": files, "atlases": atlases,
		"complete": not declares_world or not world.is_empty()}

## Only the matching current523 loading layout may extend the scoped boot read.
static func _world_loading(pack_root: String, baked: RefCounted, meta: Dictionary, intact: Callable) -> Dictionary:
	var atlas: Variant = meta.atlases.get(WORLD_LOADING_ATLAS)
	if not atlas is Dictionary or atlas.get("page") != "UI/UI_Resource/Atlas_Loading.png":
		return {}
	var files := {}
	for member: String in [WORLD_LOADING_MEMBER, WORLD_LOADING_LAYOUT, WORLD_LOADING_ATLAS, atlas.page]:
		var entry: Variant = meta.files.get(member)
		if not entry is Dictionary:
			return {}
		files[member] = entry
	if files[WORLD_LOADING_MEMBER].get("sha256") != WORLD_LOADING_SHA or files[WORLD_LOADING_LAYOUT].get("sha256") != WORLD_LOADING_LAYOUT_SHA or not str(intact.call(pack_root, files)).is_empty():
		return {}
	var scenes := {}
	for member: String in [WORLD_LOADING_MEMBER, WORLD_LOADING_LAYOUT]:
		var tree: Variant = baked.read("s:" + member)
		if not tree is Dictionary or tree.get("_source_sha256") != files[member].sha256:
			return {}
		scenes[member] = tree
	return {"files": files, "scenes": scenes, "atlases": {WORLD_LOADING_ATLAS: atlas}}
