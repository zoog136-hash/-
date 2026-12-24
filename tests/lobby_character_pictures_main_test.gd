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
## - while a body is read, or when it is missing, damaged or refused for lack
##   of memory, both original screens show that class's own portrait, for every
##   class and gender; a line of text when even the portrait is missing;
## - a refused body comes with another tap on the selected slot; taps while a
##   body is read do not start it again; the old body is freed first;
## - on a display, the body changes the pixels of its place;
## - the streamed body reader gives exactly the poses of a whole read.
## The original bodies are in the game pack's "lobby" section, which the 523
## resource pack lacks: this check then draws its own test bodies (one plain
## square under the 25 original names) and says so in evidence.bodies. The
## original ones are lobby_character_body_original_test.gd's.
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
const FACTORY := preload("res://scripts/characters/lobby_spine_mesh_factory.gd")
const CATALOG := preload("res://scripts/characters/class_catalog.gd")
const SOURCES := preload("res://scripts/characters/lobby_source_catalog.gd")
const SELECTION := preload("res://scripts/characters/lobby_source_selection.gd")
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
	evidence["pack"] = pack
	if pack:
		var given: bool = not OS.get_environment("TWILIGHT_SOURCE_LOBBY").is_empty()
		evidence["bodies"] = "original" if given else "synthetic test squares"
		var good: Dictionary = test_bodies("good", false)
		var damaged: Dictionary = test_bodies("damaged", true)
		if not given: use_bodies(good)
		await own_screens()
		await original_screens()
		use_bodies(good)
		await loading_checks()
		for case: Array in [["missing", {}], ["damaged", damaged], ["low_memory", good]]:
			use_bodies(case[1])
			FACTORY.available_for_test = 40 * 1024 * 1024 if case[0] == "low_memory" else -1
			await stand_in_checks(case[0])
		FACTORY.available_for_test = -1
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

## A start without the add-on's lobby scope, on any profile: the pack run's
## prepared profile already holds the scope that a boot of the game wrote.
## With the bakes off the lobby finds none; no file of the profile is removed.
func own_screens() -> void:
	PACK.bake_enabled = false
	await own_roster_and_creation()
	PACK.bake_enabled = true

func own_roster_and_creation() -> void:
	await open_lobby()
	if not check(not lobby._original_ready() and lobby._panel_margin.visible, "without the startup add-on's lobby scope the lobby's own screen shows"):
		await close_lobby()
		return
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
		var scrolled: int = lobby.scroll.scroll_vertical
		await body_checks(lobby.source_presentation, "own creation %d/%d" % [pick[0], pick[1]])
		check(lobby.scroll.scroll_vertical == scrolled, "the form does not move when the body arrives")
		check(lobby.portrait.is_visible_in_tree(), "the portrait stays beside the body on the own screen")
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
	await own_place_checks()

## The body's place on the own form: none without a lobby pack; with one it
## stays from the tap on, also when the body is refused.
func own_place_checks() -> void:
	var saved: Dictionary = {"root": OS.get_environment("TWILIGHT_SOURCE_LOBBY"), "sha": OS.get_environment("TWILIGHT_SOURCE_LOBBY_SHA256")}
	for selected: bool in [false, true]:
		if not selected: use_bodies({})
		else:
			use_bodies(saved)
			FACTORY.available_for_test = 40 * 1024 * 1024
		await open_with([[1, 1]])
		lobby._show_creation()
		lobby._choose_class(1)
		for gender: int in [1, 2]:
			lobby._choose_gender(gender)
			var seen: Array = []
			for index: int in 30:
				if not lobby.source_presentation.visible in seen: seen.append(lobby.source_presentation.visible)
				await process_frame
			check(seen == [selected], "the body's place %s for gender %d (%s)" % ["stays" if selected else "is never taken without a pack", gender, seen])
			check(lobby.portrait.is_visible_in_tree() and not lobby.source_presentation.body_mounted(), "the portrait shows without the body")
		await close_lobby()
	FACTORY.available_for_test = -1
	use_bodies(saved)

