extends RefCounted
class_name TwilightSkillVFXLibrary

## Bounded, pinned atlas cache. Visual admission never gates a combat event.
const ELECTRIC = preload("res://scripts/skills/lightning_vfx_art.gd")
const PATH := "res://data/skills/authored_vfx.json"
const MAX_ATLASES := 8
const MAX_RGBA_BYTES := 48 * 1024 * 1024
var visual_inherits: Dictionary = {}
var profiles: Dictionary = {}
var preview_profiles: Dictionary = {}
var entries: Dictionary = {}
var clock: int = 0
var denied: int = 0

## authored_vfx.json, local_design_missing12.json and official_roster.json are
## read-only inputs: parsed once per process and shared by every library
## (the world's skill VFX, the skill window preview, the lab) instead of each
## instance parsing ~1.8 MB again. Each instance still gets its own dictionaries.
static var _shared: Dictionary = {}

static func _shared_inputs() -> Dictionary:
	if not _shared.is_empty(): return _shared
	var profiles_value: Dictionary = {}
	var previews: Dictionary = {}
	var inherits: Dictionary = {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if parsed is Dictionary:
		profiles_value = parsed.get("profiles", {})
		previews = parsed.get("preview_profiles", {})
	var local_path := "res://data/skills/local_design_missing12.json"
	if FileAccess.file_exists(local_path):
		var local_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(local_path))
		if local_data is Dictionary:
			for id: String in local_data.get("records",{}):
				inherits[id] = str(local_data.records[id].comparison.id)
	for reference: Array in roster_visual_references():
		inherits[reference[0]] = reference[1]
	_shared = {"profiles":profiles_value, "preview_profiles":previews, "visual_inherits":inherits}
	return _shared

## [lmref id, visual_reference_id, matching basis] of every official roster
## reference with a visual source; official_roster.json parsed once per process
## (also used by skill_similar_bridge.gd).
static var _roster_references: Array = []
static var _roster_read: bool = false
static func roster_visual_references() -> Array:
	if _roster_read: return _roster_references
	_roster_read = true
	var roster: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/skills/official_roster.json"))
	if not roster is Dictionary: return _roster_references
	for row: Dictionary in roster.get("references",[]):
		var source: String = str(row.get("visual_reference_id",""))
		if source.is_empty(): continue
		var id: String = "lmref_" + (str(row["class"])+":"+str(row.name)).sha256_text().substr(0,16)
		_roster_references.append([id, source, str(row.get("visual_matching_basis","Base-skill preview only; enhancement animation and behavior remain unverified."))])
	return _roster_references

func _init() -> void:
	var shared: Dictionary = _shared_inputs()
	profiles = shared.profiles.duplicate(false)
	preview_profiles = shared.preview_profiles.duplicate(false)
	visual_inherits = shared.visual_inherits.duplicate(false)

func profile_for(id: String) -> Dictionary:
	var visited: Dictionary = {}
	while (profiles.has(id) or preview_profiles.has(id) or visual_inherits.has(id)) and not visited.has(id):
		visited[id] = true
		if not profiles.has(id) and not preview_profiles.has(id):
			id = str(visual_inherits[id])
			continue
		var profile: Dictionary = profiles.get(id, preview_profiles.get(id, {}))
		if not profile.has("inherits_visual"): return profile
		id = str(profile.inherits_visual)
	return {}

func acquire(id: String) -> Dictionary:
	var profile := profile_for(id)
	var path := str(profile.get("atlas", ""))
	if path.is_empty(): return {}
	clock += 1
	if not entries.has(path):
		var electric_cost: int = ELECTRIC.RGBA_BYTES if ELECTRIC.supports(profile) else 0
		var cost := int(profile.get("atlas_rgba_bytes", 6 * 1024 * 1024)) + electric_cost
		if cost > MAX_RGBA_BYTES: return {}
		while entries.size() >= MAX_ATLASES or resident_rgba_bytes() + cost > MAX_RGBA_BYTES:
			var victim := ""
			var oldest := 2147483647
			for key: String in entries:
				if int(entries[key].users) == 0 and int(entries[key].stamp) < oldest:
					victim = key
					oldest = int(entries[key].stamp)
			if victim.is_empty():
				denied += 1
				return {}
			entries.erase(victim)
		if not preload("res://scripts/resources/retired_assets.gd").usable(path): return {}
		var atlas := ResourceLoader.load(path, "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
		if atlas == null: return {}
		var frames := SpriteFrames.new()
		frames.remove_animation(&"default")
		for phase: String in profile.clips:
			var clip: Dictionary = profile.clips[phase]
			frames.add_animation(phase)
			frames.set_animation_speed(phase, 1000.0)
			frames.set_animation_loop(phase, bool(clip.loop))
			var first := int(clip.first)
			for index: int in range(clip.durations_ms.size()):
				var texture := AtlasTexture.new()
				texture.atlas = atlas
				var cell := int(profile.get("cell_size", 128))
				var columns := int(profile.get("columns", 8))
				texture.region = Rect2(((first + index) % columns) * cell, floori(float(first + index) / float(columns)) * cell, cell, cell)
				texture.filter_clip = true
				frames.add_frame(phase, texture, float(clip.durations_ms[index]))
		var electric_frames: SpriteFrames = ELECTRIC.make_frames(profile) if electric_cost > 0 else null
		if electric_cost > 0 and electric_frames == null: return {}
		entries[path] = {"frames":frames, "electric_frames":electric_frames, "users":0, "stamp":clock, "rgba_bytes":atlas.get_width() * atlas.get_height() * 4 + electric_cost}
	entries[path].users += 1
	entries[path].stamp = clock
	return {"frames":entries[path].frames, "key":path, "profile":profile, "electric_frames":entries[path].get("electric_frames")}

func release(key: String) -> void:
	if entries.has(key): entries[key].users = maxi(0, int(entries[key].users) - 1)

func trim() -> void:
	for key: String in entries.keys():
		if int(entries[key].users) == 0: entries.erase(key)

func resident_rgba_bytes() -> int:
	var bytes := 0
	for entry: Dictionary in entries.values(): bytes += int(entry.rgba_bytes)
	return bytes
