extends SceneTree
## Floor item names use the original 523 overhead name text
## (UI/Overhead/NameCardLayout.csb Text_NameCard: font_B 18, outline 1
## ARGB(255,26,26,26), no shadow, bottom-centre anchor 8 design px above the
## card) scaled from OverheadScene's 675-high design to the 720-high
## viewport, in the item's grade colour.
##   godot --headless --path <repo> --script res://tests/original_name_card_test.gd
const NAME_CARD = preload("res://scripts/ui/original_ui/source_name_card.gd")
const LOOT = preload("res://scripts/loot/ground_loot.gd")
const VISUAL = preload("res://scripts/loot/drop_visual.gd")
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("ORIGINAL_NAME_CARD_FAIL: " + label)

func _initialize() -> void: _run.call_deferred()

func _styled(label: Label, color: Color, what: String) -> void:
	check(label.get_theme_font_size("font_size") == 19, what + ": 18 design px -> 19 px (%d)" % label.get_theme_font_size("font_size"))
	check(label.get_theme_constant("outline_size") == 4, what + ": outline 1 px each side (Godot 4)")
	check(label.get_theme_color("font_outline_color") == Color8(26, 26, 26, 255), what + ": outline #1A1A1A opaque")
	check(label.get_theme_color("font_shadow_color").a == 0.0, what + ": no shadow")
	check(label.get_theme_color("font_color") == color, what + ": caller's colour")
	check(label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER, what + ": centred")
	check(label.mouse_filter == Control.MOUSE_FILTER_IGNORE, what + ": takes no touch")
	var bottom_centre: Vector2 = label.position + Vector2(label.size.x * 0.5, label.size.y)
	var anchor: Vector2 = (label.get_parent().get_parent() as TwilightGroundLoot).name_card_anchor()
	check(bottom_centre.is_equal_approx(anchor - Vector2(0, NAME_CARD.text_lift())), what + ": text bottom 8 design px above the card (%s)" % bottom_centre)
	check(label.pivot_offset.is_equal_approx(Vector2(label.size.x * 0.5, label.size.y + NAME_CARD.text_lift())), what + ": scales about the card point")

func _run() -> void:
	check(NAME_CARD.MEMBER == "UI/Overhead/NameCardLayout.csb" and NAME_CARD.FONT_PATH == "Font/font_B.ttf", "the original member and font")
	var loot: TwilightGroundLoot = LOOT.new()
	root.add_child(loot)
	loot.configure({"id":"t1","item_name":"TWILIGHT 시험 물건","grade":"희귀","quantity":3,"position":[100,100]}, null, "")
	var label: Label = loot.fallback_name_label
	check(is_instance_valid(label) and label.visible, "an item without a floor body shows its name")
	if is_instance_valid(label):
		check(label.text.ends_with("(3)"), "the quantity follows the name")
		_styled(label, VISUAL.grade_color("희귀"), "fallback name")
		check(loot.name_card_anchor() == LOOT.NAME_CARD_ANCHOR, "no picture: the fixed card anchor")
	# With a picture the card sits just over the picture's top edge (the
	# drop visual draws 32x32 from 28 px above the drop point).
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var pictured: TwilightGroundLoot = LOOT.new()
	root.add_child(pictured)
	pictured.configure({"id":"t3","item_name":"TWILIGHT 그림 물건","grade":"일반","quantity":1,"position":[220,100]}, ImageTexture.create_from_image(image), "")
	var top: float = 36.0 - 28.0
	check(pictured.body_drawn() and is_equal_approx(pictured.name_card_anchor().y, top - LOOT.NAME_PICTURE_GAP), "a drawn picture lifts the card over its top (%s)" % pictured.name_card_anchor())
	if is_instance_valid(pictured.fallback_name_label):
		check(not pictured.fallback_name_label.visible, "a drawn picture hides the fallback name")
	# 설정 > 출력 > 드롭 아이템 이름 출력 (Panel_DropItem): Off hides the
	# names of new and existing floor items; On shows them again.
	var prefs = LOOT.OPTION_PREFS
	prefs._load()
	var saved: Variant = prefs._cache.get(prefs.DROP_NAMES_KEY)
	prefs._cache[prefs.DROP_NAMES_KEY] = "off"
	var hidden: TwilightGroundLoot = LOOT.new()
	root.add_child(hidden)
	hidden.configure({"id":"t2","item_name":"TWILIGHT 시험 물건","grade":"일반","quantity":1,"position":[160,100]}, null, "")
	check(is_instance_valid(hidden.name_card) and not hidden.name_card.visible and hidden.fallback_name_label.get_parent() == hidden.name_card, "Off: a new floor item's name is hidden")
	hidden.set_name_shown(true)
	check(hidden.name_card.visible and hidden.fallback_name_label.is_visible_in_tree(), "On again: the name shows")
	if saved == null: prefs._cache.erase(prefs.DROP_NAMES_KEY)
	else: prefs._cache[prefs.DROP_NAMES_KEY] = saved
	var window: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_option_window.gd")
	check(window.contains("Prefs.DROP_NAMES_KEY") and window.contains("set_drop_item_names_visible"), "the option row is applied to the world's floor items")
	var source: String = FileAccess.get_file_as_string("res://scripts/loot/ground_loot.gd")
	check(source.count("NAME_CARD.style(") == 2 and not source.contains("\"outline_size\",3"), "both floor names use the card style")
	# Overhead layer: names are drawn over bodies, effects and roofs (the
	# original UIOverhead is UI over the world), under damage/status numbers.
	var OVERHEAD = load("res://scripts/ui/original_ui/source_overhead.gd")
	var lifted := Label.new()
	var job := Label.new()
	lifted.add_child(job)
	OVERHEAD.lift(lifted)
	check(not lifted.z_as_relative and lifted.z_index == OVERHEAD.LAYER_Z and job.z_as_relative and job.z_index == 0, "lift puts the card and its child cards on the overhead layer")
	check(OVERHEAD.LAYER_Z > 20 and OVERHEAD.LAYER_Z < 30, "the layer is over attack effects (<= 20) and under damage numbers (30)")
	for path: String in ["res://scripts/monster.gd", "res://scripts/world.gd", "res://scripts/npc/source523_town_npc_bodies.gd", "res://scripts/maps/source_renderer.gd"]:
		check(FileAccess.get_file_as_string(path).contains("OVERHEAD.lift("), "%s lifts its name cards" % path.get_file())
	lifted.free()
	print("ORIGINAL_NAME_CARD_RESULT " + JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
