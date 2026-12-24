extends SceneTree
## Original UI scenes with an explicit node scope reuse the scoped projection
## of the same pinned pack/member/scope instead of reading and pruning the
## whole member again; each scene still gets its own copy.
##   godot --headless --path <repo> --script res://tests/ui_scope_cache_test.gd
const SCENE = preload("res://scripts/ui/original_ui/sprite_scene.gd")
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("UI_SCOPE_CACHE_FAIL: " + label)

class FakePack extends RefCounted:
	var manifest: Dictionary = {}
	var manifest_sha256: String = "a".repeat(64)
	var reads: int = 0
	func scene(_member: String) -> Dictionary:
		reads += 1
		return {"nodeTree": {"_offset": 1, "classname": "Node", "options": {"name": "root"}, "children": [
			{"_offset": 2, "classname": "Sprite", "options": {"name": "kept"}, "children": []},
			{"_offset": 3, "classname": "Sprite", "options": {"name": "dropped"}, "children": []}]}}

## A complete scene with one timeline: its tracks are checked once per shared
## projection, and a scene that shares them is the same scene.
class TrackPack extends FakePack:
	var value: Dictionary = {"boolFrame": {"_type": "BoolFrame", "_offset": 40, "frameIndex": 0, "value": false}}
	static func node(offset: int, name: String, tag: int, children: Array) -> Dictionary:
		return {"_offset": offset, "classname": "Node", "children": children, "options": {"name": name, "actionTag": tag, "rotationSkew": [0, 0],
			"position": [3, 4], "scale": [1, 1], "anchorPoint": [0, 0], "size": [10, 10], "color": [255, 255, 255, 255], "alpha": 255, "visible": true, "zOrder": 0}}
	func scene(_member: String) -> Dictionary:
		reads += 1
		var event: Dictionary = {"eventFrame": {"_type": "EventFrame", "_offset": 50, "frameIndex": 0, "value": "{\"EventSound\":\"UI_X\"}"}}
		return {"nodeTree": node(1, "root", 7, [node(2, "kept", 8, [])]), "animationList": [{"name": "Show", "startIndex": 0, "endIndex": 10}],
			"action": {"duration": 10, "speed": 1.0, "timeLines": [{"_offset": 30, "property": "VisibleForFrame", "actionTag": 8, "frames": [value]}, {"_offset": 31, "property": "FrameEvent", "actionTag": 8, "frames": [event]}]}}

func _tracks() -> void:
	SCENE._scoped_trees.clear()
	var pack := TrackPack.new()
	var results: Array = []
	var shown: Array = []
	for turn: int in 4:
		var scene = SCENE.new()
		scene._requested_source_nodes = [2] as Array[int]
		var made: Dictionary = scene.configure(pack, "UI/Track.csb")
		results.append(made)
		if made.get("ok", false):
			scene.seek_frame(0.0)
			shown.append([scene.source_nodes[2].visible, scene.excluded_audio_events.duplicate(true), scene._audio_frame_offsets.duplicate(), scene._indexed_keyframes.keys()])
		scene.free()
	check(results.all(func(made: Dictionary) -> bool: return made.get("ok", false)), "the scene with a timeline builds: %s" % [results[0]])
	check(shown.size() == 4 and shown.all(func(row: Array) -> bool: return row == shown[0]) and shown[0][0] == false and (shown[0][1] as Array).size() == 1, "every scene plays the same tracks: %s" % [shown])
	check(results.all(func(made: Dictionary) -> bool: return made == results[0]) and pack.reads == 1, "and reports the same")
	var entry: Array = SCENE._scoped_trees.values()[0]
	check(entry.size() == 3 and entry[2].frames.size() == 2 and entry[2].frames.all(func(frames: Variant) -> bool: return frames is Array), "the shared tracks stay whole")
	var strict = SCENE.new()
	strict._requested_source_nodes = [2] as Array[int]
	check(strict.configure(pack, "UI/Track.csb", false, {"frame_events": {}}).get("ok", false), "an owner with its own frame events is checked by itself")
	strict.free()
	# A bad track is refused every time, also from the shared projection.
	SCENE._scoped_trees.clear()
	pack.value = {"intFrame": {"_type": "IntFrame", "_offset": 40, "frameIndex": 0, "value": 1}}
	for turn: int in 3:
		var broken = SCENE.new()
		broken._requested_source_nodes = [2] as Array[int]
		check(broken.configure(pack, "UI/Track.csb").get("error") == "unsupported_source_scene", "a track of the wrong type is refused (%d)" % turn)
		broken.free()
	check(SCENE._scoped_trees.values()[0].size() == 2, "and never kept as checked")

func _scoped(pack: RefCounted, offsets: Array[int]) -> Node2D:
	var scene = SCENE.new()
	scene._requested_source_nodes = offsets
	scene.configure(pack, "UI/Test.csb", true)
	return scene

func _initialize() -> void:
	SCENE._scoped_trees.clear()
	var pack := FakePack.new()
	var first: Node2D = _scoped(pack, [2] as Array[int])
	var second: Node2D = _scoped(pack, [2] as Array[int])
	check(pack.reads == 1, "the same pinned pack/member/scope reads the member once: " + str(pack.reads))
	var other: Node2D = _scoped(pack, [3] as Array[int])
	check(pack.reads == 2, "another node scope reads its own projection")
	var cached: Array = SCENE._scoped_trees.values()[0]
	var tree: Dictionary = cached[1]
	check(tree.nodeTree.children.size() == 1 and int(tree.nodeTree.children[0]._offset) == 2, "the cached projection keeps only the requested node and its ancestors")
	var third: Node2D = _scoped(pack, [2] as Array[int])
	var handed: Variant = third.get("source_tree")
	check(pack.reads == 2 and not (handed is Dictionary and is_same(handed, tree)), "still served from the cache, as a copy")
	# A scene reads the shared projection; a project root's outer options are
	# written into the scene's own copy (before validation, so also for this
	# fake member), never into the cached projection.
	var snapshot: PackedByteArray = var_to_bytes(tree)
	var projected = SCENE.new()
	projected._requested_source_nodes = [2] as Array[int]
	projected._project_root_options = {"name": "outer"}
	projected.configure(pack, "UI/Test.csb", true)
	check(pack.reads == 2 and var_to_bytes(tree) == snapshot and tree.nodeTree.options.name == "root", "a project root's options do not reach the cached projection")
	projected.free()
	pack.manifest_sha256 = "b".repeat(64)
	var fourth: Node2D = _scoped(pack, [2] as Array[int])
	check(pack.reads == 3, "a different pinned manifest is read again")
	pack.manifest_sha256 = ""
	var fifth: Node2D = _scoped(pack, [2] as Array[int])
	var sixth: Node2D = _scoped(pack, [2] as Array[int])
	check(pack.reads == 5, "an unpinned pack is never cached")
	for node: Node2D in [first, second, other, third, fourth, fifth, sixth]: node.free()
	_tracks()
	print("UI_SCOPE_CACHE_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
