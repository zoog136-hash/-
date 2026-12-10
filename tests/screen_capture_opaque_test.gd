extends SceneTree
## scripts/ui/screen_capture.gd keeps a screen capture's RGB bytes and drops
## the render target alpha the opaque window never shows.
##   godot --headless --path . --script res://tests/screen_capture_opaque_test.gd
## With an OpenGL window and the original UI pack it also renders the
## original Sp_Gradation (UI/CharacterSelect/CharacterLayout.csb, BG_gradation
## 3x62 black, blendFunc 770/771) over an opaque backdrop:
##   godot --path . --rendering-driver opengl3 --script res://tests/screen_capture_opaque_test.gd -- --pack=<pack>/ui
const CAPTURE := preload("res://scripts/ui/screen_capture.gd")
const PACK := preload("res://scripts/ui/original_ui/source_pack.gd")
const SCENE := preload("res://scripts/ui/original_ui/sprite_scene.gd")
const GRADATION_MEMBER := "UI/CharacterSelect/CharacterLayout.csb"
const GRADATION_NODES: Array[int] = [24108, 25128] # Sp_Gradation, Sp_Gradation_Top
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SCREEN_CAPTURE_OPAQUE_FAIL ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	images()
	await rendered()
	print("SCREEN_CAPTURE_OPAQUE_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "evidence": evidence}))
	quit(0 if failures.is_empty() else 1)

## The values the GL capture of the original fade held: dark RGB, alpha 2/3.
func images() -> void:
	var source := Image.create(4, 3, false, Image.FORMAT_RGBA8)
	var values: Array[Color] = [Color8(10, 26, 35, 170), Color8(0, 0, 0, 0), Color8(255, 128, 0, 255), Color8(57, 113, 1, 1)]
	for y: int in 3:
		for x: int in 4: source.set_pixel(x, y, values[(x + y) % values.size()])
	var flat: Image = CAPTURE.opaque(source)
	check(flat.get_format() == Image.FORMAT_RGB8 and flat.get_size() == source.get_size(), "the capture is RGB8 of the same size")
	check(same_rgb(source, flat), "every RGB byte is the render target's own")
	check(source.get_pixel(0, 0).a8 == 170, "the input image is not changed")
	var path: String = "user://screen_capture_opaque_test.png"
	var saved := Image.new()
	check(flat.save_png(path) == OK and saved.load(ProjectSettings.globalize_path(path)) == OK, "the capture saves and loads as PNG")
	saved.convert(Image.FORMAT_RGBA8)
	check(same_rgb(source, saved) and min_alpha(saved) == 255, "the saved PNG is opaque with the same RGB")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(CAPTURE.opaque(null) == null and CAPTURE.screen_image(null) == null, "no image, no capture")
	var rgb := Image.create(2, 2, false, Image.FORMAT_RGB8)
	rgb.fill(Color8(1, 2, 3))
	check(same_rgb(rgb, CAPTURE.opaque(rgb)), "an RGB image stays as it is")

func rendered() -> void:
	var dir: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--pack="): dir = argument.trim_prefix("--pack=")
	if dir.is_empty() or DisplayServer.get_name() == "headless": return
	var receipt: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("receipt.json")))
	var pack = PACK.new()
	if not check(receipt is Dictionary and pack.open(dir, str(receipt.get("manifest_sha256", ""))).get("ok", false), "the original UI pack opens"): return
	root.size = Vector2i(1200, 675)
	var backdrop := ColorRect.new()
	backdrop.color = Color8(200, 120, 40)
	backdrop.size = Vector2(1200, 675)
	root.add_child(backdrop)
	var scene = SCENE.new()
	root.add_child(scene)
	if not check(scene.configure_nodes(pack, GRADATION_MEMBER, GRADATION_NODES, {}).get("ok", false), "the original Sp_Gradation nodes build"): return
	scene.position = Vector2(0, 675)
	for frame: int in 10: await process_frame
	await RenderingServer.frame_post_draw
	var raw: Image = root.get_texture().get_image()
	raw.convert(Image.FORMAT_RGBA8)
	var shown: Image = CAPTURE.screen_image(root)
	var y: int = 674 - 60 # inside the lower fade (Sp_Gradation, 186 px tall)
	var fade: Color = raw.get_pixel(600, y)
	evidence["render_target_alpha_in_fade"] = fade.a8
	evidence["fade_rgb"] = [fade.r8, fade.g8, fade.b8]
	check(fade.a8 < 255, "the exact 770:771 shader leaves render target alpha below 1 in the fade (%d)" % fade.a8)
	check(fade.r8 < 200 and fade.g8 < 120 and fade.b8 <= 40, "the fade darkens the backdrop (black, not grey)")
	shown.convert(Image.FORMAT_RGBA8)
	check(same_rgb(raw, shown) and min_alpha(shown) == 255, "the screen capture keeps every RGB byte and is opaque")
	scene.queue_free()
	backdrop.queue_free()

func same_rgb(a: Image, b: Image) -> bool:
	if a == null or b == null or a.get_size() != b.get_size(): return false
	for y: int in a.get_height():
		for x: int in a.get_width():
			var p: Color = a.get_pixel(x, y)
			var q: Color = b.get_pixel(x, y)
			if p.r8 != q.r8 or p.g8 != q.g8 or p.b8 != q.b8: return false
	return true

func min_alpha(image: Image) -> int:
	var lowest: int = 255
	for y: int in image.get_height():
		for x: int in image.get_width(): lowest = mini(lowest, image.get_pixel(x, y).a8)
	return lowest