func body_checks(presentation: Control, label: String) -> void:
	await body_settled(presentation)
	var state: Dictionary = presentation.presentation_status()
	if not check(state.layers.spine.get("mounted", false) and state.layers.spine.get("playing", false), label + ": the body is mounted and moves: " + str(state.layers.spine.get("error", ""))): return
	check(presentation.is_visible_in_tree(), label + ": the body is visible")
	await frames(8)
	state = presentation.presentation_status()
	var fit: Dictionary = state.get("preview_fit", {})
	if check(fit.get("ok", false), label + ": the body is fitted to its place"):
		check(Rect2(Vector2.ZERO, presentation.size).grow(1.0).encloses(fit.host_bounds), label + ": the fitted body lies inside its place")
	await pixel_checks(presentation, label)

func body_settled(presentation: Control) -> void:
	# The choice reaches the presentation a frame after the screen.
	await frames(3)
	var started: int = Time.get_ticks_msec()
	while str(presentation.presentation_status().get("layers", {}).get("spine", {}).get("status")) == "loading" and Time.get_ticks_msec() - started < 60000: await process_frame
	await frames(2)

func body_image(presentation: Control) -> Image:
	await frames(2)
	await RenderingServer.frame_post_draw
	var picture: Image = root.get_texture().get_image()
	var area: Rect2 = presentation.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, presentation.size)
	var to_pixels: Vector2 = Vector2(picture.get_size()) / root.get_visible_rect().size
	return picture.get_region(Rect2i(Rect2(area.position * to_pixels, area.size * to_pixels)).intersection(Rect2i(Vector2i.ZERO, picture.get_size())))

