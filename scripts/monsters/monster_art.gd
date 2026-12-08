extends RefCounted
class_name TwilightMonsterArt

## Monster picture lookup for the older presentation path. The self-made
## family silhouette atlases (data/monsters/art_atlases.json) were removed;
## only gated, non-retired pictures can be returned.
const SHADER = preload("res://scripts/monsters/monster_body.gdshader")
const LRU = preload("res://scripts/resources/bounded_weak_lru.gd")
## Strong reserve of atlas plates (a 1254x1254 RGBA plate is ~6 MB). Plates a
## live monster still shows stay reachable through the weak side, so the same
## instance is returned; only this cache's own references are dropped.
const PLATE_RESERVE: int = 2
const RETIRED = preload("res://scripts/resources/retired_assets.gd")
## Cropped AtlasTexture views: weak only (cheap to rebuild, and a strong view
## would pin its whole plate). A rebuilt view has the same atlas and region.
static var textures: RefCounted = LRU.new(0)
static var plates: RefCounted = LRU.new(PLATE_RESERVE)

static func texture_for(record: Dictionary) -> Texture2D:
	# Only original 523 monster bodies are drawn (installed pack, separate
	# renderer). The repository's own pictures (reviewed portraits, family
	# silhouette atlases) are retired: every path goes through the retirement
	# gate so an older install that still carries those files shows nothing.
	var portrait: String = str(record.get("source_portrait", ""))
	if RETIRED.usable(portrait): return load(portrait) as Texture2D
	var reviewed: Texture2D = preload("res://scripts/monsters/reviewed_existing_visuals.gd").portrait(record)
	if reviewed != null: return reviewed
	var family: Texture2D = preload("res://scripts/animation/visual_manifest.gd").monster_texture(record)
	if family != null: return family
	var external: Texture2D = preload("res://addons/twilight_l1j/twilight_runtime_assets.gd").monster_texture(record)
	if external != null: return external
	return preload("res://addons/twilight_l1j/twilight_external_a2_bridge.gd").monster_texture(record)

## Map change: drop this cache's strong plate reserve. Plates still shown by a
## live or pooled monster stay alive through their owners and are reused.
static func release_unused() -> void:
	plates.trim(0)
	textures.prune()

static func cache_metrics() -> Dictionary:
	return {"plates":plates.metrics(), "textures":textures.metrics()}

static func material_for(visual: Dictionary, texture: Texture2D) -> ShaderMaterial:
	# The imported portrait was alpha-cleaned offline; avoid the atlas recoloring shader.
	if texture != null and texture.resource_path.begins_with("res://assets/external_l1j/monsters/"):
		return null
	var material := ShaderMaterial.new()
	if texture != null and texture.resource_path.begins_with("res://assets/l1j/verified/monsters/"):
		material.shader = preload("res://addons/twilight_l1j/source_color_key.gdshader")
		return material
	material.shader = SHADER
	material.set_shader_parameter("variation", float(visual.get("variant",0)))
	material.set_shader_parameter("accent", Color(str(visual.get("accent","c4aa64"))))
	if texture is AtlasTexture:
		var atlas := texture as AtlasTexture
		var size: Vector2 = atlas.atlas.get_size()
		var r: Rect2 = atlas.region
		material.set_shader_parameter("uv_rect", Vector4(r.position.x/size.x,r.position.y/size.y,r.size.x/size.x,r.size.y/size.y))
	return material
