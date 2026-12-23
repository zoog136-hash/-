extends SceneTree
## Phone 523.2064 (2026-12-23): no character pictures in the lobby and none in
## the creation window. The build had started without its startup add-on, so
## the lobby's own (fallback) screens showed; and some pictures were missing
## with the add-on as well. The real lobby with real touches, on both screens:
## - fallback roster: every row shows the original portrait of its own class
##   and gender; fallback creation: the chosen one, following every class and
##   gender tap, without opening the ~400 MB image index;
## - original roster: every slot shows its own class icon (Atlas_Icon) and the
##   selected character stands in Nd_Char_Appear;
## - original creation: each class box creates the class it is named after;
## - two resizes in one frame no longer leave the preview unfitted;
## - a missing or changed picture stays empty and leaves a log line;
## - the streamed body reader gives exactly the poses of a whole read.
## The Spine bodies are in the game pack's "lobby" section; give it with
## TWILIGHT_SOURCE_LOBBY / _SHA256 where the pack at hand lacks it.
##   -- --source523-pack=<pack> [--shots=<dir>] [--phone-blend]
const LOBBY := preload("res://scripts/characters/character_lobby.gd")
const CREATE := preload("res://scripts/characters/original_lobby_create_window.gd")
const SELECT := preload("res://scripts/characters/original_lobby_select_window.gd")
const VIEW := preload("res://scripts/characters/lobby_source_presentation.gd")
const PORTRAIT := preload("res://scripts/characters/lobby_class_portrait.gd")
const PLAYER := preload("res://scripts/characters/lobby_spine_mesh_player.gd")
const STREAM := preload("res://scripts/characters/lobby_spine_mesh_stream.gd")
const PACK := preload("res://scripts/ui/original_ui/source_pack.gd")
const SCOPE := preload("res://scripts/ui/original_ui/source_lobby_scope.gd")
const LOG := preload("res://scripts/boot/boot_progress_log.gd")
const PRESENCE := preload("res://tests/pack_presence.gd")
const PAGE := "UI/Spine/page.png"
const PICKS := [[1, 1, "CB_knight", "기사하나"], [2, 2, "CB_elf", "요정둘"]]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var shots: String = ""
var lobby: Control

class FitView extends "res://scripts/characters/lobby_source_presentation.gd":
	var fits: int = 0
	func fit_preview(_allow_upscale: bool = false) -> Dictionary:
		fits += 1
		return {"ok": true}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("LOBBY_CHARACTER_PICTURES_FAIL ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func frames(count: int) -> void:
	for index: int in count: await process_frame

func logged(event: String, part: String = "") -> bool:
	for line: String in FileAccess.get_file_as_string(LOG.log_path()).split("\n"):
		if line.contains("ev=" + event) and line.contains(part): return true
	return false

func shot(name: String) -> void:
	if shots.is_empty() or DisplayServer.get_name() == "headless": return
	await frames(20)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))

func tap(area: Variant, label: String) -> bool:
	if not check(area is Control and is_instance_valid(area) and area.is_visible_in_tree(), "touch target is visible: " + label): return false
	var point: Vector2 = area.get_global_transform_with_canvas() * (area.size * 0.5)
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.position = point
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames(6)
	return true

## The visible original button or check box whose action is `method`(args).
func action(method: StringName, args: Array = []) -> Control:
	for node: Node in lobby.original_skin.find_children("*", "", true, false):
		var key: String = "source_button" if node.has_meta("source_button") else "source_checkbox"
		if not node.has_meta(key): continue
		var button: Object = node.get_meta(key)
		if not (button as CanvasItem).is_visible_in_tree(): continue
		var run_on_tap: Variant = button.get("_selection_callback") if key == "source_checkbox" else button.get("_activation")
		if run_on_tap is Callable and run_on_tap.is_valid() and run_on_tap.get_method() == method and run_on_tap.get_bound_arguments() == args: return button.get("_input_area")
	return null