## The same place with the body and with only the body hidden, everything
## moving stopped: the difference is the body.
func pixel_checks(presentation: Control, label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	var body: Node2D = presentation._nodes.spine
	paused = true
	var shown: Image = await body_image(presentation)
	body.hide()
	var hidden: Image = await body_image(presentation)
	body.show()
	paused = false
	var changed: int = 0
	for y: int in range(0, shown.get_height(), 2):
		for x: int in range(0, shown.get_width(), 2):
			var before: Color = hidden.get_pixel(x, y)
			var after: Color = shown.get_pixel(x, y)
			if absf(before.r - after.r) + absf(before.g - after.g) + absf(before.b - after.b) > 0.1: changed += 1
	evidence["body_pixels " + label] = changed * 4
	check(changed > 100, label + ": the body changes the pixels of its place (%d)" % (changed * 4))

func original_screens() -> void:
	var dir: String = OS.get_environment("TWILIGHT_SOURCE_UI")
	var sha: String = OS.get_environment("TWILIGHT_SOURCE_UI_SHA256")
	var full = PACK.new()
	if not check(full.open(dir, sha).get("ok", false) and SCOPE.rebuild_from(full).get("ok", false), "the lobby scope (startup add-on) is present"): return
	full = null
	await open_lobby()
	check(lobby.snapshot.get("characters", []).size() == PICKS.size(), "the original lobby lists the characters made on the own screen")
	var skin: Control = lobby.original_skin
	if not check(is_instance_valid(skin) and skin.active() and skin.mode == "roster", "the original 캐릭터 선택 shows"): return
	for row: Dictionary in lobby.catalog.classes:
		for frame: String in ["Icn_%s.png", "Icn_%s_Off.png"]:
			check(skin.pack.texture({"path": frame % row.source.Name, "plistFile": SELECT.ICON_ATLAS}, true) != null, "class icon " + frame % row.source.Name)
	for box: String in CREATE.CLASS_BOXES:
		check(skin._class_name(CREATE.CLASS_BOXES[box]) == {"CB_prince": "prince"}.get(box, box.trim_prefix("CB_")), "box %s creates the class of that name (%s)" % [box, skin._class_name(CREATE.CLASS_BOXES[box])])
	var characters: Array = lobby.snapshot.characters
	icon_checks(skin)
	await roster_body_checks(skin)
	await shot("original_roster")
	for entry: Dictionary in characters:
		if str(entry.id) == lobby.selected_id: continue
		await tap(action(&"_select_requested", [str(entry.id)]), "the other slot")
		check(lobby.selected_id == str(entry.id), "a slot tap selects")
		break
	icon_checks(skin)
	await roster_body_checks(skin)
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
		await body_checks(lobby.source_presentation, "original creation %d/%d" % [pick[0], pick[1]])
		check(not skin.stand_in.visible, "the body replaces the portrait")
		await shot("original_create_%d" % pick[0])
	await tap(action(&"_back_requested"), "이전")
	check(skin.mode == "roster", "이전 returns to the roster")
	# Leaving while the body is still being read stops the worker.
	await close_lobby()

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

func roster_body_checks(skin: Control) -> void:
	var entry: Dictionary = lobby._roster_character(lobby.selected_id)
	var character: Variant = skin.roster_character
	if not check(is_instance_valid(character) and character.get_parent().name == "Nd_Char_Appear", "the selected character has the layout's Nd_Char_Appear slot"): return
	var state: Dictionary = character.presentation_status()
	check(state.class_id == int(entry.class_id) and state.gender_id == int(entry.gender_id), "it is the selected class and gender")
	await body_checks(character, "roster %d/%d" % [int(entry.class_id), int(entry.gender_id)])
	check(not skin.stand_in.visible, "the body replaces the portrait")

func digest(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode()

func write(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()

## A lobby pack with one test body under the original names of all 25 classes
## and genders; `damaged`: the body file differs from its pin.
func test_bodies(name: String, damaged: bool) -> Dictionary:
	var folder: String = ProjectSettings.globalize_path("user://lobby_pictures_test").path_join(name)
	var picture := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	picture.fill(Color(0.9, 0.2, 0.7))
	var atlas := "UI/Spine/test.atlas"
	var members: Dictionary = {PAGE: picture.save_png_to_buffer(), atlas: "page.png\nsize: 16,16\n".to_utf8_buffer()}
	var source: PackedByteArray = JSON.stringify({"skeleton": {"spine": "3.6.52"}, "animations": {"idle": {}}}).to_utf8_buffer()
	var pose: Dictionary = {"batches": [{"page": PAGE, "blend": "normal", "color": [1.0, 1.0, 1.0, 1.0], "positions": [0, 0, 300, 0, 300, 500, 0, 500], "uvs": [0, 0, 1, 0, 1, 1, 0, 1], "indices": [0, 1, 2, 2, 3, 0]}]}
	var mesh: PackedByteArray = JSON.stringify({"schema": FACTORY.SCHEMA, "coordinate_space": "godot_y_down", "premultiplied_alpha": false,
		"source": {"runtime_git": FACTORY.RUNTIME_GIT, "json_sha256": digest(source), "atlas_sha256": digest(members[atlas]), "spine_version": "3.6.52", "pages": {PAGE: {"sha256": digest(members[PAGE]), "bytes": members[PAGE].size()}}},
		"setup": pose, "clips": {"idle": {"duration": 1.0, "fps": 1.0, "frames": [{"time": 0.0}.merged(pose), {"time": 1.0}.merged(pose)]}}}).to_utf8_buffer()
	var entry: Dictionary = {"path": "derived/spine/test.mesh.json", "bytes": mesh.size(), "sha256": digest(mesh), "compression": "none"}
	if damaged: mesh[mesh.size() - 2] = 32
	write(folder.path_join(entry.path), mesh)
	var spines: Dictionary = {}
	for profile: Array in profiles():
		var path: String = SOURCES.new().resolve(profile[0], profile[1]).spine.path
		members[path] = source
		spines[path] = {"atlas": atlas, "mesh_bake": entry}
	var files: Dictionary = {}
	for member: String in members:
		write(folder.path_join("originals").path_join(member), members[member])
		files[member] = {"bytes": members[member].size(), "sha256": digest(members[member])}
	var manifest: PackedByteArray = JSON.stringify({"schema": "twilight-original-ui-v1", "files": files, "scenes": {}, "atlases": {}, "blockers": [], "lobby_spines": spines,
		"lobby_source": {"kind": "twilight.source523.lobby-input.v1", "source_snapshot": "patch523", "definition_sha256": SELECTION.DEFINITIONS.SOURCE_SHA, "files_info_sha256": SELECTION.FILES_INFO_SHA}}).to_utf8_buffer()
	write(folder.path_join("original_ui.json"), manifest)
	return {"root": folder, "sha": digest(manifest)}

func use_bodies(bodies: Dictionary) -> void:
	OS.set_environment("TWILIGHT_SOURCE_LOBBY", str(bodies.get("root", "")))
	OS.set_environment("TWILIGHT_SOURCE_LOBBY_SHA256", str(bodies.get("sha", "")))

var _profiles: Array = []
func profiles() -> Array:
	if not _profiles.is_empty(): return _profiles
	var catalog = CATALOG.new()
	catalog.configure()
	for row: Dictionary in catalog.classes:
		for gender: int in row.genders: _profiles.append([int(row.id), gender])
	return _profiles

class MemoryStore extends RefCounted:
	var characters: Array[Dictionary] = []
	func open() -> Dictionary: return {"ok": true, "characters": characters.duplicate(true), "selected": characters[0].id, "legacy": false, "upgrade": false}

func open_with(wanted: Array) -> void:
	var store := MemoryStore.new()
	for profile: Array in wanted: store.characters.append({"id": "c%d_%d" % profile, "name": "시험%d_%d" % profile, "class_id": profile[0], "gender_id": profile[1], "level": 1})
	lobby = LOBBY.new()
	lobby.store = store
	root.add_child(lobby)
	await frames(3)

## The original screens show `profile`'s own portrait, near its own size and
## in view, and no body.
func stand_in_shown(presentation: Control, profile: Array, label: String) -> void:
	var stand_in: Control = lobby.original_skin.stand_in
	var picture: TextureRect = stand_in.get_node("Portrait")
	check(not presentation.body_mounted() and picture.is_visible_in_tree() and picture.texture != null and picture.texture == own_portrait(profile[0], profile[1]), "%s: the portrait of %d/%d stands in" % [label, profile[0], profile[1]])
	check(root.get_visible_rect().encloses(picture.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, picture.size)) and picture.size == picture.texture.get_size() and stand_in.get_node_or_null("Missing") == null, "%s: %d/%d in view at its own size" % [label, profile[0], profile[1]])

func stand_in_checks(label: String) -> void:
	var expected: Dictionary = {"missing": "pack_unselected", "damaged": "renderer_error", "low_memory": "low_memory"}
	var all: Array = profiles()
	for part: Array in [all.slice(0, 13), all.slice(13, 23), all.slice(23)]:
		await open_with(part)
		var skin: Control = lobby.original_skin
		if not check(is_instance_valid(skin) and skin.active() and skin.mode == "roster", label + ": the original roster shows"): return
		for profile: Array in part:
			lobby._select("c%d_%d" % profile)
			await body_settled(skin.roster_character)
			check(skin.roster_character.presentation_status().layers.spine.status == expected[label], "%s: %s" % [label, skin.roster_character.presentation_status().layers.spine.get("status")])
			stand_in_shown(skin.roster_character, profile, label + " roster")
		await shot("stand_in_roster_%s_%d" % [label, part.size()])
		if part.size() > 2:
			await close_lobby()
			continue
		if label == "low_memory":
			# Memory is free again: a tap on the selected slot brings the body.
			FACTORY.available_for_test = 4096 * 1024 * 1024
			lobby._select("c%d_%d" % part[0])
			await body_settled(skin.roster_character)
			FACTORY.available_for_test = 40 * 1024 * 1024
			lobby._select("c%d_%d" % part[1])
			await body_settled(skin.roster_character)
			check(not skin.roster_character.body_mounted() and skin.stand_in.visible, "refused before the second tap")
			FACTORY.available_for_test = 4096 * 1024 * 1024
			skin.refresh()
			lobby._select("c%d_%d" % part[1])
			check(skin.roster_character._run == null, "only a tap on the slot asks again, not a redraw")
			await tap(action(&"_select_requested", ["c%d_%d" % part[1]]), "the selected slot")
			await body_settled(skin.roster_character)
			check(skin.roster_character.body_mounted() and not skin.stand_in.visible, "a tap on the selected slot reads the refused body")
			FACTORY.available_for_test = 40 * 1024 * 1024
		await tap(action(&"_create_requested"), "캐릭터 생성 slot")
		check(not skin.stand_in.visible, label + ": no picture before a class is chosen")
		for profile: Array in all:
			lobby._choose_class(profile[0])
			lobby._choose_gender(profile[1])
			await body_settled(lobby.source_presentation)
			stand_in_shown(lobby.source_presentation, profile, label + " creation")
		await shot("stand_in_create_" + label)
		if label == "missing": await missing_portrait_checks(skin)
		await close_lobby()
	check(logged("lobby_character_missing", {"missing": "original_lobby_pack_not_selected", "damaged": "mesh_bake_hash_mismatch", "low_memory": "available_mb_40"}[label]), label + " leaves a log line with its reason")

## Not even the portrait file: a line of text on the screen, no other picture.
func missing_portrait_checks(skin: Control) -> void:
	var saved: String = OS.get_environment("TWILIGHT_SOURCE523_IMAGES")
	OS.set_environment("TWILIGHT_SOURCE523_IMAGES", ProjectSettings.globalize_path("user://lobby_pictures_test/empty"))
	lobby._choose_class(1)
	lobby._choose_gender(1)
	await frames(2)
	if PORTRAIT.root() != saved:
		check(skin.stand_in.get_node("Missing").is_visible_in_tree() and not skin.stand_in.get_node("Portrait").visible, "a missing portrait is said on the screen")
		check(logged("lobby_portrait_missing", "file_missing"), "and leaves a log line")
		await shot("stand_in_text")
	OS.set_environment("TWILIGHT_SOURCE523_IMAGES", saved)

## Reading takes frames; meanwhile the portrait shows, taps do not restart the
## read and the previous body is gone.
func loading_checks() -> void:
	await open_with([[1, 1], [2, 2]])
	var skin: Control = lobby.original_skin
	if not check(is_instance_valid(skin) and skin.active(), "the original roster shows"): return
	await body_settled(skin.roster_character)
	# Two slots within one frame, there and back.
	lobby._select("c2_2")
	lobby._select("c1_1")
	await body_settled(skin.roster_character)
	check(skin.roster_character.is_visible_in_tree() and skin.roster_character.body_mounted() and skin.roster_character.presentation_status().class_id == 1, "another slot and back in one frame keeps the character in view")
	# Changing the slot on every frame stops each read; the last one shows.
	for index: int in 12:
		lobby._select("c2_2" if index % 2 else "c1_1")
		await process_frame
	await body_settled(skin.roster_character)
	await frames(3)
	check(skin.roster_character.is_visible_in_tree() and skin.roster_character.body_mounted() and skin.roster_character.presentation_status().class_id == 2 and lobby.lobby_pack._retired.is_empty(), "quick changes end on the last slot's character")
	var opened: Variant = lobby.lobby_pack.selected().get("pack")
	await tap(action(&"_create_requested"), "캐릭터 생성 slot")
	lobby._choose_class(1)
	skin._gender_tapped(1)
	var presentation: Control = lobby.source_presentation
	check(presentation.loading_body(1, 1), "the creation reads the body in the background")
	stand_in_shown(presentation, [1, 1], "while reading")
	var job: RefCounted = presentation._run
	skin._gender_tapped(1)
	lobby._choose_gender(1)
	check(job != null and presentation._run == job, "more taps on the same gender keep the running read")
	await body_settled(presentation)
	check(presentation.body_mounted() and not skin.stand_in.visible, "then the body takes the portrait's place")
	var old: WeakRef = weakref(presentation._nodes.spine)
	skin._gender_tapped(2)
	stand_in_shown(presentation, [1, 2], "gender swap")
	while presentation._run != null and presentation._run.step < VIEW.Step.READ: await process_frame
	check(old.get_ref() == null, "the old body is freed before the new one is read")
	check(lobby.lobby_pack.selected().get("pack") == opened and opened != null, "the lobby pack is opened once")
	await body_settled(presentation)
	check(presentation.body_mounted() and presentation.presentation_status().gender_id == 2, "the other gender's body is shown")
	check(FACTORY.available_bytes() > 0, "MemAvailable is read")
	await close_lobby()
	# An old character without a gender: each choice carries its own portrait.
	lobby = LOBBY.new()
	var store := MemoryStore.new()
	store.characters.append({"id": "old", "name": "옛캐릭터", "class_id": 2, "gender_id": 0, "level": 1})
	lobby.store = store
	root.add_child(lobby)
	await frames(3)
	for gender: int in [1, 2]:
		var choice := lobby.content.get_node("LegacyGender_old_%d" % gender) as Button
		check(choice.icon != null and choice.icon == own_portrait(2, gender), "the gender choice %d shows its portrait" % gender)
	check((lobby.content.get_node("Character_old") as Button).icon == null, "the row itself guesses no gender")
	await close_lobby()
