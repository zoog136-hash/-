extends RefCounted
## Produces the account lobby's scoped original-UI records (the original 523
## character select/create screens, UI/CharacterSelectScene.csb and the
## scenes, atlases, particles and fonts they reach) from the full original UI
## bake, so the lobby never opens the ~108 MB full bake (523.1433, as
## source_loading_scope_producer.gd for the boot loading screen).
##
## This file is the bake producer "original_ui_lobby_scope"
## (scripts/resources/current523_bake_producers.gd). Its key is
## BAKE.producer_key() over the full bake's own key plus exactly this file's
## transitive inputs. Keep it free of preloads and global class names.
## The file-integrity gate is passed in by the caller.

const PRODUCER := "original_ui_lobby_scope"
const SCHEMA := "lobby_scope.v1"
const NAME_PREFIX := "original_ui_lobby_"
## Scenes the lobby mounts (original_lobby_select/create_window.gd). Every
## ProjectNode they name is followed; a named scene the pack does not carry
## is left out exactly as the full pack leaves it out.
const ROOTS := ["UI/CharacterSelectScene.csb", "UI/CharacterSelect/CharacterLayout.csb", "UI/CharacterSelect/CharacterCreateLayout.csb",
	"UI/CharacterSelect/CharacterSelect_List_Slot.csb", "UI/CharacterSelect/CharacterCGraph.csb"]
const PARTICLE_TEXTURE := "<key>textureFileName</key>\\s*<string>([^<]*)</string>"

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

static func _member(path: String) -> String:
	return path if path.begins_with("UI/") else "UI/" + path

## The scope read from `baked` (the full bake or a stored scope; anything
## with has()/read()). `intact` is (pack_root, files) -> String, "" when the
## installed files still match their SHA-256. {"error": ...} when a root
## scene, its file or a dependency named by the pack is missing.
static func produce(pack_root: String, baked: RefCounted, intact: Callable) -> Dictionary:
	var meta: Variant = baked.read("meta")
	if not meta is Dictionary or meta.get("schema") != "twilight-original-ui-v1" or not meta.get("files") is Dictionary or not meta.get("atlases") is Dictionary:
		return {"error": "manifest_fields"}
	var scenes := {}
	var files := {}
	var atlases := {}
	var pending: Array = ROOTS.duplicate()
	var particles: Array = []
	while not pending.is_empty():
		var member: String = pending.pop_back()
		if scenes.has(member): continue
		var tree: Variant = baked.read("s:" + member) if baked.has("s:" + member) else null
		var entry: Variant = meta.files.get(member)
		if not tree is Dictionary or not entry is Dictionary:
			if member in ROOTS: return {"error": "lobby_scene_missing:" + member}
			continue
		if tree.get("_source_sha256") != entry.get("sha256"): return {"error": "scene_source_mismatch:" + member}
		scenes[member] = tree
		files[member] = entry
		var found: Dictionary = {"projects": [], "atlases": [], "files": []}
		_references(tree, found)
		for child: String in found.projects:
			var child_member: String = _member(child)
			if not child_member.ends_with(".csb"): child_member += ".csb"
			if not scenes.has(child_member): pending.append(child_member)
		for plist: String in found.atlases:
			var atlas_member: String = _member(plist)
			var atlas: Variant = meta.atlases.get(atlas_member)
			if not atlas is Dictionary or not atlas.get("page") is String: return {"error": "lobby_atlas_missing:" + atlas_member}
			atlases[atlas_member] = atlas
			for page_member: String in [atlas_member, str(atlas.page)]:
				if not meta.files.get(page_member) is Dictionary: return {"error": "lobby_atlas_file_missing:" + page_member}
				files[page_member] = meta.files[page_member]
		for path: String in found.files:
			var file_member: String = _member(path)
			if not meta.files.get(file_member) is Dictionary: continue
			files[file_member] = meta.files[file_member]
			if file_member.ends_with(".plist"): particles.append(file_member)
	var problem: String = str(intact.call(pack_root, files))
	if not problem.is_empty(): return {"error": problem}
	# A particle's own texture is named inside its (verified) plist.
	var texture_name := RegEx.create_from_string(PARTICLE_TEXTURE)
	var textures := {}
	for particle: String in particles:
		var text: String = FileAccess.get_file_as_string(pack_root.path_join("originals").path_join(particle))
		var named: RegExMatch = texture_name.search(text)
		if named == null: continue
		var texture_member: String = particle.get_base_dir().path_join(named.get_string(1))
		if meta.files.get(texture_member) is Dictionary and not files.has(texture_member): textures[texture_member] = meta.files[texture_member]
	if not textures.is_empty():
		problem = str(intact.call(pack_root, textures))
		if not problem.is_empty(): return {"error": problem}
		files.merge(textures)
	return {"schema": meta.schema, "scenes": scenes, "files": files, "atlases": atlases, "complete": true}

## ProjectNode file names, atlas plists and direct files named in `value`.
static func _references(value: Variant, found: Dictionary) -> void:
	if value is Dictionary:
		var data: Dictionary = value
		if data.get("classname") == "ProjectNode":
			var options: Variant = data.get("options")
			if options is Dictionary and not str(options.get("fileName", "")).is_empty(): found.projects.append(str(options.fileName))
		if data.get("_type") == "ResourceData" and not str(data.get("path", "")).is_empty():
			var plist: String = str(data.get("plistFile", ""))
			if not plist.is_empty(): found.atlases.append(plist)
			else: found.files.append(str(data.path))
		for item: Variant in data.values(): _references(item, found)
	elif value is Array:
		for item: Variant in value: _references(item, found)
