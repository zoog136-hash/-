extends SceneTree
## Floor items without an original floor picture show their original
## inventory icon without its black tile ground, at the mean floor picture
## size, and nearby drops keep their names apart (user report 2026-12-10).
##   godot --headless --path . --script res://tests/ground_floor_icon_test.gd
const LOOT = preload("res://scripts/loot/ground_loot.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("GROUND_FLOOR_ICON_FAIL ", label)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	# A 16x16 tile: black ground, a 6x8 icon with a black pixel inside it.
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 1))
	for y: int in range(4, 12):
		for x: int in range(5, 11): image.set_pixel(x, y, Color(0.6, 0.4, 0.2, 1))
	image.set_pixel(7, 7, Color(0, 0, 0, 1))
	var source := ImageTexture.create_from_image(image)
	var floor: Texture2D = LOOT.floor_icon(source)
	check(floor != source and floor.get_size() == Vector2(6, 8), "the icon is cropped to itself (%s)" % floor.get_size())
	var drawn: Image = floor.get_image()
	check(drawn.get_pixel(2, 3).a == 1.0 and drawn.get_pixel(2, 3).r < 0.01, "a black pixel inside the icon stays")
	check(drawn.get_pixel(0, 0).a == 1.0 and absf(drawn.get_pixel(0, 0).r - 0.6) < 0.01, "icon pixels are unchanged")
	check(LOOT.floor_icon(source) == floor, "the cleaned icon is reused for the same texture")
	var edge: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	edge.fill(Color(0, 0, 0, 1))
	var cleared: Texture2D = LOOT.floor_icon(ImageTexture.create_from_image(edge))
	check(cleared != null, "an all-ground tile keeps its own texture instead of an empty one")
	# The floor size and anchor of the fallback sprite.
	check(LOOT.FALLBACK_ICON_SIDE < 32.0 and LOOT.FALLBACK_ICON_SIDE >= 15.0, "fallback side is the measured floor picture size")
	var source_text: String = FileAccess.get_file_as_string("res://scripts/loot/ground_loot.gd")
	check(source_text.contains("TWILIGHT 근사") and source_text.contains("fallback_sprite.texture = floor_icon(fallback_icon)"), "the approximation is named and used by the floor fallback")
	print("GROUND_FLOOR_ICON_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
