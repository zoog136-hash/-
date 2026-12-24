extends SceneTree
## The original lobby Spine bodies themselves (the game pack's "lobby"
## section): each one at hand is read in the background by the lobby's class
## presentation, mounts, plays and fits, and the first two give exactly the
## poses of a whole read; on a display each changes the pixels of its place.
## Needs TWILIGHT_SOURCE_LOBBY and TWILIGHT_SOURCE_LOBBY_SHA256; the 523
## resource pack of the optional CI run has no lobby section, so this reports
## skipped there. lobby_character_pictures_main_test.gd covers the screens.
##   -- --source523-pack=<pack>
const VIEW := preload("res://scripts/characters/lobby_source_presentation.gd")
const PLAYER := preload("res://scripts/characters/lobby_spine_mesh_player.gd")
const STREAM := preload("res://scripts/characters/lobby_spine_mesh_stream.gd")
const CATALOG := preload("res://scripts/characters/class_catalog.gd")
const SOURCES := preload("res://scripts/characters/lobby_source_catalog.gd")
const PRESENCE := preload("res://tests/pack_presence.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("LOBBY_CHARACTER_BODY_FAIL ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var folder: String = OS.get_environment("TWILIGHT_SOURCE_LOBBY")
	var ran: bool = PRESENCE.definitions() and not folder.is_empty()
	if ran: await bodies(folder)
	print("LOBBY_CHARACTER_BODY_RESULT ", JSON.stringify(PRESENCE.skipped({"checks": checks, "failures": failures, "evidence": evidence}, ran, "and TWILIGHT_SOURCE_LOBBY: the original bodies are in the game pack's lobby section")))
	quit(0 if failures.is_empty() else 1)

func bodies(folder: String) -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("original_ui.json")))
	var catalog = CATALOG.new()
	catalog.configure()
	var view = VIEW.new()
	view.load_body_in_background = true
	view.size = Vector2(440, 560)
	root.add_child(view)
	var compared: int = 0
	for row: Dictionary in catalog.classes:
		for gender: int in row.genders:
			var path: String = SOURCES.new().resolve(int(row.id), gender).spine.path
			if not manifest.lobby_spines.has(path): continue
			var label: String = path.get_file()
			if not FileAccess.file_exists(folder.path_join(manifest.lobby_spines[path].mesh_bake.path)):
				evidence["not at hand"] = int(evidence.get("not at hand", 0)) + 1
				continue
			view.select_profile(int(row.id), gender)
			var started: int = Time.get_ticks_msec()
			while view.loading_body(int(row.id), gender) and Time.get_ticks_msec() - started < 120000: await process_frame
			evidence[label + " ms"] = Time.get_ticks_msec() - started
			for index: int in 10: await process_frame
			var state: Dictionary = view.presentation_status()
			if check(view.body_mounted() and state.layers.spine.get("playing", false) and state.get("preview_fit", {}).get("ok", false), label + " mounts, plays and fits: " + str(state.layers.spine.get("error", ""))):
				await pixels(view, label)
			view.clear_selection()
			await process_frame
			if compared < 2:
				same_poses(folder.path_join(manifest.lobby_spines[path].mesh_bake.path), manifest.lobby_spines[path].mesh_bake.sha256, label)
				compared += 1
	check(compared > 0, "at least one original body was at hand")

func pixels(view: Control, label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	var pictures: Array[Image] = []
	paused = true
	for shown: bool in [true, false]:
		view._nodes.spine.visible = shown
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		pictures.append(root.get_texture().get_image())
	paused = false
	var changed: int = 0
	for y: int in range(0, pictures[0].get_height(), 2):
		for x: int in range(0, pictures[0].get_width(), 2):
			if pictures[0].get_pixel(x, y) != pictures[1].get_pixel(x, y): changed += 4
	evidence[label + " pixels"] = changed
	check(changed > 2000, label + " draws its body (%d pixels)" % changed)

func packed(data: Dictionary) -> Dictionary:
	var player := PLAYER.new()
	var picture := ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGBA8))
	var pages: Dictionary = {}
	for page: String in data.source.pages: pages[page] = picture
	var result: Dictionary = player.normalize(data, pages)
	var pending: Dictionary = player._pending.duplicate()
	pending.erase("pages")
	player.free()
	return {"result": result, "pending": pending}

func same_poses(path: String, sha: String, label: String) -> void:
	var stream := STREAM.new(path, sha)
	var scanned: Dictionary = stream.scan()
	if not check(scanned.get("ok", false), label + " is read by frame"): return
	var streamed: Dictionary = packed(scanned.data)
	var whole: Dictionary = packed(JSON.parse_string(FileAccess.get_file_as_string(path)))
	check(streamed.result.get("ok", false) and stream.finish() and whole.result.get("ok", false), label + ": both readings are accepted")
	check(whole.pending == streamed.pending and not whole.pending.is_empty(), label + ": every streamed pose equals the whole read")