func run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="): shots = argument.trim_prefix("--shots=")
	if "--phone-blend" in OS.get_cmdline_user_args(): preload("res://scripts/ui/original_ui/source_blend.gd").screen_copy_available = false
	# The phone's screens, not the developer ones.
	preload("res://scripts/boot/build_flags.gd").release_screens_preview = true
	await fit_checks()
	stream_checks()
	portrait_refusals()
	var pack: bool = PRESENCE.definitions() and not PORTRAIT.root().is_empty() and not OS.get_environment("TWILIGHT_SOURCE_UI").is_empty()
	var body: bool = not OS.get_environment("TWILIGHT_SOURCE_LOBBY").is_empty()
	evidence["pack"] = pack
	evidence["lobby_bodies"] = body
	if pack:
		await own_screens(body)
		await original_screens(body)
	print("LOBBY_CHARACTER_PICTURES_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, pack, "the real lobby's class pictures")))
	quit(0 if failures.is_empty() else 1)

func fit_checks() -> void:
	var view := FitView.new()
	root.add_child(view)
	await frames(2)
	view._fit_epoch = 1
	view._queue_fit_step(view._generation, 1, 1)
	view._fit_epoch = 2
	view._queue_fit_step(view._generation, 2, 1)
	await frames(3)
	check(view.fits == 1, "the newer of two fits asked for in one frame runs (%d)" % view.fits)
	view.queue_free()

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

func stream_checks() -> void:
	var folder := "user://lobby_pictures_test"
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join("mesh.json")
	var clips: Dictionary = {}
	for name: String in ["idle", "action"]:
		var list: Array = []
		# Larger than one read, so frames cross the chunk border.
		for index: int in 1200:
			var points: Array = []
			for value: int in 80: points.append(float(index * 80 + value) * 0.37)
			list.append({"time": index / 60.0, "batches": [{"slot": "s", "blend": "additive" if index % 2 else "normal", "color": [1, 1, 0.5, 0.25], "positions": points, "geometry": "g0"}]})
		clips[name] = {"duration": 1199 / 60.0, "fps": 60, "frames": list}
	var uvs: Array = []
	for value: int in 80: uvs.append(0.5)
	var data: Dictionary = {"schema": PLAYER.SCHEMA, "coordinate_space": "godot_y_down", "premultiplied_alpha": false,
		"source": {"json_sha256": "a".repeat(64), "atlas_sha256": "b".repeat(64), "spine_version": "3.6.52", "pages": {PAGE: {"sha256": "c".repeat(64), "bytes": 40}}},
		"setup": {"batches": []}, "clips": clips, "geometries": {"g0": {"page": PAGE, "uvs": uvs, "indices": [0, 1, 2, 37, 38, 39]}}}
	var text: String = JSON.stringify(data, "", false, true)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	evidence["stream_fixture_bytes"] = text.length()
	same_poses(path, FileAccess.get_sha256(path), "fixture")
	check(STREAM.new(path, "0".repeat(64)).scan().get("error") == "mesh_bake_hash_mismatch", "a changed body file is refused")
	var cancel := STREAM.Cancel.new()
	cancel.requested = true
	check(STREAM.new(path, FileAccess.get_sha256(path), cancel).scan().get("error") == "mesh_bake_cancelled", "a cancelled read stops")
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	check(STREAM.new(path, FileAccess.get_sha256(path)).scan().get("unsupported", false), "another JSON layout is left to the whole read")
	DirAccess.remove_absolute(path)

func same_poses(path: String, sha: String, label: String) -> void:
	var whole: Dictionary = packed(JSON.parse_string(FileAccess.get_file_as_string(path)))
	var stream := STREAM.new(path, sha)
	var scanned: Dictionary = stream.scan()
	if not check(scanned.get("ok", false), label + ": the body file is read by frame: " + str(scanned.get("error", scanned.get("unsupported", "")))): return
	var streamed: Dictionary = packed(scanned.data)
	check(whole.result.get("ok", false) and streamed.result.get("ok", false) and stream.finish(), label + ": both readings are accepted " + str([whole.result, streamed.result]))
	check(whole.pending == streamed.pending and not whole.pending.is_empty(), label + ": every streamed pose equals the whole read")

func portrait_refusals() -> void:
	var saved: String = OS.get_environment("TWILIGHT_SOURCE523_IMAGES")
	var given: bool = false
	for argument: String in OS.get_cmdline_user_args(): given = given or argument.begins_with("--source523-images=")
	if given: return
	OS.set_environment("TWILIGHT_SOURCE523_IMAGES", "")
	check(PORTRAIT.resolve({"MainHUDPortraitID": 350942}).get("reason") == "image_pack_not_selected", "no pack: no portrait")
	var folder: String = ProjectSettings.globalize_path("user://lobby_pictures_test")
	DirAccess.make_dir_recursive_absolute(folder.path_join(PORTRAIT.FOLDER))
	OS.set_environment("TWILIGHT_SOURCE523_IMAGES", folder)
	check(str(PORTRAIT.resolve({"MainHUDPortraitID": 350942}).get("reason")).begins_with("file_missing:"), "a missing portrait file is named")
	var file := FileAccess.open(folder.path_join(PORTRAIT.FOLDER).path_join(PORTRAIT.FILES[350942][0]), FileAccess.WRITE)
	file.store_string("not the original")
	file.close()
	var changed: Dictionary = PORTRAIT.resolve({"MainHUDPortraitID": 350942})
	check(str(changed.get("reason")).begins_with("file_hash:") and changed.get("texture") == null, "other bytes are refused, nothing stands in")
	check(str(PORTRAIT.resolve({"MainHUDPortraitID": 1}).get("reason")).begins_with("portrait_id_not_original"), "an unknown portrait ID is refused")
	OS.set_environment("TWILIGHT_SOURCE523_IMAGES", saved)

func open_lobby() -> void:
	lobby = LOBBY.new()
	root.add_child(lobby)
	await frames(4)

func close_lobby() -> void:
	lobby.queue_free()
	await frames(3)

func own_portrait(class_id: int, gender: int) -> Texture2D:
	return PORTRAIT.resolve(lobby.catalog.profile(class_id, gender).class_assets).get("texture")

func own_screens(body: bool) -> void:
	await open_lobby()
	check(not lobby._original_ready() and lobby._panel_margin.visible, "without the startup add-on's lobby scope the lobby's own screen shows")
	# All 25 original pictures are there, one per class and gender.
	var seen: Dictionary = {}
	for row: Dictionary in lobby.catalog.classes:
		for gender: int in row.genders:
			var picture: Texture2D = own_portrait(int(row.id), gender)
			if check(picture != null, "portrait of %s/%d" % [row.name, gender]): seen[picture] = true
	evidence["portraits"] = seen.size()
	check(seen.size() == PORTRAIT.FILES.size(), "each class and gender has its own portrait (%d)" % seen.size())
	for pick: Array in PICKS:
		await tap(lobby.find_child("NewCharacter", true, false), "새 캐릭터")
		await tap(lobby.class_buttons[pick[0]], "class %d" % pick[0])
		# The other gender first, then the wanted one: the picture follows.
		for gender: int in [3 - int(pick[1]), int(pick[1])]:
			lobby.scroll.ensure_control_visible(lobby.gender_row)
			await frames(2)
			await tap(lobby.gender_row.get_node("Gender_%d" % gender), "gender %d" % gender)
			check(lobby.portrait.is_visible_in_tree() and lobby.portrait.texture == own_portrait(pick[0], gender) and lobby.portrait.texture != null, "creation shows the portrait of %d/%d" % [pick[0], gender])
			check(lobby.scroll.get_global_rect().intersects(lobby.portrait.get_global_rect()), "the portrait is in view")
		await body_checks(body, pick)
		await shot("own_create_%d" % pick[0])
		lobby.name_input.text = pick[3]
		lobby.name_input.text_changed.emit(pick[3])
		lobby.scroll.ensure_control_visible(lobby.create_button)
		await frames(3)
		await tap(lobby.create_button, "캐릭터 생성")
	check(not ResourceLoader.has_cached(LOBBY.IMAGE_OWNER_PATH), "the image index owner is never loaded for a portrait")
	var characters: Array = lobby.snapshot.get("characters", [])
	check(characters.size() == 2, "both characters were created by touch")
	for index: int in characters.size():
		var row := lobby.content.get_node("Character_" + str(characters[index].id)) as Button
		check(row.icon != null and row.icon == own_portrait(PICKS[index][0], PICKS[index][1]), "roster row %d shows its own class and gender" % index)
	await shot("own_roster")
	await close_lobby()

func body_checks(body: bool, pick: Array) -> void:
	var state: Dictionary = lobby.source_presentation.presentation_status()
	if not body:
		check(logged("lobby_character_missing", "class=%d" % pick[0]), "a class without its body leaves a log line")
		return
	if not check(state.layers.spine.get("mounted", false), "the body of %d is mounted" % pick[0]): return
	await frames(8)
	state = lobby.source_presentation.presentation_status()
	var fit: Dictionary = state.get("preview_fit", {})
	if check(fit.get("ok", false), "the body is fitted to the preview after the form's resizes"):
		check(Rect2(Vector2.ZERO, lobby.source_presentation.size).grow(1.0).encloses(fit.host_bounds), "the fitted body lies inside the preview")

func original_screens(body: bool) -> void:
	var dir: String = OS.get_environment("TWILIGHT_SOURCE_UI")
	var sha: String = OS.get_environment("TWILIGHT_SOURCE_UI_SHA256")
	var full = PACK.new()
	if not check(full.open(dir, sha).get("ok", false) and SCOPE.rebuild_from(full).get("ok", false), "the lobby scope (startup add-on) is present"): return
	full = null
	await open_lobby()
	var skin: Control = lobby.original_skin
	if not check(is_instance_valid(skin) and skin.active() and skin.mode == "roster", "the original 캐릭터 선택 shows"): return
	for row: Dictionary in lobby.catalog.classes:
		for frame: String in ["Icn_%s.png", "Icn_%s_Off.png"]:
			check(skin.pack.texture({"path": frame % row.source.Name, "plistFile": SELECT.ICON_ATLAS}, true) != null, "class icon " + frame % row.source.Name)
	for box: String in CREATE.CLASS_BOXES:
		check(skin._class_name(CREATE.CLASS_BOXES[box]) == {"CB_prince": "prince"}.get(box, box.trim_prefix("CB_")), "box %s creates the class of that name (%s)" % [box, skin._class_name(CREATE.CLASS_BOXES[box])])
	var characters: Array = lobby.snapshot.characters
	icon_checks(skin)
	await roster_body_checks(skin, body)
	await shot("original_roster")
	for entry: Dictionary in characters:
		if str(entry.id) == lobby.selected_id: continue
		await tap(action(&"_select_requested", [str(entry.id)]), "the other slot")
		check(lobby.selected_id == str(entry.id), "a slot tap selects")
		break
	icon_checks(skin)
	await roster_body_checks(skin, body)
	await shot("original_roster_switched")
	await tap(action(&"_create_requested"), "캐릭터 생성 slot")
	check(skin.mode == "creation" and not is_instance_valid(skin.roster_character), "creation frees the roster's character")
	# 투사's box is the one the original calls berserker (class 5).
	await tap(action(&"_class_requested", [5]), "CB_berserker")
	check(lobby.selected_class == 5 and lobby.catalog.job_name(5) == "투사", "the berserker box chooses 투사")
	for pick: Array in PICKS:
		await tap(action(&"_class_requested", [pick[0]]), pick[2])
		await tap(action(&"_gender_requested", [pick[1]]), "original gender %d" % pick[1])
		check(lobby.selected_class == pick[0] and lobby.selected_gender == pick[1], "original boxes choose %d/%d" % [pick[0], pick[1]])
		check(lobby.source_presentation.get_parent().name == "Nd_Char_Appear", "the presentation is in Nd_Char_Appear")
		await body_checks(body, pick)
		await shot("original_create_%d" % pick[0])
	await tap(action(&"_back_requested"), "이전")
	check(skin.mode == "roster", "이전 returns to the roster")
	# Leaving while the body is still being read stops the worker.
	await close_lobby()
	if body: bodies_same()

func icon_checks(skin: Control) -> void:
	var filled: Dictionary = skin.last_result.get("filled", {})
	var characters: Array = lobby.snapshot.characters
	check(int(filled.get("class_icons", 0)) == characters.size(), "every slot has its class icon: " + str(filled))
	for entry: Dictionary in characters:
		var chosen: bool = str(entry.id) == lobby.selected_id
		var name: String = "Icn_%s%s.png" % [skin._class_name(int(entry.class_id)), "" if chosen else "_Off"]
		var texture: Texture2D = skin.pack.texture({"path": name, "plistFile": SELECT.ICON_ATLAS}, true)
		var shown: int = 0
		for node: Node in skin.find_children("icn_Dknight*", "", true, false):
			if node.has_meta("source_sprite") and node.get_meta("source_sprite").texture == texture and node.get_meta("source_sprite").is_visible_in_tree(): shown += 1
		check(shown == 1, "%s is drawn once (%d)" % [name, shown])

func roster_body_checks(skin: Control, body: bool) -> void:
	var entry: Dictionary = lobby._roster_character(lobby.selected_id)
	var character: Variant = skin.roster_character
	if not check(is_instance_valid(character) and character.get_parent().name == "Nd_Char_Appear", "the selected character has the layout's Nd_Char_Appear slot"): return
	var state: Dictionary = character.presentation_status()
	check(state.class_id == int(entry.class_id) and state.gender_id == int(entry.gender_id), "it is the selected class and gender")
	if not body: return
	var started: int = Time.get_ticks_msec()
	while character.presentation_status().layers.spine.get("status") == "loading" and Time.get_ticks_msec() - started < 60000: await process_frame
	evidence["roster_body_ms"] = Time.get_ticks_msec() - started
	await frames(8)
	state = character.presentation_status()
	check(state.layers.spine.get("mounted", false) and state.layers.spine.get("playing", false), "its body is mounted and moves: " + str(state.layers.spine.get("error", "")))
	check(state.get("preview_fit", {}).get("ok", false), "its body is fitted")

## The real bodies at hand: streamed poses equal the whole read.
func bodies_same() -> void:
	var folder: String = OS.get_environment("TWILIGHT_SOURCE_LOBBY")
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("original_ui.json")))
	var compared: int = 0
	for path: String in manifest.lobby_spines:
		var entry: Dictionary = manifest.lobby_spines[path].mesh_bake
		if compared >= 2 or not FileAccess.file_exists(folder.path_join(entry.path)): continue
		same_poses(folder.path_join(entry.path), entry.sha256, path.get_file())
		compared += 1
	evidence["bodies_compared"] = compared
